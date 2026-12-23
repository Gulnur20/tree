# Karlı Çam Ağacı - masaüstü süsü
# Başlatmak için "AgaciBaslat.vbs" dosyasına çift tıkla.

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$launcher = Join-Path $here 'AgaciBaslat.vbs'
$logFile = Join-Path $here 'hata.log'

try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
    $refs = @(
        [System.Windows.Window].Assembly.Location,
        [System.Windows.Media.Brush].Assembly.Location,
        [System.Windows.DependencyObject].Assembly.Location,
        [System.Xaml.XamlReader].Assembly.Location
    )

$code = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace KarliCam {

public class Flake {
    public Ellipse E;
    public bool Front, Landed;
    public double BaseX, Y, Speed, Phase, Amp, Freq, StopY, Size, BaseOpacity;
}

public class TreeWindow : Window {
    const double W = 190, H = 250, CX = 95;
    const double TopY = 14, BaseY = 194, TrunkBottom = 220;
    const double GroundY = 224, GroundRX = 86, GroundRY = 10;

    const double SCALE = 0.8;   // ağacın ekrandaki boyutu

    class Light { public Ellipse Halo, Core; public double Phase, Speed, Depth, Spark; public int Idx; }
    struct GP { public double X, Y, Depth; public bool IsLight; }
    List<Light> lights = new List<Light>();
    int lightMode = 0;          // 0 sıcak beyaz, 1 renkli, 2 kapalı
    MenuItem[] lightItems;
    static readonly Color[] MultiColors = {
        Color.FromRgb(255, 60, 50), Color.FromRgb(255, 175, 40), Color.FromRgb(60, 230, 110),
        Color.FromRgb(70, 150, 255), Color.FromRgb(240, 80, 220)
    };

    Canvas canvas;
    Random rnd = new Random();
    List<Flake> flakes = new List<Flake>();
    DispatcherTimer timer;
    Brush flakeBrush;
    double t, wind;
    string launcher, settingsFile;
    MenuItem topItem, startItem;

    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);

    public TreeWindow(string launcherPath) {
        launcher = launcherPath;
        string dataDir = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "KarliCamAgaci");
        try { Directory.CreateDirectory(dataDir); } catch {}
        settingsFile = System.IO.Path.Combine(dataDir, "ayarlar.txt");

        Title = "Karlı Çam Ağacı";
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        ShowInTaskbar = false;
        ResizeMode = ResizeMode.NoResize;
        Width = W * SCALE; Height = H * SCALE;
        WindowStartupLocation = WindowStartupLocation.Manual;

        canvas = new Canvas();
        canvas.Width = W; canvas.Height = H;
        canvas.LayoutTransform = new ScaleTransform(SCALE, SCALE);
        Content = canvas;

        RadialGradientBrush fb = new RadialGradientBrush();
        fb.GradientStops.Add(new GradientStop(Colors.White, 0));
        fb.GradientStops.Add(new GradientStop(Colors.White, 0.5));
        fb.GradientStops.Add(new GradientStop(Color.FromArgb(0, 255, 255, 255), 1));
        fb.Freeze();
        flakeBrush = fb;

        for (int i = 0; i < 35; i++) AddFlake(false);   // ağacın arkasındaki kar
        canvas.Children.Add(RenderTree());
        BuildLights();
        for (int i = 0; i < 45; i++) AddFlake(true);    // ağacın önündeki kar

        BuildMenu();
        LoadSettings();

        MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) {
            try { DragMove(); } catch {}
            SaveSettings();
        };
        SourceInitialized += delegate {
            IntPtr h = new WindowInteropHelper(this).Handle;
            SetWindowLong(h, -20, GetWindowLong(h, -20) | 0x80); // Alt+Tab'da görünmesin
        };
        Closing += delegate { SaveSettings(); };

        timer = new DispatcherTimer(DispatcherPriority.Render);
        timer.Interval = TimeSpan.FromMilliseconds(33);
        timer.Tick += Tick;
        timer.Start();
    }

    // ---------- Kar taneleri ----------
    void AddFlake(bool front) {
        Flake f = new Flake();
        f.Front = front;
        f.Size = front ? 1.6 + rnd.NextDouble() * 2.2 : 1.0 + rnd.NextDouble() * 1.3;
        f.BaseOpacity = front ? 0.85 + rnd.NextDouble() * 0.15 : 0.45 + rnd.NextDouble() * 0.3;
        Ellipse e = new Ellipse();
        e.Width = f.Size; e.Height = f.Size;
        e.Fill = flakeBrush;
        e.IsHitTestVisible = false;
        f.E = e;
        canvas.Children.Add(e);
        ResetFlake(f, true);
        flakes.Add(f);
    }

    void ResetFlake(Flake f, bool initial) {
        f.BaseX = rnd.NextDouble() * W;
        f.Y = initial ? rnd.NextDouble() * H : -6 - rnd.NextDouble() * 30;
        f.Speed = (f.Front ? 0.55 : 0.32) + rnd.NextDouble() * 0.45 + f.Size * 0.1;
        f.Amp = 3 + rnd.NextDouble() * 7;
        f.Freq = 0.5 + rnd.NextDouble() * 1.2;
        f.Phase = rnd.NextDouble() * Math.PI * 2;
        f.Landed = false;
        f.E.Opacity = f.BaseOpacity;
        double dx = (f.BaseX - CX) / GroundRX;
        if (Math.Abs(dx) < 0.92)
            f.StopY = GroundY - GroundRY * Math.Sqrt(1 - dx * dx) + 1 + rnd.NextDouble() * GroundRY * 1.6 - f.Size;
        else
            f.StopY = H - f.Size;
    }

    void Tick(object s, EventArgs e) {
        t += 0.033;
        wind = Math.Sin(t * 0.15) * 0.22 + Math.Sin(t * 0.37) * 0.1;
        foreach (Flake f in flakes) {
            if (f.Landed) {
                f.E.Opacity -= 0.01;
                if (f.E.Opacity <= 0.02) ResetFlake(f, false);
                continue;
            }
            f.Y += f.Speed;
            f.BaseX += wind * (f.Front ? 1.0 : 0.6);
            if (f.BaseX < -12) f.BaseX += W + 24;
            else if (f.BaseX > W + 12) f.BaseX -= W + 24;
            Canvas.SetLeft(f.E, f.BaseX + f.Amp * Math.Sin(t * f.Freq + f.Phase));
            Canvas.SetTop(f.E, f.Y);
            if (f.Y >= f.StopY) f.Landed = true;
        }

        // LED'ler: her 12 saniyede bir efekt değişir, geçişler yumuşak
        if (lightMode == 2) return;
        double m = t / 12.0;
        int cur = (int)m % 3, nxt = (cur + 1) % 3;
        double fr = (m - Math.Floor(m)) * 12.0;
        double bl = fr < 10.5 ? 0 : (fr - 10.5) / 1.5;
        bl = bl * bl * (3 - 2 * bl);
        foreach (Light l in lights) {
            if (l.Spark > 0) l.Spark -= 0.05;
            if (rnd.NextDouble() < 0.004) l.Spark = 1;
            double b = Mode(cur, l) * (1 - bl) + Mode(nxt, l) * bl;
            l.Halo.Opacity = b * l.Depth;
            l.Core.Opacity = (0.45 + 0.55 * b) * l.Depth;
        }
    }

    double Mode(int m, Light l) {
        if (m == 0) return 0.72 + 0.28 * Math.Sin(t * l.Speed + l.Phase);              // yumuşak parıltı
        if (m == 1) { double w = 0.5 + 0.5 * Math.Sin(t * 2.6 - l.Idx * 0.42); return 0.2 + 0.8 * w * w; } // dalga
        return 0.45 + 0.55 * Math.Max(0, l.Spark);                                       // pırıltı
    }

    // ---------- LED dizisi ----------
    // Ağacın etrafında yukarıdan aşağı dönen sarmal; ışıklar eşit aralıklı
    static List<GP> Garland() {
        List<GP> res = new List<GP>();
        double turns = 5.25, y1 = TopY + 16, y2 = BaseY + 6;
        double acc = 0, spacing = 8.5, px = 0, py = 0, pz = 0;
        int N = 1500;
        for (int i = 0; i <= N; i++) {
            double u = (double)i / N;
            double y = y1 + (y2 - y1) * u;
            double fh = (y - TopY) / (BaseY - TopY);
            double r = (5 + 66 * Math.Pow(fh, 0.92)) * 0.78;
            double th = u * turns * 2 * Math.PI + 0.6;
            double x = r * Math.Sin(th), z = r * Math.Cos(th);
            if (i > 0) acc += Math.Sqrt((x - px) * (x - px) + (y - py) * (y - py) + (z - pz) * (z - pz));
            px = x; py = y; pz = z;
            GP g;
            g.X = CX + x; g.Y = y + 0.12 * z; g.Depth = Math.Cos(th); g.IsLight = false;
            if (acc >= spacing) { acc -= spacing; g.IsLight = true; }
            res.Add(g);
        }
        return res;
    }

    static Color WarmColor(int i) {
        return Color.FromRgb(255, (byte)(188 + (i * 37) % 28), (byte)(105 + (i * 53) % 40));
    }

    static Brush HaloBrush(Color c) {
        RadialGradientBrush b = new RadialGradientBrush();
        b.GradientStops.Add(new GradientStop(Color.FromArgb(190, c.R, c.G, c.B), 0));
        b.GradientStops.Add(new GradientStop(Color.FromArgb(70, c.R, c.G, c.B), 0.35));
        b.GradientStops.Add(new GradientStop(Color.FromArgb(0, c.R, c.G, c.B), 1));
        b.Freeze();
        return b;
    }

    static Brush CoreBrush(Color c) {
        RadialGradientBrush b = new RadialGradientBrush();
        b.GradientStops.Add(new GradientStop(Colors.White, 0));
        b.GradientStops.Add(new GradientStop(c, 0.7));
        b.GradientStops.Add(new GradientStop(Color.FromArgb(160, c.R, c.G, c.B), 1));
        b.Freeze();
        return b;
    }

    static Color LightColor(int mode, int idx) {
        return mode == 1 ? MultiColors[idx % MultiColors.Length] : WarmColor(idx);
    }

    void BuildLights() {
        int idx = 0;
        foreach (GP g in Garland()) {
            if (!g.IsLight) continue;
            idx++;
            if (g.Depth < 0.12) continue;   // ağacın arkasında kalanlar görünmez
            Light l = new Light();
            l.Idx = idx;
            l.Depth = 0.55 + 0.45 * g.Depth;
            l.Phase = rnd.NextDouble() * Math.PI * 2;
            l.Speed = 0.8 + rnd.NextDouble() * 1.6;
            l.Halo = new Ellipse(); l.Halo.Width = 13; l.Halo.Height = 13; l.Halo.IsHitTestVisible = false;
            l.Core = new Ellipse(); l.Core.Width = 3; l.Core.Height = 3; l.Core.IsHitTestVisible = false;
            Canvas.SetLeft(l.Halo, g.X - 6.5); Canvas.SetTop(l.Halo, g.Y - 6.5);
            Canvas.SetLeft(l.Core, g.X - 1.5); Canvas.SetTop(l.Core, g.Y - 1.5);
            canvas.Children.Add(l.Halo);
            canvas.Children.Add(l.Core);
            lights.Add(l);
        }
        ApplyLights();
    }

    void ApplyLights() {
        foreach (Light l in lights) {
            Color c = LightColor(lightMode, l.Idx);
            l.Halo.Fill = HaloBrush(c);
            l.Core.Fill = CoreBrush(c);
            Visibility v = lightMode == 2 ? Visibility.Hidden : Visibility.Visible;
            l.Halo.Visibility = v; l.Core.Visibility = v;
        }
        if (lightItems != null)
            for (int i = 0; i < lightItems.Length; i++) lightItems[i].IsChecked = (i == lightMode);
    }

    // ---------- Ağaç (bir kez çizilip resme dönüştürülür) ----------
    Image RenderTree() {
        DrawingVisual dv = new DrawingVisual();
        using (DrawingContext dc = dv.RenderOpen()) DrawTree(dc);
        const int S = 3; // keskin görünmesi için 3 kat çözünürlük
        RenderTargetBitmap bmp = new RenderTargetBitmap((int)(W * S), (int)(H * S), 96 * S, 96 * S, PixelFormats.Pbgra32);
        bmp.Render(dv);
        bmp.Freeze();
        Image img = new Image();
        img.Source = bmp; img.Width = W; img.Height = H;
        RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.HighQuality);
        return img;
    }

    Random tr;
    Pen[] needlePens;
    Pen twigPen;
    Brush snowBrush, snowShadow;

    static Brush Frozen(Brush b) { b.Freeze(); return b; }

    void DrawTree(DrawingContext dc) {
        tr = new Random(11);
        Color[] greens = {
            Color.FromRgb(10, 32, 22), Color.FromRgb(14, 42, 28), Color.FromRgb(18, 52, 34), Color.FromRgb(23, 62, 40),
            Color.FromRgb(29, 72, 46), Color.FromRgb(36, 84, 53), Color.FromRgb(45, 97, 61), Color.FromRgb(57, 112, 71)
        };
        needlePens = new Pen[greens.Length];
        for (int i = 0; i < greens.Length; i++) {
            Pen p = new Pen(new SolidColorBrush(greens[i]), 0.75);
            p.StartLineCap = PenLineCap.Round; p.EndLineCap = PenLineCap.Round;
            p.Freeze();
            needlePens[i] = p;
        }
        twigPen = new Pen(new SolidColorBrush(Color.FromRgb(48, 36, 24)), 0.7);
        twigPen.Freeze();

        RadialGradientBrush sb = new RadialGradientBrush();
        sb.GradientOrigin = new Point(0.4, 0.3);
        sb.GradientStops.Add(new GradientStop(Colors.White, 0));
        sb.GradientStops.Add(new GradientStop(Color.FromRgb(246, 249, 253), 0.6));
        sb.GradientStops.Add(new GradientStop(Color.FromRgb(214, 226, 240), 1));
        snowBrush = Frozen(sb);
        snowShadow = Frozen(new SolidColorBrush(Color.FromArgb(110, 120, 140, 170)));

        // Yerdeki kar ve ağacın gölgesi
        dc.DrawEllipse(Frozen(new LinearGradientBrush(Color.FromRgb(250, 252, 255), Color.FromRgb(196, 210, 230), 90)),
            null, new Point(CX, GroundY), GroundRX, GroundRY);
        RadialGradientBrush shade = new RadialGradientBrush(Color.FromArgb(90, 110, 130, 165), Color.FromArgb(0, 110, 130, 165));
        dc.DrawEllipse(Frozen(shade), null, new Point(CX, GroundY - 2), 46, 7);

        // Gövde
        StreamGeometry g = new StreamGeometry();
        using (StreamGeometryContext c = g.Open()) {
            c.BeginFigure(new Point(CX - 0.8, TopY + 8), true, true);
            c.LineTo(new Point(CX + 0.8, TopY + 8), true, false);
            c.LineTo(new Point(CX + 4.2, TrunkBottom), true, false);
            c.LineTo(new Point(CX - 4.2, TrunkBottom), true, false);
        }
        g.Freeze();
        dc.DrawGeometry(Frozen(new LinearGradientBrush(Color.FromRgb(104, 72, 46), Color.FromRgb(52, 34, 20), 0)), null, g);
        dc.DrawEllipse(snowBrush, null, new Point(CX, TrunkBottom), 11, 3.5);

        // Dal katları: alttan üste
        int levels = 34;
        for (int i = 0; i < levels; i++) {
            double y0 = BaseY - (BaseY - TopY - 4) * i / (levels - 1.0) + (tr.NextDouble() - 0.5) * 2.5;
            double fh = (y0 - TopY) / (BaseY - TopY);            // 0 tepe, 1 dip
            double maxHalf = (5 + 66 * Math.Pow(Math.Max(0, fh), 0.92)) * (0.84 + tr.NextDouble() * 0.26);

            // arka dallar (koyu), yan dallar, öndeki dallar (açık)
            Branch(dc, y0, -0.55, maxHalf * 0.55, -2, fh, false, 0.3);
            Branch(dc, y0,  0.05, maxHalf * 0.45, -2, fh, false, 0.3);
            Branch(dc, y0,  0.55, maxHalf * 0.55, -2, fh, false, 0.3);
            Branch(dc, y0, -0.78, maxHalf * 0.8, 0, fh, false, 0.6);
            Branch(dc, y0,  0.78, maxHalf * 0.8, 0, fh, false, 0.6);
            Branch(dc, y0, -(0.92 + tr.NextDouble() * 0.08), maxHalf * (0.88 + tr.NextDouble() * 0.14), 0, fh, false, 0.75);
            Branch(dc, y0,  (0.92 + tr.NextDouble() * 0.08), maxHalf * (0.88 + tr.NextDouble() * 0.14), 0, fh, false, 0.75);
            Branch(dc, y0, -0.3 - tr.NextDouble() * 0.1, maxHalf * 0.5, 1, fh, true, 0.85);
            Branch(dc, y0,  0.3 + tr.NextDouble() * 0.1, maxHalf * 0.5, 1, fh, true, 0.85);
        }

        // LED dizisinin ince kablosu (yalnızca ön yüz)
        List<GP> gp = Garland();
        Pen wire = new Pen(Frozen(new SolidColorBrush(Color.FromArgb(190, 20, 28, 20))), 0.55);
        wire.Freeze();
        for (int i = 1; i < gp.Count; i++)
            if (gp[i].Depth > 0.05 && gp[i - 1].Depth > 0.05)
                dc.DrawLine(wire, new Point(gp[i - 1].X, gp[i - 1].Y), new Point(gp[i].X, gp[i].Y));

        // Tepe filizi ve üstündeki kar
        for (int k = 0; k < 14; k++) {
            double y = TopY - 4 + k * 1.0;
            double a = Math.PI / 2 + (k % 2 == 0 ? 1 : -1) * (0.5 + tr.NextDouble() * 0.5);
            dc.DrawLine(needlePens[4 + tr.Next(3)], new Point(CX, y), new Point(CX + Math.Cos(a) * 3, y + Math.Sin(a) * 3));
        }
        dc.DrawEllipse(snowShadow, null, new Point(CX, TopY + 1.8), 3.2, 1.6);
        dc.DrawEllipse(snowBrush, null, new Point(CX, TopY + 1), 3, 1.6);
    }

    void Branch(DrawingContext dc, double y0, double dir, double len, int shadeBase, double fh, bool front, double snowProb) {
        double lx = dir * len;
        double drop = len * (0.2 + 0.1 * tr.NextDouble()) + (front ? len * 0.18 : 0);
        int steps = Math.Max(4, (int)(len / 2.0));
        Point prev = new Point(CX, y0);
        List<Point> pts = new List<Point>();

        for (int k = 1; k <= steps; k++) {
            double s = (double)k / steps;
            double x = CX + lx * s;
            double y = y0 + drop * (1.5 * s - 0.5 * s * s) + Math.Sin(s * 9 + y0) * 0.4;
            Point p = new Point(x, y);
            dc.DrawLine(twigPen, prev, p);
            prev = p;
            pts.Add(p);

            double tx = lx, ty = drop * (1.5 - s);
            double ta = Math.Atan2(ty, tx);
            double nl = (1.8 + 2.4 * fh) * (1 - 0.3 * s) * (0.8 + 0.4 * tr.NextDouble());
            int nn = 6;
            for (int n = 0; n < nn; n++) {
                double side = (n % 2 == 0) ? 1 : -1;
                double a = ta + side * (0.5 + tr.NextDouble() * 0.8);
                double ex = x + Math.Cos(a) * nl;
                double ey = y + Math.Sin(a) * nl + nl * 0.45;   // iğneler hafifçe aşağı sarkar
                int idx = 3 + shadeBase
                        + (dir < -0.2 ? 1 : (dir > 0.2 ? -1 : 0))   // ışık soldan
                        + (s > 0.65 ? 1 : 0)                        // uçlar daha açık
                        + (fh < 0.35 ? 1 : 0)
                        + tr.Next(-1, 2);
                if (idx < 0) idx = 0; if (idx > 7) idx = 7;
                dc.DrawLine(needlePens[idx], new Point(x, y), new Point(ex, ey));
            }
        }

        // Dalın üstüne birikmiş kar
        for (int k = 0; k < pts.Count; k++) {
            double s = (double)(k + 1) / pts.Count;
            if (s < 0.15 || tr.NextDouble() > snowProb) continue;
            double w = (1.6 + 2.8 * tr.NextDouble()) * (1 - 0.35 * s) * (0.55 + 0.6 * fh);
            if (w < 1.1) w = 1.1;
            double h = w * (0.38 + tr.NextDouble() * 0.15);
            Point p = pts[k];
            double cy = p.Y - 1.0;
            double ox = (tr.NextDouble() - 0.5) * w * 0.8;
            double w2 = w * (0.5 + tr.NextDouble() * 0.4);
            dc.DrawEllipse(snowShadow, null, new Point(p.X, cy + 0.7), w, h);
            dc.DrawEllipse(snowShadow, null, new Point(p.X + ox, cy - h * 0.3 + 0.7), w2, h * 0.9);
            dc.DrawEllipse(snowBrush, null, new Point(p.X, cy), w, h);
            dc.DrawEllipse(snowBrush, null, new Point(p.X + ox, cy - h * 0.3), w2, h * 0.9);
        }
    }

    // ---------- Menü ve ayarlar ----------
    string StartupLnk {
        get { return System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), "Karli Cam Agaci.lnk"); }
    }

    void BuildMenu() {
        ContextMenu m = new ContextMenu();
        topItem = new MenuItem();
        topItem.Header = "Her zaman üstte";
        topItem.IsCheckable = true;
        topItem.Click += delegate { Topmost = topItem.IsChecked; SaveSettings(); };

        startItem = new MenuItem();
        startItem.Header = "Bilgisayar açılınca başlat";
        startItem.IsCheckable = true;
        startItem.IsChecked = File.Exists(StartupLnk);
        startItem.Click += delegate { SetStartup(startItem.IsChecked); };

        MenuItem close = new MenuItem();
        close.Header = "Kapat";
        close.Click += delegate { Close(); };

        MenuItem lightMenu = new MenuItem();
        lightMenu.Header = "Işıklar";
        string[] names = { "Sıcak beyaz", "Renkli", "Kapalı" };
        lightItems = new MenuItem[names.Length];
        for (int i = 0; i < names.Length; i++) {
            MenuItem it = new MenuItem();
            it.Header = names[i];
            it.IsCheckable = true;
            it.IsChecked = (i == lightMode);
            int mode = i;
            it.Click += delegate { lightMode = mode; ApplyLights(); SaveSettings(); };
            lightItems[i] = it;
            lightMenu.Items.Add(it);
        }

        m.Items.Add(lightMenu);
        m.Items.Add(topItem);
        m.Items.Add(startItem);
        m.Items.Add(new Separator());
        m.Items.Add(close);
        ContextMenu = m;
    }

    void SetStartup(bool on) {
        try {
            if (on) {
                Type st = Type.GetTypeFromProgID("WScript.Shell");
                object sh = Activator.CreateInstance(st);
                object lnk = st.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, sh, new object[] { StartupLnk });
                Type lt = lnk.GetType();
                lt.InvokeMember("TargetPath", BindingFlags.SetProperty, null, lnk, new object[] { "wscript.exe" });
                lt.InvokeMember("Arguments", BindingFlags.SetProperty, null, lnk, new object[] { "\"" + launcher + "\"" });
                lt.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, lnk, new object[] { System.IO.Path.GetDirectoryName(launcher) });
                lt.InvokeMember("Description", BindingFlags.SetProperty, null, lnk, new object[] { "Karlı çam ağacı masaüstü süsü" });
                lt.InvokeMember("Save", BindingFlags.InvokeMethod, null, lnk, null);
            } else if (File.Exists(StartupLnk)) {
                File.Delete(StartupLnk);
            }
        } catch (Exception ex) {
            MessageBox.Show("Başlangıç ayarı yapılamadı: " + ex.Message, "Karlı Çam Ağacı");
        }
        startItem.IsChecked = File.Exists(StartupLnk);
    }

    void LoadSettings() {
        Rect wa = SystemParameters.WorkArea;
        double ww = W * SCALE, wh = H * SCALE;
        Left = wa.Right - ww - 30;
        Top = wa.Bottom - wh;
        try {
            if (!File.Exists(settingsFile)) return;
            string[] p = File.ReadAllText(settingsFile).Trim().Split(';');
            double l = double.Parse(p[0], CultureInfo.InvariantCulture);
            double tp = double.Parse(p[1], CultureInfo.InvariantCulture);
            double vl = SystemParameters.VirtualScreenLeft, vt = SystemParameters.VirtualScreenTop;
            double vw = SystemParameters.VirtualScreenWidth, vh = SystemParameters.VirtualScreenHeight;
            if (l > vl - ww / 2 && l < vl + vw - ww / 2 && tp > vt - wh / 2 && tp < vt + vh - wh / 2) {
                Left = l; Top = tp;
            }
            if (p.Length > 2 && p[2] == "1") { Topmost = true; topItem.IsChecked = true; }
            int lm;
            if (p.Length > 3 && int.TryParse(p[3], out lm) && lm >= 0 && lm <= 2) { lightMode = lm; ApplyLights(); }
        } catch {}
    }

    void SaveSettings() {
        try {
            File.WriteAllText(settingsFile,
                Left.ToString(CultureInfo.InvariantCulture) + ";" +
                Top.ToString(CultureInfo.InvariantCulture) + ";" +
                (Topmost ? "1" : "0") + ";" + lightMode);
        } catch {}
    }

    // ---------- Giriş ----------
    public static void Run(string launcherPath) {
        bool created;
        Mutex mx = new Mutex(true, "KarliCamAgaci_TekKopya", out created);
        if (!created) return;   // zaten açıksa ikinci kopyayı açma
        Application app = new Application();
        app.ShutdownMode = ShutdownMode.OnMainWindowClose;
        TreeWindow w = new TreeWindow(launcherPath);
        app.Run(w);
        GC.KeepAlive(mx);
    }

    // Önizleme için: ağacın resmini PNG olarak kaydeder
    public static void SavePreview(string path, int mode) {
        TreeWindow w = new TreeWindow("");
        DrawingVisual dv = new DrawingVisual();
        using (DrawingContext dc = dv.RenderOpen()) {
            dc.DrawRectangle(new SolidColorBrush(Color.FromRgb(40, 60, 90)), null, new Rect(0, 0, W, H));
            w.DrawTree(dc);
            int idx = 0;
            foreach (GP g in Garland()) {
                if (!g.IsLight) continue;
                idx++;
                if (g.Depth < 0.12) continue;
                Color c = LightColor(mode, idx);
                dc.PushOpacity(0.55 + 0.45 * g.Depth);
                dc.DrawEllipse(HaloBrush(c), null, new Point(g.X, g.Y), 6.5, 6.5);
                dc.DrawEllipse(CoreBrush(c), null, new Point(g.X, g.Y), 1.5, 1.5);
                dc.Pop();
            }
        }
        RenderTargetBitmap bmp = new RenderTargetBitmap((int)(W * 3), (int)(H * 3), 288, 288, PixelFormats.Pbgra32);
        bmp.Render(dv);
        PngBitmapEncoder enc = new PngBitmapEncoder();
        enc.Frames.Add(BitmapFrame.Create(bmp));
        using (FileStream fs = File.Create(path)) enc.Save(fs);
    }
}
}
'@

    Add-Type -TypeDefinition $code -ReferencedAssemblies $refs
    if ($args.Count -ge 3 -and $args[0] -eq '-onizleme') {
        [KarliCam.TreeWindow]::SavePreview($args[1], [int]$args[2])
    } else {
        [KarliCam.TreeWindow]::Run($launcher)
    }
}
catch {
    ("[{0}] {1}" -f (Get-Date), ($_ | Out-String)) | Out-File -FilePath $logFile -Append -Encoding utf8
}
