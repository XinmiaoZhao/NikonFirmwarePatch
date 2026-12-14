internal static partial class Program
{
    // Optional A/B session. Only WPF events inside the two panels, without device or screen identification.
    static async Task Observe()
    {
        var w=await Open();
        var events=new List<object>();
        var done=new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
        w.Closed+=(_,_)=>done.TrySetResult(true);
        var timer=Stopwatch.StartNew();
        foreach(ScrollViewer v in new ScrollViewer[]{w.PageScroll,w.DetailScroll}){
            var other=v==w.PageScroll?(ScrollViewer)w.DetailScroll:w.PageScroll;
            v.ScrollToVerticalOffset(330);
            void CaptureOffset(string kind,int? delta=null)=>events.Add(new{
                ms=timer.Elapsed.TotalMilliseconds,side=v.Name,kind,delta,offset=v.VerticalOffset,
                other=other.VerticalOffset,limit=v.ScrollableHeight,viewport=v.ViewportHeight
            });
            v.AddHandler(Mouse.PreviewMouseWheelEvent,new MouseWheelEventHandler((_,e)=>CaptureOffset("wheel",e.Delta)),true);
            v.AddHandler(UIElement.ManipulationDeltaEvent,new EventHandler<ManipulationDeltaEventArgs>((_,_)=>CaptureOffset("manipulation")),true);
            v.ScrollChanged+=(_,e)=>{if(e.OriginalSource==v)CaptureOffset("scroll");};
            CaptureOffset("open");
        }
        Console.WriteLine("Observe wheel and scroll events in both panes. Close the window to finish.");
        await done.Task;
        Save("observed.json",events);
    }
}
