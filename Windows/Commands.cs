using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Pipes;
using System.Linq;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Threading;
using System.Windows.Threading;

sealed class Commands
{
    static readonly string Name = "DesktopConfetti.Windows." + Process.GetCurrentProcess().SessionId + "." + WindowsIdentity.GetCurrent().User.Value;
    readonly Dispatcher dispatcher = Dispatcher.CurrentDispatcher;
    readonly SessionGate sessions = new SessionGate();
    readonly Action<Settings> configure;

    public Commands(Action<Settings> update) { configure = update; }

    static object Describe(Settings value)
    {
        return new Dictionary<string,object> {
            {"interaction",Agents.Info(value)},{"type",value.type},{"origin",value.origin},{"emoji",value.emoji},
            {"on-hit",value.hit},{"pairs",value.pairs},{"count",value.count},{"duration",value.duration},
            {"size",value.size},{"screen",value.screen},{"color",value.color == "random" ? "random" : "fixed"},
            {"textRGB",value.textRGB},{"shortcut",value.shortcut}
        };
    }

    public object Execute(string[] args)
    {
        var value = Settings.Load();
        if (args.SequenceEqual(new[]{"policy"})) return Agents.Info(value);
        var parameters = args.ToList();
        if (parameters.FirstOrDefault() == "config")
        {
            if (args.Length == 1 || args.SequenceEqual(new[]{"config","show"})) return Describe(value);
            if (args.SequenceEqual(new[]{"config","reset"})) value = new Settings();
            else if (args.Length > 2 && args[1] == "set") value.Apply(args.Skip(2).ToArray(),true);
            else throw new ArgumentException("Usage: confetti config show | set [options] | reset");
            configure(value);
            return Describe(value);
        }
        bool local = parameters.FirstOrDefault() == "react";
        if (local || parameters.FirstOrDefault() == "play") parameters.RemoveAt(0);
        string thread = null, occasion = null;
        var playback = new List<string>();
        var keys = new HashSet<string>();
        for (int index = 0; index < parameters.Count; index++)
        {
            string key = parameters[index];
            if (!keys.Add(key)) throw new ArgumentException("Duplicate option " + key);
            if (key == "--async") continue;
            if (++index >= parameters.Count) throw new ArgumentException("Missing value for " + key);
            string argument = parameters[index];
            if (key == "--event") occasion = argument;
            else if (key == "--on-open") thread = argument;
            else { playback.Add(key); playback.Add(argument); }
        }
        if (local && (occasion == null || thread != null))
            throw new ArgumentException("react requires --event and does not accept --on-open.");
        if (thread != null && occasion == null) occasion = "breakthrough";
        value.Apply(playback.ToArray());
        if (occasion != null)
        {
            string reason = Agents.Skip(value,occasion,local);
            if (reason != null) return Agents.Skipped(value,reason);
        }
        if (thread != null)
        {
            sessions.Schedule(thread,delegate {
                var current = Settings.Load();
                if (Agents.Skip(current,occasion,false) != null) return;
                current.Apply(playback.ToArray());
                Program.Play(current);
                Agents.Mark(occasion);
            });
            return new { ok = true, scheduled = true };
        }
        Program.Play(value);
        if (occasion == null) return new { ok = true, bursts = 1 };
        Agents.Mark(occasion);
        return new { ok = true, played = true, bursts = 1 };
    }

    static void Write(Stream stream,string text)
    {
        var bytes = Encoding.UTF8.GetBytes(text);
        if (bytes.Length > 65536) throw new InvalidDataException("Request too large.");
        stream.Write(BitConverter.GetBytes(bytes.Length),0,4);
        stream.Write(bytes,0,bytes.Length);
        stream.Flush();
    }

    static string Read(Stream stream)
    {
        var reader = new BinaryReader(stream);
        int size = reader.ReadInt32();
        if (size < 1 || size > 65536) throw new InvalidDataException();
        var payload = reader.ReadBytes(size);
        if (payload.Length != size) throw new EndOfStreamException();
        return Encoding.UTF8.GetString(payload);
    }

    public void Listen()
    {
        var access = new PipeSecurity();
        access.SetAccessRuleProtection(true,false);
        access.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.NetworkSid,null),PipeAccessRights.FullControl,AccessControlType.Deny));
        access.AddAccessRule(new PipeAccessRule(WindowsIdentity.GetCurrent().User,PipeAccessRights.FullControl,AccessControlType.Allow));
        var worker = new Thread(new ThreadStart(delegate {
            while (!dispatcher.HasShutdownStarted)
            {
                try
                {
                    using (var pipe = new NamedPipeServerStream(Name,PipeDirection.InOut,1,PipeTransmissionMode.Byte,PipeOptions.Asynchronous,4096,4096,access))
                    {
                        pipe.WaitForConnection();
                        using (var timeout = new Timer(state => pipe.Dispose(),null,10000,Timeout.Infinite))
                        {
                            string result;
                            try
                            {
                                var args = Settings.Json.Deserialize<string[]>(Read(pipe));
                                result = dispatcher.Invoke(new Func<string>(() => Settings.Json.Serialize(Execute(args))));
                            }
                            catch (Exception error) { result = Settings.Json.Serialize(new { error = error.GetBaseException().Message }); }
                            Write(pipe,result);
                        }
                    }
                }
                catch (Exception error) { Trace.WriteLine(error.Message); Thread.Sleep(100); }
            }
        }));
        worker.IsBackground = true;
        worker.Start();
    }

    public static int Send(string[] args)
    {
        if (args.SequenceEqual(new[]{"config","help"}) || args.LastOrDefault() == "--help" || args.LastOrDefault() == "-h" || args.SequenceEqual(new[]{"help"}))
        {
            Console.WriteLine(@"confetti [play] [--async] [--event NAME] [--on-open THREAD-ID] [options]
confetti policy | react --event NAME [options]
confetti config show | set [options] | reset
--type confetti|star|heart|flower|balloon|sparkle|custom
--origin sides|center|top|fireworks|meteor|ring
--count 1..600 (saved 10..600) --size 0.5..2.5 --duration 1..10 --screen cursor|all
--color random|fixed|#RRGGBB --emoji TEXT --on-hit CHAR --pairs JSON
config set: --mode quiet|reserved|natural|lively|custom --events fixed,complete
--cooldown 0..86400 --local-agents true|false --shortcut Ctrl+Alt+Space|default
Events: " + String.Join(", ",Agents.Events));
            return 0;
        }
        using (var pipe = new NamedPipeClientStream(".",Name,PipeDirection.InOut,PipeOptions.Asynchronous,TokenImpersonationLevel.Identification))
        {
            try { pipe.Connect(100); }
            catch (TimeoutException)
            {
                var start = new ProcessStartInfo(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"DesktopConfetti.exe"),"--background");
                start.UseShellExecute = false;
                using (Process.Start(start)) pipe.Connect(6500);
            }
            using (var timeout = new Timer(state => pipe.Dispose(),null,10000,Timeout.Infinite))
            {
                Write(pipe,Settings.Json.Serialize(args));
                string response = Read(pipe);
                var reply = Settings.Json.Deserialize<Dictionary<string,object>>(response);
                if (reply.ContainsKey("error")) throw new ArgumentException((string)reply["error"]);
                Console.OutputEncoding = new UTF8Encoding(false);
                Console.WriteLine(response);
            }
        }
        return 0;
    }
}
