using System.Diagnostics;
using System.IO;
using System.Text;
using System.Text.Json;
using Z8.Backend;

internal static partial class Program
{
    static async Task Negative()
    {
        string root=Path.Combine(Root,"异常 测试 "+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(root);
        string missing=Path.Combine(root,"missing");
        var config=Bundle;
        await RoundThree(config,root);
        async Task Reject(Configuration c,string label)
        {
            try { await new Pipeline(c).SetupAsync(default); }
            catch(SetupException) { Assert(true,label); return; }
            throw new Exception("Accepted "+label);
        }
        await Reject(config with{Python=missing},"missing Python");
        if (Environment.GetEnvironmentVariable("Z8_NO_CAPSTONE") is string cleanPython)
        {
            Assert(File.Exists(cleanPython),"isolated interpreter exists");
            await Reject(config with{Python=cleanPython},"isolated Python without capstone");
        }
        await Reject(config with{Toolkit=missing},"missing toolkit");
        string kit=Path.Combine(root,"kit");
        foreach(string f in Directory.EnumerateFiles(config.Toolkit,"*",SearchOption.AllDirectories))
        {
            string dest=Path.Combine(kit,Path.GetRelativePath(config.Toolkit,f));
            Directory.CreateDirectory(Path.GetDirectoryName(dest)!);
            File.Copy(f,dest);
        }
        var copy=config with{Toolkit=kit};
        string manifest=Path.Combine(kit,"release-manifest.json");
        File.AppendAllText(manifest," ");
        await Reject(copy,"modified manifest itself");
        File.Copy(Path.Combine(config.Toolkit,"release-manifest.json"),manifest,true);
        string extra=Path.Combine(kit,"extra.txt");
        File.WriteAllText(extra,"unexpected");
        await Reject(copy,"extra file");
        File.Delete(extra);
        string patch=Path.Combine(kit,"patch.py");
        using(var f=File.OpenWrite(patch)) f.WriteByte(0);
        await Reject(copy,"modified patch.py same size");
        File.Delete(patch);
        await Reject(copy,"missing patch.py");
        foreach(string f in Directory.EnumerateFiles(config.Toolkit,"*",SearchOption.AllDirectories))
            File.Delete(Path.Combine(kit,Path.GetRelativePath(config.Toolkit,f)));
        foreach(string dir in Directory.GetDirectories(kit,"*",SearchOption.AllDirectories).OrderByDescending(d=>d.Length))
            Directory.Delete(dir);
        Directory.Delete(kit);

        var runner=new Pipeline(config);
        string bad=Path.Combine(root,"短 文件.bin");
        File.WriteAllText(bad,"invalid");
        Assert((await runner.InspectAsync(bad,default)) is {LengthOk:false,Hash:null,Valid:false},"wrong length / skipped hash");
        using(var stream=File.OpenWrite(bad))stream.SetLength(Pipeline.Size);
        Assert((await runner.InspectAsync(bad,default)) is {LengthOk:true,HashOk:false,Valid:false,Identity:null},"wrong digest / skipped CLI");
        using(var locked=File.Open(bad,FileMode.Open,FileAccess.Read,FileShare.None))
            Assert((await runner.InspectAsync(bad,default)).Error is IOException,"locked input");
        var r=new Request(InputPath,15,"04.09","p0",Path.Combine(root,"new result"));
        Assert((await runner.BuildAsync(r with {Input=bad},_=>{},default)).Failure?.Step==Phase.Input,
            "build rechecks invalidated input");
        File.Delete(bad);
        Assert((await runner.BuildAsync(r with {Mask=0},_=>{},default)).Failure?.Step==Phase.Input,"empty selection blocked");
        string line=Pipeline.Stock+"  "+r.Filename;
        bool Exact(string s)=>Pipeline.ExactSums(Encoding.UTF8.GetBytes(s),Pipeline.Stock,r.Filename);
        Assert(Exact(line+"\n") && Exact(line+"\r\n"),"only LF or CRLF");
        Assert(new[]{line,line+"\r",line+"\n\n",line.Replace("  "," ")+"\n",line+" \n",
            "\uFEFF"+line+"\n",line.ToUpperInvariant()+"\n",line+".tmp\n",line+"\nextra"}.All(s=>!Exact(s)),
            "reject 9 malformed checksum cases");
        bool Accepted(string[] features,string identity)
        {
            try { Pipeline.Identity(JsonSerializer.SerializeToElement(new{features,output_identity=identity}),r);return true; }
            catch(InvalidDataException) {return false;}
        }
        Assert(Accepted(r.Features.Reverse().ToArray(),r.Identity) && !Accepted([..r.Features,r.Features[0]],r.Identity)
            && !Accepted([r.Features[0],r.Features[0],r.Features[1],r.Features[2]],r.Identity)
            && !Accepted(r.Features,"04.09.p1"),"permutation OK, duplicates and wrong identity blocked");
        using(var cts=new CancellationTokenSource())
        {
            var launched=new TaskCompletionSource<int>(TaskCreationOptions.RunContinuationsAsynchronously);
            var run=runner.BuildAsync(r,x=>{ if(x.ProcessId is int pid)launched.TrySetResult(pid); },cts.Token);
            using var child=Process.GetProcessById(await launched.Task.WaitAsync(TimeSpan.FromSeconds(60)));
            bool busy=false;
            try {await runner.BuildAsync(r,_=>{},default);} catch(InvalidOperationException){busy=true;}
            cts.Cancel();
            Assert(busy && (await run).Failure is {Cancelled:true} && child.HasExited,"concurrent start rejected, input subprocess cancelled");
        }
        foreach(string kind in new[]{"verify-corrupt","readback-sums","locked","race","cancel-locked","extra"})
        {
            string? output=null;
            FileStream? locked=null;
            using var cancel=new CancellationTokenSource();
            void Inject(ProgressEvent evt)
            {
                if(evt.ProcessId!=null || evt.Phase!=(kind=="verify-corrupt"?Phase.Verify:Phase.Readback))return;
                output=Path.Combine(Directory.GetDirectories(root,".z8-*").Single(),"output");
                string bin=Path.Combine(output,r.Filename);
                switch(kind)
                {
                    case "verify-corrupt":
                        using(var f=File.Open(bin,FileMode.Open,FileAccess.ReadWrite))
                        {int first=f.ReadByte();f.Position=0;f.WriteByte((byte)(first^1));}
                        break;
                    case "readback-sums": File.AppendAllText(Path.Combine(output,"SHA256SUMS.txt"),"x"); break;
                    case "cancel-locked":
                    case "locked":
                        locked=File.Open(bin,FileMode.Open,FileAccess.Read,FileShare.None);
                        if(kind=="cancel-locked")cancel.Cancel();
                        break;
                    case "extra": File.WriteAllText(Path.Combine(output,"foreign.txt"),"untouched");break;
                    case "race": Directory.CreateDirectory(r.Destination);
                        File.WriteAllText(Path.Combine(r.Destination,"sentinel"),"untouched");break;
                }
            }
            var result=await runner.BuildAsync(r,Inject,cancel.Token);
            locked?.Dispose();
            var failure=result.Failure ?? throw new Exception("Unexpected success");
            if(output==null)throw failure.Cause;
            bool isLocked=kind is "locked" or "cancel-locked";
            var remains=Path.Combine(output,r.Filename+(isLocked?"":".unverified"));
            Assert(failure.Step==(kind=="verify-corrupt"?Phase.Verify:Phase.Readback) &&
                failure.Cancelled==(kind=="cancel-locked") && failure.Remains.Contains(remains) && File.Exists(remains)
                && result.Result==null && (kind=="race") == Directory.Exists(r.Destination),
                "injected "+kind+" / "+failure.Step+" / "+(isLocked?"locked .bin path reported":".bin.unverified"));
            if(kind=="race")Assert(failure.Cause is OutputExistsException && failure.Cause.Message==r.Destination,"export conflict names destination");
            if(kind=="race" || kind=="extra")
            {
                string sentinel=kind=="race"?Path.Combine(r.Destination,"sentinel"):Path.Combine(output,"foreign.txt");
                Assert(File.ReadAllText(sentinel)=="untouched","preserved "+kind+" sentinel");
                File.Delete(sentinel);
                if(kind=="race")Directory.Delete(r.Destination);
            }
            ReleaseFiles(output,Path.GetFileName(remains));
            Directory.Delete(Path.GetDirectoryName(output)!);
        }
        Directory.Delete(root);
        using var source=File.OpenRead(InputPath);
        Assert(Release.Hash(source)==Pipeline.Stock,"input unchanged");
    }
}
