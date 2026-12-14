using System.IO;
using System.Text.Json;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Z8;
using Z8.Backend;

internal static partial class Program
{
    [DllImport("user32.dll",SetLastError=true)]
    static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);

    static int Pages(bool logical)
    {
        // Scoped to this STA. No user or system DPI settings are modified.
        if(logical)Assert(SetThreadDpiAwarenessContext(new IntPtr(-1))!=IntPtr.Zero,"96 DPI test thread");
        var app=new App(false);
        app.InitializeComponent();
        app.ShutdownMode=ShutdownMode.OnExplicitShutdown;
        app.Startup+=async (_,_)=>{
            try {
                foreach(int lang in new[]{0,1,2})
                foreach(int theme in new[]{1,2})await LocalePages(lang,theme,logical);
                app.Shutdown(0);
            }catch(Exception e){Console.Error.WriteLine(e);app.Shutdown(1);}
        };
        return app.Run();
    }

    static async Task LocalePages(int lang,int theme,bool logical)
    {
        I18n.LanguagePreference=lang;
        App.Theme(theme);
        string name=I18n.Codes[lang]+"-"+(theme==1?"light":"dark");
        var w=new MainWindow(Bundle);
        var s=w.State;
        var folder=Directory.CreateDirectory(Path.Combine(Review,name)).FullName;
        var records=new List<object>();
        async Task Idle(){
            await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
            w.UpdateLayout();
        }
        FrameworkElement Find(string id)=>Visible(w.Overlay.IsVisible?w.Overlay:w.Workspace)
            .First(x=>AutomationProperties.GetAutomationId(x)==id);
        async Task Click(string id){
            await Idle();
            var c=Find(id);
            if(!c.IsEnabled)throw new InvalidOperationException(id);
            if(c is CheckBox check)((IToggleProvider)new CheckBoxAutomationPeer(check)).Toggle();
            else ((IInvokeProvider)new ButtonAutomationPeer((Button)c)).Invoke();
            await Task.Delay(95);await Idle();
        }
        TextBlock Text(DependencyObject scope,string value)=>Visible(scope).OfType<TextBlock>().First(t=>t.Text==value);
        async Task Align(ScrollViewer scroll,TextBlock title){
            await Idle();
            double y=title.TransformToAncestor(scroll).Transform(new Point()).Y;
            scroll.ScrollToVerticalOffset(scroll.VerticalOffset+y-28);
            await Idle();
        }
        async Task Shot(string page){
            await Idle();
            var masked=Visible(w).OfType<TextBlock>().Where(t=>t.Text.Contains(Root)||t.Text.Contains(Base))
                .Select(t=>(block:t,original:t.Text)).ToArray();
            try {
                foreach(var pair in masked)pair.block.Text=pair.original.Replace(Root,"<TEST>").Replace(Base,"<APP>");
                await Idle();await Task.Delay(95);
                var scope=w.Overlay.IsVisible?w.Overlay:w.Workspace;
                var labels=Visible(scope).OfType<TextBlock>().Where(t=>!string.IsNullOrWhiteSpace(t.Text)).ToList();
                var clipped=labels.Where(t=>t.ActualHeight<=0 || t.ActualWidth<=0 ||
                    (VisualTreeHelper.GetClip(t) is Geometry clip && (clip.Bounds.Height+1<t.ActualHeight || clip.Bounds.Width+1<t.ActualWidth)))
                    .Select(t=>t.Text).ToArray();
                var dpi=VisualTreeHelper.GetDpi(w.Root).PixelsPerInchX;
                // DWM reports physical frame bounds even on a DPI-virtualized thread.
                // Render the client at its measured WPF DPI to avoid mixing coordinates.
                var bitmap=new RenderTargetBitmap((int)Math.Round(w.Root.ActualWidth*dpi/96),
                    (int)Math.Round(w.Root.ActualHeight*dpi/96),dpi,dpi,PixelFormats.Pbgra32);
                var backdrop=new DrawingVisual();
                using(var dc=backdrop.RenderOpen())dc.DrawRectangle(w.Background,null,new Rect(w.Root.RenderSize));
                bitmap.Render(backdrop);
                bitmap.Render(w.Root);
                var encoder=new PngBitmapEncoder();
                encoder.Frames.Add(BitmapFrame.Create(bitmap));
                using(var output=File.Create(Path.Combine(folder,page+".png")))encoder.Save(output);
                Console.WriteLine($"client {name}/{page}.png {bitmap.PixelWidth}x{bitmap.PixelHeight} {labels.Count} labels");
                records.Add(new{page,dpi,language=I18n.Codes[lang],theme,labels=labels.Count,clipped,
                    detailOffset=w.DetailScroll.VerticalOffset,sheetOffset=w.SheetScroll.VerticalOffset,stage=s.Stage.ToString(),
                    w.Root.ActualWidth,w.Root.ActualHeight});
                File.WriteAllText(Path.Combine(folder,"pages.json"),JsonSerializer.Serialize(records,new JsonSerializerOptions{WriteIndented=true}));
                if(clipped.Length!=0)throw new Exception("Text clip "+page+" "+string.Join("/",clipped));
            }finally {foreach(var pair in masked)pair.block.Text=pair.original;}
        }
        void Limits(DependencyObject scope,int index){
            var limits=Catalog.Groups[index].Limits;
            var list=Visible(scope).OfType<TextBlock>().ToList();
            int last=-1;
            bool notes=false;
            foreach(var item in limits){
                if(item.Level=="note")notes=true;
                if(item.Level!=(notes?"note":"caution"))throw new Exception("limit order");
                var title=Text(scope,item.Title.Value);
                var detail=Text(scope,item.Detail.Value);
                int pos=list.IndexOf(title);
                if(pos<=last||list.IndexOf(detail)<=pos)throw new Exception("missing / misordered limit");
                last=list.IndexOf(detail);
                DependencyObject node=title;
                while(node is not Border)node=VisualTreeHelper.GetParent(node)??throw new Exception("border");
                if(((Border)node).Background!=Ui.B(notes?"Soft":"Warning"))throw new Exception("limit colour");
            }
            Assert(notes && limits[0].Level=="caution",name+" "+index+" warning before note, text and style OK");
        }
        w.Show();await Until(()=>s.ToolkitOk && !w.CheckingSetup,"startup");await Idle();
        double dpi=VisualTreeHelper.GetDpi(w.Root).PixelsPerInchX;
        Console.WriteLine($"{name} DPI={dpi} system={SystemParameters.ClientAreaAnimation}");
        Assert(logical?dpi==96:dpi>96,"measured DPI");
        Assert(s.Identity=="04.09.p0" && ((TextBox)Find("Version")).Text=="04.09" && ((TextBox)Find("Tag")).Text=="p0"
            && w.Title.Contains(Release.ToolkitTag) && !s.Reduced && App.Appearance==theme && I18n.Lang==lang,name+" defaults");
        Assert(!Visible(w.Header).OfType<TextBlock>().Any(t=>t.Text==I18n.T("Offline"))
            && w.ReleaseLabel.Text.Contains(Release.ToolkitTag) && w.ReleaseLabel.Text.Contains(Release.Revision[..12])
            && Math.Abs(w.ReleaseLabel.TranslatePoint(new Point(),w.Header).X)<1,name+" header aligned, no mode badge");
        await Shot("main");await Click("Settings");
        Text(w.Sheet,I18n.T("ReadyKit")+" · "+I18n.T("Offline"));
        await Shot("settings");await Click("Done");
        Drop(w,InputPath);await Until(()=>s.File==Input.Valid,"stock compatibility");await Idle();
        s.Folder=Directory.CreateDirectory(Path.Combine(Root,name)).FullName;
        await Click("All");Assert(w.Build.IsEnabled && s.Count==4,"all enabled");
        w.PageScroll.ScrollToEnd();await Idle();await Shot("export");
        await Click("Details2");await Click("Play");await Click("Jump3");
        var photo=Catalog.Groups[2];
        var retouch=photo.Includes.Single(t=>t["en"].Contains("In-camera retouch"));
        var hlg=photo.Limits.Single(t=>t.Title["en"].Contains("HLG D-Lighting"));
        var raw=Catalog.Groups[3];
        var c120=raw.Limits.Single(t=>t.Title["en"].Contains("C120 processing"));
        Assert(hlg.Level=="note" && c120.Level=="note" && c120.Detail.Value.Contains("4128×2752"),name+" HLG / C120 notes");
        Assert(w.Clock.Paused && w.Clock.Position==15.55,"photo key frame");
        await Click("Expand");await Shot("photo-zoom");await Click("Done");
        Limits(w.Detail,2);
        await Align(w.DetailScroll,Text(w.Detail,photo.Includes.First().Value));Text(w.Detail,retouch.Value);
        await Shot("photo-tools");
        await Align(w.DetailScroll,Text(w.Detail,hlg.Title.Value));await Shot("photo-hlg");
        var nx=photo.Limits.Single(t=>t.Title["en"].Contains("NX Studio") && t.Title["en"].Contains("HDR"));
        var aspect=photo.Limits.Single(t=>t.Title["en"].Contains("NX Studio") && t.Title["en"].Contains("stretch"));
        Assert(nx.Level=="caution" && aspect.Level=="note",name+" NX warnings");
        await Align(w.DetailScroll,Text(w.Detail,nx.Title.Value));await Shot("nx-hdr");
        await Align(w.DetailScroll,Text(w.Detail,aspect.Title.Value));await Shot("nx-preview");
        await Click("Details3");await Click("Play");await Click("Jump0");
        await Click("Expand");await Shot("raw-zoom");await Click("Done");
        Limits(w.Detail,3);await Align(w.DetailScroll,Text(w.Detail,raw.Limits[0].Title.Value));
        await Shot("raw-limits");
        var adobe=raw.Limits.Single(t=>t.Title["en"].Contains("Adobe"));
        Assert(adobe.Detail.Value.Contains("NX Studio") && raw.Docs.All(d=>d.Path!="docs/known-issues.md"),name+" C120 and common help");
        await Align(w.DetailScroll,Text(w.Detail,adobe.Title.Value));await Shot("raw-adobe");
        w.DetailScroll.ScrollToEnd();await Idle();await Shot("raw-docs");
        await Click("Build");
        Assert(!Find("Start").IsEnabled && s.Stage==Flow.Confirm,"acknowledgement required");
        await Shot("risk");await Click("Limits");Limits(w.Sheet,2);Limits(w.Sheet,3);
        await Align(w.SheetScroll,Text(w.Sheet,photo.Limits[0].Title.Value));await Shot("limits");
        await Align(w.SheetScroll,Text(w.Sheet,c120.Title.Value));await Shot("c120");
        await Click("Ack");await Click("Start");
        await Until(()=>s.StepIndex==1 || s.Stage!=Flow.Running,"build in progress");
        Assert(s.Stage==Flow.Running,"real progress");await Shot("progress");
        await Until(()=>s.Stage!=Flow.Running,"build",600);
        if(w.Latest?.Failure!=null)throw w.Latest.Failure.Cause;
        var expected=Reference.GetProperty("smoke").GetProperty("expected_bin_sha256").GetString();
        Assert(s.Stage==Flow.Success && w.Latest?.Result?.Hash==expected,name+" verified "+expected);
        await Shot("result");await Click("Done");
        ReleaseFiles(s.Destination,s.Filename);
        Directory.Delete(s.Folder);
        w.Close();Console.WriteLine("PASS pages "+name);
    }
}
