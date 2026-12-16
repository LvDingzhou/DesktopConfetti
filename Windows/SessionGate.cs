using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Threading;
using System.Windows.Automation;
using System.Threading.Tasks;

sealed class SessionGate
{
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window,out int process);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr window,StringBuilder title,int length);

    class Pending
    {
        public DateTime Deadline = DateTime.UtcNow.AddDays(1);
        public DateTime? Focused;
        public Action Play;
    }

    readonly Dictionary<string,Pending> pending = new Dictionary<string,Pending>();
    readonly DispatcherTimer timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(350) };
    readonly string index = Path.Combine(new Installer.Client("Codex",".codex").Root,"session_index.jsonl");
    DateTime lastWrite;
    Dictionary<string,string> names;

    public SessionGate() { timer.Tick += Check; }

    public void Schedule(string thread,Action play)
    {
        Guid id;
        if (!Guid.TryParseExact(thread,"D",out id)) throw new ArgumentException("A valid Codex thread ID is required.");
        if (!File.Exists(index)) throw new IOException("The local Codex session index is unavailable.");
        string key = id.ToString();
        if (!pending.ContainsKey(key)) pending.Add(key,new Pending { Play = play });
        timer.Start();
    }

    public static Dictionary<string,string> Titles(IEnumerable<string> lines)
    {
        var titles = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
        foreach (string line in lines)
        {
            if (String.IsNullOrWhiteSpace(line)) continue;
            var item = Settings.Json.Deserialize<Dictionary<string,object>>(line);
            if (item == null || !item.ContainsKey("id") || !item.ContainsKey("thread_name") ||
                !(item["id"] is string) || !(item["thread_name"] is string)) throw new InvalidDataException();
            titles[(string)item["id"]] = (string)item["thread_name"];
        }
        return titles.Where(entry => entry.Value.Length > 0).GroupBy(entry => entry.Value)
            .Where(group => group.Count() == 1).ToDictionary(group => group.Key,group => group.First().Key.ToLowerInvariant());
    }

    static bool IsCodex(Process process)
    {
        if (String.Equals(process.ProcessName,"Codex",StringComparison.OrdinalIgnoreCase)) return true;
        return String.Equals(process.ProcessName,"ChatGPT",StringComparison.OrdinalIgnoreCase)
            && process.MainModule.FileName.IndexOf(@"\OpenAI.Codex_",StringComparison.OrdinalIgnoreCase) >= 0;
    }

    static bool Selected(IntPtr window,string title)
    {
        var root = AutomationElement.FromHandle(window);
        if (root == null) return false;
        var matches = root.FindAll(TreeScope.Descendants,new PropertyCondition(AutomationElement.NameProperty,title));
        foreach (AutomationElement element in matches)
        {
            if (element.Current.IsOffscreen) continue;
            if (element.Current.ControlType == ControlType.Document) return true;
            var node = element;
            for (int depth = 0; depth < 4 && node != null && !node.Equals(root); depth++)
            {
                object pattern;
                if (node.TryGetCurrentPattern(SelectionItemPattern.Pattern,out pattern) &&
                    ((SelectionItemPattern)pattern).Current.IsSelected) return true;
                node = TreeWalker.ControlViewWalker.GetParent(node);
            }
        }
        return false;
    }

    public string Active(string[] waiting)
    {
        IntPtr window = GetForegroundWindow();
        int pid;
        GetWindowThreadProcessId(window,out pid);
        if (pid <= 0) return null;
        using (var process = Process.GetProcessById(pid))
            if (!IsCodex(process)) return null;
        var title = new StringBuilder(2048);
        if (GetWindowText(window,title,title.Capacity) == 0) return null;
        var modified = File.GetLastWriteTimeUtc(index);
        if (names == null || modified != lastWrite)
        {
            names = Titles(File.ReadLines(index));
            lastWrite = modified;
        }
        string id;
        if (names.TryGetValue(title.ToString(),out id)) return id;
        if (title.ToString() != "Codex" && title.ToString() != "ChatGPT") return null;
        string selected = null;
        foreach (var entry in names.Where(entry => waiting.Contains(entry.Value)))
        {
            if (!Selected(window,entry.Key)) continue;
            if (selected != null) return null;
            selected = entry.Value;
        }
        return GetForegroundWindow() == window ? selected : null;
    }

    bool checking;
    async void Check(object sender,EventArgs args)
    {
        if (checking) return;
        checking = true;
        string active = null;
        var waiting = pending.Keys.ToArray();
        try { active = await Task.Run(() => Active(waiting)); }
        catch (Exception error) { Trace.WriteLine(error.Message); }
        checking = false;
        var now = DateTime.UtcNow;
        foreach (var entry in pending.ToArray())
        {
            var item = entry.Value;
            if (now >= item.Deadline) pending.Remove(entry.Key);
            else if (active != entry.Key) item.Focused = null;
            else if (!item.Focused.HasValue) item.Focused = now;
            else if ((now-item.Focused.Value).TotalMilliseconds >= 250)
            {
                pending.Remove(entry.Key);
                try { item.Play(); }
                catch (Exception error) { Trace.WriteLine(error.Message); }
            }
        }
        if (pending.Count == 0) timer.Stop();
    }
}
