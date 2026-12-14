using System.IO;
using System.Text.Json;

namespace Z8;

internal static class MotionPreference
{
    // Only a click on the preference writes. Absence and malformed data never imply true.
    internal static string Location
    {
        get {
            string root=Environment.GetEnvironmentVariable("LOCALAPPDATA") ??
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            if(!Path.IsPathFullyQualified(root))throw new IOException();
            string path=Path.GetFullPath(Path.Combine(root,"NikonFirmwarePatch","Z8Builder","playback.json"));
            if(path.StartsWith(AppContext.BaseDirectory,StringComparison.OrdinalIgnoreCase))throw new IOException();
            return path;
        }
    }
    internal static bool? Read()
    {
        try {
            var file=new FileInfo(Location);
            if(!file.Exists || file.Length>4096)return null;
            using var json=JsonDocument.Parse(File.ReadAllBytes(file.FullName),
                new JsonDocumentOptions{AllowDuplicateProperties=false});
            return json.RootElement.GetProperty("reduceMotion").GetBoolean();
        }
        catch(Exception){return null;}
    }
    internal static bool Write(bool reduceMotion)
    {
        string? temp=null;
        try {
            string path=Location;
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
            using(var stream=new FileStream(temp,FileMode.CreateNew,FileAccess.Write,FileShare.None))
                JsonSerializer.Serialize(stream,new{reduceMotion});
            File.Move(temp,path,true);
            return true;
        }
        catch(Exception){
            try {if(temp!=null)File.Delete(temp);} catch(IOException){} catch(UnauthorizedAccessException){}
            return false;
        }
    }
}
