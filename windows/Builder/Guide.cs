using System.Diagnostics;
using System.Windows.Automation;

namespace Z8;

// One playhead, sampled once per frame. Pause and invisibility both freeze elapsed time.
internal sealed class GuideClock : IDisposable
{
    readonly Stopwatch elapsed=new();
    Timeline time=null!;
    int group;
    double origin;
    long bucket=-1;
    bool reduced, visible, subscribed, disposed;
    sealed record View(FrameworkElement Root, Action<double> Update);
    View? small, large;
    public bool Expanded => large!=null;
    public bool Paused {get;private set;}
    public double Position {get;private set;}
    internal event Action<double>? Advanced;
    public int Index=>Array.FindLastIndex(time.Steps,s=>s.From<=Position);
    public bool Visible { set {visible=value; Restart();} }
    public void Dispose()
    {
        disposed=true;Restart();small=large=null;
    }
    public void CloseExpanded()
    {
        large=null;
        small?.Update(Position);
        Restart();
    }
    public void Reset(int id,bool reduce)
    {
        small=large=null;group=id;time=Catalog.Time(group);
        reduced=Paused=reduce;
        Seek(reduce?time.Steps[0].KeyTime:0);
    }
    public void Motion(bool reduce)
    {
        reduced=Paused=reduce;
        Seek(reduce?time.Steps[Index].KeyTime:Position);
    }
    static bool OnScreen(FrameworkElement? player)
    {
        if(player is not { IsLoaded:true,IsVisible:true })return false;
        for(DependencyObject? p=player;p!=null;p=VisualTreeHelper.GetParent(p))
            if(p is ScrollViewer v){
                var rect=player.TransformToAncestor(v).TransformBounds(new Rect(player.RenderSize));
                return rect.Bottom>0 && rect.Top<v.ActualHeight;
            }
        return false;
    }
    void Restart()
    {
        bool run=!disposed && !Paused && visible && OnScreen((large??small)?.Root);
        if(run==subscribed)return;
        subscribed=run;
        if(run){
            elapsed.Start();CompositionTarget.Rendering+=Render;
        }else{
            CompositionTarget.Rendering-=Render;elapsed.Stop();
        }
    }
    void Render(object? sender,EventArgs args)
    {
        double seconds=elapsed.Elapsed.TotalSeconds;
        long current=(long)(seconds*30);
        if(!subscribed || current==bucket)return;
        bucket=current;
        Position=(origin+seconds)%time.Duration;
        Advanced?.Invoke(Position);
        (large??small)?.Update(Position);
    }
    void Seek(double at)
    {
        origin=Position=at;
        elapsed.Reset();bucket=-1;
        if(subscribed)elapsed.Start();
        (large??small)?.Update(Position);
        Restart();
    }
    void Toggle()
    {
        Paused=!Paused;
        Seek(Position);
    }
    public void Jump(int index)
    {
        Paused |= reduced;
        Seek(Paused ? time.Steps[index].KeyTime:time.Steps[index].From);
    }
    public FrameworkElement Player(Action? expand, Button[]? list=null)
    {
        bool inline=expand!=null;
        var scene=new CameraFrame(group){Width=480,Height=320};
        var frame=Box(new Viewbox{Child=scene},"#19191B",12,7).Id("LCD");
        var play=Btn("",Toggle,bare:true).Id("Play");
        var counter=Txt("",11.5,"Muted").Space(left:5,right:3).Id("GuideCounter");
        var segments=new UniformGrid{Rows=1};
        var fills=new ScaleTransform[time.Steps.Length];
        for(int i=0;i<fills.Length;i++)
        {
            int step=i;
            var slot=new Grid{Height=5};
            slot.Children.Add(Box(null,"Line",3));
            var fill=Box(null,"Primary",3);
            fill.RenderTransform=fills[i]=new ScaleTransform(0,1);
            slot.Children.Add(fill);
            var jump=Btn(slot,()=>Jump(step),bare:true).Id("Jump"+i,T("Step %lld",i+1));
            jump.HorizontalContentAlignment=HorizontalAlignment.Stretch;
            jump.Padding=new(2,8,2,8);
            jump.ToolTip=T("Step %lld",i+1);
            segments.Children.Add(jump);
        }
        var right=Row(counter);
        if(expand!=null)
        {
            var zoom=Btn(Glyph("\uE740",13),expand,bare:true).Id("Expand",T("Open larger"));
            zoom.ToolTip=T("Open larger");right.Children.Add(zoom);
        }
        var number=Txt("",11.5,"Accent",true).Space(2,3);
        var caption=Txt("",12.6).Id("GuideCaption");
        caption.MinHeight=54;
        var player=Stack(frame,Docked(play,segments,right).Space(5));
        if(inline){ player.Children.Add(number);player.Children.Add(caption); }
        bool? wasPaused=null;
        int last=-1;
        void Update(double pos)
        {
            if(wasPaused!=Paused)
            {
                wasPaused=Paused;play.Content=Glyph(Paused?"\uE768":"\uE769",13);
                play.ToolTip=T(Paused?"Play":"Pause");
                AutomationProperties.SetName(play,(string)play.ToolTip);
            }
            scene.Change(pos);
            for(int i=0;i<fills.Length;i++)
            {
                var s=time.Steps[i];
                fills[i].ScaleX=Math.Clamp((pos-s.From)/(s.To-s.From),0,1);
            }
            int current=Array.FindLastIndex(time.Steps,s=>s.From<=pos);
            if(current==last)return;
            last=current;
            counter.Text=$"{current+1}/{fills.Length}";
            number.Text=T("Step %lld",current+1);
            caption.Text=Catalog.Groups[group].Guide[current].Value;
            AutomationProperties.SetName(frame,caption.Text);
            if(list==null)return;
            for(int i=0;i<list.Length;i++)
            {
                bool active=i==current;
                list[i].Background=B(active?"Selection":"Clear");
                list[i].Content=Docked(Dot((i+1).ToString(),20,active?"Primary":"Button",active?"White":"Muted").Space(right:9),
                    Txt(Catalog.Groups[group].Guide[i].Value,12.5,active?"Ink":"Muted"));
            }
        }
        var view=new View(player,Update);
        if(inline)small=view;else large=view;
        player.Loaded+=(_,_)=>Restart();
        player.Unloaded+=(_,_)=>Restart();
        player.SizeChanged+=(_,_)=>Restart();
        Update(Position);
        Restart();
        return player;
    }
    public FrameworkElement ExpandedPlayer()
    {
        var stack=Stack();
        var buttons=new Button[time.Steps.Length];
        for(int i=0;i<buttons.Length;i++)
        {
            int n=i;
            var b=buttons[i]=Btn("",()=>Jump(n),bare:true).Id("Step"+i,T("Step %lld",i+1));
            b.Padding=new(8);b.HorizontalContentAlignment=HorizontalAlignment.Stretch;
            stack.Children.Add(b.Space(0,5));
        }
        var player=Player(null,buttons);
        var grid=new Grid{Children={player,stack}};
        grid.ColumnDefinitions.Add(new(){Width=new(1.7,GridUnitType.Star)});
        grid.ColumnDefinitions.Add(new());
        grid.RowDefinitions.Add(new(){Height=GridLength.Auto});
        grid.RowDefinitions.Add(new(){Height=GridLength.Auto});
        grid.SizeChanged+=(_,_)=>{
            bool narrow=grid.ActualWidth<640;
            Grid.SetColumnSpan(player,narrow?2:1);
            Grid.SetColumnSpan(stack,narrow?2:1);
            Grid.SetColumn(stack,narrow?0:1);Grid.SetRow(stack,narrow?1:0);
            stack.Space(narrow?10:0,left:narrow?0:18);
        };
        return grid;
    }
}
