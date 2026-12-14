using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using Z8.Backend;

namespace Z8;

public partial class MainWindow
{
    Outcome? latest;
    CancellationTokenSource? building;
    Task? operation;
    bool stopping, closing, canClose;
    internal event Action<ProgressEvent>? ProcessEvent;
    internal Outcome? Latest => latest;
    internal bool CheckingSetup => checkingSetup;

    void StartBuild()
    {
        if(building!=null || State.Stage!=Flow.Confirm)return;
        if(!State.CanStart)
        {
            Dismiss();
            Status.Text=T("CommitChanges");
            return;
        }
        State.Start();
        operation=ExecuteAsync(State.Frozen!);
    }

    async Task ExecuteAsync(Request request)
    {
        using var own = new CancellationTokenSource();
        building=own;
        stopping=logOpen=false;
        latest=null;
        ProgressSheet();
        var progress = new Progress<ProgressEvent>(evt=>{
            if(building!=own || State.Stage!=Flow.Running)return;
            ProcessEvent?.Invoke(evt);
            State.StepIndex=(int)evt.Phase;
            if(evt.ProcessId==null)ProgressSheet();
        });
        latest=await Task.Run(()=>pipeline.BuildAsync(request,((IProgress<ProgressEvent>)progress).Report,own.Token));
        State.Finish(latest);
        building=null;
        if(latest.Failure is {} failure)
        {
            State.StepIndex=(int)failure.Step;
            if(latest.Blocked)setupError=T("Unconfirmed");
            else if(failure.Cause is SetupException)setupError=failure.Cause.Message;
            Draw();
            ProgressSheet();
            SheetScroll.ScrollToTop();
        }
        else ResultSheet(latest.Result!);
    }
    void CancelBuild()
    {
        if(building==null || stopping)return;
        stopping=true;
        building.Cancel();
        ProgressSheet();
    }
    async void StopBeforeClose(object? sender, CancelEventArgs e)
    {
        if(canClose || (!closing && checks.Count==0 && building==null))return;
        e.Cancel=true;
        if(closing)return;
        closing=true;
        inspection?.Cancel();
        CancelBuild();
        // Even an already-completed task must not re-enter Window.Close from inside Closing.
        await Dispatcher.Yield();
        await Task.WhenAll(checks.ToArray());
        if(operation!=null)await operation;
        if(latest?.Failure?.Remains.Length>0){closing=false;return;}
        canClose=true;
        Close();
    }

    string FailureMessage()
    {
        var f=latest!.Failure!;
        if(latest.Blocked)return T("Unconfirmed")+"\n"+f.Cause.Message+"\n"+string.Join("\n",f.Remains);
        var reason=f.Cancelled ? T("The build was cancelled.") : f.Cause switch {
            OutputExistsException => T("Existing")+"\n"+f.Cause.Message,
            TimeoutException => T("Deadline"),
            SetupException => T("SetupIssue"),
            _ => f.Step switch {
                Phase.Verify => Sentence("Independent verification failed"),
                Phase.Readback => Sentence("Read-back verification failed"),
                _ => T("The build did not complete.")
            }
        };
        if(!f.Cancelled && f.Cause is not OutputExistsException)reason+="\n"+f.Cause.Message;
        return reason+"\n"+(f.Remains.Length==0 ? T("Clean") : T("Residual")+"\n"+string.Join("\n",f.Remains));
    }

    void ResultSheet(Result result)
    {
        var r=result.Request;
        SheetStart();
        TitleRow(Mark(size:43),T("Firmware Built and Verified Offline"),T("Completed"),"Green");
        if(latest?.CleanupWarning is {} path)
            SheetContent.Children.Add(Txt(T("CleanupWarning")+"\n"+path,13,"Orange",true).Space(0,10));
        var location=Summary(T("Location"),@"…\"+Path.GetFileName(r.Destination),true);
        location.ToolTip=r.Destination;
        var card=Stack(Docked(Glyph("\uE950",27,"Accent").Space(right:15),
                Stack(Txt(r.Filename,14.5,"Ink",true),Txt(T("%@ bytes",result.Bytes.ToString("N0")),12.5,"Muted"))),
            Rule(15),Summary(T("Identity"),r.Identity,true),Summary(T("Groups"),State.Names),
            Summary("SHA-256",result.Hash[..32]+"\n"+result.Hash[32..],true),location);
        SheetContent.Children.Add(Box(card,"Card",13,15,"Line"));
        SheetContent.Children.Add(Txt(Sentence("Offline verification is not"),12,"Muted").Space(12));
        var extra=Stack();SheetContent.Children.Add(extra);
        var copy=Btn(T("Copy SHA-256"),()=>{}).Id("Copy");
        var manifest=Btn(T("View Manifest"),()=>{}).Id("Manifest");
        var explorer=Btn(T("Reveal"),()=>{},true).Id("Reveal");
        bool reading=false;
        async Task WithCurrentResult(Action use)
        {
            if(reading || latest?.Result!=result)return;
            reading=true;
            try
            {
                var fresh=await Task.Run(()=>Pipeline.Readback(r.Destination,r,result.Hash,default));
                if(fresh!=result) throw new InvalidDataException();
                if(latest?.Result==result && IsVisible)use();
            }
            catch(Exception)
            {
                if(latest?.Result!=result || !IsVisible)return;
                Dismiss();
                SheetStart();
                TitleRow(Mark(false,39),T("OutputLost"),r.Destination,"Error");
                Buttons(Btn(T("Close"),Dismiss,true).Id("Close"));
            }
            finally { reading=false; }
        }
        copy.Click+=async (_,_)=>await WithCurrentResult(()=>Copy(result.Hash,copy));
        manifest.Click+=async (_,_)=>await WithCurrentResult(()=>{
            bool opened=extra.Tag as string=="json";
            extra.Children.Clear();extra.Tag=opened?null:"json";
            if(opened)return;
            var viewer=new TextBox {Text=result.Manifest,IsReadOnly=true,Height=245,
                VerticalScrollBarVisibility=ScrollBarVisibility.Auto,HorizontalScrollBarVisibility=ScrollBarVisibility.Auto,
                FontFamily=new FontFamily("Consolas"),FontSize=12,TextWrapping=TextWrapping.NoWrap}.Id("Json");
            extra.Children.Add(viewer.Space(10));
            viewer.BringIntoView();
        });
        explorer.Click+=async (_,_)=>await WithCurrentResult(()=>{
            try { Process.Start(new ProcessStartInfo(r.Destination){UseShellExecute=true,Verb="open"})?.Dispose(); }
            catch(Win32Exception) { extra.Children.Add(Txt(T("OpenError"),13,"Error")); }
        });
        explorer.ToolTip=r.Destination;
        Buttons(copy,manifest,Btn(T("Done"),Dismiss).Id("Done"),explorer);
    }
}
