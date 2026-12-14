using Microsoft.Win32;

namespace Z8;

public partial class MainWindow
{
    TextBlock versionHint=null!, tagHint=null!, nameHint=null!, folderHint=null!, fileHint=null!;
    StackPanel exportWarnings=null!;

    void DrawExport()
    {
        TextBox Field(string id, string label, string value, int length, Action<string> set)
        {
            var box=new TextBox {Text=value, Width=length<=5 ? 82:128, MaxLength=length,
                VerticalAlignment=VerticalAlignment.Top}.Id(id,T(label));
            box.TextChanged+=(_,_)=>{set(box.Text);Sync();};
            return box.Space(right:10);
        }
        DockPanel Line(string key,UIElement control)
        {
            var label=Txt(T(key),13,"Muted");
            label.Width=Lang==0 ? 93:78;
            return Docked(label,control).Space(0,14);
        }
        var version=Field("Version","export.version",State.Version,5,s=>State.Version=s);
        var tag=Field("Tag","Internal tag",State.Tag,2,s=>State.Tag=s);
        var choose=Btn(T("Choose…"),()=>{
            var dialog=new OpenFolderDialog { Title=T("Choose Export Location…"), Multiselect=false };
            if(dialog.ShowDialog(this)==true)
            {
                if(!System.IO.Path.IsPathFullyQualified(dialog.FolderName)
                    || !char.IsAsciiLetter(dialog.FolderName[0])
                    || new System.IO.DriveInfo(dialog.FolderName[..3]).DriveType!=System.IO.DriveType.Fixed)
                {
                    MessageBox.Show(this,T("LocalOnly"),T("Choose Export Location…"));
                    return;
                }
                State.Folder=dialog.FolderName;
                Sync();
            }
        }).Id("Folder");
        folderHint=Txt("");folderHint.TextTrimming=TextTrimming.CharacterEllipsis;folderHint.TextWrapping=TextWrapping.NoWrap;
        var location=Docked(Glyph("\uE8B7",16,"Accent").Space(right:7),folderHint);
        fileHint=Txt("",11.5);
        var chips=new WrapPanel();
        foreach(var item in new[]{fileHint,Txt("manifest.json",11.5),Txt("SHA256SUMS.txt",11.5)})
            chips.Children.Add(Box(item.Space(0,0,5,5),"Soft",12,3,"Line").Space(5,right:6));
        var controls=Stack();
        var advanced=Btn(Row(Glyph(State.Advanced?"\uE70D":"\uE76C",11).Space(right:7),
            Txt(T("Advanced"),12.5,"Ink",true)),()=>{ State.Advanced=!State.Advanced; DrawExport(); },bare:true).Id("Advanced");
        advanced.HorizontalAlignment=HorizontalAlignment.Left;
        controls.Children.Add(advanced);
        if(State.Advanced)
        {
            controls.Children.Add(Line("Patch code",Txt(Sentence("Uses the reviewed"),12.5,"Muted")));
        }
        ExportBox.Child=Stack(Line("export.version",Docked(version,versionHint=Txt("",12.5))),
            exportWarnings=Stack(),Line("Internal tag",Docked(tag,tagHint=Txt("",12.5))),
            Line("export.location",Docked(null,Box(location,"Soft",6,6).Space(right:10),choose)),
            Line("PreviewFiles",Stack(nameHint=Txt("",12.8,"Ink",true,true),chips)),Rule(2),controls.Space(8));
        SyncExport();
    }

    void SyncExport()
    {
        if(versionHint==null)return;
        versionHint.Text=State.Version.Length==0 ? Sentence("Enter NN.NN") : State.ValidVersion
            ? Sentence("Format NN.NN") : Sentence("Use two digits");
        versionHint.Foreground=B(State.ValidVersion || State.Version.Length==0 ? "Muted":"Error");
        tagHint.Text=State.ValidTag ? Sentence("One lowercase letter", State.ValidVersion ? State.Version:"NN.NN", State.Tag)
            : Sentence("Use one lowercase");
        tagHint.Foreground=B(State.ValidTag?"Muted":"Error");
        folderHint.Text=State.Folder.Length==0 ? T("Not chosen") : State.Folder;folderHint.ToolTip=State.Folder;
        nameHint.Text=State.FolderName+@"\";
        fileHint.Text=State.Filename;
        exportWarnings.Children.Clear();
        if(State.ValidVersion && State.Version.StartsWith("00."))
            exportWarnings.Children.Add(Txt(Sentence("00.xx"),12,"Orange").Space(0,10));
        if(State.Reused) exportWarnings.Children.Add(Txt(T("History",State.Identity),12,"Orange").Space(0,10));
    }

    void DrawInspector()
    {
        var group=Catalog.Groups[State.Focus];
        Detail.Children.Clear();
        void Add(UIElement item) => Detail.Children.Add(item);
        void Section(string key,int? count=null)
        {
            var title=Row(Txt(T(key).ToUpperInvariant(),11.5,"Muted",true));
            if(count!=null)title.Children.Add(Box(Txt(count.ToString()!,11,"Orange",true).Space(left:5,right:5),"Warning",10,1).Space(left:6));
            Add(title.Space(21,9));
        }
        Add(Docked(FeatureIcon(State.Focus,46).Space(right:12),
            Stack(Txt(group.Name.Value,17,"Ink",true),Txt("--features "+group.Id,11.5,"Muted",mono:true).Space(2))));
        included=Check(T("Include in this build"),State.Has(State.Focus),on=>{
            if(State.Has(State.Focus)==on)return;
            State.Toggle(State.Focus);
            Sync();
        }).Id("Include");
        Add(included.Space(12));
        Section("Operation Guide");
        Add(guide.Player(ExpandGuide));
        Add(Txt(T("Illustration"),11.5,"Faint").Space(6));
        Section("inspector.about");
        var intro=Txt(group.Intro.Value,12.7); intro.LineHeight=18;
        Add(intro);
        Section("Includes");
        foreach(var item in group.Includes)
        {
            var symbol=Glyph("\uE73E",12,"Accent").Space(3,right:8);
            symbol.VerticalAlignment=VerticalAlignment.Top;
            Add(Docked(symbol,Txt(item.Value,12.7)).Space(0,7));
        }
        Section("Camera Controls");
        Add(Docked(Glyph("\uE722",15,"Muted").Space(right:9),Txt(group.CameraEntry.Value,12.7)));
        Section("Known Limits",group.Limits.Length);
        foreach(var limit in group.Limits) Add(LimitBox(limit));
        Section("Documentation");
        foreach(var doc in group.Docs) Add(Link(doc.Title.Value,doc.Path));
        Add(Link(T("All known issues"),"docs/known-issues.md"));
    }

    void ExpandGuide()
    {
        SheetStart(884);
        var feature=Catalog.Groups[State.Focus];
        SheetContent.Children.Add(Docked(FeatureIcon(State.Focus,36).Space(right:12),
            Stack(Txt(T("Operation Guide")+" · "+feature.Name.Value,16,"Ink",true),
            Txt(T("Illustration"),12,"Muted"))).Space(0,16));
        SheetContent.Children.Add(guide.ExpandedPlayer());
        UpdatePlayback();
        Buttons(Btn(T("Done"),Dismiss,true).Id("Done"));
    }
}
