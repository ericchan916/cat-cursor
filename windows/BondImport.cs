using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Web.Script.Serialization;

/// One-time, read-only migration. Never follow a shortcut, junction or path from a style.
static class BondImport
{
    static readonly string[] pictures = { ".png", ".jpg", ".jpeg", ".bmp", ".gif", ".tif", ".tiff" };
    static bool Regular(string path) => File.Exists(path) && (File.GetAttributes(path) & FileAttributes.ReparsePoint) == 0;
    static void Try(Action work)
    {
        try { work(); }
        catch (Exception e) when (!(e is OutOfMemoryException)) { } // The original profile is never changed.
    }
    internal static bool Picture(string name)
    {
        if (string.IsNullOrEmpty(name) || name.Length < 40 || name.Length > 41 || name[36] != '.') return false;
        return Guid.TryParseExact(name.Substring(0, 36), "D", out _) && pictures.Contains(name.Substring(36), StringComparer.OrdinalIgnoreCase);
    }
    public static void From(string source, string dest)
    {
        if (!Directory.Exists(source)) return;
        bool allowed = false;
        Try(() => allowed = (File.GetAttributes(source) & FileAttributes.ReparsePoint) == 0);
        if (!allowed) return;
        var js = new JavaScriptSerializer();
        Try(() =>
        {
            string path = Path.Combine(source, "settings.json");
            if (!Regular(path)) return;
            var settings = js.Deserialize<Settings>(File.ReadAllText(path));
            if (settings == null) return;
            settings.water = settings.rest = settings.night = settings.mood = true;
            File.WriteAllText(Path.Combine(dest, "settings.json"), js.Serialize(settings));
        });
        Try(() =>
        {
            string path = Path.Combine(source, "styles.json");
            if (!Regular(path)) return;
            var list = js.Deserialize<List<Dictionary<string, object>>>(File.ReadAllText(path)).Select(Style.FromJson).ToList();
            foreach (var style in list)
            {
                string name = style.imageFile;
                style.imageFile = null;
                if (!Picture(name)) continue;
                Try(() =>
                {
                    string p = Path.Combine(source, name), target = Path.Combine(dest, name);
                    if (!Regular(p)) return;
                    if (!File.Exists(target)) File.Copy(p, target);
                    style.imageFile = name;
                });
            }
            File.WriteAllText(Path.Combine(dest, "styles.json"), js.Serialize(list.Select(s => s.ToJson()).ToArray()));
        });
        Try(() =>
        {
            string languages = Path.Combine(source, "Languages");
            if (!Directory.Exists(languages) || (File.GetAttributes(languages) & FileAttributes.ReparsePoint) != 0) return;
            string target = Directory.CreateDirectory(Path.Combine(dest, "Languages")).FullName;
            foreach (string p in Directory.EnumerateFiles(languages, "*.json"))
                Try(() =>
                {
                    if (Regular(p) && Path.GetExtension(p).Equals(".json", StringComparison.OrdinalIgnoreCase) && new FileInfo(p).Length < 1000000)
                        File.Copy(p, Path.Combine(target, Path.GetFileName(p)));
                });
        });
    }
}
