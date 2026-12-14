using System.Runtime.InteropServices;
using System.Windows.Controls.Primitives;
using System.Windows.Interop;

internal static partial class Program
{
    [StructLayout(LayoutKind.Sequential)]
    struct XY { public int X,Y; }
    [StructLayout(LayoutKind.Explicit,Size=40)] // x64 INPUT, MOUSEINPUT union starts at byte 8
    struct InputEvent { [FieldOffset(16)]public uint data; [FieldOffset(20)]public uint flags; }
    [DllImport("user32.dll")]static extern bool GetCursorPos(out XY point);
    [DllImport("user32.dll")]static extern bool SetCursorPos(int x,int y);
    [DllImport("user32.dll")]static extern IntPtr WindowFromPoint(XY point);
    [DllImport("user32.dll")]static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")]static extern uint SendInput(uint n,InputEvent[] events,int size);
    static async Task Pointer(bool drag)
    {
        var w=await Open();
        w.Topmost=true;w.Activate();await Settle(300);
        var handle=new WindowInteropHelper(w).Handle;
        // Activation can finish after the first composition pass. Never inject
        // into a different foreground window or take over an in-progress drag.
        await Wait(()=>GetForegroundWindow()==handle || (w.Activate() && GetForegroundWindow()==handle),
            "test window not foreground",5);
        bool down=false;
        GetCursorPos(out var initial);
        var last=initial;
        void Inside()
        {
            GetCursorPos(out var current);
            if(GetForegroundWindow()!=handle || WindowFromPoint(current)!=handle || current.X!=last.X || current.Y!=last.Y)
                throw new Exception($"Pointer guard: foreground={GetForegroundWindow()==handle} hit={WindowFromPoint(current)==handle} stable={current.X==last.X && current.Y==last.Y}");
        }
        void Send(uint flags,int delta=0)
        {
            if(flags!=4)Inside(); // always release our own press
            InputEvent[] events=[new(){flags=flags,data=unchecked((uint)delta)}];
            if(SendInput(1,events,Marshal.SizeOf<InputEvent>())!=1)throw new Exception("input refused");
            if(flags==2)down=true;
            if(flags==4)down=false;
        }
        async Task Move(Point pt){
            last=new(){X=(int)Math.Round(pt.X),Y=(int)Math.Round(pt.Y)};
            if(WindowFromPoint(last)!=handle || !SetCursorPos(last.X,last.Y))throw new Exception("target not in app");
            await Settle(100);
        }
        try{
            if(Mouse.LeftButton!=MouseButtonState.Released)throw new Exception("busy mouse");
            var seq=new List<object>();
            var timer=Stopwatch.StartNew();
            foreach(ScrollViewer v in new ScrollViewer[]{w.PageScroll,w.DetailScroll}){
                var other=v==w.PageScroll?(ScrollViewer)w.DetailScroll:w.PageScroll;
                var input=new List<object>();
                v.AddHandler(Mouse.PreviewMouseWheelEvent,new MouseWheelEventHandler((_,e)=>input.Add(new{
                    ms=timer.Elapsed.TotalMilliseconds,delta=e.Delta,offset=v.VerticalOffset})),true);
                await Move(v.PointToScreen(new Point(v.ActualWidth*.5,65)));
                foreach(var (id,steps,wait) in new (string,int[],int)[]{
                    ("notch",[-120],90),("light",[-30,-30,-30,-30],45),("small",Enumerable.Repeat(-15,8).ToArray(),32),
                    ("rapid",[-120,-120,-120,-120],25),("reverse",[-120,-120,120,120],35),("up",[120],90)}){
                    v.ScrollToVerticalOffset(330);await Settle(80);
                    double from=v.VerticalOffset,op=other.VerticalOffset;
                    input.Clear();var start=timer.Elapsed.TotalMilliseconds;
                    foreach(int d in steps){Send(0x0800,d);await Task.Delay(wait);}
                    await Settle(140);
                    double end=v.VerticalOffset;await Settle(190);
                    Console.WriteLine($"system-wheel {v.Name} {id} n={input.Count}/{steps.Length} {from}->{end} stop={v.VerticalOffset}");
                    seq.Add(new{side=v.Name,id,start,from,end,stop=v.VerticalOffset,otherBefore=op,otherAfter=other.VerticalOffset,
                        sent=steps,spacingMs=wait,events=input.ToArray()});
                    Save("local-wheel.json",seq);
                    Check(input.Count==steps.Length && op==other.VerticalOffset && end==v.VerticalOffset,"delivery, other pane and stop");
                    if(drag)Check(Math.Abs(end-from+steps.Sum()*32d/120)<1,"system input displacement");
                }
            }
#if !BASELINE
            if(drag){
                var states=new List<object>();
                foreach(int theme in new[]{1,2}){
                    await Click(w,"Settings");await Click(w,"Theme"+theme);await Click(w,"Done");
                    foreach(ScrollViewer v in new ScrollViewer[]{w.PageScroll,w.DetailScroll}){
                        v.ScrollToVerticalOffset(v.ScrollableHeight*.35);await Settle(120);
                        ScrollViewer other=v==w.PageScroll?w.DetailScroll:w.PageScroll;
                        var thumb=Tree<RailThumb>(v).Single(t=>t.IsVisible);
                        var bar=Tree<Border>(thumb).First(t=>t.Name=="InkBar");
                        double prior=other.VerticalOffset,width=((FrameworkElement)v.Content).ActualWidth;
                        var dpi=VisualTreeHelper.GetDpi(w).DpiScaleX;
                        void Record(string state,double expected,bool captured){
                            bool has=Mouse.Captured==thumb;
                            states.Add(new{theme,side=v.Name,state,hit=thumb.ActualWidth,height=thumb.ActualHeight,
                                visible=bar.ActualWidth,bar.Opacity,dragging=thumb.IsDragging,captured=has,hover=thumb.IsMouseOver,
                                offset=v.VerticalOffset,other=other.VerticalOffset,bodyWidth=((FrameworkElement)v.Content).ActualWidth});
                            Save("thumb.json",states);
                            Snap(w,$"{theme}-{v.Name}-{state}");
                            Check(thumb.ActualWidth==16 && bar.ActualWidth==expected && has==captured && thumb.IsDragging==captured &&
                                other.VerticalOffset==prior && ((FrameworkElement)v.Content).ActualWidth==width,
                                $"{theme} {v.Name} {state} width={bar.ActualWidth} capture={has} y={v.VerticalOffset:F2}");
                        }
                        await Move(v.PointToScreen(new(100,100)));Record("idle",5,false);
                        var point=thumb.PointToScreen(new(1.5,thumb.ActualHeight/2));
                        await Move(point);Record("hover",8,false);
                        Send(2);await Settle(110);Record("pressed",10,true);
                        double before=v.VerticalOffset;
                        point.X-=195*dpi;point.Y+=27*dpi;
                        await Move(point);Record("outside",10,true);
                        double lastY=v.VerticalOffset;
                        point.Y+=25*dpi;await Move(point);Record("down",10,true);
                        double peak=v.VerticalOffset;
                        point.Y-=18*dpi;await Move(point);
                        Check(lastY>before && peak>lastY && v.VerticalOffset<peak,"195 DIP off track follows down/up");
                        Send(4);await Settle(130);Record("released",5,false);
                        await Move(thumb.PointToScreen(new(2,thumb.ActualHeight/2)));
                        Send(2);await Settle(80);
                        Check(Mouse.Captured==thumb,"second capture");
                        Mouse.Capture(null);await Settle(110);Record("lost",8,false);
                        Send(4);await Settle();
                        before=v.VerticalOffset;
                        await Move(thumb.PointToScreen(new(7,thumb.ActualHeight+20)));
                        Send(2);await Settle();Send(4);await Settle(120);
                        Check(v.VerticalOffset>before && other.VerticalOffset==prior,"track paging");
                    }
                }
                var splitter=w.Splitter;
                var loc=splitter.PointToScreen(new(3,120));
                var column=w.RailColumn.ActualWidth;
                await Move(loc);Send(2);await Settle();
                Check(Mouse.Captured==splitter && splitter.ActualWidth==6,"splitter own 6 DIP");
                loc.X-=35*VisualTreeHelper.GetDpi(w).DpiScaleX;
                await Move(loc);Send(4);await Settle();
                Check(w.RailColumn.ActualWidth>column+25,"splitter resize");
                Snap(w,"splitter");
            }
#endif
        }
        finally{
            if(down)Send(4);
            GetCursorPos(out var now);
            if(now.X==last.X && now.Y==last.Y)SetCursorPos(initial.X,initial.Y);
            w.Close();
        }
    }
}
