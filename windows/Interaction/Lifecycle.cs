#if !BASELINE
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Reflection;
internal static partial class Program
{
    static async Task Language(MainWindow w,int lang)
    {
        await Click(w,"Language");
        var menu=(ContextMenu)Control(w,"Language").Tag;
        var item=(MenuItem)menu.Items[lang+1];
        item.RaiseEvent(new RoutedEventArgs(MenuItem.ClickEvent,item));
        menu.IsOpen=false;
        await Settle();
        Check(I18n.Lang==lang,"menu "+I18n.Codes[lang]);
    }
    static async Task Lifecycle()
    {
        var path=MotionPreference.Location;
        Check(!File.Exists(path),"isolated no preference");
        var w=await Open();
        string Status()=>w.Clock.Paused?"PAUSE":"PLAY";
        void Mark(string text)=>Console.WriteLine($"{text} group={w.State.Focus} {Status()} pos={w.Clock.Position:F4} reduced={w.State.Reduced}");
        bool Near(double n)=>Math.Abs(w.Clock.Position-n)<.001;
        async Task Restart()
        {
            w.Close();await Settle();w=await Open();Mark("new window");
        }
        Mark("initial");
        Check(!w.Clock.Paused && !w.State.Reduced && (string)Control(w,"Play").ToolTip==I18n.T("Pause"),"default auto");
        await Click(w,"Details3");
        await Wait(()=>w.Clock.Position>=.52,"RAW moving");
        await Click(w,"Play");
        var time=w.Clock.Position;
        await Click(w,"Card3");await Click(w,"Include");
        Check(w.Clock.Paused && Near(time) && !File.Exists(path),"same group check, pause preserve time and no write");
        w.Height=760;
        await Click(w,"Settings");
        await Click(w,"Motion");
        Check(MotionPreference.Read()==true && w.Clock.Paused && Near(3.55),"true immediately seeks representative");
        await Click(w,"Done");
        await Restart();
        Check(w.State.Reduced && w.Clock.Paused && Near(3.55),"true reload");
        for(int lang=0;lang<3;lang++){
            w.Height=772;
            await Click(w,"Settings");await Language(w,lang);await Click(w,"Theme"+(lang==0?2:1));
            Check(((CheckBox)Control(w,"Motion")).IsChecked==true && Near(3.55),"settings preserved");
            Snap(w,"settings-"+lang);
            await Click(w,"Done");
            for(int i=0;i<4;i++){
                await Click(w,"Details"+i);
                Check(w.Clock.Paused && Near(3.55) && ((TextBlock)Control(w,"GuideCaption")).Text==Catalog.Groups[i].Guide[0].Value,
                    $"lang={lang} group={i} first step localized");
                Snap(w,$"lang{lang}-g{i}");
                for(int j=1;j<Catalog.Time(i).Steps.Length;j++){
                    await Click(w,"Jump"+j);
                    if(!Near(Catalog.Time(i).Steps[j].KeyTime) || !w.Clock.Paused ||
                        ((TextBlock)Control(w,"GuideCaption")).Text!=Catalog.Groups[i].Guide[j].Value)
                        throw new Exception($"caption {lang} {i} {j}");
                }
                await Click(w,"Jump0");
            }
        }
        await Click(w,"Play");await Settle(920);Mark("reduced manual");
        Check(w.Clock.Position>4 && !w.Clock.Paused,"manual animation while reduced");
        await Click(w,"Jump2");
        Check(Near(11.55) && w.Clock.Paused,"reduced jump pauses");
        await Click(w,"Settings");await Click(w,"Motion");
        Check(!w.Clock.Paused && MotionPreference.Read()==false,"explicit false");
        await Click(w,"Done");await Settle(170);
        Check(!Near(11.55),"resume after opt out");
        await Restart();
        Check(!w.Clock.Paused && !w.State.Reduced && MotionPreference.Read()==false,"false reload");
        await Click(w,"Details3");await Click(w,"Jump1");
        await Settle(230);
        await Click(w,"Play");time=w.Clock.Position;
        Check(time>=4 && time<6,"normal jump to start");
        await Click(w,"Expand");
        var big=Tree<CameraFrame>(w.Sheet).Single();
        Check(Near(time) && big.Time==time,"expanded exact head");
        await Click(w,"Step2");
        Check(Near(11.55),"paused expanded jump");
        await Click(w,"Play");await Click(w,"Step1");
        time=w.Clock.Position;await Click(w,"Done");
        Check(time>=4 && time<5 && w.Clock.Position>=time && w.Clock.Position<time+.45,"back from expanded, same head");
        await Click(w,"Play");time=w.Clock.Position;
        for(int i=0;i<3;i++){
            await Click(w,"Settings");await Language(w,i);await Click(w,"Theme"+(i%2+1));await Click(w,"Done");
            w.Width=i%2==0?1040:1170;
            await Click(w,"Expand");await Click(w,"Done");
            Check(Near(time),"paused survives theme, language, resize and zoom");
        }
        await Click(w,"Play");
        for(int i=0;i<3;i++){
            await Click(w,"Inspector");time=w.Clock.Position;await Settle(160);
            Check(Near(time),"rail hidden holds");await Click(w,"Inspector");
            w.WindowState=WindowState.Minimized;await Settle(140);
            time=w.Clock.Position;await Settle(150);Check(Near(time),"minimized holds");
            w.WindowState=WindowState.Normal;await Settle(200);
            await Click(w,"Details"+(i+1));await Click(w,"Expand");await Click(w,"Done");
        }
        var timer=Stopwatch.StartNew();
        var advances=new List<double>();var paints=new List<double>();
        var scene=Tree<CameraFrame>(w.Detail).Single();
        w.Clock.Advanced+=_=>advances.Add(timer.Elapsed.TotalMilliseconds);
        scene.Painted+=_=>paints.Add(timer.Elapsed.TotalMilliseconds);
        var spans=new List<object>();
        async Task Span(string stage,int millis,bool active){
            await Settle(100);
            int before=advances.Count,draws=paints.Count;var start=timer.Elapsed.TotalMilliseconds;
            var p0=w.Clock.Position;
            await Settle(millis);
            int ticks=advances.Count-before,rendered=paints.Count-draws;
            double dt=timer.Elapsed.TotalMilliseconds-start;
            var fps=rendered*1000/dt;
            Console.WriteLine($"{stage} t={p0:F3}->{w.Clock.Position:F3} ticks={ticks} draws={rendered} ms={dt:F1} fps={fps:F2}");
            spans.Add(new{stage,start,dt,ticks,rendered,fps,p0,p1=w.Clock.Position,before,draws});
            Save("frames.json",new{advances,paints,spans});
            Check(active?ticks>0 && rendered>0 && fps<36:ticks==0 && rendered==0 && Near(p0),stage);
        }
        await Span("foreground",3200,true);
        await Click(w,"Play");await Span("pause",620,false);
        await Click(w,"Play");await Click(w,"Inspector");await Span("hidden",620,false);
        await Click(w,"Inspector");await Span("shown",950,true);
        w.WindowState=WindowState.Minimized;await Span("minimized",620,false);
        w.WindowState=WindowState.Normal;await Settle(220);
        w.DetailScroll.ScrollToEnd();await Span("scrolled away",620,false);
        w.DetailScroll.ScrollToTop();await Span("restored",1800,true);
        w.Close();await Span("closed",510,false);
        File.WriteAllText(path,"{broken");
        App.Current.Resources[SystemParameters.ClientAreaAnimationKey]=true;
        w=await Open();Mark("corrupt");
        Check(!w.State.Reduced && !w.Clock.Paused && MotionPreference.Read()==null && File.ReadAllText(path)=="{broken","corrupt ignored");
        w.Close();File.Delete(path);
        w=await Open();Mark("fresh / app resource animation=true");
        Check((bool)w.FindResource(SystemParameters.ClientAreaAnimationKey) && !w.State.Reduced && !w.Clock.Paused,
            "local resource override true, missing preference");
        await Click(w,"Details3");await Click(w,"Jump2");
        await Wait(()=>w.Clock.Position<1,"loop under local resource override",8);Mark("RAW wrap");
        Directory.CreateDirectory(path);
        w.Height=750;
        await Click(w,"Settings");await Click(w,"Motion");
        Check(w.State.Reduced && Near(3.55) && Tree<TextBlock>(w.Sheet).Any(t=>t.IsVisible && t.Text==I18n.T("MotionSaveError")),
            "write error surfaced and in-memory change works");
        Snap(w,"write-error");await Click(w,"Done");
        Check(w.State.ToolkitOk && !w.Build.IsEnabled,"write failure independent of setup");
        w.Close();
    }
}
#endif
