using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using Z8;
using Z8.Backend;

internal static partial class Program
{
    static int WindowsTest()
    {
        var app=new App(false);
        app.InitializeComponent();
        app.ShutdownMode=ShutdownMode.OnExplicitShutdown;
        app.DispatcherUnhandledException+=(_,e)=>{Console.Error.WriteLine(e.Exception);e.Handled=true;app.Shutdown(1);};
        app.Startup+=async (_,_)=>{
            try
            {
                App.Theme(1); I18n.LanguagePreference=1;
                await InspectionRecovery();
                await ReviewWindow();
                app.Shutdown(0);
            }
            catch(Exception e){ Console.Error.WriteLine(e);app.Shutdown(1); }
        };
        return app.Run();
    }

    static IEnumerable<FrameworkElement> Visible(DependencyObject root)
    {
        if(root is FrameworkElement e) { if(!e.IsVisible)yield break;yield return e; }
        for(int i=0;i<VisualTreeHelper.GetChildrenCount(root);i++)
            foreach(var child in Visible(VisualTreeHelper.GetChild(root,i))) yield return child;
    }
    static async Task Until(Func<bool> predicate,string message,int seconds=60)
    {
        var watch=Stopwatch.StartNew();
        while(!predicate())
        {
            if(watch.Elapsed.TotalSeconds>seconds)throw new TimeoutException(message);
            await Task.Delay(75);
        }
    }

    [DllImport("user32.dll")] static extern IntPtr GetLastActivePopup(IntPtr owner);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hwnd,uint msg,IntPtr w,IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window,out int process);

    // Restrict UI automation to the picker belonging to this WPF test window.
    static async Task Choose(IntPtr owner,string path,int? target=null)
    {
        IntPtr dlg=IntPtr.Zero;
        await Until(()=>{dlg=GetLastActivePopup(owner);return dlg!=owner && dlg!=0;}, "native picker",15);
        GetWindowThreadProcessId(dlg,out int pid);
        if(pid!=(target??Environment.ProcessId)) throw new Exception("picker owner");
        try
        {
            await Task.Delay(600);
            var dialog=AutomationElement.FromHandle(dlg);
            var edits=dialog.FindAll(TreeScope.Descendants,new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Edit))
                .Cast<AutomationElement>().ToArray();
            var edit=edits.First(e=>e.Current.AutomationId=="1148" || e.Current.AutomationId=="1152");
            edit.SetFocus();
            ((ValuePattern)edit.GetCurrentPattern(ValuePattern.Pattern)).SetValue(path);
            await Task.Delay(250);
            PostMessage(dlg,0x111,1,0); // WM_COMMAND, IDOK
            if (Directory.Exists(path))
            {
                await Task.Delay(1000);
                if (IsWindowVisible(dlg) && GetLastActivePopup(owner)==dlg)PostMessage(dlg,0x111,1,0);
            }
            await Until(()=>!IsWindowVisible(dlg),"picker closed",8);
        }
        finally { if(GetLastActivePopup(owner)==dlg)PostMessage(dlg,0x10,0,0); }
    }

    static void Drop(MainWindow w,string path)
    {
        var obj=new DataObject(DataFormats.FileDrop,new[]{path});
        var args=(DragEventArgs)Activator.CreateInstance(typeof(DragEventArgs),BindingFlags.Instance|BindingFlags.NonPublic,
            null,new object[]{obj,DragDropKeyStates.None,DragDropEffects.Copy,w.FileZone,new Point(25,25)},null)!;
        args.RoutedEvent=DragDrop.DropEvent;
        w.FileZone.RaiseEvent(args);
    }
    static bool InExplorer(string path)
    {
        dynamic shell=Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application")!)!;
        foreach(dynamic window in shell.Windows())
        {
            try
            {
                if(Uri.TryCreate((string)window.LocationURL,UriKind.Absolute,out Uri? url) && url.IsFile &&
                    string.Equals(url.LocalPath.TrimEnd('\\'),path,StringComparison.OrdinalIgnoreCase))
                {
                    window.Quit();
                    return true;
                }
            }
            catch(COMException) { }
        }
        return false;
    }

    static async Task InspectionRecovery()
    {
        // Exercise the file selection path before there is any output or confirmation.
        string? limit="probe";
        var w=new MainWindow(Bundle with {
            Deadline=name=>name==limit ? TimeSpan.FromMilliseconds(95):TimeSpan.FromMinutes(10)
        });
        w.Show();
        await Until(()=>!w.CheckingSetup,"startup probe timeout");
        await System.Windows.Threading.Dispatcher.Yield(System.Windows.Threading.DispatcherPriority.ApplicationIdle);
        w.UpdateLayout();
        Assert(!w.State.ToolkitOk && !w.Build.IsEnabled &&
            Visible(w).OfType<TextBlock>().Any(t=>t.Text.Contains("probe elapsed=") && t.Text.Contains("exited=True")),
            "startup probe timeout blocks build and confirms process exit");
        limit="patch.py --check";
        w.StartCheck(InputPath);
        await Until(()=>w.State.File==Input.Invalid,"preflight timeout");
        var error=w.State.Facts?.Error;
        Console.WriteLine("CONTROLLED 95ms preflight "+error?.Message);
        Assert(w.State.ToolkitOk && error is TimeoutException && error.Message.Contains("exited=True") &&
            error.Message.Contains("streams=RanToCompletion") && !w.Build.IsEnabled,"preflight exits, no hanging check");
        limit=null;
        w.StartCheck(InputPath);
        await Until(()=>w.State.File==Input.Valid && !w.CheckingSetup,"recovery");
        Assert(w.State.ToolkitOk && w.State.Facts?.Valid==true && !w.Build.IsEnabled,"same window recovers, still requires groups and folder");
        w.Close();
    }

    static async Task ReviewWindow()
    {
        string? timeout=null;
        bool cleanupFault=false;
        var w=new MainWindow(Bundle with {
            Deadline=name=>name==timeout?TimeSpan.FromMilliseconds(95):TimeSpan.FromMinutes(10),
            AfterMove=root=>{if(cleanupFault)File.WriteAllText(Path.Combine(root,"sentinel"),"keep");}
        });
        int active=0;
        var s=w.State;
        string dest=Path.Combine(Root,"窗口 审阅 "+Guid.NewGuid().ToString("N")[..6]);
        Directory.CreateDirectory(dest);
        string screenshots=Directory.CreateDirectory(Path.Combine(Review,"screenshots")).FullName;
        FrameworkElement Control(string id)=>Visible(w.Overlay.IsVisible?w.Overlay:w.Workspace)
            .FirstOrDefault(o=>AutomationProperties.GetAutomationId(o)==id)??throw new Exception("Missing control "+id);
        async Task Click(string id)
        {
            // InspectAsync may complete just before Draw's new templates have loaded.
            await System.Windows.Threading.Dispatcher.Yield(System.Windows.Threading.DispatcherPriority.ApplicationIdle);
            w.UpdateLayout();
            var c=Control(id);
            if(!c.IsEnabled)throw new Exception("Disabled "+id);
            if(c is CheckBox check)((IToggleProvider)new CheckBoxAutomationPeer(check)).Toggle();
            else ((IInvokeProvider)new ButtonAutomationPeer((Button)c)).Invoke();
            await Task.Delay(110);
        }
        async Task Snap(string name)
        {
            w.UpdateLayout();await Task.Delay(250);
            // Mask only local prefixes for review, after all assertions on real path text.
            var sensitive=Visible(w).OfType<TextBlock>().Where(t=>t.Text.Contains(Root)||t.Text.Contains(Base))
                .Select(t=>(Block:t,Original:t.Text)).ToArray();
            try
            {
                foreach(var (block,text) in sensitive)
                    block.Text=text.Replace(Root,"<TEST>").Replace(Base,"<APP>");
                w.UpdateLayout();await Task.Delay(180);
                Capture.Save(w,Path.Combine(screenshots,name+".png"));
            }
            finally {foreach(var (block,text) in sensitive)block.Text=text;}
        }
        async Task Picker(string id,string path)
        {
            var hwnd=new WindowInteropHelper(w).Handle;
            var action=Task.Run(()=>Choose(hwnd,path));
            await Click(id);
            await action;
        }
        async Task Confirm()
        {
            await Click("Build");
            Assert(!Control("Start").IsEnabled && s.Stage==Flow.Confirm,"confirmation required");
            if(!File.Exists(Path.Combine(screenshots,"risk-zh.png")))await Snap("risk-zh");
            await Click("Ack");await Click("Start");
        }
        async Task WaitForBuild(string target)
        {
            await Until(()=>active>0 || s.Stage is Flow.Failed or Flow.Success or Flow.Closed,target,120);
            if(active==0)throw new Exception(target+" ended at "+s.Stage,w.Latest?.Failure?.Cause);
        }
        w.Show();
        Assert(!w.Build.IsEnabled,"initially disabled");
        await Until(()=>s.ToolkitOk,"setup");
        await Picker("Pick",InputPath);
        await Until(()=>s.File==Input.Valid,"compatibility");
        Assert(s.Facts?.Hash==Pipeline.Stock && !w.Build.IsEnabled,"native file picker + compatibility");
        await Click("All");
        await Picker("Folder",dest);
        Assert(s.Folder==dest && w.Build.IsEnabled,"native folder picker + all groups");
        w.PageScroll.ScrollToTop();
        await Snap("main");
        w.ProcessEvent+=ev=>{ if(ev.Phase==Phase.Build && ev.ProcessId.HasValue) active=ev.ProcessId.Value; };
        foreach(var (phase,command) in new[]{(Phase.Input,"patch.py --check"),(Phase.Build,"patch.py"),(Phase.Verify,"verify.py")})
        {
            timeout=command;
            await Confirm();
            await Until(()=>s.Stage!=Flow.Running,"timeout "+command,150);
            var failure=w.Latest?.Failure??throw new Exception(command+" timeout expected");
            Console.WriteLine($"CONTROLLED 95ms {failure.Step} {failure.Cause.Message} remains={failure.Remains.Length}");
            Assert(failure.Cause is TimeoutException && failure.Step==phase && failure.Cause.Message.StartsWith(command+" ")
                && failure.Cause.Message.Contains("exited=True") && failure.Cause.Message.Contains("streams=RanToCompletion")
                && !Directory.Exists(s.Destination) && !failure.Cancelled && !w.Latest!.Blocked,"timeout "+command+" stopped");
            if(phase==Phase.Verify)
            {
                await Snap("timeout");
                string name=s.Filename+".unverified";
                string dir=Path.GetDirectoryName(failure.Remains.Single(f=>Path.GetFileName(f)==name))!;
                Assert(failure.Remains.Length==3 && failure.Remains.All(File.Exists),"verify timeout isolated, paths match disk");
                ReleaseFiles(dir,name);
                Directory.Delete(Path.GetDirectoryName(dir)!);
            }
            Assert(!Directory.EnumerateFileSystemEntries(dest).Any(),"temporary outputs accounted for");
            await Click("Close");
            Assert(w.Build.IsEnabled,"same window can retry");
        }
        timeout=null;active=0;
        await Confirm();
        await Until(()=>active>0 || s.Stage!=Flow.Running,"patch process");
        await Snap("building");
        await Until(()=>s.Stage!=Flow.Running,"build",600);
        if(w.Latest!.Failure is {} error)throw error.Cause;
        string hash=w.Latest.Result!.Hash;
        Assert(s.Stage==Flow.Success && hash==Reference.GetProperty("smoke").GetProperty("expected_bin_sha256").GetString(),
            "real WPF 04.09.p0 / "+hash);
        await Snap("success");
        Assert(w.Latest.Result.Bytes==Pipeline.Size && w.Latest.CleanupWarning==null,"same window recovered after three timeouts");
        await CompareSmoke(s.Destination,"window");
        var priorClipboard=Clipboard.GetDataObject();
        try {
            await Click("Copy");
            await Until(()=>((Button)Control("Copy")).Content as string==I18n.T("Copied"),"copy");
            Assert(Clipboard.GetText()==hash,"system clipboard equals verified SHA-256");
        } finally {
            if(Clipboard.GetText()==hash){
                if(priorClipboard==null)Clipboard.Clear();
                else Clipboard.SetDataObject(priorClipboard,true);
            }
        }
        await Click("Manifest");
        await Until(()=>Visible(w.Overlay).OfType<TextBox>().Any(),"manifest");
        Assert(((TextBox)Control("Json")).Text.Replace("\r\n","\n")==w.Latest.Result.Manifest.Replace("\r\n","\n"),
            "manifest viewer equals disk");
        await Click("Manifest");await Task.Delay(500);
        await Click("Reveal");
        await Until(()=>InExplorer(s.Destination),"Explorer",15);
        Assert(true,"Explorer opened verified directory");
        var sums=Path.Combine(s.Destination,"SHA256SUMS.txt");
        var originalSums=File.ReadAllBytes(sums);
        File.AppendAllText(sums,"invalid");
        await Click("Copy");
        await Until(()=>w.Latest==null && w.Overlay.IsVisible,"stale result blocked");
        Assert(s.Stage!=Flow.Success,"modified result invalidates success and copy");
        File.WriteAllBytes(sums,originalSums);
        await Click("Close");
        await Confirm();
        await Until(()=>s.Stage==Flow.Failed,"existing destination");
        Assert(w.Latest?.Failure?.Cause is OutputExistsException && Visible(w.Overlay).OfType<TextBlock>().Any(t=>t.Text.Contains(s.Destination)),"existing output rejected");
        await Snap("failure");
        await Click("Close");
        string prior=s.Destination;
        string filename=s.Filename;
        ((TextBox)Control("Tag")).Text="p1";
        cleanupFault=true;
        await Confirm();
        await Until(()=>s.Stage!=Flow.Running,"cleanup warning",180);
        if(w.Latest?.Failure!=null)throw w.Latest.Failure.Cause;
        string temp=w.Latest!.CleanupWarning!;
        string sentinel=Path.Combine(temp,"sentinel");
        Assert(s.Stage==Flow.Success && File.Exists(Path.Combine(s.Destination,s.Filename)) &&
            File.ReadAllText(sentinel)=="keep" && Visible(w.Overlay).OfType<TextBlock>().Any(t=>t.Text.Contains(temp)),
            "committed output succeeds with visible cleanup warning and correct path");
        await Snap("cleanup");
        await Click("Done");
        File.Delete(sentinel);Directory.Delete(temp);
        ReleaseFiles(s.Destination,s.Filename);
        cleanupFault=false;
        active=0;
        await Confirm();
        await WaitForBuild("cancel target");
        using(var child=Process.GetProcessById(active))
        {
            await Click("Stop");
            await Until(()=>s.Stage==Flow.Cancelled,"cancel");
            Assert(child.HasExited && !Path.Exists(s.Destination) && w.Latest?.Failure?.Remains.Length==0,
                "cancel button waits for patch.py and removes staging");
        }
        await Snap("cancelled");
        await Click("Close");
        string bad=Path.Combine(dest,"incomplete.bin");
        File.WriteAllText(bad,"invalid");
        Drop(w,InputPath);
        await Until(()=>s.File==Input.Checking && s.ToolkitOk,"input checking");
        await Task.Delay(180);
        Drop(w,bad);
        await Until(()=>s.File==Input.Invalid,"invalid input");
        await Task.Delay(900);
        Assert(s.PathName==bad && s.Facts?.LengthOk==false && !w.Build.IsEnabled,"WPF FileDrop replacement ignores late completion");
        w.PageScroll.ScrollToTop();await Snap("invalid");
        await Picker("Replace",InputPath);
        await Until(()=>s.File==Input.Valid,"replace");
        active=0;
        await Confirm();
        await WaitForBuild("Esc target");
        using(var child=Process.GetProcessById(active))
        {
            w.RaiseEvent(new KeyEventArgs(Keyboard.PrimaryDevice,PresentationSource.FromVisual(w)!,0,Key.Escape)
                {RoutedEvent=Keyboard.PreviewKeyDownEvent});
            await Until(()=>s.Stage==Flow.Cancelled,"escape");
            Assert(child.HasExited && !Path.Exists(s.Destination),"Esc waits for patch.py");
        }
        await Click("Close");
        active=0;
        await Confirm();
        await WaitForBuild("close target");
        using(var child=Process.GetProcessById(active))
        {
            w.Close();
            await Until(()=>!w.IsVisible,"close");
            Assert(child.HasExited && s.Stage==Flow.Cancelled && !Path.Exists(s.Destination),"close waits for patch.py");
        }
        using(var file=File.OpenRead(Path.Combine(prior,filename)))
            Assert(Release.Hash(file)==hash,"previous verified binary preserved");
        ReleaseFiles(prior,filename);
        File.Delete(bad);
        Directory.Delete(dest);

        foreach(var lang in new[]{1,2,0})
        {
            I18n.LanguagePreference=lang; App.Theme(lang==0?2:1);
            w=new MainWindow(Bundle with {Toolkit=Path.Combine(Base,"missing")});
            w.Width=lang==1?1100:740;
            w.Show();
            await Until(()=>!w.CheckingSetup,"startup gate");
            Drop(w,InputPath);
            await Until(()=>w.State.File==Input.Invalid && !w.CheckingSetup,"toolkit gate");
            Assert(w.State.Facts?.HashOk==true && !w.State.ToolkitOk && !w.Build.IsEnabled &&
                Visible(w).OfType<TextBlock>().Any(t=>t.Text==I18n.T("SetupIssue")),
                $"locale={lang} missing toolkit blocks matching stock, localized recovery");
            w.PageScroll.ScrollToTop();
            await Snap(new[]{"missing-en-dark","no-toolkit","missing-tw"}[lang]);
            w.Close();
            if(lang==1)continue;
            w=new MainWindow(Bundle);
            w.Width=860;
            w.Show();
            await Until(()=>w.State.ToolkitOk,"localized startup");
            Drop(w,InputPath);
            await Until(()=>w.State.File==Input.Valid,"localized compatibility");
            w.State.Folder=Root;
            await Click("All");
            await Click("Build");
            Assert(!Control("Start").IsEnabled && w.State.Stage==Flow.Confirm &&
                ((Button)Control("Start")).Content as string == I18n.T("Start Build"),$"locale={lang} risk gate");
            await Snap(lang==0?"risk-en":"risk-tw");
            await Click("Cancel");
            w.Close();
        }
    }
}
