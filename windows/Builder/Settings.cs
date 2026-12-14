namespace Z8;

public partial class MainWindow
{
    void OpenSettings(object? sender, RoutedEventArgs? e) => SettingsSheet();

    bool saveFailed;
    void SettingsSheet()
    {
        SheetStart(524);
        var sections=SheetContent.Children;
        sections.Add(Row(Glyph("\uE713",19,"Ink").Space(right:9),Txt(T("Settings"),17,"Ink",true)).Space(0,14));
        DockPanel Field(string key,FrameworkElement control)
        {
            control.HorizontalAlignment=HorizontalAlignment.Right;
            return Docked(Txt(T(key),13,"Ink",true).Space(right:10),control).Space(7,7);
        }
        Border Group(params UIElement[] lines)
        {
            var stack=Stack();
            foreach(var line in lines)
            {
                if(stack.Children.Count>0)stack.Children.Add(Rule(0));
                stack.Children.Add(line);
            }
            return Box(stack.Space(2,2,12,12),"Soft",12);
        }
        void RefreshSettings(){Draw(); SettingsSheet();}
        var language=Btn(Row(Txt(LanguagePreference<0 ? T("System (%@)",Native[SystemLanguage]):Native[Lang]),
            Glyph("\uE70D",11).Space(left:12)),()=>{},bare:true).Id("Language");
        language.Click+=(_,_)=>{
            PopupMenu(language,Enumerable.Range(-1,4).Select(i=>(
                i==-1?T("System (%@)",Native[SystemLanguage]):Native[i],
                (Action)(()=>{LanguagePreference=i;RefreshSettings();}))));
        };
        var appearance=Row();
        string[] styles=["System","Light","Dark"];
        for(int i=0;i<3;i++)
        {
            int n=i;
            var button=Btn(T(styles[i]),()=>{App.Theme(n);RefreshSettings();},primary:App.Appearance==i,bare:App.Appearance!=i)
                .Id("Theme"+i);
            button.MinWidth=68;button.Padding=new(11,4,11,4);
            appearance.Children.Add(button);
        }
        var notice=Txt(T("MotionSaveError"),12,"Error");
        void ShowError()=>notice.Visibility=saveFailed ? Visibility.Visible : Visibility.Collapsed;
        var reduce=Check("",State.Reduced,on=>{
            State.Reduced=on;
            guide.Motion(on);
            saveFailed=!MotionPreference.Write(on);
            ShowError();
        }).Id("Motion",T("Motion"));
        sections.Add(Group(Field("Language",language),Field("Appearance",Box(appearance,"Button",8,1)),Field("Motion",reduce)));
        sections.Add(notice.Space(6));ShowError();
        sections.Add(Txt(T("SystemNote"),11.7,"Muted").Space(8,0,10,8));
        sections.Add(Txt(T("ReadyKit")+" · "+T("Offline"),13.5,"Ink",true).Space(19,8,10));
        sections.Add(Group(Field("Version",Txt(State.Kit?.Tag ?? "—",13,"Muted")),
            Field("Source commit",Txt(State.Kit?.Commit[..12] ?? "—",13,"Muted",mono:true)),
            Field("File check",Row(Mark(State.ToolkitOk).Space(right:8),Txt(State.Kit is {} kit ? T("%lld files match the release manifest",kit.Members) : T("Skipped"),13,State.ToolkitOk?"Green":"Error"))),
            Field("Supported input",Txt(T("Original Z8 C 3.11"),13,"Muted"))));
        sections.Add(Txt(T("About"),13.5,"Ink",true).Space(19,8,10));
        sections.Add(Group(Field("Copyright",Txt(T("© 2026 Xinmiao Zhao and contributors"),12.5,"Muted")),
            Field("Repository",Link("github.com/XinmiaoZhao/NikonFirmwarePatch","")),
            Field("License",Link("GPL-3.0-only","LICENSE")),
            Txt(Sentence("This project is not affiliated"),12,"Muted").Space(9,9)));
        Buttons(Btn(T("Done"),Dismiss,true).Id("Done"));
    }
}
