using System.Windows.Controls.Primitives;
namespace Z8;

public sealed class MotionScroll : ScrollViewer
{
    // ScrollViewer queues offset commands until layout. Sum deltas against the most
    // recent destination even when no ScrollChanged has been delivered yet.
    double? target;
    DispatcherOperation? expire;
    internal void ClearWheel()
    {
        target=null;
        expire?.Abort();
        expire=null;
    }
    internal void ResetTop(){ClearWheel();ScrollToTop();}
    protected override void OnMouseWheel(MouseWheelEventArgs e)
    {
        if(e.Handled || Keyboard.Modifiers!=ModifierKeys.None || !IsHitTestVisible)return;
        for(var node=e.OriginalSource as DependencyObject;node!=null && node!=this;
            node=node is Visual ? VisualTreeHelper.GetParent(node) : LogicalTreeHelper.GetParent(node))
            if(node is ScrollViewer or RangeBase or ComboBox or TextBoxBase)return;
        e.Handled=true;
        if(e.Delta==0)return;
        target=Math.Clamp((target??VerticalOffset)-e.Delta*(32.0/120),0,ScrollableHeight);
        ScrollToVerticalOffset(target.Value);
        expire??=Dispatcher.BeginInvoke(DispatcherPriority.Loaded,new Action(()=>{
            target=null;expire=null;
        }));
    }
    protected override void OnPreviewMouseDown(MouseButtonEventArgs e){ClearWheel();base.OnPreviewMouseDown(e);}
    protected override void OnPreviewKeyDown(KeyEventArgs e){ClearWheel();base.OnPreviewKeyDown(e);}
    protected override void OnScrollChanged(ScrollChangedEventArgs e)
    {
        if(e.OriginalSource==this)ClearWheel();
        base.OnScrollChanged(e);
    }
}

// Keep native Thumb capture and keyboard/track behavior. Use absolute Y in the
// stationary track so dragging far sideways cannot reset the scroll position.
public sealed class RailThumb : Thumb
{
    Track? track;
    MotionScroll? viewer;
    double startY,offset;
    public RailThumb()
    {
        DragStarted+=(_,_)=>{
            for(DependencyObject? node=this;node!=null;node=VisualTreeHelper.GetParent(node)){
                if(node is Track t)track=t;
                if(node is MotionScroll v){viewer=v;break;}
            }
            if(track!=null && viewer!=null){
                viewer.ClearWheel();
                startY=Mouse.GetPosition(track).Y;offset=viewer.VerticalOffset;
            }
        };
        DragDelta+=(_,e)=>{
            if(track==null || viewer==null)return;
            e.Handled=true;
            var distance=track.ValueFromDistance(0,Mouse.GetPosition(track).Y-startY);
            if(double.IsFinite(distance))viewer.ScrollToVerticalOffset(Math.Clamp(offset+distance,0,viewer.ScrollableHeight));
        };
        DragCompleted+=(_,_)=>{track=null;viewer=null;};
    }
}
