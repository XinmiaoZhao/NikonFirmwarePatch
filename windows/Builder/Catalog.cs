global using System.Windows;
global using System.Windows.Controls;
global using System.Windows.Controls.Primitives;
global using System.Windows.Media;
global using System.Windows.Input;
global using System.Windows.Threading;
global using static Z8.I18n;
global using static Z8.Ui;
using System.Globalization;
using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Z8;

internal static class Assets
{
    public static T Read<T>(string name)
    {
        using var stream = typeof(Assets).Assembly.GetManifestResourceStream($"Z8.Assets.{name}.json")
            ?? throw new InvalidDataException(name);
        return JsonSerializer.Deserialize<T>(stream, new JsonSerializerOptions { PropertyNameCaseInsensitive = true })
            ?? throw new InvalidDataException(name);
    }
}

internal static class I18n
{
    static readonly Dictionary<string,string[]> Strings = Assets.Read<Dictionary<string,string[]>>("Strings")
        .Concat(Assets.Read<Dictionary<string,string[]>>("Windows")).ToDictionary();
    public static readonly string[] Codes = ["en", "zh-Hans", "zh-Hant"];
    public static readonly string[] Native = ["English", "简体中文", "繁體中文"];
    public static int SystemLanguage => CultureInfo.CurrentUICulture.Name switch {
        "zh-TW" or "zh-HK" or "zh-MO" or "zh-Hant" => 2,
        var name when name.StartsWith("zh") => 1, _ => 0
    };
    public static int LanguagePreference { get; set; } = -1;
    public static int Lang => LanguagePreference == -1 ? SystemLanguage : LanguagePreference;
    public static string T(string key, params object[] args)
    {
        var formats = Strings[key];
        int index = Lang == 0 && formats.Length == 4 && args.FirstOrDefault() is 1 ? 3 : Lang;
        return string.Format(CultureInfo.InvariantCulture, formats[index], args);
    }
    // Only for the long sentence keys in the upstream catalog. Ambiguity is an error.
    public static string Sentence(string prefix, params object[] args) =>
        T(Strings.Keys.Single(k => k.StartsWith(prefix, StringComparison.Ordinal)), args);
}

internal sealed class LocalText : Dictionary<string,string>
{
    public string Value => this[Codes[Lang]];
}
internal record Limit(string Level, LocalText Title, LocalText Detail, Source Source);
internal record Source(string Path);
internal record Doc(LocalText Title, string Path);
internal record Feature(string Id, LocalText Name, LocalText Summary, LocalText Intro, LocalText[] Includes,
    [property:JsonPropertyName("camera_entry")] LocalText CameraEntry, Limit[] Limits, Doc[] Docs, LocalText[] Guide);
internal record CatalogFile(int Schema, Feature[] Features);
internal record Step(int Index, double From, double To, double KeyTime);
internal record Timeline(string Id, string Tint, double Duration, Step[] Steps);
internal record GuideData(Timeline[] Features);
internal record Design(string Reference, GuideData Guide);

internal static class Catalog
{
    public const string Repo = "https://github.com/XinmiaoZhao/NikonFirmwarePatch";
    public static readonly string[] Ids = ["video-recording","log-colour","still-photo-tools","raw-precapture"];
    public static readonly string[] Tokens = ["video","log","photo","precapture"];
    public static readonly Design Layout = Assets.Read<Design>("design");
    public static readonly Feature[] Groups = Validate(Assets.Read<CatalogFile>("gui-catalog"), Layout);
    public static Timeline Time(int i) => Layout.Guide.Features.Single(t => t.Id == Groups[i].Id);
    public static Feature[] Validate(CatalogFile data, Design design)
    {
        if (data.Schema != 2 || !data.Features.Select(f => f.Id).Order().SequenceEqual(Ids.Order())
            || !design.Guide.Features.Select(g => g.Id).Order().SequenceEqual(Ids.Order()))
            throw new InvalidDataException("Expected schema 2 and exactly four known feature IDs.");
        foreach (var feature in data.Features)
        {
            var timeline = design.Guide.Features.Single(t => t.Id == feature.Id);
            if (feature.Guide.Length == 0 || feature.Guide.Length != timeline.Steps.Length)
                throw new InvalidDataException($"Guide caption count mismatch for {feature.Id}");
            double next = 0;
            foreach (var s in timeline.Steps)
            {
                if (s.From != next || s.KeyTime < next || s.KeyTime >= s.To)
                    throw new InvalidDataException($"Bad timing for {feature.Id}");
                next = s.To;
            }
            if (next != timeline.Duration) throw new InvalidDataException(feature.Id);
            var texts = feature.Guide.Concat(feature.Includes).Concat([feature.Name, feature.Intro, feature.Summary, feature.CameraEntry])
                .Concat(feature.Limits.SelectMany(l => new[] {l.Title, l.Detail})).Concat(feature.Docs.Select(d => d.Title));
            if (texts.Any(t => Codes.Any(code => string.IsNullOrWhiteSpace(t.GetValueOrDefault(code)))))
                throw new InvalidDataException($"Incomplete translation for {feature.Id}");
        }
        return Ids.Select(id => data.Features.Single(f => f.Id == id)).ToArray();
    }
}
