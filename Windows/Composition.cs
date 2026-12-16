using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows.Media.Imaging;

sealed class Composition : IDisposable
{
    [DllImport("d3d11.dll")] static extern int D3D11CreateDevice(IntPtr adapter,int driver,IntPtr software,int flags,
        IntPtr levels,int count,int sdk,out IntPtr device,out int level,out IntPtr context);
    [DllImport("dcomp.dll")] static extern int DCompositionCreateDevice(IntPtr dxgi,ref Guid iid,out IntPtr device);
    [StructLayout(LayoutKind.Sequential)] struct Origin { public int Left,Top; }
    [StructLayout(LayoutKind.Sequential)] struct Bounds { public int Left,Top,Front,Right,Bottom,Back; }
    delegate int Create(IntPtr device,out IntPtr value);
    delegate int Target(IntPtr device,IntPtr window,int top,out IntPtr target);
    delegate int Surface(IntPtr device,int width,int height,int format,int alpha,out IntPtr surface);
    delegate int Begin(IntPtr surface,IntPtr rect,ref Guid iid,out IntPtr texture,out Origin offset);
    delegate void Update(IntPtr context,IntPtr texture,int subresource,ref Bounds region,byte[] data,int pitch,int depth);
    delegate int Call(IntPtr target);
    delegate int Set(IntPtr target,IntPtr value);
    delegate int Scalar(IntPtr target,float number);
    delegate int Group(IntPtr device,IntPtr[] transforms,int count,out IntPtr group);
    delegate int Attach(IntPtr parent,IntPtr child,int above,IntPtr sibling);
    delegate int Cubic(IntPtr animation,double time,float value,float slope,float quadratic,float cubic);
    delegate int End(IntPtr animation,double time,float value);

    readonly List<IntPtr> owned = new List<IntPtr>();
    readonly Dictionary<BitmapSource,IntPtr> images = new Dictionary<BitmapSource,IntPtr>();
    IntPtr device,context;
    public readonly IntPtr Root;
    public readonly bool Hardware;

    static class Functions<T>
    {
        public static readonly Dictionary<IntPtr,T> Methods = new Dictionary<IntPtr,T>();
    }

    static T Method<T>(IntPtr instance,int slot) where T : class
    {
        var address = Marshal.ReadIntPtr(Marshal.ReadIntPtr(instance),slot * IntPtr.Size);
        T method;
        if (!Functions<T>.Methods.TryGetValue(address,out method))
            Functions<T>.Methods[address] = method = (T)(object)Marshal.GetDelegateForFunctionPointer(address,typeof(T));
        return method;
    }
    static void Check(int code) { Marshal.ThrowExceptionForHR(code); }

    public Composition(IntPtr window)
    {
        try
        {
            IntPtr graphics,dxgi,target;
            int level;
            Hardware = D3D11CreateDevice(IntPtr.Zero,1,IntPtr.Zero,32,IntPtr.Zero,0,7,out graphics,out level,out context) >= 0;
            if (!Hardware) Check(D3D11CreateDevice(IntPtr.Zero,5,IntPtr.Zero,32,IntPtr.Zero,0,7,out graphics,out level,out context));
            owned.Add(graphics);
            owned.Add(context);
            var dxgiId = new Guid("54ec77fa-1377-44e6-8c32-88fd5f44c84c");
            Check(Marshal.QueryInterface(graphics,ref dxgiId,out dxgi));
            owned.Add(dxgi);
            var id = new Guid("c37ea93a-e7aa-450d-b16f-9746cb0407f3");
            Check(DCompositionCreateDevice(dxgi,ref id,out device));
            owned.Add(device);
            Check(Method<Target>(device,6)(device,window,1,out target));
            owned.Add(target);
            Root = Make(7);
            Assign(target,3,Root);
        }
        catch { Dispose(); throw; }
    }

    IntPtr Make(int slot)
    {
        IntPtr result;
        Check(Method<Create>(device,slot)(device,out result));
        owned.Add(result);
        return result;
    }

    IntPtr Upload(BitmapSource image)
    {
        IntPtr surface;
        if (images.TryGetValue(image,out surface)) return surface;
        int width = image.PixelWidth, height = image.PixelHeight;
        var pixels = new byte[width*height*4];
        image.CopyPixels(pixels,width*4,0);
        Check(Method<Surface>(device,8)(device,width,height,87,1,out surface));
        owned.Add(surface);
        var surfaceId = new Guid("cafcb56c-6ac3-4889-bf47-9e23bbd260ec");
        var textureId = new Guid("6f15aaf2-d208-4e89-9ab4-489535d34f9c");
        IntPtr buffer,texture;
        Origin offset;
        Check(Method<Begin>(surface,3)(surface,IntPtr.Zero,ref surfaceId,out buffer,out offset));
        try
        {
            Check(Marshal.QueryInterface(buffer,ref textureId,out texture));
            try
            {
                var box = new Bounds { Left = offset.Left, Top = offset.Top, Right = offset.Left+width, Bottom = offset.Top+height, Back = 1 };
                Method<Update>(context,48)(context,texture,0,ref box,pixels,width*4,0);
            }
            finally { Marshal.Release(texture); }
        }
        finally { Marshal.Release(buffer); Check(Method<Call>(surface,4)(surface)); }
        images.Add(image,surface);
        return surface;
    }

    public void Commit() { Check(Method<Call>(device,3)(device)); }
    public void Dispose()
    {
        for (int index = owned.Count-1; index >= 0; index--) Marshal.Release(owned[index]);
        owned.Clear();
        images.Clear();
    }

    static void Assign(IntPtr target,int slot,IntPtr value)
    {
        Check(Method<Set>(target,slot)(target,value));
    }

    public static void Number(IntPtr target,int slot,double value)
    {
        Check(Method<Scalar>(target,slot)(target,(float)value));
    }

    public IntPtr Visual(IntPtr parent)
    {
        var layer = Make(7);
        Check(Method<Attach>(parent,16)(parent,layer,1,IntPtr.Zero));
        return layer;
    }

    public void Content(IntPtr layer,BitmapSource image)
    {
        Assign(layer,15,Upload(image));
    }

    public IntPtr Opacity(IntPtr layer)
    {
        var effect = Make(23);
        Assign(layer,10,effect);
        return effect;
    }

    public void Transform(IntPtr layer,out IntPtr scale,out IntPtr rotation)
    {
        scale = Make(13);
        rotation = Make(14);
        IntPtr group;
        Check(Method<Group>(device,17)(device,new[]{scale,rotation},2,out group));
        owned.Add(group);
        Assign(layer,7,group);
    }

    public void Curve(IntPtr target,int slot,double delay,double duration,double[] values,double[] times = null,bool hidden = false)
    {
        IntPtr animation;
        Check(Method<Create>(device,25)(device,out animation));
        try
        {
            var segment = Method<Cubic>(animation,5);
            if (delay > 0) Check(segment(animation,0,hidden ? 0 : (float)values[0],0,0,0));
            int last = values.Length-1;
            for (int index = 0; index < last; index++)
            {
                double start = times == null ? (double)index/last : times[index];
                double delta = times == null ? duration/last : duration*(times[index+1]-start);
                if (index > 0 && values[index] == values[index-1] && values[index] == values[index+1]) continue;
                Check(segment(animation,delay+duration*start,(float)values[index],(float)((values[index+1]-values[index])/delta),0,0));
            }
            Check(Method<End>(animation,8)(animation,delay+duration,(float)values[last]));
            Assign(target,slot,animation);
        }
        finally { Marshal.Release(animation); }
    }
}
