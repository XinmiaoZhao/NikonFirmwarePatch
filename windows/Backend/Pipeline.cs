using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Security.Cryptography;
using static Z8.Backend.Release;

namespace Z8.Backend;

public sealed record Request(string Input, int Mask, string Version, string Tag, string Destination)
{
    public static readonly IReadOnlyList<string> Ids = Array.AsReadOnly(
        new[] { "video-recording", "log-colour", "still-photo-tools", "raw-precapture" });
    public string[] Features => Ids.Where((_, i) => (Mask & (1 << i)) != 0).ToArray();
    public string Identity => Version + "." + Tag;
    public string Filename => "Z_8_" + Version.Replace(".", "") + ".bin";
    internal void Validate()
    {
        Require(Mask is >=1 and <=15 && Regex.IsMatch(Version, @"\A[0-9]{2}\.[0-9]{2}\z")
            && Regex.IsMatch(Tag, @"\A[a-z][0-9]\z"), "Request");
        LocalPath(Input);
        Require(Path.GetFullPath(Destination) == Destination && Path.IsPathFullyQualified(Destination)
                && Path.GetFileName(Destination).Length > 0, "Destination");
        LocalPath(Path.GetDirectoryName(Destination)!, true);
        if (Path.Exists(Destination)) throw new OutputExistsException(Destination);
    }
}

public sealed class OutputExistsException(string path) : IOException(path);
public sealed record Inspection(long? Bytes, string? Hash, string? Identity, Exception? Error)
{
    public bool LengthOk => Bytes == Pipeline.Size;
    public bool HashOk => Hash == Pipeline.Stock;
    public bool Valid => LengthOk && HashOk && Identity == Pipeline.Original && Error == null;
}
public enum Phase { Input, Build, Verify, Readback }
public sealed record ProgressEvent(Phase Phase, int? ProcessId = null);
public sealed record Result(Request Request, long Bytes, string Hash, string Manifest);
public sealed record Failure(Phase Step, Exception Cause, bool Cancelled, string[] Remains);
public sealed record Outcome(Result? Result, Failure? Failure, string? CleanupWarning = null, bool Blocked = false);

public sealed class Pipeline(Configuration configuration)
{
    public const long Size = 99051117;
    public const string Stock = "d67413c2ede6b9ce8887175f20700bd9fbad2a973a4820968c45503d15d80d96";
    public const string Original = "03.11.b0";
    const string Built = "BUILT_AND_LOCALLY_VERIFIED";
    readonly Tools tools = new(configuration);
    int busy;
    public Task<Release> SetupAsync(CancellationToken ct) => tools.CheckAsync(ct);

    public async Task<Inspection> InspectAsync(string path, CancellationToken ct, Action? checking = null)
    {
        long? length = null;
        string? hash = null;
        try
        {
            LocalPath(path);
            using var input = File.OpenRead(path);
            length = input.Length;
            if (length != Size) return new(length, null, null, null);
            hash = Convert.ToHexStringLower(await SHA256.HashDataAsync(input, ct));
            if (hash != Stock) return new(length, hash, null, null);
            checking?.Invoke();
            string identity = await CheckInput(path, ct);
            return new(length, hash, identity, null);
        }
        catch (Exception e) when (e is not OperationCanceledException) { return new(length, hash, null, e); }
    }

    async Task<string> CheckInput(string path, CancellationToken ct, Action<int>? started = null)
    {
        var check = await tools.Run("patch.py", [path, "--check"], ct, started);
        Match(check, "status", "COMPATIBLE");
        Match(check, "input_sha256", Stock);
        Match(check, "identity", Original);
        return Original;
    }

    public async Task<Outcome> BuildAsync(Request r, Action<ProgressEvent> report, CancellationToken ct)
    {
        if (Interlocked.Exchange(ref busy, 1) != 0) throw new InvalidOperationException("Busy");
        var phase = Phase.Input;
        Staging? stage = null;
        void Started(int pid) => report(new(phase, pid));
        void Step(Phase next)
        {
            phase = next;
            ct.ThrowIfCancellationRequested();
            report(new(next));
        }
        try
        {
            Step(Phase.Input);
            r.Validate();
            // Keep the read handle throughout all children to prevent replacement or mutation.
            using var input = File.OpenRead(r.Input);
            Require(input.Length == Size && Convert.ToHexStringLower(await SHA256.HashDataAsync(input, ct)) == Stock,
                "Input SHA-256");
            await CheckInput(r.Input, ct, Started);
            Step(Phase.Build);
            stage = Staging.Create(r);
            string[] selection = ["--features", ..r.Features, "--version", r.Version, "--tag", r.Tag];
            configuration.BeforeLaunch?.Invoke(stage.Output);
            ct.ThrowIfCancellationRequested();
            Require(!Path.Exists(stage.Output), "Staging collision");
            var built = await tools.Run("patch.py", [r.Input, ..selection, "--code-source", "prebuilt", "--output", stage.Output], ct, Started);
            Match(built, "status", Built);
            Match(built, "output", stage.Binary);
            Match(built, "input_identity", Original);
            Identity(built, r);
            string hash = built.GetProperty("sha256").GetString()!;
            Require(Regex.IsMatch(hash, @"\A[0-9a-f]{64}\z"), "SHA-256");
            stage.Confirm(hash);
            Step(Phase.Verify);
            var verified = await tools.Run("verify.py", [r.Input, stage.Binary, ..selection], ct, Started);
            Verify(verified, r, hash);
            Step(Phase.Readback);
            var result = await Readback(stage.Output, r, hash, ct);
            ct.ThrowIfCancellationRequested();
            var warning = stage.Publish(configuration.AfterMove);
            return new(result, null, warning);
        }
        catch (Exception e)
        {
            bool cancelled = ct.IsCancellationRequested && !tools.Blocked;
            string[] remains = stage == null ? [] : tools.Blocked ? [stage.Root] : stage.Recover();
            return new(null, new(phase, e, cancelled, remains), Blocked:tools.Blocked);
        }
        finally
        {
            stage?.Dispose();
            if (!tools.Blocked) Volatile.Write(ref busy, 0);
        }
    }

    static void Match(JsonElement data, string key, string value) =>
        Require(data.GetProperty(key).GetString() == value, key);
    internal static void Identity(JsonElement data, Request r)
    {
        Match(data, "output_identity", r.Identity);
        var features = data.GetProperty("features").EnumerateArray().Select(f => f.GetString());
        // Comparing sorted sequences preserves multiplicity, unlike a set comparison.
        Require(features.Order(StringComparer.Ordinal).SequenceEqual(r.Features.Order(StringComparer.Ordinal)), "features");
    }
    static void Verify(JsonElement data, Request r, string hash)
    {
        Match(data, "status", "PASS");
        Match(data, "input_sha256", Stock);
        Match(data, "output_sha256", hash);
        Identity(data, r);
        foreach (string key in new[]{"requested_identity_checked","requested_features_checked","official_input_verified",
            "patch_matches_reviewed_profile","all_non_patch_EG_bytes_preserved","other_modules_preserved"})
            Require(data.GetProperty(key).GetBoolean(), key);
    }
    internal static bool ExactSums(byte[] data, string hash, string filename)
    {
        string line = hash + "  " + filename;
        return data.AsSpan().SequenceEqual(Encoding.ASCII.GetBytes(line + "\n"))
            || data.AsSpan().SequenceEqual(Encoding.ASCII.GetBytes(line + "\r\n"));
    }

    public static async Task<Result> Readback(string dir, Request r, string hash, CancellationToken ct)
    {
        LocalPath(dir, true);
        var files = Directory.GetFileSystemEntries(dir);
        Require(files.Select(Path.GetFileName).Order(StringComparer.Ordinal)
            .SequenceEqual(new[]{r.Filename,"manifest.json","SHA256SUMS.txt"}.Order(StringComparer.Ordinal)), "Output set");
        foreach (var path in files)
            Require((File.GetAttributes(path) & (FileAttributes.Directory|FileAttributes.ReparsePoint)) == 0, "Output type");
        using var bin = File.OpenRead(Path.Combine(dir, r.Filename));
        using var manifest = File.OpenRead(Path.Combine(dir, "manifest.json"));
        using var sums = File.OpenRead(Path.Combine(dir, "SHA256SUMS.txt"));
        Require(bin.Length == Size && Convert.ToHexStringLower(await SHA256.HashDataAsync(bin, ct)) == hash, "Output SHA-256");
        Require(sums.Length < 256 && manifest.Length <= 16*1024*1024, "Metadata size");
        var bytes = new byte[sums.Length];
        await sums.ReadExactlyAsync(bytes, ct);
        Require(ExactSums(bytes, hash, r.Filename), "SHA256SUMS.txt");
        using var reader = new StreamReader(manifest, new UTF8Encoding(false,true), false);
        string text = await reader.ReadToEndAsync(ct);
        var m = Parse(text);
        Match(m, "status", Built);
        Match(m, "input_sha256", Stock);
        Match(m, "input_identity", Original);
        Match(m, "input_filename", Path.GetFileName(r.Input));
        Match(m, "output_sha256", hash);
        Match(m, "output_filename", r.Filename);
        Require(m.GetProperty("input_bytes").GetInt64() == Size && m.GetProperty("output_bytes").GetInt64() == bin.Length,
            "Manifest length");
        Identity(m, r);
        Verify(m.GetProperty("independent_verification"), r, hash);
        var provenance = m.GetProperty("provenance");
        Match(provenance, "source_commit", Revision);
        Match(provenance, "release_tag", ToolkitTag);
        Match(provenance, "release_manifest_sha256", ManifestHash);
        return new(r, bin.Length, hash, text);
    }
}
