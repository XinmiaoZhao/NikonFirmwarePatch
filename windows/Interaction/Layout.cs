#if !BASELINE
using System.Windows.Interop;
using System.Windows.Controls.Primitives;
using System.Reflection;
internal static partial class Program
{
    static async Task Layout()
    {
        var w=await Open();
        w.Width=704;w.Height=596;await Settle();
        Check(!w.Rail.IsVisible && !w.Splitter.IsVisible,"drawer hidden");
        await Click(w,"Details3");
        Check(w.Rail.IsVisible && !w.LeftPanel.IsHitTestVisible && !w.Splitter.IsVisible,"drawer open");
        var before=w.PageScroll.VerticalOffset;
        Wheel(w.DetailScroll,-120);await Settle();
        Check(w.DetailScroll.VerticalOffset==32 && w.PageScroll.VerticalOffset==before,"drawer isolation");
        Snap(w,"drawer");
        w.DetailScroll.ResetTop();await Click(w,"Expand");
        var sheet=w.SheetScroll;
        Check(sheet.ScrollableHeight>0,"phone width expanded stack overflows");
        var detail=w.DetailScroll.VerticalOffset;
        Wheel(sheet,-120);await Settle();
        Check(sheet.VerticalOffset==32 && w.PageScroll.VerticalOffset==before && w.DetailScroll.VerticalOffset==detail,"expanded foreground only");
        Snap(w,"expanded");
        async Task Escape(){
            w.RaiseEvent(new KeyEventArgs(Keyboard.PrimaryDevice,PresentationSource.FromVisual(w)!,0,Key.Escape)
                {RoutedEvent=Keyboard.PreviewKeyDownEvent});await Settle(100);
        }
        await Escape();Check(!w.Overlay.IsVisible && w.Rail.IsVisible,"Esc closes sheet");
        await Escape();Check(!w.Rail.IsVisible,"Esc closes drawer");
        await Click(w,"Settings");await Click(w,"Theme2");
        Wheel(sheet,-120);await Settle();Snap(w,"settings-dark");
        Check(sheet.VerticalOffset>0 && !w.Workspace.IsHitTestVisible,"settings scrolling");
        await Escape();await Click(w,"Inspector");Snap(w,"dark");
        await Escape();await Click(w,"All");await Settle(180);
        // Display-only sheet exercise: no valid input and no attempt to start a build.
        typeof(MainWindow).GetMethod("RiskSheet",BindingFlags.Instance|BindingFlags.NonPublic)!.Invoke(w,null);
        await Settle(140);
        Console.WriteLine($"before resize height={w.ActualHeight} limit={sheet.ScrollableHeight}");
        w.Height=452;await Settle(180);
        before=w.PageScroll.VerticalOffset;
        Wheel(sheet,-120);await Settle();
        Console.WriteLine($"risk height={w.ActualHeight} limit={sheet.ScrollableHeight} offset={sheet.VerticalOffset} page={before}/{w.PageScroll.VerticalOffset} start={Control(w,"Start").IsEnabled}");
        Check(sheet.VerticalOffset>0 && w.PageScroll.VerticalOffset==before && !Control(w,"Start").IsEnabled,"risk sheet isolation / no input");
        Snap(w,"risk");
        await Click(w,"Cancel");Check(!w.Build.IsEnabled,"build gate preserved");
        w.Close();
        foreach(int scale in new[]{1,2}){
            var s=new MotionScroll{Style=(Style)App.Current.FindResource(typeof(ScrollViewer)),Content=new Border{Height=1200}};
            var root=new Border{Background=Z8.Ui.B("Card"),Child=s};
            VisualTreeHelper.SetRootDpi(root,new DpiScale(scale,scale));
            var bitmap=Raster(root,300*scale,400*scale,96*scale);
            var thumb=Tree<RailThumb>(s).Single();
            var line=Tree<Border>(thumb).Single(t=>t.Name=="InkBar");
            Png(bitmap,FileAt("sim-"+scale));
            var hit=VisualTreeHelper.HitTest(thumb,new Point(1,thumb.ActualHeight/2))?.VisualHit;
            Console.WriteLine($"root scale={VisualTreeHelper.GetDpi(root).DpiScaleX} size={thumb.RenderSize} visible={line.ActualWidth} hit={hit?.GetType().Name} nativeVisible={thumb.IsVisible} background={thumb.Background}");
            Check(VisualTreeHelper.GetDpi(root).DpiScaleX==scale && thumb.ActualWidth==16 && line.ActualWidth==5 &&
                hit!=null && thumb.IsHitTestVisible,$"offscreen {scale*100}% 16 DIP edge hit, ink 5 DIP");
            ((Border)s.Content).Height=50;
            Raster(root,300*scale,400*scale,96*scale);
            Check(s.ComputedVerticalScrollBarVisibility!=Visibility.Visible,$"no overflow {scale}x auto-hide");
        }
    }
    static async Task Preferences()
    {
        string path=MotionPreference.Location;
        Check(!File.Exists(path),"new profile");
        foreach(int step in new[]{0,1,2}){
            var info=new ProcessStartInfo(Path.Combine(Candidate,"Z8.Builder.exe")){UseShellExecute=false};
            using var app=Process.Start(info)!;
            try{
                await Wait(()=>{app.Refresh();return app.MainWindowHandle!=0 && app.MainWindowTitle.Contains("v0.5.2");},"startup");
                var root=AutomationElement.FromHandle(app.MainWindowHandle);
                AutomationElement Find(string id)=>root.FindFirst(TreeScope.Descendants,
                    new PropertyCondition(AutomationElement.AutomationIdProperty,id))??throw new Exception("missing "+id);
                async Task Press(string id){
                    ((InvokePattern)Find(id).GetCurrentPattern(InvokePattern.Pattern)).Invoke();await Task.Delay(180);
                }
                await Press("Details3");
                string button=Find("Play").Current.Name;
                Console.WriteLine($"launch {step+1} actual system={SystemParameters.ClientAreaAnimation} button={button} preference={MotionPreference.Read()?.ToString()??"missing"}");
                if(step==1){
                    Check(MotionPreference.Read()==true,"persisted true");
                    await Press("Play");await Wait(()=>Find("GuideCounter").Current.Name=="2/3","manual progress",5);
                    Check(MotionPreference.Read()==true,"manual play leaves preference");
                }
                if(step==2)Check(MotionPreference.Read()==false,"persisted false");
                await Press("Settings");
                var toggle=(TogglePattern)Find("Motion").GetCurrentPattern(TogglePattern.Pattern);
                Check((toggle.Current.ToggleState==ToggleState.On)==(step==1),"saved UI state");
                if(step<2){toggle.Toggle();await Task.Delay(180);Check(MotionPreference.Read()==(step==0),"explicit write");}
                await Press("Done");
                if(step==0)Check(Find("Play").Current.Name!=button,"paused on explicit true");
                else await Wait(()=>Find("GuideCounter").Current.Name=="2/3","automatic progress",6);
            }finally{
                if(!app.HasExited){app.CloseMainWindow();await app.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(10));}
            }
        }
    }
}
#endif
