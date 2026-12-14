using System.Runtime.InteropServices;
using System.Windows.Interop;
using System.Windows.Shapes;

namespace Z8;

public partial class MainWindow : Window
{
    internal readonly Session State = new();
    readonly GuideClock guide = new();
    internal GuideClock Clock => guide;
    bool inspector = true, narrow, autoHidden;
    double railWidth=350;
    Button clearButton = null!;
    readonly Border[] rings=new Border[4], panels=new Border[4];
    readonly Grid[] ticks=new Grid[4];
    readonly Button[] choices=new Button[4];
    CheckBox included=null!;
    bool HasSheet => Overlay.Visibility==Visibility.Visible;
    bool ShowingRail => inspector && !autoHidden;

    public MainWindow() : this(Z8.Backend.Configuration.Local) {}
    internal MainWindow(Z8.Backend.Configuration configuration)
    {
        pipeline = new(configuration);
        InitializeComponent();
        Width=Math.Min(Width,SystemParameters.WorkArea.Width);
        Height=Math.Min(Height,SystemParameters.WorkArea.Height);
        App.Theme(App.Appearance);
        SourceInitialized+=(_,_)=>TitleTheme();
        SizeChanged+=(_,_)=>Responsive();
        LeftPanel.SizeChanged+=(_,_)=>{
            Responsive();
            Cards.Columns=LeftPanel.ActualWidth < 680 ? 1 : 2;
        };
        Page.SizeChanged+=(_,_)=>{if(Steps.Content is Grid steps) steps.Width=IndicatorWidth();};
        Splitter.DragCompleted+=(_,_)=>railWidth=RailColumn.ActualWidth;
        Loaded+=(_,_)=>{ UpdatePlayback();StartCheck(""); };
        StateChanged+=(_,_)=>UpdatePlayback();
        IsVisibleChanged+=(_,_)=>UpdatePlayback();
        DetailScroll.ScrollChanged+=(_,_)=>UpdatePlayback();
        SheetScroll.ScrollChanged+=(_,_)=>UpdatePlayback();
        Closing+=StopBeforeClose;
        Closed+=(_,_)=>guide.Dispose();
        guide.Reset(State.Focus,State.Reduced);
        Draw();
    }
    [DllImport("dwmapi.dll")]
    static extern int DwmSetWindowAttribute(IntPtr window,int attribute,ref int value,int size);
    void TitleTheme()
    {
        var hwnd=new WindowInteropHelper(this).Handle;
        int dark=App.Dark ? 1 : 0;
        if(hwnd!=IntPtr.Zero) DwmSetWindowAttribute(hwnd,20,ref dark,4);
    }
    void Draw()
    {
        Title=T("Z8 Patch Builder") + (State.Kit is {} k ? "   ·   "+T("Toolkit %@ · Original C 3.11",k.Tag) : "");
        TitleTheme();
        Language=System.Windows.Markup.XmlLanguage.GetLanguage(Codes[Lang]);
        Settings.Content=Glyph("\uE713",19,"Ink");
        Settings.ToolTip=T("Settings (language, appearance, bundled toolkit)");
        Settings.Id("Settings",T("Settings"));
        InspectorToggle.Content=Glyph("\uE89F",18,"Ink");
        InspectorToggle.ToolTip=T("Show or hide feature details");
        InspectorToggle.Id("Inspector",T("Inspector"));
        ReleaseLabel.Text=State.Kit is {} release ? T("Toolkit %@ · source %@",release.Tag,release.Commit[..12]) : "";
        Hero.Text=T("Build Modified Firmware");
        HeroNote.Text=Sentence("Start from the original");
        ShowSetup();
        InputHeading.Content=Heading(1,"Original Firmware",Sentence("Only the complete"));
        clearButton=Mini(T("Clear"),()=>{State.All(false);Sync();}).Id("Clear");
        GroupHeading.Content=Heading(2,"Feature Groups",actions:Row(
            Mini(T("Select All"),()=>{State.All(true);Sync();}).Id("All").Space(right:6),clearButton));
        ExportHeading.Content=Heading(3,"Export");
        Build.Content=Row(Glyph("\uE90F",15,"White").Space(right:8),Txt(T("Build Firmware…"),13.5,"White",true));
        Build.Id("Build",T("Build Firmware…"));
        Disclaimer.Text="⚠  "+Sentence("Experimental firmware");
        DrawInput();
        Cards.Children.Clear();
        for(int i=0;i<4;i++) Cards.Children.Add(FeatureCard(i));
        DrawInspector(); DrawExport(); Sync();
    }
    static DockPanel Heading(int number,string key,string? subtitle=null,UIElement? actions=null)
    {
        var badge=Dot(number.ToString(),22,"Button","Muted").Space(1,right:10);
        badge.VerticalAlignment=VerticalAlignment.Top;
        var title=Stack(Txt(T(key),17,"Ink",true));
        if(subtitle!=null) title.Children.Add(Txt(subtitle,12.5,"Muted").Space(2));
        return Docked(badge,title,actions);
    }
    void Responsive()
    {
        bool small=Root.ActualWidth<918;
        if (small!=narrow)
        {
            narrow=small;
            autoHidden=small;
            LayoutRail();
        }
        double width=Root.ActualWidth-RailColumn.ActualWidth;
        Page.Margin=width<710 ? new(20,13,8,26) : new(36,16,24,30);
        Footer.Margin=width<620 ? new(13,9,13,9) : new(22,10,22,10);
    }
    void LayoutRail()
    {
        bool side=ShowingRail && !narrow;
        bool drawer=ShowingRail && narrow;
        RailColumn.MinWidth=side ? 300 : 0;
        RailColumn.MaxWidth=side ? 440 : double.PositiveInfinity;
        RailColumn.Width=new GridLength(side ? railWidth : 0);
        Grid.SetColumn(Rail,drawer ? 0 : 1);
        Rail.HorizontalAlignment=drawer ? HorizontalAlignment.Right : HorizontalAlignment.Stretch;
        Rail.Width=drawer ? Math.Clamp(railWidth,300,410) : double.NaN;
        Rail.Visibility=ShowingRail ? Visibility.Visible : Visibility.Collapsed;
        Splitter.Visibility=RailBackground.Visibility=side ? Visibility.Visible : Visibility.Collapsed;
        Shade.Visibility=drawer ? Visibility.Visible : Visibility.Collapsed;
        LeftPanel.IsHitTestVisible=!drawer;
        KeyboardNavigation.SetTabNavigation(LeftPanel,drawer ? KeyboardNavigationMode.None : KeyboardNavigationMode.Continue);
        PageScroll.ClearWheel();DetailScroll.ClearWheel();
        UpdatePlayback();
        SyncChoices();
    }
    void UpdatePlayback()
    {
        guide.Visible=IsLoaded && IsVisible && WindowState!=WindowState.Minimized &&
            (HasSheet ? guide.Expanded : ShowingRail);
    }
    void ToggleInspector(object? sender,RoutedEventArgs? e)
    {
        inspector=!ShowingRail; autoHidden=false;
        LayoutRail();
        if(inspector && narrow) included.Focus();
    }
    void HideDrawer(object sender,MouseButtonEventArgs e) => ToggleInspector(null,null);
    void Keys(object sender,KeyEventArgs e)
    {
        if(e.Key==Key.Escape)
        {
            if(HasSheet) Dismiss();
            else if(narrow && ShowingRail) ToggleInspector(null,null);
            e.Handled=true;
            return;
        }
        if(HasSheet) return;
        if(Keyboard.Modifiers==(ModifierKeys.Control|ModifierKeys.Shift) && e.Key==Key.A)
        { State.All(true); Sync(); e.Handled=true; }
        if(Keyboard.Modifiers!=ModifierKeys.Control)return;
        switch(e.Key)
        {
            case Key.I: ToggleInspector(null,null); break;
            case Key.O: Pick(); break;
            case Key.B: BeginBuild(null,null); break;
            case Key.OemComma: OpenSettings(null,null); break;
            default:return;
        }
        e.Handled=true;
    }

    double IndicatorWidth()=>Math.Min(Lang==0 ? 470:426,Page.ActualWidth>0 ? Page.ActualWidth:470);

    void Sync()
    {
        bool[] done=[State.File==Input.Valid && State.ToolkitOk && State.Facts?.Valid==true,State.Count!=0,State.ExportReady];
        int current=Array.IndexOf(done,false);
        var steps=new Grid{Width=IndicatorWidth(), HorizontalAlignment=HorizontalAlignment.Left};
        string[] keys=["Original firmware","Feature groups","steps.export"];
        for(int i=0;i<3;i++)
        {
            var badge=done[i] ? Mark(size:20) : Dot((i+1).ToString(),20,i==current ? "Accent":"Button",i==current ? "White":"Muted");
            steps.ColumnDefinitions.Add(new(){Width=GridLength.Auto});
            var step=Row(badge.Space(right:6),Txt(T(keys[i]),12.3,done[i]||i==current?"Ink":"Muted",i==current));
            Grid.SetColumn(step,i*2); steps.Children.Add(step);
            if(i==2)continue;
            steps.ColumnDefinitions.Add(new(){Width=new(1,GridUnitType.Star),MaxWidth=95});
            var line=new Border{Height=2,Background=B(done[i]?"Green":"Muted"),Opacity=done[i]?.45:.2, Margin=new(10,0,10,0)};
            Grid.SetColumn(line,i*2+1);steps.Children.Add(line);
        }
        Steps.Content=steps;
        SyncChoices();
        clearButton.IsEnabled=State.Count>0;
        SelectionSummary.Content=Row((State.Count==0 ? (FrameworkElement)Glyph("\uECCA",15) : Mark()).Space(right:7),
            Txt(State.Count==0 ? T("No feature group selected"):T("%lld of 4 selected",State.Count),12.5,"Muted"));
        Build.IsEnabled=State.CanBuild;
        Readiness.Content=State.CanBuild ? Mark(size:18) : Glyph("\uECCA",18);
        Status.Text=checkingSetup ? T("Checking the bundled toolkit…") : State.Readiness;
        SyncExport();
    }
    void SyncChoices()
    {
        included.IsChecked=State.Has(State.Focus);
        for(int i=0;i<4;i++)
        {
            bool on=State.Has(i);
            panels[i].Background=B(on?"Selection":"Card");
            panels[i].BorderBrush=B(on?"Accent":"Line");
            panels[i].BorderThickness=new(on?1.6:1);
            rings[i].BorderBrush=B(ShowingRail && i==State.Focus ? "Ring":"Clear");
            ticks[i].Children.Clear();
            ticks[i].Children.Add(on ? Dot("\uE73E",20,"Primary",symbol:true) :
                new Ellipse{Stroke=B("Muted"),Opacity=.48,StrokeThickness=1.5,Width=19,Height=19});
            choices[i].Id("Card"+i,Catalog.Groups[i].Name.Value+" · "+T(on?"Selected":"Not selected"));
        }
    }
    void Choose(int i,bool details)
    {
        bool change=State.Focus!=i;
        if(details) State.Inspect(i); else State.Toggle(i);
        if(change)
        {
            guide.Reset(i,State.Reduced);
            DrawInspector();
        }
        if(details)
        {
            inspector=true;autoHidden=false;LayoutRail();
            if(narrow) included.Focus();
        }
        if(change||details) DetailScroll.ResetTop();
        Sync();
    }
    Grid FeatureCard(int i)
    {
        var f=Catalog.Groups[i];
        ticks[i]=new Grid{Width=20,Height=20};
        var description=Txt(f.Summary.Value,12.5,"Muted").Space(6);
        description.MinHeight=35; description.ToolTip=f.Summary.Value;
        var head=Stack(Docked(null,Txt(f.Name.Value,15.5,"Ink",true),ticks[i]),
            Txt(f.Id,11.5,"Muted",mono:true).Space(3),description);
        var limits=Row(Glyph("\uE7BA",12,"Orange").Space(right:6),Txt(T("%lld known limits",f.Limits.Length),11.5,"Orange"));
        var content=new DockPanel();
        var bottom=Stack(Rule(10),limits);
        DockPanel.SetDock(bottom,Dock.Bottom);content.Children.Add(bottom);
        content.Children.Add(Docked(FeatureIcon(i).Space(right:13),head));
        var select=choices[i]=Btn(content,()=>Choose(i,false),bare:true);
        select.Tag="feature";
        select.VerticalAlignment=VerticalAlignment.Stretch;
        select.HorizontalContentAlignment=HorizontalAlignment.Stretch;
        select.VerticalContentAlignment=VerticalAlignment.Stretch;
        select.Padding=new Thickness(14,14,14,12);
        panels[i]=Box(select,"Card",14,0,"Line");
        rings[i]=Box(panels[i],"Clear",17,0,"Clear").Space(4,4,4,4);
        rings[i].BorderThickness=new(3);
        // Siblings: the details button cannot bubble through the selection button.
        var details=Btn(Row(Txt(T("Details"),11.5,"Accent",true),Glyph("\uE76C",10,"Accent").Space(left:4)),
            ()=>Choose(i,true),bare:true).Id("Details"+i,T("Show details")+" · "+f.Name.Value);
        details.HorizontalAlignment=HorizontalAlignment.Right;
        details.VerticalAlignment=VerticalAlignment.Bottom;
        details.Margin=new Thickness(0,0,17,15);
        return new Grid{Children={rings[i],details}};
    }
}
