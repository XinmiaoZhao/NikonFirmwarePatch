using System.Windows.Automation;
using System.Windows.Shapes;
using System.Diagnostics;
using System.ComponentModel;

namespace Z8;

internal static class Ui
{
    public static SolidColorBrush Paint(string hex)
    {
        var brush = new SolidColorBrush((Color)ColorConverter.ConvertFromString(hex));
        brush.Freeze();
        return brush;
    }
    public static Brush B(string name) => name.StartsWith('#') ? Paint(name) : name == "White" ? Brushes.White :
        name == "Clear" ? Brushes.Transparent : (Brush)Application.Current.Resources[name];
    public static Thickness Gap(double top, double bottom = 0) => new(0,top,0,bottom);
    public static TextBlock Txt(string text, double size=13, string color="Ink", bool bold=false, bool mono=false)
    {
        var t = new TextBlock { Text=text, FontSize=size, Foreground=B(color),
            FontWeight=bold ? FontWeights.SemiBold : FontWeights.Normal, TextWrapping=TextWrapping.Wrap,
            VerticalAlignment=VerticalAlignment.Center };
        if (mono) t.FontFamily = new FontFamily("Consolas, Microsoft YaHei UI, Microsoft JhengHei UI");
        return t;
    }
    public static TextBlock Glyph(string code, double size=16, string color="Muted")
    {
        var t = Txt(code,size,color);
        t.FontFamily = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets");
        t.HorizontalAlignment=HorizontalAlignment.Center;
        t.TextWrapping=TextWrapping.NoWrap;
        return t;
    }
    public static T Id<T>(this T element, string id, string? name=null) where T: FrameworkElement
    {
        AutomationProperties.SetAutomationId(element,id);
        if (name!=null) AutomationProperties.SetName(element,name);
        return element;
    }
    public static T Space<T>(this T e, double top=0,double bottom=0,double left=0,double right=0) where T:FrameworkElement
    {
        e.Margin=new Thickness(left,top,right,bottom);
        return e;
    }
    public static StackPanel Stack(params UIElement[] children)
    {
        var s = new StackPanel();
        foreach(var c in children) s.Children.Add(c);
        return s;
    }
    public static StackPanel Row(params UIElement[] children)
    {
        var r=Stack(children);
        r.Orientation=Orientation.Horizontal;
        return r;
    }
    public static DockPanel Docked(UIElement? left, UIElement center, UIElement? right=null)
    {
        var row = new DockPanel();
        if (left!=null) row.Children.Add(left);
        if (right!=null) { DockPanel.SetDock(right,Dock.Right); row.Children.Add(right); }
        row.Children.Add(center);
        return row;
    }
    public static Border Box(UIElement? child, string color="Soft", double r=10, double pad=0, string? stroke=null) =>
        new() { Background=B(color), Child=child, CornerRadius=new(r), Padding=new(pad),
            BorderBrush=stroke==null ? null : B(stroke), BorderThickness=new(stroke==null ? 0 : 1) };
    public static Border Rule(double margin=10) => new(){Background=B("Line"), Height=1, Margin=new Thickness(0,margin,0,margin)};
    public static Button Btn(object content, Action click, bool primary=false, bool bare=false)
    {
        var b=new Button {Content=content, VerticalAlignment=VerticalAlignment.Center};
        if (primary) { b.Background=B("Primary"); b.Foreground=Brushes.White; b.FontWeight=FontWeights.SemiBold; }
        else if (bare) b.Style=(Style)Application.Current.FindResource("Bare");
        b.Click+=(_,_)=>click();
        return b;
    }
    public static Button Mini(string title,Action click)
    {
        var b=Btn(title,click);
        b.FontSize=12; b.Padding=new(11,3,11,3);
        return b;
    }
    public static Button Link(string title,string path)
    {
        string url=Catalog.Repo+(path.StartsWith('#') || path=="" ? path : "/blob/"+Backend.Release.Revision+"/"+path);
        var link=Btn(Docked(Glyph("\uE8A7",12,"Accent").Space(right:6),Txt(title,12.5,"Accent")),()=>{
            try { Process.Start(new ProcessStartInfo(url) {UseShellExecute=true}); }
            catch (Win32Exception) { MessageBox.Show(url); }
        },bare:true);
        link.HorizontalContentAlignment=HorizontalAlignment.Left;
        link.ToolTip=url;
        return link;
    }
    public static CheckBox Check(string label,bool value,Action<bool> change)
    {
        var check=new CheckBox {Content=Txt(label,13),IsChecked=value,VerticalContentAlignment=VerticalAlignment.Center};
        check.Checked+=(_,_)=>change(true);
        check.Unchecked+=(_,_)=>change(false);
        AutomationProperties.SetName(check,label);
        return check;
    }
    public static Border Dot(string label,double size,string fill,string ink="White",bool symbol=false)
    {
        var t=symbol ? Glyph(label,Math.Round(size*.57),ink) : Txt(label,Math.Round(size*.58),ink,true);
        t.HorizontalAlignment=HorizontalAlignment.Center;
        return new Border {Width=size, Height=size, Background=B(fill), CornerRadius=new(size/2),
            VerticalAlignment=VerticalAlignment.Center,Child=t};
    }
    public static Border Mark(bool good=true,double size=15) => Dot(good ? "\uE73E":"\uE711",size,good ? "Green":"Error",symbol:true);
    public static Border FeatureIcon(int i, double size=42)
    {
        var (start,end,geometry) = Catalog.Time(i).Tint switch {
            "blue" => ("#28A8FF","#0076FF","M4,8 H28 V28 H4 Z M7,5 H25 M10,2 H22 M9,8 V28 M23,8 V28 M4,13 H9 M4,18 H28 M4,23 H9 M23,13 H28 M23,23 H28"),
            "orange" => ("#FFB65B","#FF8015","M16 3 A8 8 0 1 0 16.001 3 Z M10 13 A8 8 0 1 0 10.001 13 Z M22 13 A8 8 0 1 0 22.001 13 Z"),
            "teal" => ("#30DFDF","#00B7C5","M4 9 H28 V28 H4 Z M7 6 H25 M10 3 H22 M4 24 L11 18 L16 23 L22 16 L28 22 M11 12 A2 2 0 1 0 11.01 12 Z"),
            _ => ("#ED55FA","#C021DB","M5 16 A12 12 0 1 1 8 24 M1 13 L5 18 9 13 M17 9 V16 L21 20")
        };
        var canvas=new Canvas{Width=32,Height=32};
        canvas.Children.Add(new Path {Data=Geometry.Parse(geometry),Stroke=Brushes.White,StrokeThickness=2.15,
            StrokeLineJoin=PenLineJoin.Round,StrokeStartLineCap=PenLineCap.Round,StrokeEndLineCap=PenLineCap.Round});
        return new Border { Width=size,Height=size,CornerRadius=new(size*.27),Padding=new(size*.205),
            Background=new LinearGradientBrush(Paint(start).Color,Paint(end).Color,90),
            Child=new Viewbox{Child=canvas},VerticalAlignment=VerticalAlignment.Top };
    }
    public static Border LimitBox(Limit limit)
    {
        var caution=limit.Level=="caution";
        var icon=Glyph(caution ? "\uE7BA":"\uE946",14,caution ? "Orange":"Muted").Space(2,right:9);
        icon.VerticalAlignment=VerticalAlignment.Top;
        var row=Box(Docked(icon,Stack(Txt(limit.Title.Value,12.6,"Ink",true), Txt(limit.Detail.Value,12.3,"Muted").Space(3))),
            caution ? "Warning":"Soft",9,10).Space(0,9);
        row.ToolTip=limit.Source.Path;
        return row;
    }
    public static void PopupMenu(Button owner, IEnumerable<(string,Action)> items)
    {
        var menu=new ContextMenu {PlacementTarget=owner,Placement=PlacementMode.Bottom,MinWidth=154,
            Background=B("Card"),Foreground=B("Ink"),BorderBrush=B("Line"),Padding=new(4)};
        foreach(var (title,action) in items)
        {
            var item=new MenuItem{Header=title,Padding=new Thickness(8,5,8,5)};
            item.Click+=(_,_)=>action();
            menu.Items.Add(item);
        }
        owner.Tag=menu;
        menu.IsOpen=true;
    }
}
