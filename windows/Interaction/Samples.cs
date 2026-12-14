#if !BASELINE
using System.Windows.Media.Imaging;
internal static partial class Program
{
    static string FileAt(string name)=>Path.Combine(Log,name+".png");
    static void Snap(MainWindow w,string name)=>Capture.Save(w,FileAt(name));
    static void Png(BitmapSource source,string path)
    {
        var encoder=new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(source));
        using var output=File.Create(path);encoder.Save(output);
    }
    static byte[] Pixels(BitmapSource source)
    {
        var b=new byte[source.PixelWidth*source.PixelHeight*4];
        source.CopyPixels(b,source.PixelWidth*4,0);
        return b;
    }
    static RenderTargetBitmap Raster(FrameworkElement element,int width,int height,int dpi=96)
    {
        var size=new Size(width*96d/dpi,height*96d/dpi);
        element.Measure(size);element.Arrange(new Rect(size));element.UpdateLayout();
        var image=new RenderTargetBitmap(width,height,dpi,dpi,PixelFormats.Pbgra32);
        image.Render(element);image.Freeze();return image;
    }
    static Task Samples()
    {
        var cases=JsonDocument.Parse(File.ReadAllBytes(Path.Combine(Ref,"motion-cases.json"))).RootElement;
        var rows=new List<object>();
        foreach(var f in cases.GetProperty("features").EnumerateArray()){
            var id=f.GetProperty("id").GetString()!;
            int group=Array.IndexOf(Catalog.Ids,id);
            var time=Catalog.Time(group);
            Check(f.GetProperty("duration").GetDouble()==time.Duration,id+" duration="+time.Duration);
            foreach(var step in f.GetProperty("steps").EnumerateArray()){
                int index=step.GetProperty("index").GetInt32();
                var slot=time.Steps[index-1];
                if(slot.From!=step.GetProperty("from").GetDouble() || slot.To!=step.GetProperty("to").GetDouble()
                    || slot.KeyTime!=step.GetProperty("keyTime").GetDouble())throw new Exception("timing");
                var frames=new List<object>();
                byte[]? prev=null;int k=0;
                foreach(var sample in step.GetProperty("samples").EnumerateArray()){
                    var t=sample.GetDouble();
                    RenderTargetBitmap At(double seconds)
                    {
                        var c=new CameraFrame(group){Width=480,Height=320};
                        c.Change(seconds);return Raster(c,480,320);
                    }
                    var bitmap=At(t);
                    var file=$"g{group}-s{index}-{++k}";
                    Png(bitmap,FileAt(file));
                    var pixels=Pixels(bitmap);
                    int repeat=0,different=0,x0=480,x1=-1,y0=320,y1=-1;
                    var second=Pixels(At(t));
                    var yellow=new List<int>();int blocks=0;
                    for(int i=0;i<480*320;i++){
                        int x=i%480,y=i/480;
                        var px=pixels.AsSpan(4*i,4);
                        if(!px.SequenceEqual(second.AsSpan(4*i,4)))repeat++;
                        if(y==274 && px[0]>245 && px[1]>245 && px[2]>245)blocks++;
                        if(px[2]>225 && px[1]>=185 && px[0]<70 && x>65)yellow.Add(y);
                        if(prev!=null && !px.SequenceEqual(prev.AsSpan(4*i,4))){
                            different++;x0=Math.Min(x0,x);x1=Math.Max(x1,x);y0=Math.Min(y0,y);y1=Math.Max(y1,y);
                        }
                    }
                    if(repeat>0 || (prev!=null && different<10))throw new Exception($"{file} delta={different} repeat={repeat}");
                    frames.Add(new {file,t,repeat,different,bounds=prev==null?null:new[]{x0,y0,x1,y1},whiteWidthAt274=blocks,
                        yellowMinY=yellow.DefaultIfEmpty(-1).Min(),yellowMaxY=yellow.DefaultIfEmpty(-1).Max(),sha256=Hash(FileAt(file))});
                    prev=pixels;
                }
                rows.Add(new{id,index,frames,observe=step.GetProperty("observe").GetString()});
            }
        }
        Save("lcd.json",rows);
        var extra=new List<object>();
        for(int lang=0;lang<3;lang++){
            I18n.LanguagePreference=lang;
            foreach(var (g,ts) in new (int,double[])[]{
                (2,[12.65,13.05,14.1,14.55,15.55]), (3,[.35,.85,1.8,3.55,5,8.05,8.3,8.65])}){
                byte[]? reference=null;int saved=0;
                foreach(var t in ts){
                    var c=new CameraFrame(g){Width=480,Height=320};
                    c.Change(t);var frame=Raster(c,480,320);
                    var pixels=Pixels(frame);
                    string file=$"signal-{lang}-{g}-{(int)Math.Round(100*t):0000}";
                    Png(frame,FileAt(file));
                    int At(int x,int y)=>(x+480*y)*4;
                    bool Gold(int x,int y){
                        int i=At(x,y);
                        return pixels[i+2]>225 && pixels[i+1]>=185 && pixels[i]<70;
                    }
                    int Line(int y)=>Enumerable.Range(4,472).Count(x=>Gold(x,y));
                    int top=Enumerable.Range(40,50).Max(Line);
                    int white=Enumerable.Range(0,330).Count(x=>pixels[At(x,274)]>245);
                    if(g==3){
                        reference??=pixels;
                        bool full=reference.AsSpan(At(0,42),480*198*4).SequenceEqual(pixels.AsSpan(At(0,42),480*198*4));
                        Check(t==1.8 ? !full && Gold(81,160) && Gold(398,160) : full,file+" crop geometry");
                        if(t>8){Check(white>saved && Gold(331,254),file+" saved history");saved=white;}
                    }else if(t>=13.05){
                        Check(t<14.25 ? top>460 : top>180 && top<350,file+" solid/dashed frame top="+top);
                        if(t==14.1)reference=pixels;
                        if(t==15.55)Check(pixels[At(100,48)]>reference![At(100,48)] && Gold(15,290),file+" restored outside and RAW badge");
                    }
                    extra.Add(new{lang,g,t,file,top,white,sha256=Hash(FileAt(file))});
                }
            }
        }
        Save("signals.json",extra);
        Check(rows.Count==18,"54 LCD-only samples, 36 adjacent differences, 54 deterministic controls");
        return Task.CompletedTask;
    }
}
#endif
