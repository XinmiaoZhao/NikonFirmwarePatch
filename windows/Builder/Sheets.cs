using System.IO;
using Z8.Backend;
using System.Runtime.InteropServices;

namespace Z8;

public partial class MainWindow
{
    IInputElement? previousFocus;
    bool limitsOpen, logOpen;
    static readonly string[] StepTitles=["Check input","Build firmware","Verify independently","Read back"];
    static readonly string[] StepDetails=["Length, SHA-256","Compose the selected","verify.py,","Re-read the .bin"];

    void SheetStart(double width=580, bool preserve=false)
    {
        if(!HasSheet)
        {
            previousFocus=Keyboard.FocusedElement;
            Workspace.IsHitTestVisible=false;
            KeyboardNavigation.SetTabNavigation(Workspace,KeyboardNavigationMode.None);
            Overlay.Visibility=Visibility.Visible;
            PageScroll.ClearWheel();DetailScroll.ClearWheel();
            UpdatePlayback();
        }
        Sheet.MaxWidth=width;
        SheetContent.Children.Clear(); Actions.Children.Clear();
        if(!preserve)SheetScroll.ResetTop();
        Dispatcher.BeginInvoke(DispatcherPriority.Loaded,()=>{
            if(HasSheet) Sheet.MoveFocus(new TraversalRequest(FocusNavigationDirection.First));
        });
    }
    void Dismiss()
    {
        if(State.Stage==Flow.Running) {CancelBuild();return;}
        latest=null;
        State.Close();
        guide.CloseExpanded();
        Workspace.IsHitTestVisible=true;
        KeyboardNavigation.SetTabNavigation(Workspace,KeyboardNavigationMode.Continue);
        Overlay.Visibility=Visibility.Collapsed;
        SheetScroll.ClearWheel();UpdatePlayback();
        SheetContent.Children.Clear();Actions.Children.Clear();
        if(previousFocus is UIElement {IsVisible:true} element)element.Focus();
        else Settings.Focus();
        Sync();
    }
    void Buttons(params Button[] buttons)
    {
        var row=new WrapPanel{ HorizontalAlignment=HorizontalAlignment.Right };
        foreach(var b in buttons)
        {
            b.Tag="pill";
            b.Padding=new(15,6,15,6);
            row.Children.Add(b.Space(7,left:7));
        }
        Actions.Children.Add(row.Space(10));
    }
    void TitleRow(UIElement icon,string title,string sub,string color="Muted")
    {
        var text=Stack(Txt(title,17.5,"Ink",true),Txt(sub,13,color).Space(4));
        text.VerticalAlignment=VerticalAlignment.Center;
        SheetContent.Children.Add(Docked(new Border{Child=icon,Width=49,Margin=new(0,0,14,0)},text).Space(0,17));
    }
    static DockPanel Summary(string label,string value,bool mono=false)
    {
        var text=Txt(label,12.7,"Muted");text.Width=84;text.VerticalAlignment=VerticalAlignment.Top;
        var item=Txt(value,mono?13:12.7,"Ink",false,mono);
        return Docked(text,item).Space(0,7);
    }
    void BeginBuild(object? sender,RoutedEventArgs? e)
    {
        if(HasSheet || !State.CanBuild)return;
        State.Confirm();
        RiskSheet();
    }
    void RiskSheet()
    {
        limitsOpen=false;
        SheetStart();
        var warning=new Grid{Width=44,Height=41};
        warning.Children.Add(new System.Windows.Shapes.Path { Fill=B(App.Dark?"#FBD624":"#424244"),
            Data=Geometry.Parse("M18,5 Q22,-2 26,5 L42,33 Q46,40 38,40 H6 Q-2,40 2,33 Z")});
        warning.Children.Add(Txt("!",22,App.Dark?"#222222":"#FBD624",true).Space(9,left:18));
        TitleRow(warning,T("Before You Build Experimental Firmware"),Sentence("This step only"));
        var risks=Stack();
        string[] icons=["\uE945","\uE9D5","\uE7F1","\uE7A7","\uE8A5"];
        string[] lines=["This is unofficial","Offline checks cover","The app never","Avoid irreplaceable","This project is not"];
        for(int i=0;i<lines.Length;i++)
        {
            var icon=Glyph(icons[i],14,"Orange").Space(2,right:12);icon.VerticalAlignment=VerticalAlignment.Top;
            risks.Children.Add(Docked(icon,Txt(Sentence(lines[i]),12.5)).Space(i==0 ? 0:9));
        }
        SheetContent.Children.Add(Box(risks,"Soft",13,16).Space(0,17));
        SheetContent.Children.Add(Summary(T("Original firmware"),State.PathName,true));
        SheetContent.Children.Add(Summary(T("Groups"),State.Names));
        SheetContent.Children.Add(Summary(T("Identity"),State.Identity+"  ·  "+State.Filename,true));
        SheetContent.Children.Add(Summary(T("Export to"),State.Destination,true));
        var limits=Stack();
        var toggle=Btn("",()=>{},bare:true).Id("Limits");
        void Expand()
        {
            toggle.Content=Row(Glyph(limitsOpen?"\uE70D":"\uE76C",11).Space(right:8),
                Txt(T("Known limits of the selected groups (%lld)",State.Limits),12.5,"Ink",true));
            limits.Visibility=limitsOpen ? Visibility.Visible : Visibility.Collapsed;
        }
        toggle.Click+=(_,_)=>{limitsOpen=!limitsOpen;Expand();if(limitsOpen)toggle.BringIntoView();};
        toggle.HorizontalAlignment=HorizontalAlignment.Left;
        foreach(int i in State.Selected)
        {
            var group=Catalog.Groups[i];
            limits.Children.Add(Txt(group.Name.Value,14,"Ink",true).Space(12,8));
            foreach(var item in group.Limits) limits.Children.Add(LimitBox(item));
        }
        Expand();
        SheetContent.Children.Add(toggle);SheetContent.Children.Add(limits);
        Actions.Children.Add(Rule(15));
        var start=Btn(T("Start Build"),StartBuild,true).Id("Start");
        start.IsEnabled=false;
        var ack=Check(Sentence("I have read"),false,on=>{
            State.Acknowledged=on;start.IsEnabled=State.CanStart;
        }).Id("Ack");
        Actions.Children.Add(ack);
        Buttons(Btn(T("Cancel"),Dismiss).Id("Cancel"),start);
    }
    static void Copy(string text, Button b)
    {
        try {Clipboard.SetText(text);b.Content=T("Copied");}
        catch(ExternalException){b.Content=T("CopyError");}
    }
    void ProgressSheet()
    {
        bool running=State.Stage==Flow.Running;
        bool cancelled=State.Stage==Flow.Cancelled;
        SheetStart(preserve:State.StepIndex>0);
        TitleRow(running?Glyph("\uE90F",34,"Accent"):Mark(false,39),
            running?T("Building %@",State.Filename):T("Build Stopped"),
            running?(stopping?T("Stopping"):Sentence("Keep the app open")):FailureMessage(),
            running ? "Muted":"Error");
        var steps=Stack();
        var log=new List<string>{State.Identity+" · "+string.Join(", ",State.Frozen!.Features)};
        for(int i=0;i<4;i++)
        {
            bool active=i==State.StepIndex,done=i<State.StepIndex;
            var dot=done ? Mark(size:20) : active && !running ? Mark(false,20) :
                Dot((i+1).ToString(),20,active?"Primary":"Button",active?"White":"Muted");
            var label=T(StepTitles[i]);
            var desc=Sentence(StepDetails[i]);
            if(active||done)log.Add($"{i+1}  {(done?"OK":running?"…":cancelled?"STOP":"ERROR")}  {label}");
            var row=Docked(dot.Space(right:12),Stack(Txt(label,13.5,active?"Accent":done?"Ink":"Muted",true),
                Txt(desc,12,"Muted").Space(2)),Txt(done?"✓":active&&running?"…":"",12,"Muted").Space(left:6));
            steps.Children.Add(row.Space(6,6));
        }
        if(!running)log.Add(FailureMessage());
        SheetContent.Children.Add(Box(steps,"Soft",12,12));
        var logText=string.Join(Environment.NewLine,log);
        var detail=Box(Txt(logText,12,"Ink",false,true),"Soft",9,11);
        var expander=Btn("",()=>{},bare:true).Id("Log");
        expander.HorizontalAlignment=HorizontalAlignment.Left;
        void UpdateLog()
        {
            detail.Visibility=logOpen?Visibility.Visible:Visibility.Collapsed;
            expander.Content=Row(Glyph(logOpen?"\uE70D":"\uE76C",11).Space(right:7),Txt(T("Detailed log"),12.5,"Ink",true));
        }
        expander.Click+=(_,_)=>{logOpen=!logOpen;UpdateLog();};
        UpdateLog();
        SheetContent.Children.Add(expander.Space(11,4));
        SheetContent.Children.Add(detail);
        var copy=Btn(T("Copy Log"),()=>{});
        copy.Click+=(_,_)=>Copy(logText,copy);
        Buttons(copy,running?Btn(T("Cancel Build"),CancelBuild).Id("Stop"):Btn(T("Close"),Dismiss,true).Id("Close"));
    }

}
