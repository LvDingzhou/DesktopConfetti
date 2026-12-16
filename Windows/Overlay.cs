using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Linq;
using System.Windows.Threading;
using System.Windows.Media.Imaging;
using Forms = System.Windows.Forms;

class Overlay : Window
{
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr handle, int index);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr handle, int index, int value);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr handle, IntPtr after, int left, int top, int width, int height, uint flags);
    [DllImport("user32.dll")] static extern bool EnumWindows(Visitor visit, IntPtr data);
    delegate bool Visitor(IntPtr handle, IntPtr data);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr handle);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr handle);
    [StructLayout(LayoutKind.Sequential)] struct Bounds { public int Left, Top, Right, Bottom; }
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr handle, int attribute, out Bounds bounds, int size);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr handle, int attribute, out int value, int size);

    sealed class Particle
    {
        public IntPtr Position, Picture, Rotation, Scale, Opacity, Trail;
        public Flight Path;
        public double Width, Factor;
        public BitmapSource Hover;
    }

    static readonly Color[] Palette = { Color.FromRgb(255,45,85), Color.FromRgb(255,204,0),
        Color.FromRgb(90,200,250), Color.FromRgb(255,149,0), Color.FromRgb(175,82,222),
        Color.FromRgb(0,122,255), Color.FromRgb(52,199,89) };
    static readonly Dictionary<string,BitmapSource> Shapes = new Dictionary<string,BitmapSource>();
    readonly List<Particle> tracks = new List<Particle>();
    readonly Stopwatch clock = new Stopwatch();
    readonly DispatcherTimer breeze = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.0/30) };
    readonly Forms.Screen screen;
    readonly Stage stage = new Stage();
    Composition scene;
    double scale,deadline,last;
    Point cursor;
    readonly Point[] sweep = new Point[25];
    bool targets;

    public Overlay(Forms.Screen monitor)
    {
        screen = monitor;
        WindowStyle = WindowStyle.None;
        ResizeMode = ResizeMode.NoResize;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        ShowInTaskbar = ShowActivated = Focusable = false;
        Topmost = true;
        Width = Height = 1;
        SourceInitialized += delegate {
            var handle = new WindowInteropHelper(this).Handle;
            SetWindowLong(handle,-20,GetWindowLong(handle,-20) | 0x080000A0);
            var area = screen.Bounds;
            SetWindowPos(handle,new IntPtr(-1),area.X,area.Y,area.Width,area.Height,16);
            scale = PresentationSource.FromVisual(this).CompositionTarget.TransformToDevice.M11;
            Snapshot();
            scene = new Composition(handle);
        };
        breeze.Tick += Sweep;
        Closed += delegate {
            breeze.Stop();
            if (scene != null) scene.Dispose();
        };
    }

    void Snapshot()
    {
        var area = screen.Bounds;
        var work = screen.WorkingArea;
        stage.Width = area.Width/scale;
        stage.Height = area.Height/scale;
        if (area.Bottom-work.Bottom > 10) stage.Dock = new Rect(0,0,stage.Width,(area.Bottom-work.Bottom)/scale);
        else if (work.Left-area.Left > 10) stage.Dock = new Rect(0,0,(work.Left-area.Left)/scale,stage.Height);
        else if (area.Right-work.Right > 10) stage.Dock = new Rect((work.Right-area.Left)/scale,0,(area.Right-work.Right)/scale,stage.Height);
        var desktop = new Rect(0,0,stage.Width,stage.Height);
        EnumWindows(delegate(IntPtr window,IntPtr unused) {
            Bounds bounds;
            int hidden;
            if (IsWindowVisible(window) && !IsIconic(window) && (GetWindowLong(window,-20)&0x80) == 0
                && DwmGetWindowAttribute(window,14,out hidden,4) == 0 && hidden == 0
                && DwmGetWindowAttribute(window,9,out bounds,16) == 0
                && bounds.Right-bounds.Left >= 120*scale && bounds.Bottom-bounds.Top >= 70*scale)
            {
                var edge = new Rect((bounds.Left-area.Left)/scale,(area.Bottom-bounds.Bottom)/scale,
                    (bounds.Right-bounds.Left)/scale,(bounds.Bottom-bounds.Top)/scale);
                if (edge.IntersectsWith(desktop)) stage.Windows.Add(edge);
            }
            return true;
        },IntPtr.Zero);
    }

    static BitmapSource Shape(string kind,Color color)
    {
        string key = kind+color;
        BitmapSource bitmap;
        if (Shapes.TryGetValue(key,out bitmap)) return bitmap;
        int width = kind == "glow" ? 512 : kind == "tail" ? 256 : 48;
        int height = kind == "tail" ? 12 : kind == "strip" ? 89 : width;
        var image = new DrawingVisual();
        using (var canvas = image.RenderOpen())
        {
            var bounds = new Rect(0,0,width,height);
            if (kind == "glow")
            {
                var glow = new RadialGradientBrush();
                glow.GradientStops.Add(new GradientStop(Colors.White,0));
                glow.GradientStops.Add(new GradientStop(Color.FromArgb(140,255,204,0),.5));
                glow.GradientStops.Add(new GradientStop(Color.FromArgb(0,255,149,0),1));
                canvas.DrawRectangle(glow,null,bounds);
            }
            else if (kind == "tail")
            {
                var tail = new LinearGradientBrush { StartPoint = new Point(0,.5), EndPoint = new Point(1,.5) };
                color.A = 209; tail.GradientStops.Add(new GradientStop(color,0));
                color.A = 71; tail.GradientStops.Add(new GradientStop(color,.26));
                color.A = 0; tail.GradientStops.Add(new GradientStop(color,1));
                canvas.DrawRectangle(tail,null,bounds);
            }
            else
            {
                double radius = kind == "dot" ? 24 : 6;
                canvas.DrawRoundedRectangle(new SolidColorBrush(color),null,bounds,radius,radius);
            }
        }
        var texture = new RenderTargetBitmap(width,height,96,96,PixelFormats.Pbgra32);
        texture.Render(image);
        texture.Freeze();
        return Shapes[key] = texture;
    }

    void Move(IntPtr layer,Point[] points,double delay,double duration)
    {
        scene.Curve(layer,3,delay,duration,points.Select(point => point.X*scale).ToArray());
        scene.Curve(layer,5,delay,duration,points.Select(point => (stage.Height-point.Y)*scale).ToArray());
    }

    IntPtr Picture(IntPtr parent,BitmapSource image,bool center)
    {
        var picture = scene.Visual(parent);
        scene.Content(picture,image);
        if (center) Composition.Number(picture,4,-image.PixelWidth*.5);
        Composition.Number(picture,6,-image.PixelHeight*.5);
        return picture;
    }

    void Glow(double seconds)
    {
        var glow = scene.Visual(scene.Root);
        Composition.Number(glow,4,stage.Width*.5*scale);
        Composition.Number(glow,6,stage.Height*.47*scale);
        var holder = scene.Visual(glow);
        IntPtr resize,rotation;
        scene.Transform(holder,out resize,out rotation);
        var image = Shape("glow",Colors.White);
        Picture(holder,image,true);
        double diameter = Math.Min(stage.Width,stage.Height)*.46*scale/image.PixelWidth;
        double duration = Math.Min(.42,seconds*.3);
        var sizes = Enumerable.Range(0,25).Select(index => diameter*(1-.92*Math.Pow(1-index/24.0,1.7))).ToArray();
        scene.Curve(resize,3,0,duration,sizes);
        scene.Curve(resize,5,0,duration,sizes);
        scene.Curve(scene.Opacity(glow),3,0,duration,new[]{0,.88,0},new[]{0,.17,1});
    }

    void Trail(Particle particle,double size,Color color)
    {
        var path = particle.Path;
        var direction = path.Points[0]-path.Points[1];
        particle.Trail = scene.Visual(particle.Position);
        IntPtr resize,rotation;
        scene.Transform(particle.Trail,out resize,out rotation);
        var tail = Shape("tail",color);
        Picture(particle.Trail,tail,false);
        Composition.Number(resize,4,Math.Min(stage.Height*.19,size*Flight.Range(9,21))*scale/tail.PixelWidth);
        Composition.Number(resize,6,Math.Min(5,size*.36)*scale/tail.PixelHeight);
        Composition.Number(rotation,4,-Math.Atan2(direction.Y,direction.X)*180/Math.PI);
        int stop = Math.Min(path.Landed,path.Docked);
        if (stop <= 90) scene.Curve(scene.Opacity(particle.Trail),3,path.Delay+path.Duration*stop/90,.08,new[]{1.0,0});
    }

    static Color Hue(double hue)
    {
        Func<double,byte> channel = shift => {
            double sector = (shift+hue*6)%6;
            return (byte)Math.Round(255*.96*(1-.82*Flight.Unit(Math.Min(sector,4-sector))));
        };
        return Color.FromRgb(channel(5),channel(3),channel(1));
    }

    public void Burst(Settings options)
    {
        var watch = Stopwatch.StartNew();
        Show();
        int origin = Array.IndexOf(Settings.Origins,options.origin);
        bool paper = options.type == "confetti";
        var pairs = new List<KeyValuePair<string,string>>();
        bool mix = options.type == "custom" && options.pairs.Count > 0;
        if (mix) pairs.AddRange(options.pairs);
        else if (options.type == "custom")
        {
            foreach (string glyph in Settings.Characters(options.emoji))
                if (!String.IsNullOrWhiteSpace(glyph)) pairs.Add(new KeyValuePair<string,string>(glyph,options.hit));
        }
        else if (!paper) pairs.Add(new KeyValuePair<string,string>(Glyphs.Icons[Array.IndexOf(Settings.Types,options.type)],null));
        double wind = Flight.Range(0,6.28), hue = Flight.Range(0,1);
        var ink = ((SolidColorBrush)options.Ink()).Color;
        if (origin == 5) Glow(options.duration);
        for (int index = 0; index < options.count; index++)
        {
            double size = Flight.Range(5,11)*options.size;
            Color color = Palette[index%Palette.Length];
            BitmapSource image,hover = null;
            if (paper) image = Shape(index%8 == 0 || origin == 4 ? "dot" : "strip",color);
            else
            {
                int slot = index%pairs.Count;
                if (mix && slot == 0) pairs = pairs.OrderBy(entry => Flight.Range(0,1)).ToList();
                var pair = pairs[slot];
                bool randomText = options.type == "custom" && options.color == "random" &&
                    !pair.Key.Any(symbol => Char.IsSurrogate(symbol) || symbol == 0xfe0f || symbol == 0x20e3 || symbol >= 0x2300 && symbol < 0x2c00);
                image = Glyphs.Image(pair.Key,randomText ? Hue((hue+index*.61803398875)%1) : ink);
                if (!String.IsNullOrEmpty(pair.Value)) hover = Glyphs.Image(pair.Value,ink);
            }
            var path = new Flight(stage,origin,index,size*(paper ? .6 : 1.45),options.duration,wind,paper);
            var item = new Particle { Position = scene.Visual(scene.Root), Path = path, Width = paper ? size : size*4, Hover = hover };
            item.Opacity = scene.Opacity(item.Position);
            if (origin == 4) Trail(item,size,color);
            var holder = scene.Visual(item.Position);
            scene.Transform(holder,out item.Scale,out item.Rotation);
            item.Picture = Picture(holder,image,true);
            item.Factor = item.Width*scale/image.PixelWidth;
            Composition.Number(item.Scale,6,item.Factor);
            if (paper && origin != 4)
                scene.Curve(item.Scale,3,path.Delay,path.Duration,path.Flip.Select(flip => item.Factor*flip).ToArray());
            else Composition.Number(item.Scale,4,item.Factor);
            if (origin != 4) scene.Curve(item.Rotation,3,path.Delay,path.Duration,path.Angle);
            Move(item.Position,path.Points,path.Delay,path.Duration);
            scene.Curve(item.Opacity,3,path.Delay,path.Duration,new[]{1.0,1,0},new[]{0,.88,1},true);
            tracks.Add(item);
            targets |= hover != null;
        }
        scene.Commit();
        if (Environment.GetEnvironmentVariable("CONFETTI_PROFILE") == "1")
            Console.WriteLine("DirectComposition hardware={0} particles={1} submit={2}ms",scene.Hardware,tracks.Count,watch.ElapsedMilliseconds);
        deadline = options.duration+.1;
        cursor = CursorPoint();
        clock.Start();
        breeze.Start();
    }

    Point CursorPoint()
    {
        var point = Forms.Cursor.Position;
        return new Point((point.X-screen.Bounds.Left)/scale,(screen.Bounds.Bottom-point.Y)/scale);
    }

    void Sweep(object sender,EventArgs args)
    {
        double now = clock.Elapsed.TotalSeconds;
        if (now >= deadline) { Close(); return; }
        Point current = CursorPoint();
        Vector motion = current-cursor;
        if (!targets && motion.LengthSquared <= 4) return;
        bool changed = false;
        for (int index = tracks.Count-1; index >= 0; index--)
        {
            var item = tracks[index];
            var path = item.Path;
            double remaining = path.Delay+path.Duration-now;
            if (remaining <= 0) { tracks.RemoveAt(index); continue; }
            if (now < path.Delay) continue;
            Point position = path.Position(now);
            double duration,rotation;
            Point old = path.Position(Math.Max(last,now-.1));
            int response = Core.dc_sweep(cursor,current,old,position,item.Hover == null ? 0 : item.Width,sweep,out rotation);
            if (response == 0) continue;
            if (response == 1)
            {
                Point contact = sweep[0];
                Composition.Number(item.Position,4,contact.X*scale);
                Composition.Number(item.Position,6,(stage.Height-contact.Y)*scale);
                Composition.Number(item.Rotation,4,0);
                scene.Content(item.Picture,item.Hover);
                duration = .52;
                var pop = new[]{.85,1.95,1.45,1.6}.Select(factor => factor*item.Factor).ToArray();
                foreach (int axis in new[]{3,5}) scene.Curve(item.Scale,axis,0,duration,pop,new[]{0,.2,.43,1});
            }
            else
            {
                duration = Math.Min(.85,remaining);
                Move(item.Position,sweep,0,duration);
                double angle = path.Angle[(int)(45*(now-path.Delay)/path.Duration)];
                Composition.Number(item.Scale,4,item.Factor);
                scene.Curve(item.Rotation,3,0,duration,new[]{angle,-rotation*180/Math.PI});
            }
            if (item.Trail != IntPtr.Zero) Composition.Number(scene.Opacity(item.Trail),4,0);
            scene.Curve(item.Opacity,3,0,duration,new[]{1.0,1,0},new[]{0,.55,1});
            tracks.RemoveAt(index);
            changed = true;
        }
        if (changed) scene.Commit();
        cursor = current;
        last = now;
    }
}
