using Microsoft.Win32;
namespace Z8;

public partial class App : Application
{
    internal static int Appearance { get; private set; }
    internal static bool Dark { get; private set; }

    public App() : this(true) {}
    internal App(bool openWindow)
    {
        Theme(0);
        if(openWindow) StartupUri=new Uri("MainWindow.xaml",UriKind.Relative);
    }

    internal static void Theme(int preference)
    {
        Appearance = preference;
        Dark = preference == 2 || (preference == 0 && Registry.GetValue(
            @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1) is 0);
        void Palette(string name, string light, string dark)
            => Current.Resources[name] = Paint(Dark ? dark : light);
        Palette("Page","#F4F4F6","#1D1D1F");
        Palette("Card","#FFFFFF","#2A2A2C");
        Palette("Soft","#F6F6F8","#353538");
        Palette("Line","#18000000","#20FFFFFF");
        Palette("Ink","#232427","#F5F5F7");
        Palette("Muted","#6D7077","#B0B1B8");
        Palette("Faint","#85888F","#969AA2");
        Palette("Button","#E6E6E9","#414145");
        Palette("Accent","#087AFF","#52A6FF");
        Palette("Primary","#0077F9","#0878EE");
        Palette("Selection","#E3EBF8","#20344D");
        Palette("Ring","#390078FF","#550983FF");
        Palette("Green","#29BC57","#36D773");
        Palette("Orange","#E87200","#FFA33B");
        Palette("Error","#D6343E","#FF7279");
        Palette("Warning","#FFF4E7","#453726");
        Palette("Bar","#FCFCFE","#262629");
    }
}
