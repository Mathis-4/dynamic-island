# ============================================================
#  Dynamic Island de Mathis - Windows 11
#  L'affichage est du code compilé (C#) ; PowerShell lance, lit la musique et parle à Nox.
#  Clic droit sur la pilule : version, journal, redémarrer, quitter
# ============================================================
$Version = '5.3'

# ---------- Réglages ----------
$NoxUrl           = ""         # vide = trouvé tout seul par Tailscale (https://jarvis.<tailnet>.ts.net)
$DefaultAccent    = "#F3DDB4"  # champagne de Nox (charte Titane) — la musique garde les couleurs de la pochette
$ChargeColor      = "#A9D6C2"  # vert de la charte Titane
$HideInFullscreen = $true
$WindowsNotifs    = $true      # notifications Windows (WhatsApp, Lien avec Windows…) affichées dans la pilule
$NotifIgnore      = @('Spotify')   # applis dont on n'affiche pas les notifications (nom tel qu'affiché par Windows)
$SuivreEcran      = $true      # plusieurs écrans : la pilule passe en haut de l'écran de la fenêtre active
$ChromeAdresse    = $true      # Chrome / Edge au premier plan : la pilule descend sur la barre d'adresse (sous les onglets)
$ChromeDecalage   = 46         # haut de la pilule sous le bord de Chrome agrandi (4.47 : 37 → 46, centrée sur la barre d'adresse) (à ajuster dans config.ps1 si besoin)
# ------------------------------

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $Here 'config.ps1'
if (Test-Path $ConfigPath) { . $ConfigPath }
if ($NoxStatusUrl -and -not $NoxUrl) { $NoxUrl = '' }   # ancien réglage, plus utilisé
$UpdateRepo = 'Mathis-4/dynamic-island'
$LogPath = Join-Path $Here 'island.log'
$SkipPath = Join-Path $Here 'skip.txt'
function Log($m) { try { Add-Content -Path $LogPath -Value ("{0:HH:mm:ss} PS  {1}" -f (Get-Date), $m) -Encoding UTF8 } catch {} }

try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
# 4.65 : Windows n'ouvre que 2 connexions à la fois vers un même serveur ; l'attente des messages de Nox (/api/pouls, 25 s)
# en occupait une, parfois deux, et tout le reste attendait son tour jusqu'au « délai dépassé »
try { if ([Net.ServicePointManager]::DefaultConnectionLimit -lt 8) { [Net.ServicePointManager]::DefaultConnectionLimit = 8 } } catch {}

# Une seule instance
# (on attend quelques secondes que l'ancienne se ferme, pour que « Redémarrer » et les mises à jour marchent)
$script:mutex = New-Object System.Threading.Mutex($false, "Global\MathisDynamicIsland")
$owned = $false
try { $owned = $script:mutex.WaitOne(8000) } catch { $owned = $true }   # ancienne pilule fermée brutalement
if (-not $owned) { Log 'une autre pilule tourne déjà'; exit }
# le journal n'est remis à zéro qu'une fois la place prise (sinon une 2e pilule effaçait celui de la 1re)
try { Set-Content -Path $LogPath -Value "Dynamic Island v$Version - $(Get-Date)" -Encoding UTF8 } catch {}

function Restart-Island {
  try { $script:mutex.ReleaseMutex() } catch {}
  Start-Process (Join-Path $env:WINDIR 'System32\conhost.exe') ('--headless powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "' + (Join-Path $Here 'island.ps1') + '"')
  [System.Diagnostics.Process]::GetCurrentProcess().Kill()   # arrêt immédiat : Exit() pouvait rester bloqué avec le menu affiché
}
# En cas d'échec au démarrage : retour automatique à la version précédente
function Fail($what, $err) {
  Log "ÉCHEC ($what) : $err"
  # gardé à part : le journal est effacé au redémarrage de la version de secours
  try { Add-Content -Path (Join-Path $Here 'echecs.log') -Value ("{0:dd/MM HH:mm:ss} v{1} ({2}) : {3}" -f (Get-Date), $Version, $what, $err) -Encoding UTF8 } catch {}
  $bak = Join-Path $Here 'island.ps1.bak'
  if ((Test-Path $bak) -and -not $env:ISLAND_ROLLBACK) {
    Add-Content -Path $SkipPath -Value $Version
    Copy-Item $bak (Join-Path $Here 'island.ps1') -Force
    Log "retour à la version précédente (v$Version ne sera plus proposée)"
    $env:ISLAND_ROLLBACK = '1'
    Restart-Island
  }
  try { $script:mutex.ReleaseMutex() } catch {}
  [System.Diagnostics.Process]::GetCurrentProcess().Kill()
}

$CSharp = @'
using System;
using System.Collections;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;
using System.Net;
using System.Net.WebSockets;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Path = System.Windows.Shapes.Path;
using System.Management.Automation;

namespace Island {
  [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioEndpointVolume {
    int f(); int g(); int h(); int i();
    int SetMasterVolumeLevelScalar(float fLevel, ref Guid ctx);
    int j();
    int GetMasterVolumeLevelScalar(out float pfLevel);
    int k(); int l(); int m(); int n();
    int SetMute([MarshalAs(UnmanagedType.Bool)] bool bMute, ref Guid ctx);
    int GetMute([MarshalAs(UnmanagedType.Bool)] out bool pbMute);
  }
  [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDevice {
    int Activate(ref Guid id, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
    int OpenPropertyStore(int access, out IPropertyStore props);
    int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
  }
  [StructLayout(LayoutKind.Sequential)] struct PROPERTYKEY { public Guid fmtid; public int pid; }
  [StructLayout(LayoutKind.Explicit, Size = 24)] struct PROPVARIANT { [FieldOffset(0)] public short vt; [FieldOffset(8)] public IntPtr p; }
  [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IPropertyStore {
    int GetCount(out int n);
    int GetAt(int i, out PROPERTYKEY k);
    int GetValue(ref PROPERTYKEY k, out PROPVARIANT v);
  }
  [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceEnumerator {
    int f();
    int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice endpoint);
  }
  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumeratorCom { }

  [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioMeterInformation { int GetPeakValue(out float pfPeak); }

  public static class Audio {
    static IMMDeviceEnumerator en;
    static IAudioMeterInformation meter;
    // niveau sonore réel (0 à 1) de la sortie audio, pour que l'égaliseur et la vague suivent la musique
    public static float Peak() {
      try {
        if (meter == null) {
          if (en == null) en = (IMMDeviceEnumerator)(new MMDeviceEnumeratorCom());
          IMMDevice dev; en.GetDefaultAudioEndpoint(0, 1, out dev);
          Guid iid = typeof(IAudioMeterInformation).GUID; object o;
          dev.Activate(ref iid, 23, IntPtr.Zero, out o);
          meter = (IAudioMeterInformation)o;
        }
        float p; meter.GetPeakValue(out p); return p;
      } catch { meter = null; return -1f; }
    }
    static IAudioEndpointVolume vol;
    static IAudioEndpointVolume Vol() {
      if (en == null) en = (IMMDeviceEnumerator)(new MMDeviceEnumeratorCom());
      IMMDevice dev; en.GetDefaultAudioEndpoint(0, 1, out dev);
      Guid iid = typeof(IAudioEndpointVolume).GUID; object o;
      dev.Activate(ref iid, 23, IntPtr.Zero, out o);
      return (IAudioEndpointVolume)o;
    }
    public static void Reset() { vol = null; meter = null; }
    [DllImport("ole32.dll")] static extern int PropVariantClear(ref PROPVARIANT v);
    // sortie audio par défaut (identifiant + nom affiché), pour annoncer « Son sur : AirPods »
    public static string DefaultOutput(out string name) {
      name = "";
      try {
        if (en == null) en = (IMMDeviceEnumerator)(new MMDeviceEnumeratorCom());
        IMMDevice dev; en.GetDefaultAudioEndpoint(0, 1, out dev);
        string id; dev.GetId(out id);
        IPropertyStore ps;
        if (dev.OpenPropertyStore(0, out ps) == 0 && ps != null) {
          PROPERTYKEY k = new PROPERTYKEY(); k.fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"); k.pid = 14;
          PROPVARIANT v;
          if (ps.GetValue(ref k, out v) == 0) { if (v.vt == 31 && v.p != IntPtr.Zero) name = Marshal.PtrToStringUni(v.p); PropVariantClear(ref v); }
          Marshal.ReleaseComObject(ps);
        }
        Marshal.ReleaseComObject(dev);
        return id;
      } catch { return null; }
    }
    public static float Level() { try { if (vol == null) vol = Vol(); float v; vol.GetMasterVolumeLevelScalar(out v); return v; } catch { vol = null; return -1f; } }
    public static bool Muted() { try { if (vol == null) vol = Vol(); bool m; vol.GetMute(out m); return m; } catch { vol = null; return false; } }
  }

  public static class Img {
    [DllImport("shcore.dll")]
    static extern int CreateStreamOverRandomAccessStream([MarshalAs(UnmanagedType.IUnknown)] object ras, ref Guid riid,
      [MarshalAs(UnmanagedType.Interface)] out System.Runtime.InteropServices.ComTypes.IStream stream);
    public static byte[] ReadAll(object ras) {
      Guid iid = new Guid("0000000c-0000-0000-C000-000000000046");
      System.Runtime.InteropServices.ComTypes.IStream st;
      int hr = CreateStreamOverRandomAccessStream(ras, ref iid, out st);
      if (hr != 0) Marshal.ThrowExceptionForHR(hr);
      System.IO.MemoryStream ms = new System.IO.MemoryStream();
      byte[] buf = new byte[65536];
      IntPtr pRead = Marshal.AllocHGlobal(4);
      try {
        while (true) {
          st.Read(buf, buf.Length, pRead);
          int n = Marshal.ReadInt32(pRead);
          if (n <= 0) break;
          ms.Write(buf, 0, n);
        }
      } finally { Marshal.FreeHGlobal(pRead); Marshal.ReleaseComObject(st); }
      return ms.ToArray();
    }
  }

  public static class Win {
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct SPS { public byte AC; public byte Flag; public byte Pct; public byte Saver; public int Life; public int Full; }
    [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out SPS s);
    const int WS_EX_NOACTIVATE = 0x08000000, WS_EX_TOOLWINDOW = 0x00000080;
    public static void NoActivate(IntPtr h, bool on) {
      int ex = GetWindowLong(h, -20);
      ex = on ? (ex | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW) : ((ex & ~WS_EX_NOACTIVATE) | WS_EX_TOOLWINDOW);
      SetWindowLong(h, -20, ex);
    }
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
    // v4.48 : une vraie fenêtre de navigateur (avec onglets) a un titre « … - Google Chrome » / « … - Microsoft Edge » ;
    // une appli installée (appli Nox, YouTube…) n'a ni onglets ni barre d'adresse : pas de bascule
    static bool TabbedTitle(IntPtr h) {
      System.Text.StringBuilder t = new System.Text.StringBuilder(512); GetWindowText(h, t, 512);
      string s = t.ToString().Replace("\u200B", "").TrimEnd();
      return s.EndsWith("Google Chrome", StringComparison.OrdinalIgnoreCase) || s.EndsWith("Microsoft Edge", StringComparison.OrdinalIgnoreCase);
    }
    static IntPtr lastBrowserHwnd = IntPtr.Zero; static bool lastBrowserIs;
    // Chrome / Edge au premier plan, qui couvre le point (x, y) en pixels physiques : vrai + haut de la fenêtre et agrandie ou non
    public static bool BrowserUnder(IntPtr self, int x, int y, out int top, out bool zoomed) {
      top = 0; zoomed = false;
      IntPtr h = GetForegroundWindow();
      if (h == IntPtr.Zero || h == self || IsIconic(h)) return false;
      if (h != lastBrowserHwnd) {
        lastBrowserHwnd = h; lastBrowserIs = false;
        System.Text.StringBuilder sb = new System.Text.StringBuilder(64); GetClassName(h, sb, 64);
        if (sb.ToString() == "Chrome_WidgetWin_1") {
          try {
            uint pid; GetWindowThreadProcessId(h, out pid);
            string n = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName.ToLowerInvariant();
            lastBrowserIs = n == "chrome" || n == "msedge";
          } catch { }
        }
      }
      if (!lastBrowserIs || !TabbedTitle(h)) return false;
      RECT r; if (!GetWindowRect(h, out r)) return false;
      zoomed = IsZoomed(h);
      if (r.L > x || r.R < x || r.T > y || r.B < y + 200) return false;
      top = r.T; return true;
    }
    // 5.2 : Sillon (fenêtre Edge sans onglets) au premier plan et sous la pilule : vrai + sa place.
    // Titre « Sillon · Écoute » sur l'écran Écoute sans rien d'ouvert par-dessus (5.3), « Sillon » partout ailleurs.
    const string SillonEcoute = "Sillon · Écoute";
    public static bool SillonUnder(int x, int y, out RECT r, out bool ecoute) {
      r = new RECT(); ecoute = false;
      IntPtr h = GetForegroundWindow();
      if (h == IntPtr.Zero || IsIconic(h)) return false;
      System.Text.StringBuilder sb = new System.Text.StringBuilder(64); GetClassName(h, sb, 64);
      if (sb.ToString() != "Chrome_WidgetWin_1") return false;
      GetWindowText(h, sb, 64);
      ecoute = sb.ToString() == SillonEcoute;
      if (!ecoute && sb.ToString() != "Sillon") return false;
      if (!GetWindowRect(h, out r) || r.L > x || r.R < x || r.T > y || r.B < y + 200) return false;
      return true;
    }
    public static bool IsForeground(IntPtr h) { return GetForegroundWindow() == h; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    public static bool SillonOpen() { return FindWindow("Chrome_WidgetWin_1", "Sillon") != IntPtr.Zero || FindWindow("Chrome_WidgetWin_1", SillonEcoute) != IntPtr.Zero; }
    // 5.3 : fenêtre que les clics traversent
    public static void ClickThrough(IntPtr h) { SetWindowLong(h, -20, GetWindowLong(h, -20) | 0x20 | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW); }
    // v4.54 : plusieurs écrans
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags; }
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
    static bool Monitor(IntPtr h, out IntPtr m, out RECT mon, out RECT work) {
      mon = new RECT(); work = new RECT();
      m = MonitorFromWindow(h, 2);   // MONITOR_DEFAULTTONEAREST
      if (m == IntPtr.Zero) return false;
      MONITORINFO mi = new MONITORINFO(); mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
      if (!GetMonitorInfo(m, ref mi)) return false;
      mon = mi.rcMonitor; work = mi.rcWork; return true;
    }
    // écran de la fenêtre au premier plan (zone de travail en pixels physiques) ; faux pour le bureau, la barre des
    // tâches, le menu Démarrer, une fenêtre réduite ou une fenêtre de la pilule elle-même
    public static bool ForegroundMonitor(IntPtr self, out IntPtr m, out RECT work) {
      m = IntPtr.Zero; work = new RECT();
      IntPtr h = GetForegroundWindow();
      if (h == IntPtr.Zero || h == self || IsIconic(h)) return false;
      System.Text.StringBuilder sb = new System.Text.StringBuilder(64); GetClassName(h, sb, 64);
      string c = sb.ToString();
      if (c == "Progman" || c == "WorkerW" || c == "Shell_TrayWnd" || c == "Shell_SecondaryTrayWnd" || c == "Windows.UI.Core.CoreWindow"
          || c == "NotifyIconOverflowWindow" || c == "TopLevelWindowForOverflowXamlIsland" || c == "XamlExplorerHostIslandWindow") return false;
      RECT mon; return Monitor(h, out m, out mon, out work);
    }
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    // v4.56 : une autre barre (Lumibar…) ou un redémarrage de l'Explorateur peut repasser devant : on reprend la 1re place
    public static void KeepTop(IntPtr h) {
      if (h != IntPtr.Zero) SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010 | 0x0200);   // TOPMOST, NOSIZE|NOMOVE|NOACTIVATE|NOOWNERZORDER
    }
    public static string ForegroundInfo() {
      IntPtr h = GetForegroundWindow();
      System.Text.StringBuilder sb = new System.Text.StringBuilder(64); GetClassName(h, sb, 64);
      string n = "";
      try { uint pid; GetWindowThreadProcessId(h, out pid); n = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName; } catch { }
      return n + " / " + sb.ToString();
    }
    public static bool ForegroundIsFullscreen(int sw, int sh, IntPtr self) {
      IntPtr h = GetForegroundWindow();
      if (h == IntPtr.Zero || h == self) return false;
      System.Text.StringBuilder sb = new System.Text.StringBuilder(64); GetClassName(h, sb, 64);
      string c = sb.ToString();
      if (c == "Progman" || c == "WorkerW" || c == "Shell_TrayWnd") return false;
      // v4.55 : une fenêtre simplement agrandie n'est pas du plein écran. Quand une barre comme Lumibar masque la
      // barre des tâches, une fenêtre agrandie couvre tout l'écran et la pilule se cachait à tort.
      // v4.57 : mais une vidéo YouTube en plein écran garde Chrome « agrandi » ; ce qui la distingue : le plein écran
      // retire le bord redimensionnable (WS_THICKFRAME). Agrandie AVEC bord = fenêtre normale ; sans bord = plein écran.
      if (IsZoomed(h) && (GetWindowLong(h, -16) & 0x00040000) != 0) return false;
      RECT r; if (!GetWindowRect(h, out r)) return false;
      IntPtr m; RECT mon, work;   // v4.54 : comparé à l'écran de la fenêtre (2e écran compris)
      if (Monitor(h, out m, out mon, out work))
        return Math.Abs(r.L - mon.L) <= 1 && Math.Abs(r.T - mon.T) <= 1 && Math.Abs(r.R - mon.R) <= 1 && Math.Abs(r.B - mon.B) <= 1;
      return Math.Abs(r.L) <= 1 && Math.Abs(r.T) <= 1 && Math.Abs(r.R - sw) <= 1 && Math.Abs(r.B - sh) <= 1;
    }
    // pourcentage (-1 si pas de batterie) et secteur
    public static int Battery(out bool charging) {
      SPS s; charging = false;
      if (!GetSystemPowerStatus(out s)) return -1;
      charging = s.AC == 1;
      if (s.Flag == 128 || s.Pct == 255) return -1;
      return s.Pct;
    }
  }

  // Ressort amorti façon SwiftUI : response (s) + dampingFraction
  public class Spring {
    public double Value, Velocity, Target, Response = 0.4, Damping = 0.8;
    public Spring(double v) { Value = v; Target = v; }
    public void Step(double dt) {
      double k = Math.Pow(2 * Math.PI / Response, 2);
      double c = 4 * Math.PI * Damping / Response;
      double a = -k * (Value - Target) - c * Velocity;
      Velocity += a * dt; Value += Velocity * dt;
    }
    public bool Settled { get { return Math.Abs(Value - Target) < 0.1 && Math.Abs(Velocity) < 0.8; } }
    public void Snap() { Value = Target; Velocity = 0; }
  }

  public static class Fx {
    // 5.0 : un galet, coins toujours ronds, détaché du bord de l'écran
    public static Geometry Galet(double x, double y, double w, double h, double r) {
      r = Math.Max(0, Math.Min(r, Math.Min(w, h) / 2));
      RectangleGeometry g = new RectangleGeometry(new Rect(x, y, Math.Max(0, w), Math.Max(0, h)), r, r);
      g.Freeze(); return g;
    }
    public static Geometry Arc(double size, double thickness, double frac) {
      frac = Math.Max(0.0001, Math.Min(0.9999, frac));
      double r = (size - thickness) / 2, c = size / 2, a = frac * 2 * Math.PI;
      Point p0 = new Point(c, c - r);
      Point p1 = new Point(c + r * Math.Sin(a), c - r * Math.Cos(a));
      StreamGeometry g = new StreamGeometry();
      using (StreamGeometryContext ctx = g.Open()) {
        ctx.BeginFigure(p0, false, false);
        ctx.ArcTo(p1, new Size(r, r), 0, frac > 0.5, SweepDirection.Clockwise, true, true);
      }
      g.Freeze(); return g;
    }
    static double Hue(double r, double g, double b, double max, double min) {
      double d = max - min; if (d <= 0) return 0;
      double h;
      if (max == r) h = ((g - b) / d) % 6; else if (max == g) h = (b - r) / d + 2; else h = (r - g) / d + 4;
      h *= 60; if (h < 0) h += 360; return h;
    }
    public static Color FromHsv(double h, double s, double v) {
      double c = v * s, x = c * (1 - Math.Abs((h / 60) % 2 - 1)), m = v - c;
      double r = 0, g = 0, b = 0;
      if (h < 60) { r = c; g = x; } else if (h < 120) { r = x; g = c; } else if (h < 180) { g = c; b = x; }
      else if (h < 240) { g = x; b = c; } else if (h < 300) { r = x; b = c; } else { r = c; b = x; }
      return Color.FromRgb((byte)Math.Round((r + m) * 255), (byte)Math.Round((g + m) * 255), (byte)Math.Round((b + m) * 255));
    }
    public static Color Dominant(BitmapSource src, Color fallback) {
      try {
        if (src == null || src.PixelWidth < 2 || src.PixelHeight < 2) return fallback;
        BitmapSource sm = new TransformedBitmap(src, new ScaleTransform(40.0 / src.PixelWidth, 40.0 / src.PixelHeight));
        sm = new FormatConvertedBitmap(sm, PixelFormats.Bgra32, null, 0);
        int w = sm.PixelWidth, h = sm.PixelHeight, stride = w * 4;
        byte[] px = new byte[stride * h]; sm.CopyPixels(px, stride, 0);
        double[] wt = new double[24], rr = new double[24], gg = new double[24], bb = new double[24];
        double tot = 0;
        for (int i = 0; i + 3 < px.Length; i += 4) {
          double b = px[i] / 255.0, g = px[i + 1] / 255.0, r = px[i + 2] / 255.0;
          double max = Math.Max(r, Math.Max(g, b)), min = Math.Min(r, Math.Min(g, b));
          double sat = max <= 0 ? 0 : (max - min) / max;
          if (max < 0.18 || sat < 0.2) continue;
          int bin = ((int)(Hue(r, g, b, max, min) / 15)) % 24;
          double k = sat * sat * max;
          wt[bin] += k; rr[bin] += r * k; gg[bin] += g * k; bb[bin] += b * k; tot += k;
        }
        if (tot < 2) return fallback;
        int best = 0; double bestW = -1;
        for (int q = 0; q < 24; q++) {
          double sc = wt[q] + 0.5 * (wt[(q + 23) % 24] + wt[(q + 1) % 24]);
          if (sc > bestW) { bestW = sc; best = q; }
        }
        double R = 0, G = 0, B = 0, Wt = 0;
        for (int d = -1; d <= 1; d++) { int q = (best + d + 24) % 24; R += rr[q]; G += gg[q]; B += bb[q]; Wt += wt[q]; }
        R /= Wt; G /= Wt; B /= Wt;
        double mx = Math.Max(R, Math.Max(G, B)), mn = Math.Min(R, Math.Min(G, B));
        double hue = Hue(R, G, B, mx, mn), sv = mx <= 0 ? 0 : (mx - mn) / mx;
        return FromHsv(hue, Math.Min(Math.Max(sv, 0.45), 0.85), Math.Max(mx, 0.85));
      } catch { return fallback; }
    }
    // mélange de a vers b (0 = a, 1 = b)
    public static Color Mix(Color a, Color b, double p) {
      return Color.FromRgb((byte)Math.Round(a.R + (b.R - a.R) * p), (byte)Math.Round(a.G + (b.G - a.G) * p), (byte)Math.Round(a.B + (b.B - a.B) * p));
    }
  }


  // =================================================================
  //  Voix : parler à Nox directement depuis la pilule (Gemini Live, comme la page /voix en mode talkie-walkie)
  //  Le jeton éphémère et les outils passent par l'appli de Nox (Tailscale) ; la clé ne quitte jamais le serveur.
  // =================================================================
  [StructLayout(LayoutKind.Sequential, Pack = 2)]
  struct WAVEFORMATEX { public short wFormatTag, nChannels; public int nSamplesPerSec, nAvgBytesPerSec; public short nBlockAlign, wBitsPerSample, cbSize; }
  [StructLayout(LayoutKind.Sequential)]
  struct WAVEHDR { public IntPtr lpData; public int dwBufferLength, dwBytesRecorded; public IntPtr dwUser; public int dwFlags, dwLoops; public IntPtr lpNext, reserved; }

  static class WinMM {
    [DllImport("winmm.dll")] public static extern int waveInOpen(out IntPtr h, int dev, ref WAVEFORMATEX f, IntPtr cb, IntPtr inst, int flags);
    [DllImport("winmm.dll")] public static extern int waveInPrepareHeader(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm.dll")] public static extern int waveInUnprepareHeader(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm.dll")] public static extern int waveInAddBuffer(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm.dll")] public static extern int waveInStart(IntPtr h);
    [DllImport("winmm.dll")] public static extern int waveInReset(IntPtr h);
    [DllImport("winmm.dll")] public static extern int waveInClose(IntPtr h);
    [DllImport("winmm.dll")] public static extern int waveOutOpen(out IntPtr h, int dev, ref WAVEFORMATEX f, IntPtr cb, IntPtr inst, int flags);
    [DllImport("winmm.dll")] public static extern int waveOutPrepareHeader(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm.dll")] public static extern int waveOutUnprepareHeader(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm.dll")] public static extern int waveOutWrite(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm.dll")] public static extern int waveOutReset(IntPtr h);
    public static WAVEFORMATEX Pcm16(int rate) {
      WAVEFORMATEX f = new WAVEFORMATEX();
      f.wFormatTag = 1; f.nChannels = 1; f.nSamplesPerSec = rate; f.wBitsPerSample = 16; f.nBlockAlign = 2; f.nAvgBytesPerSec = rate * 2; f.cbSize = 0;
      return f;
    }
    public static readonly int HdrSize = Marshal.SizeOf(typeof(WAVEHDR));
    public static readonly int FlagsOffset = (int)Marshal.OffsetOf(typeof(WAVEHDR), "dwFlags");
    public static readonly int RecordedOffset = (int)Marshal.OffsetOf(typeof(WAVEHDR), "dwBytesRecorded");
    public static IntPtr NewHeader(int bytes, out IntPtr data) {
      data = Marshal.AllocHGlobal(bytes);
      WAVEHDR w = new WAVEHDR(); w.lpData = data; w.dwBufferLength = bytes;
      IntPtr hdr = Marshal.AllocHGlobal(HdrSize);
      Marshal.StructureToPtr(w, hdr, false);
      return hdr;
    }
  }

  // Micro : 16 kHz mono, morceaux de 100 ms (lecture des tampons sans rappel, sur un fil à part)
  class Mic {
    IntPtr h; IntPtr[] hdrs; IntPtr[] datas; volatile bool run; System.Threading.Thread th; Action<byte[]> cb; int bytes;
    public Mic(int rate, Action<byte[]> onChunk) {
      cb = onChunk; bytes = rate / 10 * 2;
      WAVEFORMATEX f = WinMM.Pcm16(rate);
      int r = WinMM.waveInOpen(out h, -1, ref f, IntPtr.Zero, IntPtr.Zero, 0);
      if (r != 0) throw new Exception("micro indisponible (code " + r + ")");
      hdrs = new IntPtr[6]; datas = new IntPtr[6];
      for (int i = 0; i < hdrs.Length; i++) {
        hdrs[i] = WinMM.NewHeader(bytes, out datas[i]);
        WinMM.waveInPrepareHeader(h, hdrs[i], WinMM.HdrSize);
        WinMM.waveInAddBuffer(h, hdrs[i], WinMM.HdrSize);
      }
      run = true;
      th = new System.Threading.Thread(Loop); th.IsBackground = true; th.Start();
      WinMM.waveInStart(h);
    }
    void Loop() {
      int i = 0;
      while (run) {
        IntPtr hdr = hdrs[i];
        int flags = Marshal.ReadInt32(hdr, WinMM.FlagsOffset);
        if ((flags & 1) != 0) {   // WHDR_DONE
          int n = Marshal.ReadInt32(hdr, WinMM.RecordedOffset);
          if (n > 0 && run) {
            byte[] b = new byte[n]; Marshal.Copy(datas[i], b, 0, n);
            try { cb(b); } catch { }
          }
          if (run) WinMM.waveInAddBuffer(h, hdr, WinMM.HdrSize);
          i = (i + 1) % hdrs.Length;
        } else System.Threading.Thread.Sleep(10);
      }
    }
    public void Stop() {
      if (!run) return;
      run = false;
      try { th.Join(500); } catch { }
      WinMM.waveInReset(h);
      for (int i = 0; i < hdrs.Length; i++) { WinMM.waveInUnprepareHeader(h, hdrs[i], WinMM.HdrSize); Marshal.FreeHGlobal(datas[i]); Marshal.FreeHGlobal(hdrs[i]); }
      WinMM.waveInClose(h);
    }
  }

  // Haut-parleur : 24 kHz mono, morceaux mis en file
  class Player {
    IntPtr h = IntPtr.Zero; readonly object lk = new object();
    List<IntPtr[]> queued = new List<IntPtr[]>();
    void Open() {
      if (h != IntPtr.Zero) return;
      WAVEFORMATEX f = WinMM.Pcm16(24000);
      int r = WinMM.waveOutOpen(out h, -1, ref f, IntPtr.Zero, IntPtr.Zero, 0);
      if (r != 0) { h = IntPtr.Zero; throw new Exception("sortie audio indisponible (code " + r + ")"); }
    }
    void Cleanup(bool all) {
      for (int i = queued.Count - 1; i >= 0; i--) {
        IntPtr hdr = queued[i][0];
        if (all || (Marshal.ReadInt32(hdr, WinMM.FlagsOffset) & 1) != 0) {
          WinMM.waveOutUnprepareHeader(h, hdr, WinMM.HdrSize);
          Marshal.FreeHGlobal(queued[i][1]); Marshal.FreeHGlobal(hdr);
          queued.RemoveAt(i);
        }
      }
    }
    public void Play(byte[] pcm) {
      if (pcm == null || pcm.Length == 0) return;
      lock (lk) {
        Open(); Cleanup(false);
        IntPtr data; IntPtr hdr = WinMM.NewHeader(pcm.Length, out data);
        Marshal.Copy(pcm, 0, data, pcm.Length);
        WinMM.waveOutPrepareHeader(h, hdr, WinMM.HdrSize);
        WinMM.waveOutWrite(h, hdr, WinMM.HdrSize);
        queued.Add(new IntPtr[] { hdr, data });
      }
    }
    public bool Busy { get { lock (lk) { if (h == IntPtr.Zero) return false; Cleanup(false); return queued.Count > 0; } } }
    public void Reset() { lock (lk) { if (h == IntPtr.Zero) return; WinMM.waveOutReset(h); Cleanup(true); } }
  }

  public class Voice {
    public Action<string> OnHeard, OnSaid, OnState, OnLog;
    public Action<string> OnTurnDone;
    string baseUrl; ClientWebSocket ws; volatile bool ready; bool startSent, endPending, closeAfter;
    readonly System.Threading.SemaphoreSlim sendLock = new System.Threading.SemaphoreSlim(1, 1);
    readonly JavaScriptSerializer js = new JavaScriptSerializer();
    Mic mic; readonly Player player = new Player();
    readonly List<string> pending = new List<string>(); readonly object pl = new object();
    volatile bool talking; string heard = "", said = "", heardForTool = ""; string handle; DateTime handleAt;
    int presses; volatile bool releasing;   // 4.69 : micro repris juste après avoir été relâché
    long tokIn, tokOut; public DateTime LastActivity = DateTime.Now; bool connecting;
    static readonly string[] Urls = {
      "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained",
      "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContentConstrained" };

    public Voice() { js.MaxJsonLength = int.MaxValue; }
    public bool Open { get { return ws != null; } }
    public bool Speaking { get { return player.Busy; } }
    void Log(string m) { if (OnLog != null) OnLog(m); }
    void State(string s) { if (OnState != null) OnState(s); }

    string Post(string path, object body, int timeoutMs) {
      HttpWebRequest req = (HttpWebRequest)WebRequest.Create(baseUrl + path);
      req.Method = "POST"; req.ContentType = "application/json"; req.Headers["X-Jarvis"] = "1"; req.Timeout = timeoutMs;
      req.UserAgent = "MathisDynamicIsland/1.0";
      byte[] b = Encoding.UTF8.GetBytes(js.Serialize(body));
      using (System.IO.Stream s = req.GetRequestStream()) s.Write(b, 0, b.Length);
      using (WebResponse resp = req.GetResponse())
      using (System.IO.StreamReader rd = new System.IO.StreamReader(resp.GetResponseStream(), Encoding.UTF8)) return rd.ReadToEnd();
    }

    void Send(object msg) {
      ClientWebSocket s = ws;
      if (s == null || s.State != WebSocketState.Open) return;
      byte[] b = Encoding.UTF8.GetBytes(msg is string ? (string)msg : js.Serialize(msg));
      sendLock.Wait();
      try { s.SendAsync(new ArraySegment<byte>(b), WebSocketMessageType.Text, true, System.Threading.CancellationToken.None).Wait(10000); }
      catch (Exception ex) { Log("voix (envoi) : " + ex.GetBaseException().Message); }
      finally { sendLock.Release(); }
    }
    static Dictionary<string, object> D(params object[] kv) {
      Dictionary<string, object> d = new Dictionary<string, object>();
      for (int i = 0; i + 1 < kv.Length; i += 2) d[(string)kv[i]] = kv[i + 1];
      return d;
    }

    // ---- appui / relâchement du bouton micro ----
    public void PressStart(string url) {
      baseUrl = url.TrimEnd('/');
      presses++;
      if (!releasing) startSent = false;   // repris dans les 0,3 s : c'est la même phrase qui continue
      releasing = false;
      if (ws == null && !connecting) lock (pl) pending.Clear();   // 4.69 : son d'une connexion ratée, sinon renvoyé avec la phrase suivante
      talking = true; endPending = false; heard = ""; LastActivity = DateTime.Now;
      player.Reset();   // couper Nox s'il parlait
      try { if (mic == null) mic = new Mic(16000, OnMicChunk); }
      catch (Exception ex) { Log("voix : " + ex.Message); State("erreur:" + ex.Message); talking = false; return; }
      State("ecoute");
      if (ready) Task.Run(new Action(SendStart));
      else if (!connecting && ws == null) Task.Run(new Action(Connect));
    }
    public void PressEnd() {
      if (!talking) return;
      talking = false; LastActivity = DateTime.Now; releasing = true;
      int press = presses; Mic m = mic; mic = null;   // 4.69 : un nouvel appui prend un micro neuf, celui-ci s'arrête sans le couper
      Task.Run(new Action(delegate {
        System.Threading.Thread.Sleep(300);   // le micro vide son tampon
        if (m != null) m.Stop();
        if (press != presses) return;
        releasing = false;
        if (ready) { FlushPending(); if (startSent) { Send(D("realtimeInput", D("activityEnd", D()))); startSent = false; } State("reflechit"); }
        else endPending = true;
      }));
    }
    void SendStart() { if (!startSent) { Send(D("realtimeInput", D("activityStart", D()))); startSent = true; } FlushPending(); }
    void FlushPending() {
      List<string> l;
      lock (pl) { l = new List<string>(pending); pending.Clear(); }
      if (l.Count > 0 && !startSent) { Send(D("realtimeInput", D("activityStart", D()))); startSent = true; }
      foreach (string b in l) Send(D("realtimeInput", D("audio", D("mimeType", "audio/pcm;rate=16000", "data", b))));
    }
    void OnMicChunk(byte[] pcm) {
      string b64 = Convert.ToBase64String(pcm);
      if (ready) {
        if (!startSent) { Send(D("realtimeInput", D("activityStart", D()))); startSent = true; }
        FlushPending();
        Send(D("realtimeInput", D("audio", D("mimeType", "audio/pcm;rate=16000", "data", b64))));
      } else lock (pl) pending.Add(b64);
    }

    // ---- connexion ----
    void Connect() {
      connecting = true;
      try {
        Dictionary<string, object> d = js.DeserializeObject(Post("/api/voix/jeton", D("mode", "talkie"), 20000)) as Dictionary<string, object>;
        if (d == null || !d.ContainsKey("jeton")) throw new Exception("jeton refusé");
        string jeton = Convert.ToString(d["jeton"]);
        Dictionary<string, object> setup = d["setup"] as Dictionary<string, object>;
        // 4.69 : la reprise d'une conversation ne vaut que peu de temps ; au-delà, on en ouvre une neuve
        if (handle != null && (DateTime.Now - handleAt).TotalMinutes > 30) handle = null;
        if (handle != null && setup != null && setup.ContainsKey("setup")) ((Dictionary<string, object>)setup["setup"])["sessionResumption"] = D("handle", handle);
        Exception last = null;
        foreach (string u in Urls) {
          ClientWebSocket s = new ClientWebSocket();
          try {
            s.ConnectAsync(new Uri(u + "?access_token=" + Uri.EscapeDataString(jeton)), System.Threading.CancellationToken.None).Wait(15000);
            if (s.State != WebSocketState.Open) throw new Exception("connexion impossible");
            ws = s; ready = false; bool resumed = handle != null;
            Send(setup);
            Task.Run(new Action(delegate { Receive(s, resumed); }));
            last = null; break;
          } catch (Exception ex) { last = ex; try { s.Dispose(); } catch { } }
        }
        if (last != null) throw last;
        Log("voix : connecté à Gemini Live");
      } catch (Exception ex) {
        Log("voix (connexion) : " + ex.GetBaseException().Message);
        State("erreur:Nox ne répond pas en vocal");
        ws = null; ready = false;
      } finally { connecting = false; }
    }

    void Receive(ClientWebSocket s, bool resumed) {
      byte[] buf = new byte[65536];
      System.IO.MemoryStream acc = new System.IO.MemoryStream();
      try {
        while (s.State == WebSocketState.Open) {
          Task<WebSocketReceiveResult> t = s.ReceiveAsync(new ArraySegment<byte>(buf), System.Threading.CancellationToken.None);
          t.Wait();
          WebSocketReceiveResult r = t.Result;
          if (r.MessageType == WebSocketMessageType.Close) { Log("voix : session fermée (" + r.CloseStatusDescription + ")"); break; }
          acc.Write(buf, 0, r.Count);
          if (!r.EndOfMessage) continue;
          string text = Encoding.UTF8.GetString(acc.ToArray()); acc.SetLength(0);
          try { Handle(js.DeserializeObject(text) as Dictionary<string, object>); }
          catch (Exception ex) { Log("voix (message) : " + ex.Message); }
        }
      } catch (Exception ex) { Log("voix (réception) : " + ex.GetBaseException().Message); }
      if (ws != s) return;
      bool refused = !ready;
      ws = null; ready = false;
      if (refused) {
        handle = null;   // 4.69 : reprise refusée par Gemini : avant, on la redemandait à chaque appui et la voix restait muette
        bool waiting; lock (pl) waiting = talking || pending.Count > 0;
        if (resumed && waiting && !connecting) { Log("voix : reprise refusée, nouvelle conversation"); Connect(); return; }
      }
      ReportUsage();
      State("ferme");
    }
    // consommation de la session, pour le suivi des coûts de Nox (4.69 : aussi quand c'est Gemini qui ferme)
    void ReportUsage() {
      if (tokIn <= 0 && tokOut <= 0) return;
      long a = tokIn, b = tokOut; tokIn = 0; tokOut = 0;
      try { Post("/api/voix/fin", D("entree", a, "sortie", b), 10000); } catch { }
    }

    static Dictionary<string, object> Dict(Dictionary<string, object> d, string k) { object o; return d != null && d.TryGetValue(k, out o) ? o as Dictionary<string, object> : null; }
    static string Text(Dictionary<string, object> d, string k) { object o; return d != null && d.TryGetValue(k, out o) && o != null ? Convert.ToString(o) : null; }

    void Handle(Dictionary<string, object> m) {
      if (m == null) return;
      LastActivity = DateTime.Now;
      Dictionary<string, object> u = Dict(m, "usageMetadata");
      if (u != null) {
        object a, b;
        if (u.TryGetValue("promptTokenCount", out a)) tokIn = Math.Max(tokIn, Convert.ToInt64(a));
        if (u.TryGetValue("responseTokenCount", out b)) tokOut = Math.Max(tokOut, Convert.ToInt64(b));
      }
      if (m.ContainsKey("setupComplete")) {
        ready = true;
        bool hasAudio; lock (pl) hasAudio = pending.Count > 0;
        if (talking || hasAudio) SendStart();
        if (endPending) { endPending = false; FlushPending(); if (startSent) { Send(D("realtimeInput", D("activityEnd", D()))); startSent = false; } State("reflechit"); }
        return;
      }
      Dictionary<string, object> sr = Dict(m, "sessionResumptionUpdate");
      if (sr != null && Text(sr, "newHandle") != null) { handle = Text(sr, "newHandle"); handleAt = DateTime.Now; }
      if (m.ContainsKey("goAway")) { Log("voix : Gemini demande de se reconnecter"); }
      Dictionary<string, object> tc = Dict(m, "toolCall");
      if (tc != null && tc.ContainsKey("functionCalls")) {
        object[] calls = tc["functionCalls"] as object[];
        if (calls != null) Task.Run(new Action(delegate { Tools(calls); }));
      }
      Dictionary<string, object> c = Dict(m, "serverContent");
      if (c == null) return;
      if (c.ContainsKey("interrupted")) player.Reset();
      string it = Text(Dict(c, "inputTranscription"), "text");
      if (!string.IsNullOrEmpty(it)) { heard += it; heardForTool += it; if (OnHeard != null) OnHeard(heard.Trim()); }
      string ot = Text(Dict(c, "outputTranscription"), "text");
      if (!string.IsNullOrEmpty(ot)) { said += ot; if (OnSaid != null) OnSaid(said.Trim()); State("parle"); }
      Dictionary<string, object> mt = Dict(c, "modelTurn");
      if (mt != null && mt.ContainsKey("parts")) {
        object[] parts = mt["parts"] as object[];
        if (parts != null) foreach (object p in parts) {
          Dictionary<string, object> inl = Dict(p as Dictionary<string, object>, "inlineData");
          string data = Text(inl, "data");
          if (data != null) { try { player.Play(Convert.FromBase64String(data)); } catch (Exception ex) { Log("voix (son) : " + ex.Message); } }
        }
      }
      if (c.ContainsKey("turnComplete")) {
        string done = said.Trim();
        said = ""; heard = "";
        if (OnTurnDone != null) OnTurnDone(done);
        if (closeAfter) { closeAfter = false; Task.Run(new Action(delegate { while (player.Busy) System.Threading.Thread.Sleep(200); Close(); })); }
      }
    }

    void Tools(object[] calls) {
      List<object> reps = new List<object>();
      State("reflechit");
      foreach (object o in calls) {
        Dictionary<string, object> call = o as Dictionary<string, object>;
        if (call == null) continue;
        string id = Text(call, "id"), name = Text(call, "name");
        object args; call.TryGetValue("args", out args);
        string res;
        if (name == "terminer_conversation") { closeAfter = true; res = "C'est noté : dis juste au revoir en quelques mots."; }
        else {
          try {
            Dictionary<string, object> body = D("nom", name, "arguments", args ?? D());
            if (name == "demander_jarvis") { body["entendu"] = heardForTool.Length > 2000 ? heardForTool.Substring(heardForTool.Length - 2000) : heardForTool; heardForTool = ""; }
            Dictionary<string, object> r = js.DeserializeObject(Post("/api/voix/outil", body, 120000)) as Dictionary<string, object>;
            res = Text(r, "resultat") ?? "";
          } catch (Exception ex) { res = "Erreur : " + ex.GetBaseException().Message; }
        }
        reps.Add(D("id", id, "name", name, "response", D("resultat", res)));
      }
      if (reps.Count > 0) Send(D("toolResponse", D("functionResponses", reps)));
    }

    public void Close() {
      ClientWebSocket s = ws; ws = null; ready = false;
      if (s != null) { try { s.CloseAsync(WebSocketCloseStatus.NormalClosure, "fin", System.Threading.CancellationToken.None).Wait(2000); } catch { } }
      ReportUsage();
      State("ferme");
    }
    // ferme la session après 3 minutes sans échange (comme la page /voix, la session coûte tant qu'elle est ouverte)
    public void IdleCheck() {
      if (ws != null && !talking && !connecting && (DateTime.Now - LastActivity).TotalMinutes > 3 && !player.Busy) Task.Run(new Action(Close));
    }
  }

  // ===================================================================
  //  L'application : tout l'affichage tourne ici, en code compilé
  // ===================================================================
  // ---------------- état du PC (processeur) ----------------
  public static class SysMon {
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
    static long lIdle, lKern, lUser;
    // charge du processeur en % depuis la mesure précédente, -1 si on ne sait pas
    public static double Cpu() {
      long i, k, u; double r = -1;
      if (!GetSystemTimes(out i, out k, out u)) return -1;
      long di = i - lIdle, dt = (k - lKern) + (u - lUser);   // le temps « noyau » contient le temps d'inactivité
      if (lKern != 0 && dt > 0) r = Math.Max(0, Math.Min(100, 100.0 * (dt - di) / dt));
      lIdle = i; lKern = k; lUser = u;
      return r;
    }
  }

  // Éclipse, le logo de Nox : un disque sombre devant un disque champagne. Croissant = calme, anneau = Nox a besoin de toi,
  // rotation lente = il travaille. Le foncé suit l'heure, mêmes couleurs que appli/eclipse.js du dépôt Jarvis.
  public class Eclipse {
    readonly FrameworkElement host; readonly double disc; string shown = ""; bool spinning;
    readonly GradientStop haut = new GradientStop(Colors.Black, 0), bas = new GradientStop(Colors.Black, 1);
    readonly GradientStop clair1 = new GradientStop(Clair1, 0), clair2 = new GradientStop(Clair2, 1);
    readonly SolidColorBrush fonce = new SolidColorBrush(Colors.Black);
    readonly ScaleTransform sc = new ScaleTransform(0.96, 0.96); readonly TranslateTransform tr = new TranslateTransform(); readonly RotateTransform rot = new RotateTransform();
    static readonly Color Clair1 = Color.FromRgb(0xF6, 0xEB, 0xD8), Clair2 = Color.FromRgb(0xA0, 0x8A, 0x68);
    static LinearGradientBrush Vertical(GradientStop a, GradientStop b) {
      LinearGradientBrush g = new LinearGradientBrush(); g.StartPoint = new Point(0.5, 0); g.EndPoint = new Point(0.5, 1);
      g.GradientStops.Add(a); g.GradientStops.Add(b); return g;
    }
    static Ellipse Disque(double d, Brush f) { Ellipse e = new Ellipse(); e.Width = d; e.Height = d; e.Fill = f; return e; }
    public Eclipse(Panel h, double size) {
      host = h; disc = size * 0.66;
      h.Width = size; h.Height = size; h.IsHitTestVisible = false;
      h.Clip = new EllipseGeometry(new Point(size / 2, size / 2), size / 2, size / 2);
      Grid g = new Grid(); g.Width = disc; g.Height = disc; g.HorizontalAlignment = HorizontalAlignment.Center; g.VerticalAlignment = VerticalAlignment.Center;
      g.RenderTransformOrigin = new Point(0.5, 0.5); g.RenderTransform = rot;
      Ellipse d = Disque(disc, fonce);
      TransformGroup tg = new TransformGroup(); tg.Children.Add(sc); tg.Children.Add(tr);
      d.RenderTransformOrigin = new Point(0.5, 0.5); d.RenderTransform = tg;
      g.Children.Add(Disque(disc, Vertical(clair1, clair2))); g.Children.Add(d);
      h.Children.Add(Disque(size, Vertical(haut, bas))); h.Children.Add(g);
      Heure(DateTime.Now);
    }
    static readonly int[] Bornes = { 0, 300, 420, 600, 960, 1140, 1320, 1440 };
    static readonly int[] Moments = { 0, 0, 1, 2, 2, 3, 4, 0 };   // nuit, nuit, matin, jour, jour, soir, tard, nuit
    static readonly int[][] Teintes = { new[] { 0x2B2E3B, 0x0B0C11, 0x050609 }, new[] { 0x80607A, 0x30212F, 0x1C121B }, new[] { 0x5F789F, 0x24324A, 0x141D2D },
                                        new[] { 0x9A7140, 0x3D2914, 0x241708 }, new[] { 0x54446F, 0x1D1730, 0x110D1E } };
    static Color Hex(int v) { return Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v); }
    public void Heure(DateTime now) {
      int m = now.Hour * 60 + now.Minute, i = 1;
      while (i < Bornes.Length - 1 && m > Bornes[i]) i++;
      double p = (m - Bornes[i - 1]) / (double)(Bornes[i] - Bornes[i - 1]);
      int[] a = Teintes[Moments[i - 1]], b = Teintes[Moments[i]];
      haut.Color = Fx.Mix(Hex(a[0]), Hex(b[0]), p); bas.Color = Fx.Mix(Hex(a[1]), Hex(b[1]), p); fonce.Color = Fx.Mix(Hex(a[2]), Hex(b[2]), p);
    }
    static void Va(Animatable t, DependencyProperty p, double to) {
      DoubleAnimation a = new DoubleAnimation(to, TimeSpan.FromMilliseconds(700)); a.EasingFunction = new QuinticEase { EasingMode = EasingMode.EaseOut };
      t.BeginAnimation(p, a);
    }
    // etat : « calme », « appel » (Nox a besoin de toi), « off » (introuvable) ou « panne » (injoignable)
    public void Etat(string etat, bool ouvert, bool travaille) {
      string k = etat + ouvert + travaille;
      if (k == shown) return;
      shown = k;
      bool anneau = etat == "appel";
      double s = anneau ? 0.74 : (ouvert ? 0.94 : 0.96);
      Va(sc, ScaleTransform.ScaleXProperty, s); Va(sc, ScaleTransform.ScaleYProperty, s);
      Va(tr, TranslateTransform.XProperty, anneau ? 0 : disc * (ouvert ? -0.22 : -0.15));
      Va(tr, TranslateTransform.YProperty, anneau ? 0 : disc * (ouvert ? -0.17 : -0.13));
      clair1.Color = etat == "panne" ? Hex(0xFFB3A3) : Clair1;
      clair2.Color = etat == "panne" ? Hex(0xB06A5C) : (anneau ? Clair1 : Clair2);
      host.Opacity = etat == "off" ? 0.55 : 1;
      if (travaille == spinning) return;
      spinning = travaille;
      if (travaille) {
        DoubleAnimation a = new DoubleAnimation(0, 360, TimeSpan.FromSeconds(4)); a.RepeatBehavior = RepeatBehavior.Forever;
        Timeline.SetDesiredFrameRate(a, 24);
        rot.BeginAnimation(RotateTransform.AngleProperty, a);
      } else {
        DoubleAnimation a = new DoubleAnimation(360, TimeSpan.FromMilliseconds(500)); a.EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut };
        a.FillBehavior = FillBehavior.Stop;   // 360 = 0 : le croissant finit droit
        rot.BeginAnimation(RotateTransform.AngleProperty, a);
      }
    }
  }

  public class App {
    Window win; Hashtable sync; Hashtable cfg;
    Canvas root, clipHost; Path shape, edgePath; Path[] shadows; Border galet2; Eclipse[] eclipses;
    FrameworkElement compact, toast, peek, expanded;
    FrameworkElement[] layers;
    string[] layerNames = { "Compact", "Toast", "Peek", "Expanded" };
    string layer = "Compact";
    Spring W, H, R, B;
    bool running; TimeSpan last;
    double WinW = 600, WinH = 440, Cx = 300;   // 4.60 : la fenêtre grandit avec « Agrandir la vue »
    IntPtr hwnd;
    string logPath; string lastLog = "";
    Color accentDefault, chargeColor, accent;
    SolidColorBrush accentBrush;
    // 5.0 : la forme prend le métal du sujet (dégradé haut, bas) : graphite au repos, Bureau, Maison, Finances (charte Titane)
    GradientStop metalHaut, metalBas, metal2Haut, metal2Bas; string metalKey = "", peekMetal = "graphite", toastMetal = "graphite", galet2Key = "";
    const double Bord = 5;   // espace entre le bord de l'écran et le galet
    DispatcherTimer tick, hoverTimer;
    bool expandedOn, mouseIn, typing, hiddenFs, restartPending;
    bool floating; double topTarget = 0;   // v4.46 : pilule descendue sur la barre d'adresse de Chrome
    DateTime toastUntil = DateTime.MinValue, peekUntil = DateTime.MinValue, restartAt = DateTime.MinValue;
    DateTime lastPage = DateTime.MinValue;
    string targetKey = "", trackKey = "", marqueeText = null, page = "PgNox", compactKey = "", peekKey = "";
    List<string> agendaItems = new List<string>();
    string meteoTxt = "", attendTxt = ""; int attendNb = 0;   // 4.69 : montrés dans « Maintenant »
    HashSet<string> evPeeked = new HashSet<string>();
    static readonly Color EventColor = Color.FromRgb(0xBC, 0xC8, 0xE0);   // bleu de Bureau (agenda), charte Titane
    bool dragging; DateTime lastDrag = DateTime.MinValue; string btnKey = "";
    DispatcherTimer waveTimer; double progressFrac, wavePhase, waveAmp; DateTime lastWave = DateTime.Now;
    DateTime holdUntil = DateTime.MinValue;
    bool noxUnread; string clockShown = ""; string lastSong = "";
    double compactW = 160, stickyH = 0, expNatural = 0; string expKey = ""; Size peekSize = new Size(300, 60);
    DateTime nextMeasure = DateTime.MinValue;   // 4.65 : hauteur de la vue ouverte remesurée toutes les 0,5 s
    bool firstTrack = true, eqOn = false, peekIsConfirm = false, peekIsSms = false;
    double vol = -2; bool muted = false; int battPct = 100; bool? power = null; bool lowWarned = false;
    string noxMsgId = null; bool noxSeen = false; string noxState = "";
    int noxEchecs = 0; DateTime noxEchecUntil = DateTime.MinValue;   // 4.58 : ordres que Nox n'a pas reçus
    string aplMsg = "", aplOk = "", aplLater = "", aplDone = "";   // 4.68 : alerte « Nox t'appelle » (boutons apl:… du dernier message)
    double wheelAcc = 0; int tickN = 0;
    string[] pageNames = { "PgMusic", "PgNox", "PgAgenda", "PgHouse", "PgNotifs", "PgNow" };
    System.Globalization.CultureInfo fr = System.Globalization.CultureInfo.GetCultureInfo("fr-FR");

    public App(Window w, Hashtable s, Hashtable c) {
      win = w; sync = s; cfg = c;
      logPath = Str(G(cfg, "logPath"));
      accentDefault = Rgb(Str(G(cfg, "accent")));
      chargeColor = Rgb(Str(G(cfg, "chargeColor")));
      accent = accentDefault;

      root = E<Canvas>("Root"); clipHost = E<Canvas>("ClipHost");
      shape = E<Path>("Shape"); edgePath = E<Path>("Edge"); galet2 = E<Border>("Galet2");
      shadows = new Path[] { E<Path>("Ombre1"), E<Path>("Ombre2"), E<Path>("Ombre3") };
      eclipses = new Eclipse[] { new Eclipse(E<Grid>("CEcl"), 26), new Eclipse(E<Grid>("WEcl"), 40), new Eclipse(E<Grid>("NEcl"), 40), new Eclipse(E<Grid>("PEcl"), 40) };
      compact = E<FrameworkElement>("Compact"); toast = E<FrameworkElement>("Toast");
      peek = E<FrameworkElement>("Peek"); expanded = E<FrameworkElement>("Expanded");
      layers = new FrameworkElement[] { compact, toast, peek, expanded };
      foreach (FrameworkElement l in layers) {
        TransformGroup tg = new TransformGroup();
        tg.Children.Add(new ScaleTransform(1, 1)); tg.Children.Add(new TranslateTransform(0, 0));
        l.RenderTransform = tg; l.RenderTransformOrigin = new Point(0.5, 0);
        Canvas.SetTop(l, 0);
        if (l != compact) { l.Opacity = 0; l.IsHitTestVisible = false; }
      }
      foreach (string p in pageNames) E<FrameworkElement>(p).RenderTransform = new TranslateTransform(0, 0);

      // pinceaux vivants
      accentBrush = new SolidColorBrush(accentDefault);
      foreach (string e in new[] { "Eq1", "Eq2", "Eq3", "Eq4", "Eq5", "Eq6", "Eq7", "Eq8" }) E<Shape>(e).Fill = accentBrush;
      E<Border>("EBar").Background = accentBrush;
      E<Path>("EWave").Stroke = accentBrush;
      // barre de lecture en vague (style Apple Music / Android) : redessinée ~45 fois par seconde, seulement quand on la voit
      meterTimer = new DispatcherTimer(DispatcherPriority.Render, win.Dispatcher);
      meterTimer.Interval = TimeSpan.FromMilliseconds(40);   // 25 fois par seconde
      meterTimer.Tick += delegate { Safe("son", MeterTick); };
      waveTimer = new DispatcherTimer(DispatcherPriority.Render, win.Dispatcher);
      waveTimer.Interval = TimeSpan.FromMilliseconds(22);
      waveTimer.Tick += delegate { Safe("vague", DrawWave); };
      metalHaut = new GradientStop(Metal("graphite")[0], 0); metalBas = new GradientStop(Metal("graphite")[1], 1);
      metal2Haut = new GradientStop(Metal("graphite")[0], 0); metal2Bas = new GradientStop(Metal("graphite")[1], 1);
      shape.Fill = Degrade(metalHaut, metalBas); galet2.Background = Degrade(metal2Haut, metal2Bas);
      W = new Spring(160); H = new Spring(34); R = new Spring(17); B = new Spring(0);
      Apply();

      // survol : ouverture rapide, fermeture un peu retardée
      hoverTimer = new DispatcherTimer(DispatcherPriority.Normal, win.Dispatcher);
      hoverTimer.Tick += delegate {
        hoverTimer.Stop();
        // juste après un changement de widget, la vue peut rétrécir et laisser la souris en dessous : on attend qu'elle revienne
        if (!mouseIn && expandedOn && DateTime.Now < holdUntil) { hoverTimer.Interval = TimeSpan.FromMilliseconds(150); hoverTimer.Start(); return; }
        SetExpanded(mouseIn || typing || talking);
      };
      win.MouseEnter += delegate { mouseIn = true; Hover(); };
      win.MouseLeave += delegate { mouseIn = false; Hover(); };
      win.PreviewMouseLeftButtonDown += delegate { Squish(0.97, 90); };
      win.PreviewMouseLeftButtonUp += delegate { Squish(1, 320); };

      // boutons
      Click("BPlay", delegate { Cmd(HasMedia() ? "play" : "spotify"); });
      Click("BNext", delegate { Cmd("next"); });
      Click("BLike", delegate { Safe("like", ToggleLike); });
      Click("BPrev", delegate { Cmd("prev"); });
      Click("NotifClear", delegate { notifHist.Clear(); notifRev++; notifShownRev = -1; Safe("notifications", RenderNotifs); Refresh(); });
      E<FrameworkElement>("EBarHit").MouseLeftButtonUp += SeekClick;
      E<FrameworkElement>("EPar").MouseLeftButtonUp += delegate { OpenSpotify(); };   // 5.1 : un clic sur les paroles ouvre Spotify
      galet2.MouseLeftButtonUp += delegate { if (parOn && !expandedOn) OpenSpotify(); };
      Click("BSend", delegate { SendNox(); });
      Click("BConfOk", delegate { Confirm(true); });
      Click("BConfNo", delegate { Confirm(false); });
      // 4.63 : vue « Maintenant »
      Click("BBack", delegate { GoPage("PgNow"); });
      Click("BWOk", delegate { StarAction(true); });
      Click("BWNo", delegate { StarAction(false); });
      Click("BCall", delegate { Safe("rappel", CallMe); });   // 4.68 : « Rappelle-moi » (Nox appelle le portable)
      E<FrameworkElement>("WStar").MouseLeftButtonUp += delegate { GoPage(starMode == "music" ? "PgMusic" : (starMode == "agenda" ? "PgAgenda" : "PgNox")); };
      RowClick("WRMusic", "PgMusic"); RowClick("WRAgenda", "PgAgenda"); RowClick("WRHouse", "PgHouse"); RowClick("WRNotifs", "PgNotifs");
      E<FrameworkElement>("WAsk").MouseLeftButtonUp += delegate { GoPage("PgNox"); win.Dispatcher.BeginInvoke(new Action(delegate { StartTyping(); }), DispatcherPriority.Background); };
      // micro : maintenir pour parler à Nox, relâcher pour qu'il réponde (directement dans la pilule)
      Button mic = E<Button>("BMic");
      mic.PreviewMouseLeftButtonDown += delegate(object o, MouseButtonEventArgs ev) { ev.Handled = true; TalkStart(); };
      mic.PreviewMouseLeftButtonUp += delegate(object o, MouseButtonEventArgs ev) { ev.Handled = true; TalkEnd(); };
      mic.MouseLeave += delegate { if (talking) TalkEnd(); };
      voice.OnLog = delegate(string m) { win.Dispatcher.BeginInvoke(new Action(delegate { Log(m); })); };
      voice.OnState = delegate(string st) { win.Dispatcher.BeginInvoke(new Action(delegate { VoiceState(st); })); };
      voice.OnHeard = delegate(string t) { win.Dispatcher.BeginInvoke(new Action(delegate { ShowVoiceText("Toi", t); })); };
      voice.OnSaid = delegate(string t) { win.Dispatcher.BeginInvoke(new Action(delegate { ShowVoiceText("Nox", t); })); };
      voice.OnTurnDone = delegate(string t) { win.Dispatcher.BeginInvoke(new Action(delegate { VoiceTurnDone(t); })); };
      // glisser un fichier sur la pilule : Nox propose où le ranger
      win.AllowDrop = true;
      win.DragEnter += OnDrag; win.DragOver += OnDrag; win.Drop += OnDrop;
      Click("BPeekOk", delegate { Confirm(true); peekUntil = DateTime.MinValue; Refresh(); });
      Click("BPeekNo", delegate { Confirm(false); peekUntil = DateTime.MinValue; Refresh(); });
      Click("BSmsReply", delegate { StartSmsReply(); });
      Click("BSmsX", delegate { smsNom = ""; replyOn = false; UpdateSmsReply(); Refresh(); });
      TextBox input = E<TextBox>("NInput");
      input.PreviewMouseLeftButtonDown += delegate { StartTyping(); };
      input.TextChanged += delegate { E<UIElement>("NPh").Visibility = input.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed; };
      input.KeyDown += delegate(object o, KeyEventArgs ev) {
        if (ev.Key == Key.Enter) { SendNox(); ev.Handled = true; }
        else if (ev.Key == Key.Escape) { StopTyping(); ev.Handled = true; }
      };
      win.Deactivated += delegate { if (typing) StopTyping(); };
      input.LostKeyboardFocus += delegate { if (typing) StopTyping(); };

      // menu clic droit
      ContextMenu menu = new ContextMenu();
      menu.Items.Add(new MenuItem { Header = "Dynamic Island v" + G(cfg, "version"), IsEnabled = false });
      menu.Items.Add(new MenuItem { Header = "Mises à jour automatiques (GitHub)", IsEnabled = false });
      menu.Items.Add(new Separator());
      MenuItem miCall = new MenuItem { Header = "Rappelle-moi (Nox appelle ton portable)" };   // 4.68
      miCall.Click += delegate { Safe("rappel", CallMe); };
      menu.Items.Add(miCall);
      MenuItem miBig = new MenuItem { Header = "Agrandir la vue" };
      miBig.Click += delegate { ToggleBig(miBig); };
      menu.Items.Add(miBig);
      MenuItem miLog = new MenuItem { Header = "Ouvrir le journal" };
      miLog.Click += delegate { try { System.Diagnostics.Process.Start("notepad.exe", "\"" + logPath + "\""); } catch { } };
      MenuItem miRestart = new MenuItem { Header = "Redémarrer" };
      miRestart.Click += delegate { CloseFromMenu(menu, true); };
      MenuItem miQuit = new MenuItem { Header = "Quitter" };
      miQuit.Click += delegate { CloseFromMenu(menu, false); };
      menu.Items.Add(miLog); menu.Items.Add(miRestart); menu.Items.Add(miQuit);
      win.ContextMenu = menu;

      win.SourceInitialized += delegate {
        hwnd = new WindowInteropHelper(win).Handle;
        Win.NoActivate(hwnd, true);
        HwndSource src = HwndSource.FromHwnd(hwnd);
        if (src != null) src.AddHook(WndProc);
        Log("fenêtre créée");
      };
      win.ContentRendered += delegate { Log("fenêtre affichée à l'écran"); };
      // v4.54 : écran branché / débranché → on repart de l'écran principal, CheckMonitor replace la pilule
      Microsoft.Win32.SystemEvents.DisplaySettingsChanged += delegate {
        win.Dispatcher.BeginInvoke(new Action(delegate { Safe("écrans", delegate {
          curMon = IntPtr.Zero; curWa = Rect.Empty;
          if (!floating) topTarget = WorkArea().Top;
          win.BeginAnimation(Window.TopProperty, null); Place();
        }); }));
      };
      // sortie de veille : l'affichage transparent peut se perdre (carte graphique réinitialisée) -> redémarrage propre
      Microsoft.Win32.SystemEvents.PowerModeChanged += delegate(object o, Microsoft.Win32.PowerModeChangedEventArgs ev) {
        if (ev.Mode != Microsoft.Win32.PowerModes.Resume) return;
        win.Dispatcher.BeginInvoke(new Action(delegate {
          Log("sortie de veille : redémarrage de la pilule");
          DispatcherTimer t = new DispatcherTimer(); t.Interval = TimeSpan.FromSeconds(4);
          t.Tick += delegate { t.Stop(); sync["restart"] = true; win.Close(); };
          t.Start();
        }));
      };
      win.Dispatcher.UnhandledException += delegate(object s2, DispatcherUnhandledExceptionEventArgs ue) { Log("erreur : " + ue.Exception.Message); ue.Handled = true; };
      Place();

      tick = new DispatcherTimer(DispatcherPriority.Background, win.Dispatcher);
      tick.Interval = TimeSpan.FromMilliseconds(100);
      tick.Tick += delegate { Safe("cycle", Tick); };
      UpdateBattery(); Safe("maison", delegate { UpdateHouse(null); }); ShowPage("PgNox", 0);
      tick.Start();
      Log("interface prête (code compilé)");
    }

    // ---------------- métaux de la charte Titane ----------------
    static LinearGradientBrush Degrade(GradientStop a, GradientStop b) {
      LinearGradientBrush g = new LinearGradientBrush(); g.StartPoint = new Point(0.5, 0); g.EndPoint = new Point(0.5, 1);
      g.GradientStops.Add(a); g.GradientStops.Add(b); return g;
    }
    Color[] Metal(string nom) {
      if (nom == "bureau") return new[] { Rgb("#5E6A85"), Rgb("#465069") };
      if (nom == "maison") return new[] { Rgb("#7A6442"), Rgb("#5F4C2E") };
      if (nom == "finances") return new[] { Rgb("#54736A"), Rgb("#3E574D") };
      Color h = Rgb("#3A3B43"), b = Rgb("#222328");
      if (nom == "pochette") return new[] { Fx.Mix(h, accent, 0.36), Fx.Mix(b, accent, 0.2) };   // teinté par la pochette
      return new[] { h, b };
    }
    void SetMetal(string nom) {
      string k = nom == "pochette" ? nom + accent : nom;
      if (k == metalKey) return;
      metalKey = k;
      Color[] c = Metal(nom);
      AnimColor(metalHaut, GradientStop.ColorProperty, c[0], 420); AnimColor(metalBas, GradientStop.ColorProperty, c[1], 420);
    }

    // ---------------- utilitaires ----------------
    T E<T>(string n) where T : class {
      object o = win.FindName(n);
      if (o == null) throw new Exception("élément introuvable : " + n);
      return (T)o;
    }
    void Click(string n, RoutedEventHandler h) { E<Button>(n).Click += h; }
    static Color Rgb(string hex) { return (Color)ColorConverter.ConvertFromString(hex); }
    static SolidColorBrush Br(string hex) { SolidColorBrush b = new SolidColorBrush(Rgb(hex)); b.Freeze(); return b; }
    static SolidColorBrush Br(Color c) { SolidColorBrush b = new SolidColorBrush(c); b.Freeze(); return b; }
    // menu : on le referme d'abord, puis on ferme la fenêtre une fois le menu disparu
    void CloseFromMenu(ContextMenu menu, bool restart) {
      menu.IsOpen = false;
      win.Dispatcher.BeginInvoke(DispatcherPriority.Background, new Action(delegate {
        if (restart) sync["restart"] = true;
        win.Hide(); win.Close();
      }));
    }
    public void Log(string m) {
      if (m == lastLog) return; lastLog = m;
      try { System.IO.File.AppendAllText(logPath, DateTime.Now.ToString("HH:mm:ss") + " UI  " + m + Environment.NewLine, System.Text.Encoding.UTF8); } catch { }
    }
    void Safe(string what, Action a) { try { a(); } catch (Exception ex) { Log(what + " : " + ex.Message); } }
    static object U(object o) { PSObject p = o as PSObject; return p != null ? p.BaseObject : o; }
    static object G(Hashtable h, string k) { return h == null ? null : U(h[k]); }
    static string Str(object o) { return o == null ? "" : o.ToString(); }
    static bool Bool(object o) { o = U(o); return o is bool && (bool)o; }
    static double Num(object o) { o = U(o); try { return o == null ? 0 : Convert.ToDouble(o); } catch { return 0; } }

    static void Anim(Animatable target, DependencyProperty p, double to, int ms, int delay, IEasingFunction ease) {
      DoubleAnimation a = new DoubleAnimation(to, TimeSpan.FromMilliseconds(ms));
      if (delay > 0) a.BeginTime = TimeSpan.FromMilliseconds(delay);
      a.EasingFunction = ease ?? new CubicEase { EasingMode = EasingMode.EaseOut };
      target.BeginAnimation(p, a);
    }
    static void Anim(UIElement target, DependencyProperty p, double to, int ms, int delay, IEasingFunction ease) {
      DoubleAnimation a = new DoubleAnimation(to, TimeSpan.FromMilliseconds(ms));
      if (delay > 0) a.BeginTime = TimeSpan.FromMilliseconds(delay);
      a.EasingFunction = ease ?? new CubicEase { EasingMode = EasingMode.EaseOut };
      target.BeginAnimation(p, a);
    }
    static IEasingFunction Quint() { return new QuinticEase { EasingMode = EasingMode.EaseOut }; }
    static IEasingFunction Back(double amp) { return new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = amp }; }
    static void AnimColor(Animatable target, DependencyProperty p, Color to, int ms) {
      ColorAnimation a = new ColorAnimation(to, TimeSpan.FromMilliseconds(ms));
      a.EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut };
      target.BeginAnimation(p, a);
    }

    // v4.54 (demande de Mathis) : avec un 2e écran, la pilule suit la fenêtre active (haut de son écran)
    Rect curWa = Rect.Empty; IntPtr curMon = IntPtr.Zero;
    Rect WorkArea() { return curWa.IsEmpty ? SystemParameters.WorkArea : curWa; }
    void CheckMonitor() {
      if (hwnd == IntPtr.Zero || !Bool(G(cfg, "followScreen"))) return;
      if (expandedOn || typing || talking || mouseIn) return;   // jamais pendant qu'on s'en sert
      IntPtr m; Win.RECT w;
      if (!Win.ForegroundMonitor(hwnd, out m, out w) || m == curMon) return;
      double sx = 1, sy = 1;
      PresentationSource ps = PresentationSource.FromVisual(win);
      if (ps != null && ps.CompositionTarget != null) { Matrix mx = ps.CompositionTarget.TransformToDevice; sx = mx.M11; sy = mx.M22; }
      Rect wa = new Rect(w.L / sx, w.T / sy, Math.Max(1, (w.R - w.L) / sx), Math.Max(1, (w.B - w.T) / sy));
      bool first = curMon == IntPtr.Zero;
      curMon = m;
      Rect prim = SystemParameters.WorkArea;
      curWa = (Math.Abs(wa.Left - prim.Left) < 2 && Math.Abs(wa.Top - prim.Top) < 2 && Math.Abs(wa.Width - prim.Width) < 2) ? Rect.Empty : wa;
      if (!floating) topTarget = WorkArea().Top;
      win.BeginAnimation(Window.TopProperty, null);
      Place();
      if (!first && !hiddenFs) { root.BeginAnimation(UIElement.OpacityProperty, null); root.Opacity = 0; Anim(root, UIElement.OpacityProperty, 1, 260, 0, null); }
      Log("écran : " + (curWa.IsEmpty ? "principal" : string.Format("{0:0},{1:0} {2:0}x{3:0}", wa.Left, wa.Top, wa.Width, wa.Height)));
    }
    // 5.2 (demande de Mathis) : Sillon devant : la pilule se range en haut à gauche, dans sa barre de titre, pour laisser son menu libre
    bool sillon; double sillonLeft; DateTime slideUntil = DateTime.MinValue;
    double LeftTarget() {
      Rect wa = WorkArea();
      return sillon ? sillonLeft + (big ? 388 : 268) - win.Width / 2 : wa.Left + (wa.Width - win.Width) / 2;
    }
    void Place() {
      win.BeginAnimation(Window.LeftProperty, null);
      win.Left = LeftTarget();
      win.Top = topTarget - (floating ? Bord : 0);   // sur la barre d'adresse, le galet garde sa hauteur exacte
    }

    // v4.46 (demande de Mathis) : Chrome / Edge au premier plan sous la pilule → elle descend sur la barre d'adresse,
    // juste sous les onglets ; elle remonte dès qu'on quitte Chrome.
    void CheckBrowser() {
      if (hwnd == IntPtr.Zero) return;
      bool want = false, si = false; double top = WorkArea().Top, siLeft = 0;
      Rect zone = Rect.Empty;
      if (Bool(G(cfg, "chromeShift")) && !hiddenFs) {
        double sx = 1, sy = 1;
        PresentationSource ps = PresentationSource.FromVisual(win);
        if (ps != null && ps.CompositionTarget != null) { Matrix mx = ps.CompositionTarget.TransformToDevice; sx = mx.M11; sy = mx.M22; }
        Rect wa = WorkArea();
        int px = (int)Math.Round((wa.Left + wa.Width / 2) * sx), py = (int)Math.Round((wa.Top + 17) * sy);
        int t; bool zoomed, ecoute; Win.RECT rs;
        if (Win.SillonUnder(px, py, out rs, out ecoute)) {
          want = si = true; siLeft = Math.Max(wa.Left, rs.L / sx); top = Math.Max(wa.Top, rs.T / sy) + 2;
          double bas = Math.Min(wa.Bottom, rs.B / sy), droite = Math.Min(wa.Right, rs.R / sx);
          // bande libre de l'écran Écoute, entre le compteur de temps et « Après ce titre »
          if (ecoute && droite - siLeft >= 1000 && bas - top >= 738) zone = new Rect(siLeft + 44, bas - 260, droite - siLeft - 204, 110);
        } else if (Win.BrowserUnder(hwnd, px, py, out t, out zoomed)) {
          double off = Num(G(cfg, "chromeOffset")); if (off <= 0) off = 46;
          double winTop = zoomed ? wa.Top : Math.Max(wa.Top, t / sy);
          want = true; top = winTop + off + (zoomed ? 0 : 8);
        }
      }
      grandZone = zone;
      if (si != sillon || (si && Math.Abs(siLeft - sillonLeft) > 0.5)) {
        if (expandedOn || typing || talking || Win.IsForeground(hwnd)) return;   // jamais de côté pendant qu'on s'en sert
        sillon = si; sillonLeft = siLeft; slideUntil = DateTime.Now.AddMilliseconds(400);
        DoubleAnimation g = new DoubleAnimation(LeftTarget(), TimeSpan.FromMilliseconds(260));
        g.EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut };
        win.BeginAnimation(Window.LeftProperty, g);
      }
      if (want == floating && Math.Abs(top - topTarget) < 0.5) return;
      floating = want; topTarget = top;
      DoubleAnimation a = new DoubleAnimation(topTarget - (floating ? Bord : 0), TimeSpan.FromMilliseconds(260));
      a.EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut };
      win.BeginAnimation(Window.TopProperty, a);
      Vis("TopHit", !floating);   // la bande entre le bord et le galet ne doit pas gêner les onglets
      Apply();
    }

    // ---------------- forme (ressorts, image par image) ----------------
    void MorphTo(double w, double h, double r, double resp, double damp) {
      W.Target = w; H.Target = h; R.Target = r;
      W.Response = resp; H.Response = resp * 1.06; R.Response = resp;
      W.Damping = damp; H.Damping = damp; R.Damping = Math.Min(1, damp + 0.1);
      StartFrames();
    }
    void Galet2To(double s) { B.Target = s; B.Response = s > 0 ? 0.5 : 0.3; B.Damping = s > 0 ? 0.74 : 1; StartFrames(); }
    void StartFrames() { if (!running) { running = true; last = TimeSpan.Zero; CompositionTarget.Rendering += OnFrame; } }
    void OnFrame(object s, EventArgs e) {
      RenderingEventArgs re = e as RenderingEventArgs;
      double dt = 1.0 / 60;
      if (re != null) {
        if (re.RenderingTime == last) return;   // même image, déjà calculée
        if (last != TimeSpan.Zero) dt = (re.RenderingTime - last).TotalSeconds;
        last = re.RenderingTime;
      }
      if (dt <= 0) return;
      if (dt > 0.034) dt = 0.034;
      int n = (int)Math.Ceiling(dt / 0.004); double st = dt / n;
      for (int i = 0; i < n; i++) { W.Step(st); H.Step(st); R.Step(st); B.Step(st); }
      if (W.Settled && H.Settled && R.Settled && B.Settled) {
        W.Snap(); H.Snap(); R.Snap(); B.Snap();
        CompositionTarget.Rendering -= OnFrame; running = false;
      }
      Apply();
    }
    void Apply() {
      double w = Math.Max(24, W.Value), h = Math.Max(20, H.Value), r = Math.Max(0, R.Value);
      // le second galet (musique) sort du premier ; l'ensemble reste centré
      double b = Math.Max(0, B.Value), ecart = 6 * Math.Min(1, b / 34);
      double d = -(b + ecart) / 2, x = Cx - w / 2;
      shape.Data = Fx.Galet(x + d, 0, w, h, r);
      edgePath.Data = Fx.Galet(x + d + 0.5, 0.5, w - 1, h - 1, r - 0.5);
      clipHost.Clip = Fx.Galet(x, 0, w, h, r);
      ((TranslateTransform)clipHost.RenderTransform).X = d;
      double x2 = x + d + w + ecart;
      galet2.Width = b; Canvas.SetLeft(galet2, x2);
      galet2.Opacity = Math.Max(0, Math.Min(1, (b - 12) / 60));
      galet2.Visibility = b < 1 ? Visibility.Collapsed : Visibility.Visible;
      // ombre douce : trois contours translucides (moins lourd qu'un vrai flou sur une fenêtre transparente)
      double[] bords = { 1, 4, 8 };
      for (int i = 0; i < 3; i++) {
        double e = bords[i], bas = 2 + i;
        Geometry o = Fx.Galet(x + d - e, bas - e * 0.6, w + 2 * e, h + e * 1.6, r + e);
        if (b >= 34) {
          GeometryGroup g = new GeometryGroup(); g.FillRule = FillRule.Nonzero;
          g.Children.Add(o); g.Children.Add(Fx.Galet(x2 - e, bas - e * 0.6, b + 2 * e, 34 + e * 1.6, 17 + e)); g.Freeze(); o = g;
        }
        shadows[i].Data = o;
      }
      Rectangle hit = E<Rectangle>("TopHit"); hit.Width = w; Canvas.SetLeft(hit, x + d);
    }
    void Squish(double s, int ms) {
      ScaleTransform st = (ScaleTransform)root.RenderTransform;
      IEasingFunction e = s < 1 ? null : Back(0.4);
      Anim(st, ScaleTransform.ScaleXProperty, s, ms, 0, e);
      Anim(st, ScaleTransform.ScaleYProperty, s, ms, 0, e);
    }

    // ---------------- couches ----------------
    void ShowLayer(string name, double width) {
      for (int i = 0; i < layers.Length; i++) {
        FrameworkElement l = layers[i];
        bool on = layerNames[i] == name;
        if (on && !double.IsNaN(width)) { l.Width = width; Canvas.SetLeft(l, Cx - width / 2); }
      }
      if (name == layer) return;
      layer = name;
      for (int i = 0; i < layers.Length; i++) {
        FrameworkElement l = layers[i];
        bool on = layerNames[i] == name;
        ScaleTransform sc = (ScaleTransform)((TransformGroup)l.RenderTransform).Children[0];
        l.IsHitTestVisible = on;
        if (on) {
          l.BeginAnimation(UIElement.OpacityProperty, null); l.Opacity = 0;
          sc.BeginAnimation(ScaleTransform.ScaleXProperty, null); sc.BeginAnimation(ScaleTransform.ScaleYProperty, null);
          sc.ScaleX = 0.9; sc.ScaleY = 0.9;
          Anim(l, UIElement.OpacityProperty, 1, 200, 45, null);
          // passe du flou au net en même temps que la forme grandit, puis l'effet est retiré (aucun coût ensuite)
          BlurEffect blur = new BlurEffect(); blur.Radius = 7; blur.RenderingBias = RenderingBias.Performance;
          l.Effect = blur;
          DoubleAnimation ba = new DoubleAnimation(0, TimeSpan.FromMilliseconds(240));
          ba.BeginTime = TimeSpan.FromMilliseconds(30);
          ba.EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut };
          FrameworkElement target = l;
          ba.Completed += delegate { if (target.Effect == blur) target.Effect = null; };
          blur.BeginAnimation(BlurEffect.RadiusProperty, ba);
          Anim(sc, ScaleTransform.ScaleXProperty, 1, 420, 20, Back(0.35));
          Anim(sc, ScaleTransform.ScaleYProperty, 1, 420, 20, Back(0.35));
        } else {
          Anim(l, UIElement.OpacityProperty, 0, 90, 0, null);
          Anim(sc, ScaleTransform.ScaleXProperty, 0.95, 120, 0, null);
          Anim(sc, ScaleTransform.ScaleYProperty, 0.95, 120, 0, null);
        }
      }
    }
    Size Natural(FrameworkElement el, double width) {
      el.Width = width;
      el.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
      return el.DesiredSize;
    }

    // ---------------- survol / clavier ----------------
    void Hover() {
      hoverTimer.Stop();
      bool want = mouseIn || typing || talking;
      if (want == expandedOn) return;
      hoverTimer.Interval = TimeSpan.FromMilliseconds(want ? (floating && !typing && !talking ? 450 : 60) : 220);   // sur la barre d'adresse : pas d'ouverture au simple passage de la souris
      hoverTimer.Start();
    }
    void SetExpanded(bool on) {
      if (on == expandedOn) return;
      expandedOn = on;
      if (!on) { stickyH = 0; expKey = ""; sync["houseWanted"] = false; }
      if (on) {
        bool playing = Playing();
        if (DateTime.Now < peekUntil && (peekIsConfirm || E<TextBlock>("PApp").Text == "Nox" || peekIsSms)) { peekUntil = DateTime.MinValue; ShowPage("PgNox", 0); }
        else ShowPage(galet2.IsMouseOver ? "PgMusic" : "PgNow", 0);   // 4.63 : on ouvre sur « Maintenant » ; 5.0 : le galet de la musique ouvre la musique
      }
      bool fly = on && (page == "PgMusic" || page == "PgNow") && Playing() && layer == "Compact";
      Refresh();
      if (fly) Safe("pochette", FlyArt);
    }

    // la petite pochette glisse et grandit jusqu'à sa place dans la vue ouverte
    void FlyArt() {
      Border from = E<Border>("CArtBox"), to = E<Border>(page == "PgNow" ? "WArt" : "EArtBox"), fl = E<Border>("Flyer");
      if (from.Visibility != Visibility.Visible || !(from.Background is ImageBrush) || to.Visibility != Visibility.Visible) return;
      expanded.UpdateLayout();
      Point a = from.TranslatePoint(new Point(0, 0), root), b = to.TranslatePoint(new Point(0, 0), expanded);
      double ax = a.X, ay = a.Y, bx = Canvas.GetLeft(expanded) + b.X, by = b.Y;
      if (double.IsNaN(ax) || double.IsNaN(bx)) return;
      fl.Background = from.Background;
      fl.Visibility = Visibility.Visible;
      to.BeginAnimation(UIElement.OpacityProperty, null); to.Opacity = 0;
      IEasingFunction e = new QuinticEase { EasingMode = EasingMode.EaseOut };
      int ms = 420;
      DoubleAnimation ml = new DoubleAnimation(ax, bx, TimeSpan.FromMilliseconds(ms)); ml.EasingFunction = e;
      DoubleAnimation mt = new DoubleAnimation(ay, by, TimeSpan.FromMilliseconds(ms)); mt.EasingFunction = e;
      DoubleAnimation mw = new DoubleAnimation(from.ActualWidth, to.ActualWidth, TimeSpan.FromMilliseconds(ms)); mw.EasingFunction = e;
      DoubleAnimation mh = new DoubleAnimation(from.ActualHeight, to.ActualHeight, TimeSpan.FromMilliseconds(ms)); mh.EasingFunction = e;
      mw.Completed += delegate {
        fl.Visibility = Visibility.Collapsed;
        fl.BeginAnimation(Canvas.LeftProperty, null); fl.BeginAnimation(Canvas.TopProperty, null);
        fl.BeginAnimation(FrameworkElement.WidthProperty, null); fl.BeginAnimation(FrameworkElement.HeightProperty, null);
        to.Opacity = 1;
      };
      fl.BeginAnimation(Canvas.LeftProperty, ml); fl.BeginAnimation(Canvas.TopProperty, mt);
      fl.BeginAnimation(FrameworkElement.WidthProperty, mw); fl.BeginAnimation(FrameworkElement.HeightProperty, mh);
    }
    void StartTyping() {
      if (typing) return;
      typing = true;
      Win.NoActivate(hwnd, false);
      win.Activate(); Win.SetForegroundWindow(hwnd);
      E<TextBox>("NInput").Focus();
      Hover();
    }
    void StopTyping() {
      if (!typing) return;
      typing = false;
      if (replyOn && E<TextBox>("NInput").Text.Trim().Length == 0) { replyOn = false; UpdateSmsReply(); }   // rien tapé : on revient à Nox
      Keyboard.ClearFocus();
      Win.NoActivate(hwnd, true);
      Hover();
    }

    IntPtr WndProc(IntPtr h, int msg, IntPtr wParam, IntPtr lParam, ref bool handled) {
      if (msg == 0x020A || msg == 0x020E) {   // molette verticale / horizontale (pavé tactile)
        if (expandedOn) {
          int delta = (short)((wParam.ToInt64() >> 16) & 0xFFFF);
          double d = msg == 0x020A ? -delta : delta;   // vers le bas ou vers la droite = page suivante
          wheelAcc += d;
          if ((DateTime.Now - lastPage).TotalMilliseconds > 380 && Math.Abs(wheelAcc) >= 100) {
            NextPage(wheelAcc > 0 ? 1 : -1);
            wheelAcc = 0; lastPage = DateTime.Now;
          }
          if ((DateTime.Now - lastPage).TotalMilliseconds <= 380) wheelAcc = 0;
          handled = true;
        }
      }
      return IntPtr.Zero;
    }

    // ---------------- pages ----------------
    List<string> PageList() {
      List<string> l = new List<string>();
      // 4.63 : « Maintenant » d'abord (plus d'onglets) ; Raccourcis et état du PC retirés, Notifs gardé (choix de Mathis)
      l.Add("PgNow"); l.Add("PgAgenda"); l.Add("PgMusic"); l.Add("PgNox"); l.Add("PgHouse"); l.Add("PgNotifs");
      return l;
    }
    // ---------------- 4.63 : vue « Maintenant » (une vedette, quelques lignes, comme l'accueil de Nox) ----------------
    string starMode = "", vueKey = "", wConfDone = "";
    void RowClick(string row, string target) {
      Border b = E<Border>(row);
      b.MouseEnter += delegate { Anim(b, UIElement.OpacityProperty, 0.86, 120, 0, null); };
      b.MouseLeave += delegate { Anim(b, UIElement.OpacityProperty, 1, 160, 0, null); };
      b.MouseLeftButtonUp += delegate { GoPage(target); };
    }
    void StarAction(bool yes) {
      if (starMode == "conf") {
        Hashtable n = G(sync, "nox") as Hashtable;
        Hashtable conf = n == null ? null : G(n, "confirm") as Hashtable;
        if (Confirm(yes)) wConfDone = Str(G(conf, "jeton"));   // la vedette passe à autre chose sans attendre Nox
      } else if (starMode == "sms") {
        if (yes) StartSmsReply();
        else { smsNom = ""; replyOn = false; UpdateSmsReply(); }
      } else if (starMode == "appel") {   // 4.68 : « C'est bon » arrête la chaîne, « Dans une heure » la repousse
        string act = yes ? aplOk : aplLater;
        bool parti = act.Length == 0 || aplMsg.Length == 0 || NoxCmd("bouton:" + aplMsg + "\u001f" + act);
        if (parti) { aplDone = aplMsg; aplMsg = ""; }
      }
      vueKey = "";
      Refresh();
    }
    // rendez-vous d'aujourd'hui (« 14:30 · Dentiste ») dans les « within » minutes, sans notification
    bool SoonEvent(DateTime now, double within, out string title, out double minutes) {
      title = ""; minutes = 0;
      foreach (string it in agendaItems) {
        System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(it, @"^(\d{1,2}):(\d{2}) · (.+)$");
        if (!m.Success) continue;
        DateTime t = now.Date.AddHours(int.Parse(m.Groups[1].Value)).AddMinutes(int.Parse(m.Groups[2].Value));
        double mins = (t - now).TotalMinutes;
        if (mins > within || mins < -5) continue;
        title = m.Groups[3].Value; minutes = Math.Max(0, mins);
        return true;
      }
      return false;
    }
    void UpdateVue() {
      DateTime now = DateTime.Now;
      Hashtable n = G(sync, "nox") as Hashtable;
      Hashtable conf = n == null ? null : G(n, "confirm") as Hashtable;
      string mode, kicker, title, sub = "", ok = "Confirmer", no = "Annuler";
      bool art = false, btns = false;
      string evTitle; double evMin;
      bool sms = E<UIElement>("NSms").Visibility == Visibility.Visible && !replyOn;
      // la vedette, par ordre de priorité : accord demandé, SMS, rendez-vous proche, musique, réponse de Nox, rien
      if (aplMsg.Length > 0) {   // 4.68 : alerte « Nox t'appelle » : la raison et ses boutons, avant tout le reste
        mode = "appel"; kicker = "Nox t'appelle"; title = E<TextBlock>("NLast").Text.Replace("\r", " ").Replace("\n", " ").Replace("**", ""); btns = true;
        ok = "C'est bon"; no = aplLater.Length > 0 ? "Dans une heure" : "Fermer";
      } else if (conf != null && Str(G(conf, "jeton")) != wConfDone) {
        mode = "conf"; kicker = "Nox attend ton accord"; title = Str(G(conf, "description")); btns = true;
      } else if (sms) {
        mode = "sms"; kicker = E<TextBlock>("NSmsWho").Text; title = E<TextBlock>("NSmsText").Text; btns = true; ok = "Répondre"; no = "Ignorer";
      } else if (SoonEvent(now, 120, out evTitle, out evMin)) {
        mode = "agenda"; kicker = "Prochain rendez-vous"; title = evTitle;
        sub = evMin < 1 ? "C'est maintenant" : (evMin < 60 ? "Dans " + (int)Math.Ceiling(evMin) + " min" : "Dans " + (int)(evMin / 60) + " h " + ((int)evMin % 60).ToString("00"));
      } else if (HasMedia()) {
        mode = "music"; kicker = Playing() ? "En cours" : "En pause"; title = E<TextBlock>("ETitle").Text; sub = E<TextBlock>("EArtist").Text; art = true;
      } else if (noxUnread && E<TextBlock>("NLast").Text.Length > 0) {
        mode = "nox"; kicker = "Nox t'a répondu"; title = E<TextBlock>("NLast").Text.Replace("\r", " ").Replace("\n", " ").Replace("**", "");
      } else {
        mode = "idle"; kicker = "Nox"; title = "Rien à signaler."; sub = meteoTxt.Length > 0 ? meteoTxt : "Je veille.";
        if (attendNb > 0) {   // 4.69 : la première chose qui t'attend (même liste que le widget de l'appli)
          kicker = "Ce qui t'attend"; title = attendTxt;
          if (attendNb > 1) sub = "et " + (attendNb - 1) + (attendNb > 2 ? " autres" : " autre") + (meteoTxt.Length > 0 ? "  ·  " + meteoTxt : "");
        }
      }
      // les lignes
      string music = HasMedia() ? (Playing() ? "" : "En pause · ") + E<TextBlock>("ETitle").Text : "Rien en cours";
      string agenda = agendaItems.Count > 0 ? agendaItems[0] : "Rien d'autre aujourd'hui";
      string hs = E<TextBlock>("HSummary").Text;
      bool lit = hs.Length > 0 && !hs.StartsWith("0 ");
      string house = hs.Length == 0 ? "Maison, en attente de Nox" : (lit ? "Maison, " + hs.Replace(" / ", " sur ") : "Maison, tout est éteint");
      string notifs = notifHist.Count == 0 ? "Notifs" : notifHist.Count + (notifHist.Count > 1 ? " notifs" : " notif");
      string key = mode + "|" + kicker + "|" + title + "|" + sub + "|" + ok + "|" + music + "|" + agenda + "|" + house + "|" + notifs;
      if (key == vueKey) return;
      vueKey = key; starMode = mode;
      E<TextBlock>("WKicker").Text = kicker;
      E<TextBlock>("WKicker").Foreground = (mode == "conf" || mode == "appel") ? Br("#F3DDB4") : (mode == "agenda" ? Br("#BCC8E0") : Br("#B8B8C2"));   // champagne = à toi d'agir ; bleu = Bureau (agenda)
      E<TextBlock>("WTitle").Text = title;
      E<TextBlock>("WSub").Text = sub; Vis("WSub", sub.Length > 0);
      Vis("WBtns", btns); E<TextBlock>("BWOkTxt").Text = ok; E<TextBlock>("BWNoTxt").Text = no;
      Vis("WArt", art); Vis("WEcl", !art);
      if (art) E<Border>("WArt").Background = E<Border>("EArtBox").Background;
      E<TextBlock>("WLMusic").Text = music;
      E<TextBlock>("WLAgenda").Text = agenda;
      E<TextBlock>("WLHouse").Text = house;
      E<TextBlock>("WLNotifs").Text = notifs;
      Vis("WRMusic", mode != "music"); Vis("WRAgenda", mode != "agenda");   // pas de ligne qui répète la vedette
    }

    void GoPage(string p) {
      List<string> l = PageList();
      int a = l.IndexOf(page), b = l.IndexOf(p);
      if (b < 0 || p == page) return;
      ShowPage(p, b > a ? 1 : -1);
      Refresh();
    }
    void NextPage(int dir) {
      List<string> l = PageList();
      int i = Math.Max(0, l.IndexOf(page)), j = i + dir;
      if (j < 0 || j >= l.Count) {   // petit rebond en bout de liste
        TranslateTransform t = (TranslateTransform)E<FrameworkElement>(page).RenderTransform;
        t.BeginAnimation(TranslateTransform.XProperty, null); t.X = -10 * dir;
        Anim(t, TranslateTransform.XProperty, 0, 320, 0, Back(0.6));
        return;
      }
      ShowPage(l[j], dir);
      Refresh();
    }
    void ShowPage(string name, int dir) {
      Vis("BBack", name != "PgNow");
      foreach (string p in pageNames) {
        FrameworkElement el = E<FrameworkElement>(p);
        if (p == name) {
          el.Visibility = Visibility.Visible;
          if (dir != 0) {
            TranslateTransform t = (TranslateTransform)el.RenderTransform;
            t.BeginAnimation(TranslateTransform.XProperty, null); t.X = 40 * dir;
            Anim(t, TranslateTransform.XProperty, 0, 380, 0, Quint());
            el.BeginAnimation(UIElement.OpacityProperty, null); el.Opacity = 0;
            Anim(el, UIElement.OpacityProperty, 1, 220, 0, null);
          }
        } else el.Visibility = Visibility.Collapsed;
      }
      if (name != page && expandedOn) holdUntil = DateTime.Now.AddMilliseconds(1600);
      page = name;
      if (name == "PgNox" && expandedOn) noxUnread = false;
      if (name == "PgNotifs") { notifShownRev = -1; Safe("notifications", RenderNotifs); }
      sync["houseWanted"] = (name == "PgHouse" || name == "PgNow") && expandedOn;   // 5.0 : les pièces sont aussi sur « Maintenant »
    }

    // ---------------- données ----------------
    Hashtable Media() { return G(sync, "media") as Hashtable; }
    bool HasMedia() { return Media() != null; }
    bool Playing() { return HasMedia() && Bool(G(sync, "playing")); }
    void Cmd(string c) {
      System.Collections.Concurrent.ConcurrentQueue<string> q = G(sync, "cmds") as System.Collections.Concurrent.ConcurrentQueue<string>;
      if (q != null) q.Enqueue(c); else Log("file de commandes introuvable");
    }
    // 4.69 : Nox injoignable, rien n'est mis de côté (avant, l'ordre pouvait partir bien plus tard) ; rend faux et le dit
    bool NoxCmd(string c) {
      Hashtable n = G(sync, "nox") as Hashtable;
      if (n == null || !Bool(G(n, "ok"))) {
        noxEchecUntil = DateTime.Now.AddSeconds(8);
        E<TextBlock>("NLast").Text = "Non envoyé : Nox est injoignable";
        Vis("NLastBox", true);
        ShowPeek(null, "\uE783", "#1B1B1F", "#FFB3A3", "Nox", "Nox est injoignable", "Rien n'est parti. Vérifie que Tailscale est lancé.", 5000, false);
        return false;
      }
      System.Collections.Concurrent.ConcurrentQueue<string> q = G(sync, "noxcmds") as System.Collections.Concurrent.ConcurrentQueue<string>;
      if (q == null) { Log("file Nox introuvable"); return false; }
      q.Enqueue(c); return true;
    }

    void Tick() {
      Safe("voix", delegate {
        voice.IdleCheck();
        // musique remise après la réponse de Nox (si c'est la voix qui l'avait mise en pause)
        if (musicPausedByVoice && !talking && !voice.Speaking && DateTime.Now > resumeMusicAt && voiceState != "reflechit") {
          musicPausedByVoice = false;
          if (!Playing()) Cmd("play");
        }
      });
      tickN++;
      DateTime now = DateTime.Now;
      if (tickN % 60 == 0) Audio.Reset();
      Safe("volume", UpdateVolume);
      Safe("musique", UpdateMedia);
      Safe("like", LikeTick);
      Safe("notifications", NotifTick);
      if (expandedOn && page == "PgNotifs" && (notifShownRev != notifRev || tickN % 300 == 0)) { notifShownRev = -1; Safe("notifications", RenderNotifs); }
      if (dragging && (now - lastDrag).TotalMilliseconds > 450) { dragging = false; peekUntil = DateTime.MinValue; }
      if (tickN % 10 == 3) Safe("appareils", WatchDevices);
      if (tickN % 3 == 2) { Safe("écran", CheckMonitor); Safe("chrome", CheckBrowser); }
      if (tickN % 50 == 25) Safe("premier plan", delegate { Win.KeepTop(hwnd); });
      if (tickN % 20 == 7) Safe("état du PC", PollSys);
      if (tickN % 10 == 1) {
        Safe("batterie", UpdateBattery);
        Safe("nox", UpdateNox);
        Safe("réponse SMS", UpdateSmsReply);
        Safe("plein écran", CheckFullscreen);
        if (now > slideUntil && Math.Abs(win.Left - LeftTarget()) > 1) Place();
      }
      if (G(sync, "updated") != null && !restartPending) {
        restartPending = true; restartAt = now.AddSeconds(4);
        ShowPeek(null, "", "#1B1B1F", Str(G(cfg, "chargeColor")), "Dynamic Island", "Mise à jour v" + Str(G(sync, "updated")), "Redémarrage…", 4000, false);
      }
      if (restartPending && now >= restartAt && !expandedOn && !typing) { sync["restart"] = true; win.Close(); return; }
      if (tickN == 30 || tickN % 3000 == 0)
        Log(string.Format("diag : couche={0} page={1} forme={2:0}x{3:0} musique={4} nox={5}", layer, page, W.Value, H.Value, HasMedia(), noxState));
      Refresh();
    }

    // ---------------- état -> forme ----------------
    void Refresh() {
      DateTime now = DateTime.Now;
      bool hasMedia = HasMedia(), playing = Playing();
      string clock = now.ToString("HH:mm");
      string evTitle = ""; double evMin = 0;
      bool ev = !expandedOn && now >= toastUntil && now >= peekUntil && NextEvent(now, out evTitle, out evMin);
      if (clock + ev != clockShown) {   // au repos : l'heure, puis la date (« 20:35  mer 4 nov ») ; un rendez-vous proche prend la place de la date
        clockShown = clock + ev;
        string d = now.ToString("ddd d MMM", fr).Replace(".", "");
        TextBlock cc = E<TextBlock>("CClock");
        cc.Inlines.Clear();
        cc.Inlines.Add(new System.Windows.Documents.Run(clock));
        if (!ev) {
          System.Windows.Documents.Run rd = new System.Windows.Documents.Run("   " + d);
          rd.Foreground = Br("#C4C5CE"); rd.FontSize = 12.5; rd.FontFamily = E<TextBlock>("CEvent").FontFamily;
          cc.Inlines.Add(rd);
        }
        E<TextBlock>("WClock").Text = clock; E<TextBlock>("WDate").Text = d;
        foreach (Eclipse ec in eclipses) ec.Heure(now);
      }

      double w, h, r, resp, damp, g2 = 0; string metal = "graphite", name;
      if (expandedOn) {
        name = "Expanded";
        List<string> l = PageList();
        if (!l.Contains(page)) ShowPage(l[0], 0);
        if (page == "PgNow") Safe("maintenant", UpdateVue);
        // la vue ne rétrécit pas tant que la souris est dessus (sinon elle se refermerait sous le curseur)
        string ek = vueKey + "|" + page + "|" + agendaRev + "|" + houseRev + "|" + notifRev + "|" + VisKey("NConfirm") + VisKey("NSms") + VisKey("BSmsReply") + VisKey("NLastBox") + VisKey("EProg") + VisKey("EPar") + VisKey("NAct") + "|" + big + queueRev;
        if (big && page == "PgMusic" && !queueBusy) {
          double age = (DateTime.Now - queueAt).TotalSeconds;
          if (age > 25 || (E<TextBlock>("ETitle").Text != queueTitle && age > 3)) LoadQueue();   // file d'attente : relue toutes les 25 s, ou dès que le titre change
        }
        // 4.65 : aussi remesurée toutes les 0,5 s : une seule mesure à l'ouverture pouvait rester trop courte (vue coupée en bas)
        if (ek != expKey || now >= nextMeasure) { expKey = ek; nextMeasure = now.AddMilliseconds(500); expanded.Height = double.NaN; expNatural = Math.Min(WinH - 24, Math.Ceiling(Natural(expanded, big ? 760 : 440).Height)); }
        stickyH = expNatural;   // chaque widget a sa hauteur (plus de vide) ; un délai de grâce évite la fermeture sous le curseur
        expanded.Height = stickyH;
        w = big ? 760 : 440; h = stickyH; r = 30; resp = 0.44; damp = 0.76;
        metal = page == "PgAgenda" ? "bureau" : (page == "PgHouse" ? "maison" : (page == "PgMusic" ? (hasMedia ? "pochette" : "finances") : "graphite"));
      } else if (now < toastUntil) {
        name = "Toast"; w = 300; h = 34; r = 17; resp = 0.34; damp = 0.8; metal = toastMetal;
      } else if (now < peekUntil) {
        name = "Peek";
        string pk = E<TextBlock>("PTitle").Text + "|" + E<TextBlock>("PSub").Text + "|" + E<TextBlock>("PApp").Text + "|" + peekIsConfirm;
        if (pk != peekKey) { peekKey = pk; peekSize = Natural(peek, double.NaN); }
        w = Math.Ceiling(peekSize.Width); h = Math.Ceiling(peekSize.Height); r = 30; resp = 0.42; damp = 0.74; metal = peekMetal;
      } else {
        name = "Compact";
        Vis("CRingBox", ev); Vis("CEvent", ev);
        if (ev) {
          E<Path>("CRing").Data = Fx.Arc(17, 2.5, Math.Max(0.001, evMin / 15.0));
          string t = evTitle.Length > 22 ? evTitle.Substring(0, 21).TrimEnd() + "…" : evTitle;
          E<TextBlock>("CEvent").Text = t + (evMin > 0.5 ? " · " + (int)Math.Ceiling(evMin) + " min" : " · maintenant");
        }
        string ck = ev + "|" + clock + "|" + E<TextBlock>("CEvent").Text;
        if (ck != compactKey || tickN % 10 == 5) {   // re-mesure régulière : au démarrage, la mise en page n'est pas encore prête
           compactKey = ck; compactW = Math.Max(120, Math.Ceiling(Natural(compact, double.NaN).Width)); }
        w = compactW; h = 34; r = 17; resp = 0.4; damp = 0.76;
      }
      // 5.0 : pendant la musique, un second galet se détache (pochette, titre, égaliseur) ; il reste là quand le volume change
      if (playing && (name == "Compact" || name == "Toast")) {
        double tw = E<FrameworkElement>("CTitleBox").Width;
        if (parOn) { tw = Math.Max(120, Math.Min(240, (sillon ? 520 : WinW - 24) - 82 - w)); E<FrameworkElement>("CParBox").Width = tw; }   // paroles : largeur fixe, sans déborder de la fenêtre
        g2 = 76 + tw;
        E<FrameworkElement>("Galet2In").Width = g2;
        string gk = accent.ToString();
        if (gk != galet2Key) {
          galet2Key = gk;
          Color[] mc = Metal("pochette");
          AnimColor(metal2Haut, GradientStop.ColorProperty, mc[0], 500); AnimColor(metal2Bas, GradientStop.ColorProperty, mc[1], 500);
        }
      }
      SetMetal(metal);
      SetEq(playing);
      // Éclipse : anneau quand Nox a quelque chose pour toi, rotation lente quand il travaille
      bool attentive = noxUnread || aplMsg.Length > 0 || (G(G(sync, "nox") as Hashtable, "confirm") != null);
      string etat = noxState == "down" ? "panne" : (noxState == "off" ? "off" : (attentive ? "appel" : "calme"));
      foreach (Eclipse ec in eclipses) ec.Etat(etat, expandedOn, noxState == "busy" || voiceState == "reflechit");

      string key = name + "|" + w + "|" + h + "|" + g2;
      ShowLayer(name, w);
      if (key != targetKey) {
        targetKey = key;
        MorphTo(w, h, r, resp, damp);
        Galet2To(g2);
      }

      // fond aux couleurs de la pochette : seulement sur la page Musique
      bool amb = name == "Expanded" && page == "PgMusic" && hasMedia && artTiny != null;
      string ambKey = amb ? trackKey : "";
      if (ambKey != ambShown) {
        ambShown = ambKey;
        if (amb) E<Image>("AmbImg").Source = artTiny;
        Anim(E<UIElement>("Amb"), UIElement.OpacityProperty, amb ? 1 : 0, amb ? 500 : 200, 0, null);
      }
    }
    string VisKey(string n) { return E<UIElement>(n).Visibility == Visibility.Visible ? "1" : "0"; }
    void Vis(string n, bool on) { E<UIElement>(n).Visibility = on ? Visibility.Visible : Visibility.Collapsed; }

    void SetEq(bool on) {
      if (eqOn == on) return;
      eqOn = on;
      if (on) {
        for (int k = 1; k <= 8; k++) ((ScaleTransform)E<UIElement>("Eq" + k).RenderTransform).BeginAnimation(ScaleTransform.ScaleYProperty, null);
        lastMeter = DateTime.Now; meterTimer.Start(); return;
      }
      meterTimer.Stop();
      string[] names = { "Eq1", "Eq2", "Eq3", "Eq4", "Eq5", "Eq6", "Eq7", "Eq8" };
      for (int i = 0; i < names.Length; i++) {
        ScaleTransform st = (ScaleTransform)E<UIElement>(names[i]).RenderTransform;
        st.BeginAnimation(ScaleTransform.ScaleYProperty, null);
        Anim(st, ScaleTransform.ScaleYProperty, 0.3, 200, 0, null);
      }
    }

    // ---------------- son réel -> égaliseur et vague ----------------
    DispatcherTimer meterTimer; DateTime lastMeter = DateTime.Now; double level, meterT;
    double[] eqLevels = new double[4];
    void MeterTick() {
      DateTime now = DateTime.Now;
      double dt = Math.Min(0.1, (now - lastMeter).TotalSeconds); lastMeter = now; meterT += dt;
      float p = Audio.Peak();
      double target = p < 0 ? 0.5 + 0.3 * Math.Sin(meterT * 6) : Math.Min(1, Math.Sqrt(p) * 1.15);   // racine : plus vivant à bas volume
      level = target > level ? level + (target - level) * Math.Min(1, dt * 22) : level + (target - level) * Math.Min(1, dt * 7);
      double[] f = { 7.1, 9.3, 5.7, 11.2 }, ph = { 0, 1.7, 3.1, 4.4 }, gain = { 0.85, 1.0, 0.92, 0.75 };
      for (int i = 0; i < 4; i++) {
        double wob = 0.75 + 0.25 * Math.Sin(meterT * f[i] + ph[i]);
        double t = Math.Max(0.18, Math.Min(1, level * gain[i] * wob * 1.25));
        eqLevels[i] = t;
        ((ScaleTransform)E<UIElement>("Eq" + (i + 1)).RenderTransform).ScaleY = t;
      }
    }

    // ---------------- fond vivant (pochette) ----------------
    BitmapSource artTiny; string ambShown = "";
    void SetAmbArt(ImageSource art) {
      BitmapSource src = art as BitmapSource;
      if (src == null || src.PixelWidth < 2) { artTiny = null; ambShown = ""; return; }
      // pochette réduite à 4 x 4 pixels : une fois agrandie, elle donne un dégradé doux de ses couleurs
      BitmapSource tiny = new TransformedBitmap(src, new ScaleTransform(4.0 / src.PixelWidth, 4.0 / src.PixelHeight));
      tiny.Freeze();
      artTiny = tiny; ambShown = "";
    }
    // ---------------- titre qui défile ----------------
    void SetMarquee(string text) {
      if (text == marqueeText) return;
      marqueeText = text;
      TextBlock t = E<TextBlock>("CTitle");
      TranslateTransform tr = (TranslateTransform)t.RenderTransform;
      t.Text = text;
      tr.BeginAnimation(TranslateTransform.XProperty, null); tr.X = 0;
      t.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
      double tw = Math.Ceiling(t.DesiredSize.Width), max = 140;
      E<FrameworkElement>("CTitleBox").Width = Math.Min(tw, max);
      // fondu sur les bords quand le titre défile (au lieu d'être coupé net)
      if (tw > max) {
        LinearGradientBrush fade = new LinearGradientBrush();
        fade.StartPoint = new Point(0, 0.5); fade.EndPoint = new Point(1, 0.5);
        fade.GradientStops.Add(new GradientStop(Color.FromArgb(0, 0, 0, 0), 0));
        fade.GradientStops.Add(new GradientStop(Colors.Black, 0.07));
        fade.GradientStops.Add(new GradientStop(Colors.Black, 0.93));
        fade.GradientStops.Add(new GradientStop(Color.FromArgb(0, 0, 0, 0), 1));
        fade.Freeze();
        E<UIElement>("CTitleBox").OpacityMask = fade;
      } else E<UIElement>("CTitleBox").OpacityMask = null;
      if (tw > max) {
        double dist = tw - max, scroll = Math.Max(1.5, dist / 28.0);
        double t1 = 2.2, t2 = t1 + scroll, t3 = t2 + 1.8, t4 = t3 + 0.5;
        DoubleAnimationUsingKeyFrames a = new DoubleAnimationUsingKeyFrames();
        a.RepeatBehavior = RepeatBehavior.Forever;
        a.KeyFrames.Add(new LinearDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(t1))));
        a.KeyFrames.Add(new LinearDoubleKeyFrame(-dist, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(t2))));
        a.KeyFrames.Add(new LinearDoubleKeyFrame(-dist, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(t3))));
        a.KeyFrames.Add(new EasingDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(t4))));
        Timeline.SetDesiredFrameRate(a, 40);
        tr.BeginAnimation(TranslateTransform.XProperty, a);
      }
    }

    // ---------------- toast / notification ----------------
    // ---------------- Wi-Fi, Bluetooth, sortie audio, clé USB : annoncés brièvement en haut ----------------
    string lastOut = null; bool? wifiUp = null; HashSet<string> btKnown = null, drivesKnown = null;
    void WatchDevices() {
      // sortie audio par défaut
      string nm; string id = Audio.DefaultOutput(out nm);
      if (id != null) {
        if (lastOut != null && id != lastOut) {
          Audio.Reset();   // volume et niveau sonore suivent le nouvel appareil
          string low = nm.ToLowerInvariant();
          bool casque = low.Contains("casque") || low.Contains("head") || low.Contains("airpods") || low.Contains("buds") || low.Contains("écouteurs");
          ShowToast(casque ? "\uE7F6" : "\uE767", "Son sur " + ShortName(nm), "", Colors.White, -1, 2600); Refresh();
        }
        lastOut = id;
      }
      // Wi-Fi
      bool up = false;
      foreach (System.Net.NetworkInformation.NetworkInterface ni in System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces())
        if (ni.NetworkInterfaceType == System.Net.NetworkInformation.NetworkInterfaceType.Wireless80211 && ni.OperationalStatus == System.Net.NetworkInformation.OperationalStatus.Up) up = true;
      if (wifiUp.HasValue && wifiUp.Value != up) {
        if (up) Task.Run(new Action(delegate {
          string ssid = WifiName();
          win.Dispatcher.BeginInvoke(new Action(delegate { ShowToast("\uE701", ssid.Length > 0 ? "Connecté à " + ssid : "Wi-Fi connecté", "", Rgb("#BCC8E0"), -1, 2600); Refresh(); }));
        }));
        else { ShowToast("\uEB5E", "Wi-Fi déconnecté", "", Rgb("#B8B8C2"), -1, 2600); Refresh(); }
      }
      wifiUp = up;
      // Bluetooth (liste lue par PowerShell)
      IEnumerable bt = G(sync, "bt") as IEnumerable;
      if (bt != null && !(bt is string)) {
        HashSet<string> now = new HashSet<string>();
        foreach (object o in bt) { string s = Str(U(o)); if (s.Length > 0) now.Add(s); }
        if (btKnown != null) {
          foreach (string s in now) if (!btKnown.Contains(s)) { ShowToast("\uE702", ShortName(s) + " connecté", "", Rgb("#BCC8E0"), -1, 2600); Refresh(); }
          foreach (string s in btKnown) if (!now.Contains(s)) { ShowToast("\uE702", ShortName(s) + " déconnecté", "", Rgb("#B8B8C2"), -1, 2600); Refresh(); }
        }
        btKnown = now;
      }
      // clés USB et disques amovibles
      HashSet<string> drives = new HashSet<string>(); Dictionary<string, string> labels = new Dictionary<string, string>();
      foreach (System.IO.DriveInfo d in System.IO.DriveInfo.GetDrives()) {
        try { if (d.DriveType == System.IO.DriveType.Removable && d.IsReady) { drives.Add(d.Name); labels[d.Name] = d.VolumeLabel; } } catch { }
      }
      if (drivesKnown != null) {
        foreach (string d in drives) if (!drivesKnown.Contains(d)) { string lb = labels[d]; ShowToast("\uE88E", (lb.Length > 0 ? lb : "Clé USB") + " connectée", d.TrimEnd('\\'), Colors.White, -1, 2600); Refresh(); }
        foreach (string d in drivesKnown) if (!drives.Contains(d)) { ShowToast("\uE88E", "Clé USB retirée", d.TrimEnd('\\'), Rgb("#B8B8C2"), -1, 2200); Refresh(); }
      }
      drivesKnown = drives;
    }
    static string ShortName(string s) { return s.Length > 26 ? s.Substring(0, 25).TrimEnd() + "…" : s; }
    static string WifiName() {
      try {
        System.Diagnostics.ProcessStartInfo psi = new System.Diagnostics.ProcessStartInfo("netsh", "wlan show interfaces");
        psi.CreateNoWindow = true; psi.UseShellExecute = false; psi.RedirectStandardOutput = true;
        psi.StandardOutputEncoding = Encoding.GetEncoding(850);
        using (System.Diagnostics.Process p = System.Diagnostics.Process.Start(psi)) {
          string outp = p.StandardOutput.ReadToEnd(); p.WaitForExit(3000);
          foreach (string line in outp.Split('\n')) {
            string l = line.Trim();
            if (l.StartsWith("SSID") && !l.StartsWith("SSID BSSID")) { int i = l.IndexOf(':'); if (i > 0) return l.Substring(i + 1).Trim(); }
          }
        }
      } catch { }
      return "";
    }

    void ShowToast(string icon, string text, string right, Color color, double bar, int ms) {
      E<TextBlock>("TIco").Text = icon; E<TextBlock>("TIco").Foreground = Br(color);
      E<TextBlock>("TRight").Text = right;
      if (bar >= 0) {
        Vis("TText", false); Vis("TBarBg", true);
        Border b = E<Border>("TBar");
        b.Background = Br(color);
        Anim(b, FrameworkElement.WidthProperty, Math.Max(0, Math.Min(1, bar)) * 170, 140, 0, null);
      } else { Vis("TText", true); Vis("TBarBg", false); E<TextBlock>("TText").Text = text; }
      toastMetal = icon == "\uE80F" || icon == "\uE781" ? "maison" : "graphite";
      toastUntil = DateTime.Now.AddMilliseconds(ms);
    }
    void ShowPeek(ImageSource art, string icon, string iconColor, string iconBg, string app, string title, string sub, int ms, bool confirm) {
      SetArt("PArtBox", art);
      E<TextBlock>("PIco").Text = art == null ? icon : "";
      E<TextBlock>("PIco").Foreground = Br(iconColor);
      bool nox = iconBg == "nox";   // 5.0 : quand c'est Nox qui parle, Éclipse à la place d'une icône
      Vis("PEcl", nox); Vis("PIco", !nox);
      if (art == null) E<Border>("PArtBox").Background = nox ? Brushes.Transparent : Br(iconBg ?? "#36363D");
      peekMetal = app == "Agenda" ? "bureau" : (art != null && title == E<TextBlock>("ETitle").Text ? "pochette" : "graphite");
      E<TextBlock>("PApp").Text = app;
      E<TextBlock>("PTitle").Text = title;
      E<TextBlock>("PSub").Text = sub ?? "";
      Vis("PSub", !string.IsNullOrEmpty(sub));
      Vis("PButtons", confirm);
      peekIsConfirm = confirm;
      peekIsSms = false;
      peekUntil = DateTime.Now.AddMilliseconds(ms);
    }
    void SetArt(string box, ImageSource art) {
      Border b = E<Border>(box);
      if (art != null) { ImageBrush ib = new ImageBrush(art); ib.Stretch = Stretch.UniformToFill; ib.Freeze(); b.Background = ib; }
      else b.Background = Br("#24242A");
    }

    // ---------------- batterie / volume / plein écran ----------------
    static string BattGlyph(int pct, bool charging) {
      int i = (int)Math.Round(pct / 10.0);
      if (charging) return i >= 10 ? "" : (i == 9 ? "" : ((char)(0xE85A + i)).ToString());
      return i >= 10 ? "" : ((char)(0xE850 + i)).ToString();
    }
    void UpdateBattery() {
      bool online; int pct = Win.Battery(out online);
      if (pct < 0) { battPct = -1; return; }
      battPct = pct;
      string g = BattGlyph(pct, online);
      if (power.HasValue && power.Value != online)
        ShowToast(g, online ? "En charge" : "Sur batterie", pct + "%", online ? chargeColor : Colors.White, -1, 2000);
      power = online;
      if (!online && pct <= 20 && !lowWarned) { lowWarned = true; ShowToast(g, "Batterie faible", pct + "%", Rgb("#FFB3A3"), -1, 3500); }
      if (online) lowWarned = false;
    }
    static string VolGlyph(int pct, bool m) {
      if (m) return "";
      return pct == 0 ? "" : (pct < 34 ? "" : (pct < 67 ? "" : ""));
    }
    void UpdateVolume() {
      double v = Audio.Level();
      if (v < 0) return;
      bool m = Audio.Muted();
      bool changed = vol >= 0 && (Math.Abs(v - vol) > 0.004 || m != muted);
      vol = v; muted = m;
      int pct = (int)Math.Round(v * 100);
      string ico = VolGlyph(pct, m);
      if (changed) {
        if (m) ShowToast(ico, "", "Muet", Rgb("#B8B8C2"), 0, 1400);
        else ShowToast(ico, "", pct.ToString(), Colors.White, v, 1400);
        Refresh();
      }
    }
    void CheckFullscreen() {
      if (!Bool(G(cfg, "hideFullscreen")) || hwnd == IntPtr.Zero) return;
      int sw = (int)Math.Round(SystemParameters.PrimaryScreenWidth), sh = (int)Math.Round(SystemParameters.PrimaryScreenHeight);
      // GetWindowRect renvoie des pixels physiques : on compare avec la taille physique de l'écran
      PresentationSource ps = PresentationSource.FromVisual(win);
      if (ps != null && ps.CompositionTarget != null) {
        Matrix mx = ps.CompositionTarget.TransformToDevice;
        sw = (int)Math.Round(SystemParameters.PrimaryScreenWidth * mx.M11); sh = (int)Math.Round(SystemParameters.PrimaryScreenHeight * mx.M22);
      }
      bool fs = Win.ForegroundIsFullscreen(sw, sh, hwnd);
      if (fs == hiddenFs) return;
      hiddenFs = fs;
      Log(fs ? "cachée : plein écran (" + Win.ForegroundInfo() + ")" : "visible : fin du plein écran");
      Anim(root, UIElement.OpacityProperty, fs ? 0 : 1, 220, 0, null);
      root.IsHitTestVisible = !fs;
    }

    // ---------------- musique ----------------
    static string AppName(string id) {
      if (string.IsNullOrEmpty(id)) return "";
      string l = id.ToLowerInvariant();
      if (l.Contains("spotify")) return "Spotify";
      if (l.Contains("chrome")) return "Chrome";
      if (l.Contains("msedge")) return "Edge";
      if (l.Contains("firefox")) return "Firefox";
      if (l.Contains("deezer")) return "Deezer";
      if (l.Contains("zune") || l.Contains("media")) return "Lecteur multimédia";
      string[] parts = id.Split('\\', '!');
      return parts[parts.Length - 1].Replace(".exe", "");
    }
    static string Fmt(double sec) {
      if (sec < 0) sec = 0;
      TimeSpan t = TimeSpan.FromSeconds(Math.Floor(sec));
      return t.TotalHours >= 1 ? t.ToString(@"h\:mm\:ss") : string.Format("{0}:{1:00}", (int)Math.Floor(t.TotalMinutes), t.Seconds);
    }
    void UpdateMedia() {
      Hashtable md = Media();
      if (md != null && Str(G(md, "key")) != trackKey) {
        trackKey = Str(G(md, "key"));
        ImageSource art = G(md, "art") as ImageSource;
        SetArt("CArtBox", art); SetArt("EArtBox", art);
        foreach (string ab in new[] { "CArtBox", "EArtBox" }) {   // nouvelle pochette : fondu + léger zoom
          FrameworkElement fe = E<FrameworkElement>(ab);
          ScaleTransform zs = fe.RenderTransform as ScaleTransform;
          if (zs == null) { zs = new ScaleTransform(1, 1); fe.RenderTransform = zs; fe.RenderTransformOrigin = new Point(0.5, 0.5); }
          zs.ScaleX = 0.9; zs.ScaleY = 0.9; fe.Opacity = 0;
          Anim(zs, ScaleTransform.ScaleXProperty, 1, 420, 0, Back(0.3)); Anim(zs, ScaleTransform.ScaleYProperty, 1, 420, 0, Back(0.3));
          Anim(fe, UIElement.OpacityProperty, 1, 300, 0, null);
        }
        Vis("EArtIco", art == null);
        string title = Str(G(md, "title")), artist = Str(G(md, "artist")), app = AppName(Str(G(md, "app")));
        E<TextBlock>("ETitle").Text = title; E<TextBlock>("EArtist").Text = artist; E<TextBlock>("EApp").Text = app;
        SetMarquee(string.IsNullOrEmpty(artist) ? title : title + " · " + artist);
        Safe("fond", delegate { SetAmbArt(art); });
        if (G(md, "color") is Color) { accent = (Color)G(md, "color"); AnimColor(accentBrush, SolidColorBrush.ColorProperty, Fx.Mix(accent, Colors.White, 0.45), 600); }   // éclaircie : lisible sur le galet teinté
        bool sameSong = (title + "|" + artist) == lastSong;
        lastSong = title + "|" + artist;
        if (!firstTrack && !sameSong && Bool(G(sync, "playing")) && !expandedOn) ShowPeek(art, "", "#FFFFFF", "#24242A", app, title, artist, 3000, false);
        firstTrack = false;
      }
      if (md == null && trackKey != "none") {   // rien en lecture : de quoi lancer Spotify
        trackKey = "none";
        SetArt("EArtBox", null); Vis("EArtIco", true);
        E<TextBlock>("ETitle").Text = "Rien en lecture";
        E<TextBlock>("EArtist").Text = "Appuie sur lecture pour lancer Spotify";
        E<TextBlock>("EApp").Text = "Spotify";
        accent = accentDefault; AnimColor(accentBrush, SolidColorBrush.ColorProperty, accent, 600);
      }
      Vis("BPrev", md != null); Vis("BNext", md != null);
      bool pl = Bool(G(sync, "playing"));
      Vis("BPauseShape", pl); Vis("BPlayShape", !pl);
      E<TextBlock>("BPlayIco").Text = pl ? "" : "";
      Hashtable tl = G(sync, "timeline") as Hashtable;
      if (md != null && tl != null && Num(G(tl, "end")) > 1) {
        double end = Num(G(tl, "end")), cur = Num(G(tl, "pos"));
        if (Bool(G(sync, "playing")) && G(tl, "at") is DateTime) cur += (DateTime.Now - (DateTime)G(tl, "at")).TotalSeconds;
        cur = Math.Min(cur, end);
        Vis("EProg", true);
        progressFrac = Math.Max(0, Math.Min(1, cur / end));
        bool showWave = expandedOn && page == "PgMusic";
        if (showWave && !waveTimer.IsEnabled) { lastWave = DateTime.Now; waveTimer.Start(); }
        else if (!showWave && waveTimer.IsEnabled) waveTimer.Stop();
        E<TextBlock>("EPos").Text = Fmt(cur);
        E<TextBlock>("ELeft").Text = "-" + Fmt(end - cur);
        UpdateParoles(md, cur, end);
      } else { Vis("EProg", false); UpdateParoles(null, 0, 0); }
    }

    // ---------------- 5.1 : paroles (LRCLIB), phrase en cours et suivante ----------------
    // Le titre, l'artiste et la durée viennent de Windows ; eux seuls partent vers LRCLIB. Sans paroles calées, rien ne change.
    string parKey = ""; double[] parT; string[] parL; bool parOn, parBusy; int parTries; double parEnd; DateTime parVide = DateTime.MinValue; DateTime parAt = DateTime.MaxValue;
    void UpdateParoles(Hashtable md, double cur, double end) {
      DateTime now = DateTime.Now;
      string title = "", artist = "", key = "";
      string app = md == null ? "" : AppName(Str(G(md, "app")));
      if (app == "Spotify" || (app == "Edge" && Win.SillonOpen())) { title = Str(G(md, "title")); artist = Str(G(md, "artist")); key = title + "|" + artist; }
      if (key != parKey) {
        parKey = key; parT = null; parL = null; parBusy = false; parTries = 0; parVide = DateTime.MinValue;
        parAt = title.Length > 0 && artist.Length > 0 ? now.AddSeconds(1.5) : DateTime.MaxValue;   // Windows met un instant à donner la nouvelle durée
      }
      // durée corrigée après coup par Windows : on redemande
      if (parL == null && !parBusy && parTries > 0 && parTries < 4 && parAt == DateTime.MaxValue && Math.Abs(end - parEnd) > 3) parAt = now;
      if (now >= parAt && !parBusy) { parAt = DateTime.MaxValue; parBusy = true; parTries++; parEnd = end; LoadParoles(key, title, artist, end); }
      bool on = parL != null; string a = "", b = "";
      if (on) {
        int i = -1;
        while (i + 1 < parT.Length && parT[i + 1] <= cur + 0.25) i++;
        a = i >= 0 ? parL[i] : "";
        int j = i + 1;
        if (a.Length == 0) { a = title + " · " + artist; while (j < parL.Length && parL[j].Length == 0) j++; }   // introduction ou passage sans paroles : le titre, puis la prochaine phrase
        b = j < parL.Length ? parL[j] : "";
        ParLine(E<TextBlock>("CPar1"), a); ParLine(E<TextBlock>("CPar2"), b); ParLine(E<TextBlock>("EPar1"), a); ParLine(E<TextBlock>("EPar2"), b);
      } else if (now < parVide) b = "Pas de paroles synchronisées pour ce titre";
      bool gr = !grandZone.IsEmpty && b.Length + a.Length > 0;
      Safe("grandes paroles", delegate { Grand(gr, a, b); });
      Vis("EPar", on);
      on = on && !gr;   // en grand dans Sillon : le galet garde le titre, sans répéter les paroles
      if (on != parOn) { parOn = on; Vis("CParBox", on); Vis("CTitleBox", !on); }
    }
    // 5.3 (accord de Mathis) : écran Écoute de Sillon devant : paroles en grand par-dessus, dans une fenêtre à part que les clics traversent
    Window grand; TextBlock grand1, grand2; Rect grandZone = Rect.Empty;
    void Grand(bool on, string a, string b) {
      if (!on) { if (grand != null && grand.IsVisible) grand.Hide(); return; }
      if (grand == null) {
        grand1 = new TextBlock(); grand1.FontSize = 36; grand1.LineHeight = 46; grand1.FontFamily = E<TextBlock>("ETitle").FontFamily;
        grand2 = new TextBlock(); grand2.FontSize = 20; grand2.LineHeight = 28; grand2.FontFamily = E<TextBlock>("EPar2").FontFamily;
        StackPanel p = new StackPanel(); p.VerticalAlignment = VerticalAlignment.Bottom; p.Margin = new Thickness(0, 0, 0, 8);
        foreach (TextBlock x in new[] { grand1, grand2 }) { x.Foreground = Brushes.White; x.TextTrimming = TextTrimming.CharacterEllipsis; x.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; p.Children.Add(x); }
        // ombre portée permise ici : petite fenêtre, redessinée seulement quand la phrase change
        DropShadowEffect o = new DropShadowEffect(); o.ShadowDepth = 0; o.BlurRadius = 18; o.Opacity = 0.8; o.Color = Colors.Black; p.Effect = o;
        grand = new Window(); grand.WindowStyle = WindowStyle.None; grand.AllowsTransparency = true; grand.Background = Brushes.Transparent; grand.ResizeMode = ResizeMode.NoResize;
        grand.ShowInTaskbar = false; grand.ShowActivated = false; grand.Topmost = true; grand.Focusable = false; grand.IsHitTestVisible = false; grand.Title = "Paroles"; grand.Owner = win; grand.Content = p;
        grand.SourceInitialized += delegate { Win.ClickThrough(new WindowInteropHelper(grand).Handle); };
      }
      ParLine(grand1, a); ParLine(grand2, b);
      if (grand.Left != grandZone.Left) grand.Left = grandZone.Left;
      if (grand.Top != grandZone.Top) grand.Top = grandZone.Top;
      if (grand.Width != grandZone.Width) grand.Width = grandZone.Width;
      if (grand.Height != grandZone.Height) grand.Height = grandZone.Height;
      if (!grand.IsVisible) grand.Show();
    }
    void ParLine(TextBlock x, string t) {
      if (x.Text == t) return;
      x.Text = t;
      x.BeginAnimation(UIElement.OpacityProperty, null); x.Opacity = 0.35;
      Anim(x, UIElement.OpacityProperty, 1, 220, 0, null);
    }
    void OpenSpotify() { try { System.Diagnostics.Process.Start("spotify:"); } catch (Exception ex) { Log("Spotify : " + ex.Message); } }
    // réponse du site ; "" = chanson inconnue
    static string ParGet(string url) {
      HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url);
      req.Timeout = 10000; req.ReadWriteTimeout = 10000; req.UserAgent = "DynamicIsland/5.1";
      try {
        using (WebResponse r = req.GetResponse())
        using (System.IO.StreamReader rd = new System.IO.StreamReader(r.GetResponseStream(), Encoding.UTF8)) return rd.ReadToEnd();
      } catch (WebException ex) {
        HttpWebResponse hr = ex.Response as HttpWebResponse;
        if (hr == null) throw;
        using (hr) { if (hr.StatusCode == HttpStatusCode.NotFound) return ""; }
        throw;
      }
    }
    static string ParSynced(object o) {
      Dictionary<string, object> d = o as Dictionary<string, object>;
      return d != null && d.ContainsKey("syncedLyrics") ? Str(d["syncedLyrics"]) : "";
    }
    void LoadParoles(string key, string title, string artist, double end) {
      string site = Str(G(sync, "parolesUrl"));
      Task.Run(new Action(delegate {
        string lrc = "", err = "";
        try {
          JavaScriptSerializer js = new JavaScriptSerializer();
          string txt = ParGet(site + "/api/get?track_name=" + Uri.EscapeDataString(title) + "&artist_name=" + Uri.EscapeDataString(artist) + "&duration=" + (int)Math.Round(end));
          if (txt.Length > 0) lrc = ParSynced(js.DeserializeObject(txt));
          if (lrc.Length == 0) {   // second essai : premier artiste, titre sans « (feat. …) » ni « - Remastered … », durée à 3 s près
            string t2 = System.Text.RegularExpressions.Regex.Replace(title, @"\s+-\s+.*$|\s*[\(\[](feat|ft|with|avec)\b.*?[\)\]]", "", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
            txt = ParGet(site + "/api/search?track_name=" + Uri.EscapeDataString(t2) + "&artist_name=" + Uri.EscapeDataString(artist.Split(',', ';')[0].Trim()));
            System.Collections.IEnumerable l = txt.Length > 0 ? js.DeserializeObject(txt) as System.Collections.IEnumerable : null;
            double best = 3.01;
            if (l != null) foreach (object o in l) {
              Dictionary<string, object> d = o as Dictionary<string, object>;
              if (d == null || !d.ContainsKey("duration") || d["duration"] == null || ParSynced(d).Length == 0) continue;
              double ecart = Math.Abs(Convert.ToDouble(d["duration"], System.Globalization.CultureInfo.InvariantCulture) - end);
              if (ecart < best) { best = ecart; lrc = ParSynced(d); }
            }
          }
        } catch (Exception ex) { err = ex.Message; }
        win.Dispatcher.BeginInvoke(new Action(delegate {
          if (key != parKey) return;   // la chanson a changé entre-temps
          parBusy = false;
          if (err.Length > 0) { Log("paroles : " + err); if (parTries < 3) parAt = DateTime.Now.AddSeconds(20); return; }
          ReadLrc(lrc);
          if (parL == null) parVide = DateTime.Now.AddSeconds(8);   // 5.3 : dit pendant quelques secondes dans Sillon
          Log(parL == null ? "paroles : aucune pour ce titre" : "paroles : " + parL.Length + " lignes");
        }));
      }));
    }
    // « [01:02.50]phrase » -> temps en secondes et textes, dans l'ordre
    void ReadLrc(string lrc) {
      List<KeyValuePair<double, string>> l = new List<KeyValuePair<double, string>>();
      foreach (string line in lrc.Split('\n')) {
        System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(line.Trim(), @"^((?:\[\d+:\d+(?:\.\d+)?\]\s*)+)(.*)$");
        if (!m.Success) continue;
        string t = System.Text.RegularExpressions.Regex.Replace(m.Groups[2].Value, @"<\d+:\d+(?:\.\d+)?>", "").Trim();
        foreach (System.Text.RegularExpressions.Match k in System.Text.RegularExpressions.Regex.Matches(m.Groups[1].Value, @"(\d+):(\d+(?:\.\d+)?)"))
          l.Add(new KeyValuePair<double, string>(int.Parse(k.Groups[1].Value) * 60 + double.Parse(k.Groups[2].Value, System.Globalization.CultureInfo.InvariantCulture), t));
      }
      if (l.Count < 2) { parT = null; parL = null; return; }
      l.Sort(delegate(KeyValuePair<double, string> x, KeyValuePair<double, string> y) { return x.Key.CompareTo(y.Key); });
      parT = new double[l.Count]; parL = new string[l.Count];
      for (int i = 0; i < l.Count; i++) { parT[i] = l[i].Key; parL[i] = l[i].Value; }
    }
    void SeekClick(object o, MouseButtonEventArgs ev) {
      Hashtable tl = G(sync, "timeline") as Hashtable;
      FrameworkElement hit = E<FrameworkElement>("EBarHit");
      if (tl == null || Num(G(tl, "end")) <= 1 || hit.ActualWidth <= 0) return;
      double frac = Math.Max(0, Math.Min(0.995, ev.GetPosition(hit).X / hit.ActualWidth));
      double end = Num(G(tl, "end"));
      int ms = (int)(frac * end * 1000);
      Hashtable md = Media();
      bool spotify = md != null && AppName(Str(G(md, "app"))) == "Spotify";
      Cmd((spotify ? "seekspotify:" : "seek:") + ms);
      Hashtable n = new Hashtable(); n["pos"] = frac * end; n["end"] = end; n["at"] = DateTime.Now;
      sync["timeline"] = n;
      ev.Handled = true;
    }

    void DrawWave() {
      FrameworkElement host = E<FrameworkElement>("EBarHit");
      double W0 = host.ActualWidth, mid = host.ActualHeight / 2;
      if (W0 <= 0) return;
      DateTime now = DateTime.Now;
      double dt = Math.Min(0.1, (now - lastWave).TotalSeconds); lastWave = now;
      bool playing = Playing();
      double wantAmp = playing ? 1.2 + level * 3.6 : 0;   // la vague respire avec le son
      waveAmp += (wantAmp - waveAmp) * Math.Min(1, dt * 8);   // la vague s'aplatit en douceur à la pause
      if (playing) wavePhase += dt * 2 * Math.PI * 0.9;
      double px = Math.Round(W0 * progressFrac, 1);
      StreamGeometry g = new StreamGeometry();
      using (StreamGeometryContext ctx = g.Open()) {
        ctx.BeginFigure(new Point(1.5, mid + waveAmp * Math.Sin(wavePhase)), false, false);
        for (double x = 3; x <= px; x += 2) {
          // l'amplitude se réduit près de la tête de lecture pour rejoindre le trait
          double fade = Math.Min(1, (px - x) / 10.0);
          ctx.LineTo(new Point(x, mid + waveAmp * fade * Math.Sin(x * 2 * Math.PI / 18.0 - wavePhase)), true, true);
        }
      }
      g.Freeze();
      E<Path>("EWave").Data = g;
      StreamGeometry r = new StreamGeometry();
      using (StreamGeometryContext ctx = r.Open()) {
        if (px + 6 < W0 - 1.5) { ctx.BeginFigure(new Point(px + 6, mid), false, false); ctx.LineTo(new Point(W0 - 1.5, mid), true, false); }
      }
      r.Freeze();
      E<Path>("ERest").Data = r;
      E<FrameworkElement>("EKnob").Margin = new Thickness(Math.Max(0, px - 2), 0, 0, 0);
      if (!expandedOn || page != "PgMusic") waveTimer.Stop();
    }

    // ---------------- Nox ----------------
    void UpdateNox() {
      Hashtable n = G(sync, "nox") as Hashtable;
      string state, text, act = "";
      if (n == null) { state = "off"; text = "connexion…"; }
      else if (!Bool(G(n, "ok"))) { state = Str(G(n, "state")) == "nourl" ? "off" : "down"; text = Str(G(n, "error")); }
      else {
        state = Bool(G(n, "busy")) ? "busy" : "online";
        text = Bool(G(n, "busy")) ? "au travail" : "en ligne";
        act = Str(G(n, "activity"));
      }
      noxState = state;
      Color dot = state == "online" ? Rgb("#A9D6C2") : state == "busy" ? accentDefault : state == "down" ? Rgb("#FFB3A3") : Rgb("#B8B8C2");
      E<Shape>("NDot").Fill = Br(dot);
      E<TextBlock>("NState").Text = text;
      E<TextBlock>("NAct").Text = act;
      Vis("NAct", act.Length > 0);
      // 4.58 : un ordre (message, feu vert, bouton…) que Nox n'a pas reçu ou a refusé : on le dit, au lieu de laisser « Envoyé »
      int echecs = (int)Num(G(sync, "noxEchec"));
      if (echecs != noxEchecs) {
        noxEchecs = echecs;
        string pourquoi = Str(G(sync, "noxEchecTexte"));
        noxEchecUntil = DateTime.Now.AddSeconds(8);
        E<TextBlock>("NLast").Text = "Non envoyé : " + pourquoi;
        Vis("NLastBox", true);
        ShowPeek(null, "\uE783", "#1B1B1F", "#FFB3A3", "Nox", "Non envoyé", pourquoi, 5000, false);
      }
      Safe("presse-papiers du téléphone", PhoneCopy);
      if (n == null || !Bool(G(n, "ok"))) { Vis("NConfirm", false); return; }
      Safe("agenda", delegate { UpdateAgenda(G(n, "week") as IEnumerable); });
      Safe("maison", delegate { UpdateHouse(G(n, "house") as Hashtable); });
      Hashtable wd = G(n, "widget") as Hashtable;
      if (wd != null) {
        Hashtable me = G(wd, "meteo") as Hashtable;
        meteoTxt = me == null || Str(G(me, "temp")).Length == 0 ? "" : Str(G(me, "temp")) + "° " + Str(G(me, "libelle")) + "  ·  " + Str(G(me, "min")) + "° / " + Str(G(me, "max")) + "°";
        Hashtable at = G(wd, "attend") as Hashtable;
        attendTxt = at == null ? "" : Str(G(at, "premier")); attendNb = attendTxt.Length == 0 ? 0 : (int)Num(G(at, "nombre"));
        IEnumerable ag = G(wd, "agenda") as IEnumerable;
        List<string> items = new List<string>();
        if (ag != null && !(ag is string)) foreach (object o in ag) if (o != null && items.Count < 2) items.Add(o.ToString());
        agendaItems = items;
      }

      // dernier message de Nox
      Hashtable msg = G(n, "last") as Hashtable;
      if (msg != null) {
        string id = Str(G(msg, "id")), txt = Str(G(msg, "texte"));
        if (DateTime.Now >= noxEchecUntil) E<TextBlock>("NLast").Text = txt;   // « Non envoyé » reste lisible 8 s
        E<TextBlock>("NLastTime").Text = NiceTime(Str(G(msg, "heure")));
        Vis("NLastBox", txt.Length > 0);
        SetNoxButtons(id, G(msg, "boutons") as IEnumerable);
        // 4.68 : alerte « Nox t'appelle » : boutons apl:ok:… (« C'est bon ») et apl:h:… (« Rappelle-moi dans une heure »)
        string aplO = "", aplH = "";
        IEnumerable aplList = G(msg, "boutons") as IEnumerable;
        if (aplList != null && !(aplList is string))
          foreach (object ob in aplList) {
            Hashtable hb = U(ob) as Hashtable;
            string ac = hb == null ? "" : Str(G(hb, "a"));
            if (ac.StartsWith("apl:ok:")) aplO = ac; else if (ac.StartsWith("apl:h:")) aplH = ac;
          }
        DateTimeOffset aplT;   // une alerte de plus de 30 min ne reste pas en vedette (la chaîne a pu finir ailleurs)
        bool aplFresh = DateTimeOffset.TryParse(Str(G(msg, "heure")), System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.None, out aplT) && (DateTimeOffset.Now - aplT).TotalMinutes < 30;
        aplMsg = aplO.Length > 0 && aplFresh && id != aplDone ? id : ""; aplOk = aplO; aplLater = aplH;
        if (id != noxMsgId) {
          bool first = !noxSeen;
          noxMsgId = id;
          if (!first && !(expandedOn && page == "PgNox")) noxUnread = true;
          if (!first && !(expandedOn && page == "PgNox")) {
            string flat = txt.Replace("\r", " ").Replace("\n", " ").Replace("**", "");
            string t1 = flat.Length > 60 ? flat.Substring(0, 60).TrimEnd() + "…" : flat;
            string t2 = flat.Length > 60 ? (flat.Length > 140 ? flat.Substring(60, 80).Trim() + "…" : flat.Substring(60).Trim()) : "";
            ShowPeek(null, "", "#FFFFFF", "nox", "Nox", t1, t2, 6000, false);
            if (aplMsg.Length > 0) ShowPeek(null, "\uE717", "#FFFFFF", "nox", "Nox t'appelle", t1, t2, 15000, false);   // 4.68 : alerte, plus longue
          }
        }
      }
      noxSeen = true;
      // feu vert en attente : on peut répondre depuis la pilule
      Hashtable conf = G(n, "confirm") as Hashtable;
      Vis("NConfirm", conf != null);
      if (conf != null) {
        string desc = Str(G(conf, "description"));
        E<TextBlock>("NConfText").Text = desc;
        string jt = Str(G(conf, "jeton"));
        if (Str(G(sync, "confShown")) != jt) {
          sync["confShown"] = jt;
          ShowPeek(null, "", "#FFFFFF", "nox", "Nox · feu vert", desc, null, 15000, true);
        }
      }
      Vis("NBusy", Bool(G(n, "occupe")));
    }
    void SendNox() {
      TextBox input = E<TextBox>("NInput");
      string t = input.Text.Trim();
      if (t.Length == 0) return;
      if (replyOn && smsNom.Length > 0) {   // réponse SMS : Nox prépare, rien ne part avant « Confirmer »
        if (!NoxCmd("smsrep:" + smsNom + "\u001f" + smsExtrait + "\u001f" + t)) return;
        input.Text = "";
        E<TextBlock>("NLast").Text = "SMS pour " + smsNom + " : " + t + " · confirme pour l'envoyer";
        Vis("NLastBox", true);
        smsNom = ""; replyOn = false; UpdateSmsReply();
        StopTyping();
        return;
      }
      if (!NoxCmd("send:" + t)) return;   // le texte reste dans la case
      input.Text = "";
      E<TextBlock>("NLast").Text = "Envoyé : " + t;
      Vis("NLastBox", true);
      StopTyping();
    }
    // 4.68 : « Rappelle-moi » : Nox appelle le portable tout de suite (comme le bouton de l'appli Android)
    void CallMe() {
      Hashtable n = G(sync, "nox") as Hashtable;
      if (n == null || !Bool(G(n, "ok"))) { ShowPeek(null, "\uE717", "#1B1B1F", "#FFB3A3", "Nox", "Nox est injoignable", "Le rappel n'est pas parti.", 5000, false); return; }
      NoxCmd("rappel");
      E<TextBlock>("NLast").Text = "Rappel demandé : ton portable va sonner.";
      Vis("NLastBox", true);
      ShowPeek(null, "\uE717", "#FFFFFF", "nox", "Nox", "Rappel demandé", "Ton portable va sonner.", 4000, false);
    }
    // prochain rendez-vous d'aujourd'hui (texte « 14:30 · Dentiste » renvoyé par Nox) dans les 15 min
    bool NextEvent(DateTime now, out string title, out double minutes) {
      title = ""; minutes = 0;
      foreach (string it in agendaItems) {
        System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(it, @"^(\d{1,2}):(\d{2}) · (.+)$");
        if (!m.Success) continue;
        DateTime t = now.Date.AddHours(int.Parse(m.Groups[1].Value)).AddMinutes(int.Parse(m.Groups[2].Value));
        double mins = (t - now).TotalMinutes;
        if (mins > 15 || mins < -5) continue;
        title = m.Groups[3].Value; minutes = Math.Max(0, mins);
        string jour = now.ToString("yyyyMMdd|"), k15 = jour + it + "|15", k0 = jour + it + "|0";   // 4.69 : avec la date, un rendez-vous qui revient chaque jour est rappelé chaque jour
        if (mins > 0.5 && !evPeeked.Contains(k15)) {
          evPeeked.Add(k15);
          ShowPeek(null, "\uE787", "#FFFFFF", "#33FFFFFF", "Agenda", title, "dans " + (int)Math.Ceiling(mins) + " min · à " + t.ToString("HH:mm"), 6000, false);
        } else if (mins <= 0.5 && !evPeeked.Contains(k0)) {
          evPeeked.Add(k0);
          ShowPeek(null, "\uE787", "#FFFFFF", "#33FFFFFF", "Agenda", title, "C'est maintenant", 6000, false);
        }
        return true;
      }
      return false;
    }

    void SetNoxButtons(string id, IEnumerable btns) {
      List<object[]> list = new List<object[]>();
      if (btns != null && !(btns is string))
        foreach (object o in btns) {
          Hashtable b = U(o) as Hashtable;
          if (b != null && list.Count < 3) list.Add(new object[] { Str(G(b, "l")), Str(G(b, "a")) });
        }
      string key = id + "|" + list.Count;
      foreach (object[] b in list) key += "|" + b[0];
      if (key == btnKey) return;
      btnKey = key;
      Panel row = E<Panel>("NBtns");
      row.Children.Clear();
      foreach (object[] b in list) {
        string action = (string)b[1];
        Button bt = new Button();
        bt.Style = (Style)win.FindResource("Chip");
        bt.Margin = new Thickness(0, 0, 6, 0);
        TextBlock tb = new TextBlock(); tb.Text = (string)b[0]; tb.FontSize = 12;
        bt.Content = tb;
        bt.Click += delegate { if (NoxCmd("bouton:" + id + "\u001f" + action)) { row.Children.Clear(); btnKey = ""; } };
        row.Children.Add(bt);
      }
      Vis("NBtns", list.Count > 0);
    }

    static readonly string[] DropTypes = { ".pdf", ".jpg", ".jpeg", ".png", ".webp", ".gif" };
    void OnDrag(object o, DragEventArgs e) {
      if (e.Data.GetDataPresent(DataFormats.FileDrop)) {
        e.Effects = DragDropEffects.Copy;
        lastDrag = DateTime.Now;
        if (!dragging) {
          dragging = true;
          ShowPeek(null, "\uE898", "#FFFFFF", "nox", "Nox", "Dépose le fichier ici", "Nox te proposera où le ranger", 60000, false);
          Refresh();
        }
      } else e.Effects = DragDropEffects.None;
      e.Handled = true;
    }
    void OnDrop(object o, DragEventArgs e) {
      dragging = false;
      e.Handled = true;
      string[] files = e.Data.GetData(DataFormats.FileDrop) as string[];
      if (files == null || files.Length == 0) return;
      string f = files[0], ext = System.IO.Path.GetExtension(f).ToLowerInvariant(), name = System.IO.Path.GetFileName(f);
      Hashtable n = G(sync, "nox") as Hashtable;
      if (Array.IndexOf(DropTypes, ext) < 0)
        ShowPeek(null, "\uE783", "#1B1B1F", "#FFB3A3", "Nox", "Format non pris en charge", "PDF ou photo seulement", 4000, false);
      else if (new System.IO.FileInfo(f).Length > 5000000)
        ShowPeek(null, "\uE783", "#1B1B1F", "#FFB3A3", "Nox", "Fichier trop lourd", "5 Mo maximum", 4000, false);
      else if (n == null || !Bool(G(n, "ok")))
        ShowPeek(null, "\uE783", "#1B1B1F", "#FFB3A3", "Nox", "Nox est injoignable", "Vérifie que Tailscale est lancé", 4000, false);
      else {
        NoxCmd("file:" + f);
        ShowPeek(null, "\uE898", "#FFFFFF", "nox", "Nox", "Envoyé à Nox", name, 4000, false);
        if (files.Length > 1) Log("glisser-déposer : seul le premier fichier est envoyé");
      }
      Refresh();
    }

    // ---------------- Maison ----------------
    string houseKey = ""; int houseRev = 0;
    readonly string[][] Routines = { new[] { "je_pars", "Je pars", "\uE7E8" }, new[] { "je_rentre", "Je rentre", "\uE80F" },
                                     new[] { "bonne_nuit", "Bonne nuit", "\uE708" }, new[] { "tout_eteindre", "Tout éteindre", "\uEA80" } };
    void UpdateHouse(Hashtable h) {
      Panel routines = E<Panel>("HRoutines");
      if (routines.Children.Count == 0) {
        foreach (string[] r in Routines) {
          string nom = r[0], lib = r[1];
          Border chip = new Border(); chip.CornerRadius = new CornerRadius(15); chip.Padding = new Thickness(11, 5, 11, 5); chip.Margin = new Thickness(0, 0, 6, 0);
          chip.Background = Br("#38000000"); chip.Cursor = Cursors.Hand;
          StackPanel sp = new StackPanel(); sp.Orientation = Orientation.Horizontal;
          TextBlock ic = new TextBlock(); ic.Text = r[2]; ic.FontFamily = new FontFamily("Segoe Fluent Icons"); ic.FontSize = 11; ic.VerticalAlignment = VerticalAlignment.Center;
          TextBlock t = new TextBlock(); t.Text = lib; t.FontSize = 12; t.Margin = new Thickness(6, 0, 0, 0);
          sp.Children.Add(ic); sp.Children.Add(t); chip.Child = sp;
          chip.MouseLeftButtonUp += delegate {
            if (NoxCmd("house:routine:" + nom)) ShowToast("\uE80F", lib + " : c'est parti", "", Rgb("#F0D9AE"), -1, 1800); Refresh();
          };
          routines.Children.Add(chip);
        }
      }
      if (h == null) return;
      IEnumerable rooms = G(h, "pieces") as IEnumerable;
      List<Hashtable> list = new List<Hashtable>();
      string key = Str(G(h, "allumees")) + "/" + Str(G(h, "total")) + "|";
      if (rooms != null && !(rooms is string)) foreach (object o in rooms) { Hashtable p = U(o) as Hashtable; if (p != null) { list.Add(p); key += Str(G(p, "nom")) + Bool(G(p, "allumee")) + Str(G(p, "lum")) + ";"; } }
      foreach (string g in new List<string>(houseOverride.Keys)) if (DateTime.Now >= (DateTime)houseOverride[g][2]) houseOverride.Remove(g);
      key += "|" + houseOverride.Count;
      if (roomDragging) return;   // pas de redessin pendant qu'on règle une pièce
      E<TextBlock>("HSummary").Text = Str(G(h, "total")).Length > 0 ? Str(G(h, "allumees")) + " / " + Str(G(h, "total")) + " lampes allumées" : "";
      if (key == houseKey) return;
      houseKey = key; houseRev++;
      Panel grid = E<Panel>("HRooms"), petit = E<Panel>("WRooms"); grid.Children.Clear(); petit.Children.Clear();
      foreach (Hashtable p in list) {
        if (grid.Children.Count == 6) break;
        string groupe = Str(G(p, "groupe")), nom = Str(G(p, "nom"));
        bool on = Bool(G(p, "allumee"));
        int lum; if (!int.TryParse(Str(G(p, "lum")), out lum)) lum = on ? 100 : 0;
        if (on && lum > 1) lastLum[groupe] = lum;
        object[] ov;   // changement fait à l'instant : on garde ce qu'on vient de régler le temps que Hue suive
        if (houseOverride.TryGetValue(groupe, out ov) && DateTime.Now < (DateTime)ov[2]) { on = (bool)ov[0]; lum = (int)ov[1]; }
        grid.Children.Add(RoomTile(groupe, nom, on, lum, false));
        if (petit.Children.Count < 4) petit.Children.Add(RoomTile(groupe, nom, on, lum, true));   // 5.0 : les premières pièces, sur « Maintenant »
      }
      Vis("WRooms", list.Count > 0);
      Vis("HEmpty", list.Count == 0);
      if (list.Count == 0) E<TextBlock>("HEmpty").Text = "Pas de lumières trouvées (Hue indisponible ?)";
    }

    // tuile de pièce façon Centre de contrôle : toucher = allumer / éteindre, glisser = luminosité
    Dictionary<string, object[]> houseOverride = new Dictionary<string, object[]>();
    Dictionary<string, int> lastLum = new Dictionary<string, int>();   // dernière luminosité vue pièce allumée
    bool roomDragging;
    // La partie claire suit la luminosité ; le texte passe en foncé là où elle le recouvre (deux textes superposés).
    FrameworkElement RoomTile(string groupe, string nom, bool on0, int lum0, bool mini) {
      bool on = on0; int lum = Math.Max(1, Math.Min(100, lum0));
      double haut = mini ? 40 : 48;
      Grid tile = new Grid(); tile.Margin = new Thickness(0, 0, 6, mini ? 0 : 6); tile.Height = haut; tile.Cursor = Cursors.Hand;
      tile.Background = Br("#42000000");
      Grid clair = new Grid(); clair.Background = Br("#F0D9AE"); clair.IsHitTestVisible = false;
      TextBlock[] ics = new TextBlock[2], etats = new TextBlock[2];
      for (int i = 0; i < 2; i++) {
        Brush encre = i == 0 ? (Brush)Brushes.White : Br("#1B1B1F");
        StackPanel sp = new StackPanel(); sp.Orientation = Orientation.Horizontal; sp.VerticalAlignment = VerticalAlignment.Center; sp.IsHitTestVisible = false;
        TextBlock a = new TextBlock(); a.Text = nom; a.FontSize = 12.5; a.FontWeight = FontWeights.SemiBold; a.TextTrimming = TextTrimming.CharacterEllipsis; a.Foreground = encre;
        if (mini) { sp.HorizontalAlignment = HorizontalAlignment.Center; a.MaxWidth = 78; sp.Children.Add(a); }
        else {
          sp.Margin = new Thickness(15, 0, 10, 0);
          ics[i] = new TextBlock(); ics[i].FontFamily = new FontFamily("Segoe Fluent Icons"); ics[i].FontSize = 14; ics[i].VerticalAlignment = VerticalAlignment.Center; ics[i].Foreground = encre;
          etats[i] = new TextBlock(); etats[i].FontSize = 11; etats[i].Foreground = i == 0 ? Br("#E6FFFFFF") : Br("#3B3428");
          StackPanel tx = new StackPanel(); tx.Margin = new Thickness(9, 0, 0, 0); a.MaxWidth = 82;
          tx.Children.Add(a); tx.Children.Add(etats[i]); sp.Children.Add(ics[i]); sp.Children.Add(tx);
        }
        if (i == 0) tile.Children.Add(sp); else clair.Children.Add(sp);
      }
      tile.Children.Add(clair);
      Action paint = delegate {
        for (int i = 0; i < 2 && !mini; i++) { ics[i].Text = on ? "\uEA80" : "\uE781"; etats[i].Text = on ? lum + " %" : "éteinte"; }
        clair.Clip = new RectangleGeometry(new Rect(0, 0, on ? tile.ActualWidth * lum / 100.0 : 0, haut));
      };
      tile.SizeChanged += delegate { tile.Clip = Fx.Galet(0, 0, tile.ActualWidth, haut, haut / 2); paint(); };
      paint();
      double startX = 0; bool moved = false;
      tile.MouseLeftButtonDown += delegate(object o, MouseButtonEventArgs ev) { startX = ev.GetPosition(tile).X; moved = false; tile.CaptureMouse(); ev.Handled = true; };
      tile.MouseMove += delegate(object o, MouseEventArgs ev) {
        if (!tile.IsMouseCaptured) return;
        double xx = ev.GetPosition(tile).X;
        if (!moved && Math.Abs(xx - startX) < 5) return;
        moved = true; roomDragging = true;
        lum = (int)Math.Round(Math.Max(1, Math.Min(100, xx / Math.Max(1, tile.ActualWidth) * 100)));
        on = true; paint();
      };
      tile.MouseLeftButtonUp += delegate(object o, MouseButtonEventArgs ev) {
        if (!tile.IsMouseCaptured) return;
        tile.ReleaseMouseCapture(); ev.Handled = true;
        if (!moved) {
          on = !on;
          int known; bool hasLast = lastLum.TryGetValue(groupe, out known);
          if (on && hasLast) lum = known;   // dernière luminosité connue de cette pièce (jamais 1 % : c'est ce que Hue annonce quand la pièce est éteinte)
          else if (on) lum = 100;           // inconnue : affichage provisoire, l'état réel arrive après la relecture
          paint(); SendLight(groupe, on, on ? -1 : 0);
          houseOverride[groupe] = new object[] { on, lum, DateTime.Now.AddSeconds(on && !hasLast ? 2 : 6) };
        } else {
          SendLight(groupe, true, lum);
          houseOverride[groupe] = new object[] { on, lum, DateTime.Now.AddSeconds(6) };
        }
        roomDragging = false;
      };
      return tile;
    }
    // envoi direct à l'appli de Nox (sans attendre le fil de fond) : la lampe réagit tout de suite
    readonly JavaScriptSerializer json = new JavaScriptSerializer();
    void SendLight(string groupe, bool on, int lum) {
      string url = Str(G(sync, "noxUrl"));
      if (url.Length == 0) { NoxCmd("house:piece:" + groupe + ":" + (on ? "1" : "0")); return; }
      Dictionary<string, object> body = new Dictionary<string, object>();
      body["action"] = "piece"; body["groupe"] = groupe; body["allumer"] = on; body["leger"] = true;
      if (on && lum > 0) body["luminosite"] = lum;   // lum < 0 : simple allumage, Hue remet la lampe comme elle était
      string data = json.Serialize(body);
      Task.Run(new Action(delegate {
        try {
          HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url.TrimEnd('/') + "/api/lumiere");
          req.Method = "POST"; req.ContentType = "application/json"; req.Headers["X-Jarvis"] = "1"; req.Timeout = 8000; req.UserAgent = "MathisDynamicIsland/1.0";
          byte[] bb = Encoding.UTF8.GetBytes(data);
          using (System.IO.Stream s = req.GetRequestStream()) s.Write(bb, 0, bb.Length);
          using (WebResponse r = req.GetResponse()) { }
          sync["houseRefresh"] = true;   // relire l'état réel juste après
        } catch (Exception ex) { win.Dispatcher.BeginInvoke(new Action(delegate { Log("lumière : " + ex.Message); ShowToast("\uE781", "La lumière ne répond pas", "", Rgb("#FFB3A3"), -1, 2200); Refresh(); })); }
      }));
    }

    // ---------------- vue agrandie (4.60) ----------------
    bool big, queueBusy; int queueRev; DateTime queueAt = DateTime.MinValue; string queueTitle = "";
    void ToggleBig(MenuItem mi) {
      big = !big;
      mi.Header = big ? "Revenir à la taille normale" : "Agrandir la vue";
      WinW = big ? 800 : 600; WinH = big ? 560 : 440; Cx = WinW / 2;
      win.Width = WinW; win.Height = WinH + Bord;
      root.Width = WinW; root.Height = WinH; clipHost.Width = WinW; clipHost.Height = WinH;
      E<FrameworkElement>("Amb").Width = WinW; E<FrameworkElement>("Amb").Height = WinH;
      Vis("MBig", big);
      Place();
      expKey = ""; queueAt = DateTime.MinValue;
      Refresh();
      Log("vue " + (big ? "agrandie" : "normale"));
    }
    // appel simple à Nox ; « fini » reçoit la réponse (ou null si ça n'a pas marché)
    void PostNox(string path, Dictionary<string, object> body, Action<string> fini) {
      string url = Str(G(sync, "noxUrl"));
      if (url.Length == 0) { if (fini != null) fini(null); return; }
      string data = json.Serialize(body);
      Task.Run(new Action(delegate {
        string txt = null;
        try {
          HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url.TrimEnd('/') + path);
          req.Method = "POST"; req.ContentType = "application/json"; req.Headers["X-Jarvis"] = "1"; req.Timeout = 8000; req.UserAgent = "MathisDynamicIsland/1.0";
          byte[] bb = Encoding.UTF8.GetBytes(data);
          using (System.IO.Stream s = req.GetRequestStream()) s.Write(bb, 0, bb.Length);
          using (WebResponse r = req.GetResponse())
          using (System.IO.StreamReader rd = new System.IO.StreamReader(r.GetResponseStream(), Encoding.UTF8)) txt = rd.ReadToEnd();
        } catch (Exception ex) { string m = ex.Message; win.Dispatcher.BeginInvoke(new Action(delegate { Log("musique : " + m); })); }
        win.Dispatcher.BeginInvoke(new Action(delegate { if (fini != null) fini(txt); }));
      }));
    }
    void LoadQueue() {
      if (queueBusy) return;
      queueBusy = true; queueAt = DateTime.Now; queueTitle = E<TextBlock>("ETitle").Text;
      Dictionary<string, object> body = new Dictionary<string, object>();
      body["action"] = "file"; body["leger"] = true;
      PostNox("/api/musique", body, delegate(string txt) {
        queueBusy = false;
        if (txt != null) ShowQueue(txt);
      });
    }
    TextBlock QText(string t, double size, string color) {
      TextBlock x = new TextBlock(); x.Text = t; x.FontSize = size; x.Foreground = Br(color); x.TextTrimming = TextTrimming.CharacterEllipsis;
      return x;
    }
    // petite pochette envoyée par Nox (« data:image/...;base64,... ») ; null si absente ou illisible
    ImageSource Cover(string data) {
      int i = data.IndexOf("base64,");
      if (!data.StartsWith("data:image") || i < 0) return null;
      try {
        BitmapImage bi = new BitmapImage();
        bi.BeginInit(); bi.CacheOption = BitmapCacheOption.OnLoad; bi.StreamSource = new System.IO.MemoryStream(Convert.FromBase64String(data.Substring(i + 7))); bi.EndInit(); bi.Freeze();
        return bi;
      } catch { return null; }
    }
    // une ligne : pochette carrée à gauche, texte à droite
    Grid CoverRow(string pochette, double size, FrameworkElement content) {
      Grid g = new Grid();
      g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
      g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
      Border c = new Border(); c.Width = size; c.Height = size; c.CornerRadius = new CornerRadius(9); c.Background = Br("#24242A");
      ImageSource img = Cover(pochette);
      if (img != null) { ImageBrush ib = new ImageBrush(img); ib.Stretch = Stretch.UniformToFill; c.Background = ib; }
      content.Margin = new Thickness(10, 0, 0, 0); content.VerticalAlignment = VerticalAlignment.Center;
      Grid.SetColumn(content, 1);
      g.Children.Add(c); g.Children.Add(content);
      return g;
    }
    void ShowQueue(string txt) {
      Dictionary<string, object> r = null, m = null;
      try { r = json.DeserializeObject(txt) as Dictionary<string, object>; } catch { }
      if (r != null && r.ContainsKey("message")) m = r["message"] as Dictionary<string, object>;
      if (m == null) return;
      Panel q = E<Panel>("MQueue"), lists = E<Panel>("MLists");
      q.Children.Clear(); lists.Children.Clear();
      System.Collections.IEnumerable av = m.ContainsKey("a_venir") ? m["a_venir"] as System.Collections.IEnumerable : null;
      if (av != null) foreach (object o in av) {
        Dictionary<string, object> t = o as Dictionary<string, object>;
        if (t == null || q.Children.Count == 5) continue;
        StackPanel txtp = new StackPanel();
        txtp.Children.Add(QText(Str(t.ContainsKey("titre") ? t["titre"] : null), 12.5, "#FFFFFF"));
        txtp.Children.Add(QText(Str(t.ContainsKey("artiste") ? t["artiste"] : null), 11, "#E6FFFFFF"));
        Grid row = CoverRow(Str(t.ContainsKey("pochette") ? t["pochette"] : null), 36, txtp);
        row.Margin = new Thickness(0, 0, 0, 6);
        q.Children.Add(row);
      }
      Vis("MQueueEmpty", q.Children.Count == 0);
      System.Collections.IEnumerable pls = m.ContainsKey("playlists") ? m["playlists"] as System.Collections.IEnumerable : null;
      if (pls != null) foreach (object o in pls) {
        Dictionary<string, object> pd = o as Dictionary<string, object>;
        if (pd == null || lists.Children.Count == 5) continue;
        string nom = Str(pd.ContainsKey("nom") ? pd["nom"] : null), uri = Str(pd.ContainsKey("uri") ? pd["uri"] : null);
        if (uri.Length == 0) continue;
        Border chip = new Border(); chip.CornerRadius = new CornerRadius(14); chip.Padding = new Thickness(5, 5, 10, 5); chip.Margin = new Thickness(0, 0, 0, 4);
        chip.Background = Br("#16FFFFFF"); chip.Cursor = Cursors.Hand;
        chip.Child = CoverRow(Str(pd.ContainsKey("pochette") ? pd["pochette"] : null), 32, QText(nom, 12.5, "#FFFFFF"));
        chip.MouseLeftButtonUp += delegate(object o2, MouseButtonEventArgs ev) {
          ev.Handled = true;
          Dictionary<string, object> body = new Dictionary<string, object>();
          body["action"] = "playlist"; body["uri"] = uri; body["leger"] = true;
          PostNox("/api/musique", body, delegate(string rep) {
            if (rep == null) ShowToast("\uEC4F", "La lecture n'a pas démarré", "", Rgb("#FFB3A3"), -1, 2200);
            else { ShowToast("\uEC4F", nom, "", Rgb("#FFFFFF"), -1, 1800); queueAt = DateTime.MinValue; }
            Refresh();
          });
        };
        lists.Children.Add(chip);
      }
      queueRev++; expKey = "";
      Refresh();
    }

    // ---------------- notifications Windows (WhatsApp, Snapchat, Lien avec Windows…) ----------------
    List<object[]> notifWait = new List<object[]>();   // { notification, heure d'arrivée }
    void NotifTick() {
      System.Collections.Concurrent.ConcurrentQueue<object> q = G(sync, "winnotifs") as System.Collections.Concurrent.ConcurrentQueue<object>;
      if (q == null) return;
      object o;
      while (q.TryDequeue(out o)) { Hashtable h = U(o) as Hashtable; if (h != null) { notifWait.Add(new object[] { h, DateTime.Now }); NotifRemember(h); } }
      DateTime now = DateTime.Now;
      notifWait.RemoveAll(delegate(object[] x) { return (now - (DateTime)x[1]).TotalSeconds > 60; });   // trop vieille : on laisse tomber
      if (notifWait.Count == 0 || expandedOn || typing || talking || hiddenFs || now < peekUntil) return;
      if (notifWait.Count > 3) {   // rafale : un seul résumé
        List<string> apps = new List<string>();
        foreach (object[] x in notifWait) { string a = Str(G((Hashtable)x[0], "app")); if (!apps.Contains(a)) apps.Add(a); }
        ShowPeek(null, "", "#FFFFFF", "#36363D", "Notifications", notifWait.Count + " nouvelles notifications", string.Join(", ", apps.ToArray()), 4500, false);
        notifWait.Clear(); Refresh(); return;
      }
      Hashtable n = (Hashtable)notifWait[0][0];
      notifWait.RemoveAt(0);
      string app = Str(G(n, "app")), title = Str(G(n, "title")), body = Str(G(n, "body"));
      Hashtable nx = G(sync, "nox") as Hashtable;
      bool sms = PhoneApp(app) && title.Length > 0 && body.Length > 0 && nx != null && Bool(G(nx, "ok"));
      if (sms) { smsNom = title.Length > 80 ? title.Substring(0, 80) : title; smsExtrait = body.Length > 300 ? body.Substring(0, 300) : body; smsAt = DateTime.Now; replyOn = false; }
      if (title.Length == 0) title = app;
      if (title.Length > 60) title = title.Substring(0, 59).TrimEnd() + "…";
      if (body.Length > 90) body = body.Substring(0, 89).TrimEnd() + "…";
      ShowPeek(G(n, "logo") as ImageSource, "", "#FFFFFF", "#36363D", sms ? app + " · survole pour répondre" : app, title, body, sms ? 7000 : 4500, false);
      peekIsSms = sms;
      Refresh();
    }

    // ---------------- v4.52 : historique des dernières notifications (onglet « Notifs ») ----------------
    // en mémoire seulement (jamais écrit sur le disque) : vidé au redémarrage de la pilule
    const int NotifMax = 10;
    List<object[]> notifHist = new List<object[]>();   // { appli, titre, texte, logo, heure }
    int notifRev, notifShownRev = -1;
    void NotifRemember(Hashtable n) {
      string app = Str(G(n, "app")), title = Str(G(n, "title")), body = Str(G(n, "body"));
      if (title.Length == 0 && body.Length == 0) return;
      notifHist.Insert(0, new object[] { app, title, body, G(n, "logo") as ImageSource, DateTime.Now });
      if (notifHist.Count > NotifMax) notifHist.RemoveRange(NotifMax, notifHist.Count - NotifMax);
      notifRev++;
    }
    void RenderNotifs() {
      if (notifShownRev == notifRev && notifRev > 0) return;
      notifShownRev = notifRev;
      Panel list = E<Panel>("NotifList");
      list.Children.Clear();
      if (notifHist.Count == 0) {
        TextBlock vide = new TextBlock(); vide.Text = "Aucune notification depuis le démarrage de la pilule.";
        vide.FontSize = 12.5; vide.Foreground = Br("#B8B8C2"); vide.Margin = new Thickness(2, 6, 0, 6);
        list.Children.Add(vide);
      }
      int i = 0;
      foreach (object[] x in notifHist) {
        if (i++ >= 5) break;   // 5 visibles : la vue reste compacte
        string app = (string)x[0], title = (string)x[1], body = (string)x[2]; ImageSource logo = x[3] as ImageSource; DateTime at = (DateTime)x[4];
        Grid row = new Grid(); row.Margin = new Thickness(0, 0, 0, 8);
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        Border ic = new Border(); ic.Width = 28; ic.Height = 28; ic.CornerRadius = new CornerRadius(9); ic.Background = Br("#1FFFFFFF");
        ic.VerticalAlignment = VerticalAlignment.Top; ic.Margin = new Thickness(0, 1, 10, 0);
        if (logo != null) { Image im = new Image(); im.Source = logo; im.Width = 18; im.Height = 18; ic.Child = im; }
        else { TextBlock g = new TextBlock(); g.Text = "\uEA8F"; g.FontFamily = new FontFamily("Segoe Fluent Icons"); g.FontSize = 13; g.Foreground = Br("#B8B8C2");
               g.HorizontalAlignment = HorizontalAlignment.Center; g.VerticalAlignment = VerticalAlignment.Center; ic.Child = g; }
        row.Children.Add(ic);
        StackPanel sp = new StackPanel(); Grid.SetColumn(sp, 1);
        TextBlock head = new TextBlock(); head.FontSize = 11; head.Foreground = Br("#B8B8C2"); head.TextTrimming = TextTrimming.CharacterEllipsis;
        head.Text = (app.Length > 0 ? app + " · " : "") + Ago(at);
        TextBlock t = new TextBlock(); t.FontSize = 12.5; t.FontWeight = FontWeights.SemiBold; t.TextTrimming = TextTrimming.CharacterEllipsis;
        t.Text = title.Length > 0 ? title : app;
        sp.Children.Add(head); sp.Children.Add(t);
        if (body.Length > 0) {
          TextBlock b = new TextBlock(); b.FontSize = 12; b.Foreground = Br("#B8B8C2"); b.TextTrimming = TextTrimming.CharacterEllipsis;
          b.Text = body.Replace("\r", " ").Replace("\n", " "); sp.Children.Add(b);
        }
        row.Children.Add(sp);
        list.Children.Add(row);
      }
      Vis("NotifClear", notifHist.Count > 0);
    }
    static string Ago(DateTime at) {
      TimeSpan d = DateTime.Now - at;
      if (d.TotalMinutes < 1) return "à l'instant";
      if (d.TotalMinutes < 60) return "il y a " + (int)d.TotalMinutes + " min";
      return at.Date == DateTime.Today ? at.ToString("HH:mm") : at.ToString("dd/MM HH:mm");
    }

    // ---------------- répondre à un SMS (notification « Mobile connecté ») ----------------
    // La réponse passe par Nox : numéro du message reçu, puis Confirmer / Annuler comme tout SMS (rien ne part avant).
    string smsNom = "", smsExtrait = ""; DateTime smsAt = DateTime.MinValue; bool replyOn;
    static bool PhoneApp(string app) {
      string a = (app ?? "").ToLowerInvariant();
      return a.Contains("mobile connect") || a.Contains("lien avec windows") || a.Contains("phone link") || a.Contains("votre téléphone") || a.Contains("your phone");
    }
    void UpdateSmsReply() {
      if (smsNom.Length > 0 && !replyOn && (DateTime.Now - smsAt).TotalMinutes > 15) smsNom = "";   // trop vieux : on n'y répond plus d'ici
      bool show = smsNom.Length > 0;
      Vis("NSms", show);
      if (!show) { replyOn = false; E<TextBlock>("NPh").Text = "Écris à Nox, ou maintiens le micro pour lui parler"; return; }
      E<TextBlock>("NSmsWho").Text = (replyOn ? "Réponse SMS à " : "SMS de ") + smsNom;
      E<TextBlock>("NSmsText").Text = smsExtrait;
      Vis("BSmsReply", !replyOn);
      E<TextBlock>("NPh").Text = replyOn ? "Ta réponse à " + smsNom + ", puis Entrée" : "Écris à Nox, ou maintiens le micro pour lui parler";
    }
    void StartSmsReply() {
      if (smsNom.Length == 0) return;
      replyOn = true; smsAt = DateTime.Now;
      UpdateSmsReply();
      if (page != "PgNox") ShowPage("PgNox", 0);
      StartTyping();
      Refresh();
    }

    // ---------------- cœur Spotify : liker le titre en cours (par Nox, API Spotify) ----------------
    string likeTrack = ""; bool liked, likeKnown, likeAvailable, likePending; DateTime likeQueryAt = DateTime.MaxValue; int likeTries; double likeSeen;
    void LikeTick() {
      Hashtable md = Media();
      bool sp = md != null && AppName(Str(G(md, "app"))) == "Spotify";
      Hashtable n = G(sync, "nox") as Hashtable;
      bool noxOk = n != null && Bool(G(n, "ok"));
      E<Button>("BLike").Visibility = sp && noxOk ? Visibility.Visible : Visibility.Collapsed;   // toujours visible sur Spotify (grisé tant que l'état n'est pas connu)
      if (!sp) { likeTrack = ""; return; }
      string title = Str(G(md, "title"));
      if (title != likeTrack) {
        likeTrack = title; likeKnown = false; likeTries = 0; likePending = false;
        likeQueryAt = DateTime.Now.AddMilliseconds(1200);   // Spotify met un instant à suivre le changement de titre
        LikeLook(false, false);
      }
      if (DateTime.Now >= likeQueryAt && noxOk) { likeQueryAt = DateTime.MaxValue; likeTries++; Cmd("likeetat"); }
      Hashtable r = G(sync, "liked") as Hashtable;
      if (r == null) return;
      double nn = Num(G(r, "n"));
      if (nn == likeSeen) return;
      likeSeen = nn;
      string err = Str(G(r, "err")), t = Str(G(r, "titre"));
      if (err.Length > 0) {
        if (likePending) { likePending = false; liked = !liked; LikeLook(liked, likeKnown); }
        Log("like : " + err);
        if (err.Contains("connexion_spotify")) ShowPeek(null, "", "#FFFFFF", "#24242A", "Spotify", "Likes pas encore autorisés", "Une commande à lancer une fois sur le serveur", 5000, false);
        else if (likeTries < 3) likeQueryAt = DateTime.Now.AddSeconds(3);
        return;
      }
      if (!likeAvailable) Log("like : état reçu de Nox");
      likeAvailable = true;
      if (t.Length > 0 && !SameTitle(t, likeTrack)) {   // Spotify parle encore du titre précédent
        if (likeTries < 4) likeQueryAt = DateTime.Now.AddSeconds(2);
        return;
      }
      likePending = false;
      liked = Bool(G(r, "aime")); likeKnown = true;
      LikeLook(liked, true);
    }
    static bool SameTitle(string a, string b) {
      a = a.Trim().ToLowerInvariant(); b = b.Trim().ToLowerInvariant();
      return a.Length > 0 && b.Length > 0 && (a == b || a.StartsWith(b) || b.StartsWith(a));
    }
    void LikeLook(bool on, bool known) {
      TextBlock ico = E<TextBlock>("BLikeIco");
      ico.Text = on ? "" : "";
      ico.Foreground = on ? Br("#FFFFFF") : Br("#B8B8C2");
      ico.Opacity = known ? 1 : 0.4;
      E<Button>("BLike").ToolTip = on ? "Retirer des Titres likés" : "Ajouter aux Titres likés";
    }
    void ToggleLike() {
      if (!likeKnown) { likeTries = 0; likeQueryAt = DateTime.Now; return; }   // état pas encore connu : on le redemande, pas de clic à l'aveugle
      liked = !liked; likePending = true;
      LikeLook(liked, true);
      TextBlock ico = E<TextBlock>("BLikeIco");
      ScaleTransform sc = ico.RenderTransform as ScaleTransform;
      if (sc == null) { sc = new ScaleTransform(1, 1); ico.RenderTransform = sc; ico.RenderTransformOrigin = new Point(0.5, 0.5); }
      sc.BeginAnimation(ScaleTransform.ScaleXProperty, null); sc.BeginAnimation(ScaleTransform.ScaleYProperty, null);
      sc.ScaleX = liked ? 0.55 : 0.8; sc.ScaleY = liked ? 0.55 : 0.8;
      Anim(sc, ScaleTransform.ScaleXProperty, 1, 450, 0, Back(liked ? 1.8 : 0.6));
      Anim(sc, ScaleTransform.ScaleYProperty, 1, 450, 0, Back(liked ? 1.8 : 0.6));
      Cmd(liked ? "like:1" : "like:0");
    }

    // ---------------- presse-papiers commun ----------------
    // 4.70 : un texte envoyé par le téléphone va dans le presse-papiers du PC (l'autre sens est parti avec le panneau de droite, 5.0)
    void PhoneCopy() {
      System.Collections.Concurrent.ConcurrentQueue<string> q = G(sync, "copies") as System.Collections.Concurrent.ConcurrentQueue<string>;
      string t = null, dernier = null;
      while (q != null && q.TryDequeue(out t)) dernier = t;
      if (string.IsNullOrEmpty(dernier)) return;
      Exception rate = null;
      for (int i = 0; i < 3; i++) {   // une autre appli peut tenir le presse-papiers un instant
        try { Clipboard.SetText(dernier); rate = null; break; } catch (Exception ex) { rate = ex; System.Threading.Thread.Sleep(40); }
      }
      if (rate != null) { Log("copie du téléphone : " + rate.Message); return; }
      ShowPeek(null, "\uE8EA", "#1B1B1F", "#A9D6C2", "Presse-papiers", "Copié depuis le téléphone", "Colle-le où tu veux (Ctrl+V)", 4000, false);
      Log("presse-papiers : texte reçu du téléphone");   // jamais le contenu
    }

    // ---------------- État du PC : seulement l'alerte « processeur très chargé » ----------------
    bool sysBusy; DateTime? cpuHighSince; DateTime nextSysAlert = DateTime.MinValue;
    // toutes les 2 s, très léger
    void PollSys() {
      if (sysBusy) return;
      sysBusy = true;
      Task.Run(new Action(delegate {
        double cpu = -1;
        try { cpu = SysMon.Cpu(); } catch (Exception ex) { win.Dispatcher.BeginInvoke(new Action(delegate { Log("état du PC : " + ex.Message); })); }
        win.Dispatcher.BeginInvoke(new Action(delegate { sysBusy = false; if (cpu >= 0) Safe("état du PC", delegate { OnSys(cpu); }); }));
      }));
    }
    // alerte discrète si le processeur reste saturé (jamais en plein écran) ; v4.53 : plus d'alerte mémoire (demande de Mathis)
    void OnSys(double cpu) {
      DateTime now = DateTime.Now;
      if (hiddenFs || cpu < 95) { cpuHighSince = null; return; }
      if (!cpuHighSince.HasValue) cpuHighSince = now;
      if ((now - cpuHighSince.Value).TotalSeconds < 30 || now < nextSysAlert || expandedOn) return;
      nextSysAlert = now.AddMinutes(15);
      ShowToast("\uE7BA", "Processeur très chargé", string.Format("{0:0} %", cpu), Rgb("#F0D9AE"), -1, 3500);
      Refresh();
    }

    // ---------------- Agenda ----------------
    List<Hashtable> week = new List<Hashtable>();
    string weekKey = "", selDate = "";
    int agendaRev = 0;
    void UpdateAgenda(IEnumerable data) {
      if (data == null || data is string) return;
      List<Hashtable> days = new List<Hashtable>();
      string key = "";
      foreach (object o in data) {
        Hashtable d = U(o) as Hashtable; if (d == null) continue;
        days.Add(d);
        key += Str(G(d, "date")) + ":";
        IEnumerable ev = G(d, "evts") as IEnumerable;
        if (ev != null && !(ev is string)) foreach (object e in ev) { Hashtable h = U(e) as Hashtable; if (h != null) key += Str(G(h, "debut")) + Str(G(h, "titre")) + ";"; }
      }
      string today = DateTime.Now.ToString("yyyy-MM-dd");
      if (key == weekKey && (selDate.Length == 0 || string.Compare(selDate, today) >= 0)) return;
      weekKey = key; week = days;
      if (selDate.Length == 0 || string.Compare(selDate, today) < 0) selDate = today;
      RenderAgenda();
    }
    static DateTime ParseDay(string s) { DateTime d; return DateTime.TryParseExact(s, "yyyy-MM-dd", null, System.Globalization.DateTimeStyles.None, out d) ? d : DateTime.Today; }
    List<Hashtable> EventsOf(Hashtable day) {
      List<Hashtable> l = new List<Hashtable>();
      IEnumerable ev = G(day, "evts") as IEnumerable;
      if (ev != null && !(ev is string)) foreach (object e in ev) { Hashtable h = U(e) as Hashtable; if (h != null) l.Add(h); }
      return l;
    }
    void RenderAgenda() {
      agendaRev++;
      Panel daysRow = E<Panel>("ADays"), list = E<Panel>("AList");
      daysRow.Children.Clear(); list.Children.Clear();
      string today = DateTime.Now.ToString("yyyy-MM-dd");
      Hashtable sel = null;
      foreach (Hashtable d in week) {
        string ds = Str(G(d, "date"));
        DateTime dt = ParseDay(ds);
        bool isSel = ds == selDate, isToday = ds == today;
        if (isSel) sel = d;
        string lettre = dt.ToString("ddd", fr).Replace(".", "");
        lettre = char.ToUpper(lettre[0]) + lettre.Substring(1);
        StackPanel sp = new StackPanel(); sp.HorizontalAlignment = HorizontalAlignment.Center;
        TextBlock t1 = new TextBlock(); t1.Text = lettre; t1.FontSize = 11; t1.Foreground = Br("#E6FFFFFF"); t1.HorizontalAlignment = HorizontalAlignment.Center;
        Border num = new Border(); num.Width = 26; num.Height = 26; num.CornerRadius = new CornerRadius(13); num.Margin = new Thickness(0, 3, 0, 2);
        num.Background = isToday ? Br("#F7F7F9") : (isSel ? Br("#33FFFFFF") : Brushes.Transparent);
        TextBlock t2 = new TextBlock(); t2.Text = dt.Day.ToString(); t2.FontSize = 14; t2.FontWeight = FontWeights.SemiBold; if (isToday) t2.Foreground = Br("#1B1B1F");
        t2.HorizontalAlignment = HorizontalAlignment.Center; t2.VerticalAlignment = VerticalAlignment.Center;
        num.Child = t2;
        Ellipse dot = new Ellipse(); dot.Width = 4; dot.Height = 4; dot.HorizontalAlignment = HorizontalAlignment.Center;
        dot.Fill = EventsOf(d).Count > 0 ? (Brush)Br("#E6FFFFFF") : Brushes.Transparent;
        sp.Children.Add(t1); sp.Children.Add(num); sp.Children.Add(dot);
        if (isSel && !isToday) num.BorderBrush = Br("#66FFFFFF");
        Border cell = new Border(); cell.Background = Brushes.Transparent; cell.Cursor = Cursors.Hand; cell.Child = sp;
        cell.CornerRadius = new CornerRadius(14); cell.Padding = new Thickness(0, 2, 0, 2);
        if (isSel) cell.Background = Br("#14FFFFFF");
        string target = ds;
        cell.MouseLeftButtonUp += delegate { selDate = target; RenderAgenda(); Refresh(); };
        daysRow.Children.Add(cell);
      }
      DateTime selDt = ParseDay(selDate);
      string m = selDt.ToString("dddd d MMMM", fr);
      E<TextBlock>("AMonth").Text = selDate == today ? "Aujourd'hui · " + m : char.ToUpper(m[0]) + m.Substring(1);
      List<Hashtable> evs = sel == null ? new List<Hashtable>() : EventsOf(sel);
      if (evs.Count == 0) {
        TextBlock empty = new TextBlock(); empty.Text = "Rien de prévu."; empty.FontSize = 12.5; empty.Foreground = Br("#E6FFFFFF"); empty.Margin = new Thickness(2, 2, 0, 2);
        list.Children.Add(empty);
      }
      int shown = 0;
      foreach (Hashtable ev in evs) {
        if (shown == 3) {
          TextBlock more = new TextBlock(); more.Text = "+ " + (evs.Count - 3) + " autre" + (evs.Count - 3 > 1 ? "s" : ""); more.FontSize = 12; more.Foreground = Br("#E6FFFFFF"); more.Margin = new Thickness(13, 2, 0, 0);
          list.Children.Add(more); break;
        }
        shown++;
        string titre = Str(G(ev, "titre")), debut = Str(G(ev, "debut")), fin = Str(G(ev, "fin")), lieu = Str(G(ev, "lieu")), lien = Str(G(ev, "lien"));
        bool journee = Bool(G(ev, "journee"));
        DockPanel row = new DockPanel(); row.Margin = new Thickness(0, 0, 0, 6); row.Background = Brushes.Transparent;
        Border bar = new Border(); bar.Width = 3; bar.CornerRadius = new CornerRadius(1.5); bar.Background = Br(EventColor); bar.Margin = new Thickness(0, 1, 10, 1);
        DockPanel.SetDock(bar, Dock.Left);
        StackPanel txt = new StackPanel();
        TextBlock a = new TextBlock(); a.Text = titre; a.FontSize = 13; a.FontWeight = FontWeights.SemiBold; a.TextTrimming = TextTrimming.CharacterEllipsis;
        TextBlock b = new TextBlock(); b.FontSize = 11.5; b.Foreground = Br("#E6FFFFFF"); b.TextTrimming = TextTrimming.CharacterEllipsis;
        b.Text = (journee ? "Toute la journée" : debut + (fin.Length > 0 ? " – " + fin : "")) + (lieu.Length > 0 ? "  ·  " + lieu : "");
        txt.Children.Add(a); txt.Children.Add(b);
        row.Children.Add(bar); row.Children.Add(txt);
        if (lien.Length > 0) {
          row.Cursor = Cursors.Hand;
          string url = lien;
          row.MouseLeftButtonUp += delegate { try { System.Diagnostics.Process.Start(url); } catch (Exception ex) { Log("agenda : " + ex.Message); } };
        }
        list.Children.Add(row);
      }
    }

    // « 2026-11-04T20:22:09+01:00 » -> « Aujourd'hui · 20:22 »
    string NiceTime(string iso) {
      DateTimeOffset d;
      if (!DateTimeOffset.TryParse(iso, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.None, out d)) return iso;
      DateTime l = d.LocalDateTime;
      string jour = l.Date == DateTime.Today ? "Aujourd'hui" : (l.Date == DateTime.Today.AddDays(-1) ? "Hier" : l.ToString("ddd d MMM", fr).Replace(".", ""));
      return jour + " · " + l.ToString("HH:mm");
    }

    // ---------------- voix dans la pilule ----------------
    readonly Voice voice = new Voice();
    bool talking, musicPausedByVoice; DateTime resumeMusicAt = DateTime.MinValue; string voiceState = "";
    void TalkStart() {
      string u = Str(G(sync, "noxUrl"));
      if (u.Length == 0) { ShowPeek(null, "\uE720", "#1B1B1F", "#FFB3A3", "Nox", "Nox est introuvable", "Vérifie que Tailscale est lancé", 4000, false); Refresh(); return; }
      talking = true; Hover();
      if (Playing()) { Cmd("play"); musicPausedByVoice = true; }   // on baisse le rideau sur la musique pendant qu'on parle
      resumeMusicAt = DateTime.MaxValue;
      ((TextBlock)E<Button>("BMic").Content).Foreground = Br("#FFB3A3");
      voice.PressStart(u);
    }
    void TalkEnd() {
      if (!talking) return;
      talking = false;
      ((TextBlock)E<Button>("BMic").Content).Foreground = Brushes.White;
      voice.PressEnd();
      resumeMusicAt = DateTime.Now.AddSeconds(25);   // filet : la musique revient même si Nox ne répond pas
      Hover();
    }
    void VoiceState(string st) {
      voiceState = st;
      TextBlock s = E<TextBlock>("NState");
      if (st == "ecoute") s.Text = "t'écoute…";
      else if (st == "reflechit") s.Text = "réfléchit…";
      else if (st == "parle") s.Text = "parle…";
      else if (st.StartsWith("erreur:")) { s.Text = "en ligne"; ShowPeek(null, "\uE720", "#1B1B1F", "#FFB3A3", "Nox", "Vocal indisponible", st.Substring(7), 5000, false); Refresh(); }
      else s.Text = "en ligne";
    }
    void ShowVoiceText(string who, string t) {
      E<TextBlock>("NLastTime").Text = who == "Toi" ? "Tu dis" : "Nox répond";
      E<TextBlock>("NLast").Text = t;
      Vis("NLastBox", true);
      Vis("NBtns", false);
    }
    void VoiceTurnDone(string said) {
      voiceState = "";
      E<TextBlock>("NState").Text = "en ligne";
      resumeMusicAt = DateTime.Now.AddSeconds(1.5);
      if (!expandedOn && said.Length > 0) {
        string t1 = said.Length > 60 ? said.Substring(0, 60).TrimEnd() + "…" : said;
        ShowPeek(null, "\uE720", "#FFFFFF", "nox", "Nox", t1, said.Length > 60 ? (said.Length > 140 ? said.Substring(60, 80).Trim() + "…" : said.Substring(60).Trim()) : "", 7000, false);
        Refresh();
      }
    }

    bool Confirm(bool yes) {
      Hashtable n = G(sync, "nox") as Hashtable;
      Hashtable conf = n == null ? null : G(n, "confirm") as Hashtable;
      if (conf == null || !NoxCmd("confirm:" + (yes ? "1" : "0") + ":" + Str(G(conf, "jeton")))) return false;
      Vis("NConfirm", false);
      return true;
    }
  }
}

'@

try {
  Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Net.Http, System.Web.Extensions
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $refs = @(
    'System.dll',
    [System.Windows.Window].Assembly.Location,
    [System.Windows.Media.Color].Assembly.Location,
    [System.Windows.DependencyObject].Assembly.Location,
    [System.Xaml.XamlReader].Assembly.Location,
    [System.Management.Automation.PSObject].Assembly.Location,
    [System.Web.Script.Serialization.JavaScriptSerializer].Assembly.Location
  )
  Add-Type -ReferencedAssemblies $refs -TypeDefinition $CSharp -IgnoreWarnings -ErrorAction Stop
} catch { Fail 'compilation' ((@($Error | Select-Object -First 8 | ForEach-Object { $_.ToString() }) -join ' | ')) }
Log 'code compilé'

# Filet de sécurité : Windows relance la pilule au déverrouillage et à la sortie de veille
# (si elle tourne déjà, la nouvelle s'arrête toute seule grâce au verrou d'instance unique)
try {
  $tache = Get-ScheduledTask -TaskName 'DynamicIsland' -ErrorAction SilentlyContinue
  if (-not $tache -or $tache.Description -notlike '*v2*') {
    if ($tache) { Unregister-ScheduledTask -TaskName 'DynamicIsland' -Confirm:$false }
    $act = New-ScheduledTaskAction -Execute (Join-Path $env:WINDIR 'System32\conhost.exe') -Argument ('--headless powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "' + (Join-Path $Here 'island.ps1') + '"')
    $user = "$env:USERDOMAIN\$env:USERNAME"
    $cU = Get-CimClass -Namespace ROOT\Microsoft\Windows\TaskScheduler -ClassName MSFT_TaskSessionStateChangeTrigger
    $tUnlock = New-CimInstance -CimClass $cU -ClientOnly
    $tUnlock.StateChange = 8; $tUnlock.UserId = $user; $tUnlock.Enabled = $true; $tUnlock.Delay = 'PT3S'
    $cE = Get-CimClass -Namespace ROOT\Microsoft\Windows\TaskScheduler -ClassName MSFT_TaskEventTrigger
    $tResume = New-CimInstance -CimClass $cE -ClientOnly
    $tResume.Subscription = '<QueryList><Query Id="0" Path="System"><Select Path="System">*[System[Provider[@Name=''Microsoft-Windows-Power-Troubleshooter''] and EventID=1]]</Select></Query></QueryList>'
    $tResume.Enabled = $true; $tResume.Delay = 'PT5S'
    $tLogon = New-ScheduledTaskTrigger -AtLogOn -User $user
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
    $pr = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName 'DynamicIsland' -Action $act -Trigger @($tUnlock, $tResume, $tLogon) -Settings $set -Principal $pr -Description 'Dynamic Island de Mathis (v2) : relance au déverrouillage et à la sortie de veille' | Out-Null
    Log 'tâche planifiée créée : relance au déverrouillage, à la sortie de veille et à l''ouverture de session'
  }
} catch { Log ("tâche planifiée : " + $_.Exception.Message) }

# ============================================================
#  Table partagée entre les fils
# ============================================================
$sync = [hashtable]::Synchronized(@{
  stop = $false; media = $null; playing = $false; timeline = $null; nox = $null; noxUrl = $null
  cmds = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
  noxcmds = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
  winnotifs = [System.Collections.Concurrent.ConcurrentQueue[object]]::new()
  copies = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()   # 4.70 : textes copiés sur le téléphone
  logPath = $LogPath; accent = $DefaultAccent; dir = $Here; version = $Version
  parolesUrl = 'https://lrclib.net'   # 5.1 : paroles calées, base libre et sans clé
  updateRepo = $UpdateRepo; updated = $null; skipPath = $SkipPath; restart = $false
})

# ============================================================
#  Fil 1 : musique (Windows) + mises à jour
# ============================================================
$mediaScript = {
  param($sync)
  function BLog($m) { try { Add-Content -Path $sync.logPath -Value ("{0:HH:mm:ss} MUS {1}" -f (Get-Date), $m) -Encoding UTF8 } catch {} }
  $lastErr = ''
  try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime, PresentationCore, WindowsBase, System.Net.Http
    $asTaskG = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
      $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
    function Await($op, [Type]$t) {
      $task = $asTaskG.MakeGenericMethod($t).Invoke($null, @($op))
      if ($task.Wait(3000)) { return $task.Result }
      return $null
    }
    $null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager,Windows.Media.Control,ContentType=WindowsRuntime]
    $null = [Windows.Storage.Streams.IRandomAccessStreamWithContentType,Windows.Storage.Streams,ContentType=WindowsRuntime]
    $tMgr    = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]
    $tProps  = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties,Windows.Media.Control,ContentType=WindowsRuntime]
    $tStream = [Windows.Storage.Streams.IRandomAccessStreamWithContentType]
    $mgr = Await ($tMgr::RequestAsync()) $tMgr
    if ($mgr) { BLog 'connecté au gestionnaire média Windows' } else { BLog 'gestionnaire média introuvable' }
  } catch { BLog ("init : " + $_.Exception.Message); $mgr = $null }

  # Bluetooth : appareils connectés (casques, enceintes, téléphone…), relus toutes les 4 s
  $btSel = $null; $btNext = [DateTime]::Now.AddSeconds(3)
  try {
    $null = [Windows.Devices.Enumeration.DeviceInformation,Windows.Devices.Enumeration,ContentType=WindowsRuntime]
    $null = [Windows.Devices.Bluetooth.BluetoothDevice,Windows.Devices.Bluetooth,ContentType=WindowsRuntime]
    $tDevColl = [Windows.Devices.Enumeration.DeviceInformationCollection,Windows.Devices.Enumeration,ContentType=WindowsRuntime]
    $btSel = [Windows.Devices.Bluetooth.BluetoothDevice]::GetDeviceSelectorFromConnectionStatus([Windows.Devices.Bluetooth.BluetoothConnectionStatus]::Connected)
  } catch { BLog ("bluetooth (init) : " + $_.Exception.Message) }

  $http = New-Object System.Net.Http.HttpClient
  $http.Timeout = [TimeSpan]::FromSeconds(10)
  $http.DefaultRequestHeaders.UserAgent.ParseAdd('MathisDynamicIsland/1.0')
  $updNext = [DateTime]::Now.AddSeconds(15)
  $trackKey = ''; $artTries = 0; $artNext = [DateTime]::MinValue
  $likeTask = $null; $likeNext = $null; $likeN = 0
  # cœur Spotify : demandé à Nox (API Spotify), sans bloquer la boucle
  function Send-Like($c) {
    $act = if ($c -eq 'likeetat') { '"action":"aime_etat"' } elseif ($c -eq 'like:1') { '"action":"aimer","valeur":true' } else { '"action":"aimer","valeur":false' }
    $body = New-Object System.Net.Http.StringContent ('{' + $act + ',"leger":true}'), ([System.Text.Encoding]::UTF8), 'application/json'
    $req = New-Object System.Net.Http.HttpRequestMessage ([System.Net.Http.HttpMethod]::Post), ($sync.noxUrl + '/api/musique')
    $req.Content = $body; $req.Headers.Add('X-Jarvis', '1')
    return $http.SendAsync($req)
  }
  $spotifyUntil = [DateTime]::MinValue
  $fallback = [System.Windows.Media.ColorConverter]::ConvertFromString($sync.accent)

  while (-not $sync.stop) {
    try {
      if ($mgr) {
        $sess = $null
        foreach ($x in $mgr.GetSessions()) {
          if ($x.GetPlaybackInfo().PlaybackStatus.ToString() -eq 'Playing') { $sess = $x; break }
        }
        if (-not $sess) { $sess = $mgr.GetCurrentSession() }

        if ($likeTask -and $likeTask.IsCompleted) {
          $lt = $likeTask; $likeTask = $null; $likeN++
          try {
            $j = $lt.Result.Content.ReadAsStringAsync().Result | ConvertFrom-Json
            if ($j.ok -and $j.message) { $sync.liked = @{ aime = [bool]$j.message.aime; titre = [string]$j.message.titre; err = ''; n = $likeN } }
            else { $sync.liked = @{ aime = $false; titre = ''; err = [string]$j.erreur; n = $likeN } }
          } catch { $sync.liked = @{ aime = $false; titre = ''; err = $_.Exception.Message; n = $likeN } }
          if ($likeNext) { $likeTask = Send-Like $likeNext; $likeNext = $null }
        }
        $c = $null
        while ($sync.cmds.TryDequeue([ref]$c)) {
          if ($c -like 'like*') {
            if ($sync.noxUrl) { if ($likeTask) { $likeNext = $c } else { $likeTask = Send-Like $c } }
            continue
          }
          if ($c -eq 'spotify') {
            # ouvre Spotify puis lance la lecture dès que sa session apparaît
            try { Start-Process 'spotify:' } catch { BLog ("Spotify : " + $_.Exception.Message) }
            $spotifyUntil = [DateTime]::Now.AddSeconds(15)
            BLog 'ouverture de Spotify'
            continue
          }
          if (-not $sess) { continue }
          if ($c -eq 'play') { $null = $sess.TryTogglePlayPauseAsync() }
          elseif ($c -eq 'next') { $null = $sess.TrySkipNextAsync() }
          elseif ($c -eq 'prev') { $null = $sess.TrySkipPreviousAsync() }
          elseif ($c -like 'seek*:*') {
            $ms = [long]($c.Substring($c.IndexOf(':') + 1))
            $done = $false
            if ($c -like 'seekspotify:*' -and $sync.noxUrl) {
              # Spotify gère mal la commande Windows : on passe par Nox (API Spotify)
              try {
                $body = New-Object System.Net.Http.StringContent ('{"action":"position","valeur":' + $ms + ',"leger":true}'), ([System.Text.Encoding]::UTF8), 'application/json'
                $req = New-Object System.Net.Http.HttpRequestMessage ([System.Net.Http.HttpMethod]::Post), ($sync.noxUrl + '/api/musique')
                $req.Content = $body; $req.Headers.Add('X-Jarvis', '1')
                $r = $http.SendAsync($req)
                if ($r.Wait(6000) -and $r.Result.IsSuccessStatusCode) { $done = $true; BLog "position $([int]($ms/1000)) s via Nox" }
                else { BLog "position via Nox refusée ($(if ($r.IsCompleted) { [int]$r.Result.StatusCode } else { 'délai' }))" }
              } catch { BLog ("position via Nox : " + $_.Exception.Message) }
            }
            if (-not $done) {
              $tl0 = $sess.GetTimelineProperties()
              $ticks = [long]($tl0.StartTime.Ticks + $ms * 10000)
              $ok = Await ($sess.TryChangePlaybackPositionAsync($ticks)) ([bool])
              BLog "position $([int]($ms/1000)) s via Windows : $ok"
            }
          }
        }

        if ($spotifyUntil -gt [DateTime]::Now) {
          $sp = @($mgr.GetSessions()) | Where-Object { $_.SourceAppUserModelId -like '*Spotify*' } | Select-Object -First 1
          if ($sp) {
            if ($sp.GetPlaybackInfo().PlaybackStatus.ToString() -ne 'Playing') { $null = $sp.TryPlayAsync() }
            $spotifyUntil = [DateTime]::MinValue; BLog 'lecture Spotify lancée'
          }
        } elseif ($spotifyUntil -ne [DateTime]::MinValue) {
          $spotifyUntil = [DateTime]::MinValue
          if ($sync.noxUrl) {   # Spotify ouvert mais sans session Windows : on demande à Nox de reprendre la lecture
            try {
              $req = New-Object System.Net.Http.HttpRequestMessage ([System.Net.Http.HttpMethod]::Post), ($sync.noxUrl + '/api/musique')
              $req.Content = New-Object System.Net.Http.StringContent '{"action":"lecture","leger":true}', ([System.Text.Encoding]::UTF8), 'application/json'
              $req.Headers.Add('X-Jarvis', '1'); $null = $http.SendAsync($req); BLog 'lecture demandée à Nox'
            } catch {}
          }
        }

        if ($sess) {
          $playing = ($sess.GetPlaybackInfo().PlaybackStatus.ToString() -eq 'Playing')
          $sync.playing = $playing
          $p = Await ($sess.TryGetMediaPropertiesAsync()) $tProps
          if ($p -and $p.Title) {
            $key = "$($p.Title)|$($p.Artist)|$($sess.SourceAppUserModelId)"
            # pochette pas encore prête (fréquent juste après un démarrage) : on réessaie toutes les 2 s, 10 fois
            $retryArt = ($key -eq $trackKey -and $artTries -gt 0 -and [DateTime]::Now -ge $artNext)
            if ($key -ne $trackKey -or $retryArt) {
              if ($key -ne $trackKey) { $artTries = 10 }
              $trackKey = $key
              $art = $null; $col = $fallback
              try {
                if ($p.Thumbnail) {
                  $ras = Await ($p.Thumbnail.OpenReadAsync()) $tStream
                  if ($ras) {
                    $bytes = [Island.Img]::ReadAll($ras)
                    $ms2 = New-Object System.IO.MemoryStream (,$bytes)
                    $bmp = [System.Windows.Media.Imaging.BitmapImage]::new()
                    $bmp.BeginInit(); $bmp.CacheOption = 'OnLoad'; $bmp.DecodePixelWidth = 160; $bmp.StreamSource = $ms2; $bmp.EndInit(); $bmp.Freeze()
                    $art = $bmp
                    $col = [Island.Fx]::Dominant($bmp, $fallback)
                  }
                }
              } catch { BLog ("pochette : " + $_.Exception.Message) }
              if ($art) { $artTries = 0 } else { $artTries--; $artNext = [DateTime]::Now.AddSeconds(2) }
              if ($retryArt -and -not $art) { } else {
              $sync.media = @{ key = $key + $(if ($art) { '|a' } else { '' }); title = [string]$p.Title; artist = [string]$p.Artist; app = [string]$sess.SourceAppUserModelId; art = $art; color = $col }
              }
            }
            $tl = $sess.GetTimelineProperties()
            $end = ($tl.EndTime - $tl.StartTime).TotalSeconds
            $pos = ($tl.Position - $tl.StartTime).TotalSeconds
            if ($playing -and $tl.LastUpdatedTime.Year -gt 2000) { $pos += [math]::Min(([DateTimeOffset]::Now - $tl.LastUpdatedTime).TotalSeconds, $end) }
            $sync.timeline = @{ pos = $pos; end = $end; at = [DateTime]::Now }
          } else { $sync.media = $null; $sync.playing = $false; $trackKey = '' }
        } else { $sync.media = $null; $sync.playing = $false; $trackKey = '' }
      }
    } catch {
      $m = "musique : " + $_.Exception.Message
      if ($m -ne $lastErr) { BLog $m; $lastErr = $m }
    }

    if ($btSel -and [DateTime]::Now -ge $btNext) {
      $btNext = [DateTime]::Now.AddSeconds(4)
      try {
        $col = Await ([Windows.Devices.Enumeration.DeviceInformation]::FindAllAsync($btSel)) $tDevColl
        if ($col) { $sync.bt = @(@($col | ForEach-Object { [string]$_.Name }) | Where-Object { $_ } | Sort-Object -Unique) }
      } catch { $m = "bluetooth : " + $_.Exception.Message; if ($m -ne $lastErr) { BLog $m; $lastErr = $m } }
    }
    # Mises à jour automatiques depuis GitHub (15 s après le démarrage puis toutes les 3 h)
    if (-not $sync.updated -and [DateTime]::Now -ge $updNext) {
      $updNext = [DateTime]::Now.AddMinutes(10)   # 4.69 : échec (pas encore d'Internet au démarrage) : nouvel essai dans 10 min
      try {
        $ct = $http.GetStringAsync('https://api.github.com/repos/' + $sync.updateRepo + '/commits/main')
        if (-not $ct.Wait(10000)) { throw 'GitHub injoignable' }
        $sha = ($ct.Result | ConvertFrom-Json).sha
        $base = 'https://raw.githubusercontent.com/' + $sync.updateRepo + '/' + $sha
        $vt = $http.GetStringAsync($base + '/version.txt')
        if ($vt.Wait(10000)) {
          $remote = [version]($vt.Result.Trim())
          $skip = @(); if (Test-Path $sync.skipPath) { $skip = Get-Content $sync.skipPath }
          if ($remote -gt [version]$sync.version -and ($skip -notcontains $remote.ToString())) {
            $dl = $http.GetByteArrayAsync($base + '/island.ps1')
            if ($dl.Wait(30000)) {
              $txt = [System.Text.Encoding]::UTF8.GetString($dl.Result).TrimStart([char]0xFEFF)
              $errs = $null; $tok = $null
              $null = [System.Management.Automation.Language.Parser]::ParseInput($txt, [ref]$tok, [ref]$errs)
              if ($errs.Count -eq 0 -and $txt -match "Version = '$([regex]::Escape($remote.ToString()))'") {
                $dest = Join-Path $sync.dir 'island.ps1'
                Copy-Item $dest ($dest + '.bak') -Force
                [System.IO.File]::WriteAllText($dest, $txt, (New-Object System.Text.UTF8Encoding $true))
                BLog "mise à jour installée : v$remote"
                $sync.updated = $remote.ToString()
                $updNext = [DateTime]::Now.AddHours(3)
              } else { BLog "mise à jour v$remote ignorée (fichier invalide)"; $updNext = [DateTime]::Now.AddHours(3) }
            }
          } else { $updNext = [DateTime]::Now.AddHours(3) }
        }
      } catch { BLog ("mise à jour : " + $_.Exception.Message) }
    }
    Start-Sleep -Milliseconds 300
  }
}

# ============================================================
#  Fil 2 : Nox (appli de Nox par Tailscale, rien d'ouvert sur Internet)
# ============================================================
$noxScript = {
  param($sync, $fixedUrl)
  try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
  function NLog($m) { try { Add-Content -Path $sync.logPath -Value ("{0:HH:mm:ss} NOX {1}" -f (Get-Date), $m) -Encoding UTF8 } catch {} }
  Add-Type -AssemblyName System.Net.Http
  $http = New-Object System.Net.Http.HttpClient
  $http.Timeout = [TimeSpan]::FromSeconds(40)
  $http.DefaultRequestHeaders.UserAgent.ParseAdd('MathisDynamicIsland/1.0')
  $http.DefaultRequestHeaders.Add('X-Jarvis', '1')

  function Find-Url {
    if ($fixedUrl) { return $fixedUrl.TrimEnd('/') }
    $ts = @("$env:ProgramFiles\Tailscale\tailscale.exe", "${env:ProgramFiles(x86)}\Tailscale\tailscale.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $ts) { $cmd = Get-Command tailscale -ErrorAction SilentlyContinue; if ($cmd) { $ts = $cmd.Source } }
    if (-not $ts) { return $null }
    $j = (& $ts status --json 2>$null | Out-String) | ConvertFrom-Json
    if (-not $j -or -not $j.Peer) { return $null }
    $peers = @($j.Peer.PSObject.Properties | ForEach-Object { $_.Value })
    $p = $peers | Where-Object { $_.HostName -match '^jarvis' -or $_.DNSName -match '^jarvis\.' } | Select-Object -First 1
    if (-not $p) { return $null }
    return 'https://' + $p.DNSName.TrimEnd('.')
  }
  function Get-Json($path, [int]$wait = 12000) {
    $t = $http.GetStringAsync($sync.noxUrl + $path)
    if (-not $t.Wait($wait)) { throw "délai dépassé ($path)" }
    return ($t.Result | ConvertFrom-Json)
  }
  function Post-Json($path, $obj) {
    $json = $obj | ConvertTo-Json -Compress
    $c = New-Object System.Net.Http.StringContent $json, ([System.Text.Encoding]::UTF8), 'application/json'
    return $http.PostAsync($sync.noxUrl + $path, $c)
  }

  $state = @{ ok = $false; state = 'nourl'; error = 'recherche de Nox…' }
  $sync.nox = $state.Clone()
  $nextFind = [DateTime]::MinValue; $nextEquipe = [DateTime]::MinValue; $nextWidget = [DateTime]::MinValue; $nextWeek = [DateTime]::MinValue; $nextHouse = [DateTime]::Now.AddSeconds(5); $houseWas = $false
  $pouls = $null; $f = ''; $needConv = $true; $lastErr = ''; $pending = @()
  $p = '0'   # 4.70 : presse-papiers commun : dernier texte reçu du téléphone

  while (-not $sync.stop) {
    try {
      if (-not $sync.noxUrl) {
        if ([DateTime]::Now -ge $nextFind) {
          $nextFind = [DateTime]::Now.AddSeconds(60)
          $u = Find-Url
          if ($u) { $sync.noxUrl = $u; NLog "Nox trouvé : $u"; $needConv = $true }
          else { $sync.nox = @{ ok = $false; state = 'nourl'; error = 'Tailscale ou Nox introuvable' } }
        }
        Start-Sleep -Milliseconds 1000; continue
      }

      # ordres venus de la pilule
      $c = $null
      while ($sync.noxcmds.TryDequeue([ref]$c)) {
        if ($c -like 'file:*' -or $c -like 'filecap:*') {
          $caption = ''
          if ($c -like 'filecap:*') { $pp = $c.Substring(8).Split([char]0x1f, 2); $caption = $pp[0]; $path = $pp[1] } else { $path = $c.Substring(5) }
          $ext = [System.IO.Path]::GetExtension($path).ToLower()
          $mime = @{ '.pdf' = 'application/pdf'; '.jpg' = 'image/jpeg'; '.jpeg' = 'image/jpeg'; '.png' = 'image/png'; '.webp' = 'image/webp'; '.gif' = 'image/gif' }[$ext]
          # 4.69 : fichier déplacé, supprimé ou ouvert ailleurs : on le dit (avant, tout le fil passait en erreur, yeux rouges)
          try { $b64 = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($path)) }
          catch { $sync.noxEchecTexte = 'le fichier est introuvable ou ouvert ailleurs'; $sync.noxEchec = [int]$sync.noxEchec + 1; NLog 'fichier illisible'; continue }
          $pending += Post-Json '/api/conversation' @{ texte = $caption; image = @{ type = $mime; donnees = $b64 }; demande = ($caption.Length -gt 0) }
          NLog ("fichier envoyé à Nox : " + [System.IO.Path]::GetFileName($path))
        }
        elseif ($c -like 'bouton:*') {
          $parts = $c.Substring(7).Split([char]0x1f, 2)
          $pending += Post-Json '/api/conversation/bouton' @{ id = $parts[0]; action = $parts[1] }
          NLog 'bouton de Nox'
        }
        elseif ($c -like 'house:*') {
          $parts = $c.Split(':', 4)
          if ($parts[1] -eq 'routine') { $pending += Post-Json '/api/lumiere' @{ action = 'routine'; nom = $parts[2]; leger = $true } }
          else { $pending += Post-Json '/api/lumiere' @{ action = 'piece'; groupe = $parts[2]; allumer = ($parts[3] -eq '1'); leger = $true } }
          $nextHouse = [DateTime]::Now.AddSeconds(1.5)
          NLog ("maison : " + $parts[1] + ' ' + $parts[2])
        }
        elseif ($c -like 'send:*') { $pending += Post-Json '/api/conversation' @{ texte = $c.Substring(5) }; NLog 'message envoyé à Nox' }
        elseif ($c -eq 'rappel') { $pending += Post-Json '/api/telephone/rappel' @{}; NLog 'rappel demandé (Nox appelle le portable)' }   # 4.68
        elseif ($c -like 'smsrep:*') {
          $parts = $c.Substring(7).Split([char]0x1f, 3)
          if ($parts.Count -eq 3) { $pending += Post-Json '/api/sms/repondre' @{ nom = $parts[0]; extrait = $parts[1]; texte = $parts[2] }; NLog 'réponse SMS préparée (à confirmer)' }
        }
        elseif ($c -like 'confirm:*') {
          $parts = $c.Split(':', 3)
          $pending += Post-Json '/api/conversation/confirmer' @{ jeton = $parts[2]; oui = ($parts[1] -eq '1') }
          NLog ("feu vert : " + $(if ($parts[1] -eq '1') { 'confirmé' } else { 'annulé' }))
        }
      }
      # 4.58 : résultat de ces envois. Nox injoignable, en erreur ou qui refuse : la pilule affiche « Non envoyé ».
      # Délai dépassé (Nox peut réfléchir plus de 40 s avant de répondre) : on ne sait pas, donc on ne dit rien.
      $reste = @()
      foreach ($ordre in $pending) {
        if (-not $ordre.IsCompleted) { $reste += $ordre }
        elseif ($ordre.IsCanceled) { NLog 'envoi : pas de réponse de Nox dans le délai' }
        else {
          $refus = "Nox n'a pas reçu ta demande"
          try {
            if ($ordre.Status -eq 'RanToCompletion' -and $ordre.Result.IsSuccessStatusCode) {
              $refus = ''
              $rep = $ordre.Result.Content.ReadAsStringAsync().Result | ConvertFrom-Json
              # 4.68 : aussi « erreur » sans « ok » (fonction coupée chez Nox) ; le « message » d'un refus (rappel) est affiché
              if ($rep -and ($rep.ok -eq $false -or ($rep.erreur -and $rep.ok -ne $true))) { $refus = [string]$rep.erreur; if (-not $refus) { $refus = [string]$rep.message }; if (-not $refus) { $refus = 'Nox a refusé la demande' } }
            }
          } catch {}
          if ($refus) { $sync.noxEchecTexte = $refus; $sync.noxEchec = [int]$sync.noxEchec + 1; NLog 'envoi non reçu ou refusé par Nox' }
        }
      }
      $pending = $reste

      # Nox répond-il, et est-il en train de répondre ? (toutes les 8 s)
      # 4.66 : /api/equipe n'existe plus côté Nox (bureau de l'équipe retiré le 28/11) : son « 404 » mettait les yeux
      # au rouge et bloquait tout le reste. /api/pouls sans compteur répond tout de suite ; « occupe » = Nox répond.
      if ([DateTime]::Now -ge $nextEquipe) {
        $nextEquipe = [DateTime]::Now.AddSeconds(8)
        $e = Get-Json '/api/pouls'
        $state.busy = [bool]$e.occupe
        $state.activity = ''
        $state.ok = $true; $state.state = 'ok'; $state.error = ''
      }
      # météo, agenda et ce qui attend Mathis, pour « Maintenant »
      if ([DateTime]::Now -ge $nextWidget) {
        $nextWidget = [DateTime]::Now.AddMinutes(5)
        try {
          $w = Get-Json '/api/widget' 20000
          $me = $null
          if ($w.meteo) { $me = @{ temp = [string]$w.meteo.temp; libelle = [string]$w.meteo.libelle; min = [string]$w.meteo.min; max = [string]$w.meteo.max } }
          $at = $null
          if ($w.attend -and $w.attend.premier) { $at = @{ nombre = [int]$w.attend.nombre; premier = [string]$w.attend.premier } }   # 4.69
          $state.widget = @{ meteo = $me; attend = $at; agenda = @($w.agenda_liste | Where-Object { $_ } | ForEach-Object { [string]$_ }) }
        } catch { NLog ("widget : " + $_.Exception.Message) }
      }
      # lumières (onglet Maison) : toutes les 4 s quand l'onglet est ouvert, sinon toutes les 2 min
      if ([DateTime]::Now -ge $nextHouse) {
        $nextHouse = [DateTime]::Now.AddSeconds($(if ($sync.houseWanted) { 4 } else { 120 }))
        try {
          $et = Get-Json '/api/etat' 25000
          $l = $et.lumieres
          if ($l -and -not $l.erreur) {
            $state.house = @{ allumees = [string]$l.allumees; total = [string]$l.total
              pieces = @(@($l.pieces) | Where-Object { $_ } | ForEach-Object { @{ groupe = [string]$_.groupe; nom = [string]$_.nom; allumee = [bool]$_.allumee; lum = [string]$_.luminosite } }) }
          }
        } catch { NLog ("maison : " + $_.Exception.Message) }
      }
      if ($sync.houseWanted -and -not $houseWas) { $nextHouse = [DateTime]::Now }
      if ($sync.houseRefresh) { $sync.houseRefresh = $false; $nextHouse = [DateTime]::Now.AddMilliseconds(600) }
      $houseWas = [bool]$sync.houseWanted
      # agenda des 7 prochains jours (onglet Agenda), toutes les 10 min
      if ([DateTime]::Now -ge $nextWeek) {
        $nextWeek = [DateTime]::Now.AddMinutes(10)
        try {
          $d0 = (Get-Date).Date
          $w1 = Get-Json ('/api/carnet/semaine?date=' + $d0.ToString('yyyy-MM-dd')) 20000
          $w2 = Get-Json ('/api/carnet/semaine?date=' + $d0.AddDays(7).ToString('yyyy-MM-dd')) 20000
          $tous = @(@($w1.jours) + @($w2.jours)) | Where-Object { $_ -and [string]$_.date -ge $d0.ToString('yyyy-MM-dd') } | Select-Object -First 7
          $state.week = @($tous | ForEach-Object {
            $evs = @($_.evenements | Where-Object { $_ } | ForEach-Object {
              @{ titre = [string]$_.titre; debut = [string]$_.debut; fin = [string]$_.fin; journee = [bool]$_.journee; lieu = [string]$_.lieu; lien = [string]$_.lien } })
            @{ date = [string]$_.date; evts = $evs }
          })
        } catch { NLog ("agenda : " + $_.Exception.Message); $nextWeek = [DateTime]::Now.AddMinutes(1) }
      }
      # fil de discussion : le « pouls » revient dès qu'un message arrive
      if ($pouls -and $pouls.IsCompleted) {
        if ($pouls.Status -eq 'RanToCompletion') {
          $pj = $pouls.Result | ConvertFrom-Json
          if ([string]$pj.f -ne $f) { $f = [string]$pj.f; $needConv = $true }
          $state.occupe = [bool]$pj.occupe
          # 4.70 : un texte copié sur le téléphone attend le PC (lu une seule fois, jamais dans le journal)
          if ($pj.p -and [string]$pj.p -ne $p) {
            $recu = [string](Get-Json '/api/presse-papier?pour=pc').texte
            $p = [string]$pj.p
            if ($recu) { $sync.copies.Enqueue($recu) }
          }
        } else { Start-Sleep -Milliseconds 2000 }
        $pouls = $null
      }
      if ($needConv) {
        $needConv = $false
        $conv = Get-Json '/api/conversation'
        $msgs = @($conv.messages)
        $state.occupe = [bool]$conv.occupe
        $lastNox = $msgs | Where-Object { $_.role -ne 'moi' } | Select-Object -Last 1
        if ($lastNox) {
          $btns = @()
          foreach ($ligne in @($lastNox.boutons)) { foreach ($b in @($ligne)) { if ($b -and $b.s -eq 'appli' -and $btns.Count -lt 3) { $btns += @{ l = [string]$b.l; a = [string]$b.a } } } }
          $state.last = @{ id = [string]$lastNox.id; texte = [string]$lastNox.texte; heure = [string]$lastNox.heure; boutons = $btns }
        }
        $att = $msgs | Where-Object { $_.confirmation -and $_.confirmation.etat -eq 'attente' } | Select-Object -Last 1
        $state.confirm = if ($att) { @{ jeton = [string]$att.confirmation.jeton; description = [string]$att.confirmation.description } } else { $null }
      }
      if (-not $pouls) { $pouls = $http.GetStringAsync($sync.noxUrl + '/api/pouls?f=' + [uri]::EscapeDataString($f) + '&p=' + $p) }
      $sync.nox = $state.Clone()
      $lastErr = ''
    } catch {
      $m = $_.Exception.Message; if ($_.Exception.InnerException) { $m += ' / ' + $_.Exception.InnerException.Message }
      # 4.65 : la vraie cause (« Une ou plusieurs erreurs » ne disait rien)
      try { $base = $_.Exception.GetBaseException().Message; if ($base -and -not $m.Contains($base)) { $m += ' / ' + $base } } catch {}
      if ($m -ne $lastErr) { NLog $m; $lastErr = $m }
      $state.ok = $false; $state.state = 'down'; $state.error = 'injoignable'
      $sync.nox = $state.Clone()
      # 4.65 : une attente des messages encore ouverte est gardée (avant, une nouvelle partait à chaque erreur et
      # les anciennes occupaient toutes les connexions : Nox restait injoignable pour la pilule)
      if ($pouls -and $pouls.IsCompleted) { $pouls = $null }
      Start-Sleep -Milliseconds 5000
      if ($m -match 'nom|name|resolve|introuvable') { $sync.noxUrl = $null }
    }
    Start-Sleep -Milliseconds 400
  }
}

# ============================================================
#  Fil 3 : notifications Windows (WhatsApp, Snapchat, Lien avec Windows…) → pilule
#  Lues sur ce PC seulement : rien n'est envoyé ailleurs ; le journal ne garde que le nom de l'appli.
# ============================================================
$notifScript = {
  param($sync, $ignore)
  function NotLog($m) { try { Add-Content -Path $sync.logPath -Value ("{0:HH:mm:ss} NOT {1}" -f (Get-Date), $m) -Encoding UTF8 } catch {} }
  try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime, PresentationCore, WindowsBase
    $asTaskN = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
      $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
    function Await($op, [Type]$t) {
      $task = $asTaskN.MakeGenericMethod($t).Invoke($null, @($op))
      if ($task.Wait(3000)) { return $task.Result }
      return $null
    }
    $null = [Windows.UI.Notifications.Management.UserNotificationListener,Windows.UI.Notifications,ContentType=WindowsRuntime]
    $null = [Windows.Storage.Streams.IRandomAccessStreamWithContentType,Windows.Storage.Streams,ContentType=WindowsRuntime]
    $tList = [System.Collections.Generic.IReadOnlyList[Windows.UI.Notifications.UserNotification]]
    $tStream = [Windows.Storage.Streams.IRandomAccessStreamWithContentType]
    $listener = [Windows.UI.Notifications.Management.UserNotificationListener]::Current
    $acc = [string]$listener.GetAccessStatus()
    if ($acc -ne 'Allowed') { NotLog ("accès aux notifications Windows : " + $acc + " (Paramètres > Confidentialité > Notifications)"); return }
    NotLog 'notifications Windows relayées dans la pilule'
  } catch { NotLog ("init : " + $_.Exception.Message); return }

  $seen = New-Object 'System.Collections.Generic.HashSet[uint32]'
  $first = $true; $logos = @{}
  while (-not $sync.stop) {
    try {
      $list = Await ($listener.GetNotificationsAsync([Windows.UI.Notifications.NotificationKinds]::Toast)) $tList
      if ($list) {
        $now = [DateTimeOffset]::Now
        foreach ($n in $list) {
          if (-not $seen.Add([uint32]$n.Id)) { continue }
          if ($first) { continue }                                        # celles déjà là au démarrage : pas rejouées
          if (($now - $n.CreationTime).TotalSeconds -gt 90) { continue }
          $app = [string]$n.AppInfo.DisplayInfo.DisplayName
          if ($ignore -contains $app) { continue }
          $title = ''; $body = ''
          try {
            $b = $n.Notification.Visual.GetBinding([Windows.UI.Notifications.KnownNotificationBindings]::ToastGeneric)
            if ($b) {
              $texts = @($b.GetTextElements() | ForEach-Object { [string]$_.Text } | Where-Object { $_ })
              if ($texts.Count -gt 0) { $title = $texts[0] }
              if ($texts.Count -gt 1) { $body = ($texts[1..($texts.Count - 1)] -join ' · ') }
            }
          } catch {}
          if (-not $logos.ContainsKey($app)) {
            $logo = $null
            try {
              $ref = $n.AppInfo.DisplayInfo.GetLogo([Windows.Foundation.Size]::new(64, 64))
              $ras = Await ($ref.OpenReadAsync()) $tStream
              if ($ras) {
                $bytes = [Island.Img]::ReadAll($ras)
                $ms = New-Object System.IO.MemoryStream (,$bytes)
                $bmp = [System.Windows.Media.Imaging.BitmapImage]::new()
                $bmp.BeginInit(); $bmp.CacheOption = 'OnLoad'; $bmp.DecodePixelWidth = 64; $bmp.StreamSource = $ms; $bmp.EndInit(); $bmp.Freeze()
                $logo = $bmp
              }
            } catch {}
            $logos[$app] = $logo
          }
          $sync.winnotifs.Enqueue(@{ app = $app; title = $title; body = $body; logo = $logos[$app] })
          NotLog ("notification : " + $app)                               # le nom de l'appli seulement, jamais le message
        }
        if ($seen.Count -gt 500) { $seen.Clear(); foreach ($n in $list) { $null = $seen.Add([uint32]$n.Id) } }
        $first = $false
      }
    } catch { NotLog ("lecture : " + $_.Exception.Message); Start-Sleep -Milliseconds 5000 }
    Start-Sleep -Milliseconds 1500
  }
}

function Start-Worker($sb, $args2) {
  $rs = [runspacefactory]::CreateRunspace()
  $rs.ApartmentState = 'MTA'
  $rs.Open()
  $ps = [PowerShell]::Create()
  $ps.Runspace = $rs
  $null = $ps.AddScript($sb)
  foreach ($a in $args2) { $null = $ps.AddArgument($a) }
  $null = $ps.BeginInvoke()
  return $ps
}
$workers = @(
  (Start-Worker $mediaScript @($sync)),
  (Start-Worker $noxScript @($sync, $NoxUrl))
)
if ($WindowsNotifs) { $workers += (Start-Worker $notifScript @($sync, @($NotifIgnore))) }

# ---------- 5.0 : police de Nox, charte Titane (Albert Sans : texte, titres un peu plus gras, grande heure fine) ----------
# Fichiers du dossier fonts de ce dépôt (licence OFL), téléchargés une fois ; s'ils manquent, la pilule reste en Segoe.
$FontDir = Join-Path $Here 'fonts'
try {
  if (-not (Test-Path $FontDir)) { New-Item -ItemType Directory -Path $FontDir -Force | Out-Null }
  foreach ($f in @('AlbertSans-Regular.ttf', 'AlbertSans-SemiBold.ttf', 'AlbertSansTitre-Medium.ttf', 'AlbertSansFin-Light.ttf')) {
    $dest = Join-Path $FontDir $f
    if (Test-Path $dest) { continue }
    try {
      Invoke-WebRequest -UseBasicParsing -TimeoutSec 8 -Uri "https://raw.githubusercontent.com/$UpdateRepo/main/fonts/$f" -OutFile "$dest.tmp"
      Move-Item -Path "$dest.tmp" -Destination $dest -Force
      Log "police installée : $f"
    } catch { Log "police non téléchargée : $f"; Remove-Item "$dest.tmp" -ErrorAction SilentlyContinue }
  }
} catch { Log "polices : $($_.Exception.Message)" }
$FontUri = [Security.SecurityElement]::Escape(([Uri]($FontDir.TrimEnd('\') + '\')).AbsoluteUri)
$TitleFont = "$FontUri#Albert Sans Titre, Segoe UI Variable Display Semibold, Segoe UI Semibold"
$ThinFont = "$FontUri#Albert Sans Fin, Segoe UI Variable Display Light, Segoe UI Light"
$BodyFont = "$FontUri#Albert Sans, Segoe UI Variable Text, Segoe UI"

# ============================================================
#  Interface
# ============================================================
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ResizeMode="NoResize"
        Width="600" Height="445" UseLayoutRounding="True" SnapsToDevicePixels="True">
  <Window.Resources>
    <Style x:Key="IconBtn" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="#00FFFFFF" CornerRadius="17" Padding="{TemplateBinding Padding}" RenderTransformOrigin="0.5,0.5">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#1FFFFFFF"/></Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="b" Property="Background" Value="#38FFFFFF"/>
                <Setter TargetName="b" Property="RenderTransform"><Setter.Value><ScaleTransform ScaleX="0.88" ScaleY="0.88"/></Setter.Value></Setter>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Chip" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="#1AFFFFFF"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="15" Padding="12,5">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.85"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.65"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Tab" TargetType="Button">
      <Setter Property="Foreground" Value="#B8B8C2"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Margin" Value="2,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="{TemplateBinding Background}" CornerRadius="13" Padding="8,4">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="TextBlock">
      <Setter Property="FontFamily" Value="$BodyFont"/>
      <Setter Property="Foreground" Value="White"/>
    </Style>
    <LinearGradientBrush x:Key="Bureau" StartPoint="0.5,0" EndPoint="0.5,1"><GradientStop Color="#5E6A85" Offset="0"/><GradientStop Color="#465069" Offset="1"/></LinearGradientBrush>
    <LinearGradientBrush x:Key="Maison" StartPoint="0.5,0" EndPoint="0.5,1"><GradientStop Color="#7A6442" Offset="0"/><GradientStop Color="#5F4C2E" Offset="1"/></LinearGradientBrush>
    <LinearGradientBrush x:Key="Finances" StartPoint="0.5,0" EndPoint="0.5,1"><GradientStop Color="#54736A" Offset="0"/><GradientStop Color="#3E574D" Offset="1"/></LinearGradientBrush>
  </Window.Resources>

  <Canvas x:Name="Root" Width="600" Height="440" Margin="0,5,0,0" HorizontalAlignment="Left" VerticalAlignment="Top" RenderTransformOrigin="0.5,0">
    <Canvas.RenderTransform><ScaleTransform/></Canvas.RenderTransform>

    <!-- 5.0 : bande invisible entre le bord de l'écran et le galet, pour l'ouvrir aussi avec la souris tout en haut -->
    <Rectangle x:Name="TopHit" Canvas.Top="-5" Width="0" Height="6" Fill="#01000000"/>

    <!-- la forme et son ombre (dessinées image par image) -->
    <Path x:Name="Ombre3" Fill="#08000000" IsHitTestVisible="False"/>
    <Path x:Name="Ombre2" Fill="#0D000000" IsHitTestVisible="False"/>
    <Path x:Name="Ombre1" Fill="#1C000000" IsHitTestVisible="False"/>
    <Path x:Name="Shape"/>

    <!-- second galet : la musique en cours -->
    <Border x:Name="Galet2" Width="0" Height="34" CornerRadius="17" BorderBrush="#24FFFFFF" BorderThickness="1" Visibility="Collapsed">
      <StackPanel x:Name="Galet2In" Orientation="Horizontal" HorizontalAlignment="Left" Margin="-1,0,0,0">
        <Border x:Name="CArtBox" Width="24" Height="24" CornerRadius="12" Background="#24242A" Margin="5,0,0,0" VerticalAlignment="Center"/>
        <Canvas x:Name="CTitleBox" Height="18" Width="10" ClipToBounds="True" Margin="9,0,9,0" VerticalAlignment="Center">
          <TextBlock x:Name="CTitle" FontSize="13" Foreground="#F4F4F6">
            <TextBlock.RenderTransform><TranslateTransform/></TextBlock.RenderTransform>
          </TextBlock>
        </Canvas>
        <!-- 5.1 : paroles, à la place du titre : phrase en cours et suivante -->
        <StackPanel x:Name="CParBox" Width="240" Margin="9,0,9,0" VerticalAlignment="Center" Visibility="Collapsed">
          <TextBlock x:Name="CPar1" FontSize="12.5" FontWeight="SemiBold" Foreground="#F4F4F6" LineHeight="15" LineStackingStrategy="BlockLineHeight" TextTrimming="CharacterEllipsis"/>
          <TextBlock x:Name="CPar2" FontSize="10.5" Foreground="#E6FFFFFF" LineHeight="13" LineStackingStrategy="BlockLineHeight" TextTrimming="CharacterEllipsis"/>
        </StackPanel>
        <StackPanel x:Name="CEq" Orientation="Horizontal" Height="14" VerticalAlignment="Center">
          <Rectangle x:Name="Eq1" Width="3" Height="14" RadiusX="1.5" RadiusY="1.5" Margin="1,0" RenderTransformOrigin="0.5,0.5"><Rectangle.RenderTransform><ScaleTransform ScaleY="0.35"/></Rectangle.RenderTransform></Rectangle>
          <Rectangle x:Name="Eq2" Width="3" Height="14" RadiusX="1.5" RadiusY="1.5" Margin="1,0" RenderTransformOrigin="0.5,0.5"><Rectangle.RenderTransform><ScaleTransform ScaleY="0.7"/></Rectangle.RenderTransform></Rectangle>
          <Rectangle x:Name="Eq3" Width="3" Height="14" RadiusX="1.5" RadiusY="1.5" Margin="1,0" RenderTransformOrigin="0.5,0.5"><Rectangle.RenderTransform><ScaleTransform ScaleY="0.5"/></Rectangle.RenderTransform></Rectangle>
          <Rectangle x:Name="Eq4" Width="3" Height="14" RadiusX="1.5" RadiusY="1.5" Margin="1,0" RenderTransformOrigin="0.5,0.5"><Rectangle.RenderTransform><ScaleTransform ScaleY="0.4"/></Rectangle.RenderTransform></Rectangle>
        </StackPanel>      </StackPanel>
    </Border>

    <!-- le contenu, découpé à la forme de la pilule -->
    <Canvas x:Name="ClipHost" Width="600" Height="440">
      <Canvas.RenderTransform><TranslateTransform/></Canvas.RenderTransform>

      <!-- fond « dégradé vivant » : pochette minuscule agrandie (flou naturel), page Musique seulement -->
      <Grid x:Name="Amb" Width="600" Height="440" Opacity="0" IsHitTestVisible="False">
        <Image x:Name="AmbImg" Stretch="Fill" RenderOptions.BitmapScalingMode="HighQuality" RenderTransformOrigin="0.5,0.5">
          <Image.RenderTransform>
            <TransformGroup><ScaleTransform ScaleX="1.25" ScaleY="1.25"/></TransformGroup>
          </Image.RenderTransform>
        </Image>
        <Rectangle>
          <Rectangle.Fill>
            <LinearGradientBrush StartPoint="0.5,0" EndPoint="0.5,1">
              <GradientStop Color="#99000000" Offset="0"/>
              <GradientStop Color="#8C000000" Offset="0.3"/>
              <GradientStop Color="#8C000000" Offset="0.7"/>
              <GradientStop Color="#A6000000" Offset="1"/>
            </LinearGradientBrush>
          </Rectangle.Fill>
        </Rectangle>
      </Grid>

      <!-- COMPACT -->
      <StackPanel x:Name="Compact" Height="34" Orientation="Horizontal">
        <Grid x:Name="CEcl" Margin="4,0,0,0" VerticalAlignment="Center"/>
        <TextBlock x:Name="CClock" FontFamily="$TitleFont" FontSize="14.5" Margin="10,0,16,0" VerticalAlignment="Center"/>
        <Grid x:Name="CRingBox" Width="17" Height="17" Margin="-4,0,0,0" VerticalAlignment="Center" Visibility="Collapsed">
          <Ellipse Width="17" Height="17" Stroke="#33BCC8E0" StrokeThickness="2.5"/>
          <Path x:Name="CRing" Width="17" Height="17" Stroke="#BCC8E0" StrokeThickness="2.5" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
        </Grid>
        <TextBlock x:Name="CEvent" FontFamily="$BodyFont" FontSize="13" Foreground="#F4F4F6" Margin="8,0,16,0" VerticalAlignment="Center" Visibility="Collapsed"/>
      </StackPanel>

      <!-- TOAST (volume, charge) -->
      <DockPanel x:Name="Toast" Height="34" Width="300">
        <TextBlock x:Name="TIco" DockPanel.Dock="Left" FontFamily="Segoe Fluent Icons" FontSize="16" VerticalAlignment="Center" Width="22" Margin="14,0,0,0"/>
        <TextBlock x:Name="TRight" DockPanel.Dock="Right" FontFamily="$TitleFont" FontSize="13" VerticalAlignment="Center" Margin="12,0,16,0" MinWidth="26" TextAlignment="Right"/>
        <Grid VerticalAlignment="Center" Margin="10,0,0,0">
          <TextBlock x:Name="TText" FontSize="13" TextTrimming="CharacterEllipsis"/>
          <Border x:Name="TBarBg" Height="6" CornerRadius="3" Background="#33FFFFFF" Width="170" HorizontalAlignment="Left">
            <Border x:Name="TBar" Height="6" CornerRadius="3" Background="White" HorizontalAlignment="Left" Width="0"/>
          </Border>
        </Grid>
      </DockPanel>

      <!-- NOTIFICATION façon iOS -->
      <Border x:Name="Peek" Padding="14,12,20,13">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <Border x:Name="PArtBox" Width="40" Height="40" CornerRadius="13" Background="#36363D" VerticalAlignment="Top" Margin="0,2,0,0">
            <TextBlock x:Name="PIco" FontFamily="Segoe Fluent Icons" FontSize="18" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <Grid x:Name="PEcl" VerticalAlignment="Top" Margin="0,2,0,0" Visibility="Collapsed"/>
          <StackPanel Grid.Column="1" Margin="12,0,0,0" VerticalAlignment="Center" Width="300">
            <DockPanel>
              <TextBlock DockPanel.Dock="Right" Text="maintenant" FontSize="11.5" Foreground="#E0FFFFFF"/>
              <TextBlock x:Name="PApp" FontSize="11.5" Foreground="#E0FFFFFF"/>
            </DockPanel>
            <TextBlock x:Name="PTitle" FontFamily="$TitleFont" FontSize="14.5" TextTrimming="CharacterEllipsis" Margin="0,1,0,0"/>
            <TextBlock x:Name="PSub" FontSize="12.5" Foreground="#E0FFFFFF" TextTrimming="CharacterEllipsis"/>
            <StackPanel x:Name="PButtons" Orientation="Horizontal" Margin="0,8,0,0" Visibility="Collapsed">
              <Button x:Name="BPeekOk" Style="{StaticResource Chip}" Background="#F3DDB4" Foreground="#1B1B1F" Margin="0,0,6,0"><TextBlock Text="Confirmer" FontSize="12" Foreground="#1B1B1F"/></Button>
              <Button x:Name="BPeekNo" Style="{StaticResource Chip}"><TextBlock Text="Annuler" FontSize="12"/></Button>
            </StackPanel>
          </StackPanel>
        </Grid>
      </Border>

      <!-- VUE OUVERTE -->
      <Border x:Name="Expanded" Width="440" Padding="16,14,16,16">
        <DockPanel LastChildFill="True">
          <!-- 4.63 : la molette passe d'une page à l'autre -->
          <!-- 4.63 : retour à « Maintenant » -->
          <Button x:Name="BBack" DockPanel.Dock="Top" Style="{StaticResource Tab}" HorizontalAlignment="Left" Margin="-4,-2,0,6" Visibility="Collapsed">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE76B;" FontFamily="Segoe Fluent Icons" FontSize="10" VerticalAlignment="Center" Foreground="#E6FFFFFF"/>
              <TextBlock Text="Maintenant" FontSize="12" Margin="5,0,0,0" Foreground="#E6FFFFFF"/>
            </StackPanel>
          </Button>
          <Grid VerticalAlignment="Center">

            <!-- Maintenant : une vedette, puis une carte par sujet (5.0), « Écris à Nox » -->
            <StackPanel x:Name="PgNow" Visibility="Collapsed">
              <Grid Margin="3,0,3,0">
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <Grid x:Name="WStar" Background="#00000000" Cursor="Hand">
                  <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                  <Grid Margin="0,0,13,0" VerticalAlignment="Top">
                    <Grid x:Name="WEcl" Margin="0,3,0,0"/>
                    <Border x:Name="WArt" Width="50" Height="50" CornerRadius="13" Background="#24242A" Visibility="Collapsed"/>
                  </Grid>
                  <StackPanel Grid.Column="1" VerticalAlignment="Center">
                    <TextBlock x:Name="WKicker" FontSize="12.5" Foreground="#B8B8C2" TextTrimming="CharacterEllipsis"/>
                    <TextBlock x:Name="WTitle" FontFamily="$TitleFont" FontSize="18" TextWrapping="Wrap" TextTrimming="CharacterEllipsis" MaxHeight="50"/>
                    <TextBlock x:Name="WSub" FontSize="12.5" Foreground="#B8B8C2" TextTrimming="CharacterEllipsis" Margin="0,1,0,0"/>
                  </StackPanel>
                </Grid>
                <StackPanel Grid.Column="1" Margin="14,-3,0,0" VerticalAlignment="Top">
                  <TextBlock x:Name="WClock" FontFamily="$ThinFont" FontSize="32" LineHeight="34" LineStackingStrategy="BlockLineHeight" HorizontalAlignment="Right"/>
                  <TextBlock x:Name="WDate" FontSize="12.5" Foreground="#B8B8C2" HorizontalAlignment="Right"/>
                </StackPanel>
              </Grid>
              <StackPanel x:Name="WBtns" Orientation="Horizontal" Margin="56,9,0,0" Visibility="Collapsed">
                <Button x:Name="BWOk" Style="{StaticResource Chip}" Background="#F3DDB4" Margin="0,0,6,0"><TextBlock x:Name="BWOkTxt" Text="Confirmer" FontSize="12.5" FontWeight="SemiBold" Foreground="#1B1B1F"/></Button>
                <Button x:Name="BWNo" Style="{StaticResource Chip}"><TextBlock x:Name="BWNoTxt" Text="Annuler" FontSize="12.5" FontWeight="SemiBold"/></Button>
              </StackPanel>
              <Border x:Name="WRHouse" Margin="0,12,0,0" CornerRadius="18" Padding="13,10,13,12" Background="{StaticResource Maison}" Cursor="Hand">
                <StackPanel>
                  <TextBlock x:Name="WLHouse" FontSize="12.5" Foreground="#E6FFFFFF" TextTrimming="CharacterEllipsis"/>
                  <UniformGrid x:Name="WRooms" Rows="1" Margin="0,8,-6,0" Visibility="Collapsed"/>
                </StackPanel>
              </Border>
              <UniformGrid Rows="1" Margin="0,8,-8,0">
                <Border x:Name="WRAgenda" Margin="0,0,8,0" CornerRadius="18" Padding="14,10,14,11" Background="{StaticResource Bureau}" Cursor="Hand">
                  <StackPanel>
                    <TextBlock Text="Agenda" FontSize="12.5" Foreground="#E6FFFFFF"/>
                    <TextBlock x:Name="WLAgenda" FontFamily="$TitleFont" FontSize="14.5" Foreground="White" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                  </StackPanel>
                </Border>
                <Border x:Name="WRMusic" Margin="0,0,8,0" CornerRadius="18" Padding="14,10,14,11" Background="{StaticResource Finances}" Cursor="Hand">
                  <StackPanel>
                    <TextBlock Text="Musique" FontSize="12.5" Foreground="#E6FFFFFF"/>
                    <TextBlock x:Name="WLMusic" FontFamily="$TitleFont" FontSize="14.5" Foreground="White" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                  </StackPanel>
                </Border>
              </UniformGrid>
              <DockPanel Margin="0,8,0,0">
                <Border x:Name="WRNotifs" DockPanel.Dock="Left" Margin="0,0,8,0" CornerRadius="18" Background="#3B000000" Height="36" Padding="14,0,15,0" Cursor="Hand">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xEA8F;" FontFamily="Segoe Fluent Icons" FontSize="13" Foreground="#C9CAD3" VerticalAlignment="Center"/>
                    <TextBlock x:Name="WLNotifs" FontSize="13" Foreground="#C9CAD3" VerticalAlignment="Center" Margin="8,0,0,0"/>
                  </StackPanel>
                </Border>
                <Border x:Name="WAsk" CornerRadius="18" Background="#3B000000" Height="36" Padding="16,0" Cursor="Hand">
                  <DockPanel>
                    <TextBlock DockPanel.Dock="Right" Text="&#xE720;" FontFamily="Segoe Fluent Icons" FontSize="13" Foreground="#C9CAD3" VerticalAlignment="Center"/>
                    <TextBlock Text="Écris ou parle à Nox" FontSize="13" Foreground="#C9CAD3" VerticalAlignment="Center"/>
                  </DockPanel>
                </Border>
              </DockPanel>
            </StackPanel>

            <!-- Musique -->
            <StackPanel x:Name="PgMusic">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <Border x:Name="EArtBox" Width="56" Height="56" CornerRadius="13" Background="#24242A">
                  <TextBlock x:Name="EArtIco" Text="&#xEC4F;" FontFamily="Segoe Fluent Icons" FontSize="22" Foreground="#8E8F9A" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <StackPanel Grid.Column="1" Margin="13,0,8,0" VerticalAlignment="Center">
                  <TextBlock x:Name="ETitle" FontFamily="$TitleFont" FontSize="16" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="EArtist" FontSize="13" Foreground="#E6FFFFFF" TextTrimming="CharacterEllipsis" Margin="0,1,0,0"/>
                  <TextBlock x:Name="EApp" FontSize="11" Foreground="#E6FFFFFF" Margin="0,3,0,0"/>
                </StackPanel>
                <Button x:Name="BLike" Grid.Column="2" Style="{StaticResource IconBtn}" Padding="8" VerticalAlignment="Center" Visibility="Collapsed">
                  <TextBlock x:Name="BLikeIco" Text="&#xE006;" FontFamily="Segoe Fluent Icons" FontSize="17" Foreground="#E6FFFFFF"/>
                </Button>
                <StackPanel Grid.Column="2" Orientation="Horizontal" Height="16" VerticalAlignment="Top" Margin="0,4,0,0" Visibility="Collapsed">
                  <Rectangle x:Name="Eq5" Width="3" Height="16" RadiusX="1.5" RadiusY="1.5" Margin="1,0" RenderTransformOrigin="0.5,0.5"><Rectangle.RenderTransform><ScaleTransform ScaleY="0.4"/></Rectangle.RenderTransform></Rectangle>
                  <Rectangle x:Name="Eq6" Width="3" Height="16" RadiusX="1.5" RadiusY="1.5" Margin="1,0" RenderTransformOrigin="0.5,0.5"><Rectangle.RenderTransform><ScaleTransform ScaleY="0.7"/></Rectangle.RenderTransform></Rectangle>
                  <Rectangle x:Name="Eq7" Width="3" Height="16" RadiusX="1.5" RadiusY="1.5" Margin="1,0" RenderTransformOrigin="0.5,0.5"><Rectangle.RenderTransform><ScaleTransform ScaleY="0.5"/></Rectangle.RenderTransform></Rectangle>
                  <Rectangle x:Name="Eq8" Width="3" Height="16" RadiusX="1.5" RadiusY="1.5" Margin="1,0" RenderTransformOrigin="0.5,0.5"><Rectangle.RenderTransform><ScaleTransform ScaleY="0.3"/></Rectangle.RenderTransform></Rectangle>
                </StackPanel>
              </Grid>
              <DockPanel x:Name="EProg" Margin="0,10,0,0">
                <TextBlock x:Name="EPos" DockPanel.Dock="Left" FontSize="12" Foreground="#E6FFFFFF" Width="38" Typography.NumeralAlignment="Tabular" VerticalAlignment="Center"/>
                <TextBlock x:Name="ELeft" DockPanel.Dock="Right" FontSize="12" Foreground="#E6FFFFFF" Width="42" Typography.NumeralAlignment="Tabular" TextAlignment="Right" VerticalAlignment="Center"/>
                <Grid x:Name="EBarHit" VerticalAlignment="Center" Height="18" Background="#00000000" Cursor="Hand">
                  <!-- reste du morceau : trait fin ; partie écoutée : vague qui ondule pendant la lecture -->
                  <Path x:Name="ERest" StrokeThickness="3" Stroke="#30FFFFFF" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
                  <Path x:Name="EWave" StrokeThickness="3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
                  <Rectangle x:Name="EKnob" Width="4" Height="12" RadiusX="2" RadiusY="2" Fill="White" HorizontalAlignment="Left" VerticalAlignment="Center"/>
                  <Border x:Name="EBar" Visibility="Collapsed" CornerRadius="2" Height="4" RenderTransformOrigin="0,0.5">
                    <Border.RenderTransform><ScaleTransform x:Name="EBarScale" ScaleX="0"/></Border.RenderTransform>
                  </Border>
                </Grid>
              </DockPanel>
              <!-- 5.1 : paroles ; un clic ouvre Spotify -->
              <Border x:Name="EPar" Margin="0,10,0,0" CornerRadius="16" Padding="14,8,12,9" Background="#24000000" Cursor="Hand" ToolTip="Ouvrir Spotify" Visibility="Collapsed">
                <DockPanel>
                  <TextBlock DockPanel.Dock="Right" Text="&#xE8A7;" FontFamily="Segoe Fluent Icons" FontSize="12" Foreground="#E6FFFFFF" VerticalAlignment="Center" Margin="10,0,0,0"/>
                  <StackPanel>
                    <TextBlock x:Name="EPar1" FontFamily="$TitleFont" FontSize="15" TextTrimming="CharacterEllipsis"/>
                    <TextBlock x:Name="EPar2" FontSize="12.5" Foreground="#E6FFFFFF" MinHeight="16" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                  </StackPanel>
                </DockPanel>
              </Border>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,2,0,0">
                <Button x:Name="BPrev" Style="{StaticResource IconBtn}" Padding="10" Margin="0,0,18,0"><Path Width="20" Height="16" Fill="White" Stretch="Uniform" Data="M2,0 L4.5,0 L4.5,16 L2,16 Z M20,0.6 L20,15.4 Q20,16.6 19,16 L6.4,8.9 Q5.5,8 6.4,7.1 L19,0 Q20,-0.6 20,0.6 Z"/></Button>
                <Button x:Name="BPlay" Style="{StaticResource IconBtn}" Padding="10"><Grid Width="28" Height="28">
                  <TextBlock x:Name="BPlayIco" Visibility="Collapsed"/>
                  <Path x:Name="BPauseShape" Fill="White" Data="M7,3.5 Q7,2 8.5,2 L11,2 Q12.5,2 12.5,3.5 L12.5,24.5 Q12.5,26 11,26 L8.5,26 Q7,26 7,24.5 Z M15.5,3.5 Q15.5,2 17,2 L19.5,2 Q21,2 21,3.5 L21,24.5 Q21,26 19.5,26 L17,26 Q15.5,26 15.5,24.5 Z"/>
                  <Path x:Name="BPlayShape" Fill="White" Visibility="Collapsed" Data="M8,3.8 Q8,1.9 9.7,2.9 L24.6,12.3 Q26.1,13.3 24.6,14.3 L9.7,23.7 Q8,24.7 8,22.8 Z"/>
                </Grid></Button>
                <Button x:Name="BNext" Style="{StaticResource IconBtn}" Padding="10" Margin="18,0,0,0"><Path Width="20" Height="16" Fill="White" Stretch="Uniform" Data="M18,0 L15.5,0 L15.5,16 L18,16 Z M0,0.6 L0,15.4 Q0,16.6 1,16 L13.6,8.9 Q14.5,8 13.6,7.1 L1,0 Q0,-0.6 0,0.6 Z"/></Button>
              </StackPanel>
              <!-- 4.60 : vue agrandie seulement : titres à venir (file Spotify) et playlists -->
              <Grid x:Name="MBig" Margin="0,12,0,0" Visibility="Collapsed">
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="20"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <StackPanel>
                  <TextBlock Text="À suivre" FontSize="11" Foreground="#E6FFFFFF" Margin="0,0,0,6"/>
                  <StackPanel x:Name="MQueue"/>
                  <TextBlock x:Name="MQueueEmpty" Text="Rien dans la file" FontSize="12" Foreground="#E6FFFFFF" Visibility="Collapsed"/>
                </StackPanel>
                <StackPanel Grid.Column="2">
                  <TextBlock Text="Tes playlists" FontSize="11" Foreground="#E6FFFFFF" Margin="0,0,0,6"/>
                  <StackPanel x:Name="MLists"/>
                </StackPanel>
              </Grid>
            </StackPanel>

            <!-- Nox -->
            <StackPanel x:Name="PgNox" Visibility="Collapsed">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <Grid x:Name="NEcl" VerticalAlignment="Center"/>
                <StackPanel Grid.Column="1" Margin="14,0,0,0" VerticalAlignment="Center">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="Nox" FontFamily="$TitleFont" FontSize="16"/>
                    <Rectangle x:Name="NDot" Width="8" Height="8" RadiusX="4" RadiusY="4" Margin="9,3,0,0" VerticalAlignment="Center" Fill="#B8B8C2"/>
                    <TextBlock x:Name="NState" FontSize="12.5" Foreground="#B8B8C2" Margin="6,3,0,0" VerticalAlignment="Center"/>
                    <TextBlock x:Name="NBusy" Text="  · écrit…" FontSize="12.5" Foreground="#F3DDB4" Margin="0,3,0,0" VerticalAlignment="Center" Visibility="Collapsed"/>
                  </StackPanel>
                  <TextBlock x:Name="NAct" FontSize="12.5" Foreground="#B8B8C2" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                </StackPanel>
              </Grid>
              <Border x:Name="NLastBox" Margin="0,10,0,0" Background="#14FFFFFF" CornerRadius="16" Padding="12,7" Visibility="Collapsed">
                <StackPanel>
                  <TextBlock x:Name="NLastTime" FontSize="10.5" Foreground="#B8B8C2"/>
                  <TextBlock x:Name="NLast" FontSize="12.5" Foreground="#F4F4F6" TextWrapping="Wrap" MaxHeight="50" TextTrimming="CharacterEllipsis"/>
                  <StackPanel x:Name="NBtns" Orientation="Horizontal" Margin="0,7,0,0" Visibility="Collapsed"/>
                </StackPanel>
              </Border>
              <Border x:Name="NConfirm" Margin="0,8,0,0" Background="#24F3DDB4" CornerRadius="16" Padding="12,8" Visibility="Collapsed">
                <DockPanel>
                  <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="8,0,0,0">
                    <Button x:Name="BConfNo" Style="{StaticResource Chip}" Margin="0,0,6,0"><TextBlock Text="Annuler" FontSize="12"/></Button>
                    <Button x:Name="BConfOk" Style="{StaticResource Chip}" Background="#F3DDB4" Foreground="#1B1B1F"><TextBlock Text="Confirmer" FontSize="12" Foreground="#1B1B1F"/></Button>
                  </StackPanel>
                  <TextBlock x:Name="NConfText" FontSize="12.5" TextWrapping="Wrap" VerticalAlignment="Center"/>
                </DockPanel>
              </Border>
              <Border x:Name="NSms" Margin="0,8,0,0" Background="#14FFFFFF" CornerRadius="16" Padding="12,7" Visibility="Collapsed">
                <DockPanel>
                  <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="8,0,0,0">
                    <Button x:Name="BSmsReply" Style="{StaticResource Chip}" Background="#F3DDB4" Foreground="#1B1B1F" Margin="0,0,6,0"><TextBlock Text="Répondre" FontSize="12" Foreground="#1B1B1F"/></Button>
                    <Button x:Name="BSmsX" Style="{StaticResource Chip}" ToolTip="Ne pas répondre"><TextBlock Text="&#xE711;" FontFamily="Segoe Fluent Icons" FontSize="10"/></Button>
                  </StackPanel>
                  <StackPanel VerticalAlignment="Center">
                    <TextBlock x:Name="NSmsWho" FontSize="10.5" Foreground="#B8B8C2" TextTrimming="CharacterEllipsis"/>
                    <TextBlock x:Name="NSmsText" FontSize="12.5" Foreground="#F4F4F6" TextWrapping="Wrap" MaxHeight="34" TextTrimming="CharacterEllipsis"/>
                  </StackPanel>
                </DockPanel>
              </Border>
              <Border Margin="0,10,0,0" CornerRadius="18" Background="#3B000000" Height="36" Padding="14,0,3,0">
                <DockPanel>
                  <Button x:Name="BSend" DockPanel.Dock="Right" Style="{StaticResource IconBtn}" Padding="7"><TextBlock Text="&#xE724;" FontFamily="Segoe Fluent Icons" FontSize="13"/></Button>
                  <Button x:Name="BMic" DockPanel.Dock="Right" Style="{StaticResource IconBtn}" Padding="7" ToolTip="Maintiens pour parler à Nox"><TextBlock Text="&#xE720;" FontFamily="Segoe Fluent Icons" FontSize="13"/></Button>
                  <Button x:Name="BCall" DockPanel.Dock="Right" Style="{StaticResource IconBtn}" Padding="7" ToolTip="Rappelle-moi : Nox appelle ton portable"><TextBlock Text="&#xE717;" FontFamily="Segoe Fluent Icons" FontSize="13"/></Button>
                  <Grid VerticalAlignment="Center">
                    <TextBlock x:Name="NPh" Text="Écris à Nox, ou maintiens le micro" FontSize="13" Foreground="#B8B8C2" IsHitTestVisible="False"/>
                    <TextBox x:Name="NInput" Background="Transparent" BorderThickness="0" Foreground="White" CaretBrush="White" FontSize="13" Padding="-2,0,0,0" FontFamily="$BodyFont"/>
                  </Grid>
                </DockPanel>
              </Border>
            </StackPanel>

            <!-- Maison : routines et pièces (lumières Hue, par Nox) -->
            <StackPanel x:Name="PgHouse" Visibility="Collapsed">
              <DockPanel Margin="2,0,0,8">
                <TextBlock x:Name="HSummary" DockPanel.Dock="Right" FontSize="12" Foreground="#E6FFFFFF"/>
                <TextBlock Text="Maison" FontFamily="$TitleFont" FontSize="15"/>
              </DockPanel>
              <WrapPanel x:Name="HRoutines" Margin="0,0,0,10"/>
              <UniformGrid x:Name="HRooms" Columns="3"/>
              <TextBlock x:Name="HEmpty" Text="Les lumières arrivent…" FontSize="12.5" Foreground="#E6FFFFFF" Margin="2,2,0,2"/>
            </StackPanel>

            <!-- Agenda : les 7 prochains jours, puis les rendez-vous du jour choisi -->
            <StackPanel x:Name="PgAgenda" Visibility="Collapsed">
              <TextBlock x:Name="AMonth" FontSize="12" Foreground="#E6FFFFFF" Margin="2,0,0,6"/>
              <UniformGrid x:Name="ADays" Columns="7" Margin="0,0,0,10"/>
              <StackPanel x:Name="AList"/>
            </StackPanel>

            <!-- Dernières notifications (v4.52) -->
            <StackPanel x:Name="PgNotifs" Visibility="Collapsed">
              <StackPanel x:Name="NotifList"/>
              <Button x:Name="NotifClear" Style="{StaticResource Chip}" HorizontalAlignment="Left" Visibility="Collapsed"><TextBlock Text="Tout effacer" FontSize="12"/></Button>
            </StackPanel>
          </Grid>

        </DockPanel>
      </Border>

    </Canvas>
    <!-- fin liseré, dessiné par-dessus tout le reste -->
    <Path x:Name="Edge" IsHitTestVisible="False" Stroke="#24FFFFFF" StrokeThickness="1"/>
    <!-- pochette qui « voyage » du second galet vers la vue ouverte -->
    <Border x:Name="Flyer" Visibility="Collapsed" CornerRadius="12" IsHitTestVisible="False"/>
  </Canvas>
</Window>

"@

try {
  $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
  $cfg = @{ logPath = [string]$LogPath; accent = $DefaultAccent; chargeColor = $ChargeColor; hideFullscreen = [bool]$HideInFullscreen; chromeShift = [bool]$ChromeAdresse; followScreen = [bool]$SuivreEcran; chromeOffset = [double]$ChromeDecalage; version = $Version }
  $app = New-Object Island.App($win, $sync, $cfg)
} catch {
  $sync.stop = $true
  Fail 'interface' ($_.Exception.ToString())
}

Log 'démarrée'
try { $null = $win.ShowDialog() } catch { Log ("ShowDialog : " + $_.Exception.ToString()) }
Log 'fenêtre fermée'

# ---------- Fermeture ----------
$sync.stop = $true
foreach ($w in $workers) { try { $null = $w.BeginStop($null, $null) } catch {} }
if ($sync.restart) { Log 'redémarrage'; Restart-Island }
try { $script:mutex.ReleaseMutex() } catch {}
[System.Diagnostics.Process]::GetCurrentProcess().Kill()   # ferme aussi les fils de fond, sans attendre
