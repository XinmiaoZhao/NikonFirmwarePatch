using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media.Imaging;

// Capture only the preview HWND, including native title bar. Never capture the desktop.
internal static class Capture
{
    [StructLayout(LayoutKind.Sequential)]
    struct Area { public int Left,Top,Right,Bottom; }
    [DllImport("user32.dll")]static extern bool GetWindowRect(IntPtr hwnd,out Area rect);
    [DllImport("dwmapi.dll")]static extern int DwmGetWindowAttribute(IntPtr hwnd,int attribute,out Area rect,int size);
    [DllImport("user32.dll")]static extern bool PrintWindow(IntPtr hwnd,IntPtr dc,uint flags);
    [DllImport("user32.dll")]static extern IntPtr GetDC(IntPtr hwnd);
    [DllImport("user32.dll")]static extern int ReleaseDC(IntPtr hwnd,IntPtr dc);
    [DllImport("gdi32.dll")]static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")]static extern IntPtr CreateCompatibleBitmap(IntPtr dc,int width,int height);
    [DllImport("gdi32.dll")]static extern IntPtr SelectObject(IntPtr dc,IntPtr bitmap);
    [DllImport("gdi32.dll")]static extern bool DeleteObject(IntPtr obj);
    [DllImport("gdi32.dll")]static extern bool DeleteDC(IntPtr dc);

    public static void Save(Window window,string path)
    {
        Save(new WindowInteropHelper(window).Handle,path);
    }

    public static void Save(IntPtr hwnd,string path)
    {
        if(!GetWindowRect(hwnd,out var rect))throw new Exception("No HWND");
        var dc=GetDC(hwnd);
        var target=CreateCompatibleDC(dc);
        var bitmap=CreateCompatibleBitmap(dc,rect.Right-rect.Left,rect.Bottom-rect.Top);
        var previous=SelectObject(target,bitmap);
        try
        {
            if(!PrintWindow(hwnd,target,2))throw new Exception("PrintWindow failed");
            var source=Imaging.CreateBitmapSourceFromHBitmap(bitmap,IntPtr.Zero,Int32Rect.Empty,BitmapSizeOptions.FromEmptyOptions());
            var rgb=new System.Windows.Media.Imaging.FormatConvertedBitmap(source,System.Windows.Media.PixelFormats.Bgr32,null,0);
            if(DwmGetWindowAttribute(hwnd,9,out var bounds,16)!=0)bounds=rect;
            var crop=new CroppedBitmap(rgb,new Int32Rect(bounds.Left-rect.Left,bounds.Top-rect.Top,
                bounds.Right-bounds.Left,bounds.Bottom-bounds.Top));
            var encoder=new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(crop));
            using var file=File.Create(path);
            encoder.Save(file);
            Console.WriteLine($"PNG   {Path.GetFileName(path)} | {crop.PixelWidth}x{crop.PixelHeight} px");
        }
        finally
        {
            SelectObject(target,previous); DeleteObject(bitmap);DeleteDC(target);ReleaseDC(hwnd,dc);
        }
    }
}
