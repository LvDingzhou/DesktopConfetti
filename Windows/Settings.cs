using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Web.Script.Serialization;
using System.Windows.Media;

class Settings
{
    public static readonly string[] Types = "confetti star heart flower balloon sparkle custom".Split();
    public static readonly string[] Origins = "sides center top fireworks meteor ring".Split();
    public static readonly string[] Screens = { "cursor", "all" };
    public static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
#if VERIFY
    public static readonly string FileName = Path.Combine(Path.GetTempPath(),"DesktopConfetti.Test."+Guid.NewGuid(),"settings.json");
#else
    public static readonly string FileName = Path.Combine(Environment.GetFolderPath(
        Environment.SpecialFolder.LocalApplicationData),"DesktopConfetti","settings.json");
#endif

    public string type = "confetti", origin = "sides", screen = "all", color = "fixed";
    public string emoji = "🍀", hit = "", shortcut = "Ctrl+Alt+Space";
    public Dictionary<string,string> pairs = new Dictionary<string,string>();
    public string mode = "natural", events = "breakthrough,discovery,complete,fixed,thanks";
    public string textRGB = "#000000";
    public bool localAgents = false;
    public int cooldown = 300;
    public int count = 320;
    public double size = 1, duration = 5;

    public static Settings Load()
    {
        var value = File.Exists(FileName) ? Json.Deserialize<Settings>(File.ReadAllText(FileName)) : new Settings();
        value.Validate();
        return value;
    }

    public void Save()
    {
        Validate();
        Directory.CreateDirectory(Path.GetDirectoryName(FileName));
        string temp = FileName + "." + Guid.NewGuid();
        File.WriteAllText(temp,Json.Serialize(this));
        if (File.Exists(FileName)) File.Replace(temp,FileName,null);
        else File.Move(temp,FileName);
    }

    public Brush Ink()
    {
        if (color != "fixed" && color != "random") textRGB = color;
        if (!System.Text.RegularExpressions.Regex.IsMatch(textRGB,"^#[a-fA-F0-9]{6}$"))
            throw new ArgumentException("颜色应为 random、fixed 或 #RRGGBB");
        return (Brush)new BrushConverter().ConvertFromString(textRGB);
    }

    public static IEnumerable<string> Characters(string text)
    {
        var iterator = StringInfo.GetTextElementEnumerator(text);
        string cluster = "";
        bool flag = false;
        while (iterator.MoveNext())
        {
            string part = iterator.GetTextElement();
            int code = Char.ConvertToUtf32(part,0);
            bool regional = code >= 0x1F1E6 && code <= 0x1F1FF;
            if (cluster.Length > 0 && code != 0x200D && !cluster.EndsWith("\u200D",StringComparison.Ordinal)
                && !(code >= 0x1F3FB && code <= 0x1F3FF) && !(flag && regional))
            {
                yield return cluster;
                cluster = "";
            }
            flag = regional && !flag;
            cluster += part;
        }
        if (cluster.Length > 0) yield return cluster;
    }

    public static bool Single(string text)
    {
        return !String.IsNullOrWhiteSpace(text) && Characters(text).Count() == 1;
    }

    public void Validate()
    {
        if (!Types.Contains(type) || !Origins.Contains(origin) || !Screens.Contains(screen))
            throw new ArgumentException("无效的形状、发射方式或屏幕");
        if (Core.dc_valid_options(count,size,duration,0) == 0)
            throw new ArgumentException("数量 1–600，大小 0.5–2.5，时长 1–10 秒");
        if (String.IsNullOrWhiteSpace(emoji) || Characters(emoji).Count() > 32 ||
            (hit != "" && !Single(hit)) || pairs == null || pairs.Count > 32 ||
            pairs.Any(pair => !Single(pair.Key) || !Single(pair.Value)))
            throw new ArgumentException("文字限 1–32 个字符；悬停替换限单字符，最多 32 对");
        if (!Agents.Modes.Contains(mode) || cooldown < 0 || cooldown > 86400 ||
            events.Split(',').Any(name => name.Length > 0 && !Agents.Events.Contains(name)))
            throw new ArgumentException("Invalid AI mode, event or cooldown.");
        Ink();
        Tray.ParseKey(shortcut);
    }

    public void Apply(string[] args,bool config = false)
    {
        var changed = new HashSet<string>();
        for (int index = 0; index < args.Length; index += 2)
        {
            string key = args[index];
            if (index + 1 == args.Length || !changed.Add(key)) throw new ArgumentException(key);
            string value = args[index + 1];
            if (!config && (!key.StartsWith("--") || Core.dc_option(key.Substring(2)) < 0))
                throw new ArgumentException("Invalid playback option: " + key);
            switch (key)
            {
                case "--local-agents": localAgents = Boolean.Parse(value); break;
                case "--mode": mode = value; break;
                case "--events": events = value; break;
                case "--cooldown": cooldown = Int32.Parse(value); break;
                case "--type": type = value; break;
                case "--origin": origin = value; break;
                case "--screen": screen = value; break;
                case "--color": color = value; break;
                case "--shortcut": shortcut = value == "default" ? new Settings().shortcut : value; break;
                case "--emoji": emoji = value; break;
                case "--on-hit": hit = value; break;
                case "--pairs":
                    if (System.Text.Encoding.UTF8.GetByteCount(value) > 16384) throw new ArgumentException("Pairs too large.");
                    var map = Json.DeserializeObject(value) as Dictionary<string,object>;
                    if (map == null || map.Values.Any(item => !(item is string))) throw new ArgumentException("Expected character mappings.");
                    pairs = map.ToDictionary(item => item.Key,item => (string)item.Value);
                    break;
                case "--count": count = Int32.Parse(value); break;
                case "--size": size = Double.Parse(value,NumberStyles.Float,CultureInfo.InvariantCulture); break;
                case "--duration": duration = Double.Parse(value,NumberStyles.Float,CultureInfo.InvariantCulture); break;
                default: throw new ArgumentException("未知参数 " + key);
            }
        }
        if (config && changed.Contains("--count") && Core.dc_valid_options(count,1,1,1) == 0)
            throw new ArgumentException("Saved count must be 10–600.");
        if (changed.Overlaps(new[]{"--emoji","--on-hit","--pairs"}))
        {
            if (changed.Contains("--type") && type != "custom" ||
                changed.Contains("--pairs") && changed.Overlaps(new[]{"--emoji","--on-hit"}))
                throw new ArgumentException("自定义参数冲突");
            type = "custom";
            if (!changed.Contains("--pairs")) pairs.Clear();
            if (changed.Contains("--emoji") && !changed.Contains("--on-hit")) hit = "";
        }
        Validate();
    }
}
