using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;

static class Installer
{
    public sealed class Client
    {
        public readonly string Name,Root,Rule;
        public Client(string name,string folder,string rule = null)
        {
            Name = name;
            string codex = Environment.GetEnvironmentVariable("CODEX_HOME");
            Root = name == "Codex" && !String.IsNullOrWhiteSpace(codex) ? Path.GetFullPath(codex) :
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),folder);
            Rule = rule;
        }
    }
    public static readonly Client[] Clients = {
        new Client("Codex",".codex","AGENTS.md"),
        new Client("Claude Code",".claude","CLAUDE.md"),
        new Client("Gemini CLI",".gemini","GEMINI.md"),
        new Client("GitHub Copilot · CLI / VS Code",".copilot","copilot-instructions.md"),
        new Client("OpenCode",".config/opencode","AGENTS.md"),
        new Client("Google Antigravity",".gemini/config","GEMINI.md"),
        new Client("Kiro",".kiro","steering/desktop-confetti.md"),
        new Client("Windsurf",".codeium/windsurf","memories/global_rules.md"),
        new Client("Qwen Code",".qwen","QWEN.md"),
        new Client("Kimi Code",".kimi-code","AGENTS.md"),
        new Client("Pi",".pi/agent","AGENTS.md"),
        new Client("Cursor",".cursor"),new Client("TRAE China",".trae-cn"),new Client("TRAE Global",".trae"),
        new Client("Cline",".cline"),new Client("OpenClaw",".openclaw"),new Client("Hermes Agent",".hermes"),
        new Client("Devin",".config/devin"),new Client("Shared Agent Skills",".agents")
    };

    const string Begin = "<!-- desktop-confetti:begin -->";
    const string End = "<!-- desktop-confetti:end -->";
    static readonly UTF8Encoding Utf8 = new UTF8Encoding(false,true);

    public static string Merge(string original,string rules)
    {
        string newline = original.Contains("\r\n") ? "\r\n" : "\n";
        string block = Begin+newline+rules+newline+End;
        int start = original.IndexOf(Begin,StringComparison.Ordinal), stop = original.IndexOf(End,StringComparison.Ordinal);
        if (start < 0 && stop < 0)
        {
            if (original.Split('\n').Any(line => line.TrimEnd('\r') == rules)) return original;
            if (original.Contains("desktop-confetti")) throw new IOException("Custom confetti rules found. Review before updating.");
            return original+(original.Length == 0 ? "" : newline+newline)+block+newline;
        }
        if (start < 0 || stop < start || original.LastIndexOf(Begin,StringComparison.Ordinal) != start ||
            original.LastIndexOf(End,StringComparison.Ordinal) != stop)
            throw new IOException("Missing or duplicate rule markers.");
        return original.Substring(0,start)+block+original.Substring(stop+End.Length);
    }

    public static void Install(Client client)
    {
        string binary = Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"confetti.exe");
        if (!File.Exists(binary)) throw new FileNotFoundException("Missing confetti.exe");
        string command = "& '"+binary.Replace("'","''")+"'";
        var writes = new Dictionary<string,string>();
        string folder = Path.Combine(client.Root,"skills","desktop-confetti");
        using (var reader = new StreamReader(Assembly.GetExecutingAssembly().GetManifestResourceStream("SKILL.md")))
            writes[Path.Combine(folder,"SKILL.md")] = reader.ReadToEnd().Replace("{{command}}",command);
        bool codex = client.Name == "Codex";
        if (codex) writes[Path.Combine(folder,"agents","openai.yaml")] =
            "interface:\n  display_name: Desktop Confetti\n  short_description: Play Windows effects and check live preferences\n  default_prompt: Use $desktop-confetti to launch a burst of confetti on my desktop.\n";
        if (client.Rule != null)
        {
            string alternate = Path.Combine(client.Root,"AGENTS.override.md");
            string path = codex && File.Exists(alternate) ? alternate : Path.Combine(client.Root,client.Rule);
            string rules = "For substantial completed work, difficult fixes, discoveries, major milestones, thanks or playful moments, consult the desktop-confetti skill. Skip routine answers. Check the current policy before one automatic effect. " +
                (codex ? "Use play --event EVENT --on-open with the current CODEX_THREAD_ID. Never fall back to immediate playback." :
                "Only when localAgents is enabled, use react --event EVENT. Never bypass event policy or cooldown.");
            writes[path] = Merge(File.Exists(path) ? Utf8.GetString(File.ReadAllBytes(path)) : "",rules);
        }
        foreach (var entry in writes)
        {
            var bytes = Utf8.GetBytes(entry.Value);
            bool exists = File.Exists(entry.Key);
            if (exists && File.ReadAllBytes(entry.Key).SequenceEqual(bytes)) continue;
            Directory.CreateDirectory(Path.GetDirectoryName(entry.Key));
            string temp = entry.Key+"."+Guid.NewGuid();
            File.WriteAllBytes(temp,bytes);
            if (exists) File.Replace(temp,entry.Key,temp+".bak");
            else File.Move(temp,entry.Key);
        }
    }
}
