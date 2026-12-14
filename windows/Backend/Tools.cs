using System.Diagnostics;
using System.Text;
using System.Text.Json;
using static Z8.Backend.Release;

namespace Z8.Backend;

public sealed class ExitUnconfirmedException(string detail) : IOException(detail);

internal sealed class Tools(Configuration config)
{
    volatile string? blocked;
    public bool Blocked => blocked != null;

    internal const string Probe = """
        import sys, json, ctypes, importlib.metadata as md, capstone as c
        from fractions import Fraction
        buf = ctypes.create_unicode_buffer(32768)
        n = ctypes.windll.kernel32.GetModuleFileNameW(ctypes.c_void_p(c._cs._handle), buf, len(buf))
        if not 0 < n < len(buf):
            raise OSError("capstone.dll")
        print(json.dumps(dict(py=sys.version.split()[0], bits=ctypes.sizeof(ctypes.c_void_p)*8,
            cap=c.__version__, dist=md.version("capstone"), native=list(c.cs_version()[:2]),
            module=c.__file__, dll=buf.value, exe=sys.executable, paths=sys.path,
            fraction=str(Fraction(6, 4)), isolated=sys.flags.isolated, site="site" in sys.modules)))
        """;

    internal static void CheckProbe(Configuration config, JsonElement data)
    {
        var runtime = Path.GetDirectoryName(config.Python)!;
        var packages = Path.Combine(runtime, "packages");
        var cap = Path.Combine(packages, "capstone");
        string Value(string key) => data.GetProperty(key).GetString()!;
        bool Same(string a,string b) => Path.GetFullPath(a).Equals(b,StringComparison.OrdinalIgnoreCase);
        Require(Value("dist")=="5.0.7", "capstone distribution " + Value("dist"));
        Require(Value("fraction")=="3/2", "Python fractions");
        Require(Value("py")=="3.12.10" && data.GetProperty("bits").GetInt32()==64 && Value("cap")=="5.0.7"
            && data.GetProperty("native").EnumerateArray().Select(n=>n.GetInt32()).SequenceEqual([5,0]),
            "Python 3.12.10 x64 / capstone 5.0.7");
        Require(Same(Value("exe"),config.Python) && Same(Value("module"), Path.Combine(cap,"__init__.py"))
            && Same(Value("dll"),Path.Combine(cap,"lib","capstone.dll")), "Runtime paths");
        Require(data.GetProperty("isolated").GetInt32()==1 && !data.GetProperty("site").GetBoolean() &&
            data.GetProperty("paths").EnumerateArray().Select(p=>Path.GetFullPath(p.GetString()!))
                .SequenceEqual([Path.Combine(runtime,"python312.zip"),runtime,packages,config.Toolkit],
                    StringComparer.OrdinalIgnoreCase), "python312._pth");
    }

    public async Task<Release> CheckAsync(CancellationToken ct)
    {
        try
        {
            if (blocked != null) throw new ExitUnconfirmedException(blocked);
            var release = await Task.Run(() => Validate(config, ct), ct);
            CheckProbe(config, await Execute("probe", ["-c",Probe], ct, null));
            return release;
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            throw new SetupException(e.Message, e);
        }
    }

    public async Task<JsonElement> Run(string script, string[] args, CancellationToken ct, Action<int>? started = null)
    {
        await CheckAsync(ct);
        var command = args.Contains("--check") ? "patch.py --check" : script;
        return await Execute(command,[Path.Combine(config.Toolkit,script),..args],ct,started);
    }

    async Task<JsonElement> Execute(string command,string[] args,CancellationToken ct, Action<int>? started)
    {
        if (blocked != null) throw new ExitUnconfirmedException(blocked);
        var info = new ProcessStartInfo(config.Python)
        {
            WorkingDirectory = config.Toolkit, UseShellExecute = false, CreateNoWindow = true,
            StandardOutputEncoding = new UTF8Encoding(false,true), StandardErrorEncoding = Encoding.UTF8,
            RedirectStandardOutput = true, RedirectStandardError = true, RedirectStandardInput = true
        };
        foreach (var s in new[] { "-I","-S","-B","-X","utf8" }.Concat(args)) info.ArgumentList.Add(s);
        string runtime = Path.GetDirectoryName(config.Python)!;
        info.Environment["PATH"] = runtime + ";" + Environment.SystemDirectory;
        info.Environment["LIBCAPSTONE_PATH"] = Path.Combine(runtime,"packages","capstone","lib");
        TimeSpan limit = config.Deadline?.Invoke(command) ?? TimeSpan.FromMinutes(10);
        ct.ThrowIfCancellationRequested();
        var timer = Stopwatch.StartNew();
        using var child = Process.Start(info) ?? throw new IOException("Python");
        using var stop = CancellationTokenSource.CreateLinkedTokenSource(ct);
        stop.CancelAfter(limit);
        var stdout = child.StandardOutput.ReadToEndAsync();
        var stderr = child.StandardError.ReadToEndAsync();
        Task drains = Task.WhenAll(stdout,stderr);
        try
        {
            child.StandardInput.Close();
            started?.Invoke(child.Id);
            await child.WaitForExitAsync(stop.Token).ConfigureAwait(false);
            await drains.WaitAsync(stop.Token).ConfigureAwait(false);
        }
        catch (Exception ex)
        {
            // Prebuilt mode runs directly in the child. Bound even a stalled tree kill.
            var shutdown = Task.Run(async () => {
                try { if(!child.HasExited) child.Kill(entireProcessTree:true); }
                catch (Exception) { if(!child.HasExited) child.Kill(); }
                using var grace = new CancellationTokenSource(TimeSpan.FromSeconds(4));
                await child.WaitForExitAsync(grace.Token).ConfigureAwait(false);
            });
            try { await shutdown.WaitAsync(TimeSpan.FromSeconds(6)).ConfigureAwait(false); }
            catch (Exception) { /* decide from the process handle below */ }
            bool exited;
            try { exited=child.HasExited; } catch { exited=false; }
            try { await drains.WaitAsync(TimeSpan.FromSeconds(2)).ConfigureAwait(false); } catch { }
            string detail=$"{command} elapsed={timer.ElapsedMilliseconds}ms exited={exited} streams={drains.Status}";
            if (!exited)
            {
                blocked = detail + $" PID={child.Id}";
                throw new ExitUnconfirmedException(blocked);
            }
            if(ct.IsCancellationRequested) throw new OperationCanceledException(detail,ex,ct);
            if(stop.IsCancellationRequested) throw new TimeoutException(detail + $" exit={child.ExitCode}",ex);
            throw;
        }
        ct.ThrowIfCancellationRequested();
        if (child.ExitCode != 0)
            throw new InvalidDataException($"{command} ({child.ExitCode}) " + (await stderr).Trim().Split('\n').Last());
        return Parse(await stdout);
    }
}
