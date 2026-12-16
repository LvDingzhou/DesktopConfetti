using System;
using System.IO;
using System.Linq;

static class Agents
{
    public static readonly string[] Modes = "quiet reserved natural lively custom".Split();
    public static readonly string[] Events = "breakthrough discovery complete fixed milestone attention blocked thanks fun".Split();
    public static readonly string[] Titles = { "Breakthrough","Discovery","Long task done","Hard bug fixed","Milestone","Needs approval","Needs help","Thank you","Playful moment" };
    static readonly string Stamp = Path.ChangeExtension(Settings.FileName,"last-effect");

    public static string[] Allowed(Settings value)
    {
        int custom = 0;
        foreach (var name in value.events.Split(','))
        {
            int index = Array.IndexOf(Events,name);
            if (index >= 0) custom |= 1 << index;
        }
        int allowed = Core.dc_events(Array.IndexOf(Modes,value.mode),custom);
        return Events.Where((name,index) => (allowed & (1 << index)) != 0).ToArray();
    }

    static int Remaining(Settings value)
    {
        var elapsed = (DateTime.UtcNow - File.GetLastWriteTimeUtc(Stamp)).TotalSeconds;
        return Core.dc_remaining(value.cooldown,elapsed);
    }

    public static object Info(Settings value)
    {
        return new { value.localAgents, value.mode, events = Allowed(value), value.cooldown, remaining = Remaining(value) };
    }

    public static string Skip(Settings value,string occasion,bool local)
    {
        if (!Events.Contains(occasion)) throw new ArgumentException("Unknown event: " + occasion);
        if (local && !value.localAgents) return "localAgents";
        if (!Allowed(value).Contains(occasion)) return "mode";
        return Remaining(value) > 0 ? "cooldown" : null;
    }

    public static object Skipped(Settings value,string reason)
    {
        return new { ok = true, played = false, skipped = reason, remaining = Remaining(value) };
    }

    public static void Mark(string occasion)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(Stamp));
        File.WriteAllText(Stamp,occasion);
    }
}
