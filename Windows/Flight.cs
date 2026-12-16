using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;

static class Core
{
    const string Library = "ConfettiCore.dll";

    [StructLayout(LayoutKind.Sequential)]
    internal struct Bounds
    {
        internal double Left, Low, Right, High;

        internal Bounds(Rect rect)
        {
            Left = rect.Left;
            Low = rect.Top;
            Right = rect.Right;
            High = rect.Bottom;
        }
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct Timing
    {
        internal double Delay, Duration;
        internal int Landed, Release, Docked;
    }

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int dc_flight(double width, double height, Bounds dock, Bounds[] windows,
        int windowCount, [In,Out] double[] piles, int binCount, int origin, int index, double radius,
        double seconds, double wind, int paper, uint seed, [Out] Point[] points,
        [Out] double[] angles, [Out] double[] flips, out Timing timing);

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int dc_sweep(Point cursor, Point next, Point old, Point current,
        double hoverWidth, [Out] Point[] points, out double rotation);

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int dc_events(int mode, int custom);

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int dc_remaining(int cooldown, double elapsed);

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int dc_valid_options(double count, double size, double seconds, int saved);

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int dc_option(string name);
}

sealed class Stage
{
    public readonly List<Rect> Windows = new List<Rect>();
    public Rect Dock = Rect.Empty;
    public double Width, Height;
    public Core.Bounds[] Edges;
    public double[] Piles;

    public void Prepare()
    {
        if (Edges != null) return;
        Edges = Windows.Select(rect => new Core.Bounds(rect)).ToArray();
        Piles = new double[(int)(Width/12)+1];
    }
}

sealed class Flight
{
    public readonly Point[] Points = new Point[91];
    public readonly double[] Angle = new double[46], Flip = new double[46];
    public readonly double Delay, Duration;
    public readonly int Landed, Docked;
    static readonly Random Generator = new Random();
    public static double Range(double low,double high) { return low + Generator.NextDouble() * (high - low); }
    public static double Unit(double value) { return Math.Min(1,Math.Max(0,value)); }

    public Flight(Stage stage,int origin,int index,double radius,double seconds,double wind,bool paper)
    {
        stage.Prepare();
        Core.Timing timing;
        var dock = stage.Dock.IsEmpty ? new Core.Bounds() : new Core.Bounds(stage.Dock);
        if (Core.dc_flight(stage.Width,stage.Height,dock,stage.Edges,stage.Edges.Length,
            stage.Piles,stage.Piles.Length,origin,index,radius,seconds,wind,paper ? 1 : 0,
            (uint)Generator.Next(),Points,Angle,Flip,out timing) == 0)
            throw new ArgumentException("Invalid flight parameters.");
        Delay = timing.Delay;
        Duration = timing.Duration;
        Landed = timing.Landed;
        Docked = timing.Docked;
        for (int step = 0; step < Angle.Length; step++) Angle[step] *= -180/Math.PI;
    }

    public Point Position(double time)
    {
        double frame = Unit((time-Delay)/Duration)*90;
        int index = Math.Min(89,(int)frame);
        return Points[index]+(Points[index+1]-Points[index])*(frame-index);
    }
}
