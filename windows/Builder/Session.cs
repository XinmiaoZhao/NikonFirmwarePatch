using System.IO;
using Z8.Backend;
using System.Text.RegularExpressions;

namespace Z8;

internal enum Input { Empty, Checking, Invalid, Valid }
internal enum Flow { Closed, Confirm, Running, Cancelled, Failed, Success }

internal sealed class Session
{
    readonly Dictionary<string,int> history = new();
    public Input File { get; set; }
    public int Mask { get; private set; }
    public int Focus { get; private set; }
    public Release? Kit { get; set; }
    public string PathName { get; set; } = "";
    public Inspection? Facts { get; set; }
    public Request? Frozen { get; private set; }
    public bool ToolkitOk => Kit != null;
    public string Version { get; set; } = "04.09";
    public string Tag { get; set; } = "p0";
    public string Folder { get; set; } = "";
    public bool Advanced { get; set; }
    public bool Reduced { get; set; } = MotionPreference.Read() == true;
    public Flow Stage { get; private set; }
    public bool Acknowledged { get; set; }
    public int StepIndex { get; set; }
    public bool ValidVersion => Regex.IsMatch(Version, @"\A[0-9]{2}\.[0-9]{2}\z");
    public bool ValidTag => Regex.IsMatch(Tag, @"\A[a-z][0-9]\z");
    public bool ExportReady => ValidVersion && ValidTag && Path.IsPathFullyQualified(Folder) && Directory.Exists(Folder);
    public bool CanBuild => ToolkitOk && File == Input.Valid && Count != 0 && ExportReady
        && (Facts?.Valid == true);
    public bool CanStart => CanBuild && Acknowledged && Stage == Flow.Confirm && Frozen == Snapshot();
    public IEnumerable<int> Selected => Enumerable.Range(0,4).Where(Has);
    public bool Has(int i) => (Mask & (1 << i)) != 0;
    public int Count => Selected.Count();
    public int Limits => Selected.Sum(i => Catalog.Groups[i].Limits.Length);
    public string Names => string.Join(T(", "), Selected.Select(i => Catalog.Groups[i].Name.Value));
    public string Identity => (ValidVersion ? Version : "NN.NN") + "." + Tag;
    public string Filename => $"Z_8_{(ValidVersion ? Version.Replace(".", "") : "NNNN")}.bin";
    public string FolderName => $"Z8-{Identity}" + (Count == 0 ? "" : "-" + string.Join("+",Selected.Select(i => Catalog.Tokens[i])));
    public string Destination => Folder.TrimEnd('\\') + "\\" + FolderName;
    public bool Reused => Count != 0 && history.TryGetValue(Identity, out int earlier) && earlier != Mask;
    public string Readiness => !ToolkitOk ? T("Unavailable")
        : File != Input.Valid ? T("Add the original C 3.11 firmware to begin")
        : Count == 0 ? T("Select at least one feature group")
        : !ValidVersion || !ValidTag ? T("Enter the version and internal tag")
        : Folder.Length == 0 ? T("Choose an export location")
        : !CanBuild ? T("Choose an export location") : T("Ready: %lld groups → %@",Count, Filename);

    public void Inspect(int i) => Focus = i;
    public void Toggle(int i) { Mask ^= 1 << i; Inspect(i); }
    public void All(bool select) => Mask = select ? 15 : 0;
    Request Snapshot() => new(PathName, Mask, Version, Tag, Destination);
    public void Close() { Frozen = null; Acknowledged = false; Stage = Flow.Closed; }
    public void Confirm()
    {
        if (!CanBuild || Stage != Flow.Closed) return;
        Frozen = Snapshot();
        Acknowledged = false;
        Stage = Flow.Confirm;
    }
    public void Start()
    {
        if (!CanStart) return;
        Stage = Flow.Running;
        StepIndex = 0;
    }
    public void Finish(Outcome outcome)
    {
        if (Stage != Flow.Running) throw new InvalidOperationException();
        Stage = outcome.Failure is {} error ? error.Cancelled ? Flow.Cancelled : Flow.Failed : Flow.Success;
        if (outcome.Result is {} result) history[result.Request.Identity] = result.Request.Mask;
        if (outcome.Blocked || outcome.Failure?.Cause is SetupException) Kit = null;
        if (outcome.Failure is { Step: Phase.Input, Cancelled: false, Cause: not OutputExistsException and not TimeoutException })
        {
            File = Input.Invalid;
            Facts = null;
        }
    }
}
