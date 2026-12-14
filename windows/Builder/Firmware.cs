using System.IO;
using Microsoft.Win32;
using System.Windows.Shapes;
using Z8.Backend;
using Path = System.IO.Path;

namespace Z8;

public partial class MainWindow
{
    readonly Pipeline pipeline;
    CancellationTokenSource? inspection;
    readonly HashSet<Task> checks = new();
    bool checkingCli, checkingSetup = true;
    string? setupError;

    void ShowSetup()
    {
        Toolkit.Content = State.ToolkitOk || checkingSetup ? null :
            Box(Docked(Glyph("\uE7BA",20,"Error").Space(right:12),Stack(
                Txt(T("Unavailable"),14,"Error",true),
                Txt(T("SetupIssue"),12.5,"Muted").Space(4),
                Txt(setupError=="Local path"?T("MissingConfig"):setupError??"",12,"Muted").Space(3)),
                Mini(T("Retry"),()=>StartCheck(State.PathName)).Id("Retry")),"Warning",14,15,"Error").Space(20);
    }

    void Pick()
    {
        if (HasSheet || closing) return;
        var dialog = new OpenFileDialog {Title=T("Open Original Firmware…"),Filter="Nikon Z8 (*.bin)|*.bin|*.*|*.*",
            Multiselect=false,CheckFileExists=true};
        if(dialog.ShowDialog(this)==true) StartCheck(dialog.FileName);
    }
    static string? Dropped(DragEventArgs e) => e.Data.GetData(DataFormats.FileDrop) is string[] {Length:1} paths
        && File.Exists(paths[0]) ? paths[0] : null;
    void DragFirmware(object sender,DragEventArgs e)
    {
        e.Effects=!HasSheet && Dropped(e)!=null ? DragDropEffects.Copy : DragDropEffects.None;
        FileZone.Opacity=.72; e.Handled=true;
    }
    void LeaveFirmware(object sender,DragEventArgs e) => FileZone.Opacity=1;
    void DropFirmware(object sender,DragEventArgs e)
    {
        FileZone.Opacity=1;
        if(!HasSheet && Dropped(e) is string path) StartCheck(path);
        e.Handled=true;
    }

    internal async void StartCheck(string path)
    {
        if(HasSheet || closing) return;
        inspection?.Cancel();
        using var own = new CancellationTokenSource();
        inspection=own;
        State.PathName=path;
        State.Facts=null;
        State.File=path=="" ? Input.Empty : Input.Checking;
        checkingCli=false;
        checkingSetup=true;
        setupError=null;
        State.Kit=null;
        ReleaseLabel.Text="";
        DrawInput(); ShowSetup(); Sync();
        var job=Inspect(path,own);
        checks.Add(job);
        try { await job; }
        finally
        {
            checks.Remove(job);
            if(inspection==own)
            {
                inspection=null;
                checkingSetup=false;
                Draw();
            }
        }
    }

    async Task Inspect(string path,CancellationTokenSource own)
    {
        var ct=own.Token;
        try
        {
            Release? kit=null;
            try { kit=await pipeline.SetupAsync(ct); }
            catch(SetupException e) { if(own==inspection) setupError=e.Message; }
            ct.ThrowIfCancellationRequested();
            if(own!=inspection)return;
            State.Kit=kit;
            checkingSetup=false;
            if (path=="")return;
            var facts=await pipeline.InspectAsync(path,ct,()=>{
                if(inspection==own){ checkingCli=true; DrawInput(); }
            });
            if(own!=inspection || ct.IsCancellationRequested)return;
            State.Facts=facts;
            if(facts.Error is SetupException problem){State.Kit=null;setupError=problem.Message;}
            State.File=facts.Valid && State.ToolkitOk ? Input.Valid : Input.Invalid;
        }
        catch(OperationCanceledException) { if(inspection==own && !closing) State.File=Input.Invalid; }
        catch(Exception e)
        {
            if(own!=inspection)return;
            State.File=Input.Invalid;
            State.Facts=new(null,null,null,e);
        }
    }

    void DrawInput()
    {
        FileZone.Children.Clear();
        if(State.File==Input.Empty)
        {
            var title=Txt(T("Drop"),14,"Ink",true).Space(8,4);
            var links=Row(Btn(T("Choose File…"),Pick).Id("Pick"),Link(T("Getting official C 3.11"),"#readme").Space(left:9));
            var note=Txt(T("DropNote"),11.5,"Muted").Space(0,10);
            title.HorizontalAlignment=links.HorizontalAlignment=note.HorizontalAlignment=HorizontalAlignment.Center;
            FileZone.Children.Add(Box(Stack(Glyph("\uE896",30),title,note,links),"Card",14,19));
            FileZone.Children.Add(new Rectangle {Stroke=B("Muted"),StrokeThickness=1.3,Opacity=.52,
                StrokeDashArray=new DoubleCollection{6,5},RadiusX=14,RadiusY=14,IsHitTestVisible=false});
            return;
        }
        var facts=State.Facts;
        bool valid=State.File==Input.Valid && State.ToolkitOk, checking=State.File==Input.Checking;
        string bytes=facts?.Bytes is long size ? T("%@ bytes",size.ToString("N0")) : T("Skipped");
        var icon=new Grid{Children={Glyph("\uE7C3",30,"Faint"),new Ellipse{Fill=B(checking?"Muted":valid?"Green":"Error"),
            Stroke=B("Card"),StrokeThickness=1.5,Width=11,Height=11,HorizontalAlignment=HorizontalAlignment.Right,VerticalAlignment=VerticalAlignment.Bottom}}};
        var name=Txt(Path.GetFileName(State.PathName),14,"Ink",true);
        name.ToolTip=State.PathName;
        var row=Docked(icon.Space(right:14),Stack(name,
            Txt(checking ? T(checkingCli?"Running patch.py --check…":"Computing SHA-256…") : bytes+"  ·  "+T("DropNote"),
                12.5,"Muted").Space(2)),Btn(T("Replace…"),Pick).Id("Replace")).Space(16,16,18,18);
        var content=Stack(row);
        if(checking) content.Children.Add(new ProgressBar{IsIndeterminate=true,Height=5,Foreground=B("Accent")}.Space(0,17,18,18));
        else
        {
            DockPanel Line(bool? good,string key,string detail)
            {
                var label=Txt(key,12.5); label.Width=Page.ActualWidth is >0 and <520 ? 108:148;
                FrameworkElement mark=good is bool ok?Mark(ok,13):Dot("–",13,"Button","Muted");
                return Docked(Row(mark.Space(right:10),label),Txt(detail,12.5,"Muted")).Space(0,8);
            }
            content.Children.Add(Rule(0).Space(left:18));
            var hash=facts?.Hash;
            content.Children.Add(Stack(Line(facts?.Bytes==null?null:facts.LengthOk,T("File length"),bytes),
                Line(hash==null?null:facts!.HashOk,"SHA-256",hash==null?T("Skipped"):
                    T(facts!.HashOk?"Matches original C 3.11":"Does not match original C 3.11")+"   "+hash[..10]+"…"+hash[^8..]),
                Line(facts?.HashOk!=true || !State.ToolkitOk?null:valid,T("Toolkit check"),valid ?
                    T("Container, modules and CRC pass · identity %@",facts!.Identity!) :
                    facts?.HashOk==true && State.ToolkitOk ? T("BadInput"):T("Skipped"))).Space(14,7,18,18));
            if(!valid && facts?.Error is not SetupException)content.Children.Add(Txt(facts?.Error?.Message ?? (facts==null?T("BadInput"):Sentence("This may be C 3.12")),
                12.5,"Error").Space(0,15,18,18));
        }
        FileZone.Children.Add(Box(content,"Card",14,0,"Line"));
    }
}
