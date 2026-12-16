using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

static class Glyphs
{
    public static readonly string[] Icons = { "🎉", "⭐️", "❤️", "🌸", "🎈", "✨" };
    static readonly Dictionary<string,BitmapSource> Cache = new Dictionary<string,BitmapSource>();
    const int Side = 128;
    [StructLayout(LayoutKind.Sequential)] struct Dib
    {
        public int Size, Width, Height;
        public ushort Planes, Bits;
        public int Compression, Bytes, Horizontal, Vertical, Colors, Important;
    }
    [StructLayout(LayoutKind.Sequential)] struct Target
    {
        public int Kind, Format, Alpha;
        public float DpiX, DpiY;
        public int Usage, Level;
    }
    [StructLayout(LayoutKind.Sequential)] struct Box { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] struct Area { public float Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] struct Ink { public float Red, Green, Blue, Alpha; }

    [DllImport("d2d1.dll")] static extern int D2D1CreateFactory(int type,ref Guid iid,IntPtr options,out IntPtr factory);
    [DllImport("dwrite.dll")] static extern int DWriteCreateFactory(int type,ref Guid iid,out IntPtr factory);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr source);
    [DllImport("gdi32.dll")] static extern IntPtr CreateDIBSection(IntPtr dc,ref Dib info,int usage,out IntPtr bits,IntPtr section,int offset);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc,IntPtr bitmap);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr bitmap);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);

    delegate int CreateTarget(IntPtr factory,ref Target properties,out IntPtr target);
    delegate int CreateFormat(IntPtr factory,[MarshalAs(UnmanagedType.LPWStr)] string name,IntPtr fonts,
        int weight,int style,int stretch,float size,[MarshalAs(UnmanagedType.LPWStr)] string locale,out IntPtr format);
    delegate int Align(IntPtr format,int mode);
    delegate int Bind(IntPtr target,IntPtr dc,ref Box bounds);
    delegate int Solid(IntPtr target,ref Ink color,IntPtr properties,out IntPtr brush);
    delegate void Begin(IntPtr target);
    delegate void Clear(IntPtr target,IntPtr color);
    delegate void Draw(IntPtr target,[MarshalAs(UnmanagedType.LPWStr)] string text,int length,
        IntPtr format,ref Area bounds,IntPtr brush,int options,int measuring);
    delegate int End(IntPtr target,IntPtr tag1,IntPtr tag2);

    static T Method<T>(IntPtr instance,int slot) where T : class
    {
        var address = Marshal.ReadIntPtr(Marshal.ReadIntPtr(instance),slot * IntPtr.Size);
        return (T)(object)Marshal.GetDelegateForFunctionPointer(address,typeof(T));
    }

    static void Check(int status) { Marshal.ThrowExceptionForHR(status); }

    public static BitmapSource Image(string text,Color color)
    {
        string key = color.ToString() + text;
        BitmapSource image;
        if (Cache.TryGetValue(key,out image)) return image;
        var factoryId = new Guid("06152247-6f50-465a-9245-118bfd3b6007");
        var writeId = new Guid("b859ee5a-d838-4b5b-a2e8-1adc7d93db48");
        IntPtr factory = IntPtr.Zero, write = IntPtr.Zero, target = IntPtr.Zero, format = IntPtr.Zero, brush = IntPtr.Zero;
        IntPtr dc = CreateCompatibleDC(IntPtr.Zero), bits;
        var dib = new Dib { Size = 40, Width = Side, Height = -Side, Planes = 1, Bits = 32 };
        var bitmap = CreateDIBSection(dc,ref dib,0,out bits,IntPtr.Zero,0);
        var old = SelectObject(dc,bitmap);
        try
        {
            if (bits == IntPtr.Zero) throw new InvalidOperationException("Cannot allocate glyph bitmap.");
            Check(D2D1CreateFactory(0,ref factoryId,IntPtr.Zero,out factory));
            Check(DWriteCreateFactory(0,ref writeId,out write));
            var properties = new Target { Format = 87, Alpha = 1, DpiX = 96, DpiY = 96 };
            Check(Method<CreateTarget>(factory,16)(factory,ref properties,out target));
            var box = new Box { Right = Side, Bottom = Side };
            Check(Method<Bind>(target,57)(target,dc,ref box));
            Check(Method<CreateFormat>(write,15)(write,"Segoe UI Emoji",IntPtr.Zero,400,0,5,88,"en-US",out format));
            Check(Method<Align>(format,3)(format,2));
            Check(Method<Align>(format,4)(format,2));
            var ink = new Ink { Red = color.R/255f, Green = color.G/255f, Blue = color.B/255f, Alpha = 1 };
            Check(Method<Solid>(target,8)(target,ref ink,IntPtr.Zero,out brush));
            var area = new Area { Right = Side, Bottom = Side };
            Method<Begin>(target,48)(target);
            Method<Clear>(target,47)(target,IntPtr.Zero);
            Method<Draw>(target,27)(target,text,text.Length,format,ref area,brush,4,0);
            Check(Method<End>(target,49)(target,IntPtr.Zero,IntPtr.Zero));
            image = BitmapSource.Create(Side,Side,96,96,PixelFormats.Pbgra32,null,bits,Side*Side*4,Side*4);
            image.Freeze();
            if (Cache.Count >= 384) Cache.Clear();
            Cache[key] = image;
            return image;
        }
        finally
        {
            foreach (var pointer in new[]{brush,format,target,write,factory})
                if (pointer != IntPtr.Zero) Marshal.Release(pointer);
            SelectObject(dc,old);
            DeleteObject(bitmap);
            DeleteDC(dc);
        }
    }
}
