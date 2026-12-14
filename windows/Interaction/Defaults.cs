#if !BASELINE
using System.Reflection.Metadata;
using System.Reflection.PortableExecutable;
internal static partial class Program
{
    static async Task Defaults()
    {
        using var stream=File.OpenRead(typeof(MainWindow).Assembly.Location);
        using var pe=new PEReader(stream);
        var metadata=pe.GetMetadataReader();
        Check(!metadata.MemberReferences.Any(h=>metadata.GetString(metadata.GetMemberReference(h).Name).Contains("ClientAreaAnimation")),
            "Builder has no member reference to ClientAreaAnimation or its key");
        foreach(bool flag in new[]{false,true}){
            App.Current.Resources[SystemParameters.ClientAreaAnimationKey]=flag;
            var w=await Open();
            void Mark(string state)=>Console.WriteLine($"{state} system={SystemParameters.ClientAreaAnimation} resource={w.FindResource(SystemParameters.ClientAreaAnimationKey)} preference={MotionPreference.Read()?.ToString()??"missing"} button={Control(w,"Play").ToolTip} group={w.State.Focus} t={w.Clock.Position:F4}");
            Mark("open");
            Check((bool)w.FindResource(SystemParameters.ClientAreaAnimationKey)==flag && !w.Clock.Paused && !w.State.Reduced && !File.Exists(MotionPreference.Location),"no preference, auto play");
            await Click(w,"Settings");
            Check(((CheckBox)Control(w,"Motion")).IsChecked==false,"default checkbox off");
            await Click(w,"Done");await Click(w,"Details3");
            Mark("group change");
            Check(w.Clock.Position<1,"new group near start");
            var c=Tree<CameraFrame>(w.Detail).Single();
            var paints=new List<double>();
            c.Painted+=_=>paints.Add(c.Time);
            Snap(w,"start-"+flag);
            // GuideScenes.swift: only C60 holds DX (1.65 to 2.15), FX is back by 2.70.
            await Wait(()=>w.Clock.Position>=1.80,"C60 DX",6);
            Check(w.Clock.Position<2.15,"C60 DX interval");Mark("C60 DX");Snap(w,"crop-"+flag);
            Check(paints.Distinct().Count()>8 && !w.Clock.Paused && Hash(FileAt("start-"+flag))!=Hash(FileAt("crop-"+flag)),"RAW multiple paint times before first step ends");
            await Wait(()=>w.Clock.Position>=3.55,"C120 FX",4);
            Check(w.Clock.Position<4,"C120 FX before buffering");Mark("C120 FX");Snap(w,"fx-"+flag);
            await Wait(()=>w.Clock.Position>11.6,"before loop",12);Mark("before wrap");
            await Wait(()=>w.Clock.Position<1,"after loop",3);Mark("after wrap");
            Check(!w.Clock.Paused && !File.Exists(MotionPreference.Location),"free running RAW wrap");
            await Click(w,"Details1");Mark("switch");
            Check(w.Clock.Position<1 && w.State.Focus==1 && !w.Clock.Paused,"switch continues");
            foreach(ScrollViewer v in new ScrollViewer[]{w.PageScroll,w.DetailScroll}){
                v.ScrollToTop();await Settle(110);
                async Task KeyPress(Key key){
                    v.RaiseEvent(new KeyEventArgs(Keyboard.PrimaryDevice,PresentationSource.FromVisual(v)!,0,key)
                        {RoutedEvent=Keyboard.KeyDownEvent});await Settle(110);
                }
                await KeyPress(Key.PageDown);
                double down=v.VerticalOffset;
                await KeyPress(Key.PageUp);
                Check(down>0 && v.VerticalOffset<down,$"{v.Name} PageDown PageUp {down:F2} -> {v.VerticalOffset:F2}");
            }
            w.Close();
        }
    }
}
#endif
