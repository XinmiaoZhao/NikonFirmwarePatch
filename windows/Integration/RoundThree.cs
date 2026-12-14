using System.Diagnostics;
using System.IO;
using System.Text.Json;
using Z8.Backend;

internal static partial class Program
{
    static async Task RoundThree(Configuration config,string root)
    {
        async Task Reject(Configuration bad,string name)
        {
            try { await new Pipeline(bad).SetupAsync(default); }
            catch(SetupException ex) { Assert(true,name+" refused: "+ex.Message); return; }
            throw new Exception(name+" accepted");
        }
        async Task Probe(Configuration c,string expected)
        {
            var info=new ProcessStartInfo(c.Python){UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true};
            foreach(string arg in new[]{"-I","-B","-S","-X","utf8","-c",Tools.Probe})info.ArgumentList.Add(arg);
            info.Environment.Remove("LIBCAPSTONE_PATH");
            using var p=Process.Start(info)!;
            var output=p.StandardOutput.ReadToEndAsync();
            await p.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(60));
            var data=Release.Parse(await output);
            bool ok=true;
            try { Tools.CheckProbe(c,data); } catch(InvalidDataException e) {ok=false;Console.WriteLine(e.Message);}
            Assert(data.GetProperty("dist").GetString()==expected && ok==(expected=="5.0.7"),
                $"dist={expected} module={data.GetProperty("cap")} native={data.GetProperty("native")} " +
                $"py={data.GetProperty("py")} accepted={ok} dll={Digest(data.GetProperty("dll").GetString()!)}");
        }
        await Probe(config,"5.0.7");
        var alt=Configuration.At(Environment.GetEnvironmentVariable("WRONG_CAP")!);
        await Probe(alt,"5.0.9");
        Assert(File.Exists(Path.Combine(alt.Toolkit,"release-manifest.json")),"alternate suite has toolkit");
        await Reject(alt,"5.0.9 archive");
        var meta=Path.Combine(Base,"runtime","packages","capstone-5.0.7.dist-info","METADATA");
        var dll=Path.Combine(Base,"runtime","packages","capstone","lib","capstone.dll");
        // Only this test's fresh extraction is modified. Restore before continuing.
        foreach(string p in new[]{meta,dll,Path.Combine(Base,"runtime","python312._pth"),config.Python})
        {
            string saved=Path.Combine(root,"saved");
            File.Move(p,saved);
            try { await Reject(config,"missing "+Path.GetFileName(p)); }
            finally { File.Move(saved,p); }
        }
        var orig=File.ReadAllBytes(dll);
        try
        {
            using(var f=File.OpenWrite(dll))f.WriteByte((byte)(orig[0]^1));
            await Reject(config,"tampered capstone.dll");
        }
        finally {File.WriteAllBytes(dll,orig);}
        Assert((await new Pipeline(config).SetupAsync(default)).Members == Release.FileCount,"restored package");
        var r=new Request(InputPath,15,"04.09","p0",Path.Combine(root,"A2"));
        foreach(string kind in new[]{"before-start","empty-collision","foreign","child-race","replacement"})
        {
            using var cancel=new CancellationTokenSource();
            int starts=0;
            string? output=null;
            string[] files=[r.Filename,"SHA256SUMS.txt","manifest.json"];
            void Inject()
            {
                Directory.CreateDirectory(output!);
                foreach(string f in files)File.WriteAllText(Path.Combine(output!,f),"foreign");
            }
            var runner=new Pipeline(config with {BeforeLaunch=dir=>{
                output=dir;
                if(kind=="before-start")cancel.Cancel();
                if(kind=="empty-collision")Directory.CreateDirectory(dir);
                if(kind=="foreign"){Inject();cancel.Cancel();}
            }});
            var result=await runner.BuildAsync(r,x=>{
                if(x.Phase==Phase.Build && x.ProcessId!=null)
                {
                    starts++;
                    if(kind=="child-race"){Inject();cancel.Cancel();}
                }
                if(kind=="replacement" && x is {Phase:Phase.Verify,ProcessId:null})
                {
                    foreach(string f in files)File.Delete(Path.Combine(output!,f));
                    Inject();
                    cancel.Cancel();
                }
            },cancel.Token);
            if(output==null)throw result.Failure?.Cause ?? new Exception(kind);
            var failure=result.Failure??throw new Exception(kind);
            Assert(!Directory.Exists(r.Destination) && starts==(kind is "child-race" or "replacement"?1:0) &&
                failure.Cancelled==(kind!="empty-collision"),kind+" process count="+starts);
            string stage=Path.GetDirectoryName(output)!;
            if(kind=="before-start"){Assert(!Directory.Exists(stage)&&failure.Remains.Length==0,"prelaunch clean");continue;}
            if(kind=="empty-collision")Assert(failure.Remains.Contains(output) && Directory.Exists(output),"empty collision retained");
            else
            {
                Assert(files.All(f=>File.ReadAllText(Path.Combine(output,f))=="foreign" &&
                    failure.Remains.Contains(Path.Combine(output,f))),kind+" 3 foreign files preserved and reported");
                foreach(string f in files)File.Delete(Path.Combine(output,f));
            }
            Directory.Delete(output);
            Directory.Delete(stage);
        }
    }
}
