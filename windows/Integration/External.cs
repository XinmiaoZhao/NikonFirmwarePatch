using System.Diagnostics;
using System.IO;
using System.Windows.Automation;

internal static partial class Program
{
    // Additional process-scoped runtime test. No machine installation, registry change or VM.
    static async Task Host()
    {
        string privateDotnet=Directory.CreateDirectory(Path.Combine(Root,"dotnet")).FullName;
        string shots=Directory.CreateDirectory(Path.Combine(Review,"screenshots")).FullName;
        string version=Environment.Version.ToString();
        void AddFolder(string rel)
        {
            string source=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"dotnet",rel,version);
            string target=Directory.CreateDirectory(Path.Combine(privateDotnet,rel,version)).FullName;
            foreach(string file in Directory.EnumerateFiles(source,"*",SearchOption.AllDirectories))
            {
                string dest=Path.Combine(target,Path.GetRelativePath(source,file));
                Directory.CreateDirectory(Path.GetDirectoryName(dest)!);
                File.Copy(file,dest);
            }
            Console.WriteLine("Test root added "+rel+" "+version);
        }
        AddFolder(@"host\fxr");
        AddFolder(@"shared\Microsoft.NETCore.App");
        string dir=Base;
        string dest=Directory.CreateDirectory(Path.Combine(Root,"导出")).FullName;
        async Task Exercise(string mode)
        {
            var info=new ProcessStartInfo(Path.Combine(dir,"Z8.Builder.exe")) {
                UseShellExecute=false, WorkingDirectory=Root, RedirectStandardError=mode=="core-only"
            };
            bool poison=mode is "moved" or "no-python" or "modified";
            foreach(var k in info.Environment.Keys.Where(k=>k.StartsWith("DOTNET_")||k.StartsWith("Z8_")
                || k.StartsWith("PYTHON") || k.StartsWith("CLI_") || k=="LIBCAPSTONE_PATH").ToArray())
                info.Environment.Remove(k);
            if(mode is "core-only" or "desktop")
            {
                info.Environment["DOTNET_ROOT_X64"]=privateDotnet;
                info.Environment["DOTNET_ROOT"]=privateDotnet;
                info.Environment["DOTNET_MULTILEVEL_LOOKUP"]="0";
            }
            info.Environment["PATH"]=Environment.SystemDirectory;
            if(poison)
            {
                info.Environment["Z8_TOOLKIT"]=Path.Combine(Root,"invalid");
                info.Environment["Z8_PYTHON"]=Path.Combine(Root,"wrong.exe");
                info.Environment["PYTHONHOME"]=Path.Combine(Root,"other");
                var cap=Path.Combine(Environment.GetEnvironmentVariable("WRONG_CAP")!,"runtime","packages");
                info.Environment["PYTHONPATH"]=cap;
                info.Environment["LIBCAPSTONE_PATH"]=Path.Combine(cap,"capstone","lib");
                info.Environment["PATH"]=Path.GetDirectoryName(Environment.GetEnvironmentVariable("CLI_PYTHON")!)+";"+Environment.SystemDirectory;
            }
            Console.WriteLine($"Launch {mode} poisoned={poison} apphost={Digest(info.FileName)}");
            using var app=Process.Start(info)!;
            var diagnostic=mode=="core-only"?app.StandardError.ReadToEndAsync():null;
            try
            {
                IntPtr hwnd=0;
                await Until(()=>{app.Refresh(); if(app.HasExited)throw new Exception("early exit "+app.ExitCode);
                    hwnd=app.MainWindowHandle;return hwnd!=0;},mode+" window",45);
                await Task.Delay(1000);
                var window=AutomationElement.FromHandle(hwnd);
                AutomationElement? Find(string id)=>window.FindFirst(TreeScope.Descendants,
                    new PropertyCondition(AutomationElement.AutomationIdProperty,id));
                void CaptureHost(string name)=>Capture.Save(hwnd,Path.Combine(shots,name+".png"));
                if(mode=="core-only")
                {
                    var text=string.Join(" ",window.FindAll(TreeScope.Descendants,Condition.TrueCondition)
                        .Cast<AutomationElement>().Select(e=>e.Current.Name));
                    CaptureHost(mode);
                    Assert(Find("Build")==null && text.Contains(".NET"),"host install prompt, no WPF");
                    app.CloseMainWindow();
                    await app.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(10));
                    string error=await diagnostic!.WaitAsync(TimeSpan.FromSeconds(5));
                    Console.WriteLine(error);
                    Assert(app.ExitCode!=0 && error.Contains("Microsoft.WindowsDesktop.App") &&
                        error.Contains("10.0.0") && error.Contains("x64"),"missing desktop runtime confirmed via host stderr");
                    return;
                }
                if(mode is "no-python" or "modified")
                {
                    await Until(()=>Find("Retry")!=null,mode+" rejection");
                    CaptureHost(mode);
                    Assert(Find("Build")?.Current.IsEnabled==false,mode+" rejected even with system interpreter on PATH");
                    return;
                }
                await Until(()=>{app.Refresh();return app.MainWindowTitle.Contains("v0.5.2");},mode+" setup");
                app.Refresh();
                string core=app.Modules.Cast<ProcessModule>().First(m=>m.ModuleName=="coreclr.dll").FileName;
                string desktop=app.Modules.Cast<ProcessModule>().First(m=>m.ModuleName!.Equals("PresentationFramework.dll",StringComparison.OrdinalIgnoreCase)).FileName;
                Console.WriteLine("CLR "+FileVersionInfo.GetVersionInfo(core).ProductVersion+" Desktop "+FileVersionInfo.GetVersionInfo(desktop).ProductVersion);
                if(mode=="desktop")
                    Assert(core.StartsWith(privateDotnet) && desktop.StartsWith(privateDotnet) &&
                        !Directory.Exists(Path.Combine(privateDotnet,"sdk")),"loaded Core and WPF from test root without an SDK");
                Assert(Find("Pick")!=null && Find("Retry")==null,mode+" toolkit ready");
                if(mode!="desktop"){CaptureHost(mode);return;}
                async Task Press(string id)
                {
                    var button=Find(id)??throw new Exception("UIA missing "+id);
                    ((InvokePattern)button.GetCurrentPattern(InvokePattern.Pattern)).Invoke();
                    await Task.Delay(300);
                }
                async Task Pick(string id,string path)
                {
                    var dialog=Task.Run(()=>Choose(hwnd,path,app.Id));
                    await Press(id);
                    await dialog;
                }
                await Pick("Pick",InputPath);
                await Until(()=>Find("Replace")!=null,"file selected");
                await Press("All");
                await Pick("Folder",dest);
                await Until(()=>Find("Build")?.Current.IsEnabled==true,"ready",100);
                await Press("Build");
                Assert(Find("Start")?.Current.IsEnabled==false,"external confirmation required");
                CaptureHost("risk");
                var ack=Find("Ack")!;
                ((TogglePattern)ack.GetCurrentPattern(TogglePattern.Pattern)).Toggle();
                await Until(()=>Find("Start")?.Current.IsEnabled==true,"ack");
                await Press("Start");
                await Until(()=>Find("Manifest")!=null || (Find("Stop")==null && Find("Log")!=null),"external build",200);
                await Task.Delay(500);
                CaptureHost("external-result");
                Assert(Find("Manifest")!=null,"EXE result actions");
                string output=Directory.GetDirectories(dest).Single();
                await CompareSmoke(output,"apphost");
                await Press("Done");
                ReleaseFiles(output,"Z_8_0409.bin");
            }
            finally
            {
                if(!app.HasExited)
                {
                    app.CloseMainWindow();
                    try { await app.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(10)); }
                    catch(TimeoutException) { if(!app.HasExited)app.Kill(true);throw; }
                }
                Console.WriteLine(mode+" exit="+app.ExitCode);
            }
        }
        await Exercise("core-only");
        AddFolder(@"shared\Microsoft.WindowsDesktop.App");
        await Exercise("desktop");
        await Exercise("normal");
        string moved=Path.Combine(Root,"移动 后");
        Directory.Move(dir,moved); dir=moved;
        await Exercise("moved");
        string py=Path.Combine(dir,"runtime","python.exe");
        string backup=Path.Combine(Root,"python.saved");
        File.Move(py,backup);
        try { await Exercise("no-python"); } finally {File.Move(backup,py);}
        string patch=Path.Combine(dir,"toolkit","patch.py");
        byte[] source=File.ReadAllBytes(patch);
        try {File.AppendAllText(patch," ");await Exercise("modified");}finally{File.WriteAllBytes(patch,source);}
    }
}
