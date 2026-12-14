#if !BASELINE
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
#endif
internal static partial class Program
{
#if BASELINE
    static Task More(string mode)=>throw new ArgumentException(mode);
#else
    static Task More(string mode)=>mode switch { "samples"=>Samples(),"external"=>External(),"life"=>Lifecycle(),"layout"=>Layout(),"preferences"=>Preferences(),"defaults"=>Defaults(),_=>throw new ArgumentException(mode) };
    static FrameworkElement Control(MainWindow w,string id)=>Tree<FrameworkElement>(w.Overlay.IsVisible?w.Overlay:w.Workspace)
        .FirstOrDefault(c=>c.IsVisible && AutomationProperties.GetAutomationId(c)==id)??throw new Exception("missing "+id);
    static async Task Click(MainWindow w,string id)
    {
        var control=Control(w,id);
        if(!control.IsEnabled)throw new Exception("disabled "+id);
        if(control is CheckBox box)((IToggleProvider)new CheckBoxAutomationPeer(box)).Toggle();
        else ((IInvokeProvider)new ButtonAutomationPeer((Button)control)).Invoke();
        await Settle(90);
    }
    static async Task ExtraWheels(MainWindow w,Func<ScrollViewer,ScrollViewer?,string,Task> run)
    {
        foreach(var v in new[]{w.PageScroll,w.DetailScroll}){
            v.ResetTop();await Settle();
            Wheel(v,240);Wheel(v,-15);await Settle();
            Check(Math.Abs(v.VerticalOffset-4)<.01,v.Name+" top reverse 4");
            v.ScrollToEnd();await Settle();
            Wheel(v,-240);Wheel(v,15);await Settle();
            Check(Math.Abs(v.VerticalOffset-v.ScrollableHeight+4)<.01,v.Name+" bottom reverse 4");
        }
        w.PageScroll.ScrollToVerticalOffset(200);w.DetailScroll.ScrollToVerticalOffset(200);await Settle();
        Wheel(w.PageScroll,-60);Wheel(w.DetailScroll,30);Wheel(w.PageScroll,-60);Wheel(w.DetailScroll,30);
        await Settle();
        Check(w.PageScroll.VerticalOffset==232 && w.DetailScroll.VerticalOffset==184,"interleaved targets 232 / 184 DIP");
        Wheel(w.DetailScroll,-120);await Click(w,"Details3");
        Check(w.DetailScroll.VerticalOffset==0,"detail changes reset top");
        var offset=w.PageScroll.VerticalOffset;
        await Click(w,"Settings");
        var sheet=w.SheetScroll;
        Wheel(sheet,-120);await Settle();
        Check(w.PageScroll.VerticalOffset==offset && sheet.VerticalOffset==Math.Min(sheet.ScrollableHeight,32),"settings sheet independent");
        await Click(w,"Done");
        await Click(w,"Expand");
        Wheel(sheet,-120);await Settle();
        Check(w.PageScroll.VerticalOffset==offset && sheet.VerticalOffset==Math.Min(sheet.ScrollableHeight,32),"expanded sheet independent");
        await Click(w,"Done");
        var panel=new StackPanel();
        foreach(var side in new[]{"isolated-page","isolated-detail"}){
            var v=new MotionScroll{Height=200,Width=360,Style=(Style)w.FindResource(typeof(ScrollViewer)),Content=new Border{Height=1200}};
            panel.Children.Add(v);
        }
        var host=new Window{Width=420,Height=490,Content=panel,ShowInTaskbar=false,Owner=w};
        host.Show();await Settle();
        var pair=panel.Children.Cast<ScrollViewer>().ToArray();
        for(int i=0;i<2;i++){
            Check(pair[i].ScrollableHeight==1000,"isolated 1000 DIP");
            await run(pair[i],pair[1-i],i==0?"isolated-page":"isolated-detail");
        }
        host.Close();
    }
#endif
}
