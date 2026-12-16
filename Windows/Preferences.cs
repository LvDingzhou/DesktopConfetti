using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Markup;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

class Preferences : Window
{
    static readonly Brush Blue = Paint("#087BFA"), Gray = Paint("#6D6D73"), Base = Paint("#F6F6F8");
    static readonly string[] Pairs = "💣💥 🥚🐣 🌱🌸 🐛🦋 💔❤️ 😐😍".Split();
    static readonly string[] Names = "Confetti Stars Hearts Flowers Balloons Sparkles Custom".Split();
    readonly Action<string> register;
    readonly StackPanel body = new StackPanel { Margin = new Thickness(20,18,20,18) };
    readonly DispatcherTimer autosave = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(180) };
    Settings value;
    TextBlock status;
    Button record;
    StackPanel editor;
    public bool Recording { get; private set; }

    public Preferences(Action<string> registerKey)
    {
        register = registerKey;
        Title = "Desktop Confetti";
        FontFamily = new FontFamily("Segoe UI");
        FontSize = 13;
        Foreground = Paint("#232326");
        Background = Base;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        ResizeMode = ResizeMode.CanMinimize;
        SizeToContent = SizeToContent.WidthAndHeight;
        MaxHeight = SystemParameters.WorkArea.Height;
        UseLayoutRounding = true;
        TextOptions.SetTextFormattingMode(this,TextFormattingMode.Display);
        using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("Theme.xaml"))
            Resources = (ResourceDictionary)XamlReader.Load(stream);
        body.Width = 552;
        Content = new ScrollViewer { Background = Base, Content = body, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        autosave.Tick += delegate { Save(); };
        try { value = Settings.Load(); }
        catch (Exception error) { MessageBox.Show(error.Message); value = new Settings(); }
        Build();
        Closing += delegate { if (autosave.IsEnabled) Save(); };
        Deactivated += delegate { StopRecording(); };
        PreviewKeyDown += CaptureKey;
    }

    static Brush Paint(string hex)
    {
        var brush = (Brush)new BrushConverter().ConvertFromString(hex);
        brush.Freeze();
        return brush;
    }

    static TextBlock Label(string text,double width = Double.NaN)
    {
        return new TextBlock { Text = text, Width = width, VerticalAlignment = VerticalAlignment.Center };
    }

    static Image Glyph(string glyph,double size)
    {
        return new Image { Source = Glyphs.Image(glyph,Colors.Black), Width = size, Height = size,
            Stretch = Stretch.Uniform, VerticalAlignment = VerticalAlignment.Center };
    }

    static StackPanel Line(params UIElement[] children)
    {
        var line = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        foreach (var child in children) line.Children.Add(child);
        return line;
    }

    static DockPanel Row(UIElement left,UIElement right,UIElement center = null)
    {
        var row = new DockPanel();
        DockPanel.SetDock(right,Dock.Right);
        row.Children.Add(right);
        if (center != null) DockPanel.SetDock(left,Dock.Left);
        row.Children.Add(left);
        if (center != null) row.Children.Add(center);
        return row;
    }

    static Button Click(object content,Action action,bool link = false)
    {
        var button = new Button { Content = content, VerticalAlignment = VerticalAlignment.Center };
        if (link)
        {
            button.Foreground = Blue;
            button.Background = button.BorderBrush = Brushes.Transparent;
            button.Padding = new Thickness(5,3,5,3);
        }
        button.Click += delegate { action(); };
        return button;
    }

    static void Add(Panel parent,FrameworkElement element,double top = 11)
    {
        element.Margin = new Thickness(0,top,0,0);
        parent.Children.Add(element);
    }

    void Change()
    {
        autosave.Stop();
        autosave.Start();
    }

    bool Save()
    {
        autosave.Stop();
        try
        {
            value.Validate();
            register(value.shortcut);
            value.Save();
            status.Visibility = Visibility.Collapsed;
            return true;
        }
        catch (Exception error)
        {
            status.Text = error.Message;
            status.Visibility = Visibility.Visible;
            return false;
        }
    }

    static void Tile(Button button,bool active)
    {
        button.BorderBrush = active ? Blue : Brushes.Transparent;
        button.Background = Paint(active ? "#D8E9FC" : "#EAEAED");
        button.FontWeight = active ? FontWeights.SemiBold : FontWeights.Normal;
        button.BorderThickness = new Thickness(1.4);
    }

    static FrameworkElement Segments(string labels,int selected,Action<int> select,double height)
    {
        var strip = new UniformGrid { Rows = 1 };
        Action<int> refresh = current => {
            for (int index = 0; index < strip.Children.Count; index++)
            {
                var button = (Button)strip.Children[index];
                button.Background = index == current ? Brushes.White : Brushes.Transparent;
                button.BorderBrush = index == current ? Paint("#15000000") : Brushes.Transparent;
                button.FontWeight = index == current ? FontWeights.SemiBold : FontWeights.Normal;
            }
        };
        foreach (var text in labels.Split('|'))
        {
            int index = strip.Children.Count;
            var button = Click(text,delegate { refresh(index); select(index); });
            button.Height = height - 4;
            button.Padding = new Thickness(2,0,2,0);
            strip.Children.Add(button);
        }
        refresh(selected);
        return new Border { Background = Paint("#E2E2E6"), Padding = new Thickness(2),
            CornerRadius = new CornerRadius(8), Child = strip };
    }

    static FrameworkElement ControlsIcon()
    {
        return new System.Windows.Shapes.Path { Data = Geometry.Parse(
            "M1,4 H5 M9,4 H21 M1,11 H13 M17,11 H21 M1,18 H7 M11,18 H21 " +
            "M5,4 A2,2 0 1 0 9,4 A2,2 0 1 0 5,4 M13,11 A2,2 0 1 0 17,11 A2,2 0 1 0 13,11 " +
            "M7,18 A2,2 0 1 0 11,18 A2,2 0 1 0 7,18"), Stroke = Paint("#303036"), StrokeThickness = 1.45,
            StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round,
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
    }

    public void Reload(Settings next)
    {
        autosave.Stop();
        Recording = false;
        value = next;
        Build();
    }

    void Build()
    {
        body.Children.Clear();
        var tiles = new UniformGrid { Rows = 1, Margin = new Thickness(-3,0,-3,0) };
        for (int index = 0; index < Names.Length; index++)
        {
            int choice = index;
            var title = Label(Names[index]);
            title.FontSize = 12;
            title.HorizontalAlignment = HorizontalAlignment.Center;
            var contents = new StackPanel();
            contents.Children.Add(new Border { Height = 31, Child = index == 6 ? ControlsIcon() : Glyph(Glyphs.Icons[index],31) });
            Add(contents,title,3);
            var tile = Click(contents,delegate {
                if (value.type == Settings.Types[choice]) return;
                value.type = Settings.Types[choice];
                for (int other = 0; other < tiles.Children.Count; other++) Tile((Button)tiles.Children[other],choice == other);
                ShowEditor(choice == 6);
                Change();
            });
            tile.Padding = new Thickness(0);
            tile.Margin = new Thickness(3,0,3,0);
            tile.Height = 62;
            Tile(tile,Settings.Types[index] == value.type);
            tiles.Children.Add(tile);
        }
        body.Children.Add(tiles);
        editor = new StackPanel { ClipToBounds = true };
        body.Children.Add(editor);
        if (value.type == "custom") Custom();
        Add(body,Segments("Sides|Center|Rain|Fireworks|Meteors|Ring",Array.IndexOf(Settings.Origins,value.origin),
            index => { value.origin = Settings.Origins[index]; Change(); },32),15);
        Divider();
        Number("Per screen",value.count,10,600,10,number => number.ToString("0"),number => value.count = (int)number);
        Number("Size",value.size,.5,2.5,.1,number => number.ToString("P0"),number => value.size = number);
        Number("Duration",value.duration,1,10,.5,number => number.ToString("0.#") + " s",number => value.duration = number);
        var displays = Segments("All|Under pointer",value.screen == "all" ? 0 : 1,
            index => { value.screen = index == 0 ? "all" : "cursor"; Change(); },27);
        displays.Width = 204;
        var reset = Click("Reset all settings",delegate {
            if (MessageBox.Show(this,"Reset all settings and clear your selected pairs?",Title,MessageBoxButton.OKCancel) != MessageBoxResult.OK) return;
            value = new Settings();
            Build();
            Save();
        },true);
        reset.Foreground = Gray;
        Add(body,Row(Line(Label("Displays",80),displays),reset));
        var details = Click(ControlsIcon(),Policy,true);
        details.ToolTip = "Events and cooldown";
        details.Margin = new Thickness(7,0,0,0);
        var modes = Segments("Quiet|Reserved|Natural|Lively|Custom",Array.IndexOf(Agents.Modes,value.mode),index => {
            value.mode = Agents.Modes[index]; Change();
            if (value.mode == "custom") Policy();
        },27);
        Add(body,Row(Label("AI mode",80),details,modes));
        var agents = Label("Codex, Claude Code, Cursor and more");
        agents.Foreground = Gray;
        Add(body,Row(Line(Label("Agents",80),agents),Click("Install skills and rules",Install)));
        Divider();
        status = Label("");
        status.TextWrapping = TextWrapping.Wrap;
        status.Foreground = Brushes.Firebrick;
        status.Visibility = Visibility.Collapsed;
        Add(body,status);
        record = Click(value.shortcut + "   ✎",delegate {
            if (Recording) StopRecording();
            else { Recording = true; record.Content = "Press shortcut…  Esc"; }
        });
        var restore = Click("↺",delegate {
            StopRecording();
            SetKey(new Settings().shortcut);
        },true);
        restore.FontSize = 18;
        restore.ToolTip = "Reset shortcut";
        var hide = Click("Hide to tray",Hide,true);
        hide.Foreground = Gray;
        var play = Click(Line(Glyph("🎉",23),Label("  Play now")),delegate {
            if ((autosave.IsEnabled || status.Visibility == Visibility.Visible) && !Save()) return;
            try { Program.Play(Settings.Load()); }
            catch (Exception error) { MessageBox.Show(this,error.Message); }
        });
        play.Background = Blue;
        play.Foreground = Brushes.White;
        play.FontWeight = FontWeights.SemiBold;
        play.MinWidth = 120;
        play.Height = 33;
        var caption = Label("Shortcut",64);
        caption.Foreground = Gray;
        Add(body,Row(Line(caption,record,restore),Line(hide,play)),14);
    }

    void Divider()
    {
        Add(body,new Border { Height = 1, Background = Paint("#DCDCE0") },14);
    }

    void Number(string name,double initial,double min,double max,double step,Func<double,string> format,Action<double> apply)
    {
        var label = Label(format(initial),62);
        label.TextAlignment = TextAlignment.Right;
        var slider = new Slider { Minimum = min, Maximum = max, Value = initial,
            SmallChange = step, LargeChange = step, VerticalAlignment = VerticalAlignment.Center };
        slider.ValueChanged += delegate {
            double target = Math.Min(max,Math.Max(min,Math.Round(Math.Round(slider.Value / step) * step,2)));
            if (slider.Value != target) { slider.Value = target; return; }
            label.Text = format(target);
            apply(target);
            Change();
        };
        var arrows = new StackPanel { Margin = new Thickness(8,0,0,0) };
        foreach (int direction in new[]{1,-1})
        {
            var arrow = Click(direction == 1 ? "▲" : "▼",delegate { slider.Value += direction * step; });
            arrow.Height = 13;
            arrow.Width = 19;
            arrow.FontSize = 8;
            arrow.Padding = new Thickness(0);
            arrows.Children.Add(arrow);
        }
        Add(body,Row(Label(name,80),Line(label,arrows),slider));
    }

    public void StopRecording()
    {
        Recording = false;
        record.Content = value.shortcut + "   ✎";
    }

    void SetKey(string text)
    {
        string old = value.shortcut;
        value.shortcut = text;
        if (!Save()) value.shortcut = old;
        StopRecording();
    }

    void CaptureKey(object sender,KeyEventArgs args)
    {
        if (!Recording) return;
        args.Handled = true;
        var key = args.Key == Key.System ? args.SystemKey : args.Key;
        if (key == Key.Escape) { StopRecording(); return; }
        if (key >= Key.LeftShift && key <= Key.RightAlt || Keyboard.Modifiers == ModifierKeys.None) return;
        if (key == Key.LWin || key == Key.RWin) return;
        var keys = (Forms.Keys)KeyInterop.VirtualKeyFromKey(key);
        if ((Keyboard.Modifiers & ModifierKeys.Control) != 0) keys |= Forms.Keys.Control;
        if ((Keyboard.Modifiers & ModifierKeys.Alt) != 0) keys |= Forms.Keys.Alt;
        if ((Keyboard.Modifiers & ModifierKeys.Shift) != 0) keys |= Forms.Keys.Shift;
        SetKey(((Keyboard.Modifiers & ModifierKeys.Windows) != 0 ? "Win+" : "") + new Forms.KeysConverter().ConvertToInvariantString(keys));
    }

    void ShowEditor(bool show)
    {
        editor.BeginAnimation(HeightProperty,null);
        if (show && editor.Children.Count == 0) Custom();
        editor.Measure(new Size(552,Double.PositiveInfinity));
        double height = editor.DesiredSize.Height;
        if (height == 0) return;
        var animation = new DoubleAnimation(show ? 0 : height,show ? height : 0,TimeSpan.FromMilliseconds(170))
            { EasingFunction = new QuadraticEase { EasingMode = EasingMode.EaseOut } };
        animation.Completed += delegate {
            if (!show && value.type != "custom") editor.Children.Clear();
            editor.BeginAnimation(HeightProperty,null);
        };
        editor.BeginAnimation(HeightProperty,animation);
    }

    void Custom()
    {
        editor.Children.Clear();
        string title = value.pairs.Count == 0 ? "Hover pairs" : "Random mix · " + value.pairs.Count + " selected";
        var heading = Label(title);
        heading.FontWeight = FontWeights.SemiBold;
        var all = Click("Select presets",delegate {
            foreach (string pair in Pairs)
            {
                var glyphs = Settings.Characters(pair).ToArray();
                if (value.pairs.Count < 32 || value.pairs.ContainsKey(glyphs[0])) value.pairs[glyphs[0]] = glyphs[1];
            }
            Custom(); Change();
        },true);
        var clear = Click("Clear selection",delegate { value.pairs.Clear(); Custom(); Change(); },true);
        clear.IsEnabled = value.pairs.Count > 0;
        Add(editor,Row(heading,Line(all,clear)),13);
        var presets = new UniformGrid { Rows = 1 };
        var extra = new WrapPanel();
        var defaults = Pairs.Select(pair => Settings.Characters(pair).ToArray())
            .Select(parts => new KeyValuePair<string,string>(parts[0],parts[1])).ToList();
        foreach (var pair in defaults.Concat(value.pairs.Except(defaults)))
        {
            string from = pair.Key, to = pair.Value;
            bool selected = value.pairs.ContainsKey(from) && value.pairs[from] == to;
            var button = Click(Line(Glyph(from,24),Label(" → "),Glyph(to,24)),delegate {
                if (selected) value.pairs.Remove(from);
                else if (value.pairs.Count < 32 || value.pairs.ContainsKey(from)) value.pairs[from] = to;
                Custom(); Change();
            });
            button.Margin = new Thickness(3,0,3,0);
            button.Padding = new Thickness(2);
            button.Height = 35;
            Tile(button,selected);
            if (defaults.Contains(pair)) presets.Children.Add(button);
            else extra.Children.Add(button);
        }
        Add(editor,presets,7);
        if (extra.Children.Count > 0) Add(editor,extra,5);
        var fromBox = Input(value.emoji,"Text or emoji");
        var toBox = Input(value.hit,"On hover (optional)");
        var add = Click("Add pair",delegate {
            value.pairs[value.emoji] = value.hit;
            Custom(); Change();
        });
        Action update = delegate {
            value.emoji = fromBox.Text;
            value.hit = toBox.Text;
            add.IsEnabled = Settings.Single(value.emoji) && Settings.Single(value.hit) &&
                (value.pairs.Count < 32 || value.pairs.ContainsKey(value.emoji));
            Change();
        };
        fromBox.TextChanged += delegate { update(); };
        toBox.TextChanged += delegate { update(); };
        add.IsEnabled = Settings.Single(value.emoji) && Settings.Single(value.hit) && value.pairs.Count < 32;
        Add(editor,Row(Line(InputView(fromBox),Picker(fromBox),Label("  →   "),InputView(toBox),Picker(toBox)),add),10);
        var color = Click(" ",delegate {
            using (var picker = new Forms.ColorDialog { FullOpen = true })
                if (picker.ShowDialog() == Forms.DialogResult.OK)
                {
                    value.color = String.Format("#{0:X2}{1:X2}{2:X2}",picker.Color.R,picker.Color.G,picker.Color.B);
                    Custom(); Change();
                }
        });
        color.Background = value.Ink();
        color.Width = 34;
        color.Height = 19;
        var random = new CheckBox { Content = "Random colors", IsChecked = value.color == "random",
            VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(14,0,0,0) };
        color.IsEnabled = random.IsChecked != true;
        random.Click += delegate {
            value.color = random.IsChecked == true ? "random" : "fixed";
            Custom(); Change();
        };
        var note = Label(value.pairs.Count == 0 ? "" : "Using selected pairs only");
        note.Foreground = Gray;
        note.FontSize = 12;
        Add(editor,Row(Line(Label("Text color  "),color,random),note),10);
    }

    static TextBox Input(string text,string hint)
    {
        return new TextBox { Text = text, ToolTip = hint, Width = 174, Height = 28, Padding = new Thickness(6,2,6,2),
            VerticalContentAlignment = VerticalAlignment.Center, BorderBrush = Paint("#CACAD0") };
    }

    static Grid InputView(TextBox box)
    {
        var grid = new Grid();
        grid.Children.Add(box);
        var preview = new StackPanel { Orientation = Orientation.Horizontal, IsHitTestVisible = false,
            Margin = new Thickness(6,0,6,0), ClipToBounds = true, Width = 160 };
        grid.Children.Add(preview);
        Action refresh = delegate {
            preview.Children.Clear();
            box.Foreground = Brushes.Black;
            if (box.IsKeyboardFocusWithin) return;
            if (box.Text == "")
            {
                var hint = Label((string)box.ToolTip);
                hint.Foreground = Gray;
                preview.Children.Add(hint);
                return;
            }
            if (!box.Text.Any(character => Char.IsSurrogate(character) || character >= 0x2300 && character <= 0x2bff)) return;
            box.Foreground = Brushes.Transparent;
            foreach (var glyph in Settings.Characters(box.Text).Take(7)) preview.Children.Add(Glyph(glyph,23));
        };
        box.IsKeyboardFocusWithinChanged += delegate { refresh(); };
        box.TextChanged += delegate { refresh(); };
        refresh();
        return grid;
    }

    Button Picker(TextBox box)
    {
        return Click(Glyph("🙂",23),delegate {
            var grid = new UniformGrid { Columns = 6 };
            var popup = new Popup { PlacementTarget = box, Placement = PlacementMode.Bottom, StaysOpen = false,
                AllowsTransparency = true, Child = new Border { Child = grid, Background = Brushes.White,
                    BorderBrush = Paint("#C9C9CD"), BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(9), Padding = new Thickness(10) } };
            foreach (string icon in Settings.Characters(String.Join("",Pairs) + "🎉🎈✨⭐️🌟🎆🍀🌈🌙☀️🔥❄️🐱🐶🐰🐼🐥🐸🍓🍒🍎🍑🍉🍬"))
            {
                var button = Click(Glyph(icon,31),delegate { box.Text = icon; popup.IsOpen = false; });
                button.Padding = new Thickness(2);
                button.Margin = new Thickness(2);
                Tile(button,box.Text == icon);
                grid.Children.Add(button);
            }
            popup.IsOpen = true;
        },true);
    }

    Window Sheet(string title,StackPanel panel)
    {
        panel.Margin = new Thickness(18);
        return new Window { Owner = this, Title = title, Background = Base, Resources = Resources,
            Content = panel, SizeToContent = SizeToContent.WidthAndHeight, ResizeMode = ResizeMode.NoResize,
            WindowStartupLocation = WindowStartupLocation.CenterOwner, ShowInTaskbar = false };
    }

    void Policy()
    {
        var panel = new StackPanel { Width = 330 };
        var sheet = Sheet("Automatic effects",panel);
        var enabled = Agents.Allowed(value).ToList();
        var grid = new UniformGrid { Columns = 2 };
        for (int index = 0; index < Agents.Events.Length; index++)
        {
            string name = Agents.Events[index];
            var check = new CheckBox { Content = Agents.Titles[index], IsChecked = enabled.Contains(name),
                IsEnabled = value.mode == "custom", Margin = new Thickness(4,6,4,6) };
            check.Click += delegate {
                if (check.IsChecked == true) enabled.Add(name); else enabled.Remove(name);
                value.events = String.Join(",",enabled); Change();
            };
            grid.Children.Add(check);
        }
        panel.Children.Add(grid);
        var seconds = new[]{0,30,60,120,300,600,1800,3600,value.cooldown}.Distinct().OrderBy(item => item).ToList();
        var menu = new ComboBox { Width = 120, ItemsSource = seconds.Select(item => item == 0 ? "None" :
            item % 60 == 0 ? item/60 + " min" : item + " sec"), SelectedIndex = seconds.IndexOf(value.cooldown) };
        menu.SelectionChanged += delegate { value.cooldown = seconds[menu.SelectedIndex]; Change(); };
        Add(panel,Row(Label("Cooldown"),menu));
        Add(panel,Row(Label("Manual playback is always available."),Click("Done",sheet.Close)));
        sheet.ShowDialog();
    }

    void Install()
    {
        var panel = new StackPanel { Width = 454 };
        var sheet = Sheet("Local agents",panel);
        var grid = new UniformGrid { Columns = 2 };
        var choices = new Dictionary<Installer.Client,CheckBox>();
        var install = Click("Install (0)",delegate {
            var messages = new List<string>();
            foreach (var entry in choices.Where(pair => pair.Value.IsChecked == true))
            {
                try { Installer.Install(entry.Key); messages.Add(entry.Key.Name + ": installed"); }
                catch (Exception error) { messages.Add(entry.Key.Name + ": " + error.Message); }
            }
            if (messages.Count > 0) MessageBox.Show(sheet,String.Join(Environment.NewLine,messages),Title);
        });
        Action refresh = delegate {
            int count = choices.Values.Count(item => item.IsChecked == true);
            install.Content = "Install (" + count + ")";
            install.IsEnabled = count > 0;
        };
        Action<int> select = mode => {
            foreach (var entry in choices) entry.Value.IsChecked = mode == 2 || mode == 1 && System.IO.Directory.Exists(entry.Key.Root);
            refresh();
        };
        Add(panel,Row(Label("Local agents"),Line(Click("Select detected",() => select(1),true),
            Click("All",() => select(2),true),Click("None",() => select(0),true))),0);
        foreach (var client in Installer.Clients)
        {
            var check = new CheckBox { Content = client.Name, ToolTip = client.Root + (client.Rule == null ? " · Skill only" : " · " + client.Rule),
                Margin = new Thickness(2,6,2,6) };
            choices.Add(client,check);
            check.Click += delegate { refresh(); };
            grid.Children.Add(check);
        }
        Add(panel,grid);
        var allow = new CheckBox { Content = "Allow instant effects from other agents", IsChecked = value.localAgents };
        allow.Click += delegate { value.localAgents = allow.IsChecked == true; Save(); };
        Add(panel,allow);
        var note = Label("Installs skills and supported global rules. Hover for paths. Codex waits for the active chat. Other agents may play effects in the background. Restart selected clients after installation.");
        note.TextWrapping = TextWrapping.Wrap;
        note.Foreground = Gray;
        Add(panel,note);
        Add(panel,Row(Click("Done",sheet.Close),install));
        refresh();
        sheet.ShowDialog();
    }
}
