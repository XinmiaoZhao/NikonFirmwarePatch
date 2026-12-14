global using System.IO;
global using System.Windows;
global using System.Windows.Automation;
global using System.Windows.Controls;
global using System.Windows.Input;
global using System.Windows.Media;
global using System.Windows.Threading;
global using System.Diagnostics;
global using System.Text.Json;
global using System.Security.Cryptography;
global using Z8;
using Z8.Backend;
internal static partial class Program
{
    static string Candidate="",Log="",Ref="";
    static string Hash(string path)=>Convert.ToHexStringLower(SHA256.HashData(File.ReadAllBytes(path)));
    static void Check(bool ok,string text)
    {
        if(!ok)throw new Exception("FAIL "+text);
        Console.WriteLine("PASS "+text);
    }
    static async Task Wait(Func<bool> predicate,string step,int seconds=30)
    {
        var watch=Stopwatch.StartNew();
        while(!predicate()){
            if(watch.Elapsed.TotalSeconds>seconds) throw new TimeoutException(step);
            await Task.Delay(40);
        }
    }
    static void Save(string name,object data)=>File.WriteAllText(Path.Combine(Log,name),
        JsonSerializer.Serialize(data,new JsonSerializerOptions{WriteIndented=true}));
    static IEnumerable<T> Tree<T>(DependencyObject root) where T:DependencyObject
    {
        if(root is T t)yield return t;
        for(int i=0;i<VisualTreeHelper.GetChildrenCount(root);i++)
            foreach(var e in Tree<T>(VisualTreeHelper.GetChild(root,i)))yield return e;
    }
    static async Task Settle(int delay=45)
    {
        await Task.Delay(delay);
        await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
    }
    [STAThread] static int Main(string[] args)
    {
        Console.OutputEncoding=System.Text.Encoding.UTF8;
        string mode=args[0];Candidate=args[1];Log=args[2];Ref=args[3];
        Console.WriteLine($"{DateTimeOffset.UtcNow:o} {mode} OS={Environment.OSVersion.Version} runtime={Environment.Version} system-animation={SystemParameters.ClientAreaAnimation}");
        foreach(var assembly in new[]{typeof(MainWindow).Assembly,typeof(Pipeline).Assembly}){
            var filename=Path.GetFileName(assembly.Location);
            Check(Hash(assembly.Location)==Hash(Path.Combine(Candidate,filename)),filename+" "+Hash(assembly.Location));
        }
        var app=new App(false);app.InitializeComponent();
        app.ShutdownMode=ShutdownMode.OnExplicitShutdown;
        app.DispatcherUnhandledException+=(_,e)=>{Console.WriteLine(e.Exception);e.Handled=true;app.Shutdown(1);};
        app.Startup+=async (_,_)=>{
            try{
                I18n.LanguagePreference=1;App.Theme(1);
                if(mode=="baseline"||mode=="wheel")await Wheels(mode=="baseline");
                else if(mode is "pointer" or "mouse")await Pointer(mode=="pointer");
                else if(mode is "observe" or "observeC02")await Observe();
                else await More(mode);
                Console.WriteLine("PASS complete "+mode);
                app.Shutdown();
            }catch(Exception e){Console.WriteLine(e);app.Shutdown(1);}
        };
        return app.Run();
    }
    static async Task<MainWindow> Open()
    {
        var w=new MainWindow(Configuration.At(Candidate)){Width=1080,Height=552};
        w.Show();
        await Wait(()=>!w.CheckingSetup,"setup");
        Check(w.State.ToolkitOk && !w.Build.IsEnabled,"toolkit OK / build gated");
        await Settle(180);
        Console.WriteLine($"dpi={VisualTreeHelper.GetDpi(w).PixelsPerInchX} client DIP={w.Root.ActualWidth}x{w.Root.ActualHeight}");
        return w;
    }
    static void Wheel(UIElement target,int delta)
    {
        var e=new MouseWheelEventArgs(Mouse.PrimaryDevice,Environment.TickCount,delta){RoutedEvent=Mouse.PreviewMouseWheelEvent};
        target.RaiseEvent(e);
        if(!e.Handled){e.RoutedEvent=Mouse.MouseWheelEvent;target.RaiseEvent(e);}
    }
    static async Task Wheels(bool baseline)
    {
        var w=await Open();
        var rows=new List<object>();var trace=new List<object>();
        var timer=Stopwatch.StartNew();
        var spec=JsonDocument.Parse(File.ReadAllBytes(Path.Combine(Ref,"wheel-cases.json"))).RootElement;
        var cases=spec.GetProperty("cases").EnumerateArray().Select(a=>(name:a.GetProperty("id").GetString()!,
            deltas:a.GetProperty("deltas").EnumerateArray().Select(x=>x.GetInt32()).ToArray(),
            expected:a.GetProperty("expectedChangeDIPAtDefault").GetDouble())).ToList();
        cases.Add(("fast-then-reverse",[-120,-120,-120,-120,120,120],64));
        int errors=0;
        async Task Run(ScrollViewer v,ScrollViewer? other,string side)
        {
            var limit=v.ScrollableHeight;
            Console.WriteLine($"{side} viewport={v.ViewportHeight:F2} max={limit:F2}");
            foreach(var c in cases)
            foreach(bool burst in new[]{true,false}){
                double start=Math.Min(500,limit/2);
                v.ScrollToVerticalOffset(start);v.UpdateLayout();
                await Settle(8);
                start=v.VerticalOffset;
                var prior=other?.VerticalOffset;
                double begin=timer.Elapsed.TotalMilliseconds;
                foreach(int delta in c.deltas){
                    var ms=timer.Elapsed.TotalMilliseconds;
                    var from=v.VerticalOffset;
                    Wheel(v,delta);
                    if(!burst){v.UpdateLayout();await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);}
                    trace.Add(new {ms,side,c.name,burst,delta,from,afterDispatch=v.VerticalOffset});
                }
                v.UpdateLayout();await Settle(15);
                var end=v.VerticalOffset;
                var expect=Math.Clamp(start+c.expected,0,limit);
                bool ok=Math.Abs(end-expect)<=1 && other?.VerticalOffset==prior;
                if(!ok)errors++;
                rows.Add(new {side,c.name,burst,begin,finish=timer.Elapsed.TotalMilliseconds,path="WPF routed wheel",n=c.deltas.Length,
                    delta=c.deltas.Sum(),start,end,change=end-start,expect,ok,otherBefore=prior,otherAfter=other?.VerticalOffset,
                    viewport=v.ViewportHeight,limit});
            }
        }
        await Run(w.PageScroll,w.DetailScroll,"page");
        await Run(w.DetailScroll,w.PageScroll,"detail");
#if !BASELINE
        if(!baseline)await ExtraWheels(w,Run);
#endif
        Save("wheel.json",rows);Save("events.json",trace);
        Console.WriteLine($"rows={rows.Count} events={trace.Count} outside tolerance={errors}");
        if(!baseline)Check(errors==0,"signed offsets and independence");
        w.Close();
    }
}
