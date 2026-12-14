using System.Globalization;

namespace Z8;

// Native LCD renderer. Geometry, timing, palette and localized camera strings adapted
// from GuideScenes.swift, copyright Xinmiao Zhao and contributors, GPL-3.0-only.
internal sealed partial class CameraFrame(int group) : FrameworkElement
{
    double t;
    public double Time=>t;
    internal event Action<double>? Painted;
    public void Change(double seconds){t=seconds;InvalidateVisual();}
    static readonly Dictionary<string,string[]> strings=Assets.Read<Dictionary<string,string[]>>("Camera");
    static string S(string key)=>strings[key][Lang];
    static readonly Brush Gold=Paint("#FBD624"), Ink=Paint("#F2F2F2"), Black=Brushes.Black, Grey=Paint("#CCCCCC"),
        Green=Paint("#587000"), Head=Paint("#151515"), RowFill=Paint("#222222"), Edge=Paint("#3B3000");
    static double Progress(double value,double start,double end)
    {
        var x=Math.Clamp((value-start)/(end-start),0,1);
        return x<.5?4*x*x*x:1-Math.Pow(2-2*x,3)/2;
    }
    double P(double a,double b)=>Progress(t,a,b);
    double Flash(double at)=>Math.Max(0,1-Math.Abs(t-at)/.18);
    double Glide(double at,double from,double to,double duration=.3)=>from+(to-from)*P(at,at+duration);
    DrawingContext dc=null!;
    protected override void OnRender(DrawingContext context)
    {
        dc=context;
        dc.PushClip(new RectangleGeometry(new Rect(0,0,480,320),6,6));
        Fill(0,0,480,320,Black);
        switch(group){
            case 0:Video();break;
            case 1:Log();break;
            case 2:Photo();break;
            case 3:Raw();break;
        }
        dc.Pop();dc=null!;
        Painted?.Invoke(t);
    }
    void Layer(double alpha,Action draw)
    {
        if(alpha<=0)return;
        if(alpha<1)dc.PushOpacity(alpha);
        draw();
        if(alpha<1)dc.Pop();
    }
    void Pages(double at,Action a,Action b)
    {
        var k=P(at,at+.3);
        Layer(1-k,a);Layer(k,b);
    }
    void Fill(double x,double y,double w,double h,Brush brush,double r=0)=>
        dc.DrawRoundedRectangle(brush,null,new Rect(x,y,w,h),r,r);
    void Border(double x,double y,double w,double h,Brush brush,double size,double r=0)=>
        dc.DrawRoundedRectangle(null,new Pen(brush,size),new Rect(x+size/2,y+size/2,w-size,h-size),r,r);
    void Line(double x,double y,double u,double v,Brush brush,double size)=>
        dc.DrawLine(new Pen(brush,size),new(x,y),new(u,v));
    enum Font { Body,Bold,Mono,Icon }
    static readonly Typeface[] fonts=[
        new("Segoe UI, Microsoft YaHei UI, Microsoft JhengHei UI"),
        new("Segoe UI Semibold, Microsoft YaHei UI, Microsoft JhengHei UI"),
        new("Consolas, Segoe UI"),new("Segoe Fluent Icons, Segoe MDL2 Assets")];
    readonly Dictionary<(string,double,Brush,Font,int),FormattedText> cache=new();
    FormattedText Shape(string s,double size,Brush color,Font font)
    {
        var key=(s,size,color,font,Lang);
        if(!cache.TryGetValue(key,out var text)){
            text=new FormattedText(s,CultureInfo.GetCultureInfo(Codes[Lang]),FlowDirection.LeftToRight,
                fonts[(int)font],size,color,1);
            cache.Add(key,text);
        }
        return text;
    }
    // Anchor by vertical centre; squeeze only long labels as in the condensed camera face.
    void Label(string s,double x,double cy,double size,Brush color,double width=480,Font font=Font.Body,bool center=false)
    {
        var text=Shape(s,size,color,font);
        double k=Math.Min(1,width/Math.Max(1,text.Width));
        if(center)x-=text.Width*k/2;
        dc.PushTransform(new TranslateTransform(x,cy-text.Height/2));
        if(k<1)dc.PushTransform(new ScaleTransform(k,1));
        dc.DrawText(text,new Point());
        if(k<1)dc.Pop();
        dc.Pop();
    }
    double Chip(string s,double x,double y,bool accent=false,bool right=false)
    {
        var color=accent?Black:Ink;
        double w=12+Shape(s,17,color,Font.Bold).Width;
        if(right)x-=w;
        if(accent)Fill(x,y,w,26,Gold,3);
        else Layer(.55,()=>Fill(x,y,w,26,Black,3));
        Label(s,x+6,y+13,17,color,w-12,Font.Bold);
        return right?x-6:x+w+6;
    }
    readonly record struct Item(string Text,string? Value=null,bool Arrow=true,string? Badge=null,bool? Checked=null);
    static Item[] Names(params string[] labels)=>labels.Select(v=>new Item(v)).ToArray();
    static readonly string[] rail=["\uE722","\uE714","\uE70F","\uE8B2","\uE90F","\uE968","\uE8FD"];
    void Menu(string title,Item[] rows,double cursor,double press=0,int tab=1,bool main=false,
        string? header=null,double scroll=0,bool footer=false)
    {
        double x=tab<0?0:48,w=480-x;
        if(tab>=0){
            Fill(0,0,48,320,Paint("#101010"));
            for(int i=0;i<rail.Length;i++){
                double y=24+i*42;
                if(i==tab)Fill(4,y-18,40,36,Green,4);
                Label(rail[i],24,y,18,Ink,40,Font.Icon,true);
            }
        }
        Fill(x,0,w,38,Head);
        Label(S(title),main?x+w/2:x+8,19,main?21:23,Ink,main?w-16:w-64,center:main);
        if(tab<0)Label("1/1",438,19,22,Ink);
        else if(!main){Border(436,7,36,24,Grey,1.5,4);Label("\uE7A7",454,19,15,Ink,30,Font.Icon,true);}
        if(header!=null)Label(S(header),x+8,54,20,Ink,w-16);
        double top=header==null?41:73,origin=top-36*scroll;
        dc.PushClip(new RectangleGeometry(new Rect(x,top,w,(footer?284:320)-top)));
        for(int i=0;i<rows.Length;i++)Fill(x,origin+36*i,w,34,RowFill);
        double cy=origin+cursor*36;
        Fill(x,cy,w,34,Gold);
        Border(x+3,cy+3,w-6,28,Edge,1.5);
        Layer(press*.45,()=>Fill(x,cy,w,34,Brushes.White));
        for(int i=0;i<rows.Length;i++)
        {
            var row=rows[i];
            double y=origin+36*i+17,left=x+8,right=472;
            bool selected=Math.Abs(cursor-i)<.5;
            var color=selected?Black:Ink;
            if(row.Checked is bool check){
                Border(left,y-9,18,18,color,1.5,2);
                if(check)Label("\uE73E",left+9,y,14,color,16,Font.Icon,true);
                Border(left+24,y-7,20,14,color,1,2);
                Label("SD",left+34,y,10,color,18,Font.Bold,true);
                left+=50;
            }
            if(row.Badge!=null){
                Border(left,y-9,30,18,color,1.2,2);
                Label(row.Badge,left+15,y,10,color,27,Font.Bold,true);
                left+=42;
            }
            if(row.Value!=null){
                string text=row.Value+(row.Arrow?" ›":"");
                Brush value=selected?Black:Grey;
                right-=Shape(text,18,value,Font.Body).Width;
                Label(text,right,y,18,value);
                right-=10;
            }
            Label(row.Text,left,y,21,color,right-left);
        }
        dc.Pop();
        if(footer){
            Fill(0,284,480,36,Paint("#2B2B2B"));
            double right=472;
            void Key(string key,string label)
            {
                double kw=key=="MENU"?44:26;
                double width=kw+14+Shape(label,20,Ink,Font.Body).Width;
                right-=width;
                Border(right,286,width,32,Grey,1.5,4);
                if(key=="◈")Label(key,right+5,302,20,Ink);
                else {
                    Fill(right+5,293,kw,18,Ink,3);
                    Label(key,right+5+kw/2,302,12,Black,kw-3,Font.Bold,true);
                }
                Label(label,right+kw+8,302,20,Ink);right-=6;
            }
            Key("OK",S("ok"));
            if(tab<0)Key("MENU",S("cancel"));else Key("◈",S("fileFormat"));
        }
    }

    // Each layer has its own physical dimensions; the true aspect determines circle radii.
    void Land(double x=0,double y=0,double w=480,double h=320,double aspect=1.5,double flat=0)
    {
        Brush ColorOf(int rgb)
        {
            double r=rgb>>16,g=(rgb>>8)&255,b=rgb&255;
            double l=.2126*r+.7152*g+.0722*b;
            byte Channel(double c)=>(byte)Math.Round(102+(c+(l-c)*.7*flat-102)*(1-.6*flat));
            return new SolidColorBrush(Color.FromRgb(Channel(r),Channel(g),Channel(b)));
        }
        Fill(x,y,w,h,ColorOf(0x13202B));
        Fill(x,y+h*.46,w,h*.26,ColorOf(0x1A2A36));
        dc.DrawEllipse(ColorOf(0xE8A33C),null,new(x+w*.3,y+h*.36),w*.17/aspect,h*.17);
        dc.DrawEllipse(null,new Pen(ColorOf(0xD9D9D9),Math.Max(1.5,h*.012)),new(x+w*.74,y+h*.30),w*.08/aspect,h*.08);
        void Mountain(double a,double b,double c,double peak)
        {
            var shape=new StreamGeometry();
            using(var path=shape.Open()){
                path.BeginFigure(new(x+a*w,y+.72*h),true,true);
                path.LineTo(new(x+b*w,y+peak*h),true,false);
                path.LineTo(new(x+c*w,y+.72*h),true,false);
            }
            dc.DrawGeometry(ColorOf(0x2C3A46),null,shape);
        }
        Mountain(0,.16,.3,.5);Mountain(.4,.6,.82,.4);Mountain(.7,.88,1,.55);
        Fill(x,y+.72*h,w,.28*h,ColorOf(0x1C2219));
        for(int i=0;i<6;i++)dc.DrawEllipse(ColorOf(0x3D4A2F),null,new(x+w*(.1+i*.16),y+h*.86),w*.05/aspect,h*.05);
    }
    void Crop(double w,double h,double shade,double alpha,double inset=0)
    {
        var x=(480-w)/2;var y=(320-h)/2;
        Layer(shade,()=>{
            Fill(0,0,480,y,Black);Fill(0,320-y,480,y,Black);
            Fill(0,y,x,h,Black);Fill(480-x,y,x,h,Black);
        });
        Layer(alpha,()=>Border(x+inset,y+inset,w-2*inset,h-2*inset,Gold,inset>0?3:2.5));
    }
}
