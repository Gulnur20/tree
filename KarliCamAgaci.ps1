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
using System.Windows.Media.Effects;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace KarliCam {

public class Flake {
    public Ellipse E;
    public bool Front, Landed;
    public double BaseX, Y, Speed, Phase, Amp, Freq, StopY, Size, BaseOpacity;
}

public class TreeWindow : Window {
    const double W = 320, H = 430, CX = 160;
    const double GroundY = 390, GroundRX = 128, GroundRY = 20;

    Canvas canvas;
    Random rnd = new Random();
    List<Flake> flakes = new List<Flake>();
    List<Ellipse> lights = new List<Ellipse>();
    List<double> lightPhase = new List<double>();
    List<double> lightSpeed = new List<double>();
    ScaleTransform starScale;
    DropShadowEffect starGlow;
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
        Width = W; Height = H;
        WindowStartupLocation = WindowStartupLocation.Manual;

        canvas = new Canvas();
        canvas.Width = W; canvas.Height = H;
        Content = canvas;

        RadialGradientBrush fb = new RadialGradientBrush();
        fb.GradientStops.Add(new GradientStop(Colors.White, 0));
        fb.GradientStops.Add(new GradientStop(Colors.White, 0.55));
        fb.GradientStops.Add(new GradientStop(Color.FromArgb(0, 255, 255, 255), 1));
        fb.Freeze();
        flakeBrush = fb;

        for (int i = 0; i < 45; i++) AddFlake(false);   // ağacın arkasındaki kar
        BuildTree();
        for (int i = 0; i < 60; i++) AddFlake(true);    // ağacın önündeki kar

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
        f.Size = front ? 2.5 + rnd.NextDouble() * 3.5 : 1.5 + rnd.NextDouble() * 2.0;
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
        f.Y = initial ? rnd.NextDouble() * H : -10 - rnd.NextDouble() * 40;
        f.Speed = (f.Front ? 0.9 : 0.5) + rnd.NextDouble() * 0.7 + f.Size * 0.12;
        f.Amp = 4 + rnd.NextDouble() * 12;
        f.Freq = 0.5 + rnd.NextDouble() * 1.2;
        f.Phase = rnd.NextDouble() * Math.PI * 2;
        f.Landed = false;
        f.E.Opacity = f.BaseOpacity;
        double dx = (f.BaseX - CX) / GroundRX;
        if (Math.Abs(dx) < 0.92)
            f.StopY = GroundY - GroundRY * Math.Sqrt(1 - dx * dx) + 2 + rnd.NextDouble() * GroundRY * 1.5 - f.Size;
        else
            f.StopY = H - f.Size;
    }

    void Tick(object s, EventArgs e) {
        t += 0.033;
        wind = Math.Sin(t * 0.15) * 0.35 + Math.Sin(t * 0.37) * 0.15;

        foreach (Flake f in flakes) {
            if (f.Landed) {
                f.E.Opacity -= 0.01;
                if (f.E.Opacity <= 0.02) ResetFlake(f, false);
                continue;
            }
            f.Y += f.Speed;
            f.BaseX += wind * (f.Front ? 1.0 : 0.6);
            if (f.BaseX < -20) f.BaseX += W + 40;
            else if (f.BaseX > W + 20) f.BaseX -= W + 40;
            double x = f.BaseX + f.Amp * Math.Sin(t * f.Freq + f.Phase);
            Canvas.SetLeft(f.E, x);
            Canvas.SetTop(f.E, f.Y);
            if (f.Y >= f.StopY) f.Landed = true;
        }

        for (int i = 0; i < lights.Count; i++) {
            double v = 0.5 + 0.5 * Math.Sin(t * lightSpeed[i] + lightPhase[i]);
            lights[i].Opacity = 0.3 + 0.7 * v;
        }

        double p = Math.Sin(t * 2.2);
        starScale.ScaleX = 1 + 0.07 * p;
        starScale.ScaleY = 1 + 0.07 * p;
        starGlow.BlurRadius = 16 + 8 * p;
    }

    // ---------- Ağaç ----------
    static SolidColorBrush Solid(byte r, byte g, byte b) {
        SolidColorBrush s = new SolidColorBrush(Color.FromRgb(r, g, b)); s.Freeze(); return s;
    }

    void Add(UIElement el) { canvas.Children.Add(el); }

    void BuildTree() {
        // Gövde
        Rectangle trunk = new Rectangle();
        trunk.Width = 30; trunk.Height = 42; trunk.RadiusX = 3; trunk.RadiusY = 3;
        trunk.Fill = new LinearGradientBrush(Color.FromRgb(120, 78, 45), Color.FromRgb(66, 40, 20), 0);
        Canvas.SetLeft(trunk, CX - 15); Canvas.SetTop(trunk, 352);
        Add(trunk);

        // Yerdeki kar yığını
        Ellipse ground = new Ellipse();
        ground.Width = GroundRX * 2; ground.Height = GroundRY * 2 + 6;
        ground.Fill = new LinearGradientBrush(Colors.White, Color.FromRgb(196, 214, 236), 90);
        Canvas.SetLeft(ground, CX - GroundRX); Canvas.SetTop(ground, GroundY - GroundRY);
        Add(ground);
        Ellipse ground2 = new Ellipse();
        ground2.Width = 90; ground2.Height = 22;
        ground2.Fill = new LinearGradientBrush(Colors.White, Color.FromRgb(214, 228, 244), 90);
        Canvas.SetLeft(ground2, CX - 110); Canvas.SetTop(ground2, GroundY - 18);
        Add(ground2);
        Ellipse ground3 = new Ellipse();
        ground3.Width = 70; ground3.Height = 18;
        ground3.Fill = new LinearGradientBrush(Colors.White, Color.FromRgb(214, 228, 244), 90);
        Canvas.SetLeft(ground3, CX + 40); Canvas.SetTop(ground3, GroundY - 14);
        Add(ground3);

        double[] tops    = { 220, 160, 106, 60 };
        double[] bottoms = { 360, 290, 220, 154 };
        double[] hws     = { 124, 100, 78, 54 };
        int[] lightCounts = { 6, 5, 4, 3 };
        Color[] lc = {
            Color.FromRgb(255, 77, 77), Color.FromRgb(255, 213, 74), Color.FromRgb(90, 176, 255),
            Color.FromRgb(255, 122, 217), Color.FromRgb(170, 255, 160)
        };
        int ci = 0;

        for (int k = 0; k < 4; k++) {
            double top = tops[k], bottom = bottoms[k], hw = hws[k], h = bottom - top;

            Add(Tier(top, bottom, hw));
            Add(SnowBand(top, bottom, hw));
            AddTipSnow(top, bottom, hw);

            // Işıklar
            double ly = bottom - 30;
            double half = hw * (ly - top) / h * 0.78;
            int n = lightCounts[k];
            for (int i = 0; i < n; i++) {
                double fx = n == 1 ? 0 : -1 + 2.0 * i / (n - 1);
                double x = CX + half * fx;
                double y = ly + 5 * (1 - fx * fx);
                Color c = lc[ci % lc.Length]; ci++;
                Ellipse l = new Ellipse();
                l.Width = 8; l.Height = 8;
                RadialGradientBrush lb = new RadialGradientBrush(Colors.White, c);
                lb.GradientOrigin = new Point(0.35, 0.35);
                l.Fill = lb;
                DropShadowEffect g = new DropShadowEffect();
                g.Color = c; g.ShadowDepth = 0; g.BlurRadius = 12; g.Opacity = 1;
                l.Effect = g;
                Canvas.SetLeft(l, x - 4); Canvas.SetTop(l, y - 4);
                Add(l);
                lights.Add(l);
                lightPhase.Add(rnd.NextDouble() * Math.PI * 2);
                lightSpeed.Add(1.2 + rnd.NextDouble() * 2.5);
            }
        }

        // Tepedeki kar şapkası
        double tt = tops[3], th = bottoms[3] - tops[3], thw = hws[3];
        PointCollection cap = new PointCollection();
        cap.Add(new Point(CX, tt - 2));
        cap.Add(new Point(CX + thw * 0.34 + 2, tt + th * 0.34));
        cap.Add(new Point(CX + thw * 0.18, tt + th * 0.30));
        cap.Add(new Point(CX + thw * 0.05, tt + th * 0.37));
        cap.Add(new Point(CX - thw * 0.10, tt + th * 0.29));
        cap.Add(new Point(CX - thw * 0.24, tt + th * 0.36));
        cap.Add(new Point(CX - thw * 0.34 - 2, tt + th * 0.34));
        Polygon capP = new Polygon();
        capP.Points = cap;
        capP.Fill = new LinearGradientBrush(Colors.White, Color.FromRgb(214, 228, 244), 90);
        capP.Stroke = Solid(244, 248, 252); capP.StrokeThickness = 1.5; capP.StrokeLineJoin = PenLineJoin.Round;
        Add(capP);

        // Yıldız
        Polygon star = new Polygon();
        PointCollection sp = new PointCollection();
        for (int i = 0; i < 10; i++) {
            double r = (i % 2 == 0) ? 19 : 8;
            double a = -Math.PI / 2 + i * Math.PI / 5;
            sp.Add(new Point(r * Math.Cos(a), r * Math.Sin(a)));
        }
        star.Points = sp;
        RadialGradientBrush sb = new RadialGradientBrush(Color.FromRgb(255, 250, 200), Color.FromRgb(255, 185, 0));
        star.Fill = sb;
        star.Stroke = Solid(224, 150, 0); star.StrokeThickness = 1; star.StrokeLineJoin = PenLineJoin.Round;
        starScale = new ScaleTransform(1, 1);
        star.RenderTransform = starScale;
        starGlow = new DropShadowEffect();
        starGlow.Color = Color.FromRgb(255, 215, 80); starGlow.ShadowDepth = 0; starGlow.BlurRadius = 18; starGlow.Opacity = 1;
        star.Effect = starGlow;
        Canvas.SetLeft(star, CX); Canvas.SetTop(star, 52);
        Add(star);
    }

    Polygon Tier(double top, double bottom, double hw) {
        double h = bottom - top;
        int n = 4;
        PointCollection pts = new PointCollection();
        pts.Add(new Point(CX, top));
        for (int i = 1; i < n; i++) {            // sağ kenar (dallı)
            double f = (double)i / n, y = top + h * f;
            pts.Add(new Point(CX + hw * f + 4, y));
            pts.Add(new Point(CX + hw * f - hw * 0.10, y + 2));
        }
        pts.Add(new Point(CX + hw, bottom));
        pts.Add(new Point(CX + hw * 0.5, bottom + 4));
        pts.Add(new Point(CX, bottom + 6));
        pts.Add(new Point(CX - hw * 0.5, bottom + 4));
        pts.Add(new Point(CX - hw, bottom));
        for (int i = n - 1; i >= 1; i--) {       // sol kenar (dallı)
            double f = (double)i / n, y = top + h * f;
            pts.Add(new Point(CX - hw * f + hw * 0.10, y + 2));
            pts.Add(new Point(CX - hw * f - 4, y));
        }
        Polygon p = new Polygon();
        p.Points = pts;
        p.Fill = new LinearGradientBrush(Color.FromRgb(48, 128, 72), Color.FromRgb(16, 66, 38), 0);
        p.Stroke = Solid(12, 52, 30); p.StrokeThickness = 1; p.StrokeLineJoin = PenLineJoin.Round;
        return p;
    }

    Polygon SnowBand(double top, double bottom, double hw) {
        double h = bottom - top;
        double yU = bottom - 14;
        double hwU = hw * (yU - top) / h;
        int N = 10;
        PointCollection pts = new PointCollection();
        for (int k = 0; k <= N; k++) {
            double fx = -1 + 2.0 * k / N;
            double x = CX + hwU * fx * 0.98;
            double y = yU + ((k % 2 == 0) ? -2.5 : 1.5) + 1.5 * Math.Sin(k * 1.7);
            if (k == 0 || k == N) y = yU + 2;
            pts.Add(new Point(x, y));
        }
        pts.Add(new Point(CX + hw + 4, bottom + 1));
        for (int k = N; k >= 0; k--) {
            double fx = -1 + 2.0 * k / N;
            double x = CX + hw * fx * 0.97;
            double sag = 6 * (1 - fx * fx);
            double drip = (k % 3 == 1) ? 6 : 0;
            pts.Add(new Point(x, bottom + sag + 2 + drip));
        }
        pts.Add(new Point(CX - hw - 4, bottom + 1));
        Polygon p = new Polygon();
        p.Points = pts;
        p.Fill = new LinearGradientBrush(Colors.White, Color.FromRgb(210, 225, 242), 90);
        p.Stroke = Solid(244, 248, 252); p.StrokeThickness = 1.5; p.StrokeLineJoin = PenLineJoin.Round;
        return p;
    }

    void AddTipSnow(double top, double bottom, double hw) {
        double h = bottom - top;
        for (int i = 1; i < 4; i++) {
            double f = i / 4.0, y = top + h * f;
            for (int s = -1; s <= 1; s += 2) {
                Ellipse e = new Ellipse();
                e.Width = 14; e.Height = 6;
                e.Fill = new LinearGradientBrush(Colors.White, Color.FromRgb(214, 228, 244), 90);
                double x = CX + s * (hw * f - 3);
                Canvas.SetLeft(e, x - 7); Canvas.SetTop(e, y - 4);
                Add(e);
            }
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
        Left = wa.Right - W - 30;
        Top = wa.Bottom - H;
        try {
            if (!File.Exists(settingsFile)) return;
            string[] p = File.ReadAllText(settingsFile).Trim().Split(';');
            double l = double.Parse(p[0], CultureInfo.InvariantCulture);
            double tp = double.Parse(p[1], CultureInfo.InvariantCulture);
            double vl = SystemParameters.VirtualScreenLeft, vt = SystemParameters.VirtualScreenTop;
            double vw = SystemParameters.VirtualScreenWidth, vh = SystemParameters.VirtualScreenHeight;
            if (l > vl - W / 2 && l < vl + vw - W / 2 && tp > vt - H / 2 && tp < vt + vh - H / 2) {
                Left = l; Top = tp;
            }
            if (p.Length > 2 && p[2] == "1") { Topmost = true; topItem.IsChecked = true; }
        } catch {}
    }

    void SaveSettings() {
        try {
            File.WriteAllText(settingsFile,
                Left.ToString(CultureInfo.InvariantCulture) + ";" +
                Top.ToString(CultureInfo.InvariantCulture) + ";" +
                (Topmost ? "1" : "0"));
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
}
}
'@

    Add-Type -TypeDefinition $code -ReferencedAssemblies $refs
    [KarliCam.TreeWindow]::Run($launcher)
}
catch {
    ("[{0}] {1}" -f (Get-Date), ($_ | Out-String)) | Out-File -FilePath $logFile -Append -Encoding utf8
}
