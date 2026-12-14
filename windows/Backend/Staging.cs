using Microsoft.Win32.SafeHandles;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

namespace Z8.Backend;

internal sealed class Staging(Request request, string root) : IDisposable
{
    [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool CreateDirectoryW(string name, IntPtr security);
    [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern SafeFileHandle CreateFileW(string path,uint access,FileShare share,IntPtr security,
        uint disposition,uint flags,IntPtr template);
    [DllImport("kernel32", SetLastError=true)]
    static extern bool GetFileInformationByHandleEx(SafeFileHandle h, int info, byte[] data, uint size);
    [DllImport("kernel32", SetLastError=true)]
    static extern bool SetFileInformationByHandle(SafeFileHandle h, int info, byte[] data, uint size);

    public string Output { get; } = Path.Combine(root, "output");
    public string Binary => Path.Combine(Output, request.Filename);
    public string Root => root;
    SafeFileHandle? original;
    byte[]? identity;
    public void Dispose() => original?.Dispose();

    public static Staging Create(Request request)
    {
        var dir = Path.Combine(Path.GetDirectoryName(request.Destination)!, ".z8-" + Guid.NewGuid().ToString("N"));
        if (!CreateDirectoryW(dir, IntPtr.Zero)) throw new Win32Exception(Marshal.GetLastWin32Error());
        return new(request, dir);
    }

    // FILE_ID_INFO = volume serial + a 128-bit file identifier. Keep a zero-access
    // handle open so even a deleted file's ID cannot be recycled during verification.
    static byte[] Id(SafeFileHandle file)
    {
        var id = new byte[24];
        if(file.IsInvalid || !GetFileInformationByHandleEx(file,18,id,24)) throw new IOException("File ID");
        return id;
    }
    public void Confirm(string hash)
    {
        Release.LocalPath(Binary,true);
        using var read=File.OpenRead(Binary);
        Release.Require(read.Length==Pipeline.Size && Release.Hash(read)==hash,"Build digest");
        original=CreateFileW(Binary,0,FileShare.ReadWrite|FileShare.Delete,0,3,0x200000,0);
        Release.Require(Id(original).SequenceEqual(Id(read.SafeFileHandle)), "Build identity");
        identity=Id(original);
    }
    void Quarantine()
    {
        if (identity==null) return;
        // Request DELETE on the current file, deny races and rename this handle only.
        using var current=CreateFileW(Binary,0x10000,FileShare.Read,0,3,0x200000,0);
        if (current.IsInvalid || !identity.SequenceEqual(Id(current))) return;
        byte[] name=Encoding.Unicode.GetBytes(Binary+".unverified");
        int lengthOffset=2*IntPtr.Size;
        byte[] data=new byte[lengthOffset+4+name.Length+2];
        BitConverter.GetBytes(name.Length).CopyTo(data,lengthOffset);
        name.CopyTo(data,lengthOffset+4);
        // FileRenameInfo, ReplaceIfExists=false. Report actual directory contents on any failure.
        SetFileInformationByHandle(current,3,data,(uint)data.Length);
    }

    public string? Publish(Action<string>? afterMove)
    {
        Release.Require(Directory.GetFileSystemEntries(root).SequenceEqual([Output]), "Staging contents");
        // Windows may reject a directory move while a descendant handle is open.
        using (var file=File.OpenRead(Binary))
            Release.Require(identity!=null && identity.SequenceEqual(Id(file.SafeFileHandle)), "Replaced output");
        original?.Dispose();
        try { Directory.Move(Output, request.Destination); }
        catch (IOException) when (Path.Exists(request.Destination)) { throw new OutputExistsException(request.Destination); }
        try
        {
            afterMove?.Invoke(root);
            Directory.Delete(root);
            return null;
        }
        catch (Exception) { return root; } // Commit has succeeded. Only cleanup failed.
    }

    public string[] Recover()
    {
        var remains = new List<string>();
        try
        {
            Release.LocalPath(root,true);
            foreach(var path in Directory.GetFileSystemEntries(root))
            {
                if(path!=Output || !Directory.Exists(path)) { remains.Add(path); continue; }
                Release.LocalPath(Output,true);
                try { Quarantine(); } catch (IOException) { }
                var entries=Directory.GetFileSystemEntries(Output);
                // patch.py alone creates output and its files. Never infer ownership from
                // a launch attempt, an error string, or a familiar name. Preserve even empty collisions.
                if(entries.Length==0) remains.Add(Output);
                else remains.AddRange(entries);
            }
            if(remains.Count==0) Directory.Delete(root);
        }
        catch (Exception) { remains.Add(root); }
        return remains.ToArray();
    }
}
