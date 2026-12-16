using System;
using System.IO;
using System.Linq;
using System.Windows;

static class Tests
{
    static void Expect(bool ok,string name)
    {
        if (!ok) throw new Exception(name);
    }

    static void Reject(Action action)
    {
        try { action(); }
        catch (ArgumentException) { return; }
        catch (IOException) { return; }
        throw new Exception("Accepted invalid input");
    }

    static void VerifySession()
    {
        string current = Environment.GetEnvironmentVariable("CODEX_THREAD_ID");
        Expect(!String.IsNullOrWhiteSpace(current),"No current local chat");
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        var timer = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(150) };
        var watch = System.Diagnostics.Stopwatch.StartNew();
        var commands = new Commands(value => value.Save());
        var request = new[]{"play","--event","complete","--on-open",current,"--count","20","--duration","1","--screen","cursor"};
        int opened = 0;
        app.Startup += delegate {
            Console.WriteLine(Settings.Json.Serialize(commands.Execute(request)));
            Console.WriteLine(Settings.Json.Serialize(commands.Execute(request)));
            timer.Start();
        };
        timer.Tick += delegate {
            opened = Math.Max(opened,app.Windows.Count);
            if (watch.Elapsed.TotalSeconds > 10 || (opened > 0 && app.Windows.Count == 0)) app.Shutdown();
        };
        app.Run();
        Expect(opened == 1,"one visible burst for two scheduled requests");
        Expect(Agents.Skip(Settings.Load(),"complete",false) == "cooldown","cooldown after focus");
        Console.WriteLine("One burst confirmed after focus; subsequent event blocked.");
    }

    [STAThread]
    static void Main(string[] arguments)
    {
        try { Verify(arguments); }
        catch (Exception error)
        {
            Console.Error.WriteLine(error.GetType().Name + ": " + error.Message);
            Console.Error.WriteLine(error.StackTrace);
            Environment.ExitCode = 1;
        }
    }

    static void Verify(string[] arguments)
    {
        if (arguments.SequenceEqual(new[]{"--session"})) { VerifySession(); return; }
        int[] counts = {0,1,5,9,2};
        for (int index = 0; index < Agents.Modes.Length; index++)
        {
            var value = new Settings();
            value.Apply(new[]{"--mode",Agents.Modes[index],"--events","fun,fixed,fun"},true);
            Expect(Agents.Allowed(value).Length == counts[index],"mode");
        }
        Reject(() => new Settings().Apply(new[]{"--mode","bad"},true));
        Reject(() => new Settings().Apply(new[]{"--cooldown","86401"},true));
        Reject(() => new Settings().Apply(new[]{"--events","fun,bad"},true));
        Reject(() => new Settings().Apply(new[]{"--count","9"},true));
        Reject(() => new Settings().Apply(new[]{"--pairs","{}","--on-hit","🐤"}));
        Reject(() => new Settings().Apply(new[]{"--emoji","   "}));
        Reject(() => new Settings().Apply(new[]{"--count","5","--count","4"}));
        var example = new Settings();
        example.Apply(new[]{"--pairs","{\"🥚\":\"🐣\",\"💔\":\"❤️\"}"});
        Expect(example.pairs.Count == 2 && example.type == "custom","hover pairs");
        example.Apply(new[]{"--emoji","👩‍💻","--on-hit","🐣"});
        Expect(example.pairs.Count == 0 && Settings.Single(example.emoji),"emoji");
        example.Apply(new[]{"--shortcut","ctrl+opt+cmd+space"},true);
        Expect(Agents.Skip(example,"fixed",true) == "localAgents","opt-in");
        var commands = new Commands(value => value.Save());
        commands.Execute(new[]{"config","set","--count","50","--color","#BADA55","--local-agents","true"});
        commands.Execute(new[]{"config","set","--color","random"});
        Expect(Settings.Load().textRGB == "#BADA55" && Settings.Load().localAgents,"saved ink");
        commands.Execute(new[]{"config","reset"});
        Expect(Settings.Load().count == 320 && !Settings.Load().localAgents,"reset");
        Agents.Mark("fixed");
        Expect(Agents.Skip(Settings.Load(),"complete",false) == "cooldown","cooldown");
        Expect(Agents.Skip(new Settings { cooldown = 0 },"complete",false) == null,"zero cooldown");
        var titles = SessionGate.Titles(new[]{@"{""id"":""a"",""thread_name"":""same""}",@"{""id"":""b"",""thread_name"":""same""}",
            @"{""id"":""c"",""thread_name"":""old""}",@"{""id"":""c"",""thread_name"":""new""}"});
        Expect(titles.Count == 1 && titles["new"] == "c","unique latest title");
        Console.WriteLine("Policy, options and session checks passed");

        var stage = new Stage { Width = 1600, Height = 900, Dock = new Rect(0,0,1600,40) };
        stage.Windows.Add(new Rect(100,80,700,400));
        stage.Windows.Add(new Rect(200,90,700,240));
        for (int origin = 0; origin < 6; origin++)
        {
            for (int index = 0; index < 600; index++)
            {
                var path = new Flight(stage,origin,index,5,5,1.2,true);
                Expect(path.Duration > 0 && path.Duration+path.Delay <= 5.00001,"lifetime");
                Expect(path.Points.Length == 91 && path.Angle.Length == 46,"keyframes");
                Expect(path.Points.All(point => Math.Abs(point.X)<10000 && Math.Abs(point.Y)<10000),"finite");
                Expect(path.Flip.All(scale => scale >= .12 && scale <= 1),"flip");
                if (origin == 3) Expect(Math.Abs(path.Delay-5*(index%3)*.14)<.0001,"fireworks");
                if (origin == 5) Expect(path.Points[0] == new Point(800,477),"ring");
                if (path.Docked <= 90) Expect(path.Points[90] == path.Points[path.Docked],"pile");
            }
        }
        Console.WriteLine("3600 flights passed");


        string root = Path.Combine(Path.GetTempPath(),"DesktopConfetti.Tests."+Guid.NewGuid());
        Directory.CreateDirectory(root);
        Environment.SetEnvironmentVariable("CODEX_HOME",Path.Combine(root,"codex"));
        foreach (var template in Installer.Clients)
        {
            var client = new Installer.Client(template.Name,Path.Combine(root,template.Name.Replace("/","-")),template.Rule);
            Expect(client.Root.StartsWith(root+Path.DirectorySeparatorChar),"isolated home");
            Directory.CreateDirectory(client.Root);
            if (client.Rule != null)
            {
                var file = Path.Combine(client.Root,client.Rule);
                Directory.CreateDirectory(Path.GetDirectoryName(file));
                File.WriteAllText(file,"My preferences");
            }
            Installer.Install(client);
            Installer.Install(client);
            var skill = File.ReadAllText(Path.Combine(client.Root,"skills","desktop-confetti","SKILL.md"));
            Expect(skill.Contains("react --event") && !skill.Contains("{{command}}"),"skill");
            if (client.Rule != null)
            {
                var file = Path.Combine(client.Root,client.Rule);
                var content = File.ReadAllText(file);
                Expect(content.StartsWith("My preferences") && content.Contains("desktop-confetti:begin"),"preservation");
                Expect(Directory.GetFiles(Path.GetDirectoryName(file),"*.bak").Length == 1,"idempotent install");
            }
        }
        Reject(() => Installer.Merge("<!-- desktop-confetti:begin -->","rules"));
        Reject(() => Installer.Merge("my desktop-confetti rules","rules"));
        Console.WriteLine("Isolated installer checks passed: " + Installer.Clients.Length);
    }
}
