using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace Z8.Backend;

public sealed record Configuration(string Python, string Toolkit)
{
    public static Configuration Local => At(AppContext.BaseDirectory);
    internal static Configuration At(string root) => new(Path.Combine(root, "runtime", "python.exe"), Path.Combine(root, "toolkit"));
    internal Func<string,TimeSpan>? Deadline { get; init; }
    internal Action<string>? BeforeLaunch { get; init; }
    internal Action<string>? AfterMove { get; init; }
}

public sealed record Release(string Tag, string Commit, int Members)
{
    public const string ManifestHash = BuildIdentity.Manifest;
    public const string CatalogHash = BuildIdentity.Catalog;
    public const string Revision = BuildIdentity.Commit;
    public const string ToolkitTag = BuildIdentity.Tag;
    public const int FileCount = BuildIdentity.Files;
    const string Manifest = "release-manifest.json";

    internal static string Hash(Stream stream) => Convert.ToHexStringLower(SHA256.HashData(stream));
    internal static void Require(bool ok, string field)
    {
        if (!ok) throw new InvalidDataException(field);
    }
    internal static void LocalPath(string path, bool output = false)
    {
        Require(!string.IsNullOrWhiteSpace(path) && Path.IsPathFullyQualified(path)
            && char.IsAsciiLetter(path[0]) && path[1] == ':' && path[2] == '\\'
            && !path[2..].Contains(':') && Path.GetFullPath(path) == path, "Local path");
        var drive = new DriveInfo(path[..3]).DriveType;
        Require(drive == DriveType.Fixed || (!output && drive == DriveType.Removable), "Local drive");
        for (var p = path; p != null; p = Path.GetDirectoryName(p))
            Require(!File.GetAttributes(p).HasFlag(FileAttributes.ReparsePoint), "Reparse point");
    }
    internal static JsonElement Parse(string text)
    {
        using var doc = JsonDocument.Parse(text, new JsonDocumentOptions { AllowDuplicateProperties = false });
        Require(doc.RootElement.ValueKind == JsonValueKind.Object, "JSON object");
        return doc.RootElement.Clone();
    }
    static HashSet<string> MembersAt(string root, CancellationToken ct)
    {
        LocalPath(root);
        var actual = new HashSet<string>(StringComparer.Ordinal);
        void Visit(string dir)
        {
            foreach (string path in Directory.EnumerateFileSystemEntries(dir))
            {
                ct.ThrowIfCancellationRequested();
                var attrs = File.GetAttributes(path);
                Require(!attrs.HasFlag(FileAttributes.ReparsePoint), "Toolkit link");
                if (attrs.HasFlag(FileAttributes.Directory)) Visit(path);
                else actual.Add(Path.GetRelativePath(root, path).Replace('\\','/'));
            }
        }
        Visit(root);
        return actual;
    }

    internal static Release Validate(Configuration config, CancellationToken ct)
    {
        string root = config.Toolkit;
        var actual = MembersAt(root, ct);
        Require(actual.Remove(Manifest), Manifest);
        var manifestPath = Path.Combine(root, Manifest);
        Require(new FileInfo(manifestPath).Length < 1024*1024, Manifest);
        var raw = File.ReadAllBytes(manifestPath);
        Require(Convert.ToHexStringLower(SHA256.HashData(raw)) == ManifestHash, Manifest);
        var record = Parse(Encoding.UTF8.GetString(raw));
        string tag = record.GetProperty("tag").GetString()!, commit = record.GetProperty("source_commit").GetString()!;
        Require(tag == ToolkitTag && commit == Revision && record.GetProperty("schema").GetInt32() == 2, "Release");
        var files = record.GetProperty("files");
        Require(actual.Count == FileCount && actual.SetEquals(files.EnumerateObject().Select(p => p.Name)), "Toolkit members");
        foreach (var entry in files.EnumerateObject())
        {
            ct.ThrowIfCancellationRequested();
            using var file = File.OpenRead(Path.Combine(root, entry.Name));
            Require(file.Length == entry.Value.GetProperty("bytes").GetInt64()
                    && Hash(file) == entry.Value.GetProperty("sha256").GetString(), entry.Name);
        }
        Require(files.GetProperty("resources/gui-catalog.json").GetProperty("sha256").GetString() == CatalogHash,
            "Feature catalog");
        string runtime = Path.GetDirectoryName(config.Python)!;
        Require(config.Python == Path.Combine(runtime, "python.exe"), "python.exe");
        var paths = MembersAt(runtime, ct);
        using var resource = typeof(Release).Assembly.GetManifestResourceStream("Z8.Runtime")!;
        var pinned = JsonSerializer.Deserialize<Dictionary<string,string>>(resource)!;
        foreach (var (name, digest) in pinned)
        {
            ct.ThrowIfCancellationRequested();
            Require(paths.Remove(name), "runtime/" + name);
            using var file = File.OpenRead(Path.Combine(runtime, name));
            Require(Hash(file) == digest, "runtime/" + name);
        }
        Require(paths.Count == 0, "Unexpected runtime file");
        Require(Path.GetFullPath(Path.Combine(runtime, @"..\toolkit")) == root, "toolkit");
        return new(tag, commit, actual.Count);
    }
}

public sealed class SetupException(string message, Exception cause) : Exception(message, cause);
