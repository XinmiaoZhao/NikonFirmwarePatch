namespace Z8;

internal sealed partial class CameraFrame
{
    static Item[] VideoRows(string type="N-RAW 3:2",string log="N-Log",string size="4.1K 120p")=>[
        new(S("storageFolder"),"NCZ_8"),new(S("fileNaming"),"DSC"),new(S("destination"),"CFe"),
        new(S("videoFileType"),type),new(S("logSettings"),log),new(S("frameSize"),size),new(S("qualityNRAW"),"HIGH")];
    static Item[] FrameSizes()
    {
        string[] rates=["30p","25p","24p","120p","100p","60p","50p","30p","25p","24p"];
        return rates.Select((rate,i)=>{
            string wh=i<3?"8256×5504":"4128×2752";
            if(Lang!=0)wh=wh.Replace('×','x');
            return new Item("[FX] "+wh+";"+(rate.Length>3?" ":Lang==0?"   ":"  ")+rate);
        }).ToArray();
    }
    void Video()
    {
        if(t<4)Pages(1.5,
            ()=>Menu("videoMenu",VideoRows("N-RAW",size:"4.1K 60p"),Glide(.4,1,3),Flash(1.2),main:true),
            ()=>Menu("videoFileType",new[]{"nraw","nraw32","proresRAW","prores422","h265_10","h265_8","h264"}
                .Select(s=>new Item(S(s),"SDR",false)).ToArray(),Glide(2.3,0,1),Flash(3.4)));
        else if(t<8)Pages(5.4,
            ()=>Menu("videoMenu",VideoRows(size:"4.1K 60p"),Glide(4.3,3,5),Flash(5.1),main:true),
            ()=>Menu("frameSize",FrameSizes(),Glide(6,0,3,.6),Flash(7.5),header:"nraw32",scroll:Glide(6,0,3,.6)));
        else if(t<12){
            double k=P(8.8,10),h=270+50*k,y=10+(320-h)/2;
            Land();Crop(480,h,.78,1,2);
            Label(k<.5?"16:9 · 4128×2322":"3:2 · 4128×2752",10,y+13,16,Gold,197,Font.Mono);
            var x=Chip(k<.5?"N-RAW":"N-RAW 3:2",470,y,right:true);
            x=Chip("FX",x,y,right:true);
            Chip("4.1K 120p",x,y,right:true);
        }
        else if(t<16)
            Menu("qualityNRAW",Names(S("highQuality"),S("fine"),S("normal"),S("basic")),P(13,13.3)+P(14,14.3)+P(15,15.3));
        else if(t<20)Pages(17.6,
            ()=>Menu("desqueeze",Names(S("off"),"1.25x","1.30x","1.33x","1.50x","1.60x","1.80x"),Glide(16.4,0,3,.6),Flash(17.3)),
            ()=>Desqueeze(1+.33*P(18.1,19)));
        else Pages(22,
            ()=>Menu("qualityProRes",Names("ProRes 422 HQ","ProRes 422","ProRes 422 LT","ProRes 422 Proxy"),Glide(20.7,0,2,.45)),
            ()=>Menu("qualityH265",Names("100%  150 Mbps","60%  90 Mbps","45%  68 Mbps","30%  45 Mbps","20%  30 Mbps"),Glide(22.8,0,1)));
    }
    void Desqueeze(double d)
    {
        double h=270/d,top=(320-h)/2;
        Land(0,top,480,h,16.0/9*1.33);
        foreach(int i in new[]{-1,1})foreach(int j in new[]{-1,1}){
            double x=144+i*36,y=top+h*(.36+j*.16);
            Line(x,y,x-i*12,y,Ink,2.5);Line(x,y,x,y-j*12,Ink,2.5);
        }
        Label(FormattableString.Invariant($"{d:0.00}×"),416,21,18,Gold,55,Font.Mono);
    }
    void Playback(string filename)
    {
        Label("▶",10,23,14,Ink);Label(filename,31,23,14,Ink,132,Font.Mono);
    }
    void Log()
    {
        if(t<4)Pages(1.4,
            ()=>Menu("videoMenu",VideoRows(log:"Log3G10"),Glide(.45,3,4),Flash(1.15),main:true),
            ()=>Menu("logSettings",Names("N-Log / BT.2020","S-Log3 / S-Gamut3.Cine","Log3G10 / REDWideGamutRGB"),P(2.1,2.4)+P(3,3.3)));
        else if(t<8)LogScreen(0,false,P(5.3,6.1),false);
        else {
            double slide=480*P(9.9,10.4);
            if(slide<480)LogScreen(-slide,true,1,true);
            if(slide>0)LogScreen(480-slide,false,1,true);
        }
    }
    void LogScreen(double offset,bool first,double assist,bool playback)
    {
        dc.PushTransform(new TranslateTransform(offset,0));
        Land(0,25,480,270,16.0/9,1-assist);
        if(playback)Playback(first?"DSC_0001.NEV":"DSC_0002.NEV");
        var right=Chip(S("viewAssist"),470,10,assist>.5,true);
        Chip(first?"S-Log3":"Log3G10",right,10,true,true);
        dc.Pop();
    }

    void PhotoMenu(string tone,double cursor,double press=0)=>Menu("photoMenu",[
        new(S("primarySlot"),"CFe"),new(S("secondarySlot"),""),new(S("imageArea"),""),
        new(S("toneMode"),tone),new(S("qualitySettings"),""),new(S("sizeSettings"),""),new(S("rawRecording"),"ON")],
        cursor,press,0,true);
    void Tone(string format,double at)=>Menu("toneMode",[new("SDR",format,false),new("HLG")],0,Flash(at),0,footer:true);
    static Item[] Areas()
    {
        string[] badges=["FX","DX","4:3","1:1","16:9","2.39","XPan"];
        string[] labels=Lang==0
            ?["FX    (36×24)","DX   (24×16)","4:3   (32×24)","1:1   (24×24)","16:9 (36×20)","2.39:1 (36×15)","65:24 (36×13)"]
            :["FX   (36x24)","DX   (24x16)","4:3  (32x24)","1:1  (24x24)","16:9 (36x20)","2.39:1 (36x15)","65:24 (36x13)"];
        return labels.Select((s,i)=>new Item(s,Badge:badges[i])).ToArray();
    }
    void Photo()
    {
        if(t<4)Pages(1.3,()=>PhotoMenu("SDR-J",Glide(.4,2,3),Flash(1)),
            ()=>Pages(2.3,()=>Tone("JPEG",2),()=>Menu("sdrFileFormat",Names("JPEG","HEIF"),Glide(2.8,0,1),Flash(3.5),0)));
        else if(t<8)Pages(5.4,()=>Pages(4.6,()=>Tone("HEIF",4.35),()=>PhotoMenu("SDR-H",3)),
            ()=>{
                Land();Layer(.8*Flash(6.1),()=>Fill(0,0,480,320,Brushes.White));
                var playback=P(6.8,7.1);
                if(playback>.5)Playback("DSC_0001.HIF");
                var x=Chip("FINE★",470,10,right:true);
                x=Chip("HEIF",x,10,playback>.5,true);
                Chip("SDR-H",x,10,playback<.5,true);
            });
        else if(t<12)
            Menu("imageArea",Areas(),5*P(8.6,9.4),Flash(11),0,header:"chooseImageArea",scroll:P(8.6,9.4));
        else if(t<16){
            double ratio=1.5+.89*P(12.25,13.05)+(65.0/24-2.39)*P(13.15,13.95);
            var (label,badge)=ratio<1.95?("FX · 8256×5504","FX"):ratio<2.55?("2.39:1 · 8256×3456","2.39"):("65:24 · 8256×3048","XPan");
            double reveal=P(14.25,15.35),h=480/ratio;
            Land();
            Crop(480,h,.72*(1-reveal),t<14.25 ? P(12.2,12.6) : 0);
            if(t>=14.25){
                // The Swift stroke uses 7 DIP of ink and a 5 DIP gap. WPF scales by
                // thickness and square dash caps would add another 2.5 DIP of ink.
                var pen=new Pen(Gold,2.5){DashCap=PenLineCap.Flat,DashStyle=new DashStyle(new double[]{2.8,2.0},0)};
                dc.DrawRectangle(null,pen,new Rect(1.25,(320-h)/2+1.25,477.5,h-2.5));
            }
            Layer(.55*reveal,()=>Fill(10,10,205,26,Black,3));
            Label(label,15,23,16,Gold,198,Font.Mono);
            double x=Chip("HEIF",470,10,right:true);
            Border(x-40,11,40,24,Ink,1.5,3);
            Label(badge,x-20,23,13,Ink,36,Font.Bold,true);
            Layer(P(14.1,14.55),()=>{
                double next=Chip(S("uncroppedRaw"),10,284,true);
                Chip("NEF   FX · 8256×5504",next,284);
            });
        }
        else if(t<20){
            bool ticked=t>=17.35;
            Item Set(string path,int n,bool merged,bool check){
                string state=S(merged?"psMerged":"psNew");
                return Lang==0?new($"{path} {n} shots {state}",Checked:check):
                    new(path,n+S("psShots")+state,false,Checked:check);
            }
            Menu("psMerge",[new(string.Format(S("psSelected"),ticked?1:0)),new(S("psAll")),
                Set("300NCZ_8/DSC_4660",16,false,ticked),Set("300NCZ_8/DSC_4676",4,true,false)],
                Glide(18.2,2,0,.5),Math.Max(Flash(17.3),Flash(19.3)),-1,footer:true);
        }else Merge();
    }
    void Merge()
    {
        double k=P(20.3,21.6),done=P(21.8,22.3);
        for(int i=0;i<4;i++){
            double off=i*22*(1-k),x=65+off+35*k,y=50+off*.6+20*k;
            Layer(i==0?1:1-k*.9,()=>{
                Land(x,y,210,140);
                Border(x,y,210,140,Paint("#595959"),1.5);
            });
        }
        Layer(1-done,()=>{
            Fill(90,258,300,8,Paint("#404040"),4);
            Fill(90,258,300*P(20.2,21.8),8,Gold,4);
        });
        Layer(done,()=>{
            Fill(155,271,54,23,Gold,3);
            Label("NEFX",182,282,18,Black,46,Font.Mono,true);
            Label("16512×11008",217,282,18,Ink,150,Font.Mono);
        });
    }

    void Raw()
    {
        double dx=P(1.20,1.65)*(1-P(2.15,2.70));
        Land();
        Crop(480-160*dx,320*(1-dx/3),.6*dx,dx);
        string speed=t<.6?"C15":t<1.20?"C30":t<2.15?"C60":"C120";
        double x=Chip(speed,10,10,t<2.7);
        x=Chip("RAW",x,10);
        x=Chip("HE★",x,10,t>=2.7 && t<3.1);
        x=Chip(t<1.2?"FX / DX":t<2.15?"DX":"FX",x,10);
        x=Chip(t<2.15?"L":"S",x,10,t>=3.1 && t<4);
        if(t>=2.15)Layer(P(2.55,3.2),()=>Chip("4128×2752",x,10));
        if(t<4)return;
        Layer(.72,()=>Fill(0,246,480,74,Black));
        var shift=(Math.Min(t,8)-4)*90%24;
        if(t>4.2)for(int j=0;j<24;j++){
            double left=480-j*24-shift;
            bool saved=t>8 && left<330 && 330-left<(t-8)*520;
            Fill(left,260,16,26,saved?Brushes.White:Buffer,2);
        }
        Layer(P(7.9,8.1),()=>Fill(330,252,3,50,Gold));
        Layer(P(4.2,4.6)*(1-P(8,8.2)),()=>Label(T("Half-press: buffering"),12,303,13,Grey));
        Layer(P(8,8.3),()=>Label(T("Full press: earlier frames saved"),12,303,13,Gold,455,Font.Bold));
    }
    static readonly Brush Buffer=Paint("#4D4D4D");
}
