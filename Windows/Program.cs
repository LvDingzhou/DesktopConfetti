using System;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;
using App = System.Windows.Application;

class Tray : NativeWindow, IDisposable
{
    readonly RegisteredWaitHandle listener;
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr handle);
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr handle,int id,uint modifiers,uint key);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr handle,int id);
    readonly NotifyIcon icon = new NotifyIcon();
    Preferences dialog;
    string activeKey;
    int keyId = 1;

    public static Keys ParseKey(string text)
    {
        string normalized = String.Join("+",text.Split('+').Select(part => {
            switch (part.ToLowerInvariant())
            {
                case "ctrl": return "Ctrl";
                case "opt": case "alt": return "Alt";
                case "shift": return "Shift";
                case "cmd": case "win": return "";
                case "return": return "Enter";
                default: return part.Length == 0 ? part : Char.ToUpperInvariant(part[0])+part.Substring(1);
            }
        }).Where(part => part.Length != 0));
        var keys = (Keys)new KeysConverter().ConvertFromInvariantString(normalized);
        if ((keys & (Keys.Control|Keys.Alt)) == 0 && !WindowsKey(text) || (keys & Keys.KeyCode) == Keys.None)
            throw new ArgumentException("快捷键示例：Ctrl+Alt+Space");
        return keys;
    }

    static bool WindowsKey(string text)
    {
        return text.Split('+').Any(part => String.Equals(part,"cmd",StringComparison.OrdinalIgnoreCase) ||
            String.Equals(part,"win",StringComparison.OrdinalIgnoreCase));
    }

    void Register(string text)
    {
        if (text == activeKey) return;
        Keys keys = ParseKey(text);
        if (activeKey != null && WindowsKey(activeKey) == WindowsKey(text) && ParseKey(activeKey) == keys) return;
        uint flags = (uint)(0x4000 | (WindowsKey(text) ? 8 : 0) | ((keys & Keys.Alt) != 0 ? 1 : 0) |
            ((keys & Keys.Control) != 0 ? 2 : 0) | ((keys & Keys.Shift) != 0 ? 4 : 0));
        int next = 3 - keyId;
        if (!RegisterHotKey(Handle,next,flags,(uint)(keys & Keys.KeyCode)))
            throw new ArgumentException("无法注册快捷键 " + text + "，请在设置中更换。");
        UnregisterHotKey(Handle,keyId);
        activeKey = text;
        icon.ContextMenuStrip.Items[0].Text = "Play   " + text;
        keyId = next;
    }

    protected override void WndProc(ref Message message)
    {
        if (message.Msg == 0x312) { if (dialog == null || !dialog.Recording) Play(); else dialog.StopRecording(); }
        else base.WndProc(ref message);
    }

    public Tray(EventWaitHandle signal,bool background)
    {
        CreateHandle(new CreateParams());
        icon.Icon = System.Drawing.Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        icon.Text = "Desktop Confetti";
        icon.ContextMenuStrip = new ContextMenuStrip();
        icon.ContextMenuStrip.Items.Add("Play",null,delegate { Play(); });
        icon.ContextMenuStrip.Items.Add("Settings…",null,delegate { Edit(); });
        icon.ContextMenuStrip.Items.Add("Quit Desktop Confetti",null,delegate { App.Current.Shutdown(); });
        icon.MouseClick += (sender, args) => { if (args.Button == MouseButtons.Left) Play(); };
        icon.Visible = true;
        try { Register(Settings.Load().shortcut); }
        catch (Exception error) { MessageBox.Show(error.Message); }
        new Commands(Configure).Listen();
        if (!background) Edit();
        var dispatcher = App.Current.Dispatcher;
        listener = ThreadPool.RegisterWaitForSingleObject(signal,delegate {
            dispatcher.BeginInvoke(new Action(Edit));
        },null,Timeout.Infinite,false);
    }

    void Configure(Settings next)
    {
        string old = activeKey;
        Register(next.shortcut);
        try { next.Save(); }
        catch { if (old != null) Register(old); throw; }
        if (dialog != null) dialog.Reload(next);
    }

    void Play()
    {
        try { Program.Play(Settings.Load()); }
        catch (Exception error) { MessageBox.Show(error.Message); }
    }

    void Edit()
    {
        if (dialog == null)
        {
            dialog = new Preferences(Register);
            dialog.Closed += delegate { App.Current.Shutdown(); };
        }
        dialog.Show();
        dialog.WindowState = System.Windows.WindowState.Normal;
        dialog.Activate();
        SetForegroundWindow(new System.Windows.Interop.WindowInteropHelper(dialog).Handle);
    }

    public void Dispose()
    {
        listener.Unregister(null);
        UnregisterHotKey(Handle,keyId);
        var artwork = icon.Icon;
        icon.Dispose();
        if (artwork != null) artwork.Dispose();
        DestroyHandle();
    }
}

class Program
{
    public static void Play(Settings options)
    {
        foreach (var monitor in options.screen == "all" ? Screen.AllScreens : new[]{Screen.FromPoint(Cursor.Position)})
        {
            var layer = new Overlay(monitor);
            try { layer.Burst(options); }
            catch { layer.Close(); throw; }
        }
    }

    [STAThread]
    static int Main(string[] args)
    {
        try
        {
            Application.EnableVisualStyles();
#if CLI
            return Commands.Send(args);
#else
            bool background = args.SequenceEqual(new[]{"--background"});
            bool created;
            using (var signal = new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\DesktopConfetti.Windows.Show",out created))
            {
                if (!created) { if (!background) signal.Set(); return 0; }
                var app = new App { ShutdownMode = System.Windows.ShutdownMode.OnExplicitShutdown };
                using (var tray = new Tray(signal,background)) return app.Run();
            }
#endif
        }
        catch (Exception error)
        {
#if CLI
            Console.Error.WriteLine(error.Message);
#else
            MessageBox.Show(error.Message,"Desktop Confetti");
#endif
            return 1;
        }
    }
}
