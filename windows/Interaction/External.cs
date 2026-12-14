#if !BASELINE
using System.Windows.Media.Imaging;
internal static partial class Program
{
    static async Task External()
    {
        // Exercise only the actual apphost, without a test switch, fixed clock or synthetic UI state.
        var path=Path.Combine(Candidate,"Z8.Builder.exe");
        string pref=MotionPreference.Location;
        Check(!File.Exists(pref),"isolated fresh preference");
        var start=new ProcessStartInfo(path){UseShellExecute=false,WorkingDirectory=AppContext.BaseDirectory};
        using var app=Process.Start(start)!;
        try{
            await Wait(()=>{app.Refresh();return app.MainWindowHandle!=0 && app.MainWindowTitle.Contains("v0.5.2");},"EXE startup");
            var hwnd=app.MainWindowHandle;
            var main=AutomationElement.FromHandle(hwnd);
            AutomationElement? Find(string id)=>main.FindFirst(TreeScope.Descendants,new PropertyCondition(AutomationElement.AutomationIdProperty,id));
            AutomationElement Need(string id)=>Find(id)??throw new Exception("UIA missing "+id);
            async Task Invoke(string id,int delay=130)
            {
                ((InvokePattern)Need(id).GetCurrentPattern(InvokePattern.Pattern)).Invoke();
                await Task.Delay(delay);
            }
            string Count()=>Need("GuideCounter").Current.Name;
            string Play()=>Need("Play").Current.Name;
            void Shot(string id)=>Capture.Save(hwnd,FileAt(id));
            Check(!Need("Build").Current.IsEnabled && Find("Retry")==null,"setup pass / no input build disabled");
            Console.WriteLine("apphost="+Hash(path));
            foreach(string file in new[]{"Z8.Builder.dll","Z8.Backend.dll"}){
                var loaded=app.Modules.Cast<ProcessModule>().First(m=>m.ModuleName==file).FileName;
                Check(loaded.Equals(Path.Combine(Candidate,file),StringComparison.OrdinalIgnoreCase),"EXE loaded "+file+" "+Hash(loaded));
            }
            string pause=Play();
            Console.WriteLine($"no preference, button={pause} counter={Count()} systemAnimation={SystemParameters.ClientAreaAnimation}");
            await Invoke("Settings");
            Check(((TogglePattern)Need("Motion").GetCurrentPattern(TogglePattern.Pattern)).Current.ToggleState==ToggleState.Off,
                "independent app default motion off");
            Shot("settings");await Invoke("Done");
            var frames=new List<object>();
            foreach(int group in new[]{3,0,1,2})
            {
                var feature=Catalog.Time(group);
                string id="Details"+group;
                var button=Need(id);
                var timer=Stopwatch.StartNew();
                ((InvokePattern)button.GetCurrentPattern(InvokePattern.Pattern)).Invoke();
                await Task.Delay(140);
                var observed=new List<string>();
                double next=0;
                int frame=0;
                while(timer.Elapsed.TotalSeconds<feature.Duration+1.2){
                    double seconds=timer.Elapsed.TotalSeconds;
                    if(seconds<next){await Task.Delay(12);continue;}
                    string counter=Count();
                    if(observed.LastOrDefault()!=counter){
                        Console.WriteLine($"group={group} {seconds:F3}s step={counter} button={Play()}");
                        observed.Add(counter);
                    }
                    string name=$"live{group}-{frame++:D3}";
                    double captured=timer.Elapsed.TotalSeconds;
                    Shot(name);
                    // Preserve the window aspect ratio, encode only the application HWND.
                    var image=new BitmapImage();
                    image.BeginInit();image.CacheOption=BitmapCacheOption.OnLoad;
                    image.UriSource=new Uri(FileAt(name));image.DecodePixelWidth=1120;image.EndInit();
                    Png(image,FileAt(name));
                    frames.Add(new{group,seconds=captured,counter,file=name});
                    double interval=group==3?.175:.72;
                    next=seconds+interval;
                }
                Save("live.json",frames);
                var expected=Enumerable.Range(1,feature.Steps.Length).Select(i=>$"{i}/{feature.Steps.Length}").Append($"1/{feature.Steps.Length}");
                Check(observed.SequenceEqual(expected) && Play()==pause,$"group {group} full loop ({frame} captures)");
            }
            await Invoke("Details3");await Invoke("Jump1");await Task.Delay(820);
            Check(Count()=="2/3","playing segment jump");
            await Invoke("Play");Check(Play()!=pause,"paused");
            Shot("paused");await Task.Delay(410);Shot("paused-again");
            await Invoke("Expand");
            // The overlay follows the workspace in WPF automation order.
            AutomationElement Large(string id)=>main.FindAll(TreeScope.Descendants,new PropertyCondition(AutomationElement.AutomationIdProperty,id))
                .Cast<AutomationElement>().Last();
            Check(Large("GuideCounter").Current.Name=="2/3" && Large("Play").Current.Name!=pause,"expanded paused at same step");
            Shot("expanded");
            ((InvokePattern)Large("Step2").GetCurrentPattern(InvokePattern.Pattern)).Invoke();await Task.Delay(200);
            Check(Large("GuideCounter").Current.Name=="3/3","expanded list jump");
            ((InvokePattern)Large("Play").GetCurrentPattern(InvokePattern.Pattern)).Invoke();await Task.Delay(130);
            await Invoke("Done");
            await Wait(()=>Count()=="1/3","inline loop after expansion",4);
            Check(Play()==pause,"inline resumed");
            await Invoke("Inspector");await Task.Delay(420);await Invoke("Inspector");
            Check(Play()==pause && Count()=="1/3","hide and restore");
            await Invoke("Card3");
            Check(Need("Include").Current.IsEnabled && !Need("Build").Current.IsEnabled,"selection still gated");
            Check(!File.Exists(pref),"no implicit write on playback controls");
        } finally {
            if(!app.HasExited){
                app.CloseMainWindow();
                await app.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(12));
            }
            Console.WriteLine("external exit="+app.ExitCode);
        }
    }
}
#endif
