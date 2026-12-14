using System.Diagnostics;
using System.IO;
using System.Text.Json;
using Z8.Backend;

internal static partial class Program
{
    static string Base => Environment.GetEnvironmentVariable("CANDIDATE")!;
    static Configuration Bundle => Configuration.At(Base);
    static string Digest(string path) { using var f=File.OpenRead(path);return Release.Hash(f); }
    static string Batch => Path.GetFileName(Review);
    static string Archive => Environment.GetEnvironmentVariable("CANDIDATE_SHA")!;
    static string Backend => Digest(typeof(Pipeline).Assembly.Location);
    static string Builder => Digest(typeof(Z8.MainWindow).Assembly.Location);
    static string Root => Environment.GetEnvironmentVariable("Z8_TEST_ROOT")!;
    static string Review => Environment.GetEnvironmentVariable("Z8_REVIEW")!;
    static string InputPath => Path.Combine(Root,"Z_8_0311.bin");
    static JsonElement Reference => JsonDocument.Parse(File.ReadAllBytes(Path.Combine(AppContext.BaseDirectory,"reference-values.json"))).RootElement;
    static void Assert(bool ok, string label)
    {
        if (!ok) throw new Exception("FAIL " + label);
        Console.WriteLine("PASS " + label);
    }
    [STAThread]
    static int Main(string[] args)
    {
        Console.OutputEncoding = System.Text.Encoding.UTF8;
        try
        {
            Console.WriteLine($"{Batch} {args.Single()} ZIP={Archive} .NET={Environment.Version} OS={Environment.OSVersion.Version}");
            foreach(var item in new[]{typeof(Pipeline).Assembly,typeof(Z8.MainWindow).Assembly})
            {
                string file=Path.GetFileName(item.Location);
                string hash=Digest(item.Location);
                Assert(hash==Digest(Path.Combine(Base,file)), $"loaded {file} {hash}");
            }
            switch (args.Single())
            {
                case "external": Host().GetAwaiter().GetResult(); break;
                case "matrix": Matrix().GetAwaiter().GetResult(); break;
                case "window": return WindowsTest();
                case "pages": return Pages(false);
                case "pages96": return Pages(true);
                case "negative": Negative().GetAwaiter().GetResult(); break;
                default: throw new ArgumentException("mode");
            }
            return 0;
        }
        catch(Exception e) { Console.Error.WriteLine(e); return 1; }
    }

    static async Task<JsonElement> Independent(string dest, int mask)
    {
        var info = new ProcessStartInfo(Environment.GetEnvironmentVariable("CLI_PYTHON")!) {
            UseShellExecute=false, RedirectStandardOutput=true, RedirectStandardError=true, CreateNoWindow=true
        };
        foreach(string arg in new[]{"-E","-s","-B","-X","utf8",Path.Combine(AppContext.BaseDirectory,"independent.py"),dest,mask.ToString()})
            info.ArgumentList.Add(arg);
        using var p = Process.Start(info)!;
        var output = p.StandardOutput.ReadToEndAsync();
        var error = p.StandardError.ReadToEndAsync();
        using var deadline=new CancellationTokenSource(TimeSpan.FromMinutes(32));
        try { await p.WaitForExitAsync(deadline.Token); }
        catch { if(!p.HasExited)p.Kill(true); throw; }
        if(p.ExitCode!=0) throw new Exception(await error);
        return JsonDocument.Parse(await output).RootElement;
    }
    static void ReleaseFiles(string dir, string bin)
    {
        foreach(string file in new[]{bin, "manifest.json","SHA256SUMS.txt"}) File.Delete(Path.Combine(dir,file));
        Directory.Delete(dir);
    }
    static bool Equal(string a,string b)
    {
        using var left=File.OpenRead(a);
        using var right=File.OpenRead(b);
        if(left.Length!=right.Length)return false;
        byte[] x=new byte[1024*1024],y=new byte[x.Length];
        while(left.Position<left.Length)
        {
            int length=left.ReadAtLeast(x,x.Length,false);
            right.ReadExactly(y.AsSpan(0,length));
            if(!x.AsSpan(0,length).SequenceEqual(y.AsSpan(0,length)))return false;
        }
        return true;
    }
    static async Task CompareSmoke(string dir,string id)
    {
        string cli=Path.Combine(Root,"独立 CLI "+id);
        var independent=await Independent(cli,0);
        var expected=Reference.GetProperty("smoke").GetProperty("expected_bin_sha256").GetString();
        var r=new Request(InputPath,15,"04.09","p0",dir);
        string hash=Digest(Path.Combine(dir,r.Filename));
        var read=await Pipeline.Readback(dir,r,hash,default);
        var m=Release.Parse(read.Manifest);
        bool Same(string f)=>Equal(Path.Combine(dir,f),Path.Combine(cli,f));
        var data=new{batch=Batch, zip=Archive, loadedBuilder=Builder, loadedBackend=Backend,
            gui=new{features=m.GetProperty("features"), identity=m.GetProperty("output_identity"),sha256=hash,
                stages=new[]{"COMPATIBLE",m.GetProperty("status").GetString(),m.GetProperty("independent_verification").GetProperty("status").GetString(),"READBACK_OK"},
                sums=Digest(Path.Combine(dir,"SHA256SUMS.txt")),manifest=Digest(Path.Combine(dir,"manifest.json"))},
            cli=independent, expected, bytes=read.Bytes, binaryByteEqual=Same(r.Filename),
            checksumByteEqual=Same("SHA256SUMS.txt"),manifestByteEqual=Same("manifest.json")};
        File.WriteAllText(Path.Combine(Review,"smoke.json"),JsonSerializer.Serialize(data,new JsonSerializerOptions{WriteIndented=true}));
        Assert(hash==expected && independent.GetProperty("sha256").GetString()==hash && data.binaryByteEqual
            && data.checksumByteEqual && data.manifestByteEqual && read.Bytes==99051117,
            id+" 04.09.p0 GUI vs CLI vs reference "+hash+" bin/sums/manifest byte-equal");
        ReleaseFiles(cli,r.Filename);
    }

    static async Task Matrix()
    {
        var runner = new Pipeline(Bundle);
        var release = await runner.SetupAsync(default);
        Assert(release.Members == Release.FileCount && release.Commit == Release.Revision, "release / runtime");
        var work=Directory.CreateDirectory(Path.Combine(Root,"matrix")).FullName;
        var list = new List<object>();
        var matrix=Reference.GetProperty("offline_matrix");
        foreach(var c in matrix.GetProperty("cases").EnumerateArray())
        {
            int mask=c.GetProperty("mask").GetInt32();
            var expected=c.GetProperty("expected_bin_sha256").GetString();
            string gui=Path.Combine(work,"生产 管线 "+mask), cli=Path.Combine(work,"独立 CLI "+mask);
            var r=new Request(InputPath,mask,matrix.GetProperty("version").GetString()!,matrix.GetProperty("tag").GetString()!,gui);
            var phases=new List<Phase>();
            var procs=new HashSet<int>();
            var clock=Stopwatch.StartNew();
            Console.WriteLine($"mask={mask:D2} begin");
            var a=runner.BuildAsync(r, x=>{Console.WriteLine($"  {x.Phase} {(x.ProcessId==null?"start":"process")} {clock.ElapsedMilliseconds}ms");if(x.ProcessId is int pid)procs.Add(pid);else phases.Add(x.Phase);}, default);
            var b=Independent(cli,mask);
            await Task.WhenAll(a,b);
            var done=await a;
            if(done.Failure is {} fail){ Console.WriteLine($"FAIL {fail.Step} remains={fail.Remains.Length}");throw fail.Cause; }
            var result=done.Result!;
            var reference=await b;
            bool Same(string f) => Equal(Path.Combine(gui,f),Path.Combine(cli,f));
            bool bin=Same(r.Filename), sums=Same("SHA256SUMS.txt"), manifest=Same("manifest.json");
            var m=JsonDocument.Parse(result.Manifest).RootElement;
            int sources=m.GetProperty("source_hashes").EnumerateObject().Count();
            var names=m.GetProperty("features").EnumerateArray().Select(id=>id.GetString()).ToArray();
            bool pass=bin && sums && manifest && phases.SequenceEqual(Enum.GetValues<Phase>()) && procs.Count==3
                && expected==result.Hash && expected==reference.GetProperty("sha256").GetString()
                && names.SequenceEqual(c.GetProperty("features").EnumerateArray().Select(id=>id.GetString()));
            list.Add(new{ batch=Batch, zip=Archive, loadedBackend=Backend, mask, gui=new{features=names,
                sums=Digest(Path.Combine(gui,"SHA256SUMS.txt")),manifest=Digest(Path.Combine(gui,"manifest.json")),identity=m.GetProperty("output_identity").GetString(),
                stages=new[]{"COMPATIBLE",m.GetProperty("status").GetString(),m.GetProperty("independent_verification").GetProperty("status").GetString(),"READBACK_OK"},
                sha256=result.Hash}, cli=reference, expected, bytes=result.Bytes,
                binaryByteEqual=bin, checksumByteEqual=sums, manifestByteEqual=manifest, sourceHashes=sources, pass });
            File.WriteAllText(Path.Combine(Review,"matrix.json"),JsonSerializer.Serialize(list,new JsonSerializerOptions{WriteIndented=true}));
            Assert(pass,$"mask={mask:D2} sha256={result.Hash} bin/sums/manifest byte-equal");
            ReleaseFiles(gui,r.Filename);
            ReleaseFiles(cli,r.Filename);
        }
        Directory.Delete(work);
        Assert(list.Count==15,"15 combinations");
    }
}
