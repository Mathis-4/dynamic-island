// Le lecteur réduit : une petite fenêtre Windows sans cadre ni barre d'adresse, toujours au-dessus.
// Elle vit tant que la page garde le flux /local/mini ouvert ; ses boutons repartent vers la page par ce flux.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

public static class SillonMini {
  public static string Polices = "", Memoire = "";
  const double L = 404, H = 116;
  static readonly object cle = new object();
  static Fenetre active;

  // flux != null : ouvre la fenêtre et envoie ses ordres, un par ligne. flux == null : la page donne ce qui joue.
  public static void Servir(Stream flux, string requete) {
    Dictionary<string, string> d = Lire(requete);
    if (flux == null) { Fenetre a = active; if (a != null) a.Montrer(d); return; }
    Fenetre f = null; ManualResetEvent pret = new ManualResetEvent(false);
    lock (cle) {
      if (active != null) active.Fermer();
      Thread t = new Thread(delegate() { try { f = new Fenetre(d); active = f; f.Ouvrir(pret); } catch { } finally { if (f != null) f.Ordres.Add("ferme"); pret.Set(); } });
      t.SetApartmentState(ApartmentState.STA); t.IsBackground = true; t.Start(); pret.WaitOne(8000);
    }
    if (f == null) return;
    try {
      while (true) {
        string o; if (!f.Ordres.TryTake(out o, 1000)) o = "";   // ligne vide : la page est-elle toujours là ?
        byte[] b = Encoding.ASCII.GetBytes(o + "\n"); flux.Write(b, 0, b.Length); flux.Flush();
        if (o == "ferme") break;
      }
    } catch { } finally { f.Fermer(); if (active == f) active = null; }
  }
  static Dictionary<string, string> Lire(string q) {
    Dictionary<string, string> d = new Dictionary<string, string>();
    foreach (string x in (q ?? "").Split('&')) { int i = x.IndexOf('='); if (i > 0) d[x.Substring(0, i)] = Uri.UnescapeDataString(x.Substring(i + 1)); }
    return d;
  }
  public static bool Capturer(string fichier) { Fenetre f = active; return f != null && f.Capturer(fichier); }

  public static bool CapturerMenu(string fichier) { Fenetre f = active; return f != null && f.CapturerMenu(fichier); }

  class Fenetre {
    public readonly BlockingCollection<string> Ordres = new BlockingCollection<string>();
    readonly Dispatcher fil = Dispatcher.CurrentDispatcher;
    readonly Window w = new Window(); readonly Grid fond = new Grid();
    readonly Image pochette = new Image(); readonly TextBlock titre = new TextBlock(), artiste = new TextBlock(), temps = new TextBlock();
    readonly System.Windows.Shapes.Path vague = new System.Windows.Shapes.Path(), crete = new System.Windows.Shapes.Path(), icone = new System.Windows.Shapes.Path(), coeur = new System.Windows.Shapes.Path();
    readonly RectangleGeometry passe = new RectangleGeometry(new Rect(0, 0, 0, H)); readonly System.Windows.Shapes.Rectangle ligne = new System.Windows.Shapes.Rectangle();
    readonly Popup menu = new Popup(); readonly StackPanel choix = new StackPanel(); readonly Border panneau = new Border(); TextBlock choixAime; bool plein;
    string image = ""; double pos, duree; bool joue; DateTime depuis = DateTime.UtcNow;

    public Fenetre(Dictionary<string, string> d) {
      FontFamily police = new FontFamily(new Uri("file:///" + Polices.Replace('\\', '/').TrimEnd('/') + "/"), "./#Albert Sans, Segoe UI");
      w.Title = "Sillon, lecteur réduit"; w.WindowStyle = WindowStyle.None; w.AllowsTransparency = true; w.Background = Brushes.Transparent; w.ResizeMode = ResizeMode.NoResize;
      w.Topmost = true; w.ShowInTaskbar = false; w.ShowActivated = false; w.Width = L; w.Height = H; w.FontFamily = police; w.Foreground = Brushes.White; w.UseLayoutRounding = true;
      fond.Clip = new RectangleGeometry(new Rect(0, 0, L, H), 20, 20); fond.Cursor = Cursors.Hand; w.Content = fond;

      Canvas c = new Canvas(); c.Clip = passe; c.IsHitTestVisible = false; fond.Children.Add(c);
      vague.Data = Geometry.Parse("M0,50 C50,34 86,62 140,50 C196,38 226,60 280,46 C330,34 366,54 404,44 L404,116 L0,116 Z");
      crete.Data = Geometry.Parse("M0,50 C50,34 86,62 140,50 C196,38 226,60 280,46 C330,34 366,54 404,44"); crete.StrokeThickness = 1.5; c.Children.Add(vague); c.Children.Add(crete);
      ligne.Width = 2; ligne.Fill = Brushes.White; ligne.HorizontalAlignment = HorizontalAlignment.Left; ligne.IsHitTestVisible = false; fond.Children.Add(ligne);

      Border cadre = new Border(); cadre.Width = cadre.Height = 92; cadre.Margin = new Thickness(12); cadre.HorizontalAlignment = HorizontalAlignment.Left; cadre.Background = new SolidColorBrush(Color.FromRgb(38, 40, 48)); cadre.CornerRadius = new CornerRadius(8);
      pochette.Stretch = Stretch.Uniform; pochette.Clip = new RectangleGeometry(new Rect(0, 0, 92, 92), 8, 8); RenderOptions.SetBitmapScalingMode(pochette, BitmapScalingMode.HighQuality); cadre.Child = pochette; fond.Children.Add(cadre);

      StackPanel noms = new StackPanel(); noms.Margin = new Thickness(118, 13, 74, 0); noms.VerticalAlignment = VerticalAlignment.Top; noms.IsHitTestVisible = false;
      titre.FontSize = 16; titre.FontWeight = FontWeights.SemiBold; artiste.FontSize = 13; artiste.Opacity = .85; titre.TextTrimming = artiste.TextTrimming = TextTrimming.CharacterEllipsis; noms.Children.Add(titre); noms.Children.Add(artiste); fond.Children.Add(noms);
      temps.FontSize = 13; temps.HorizontalAlignment = HorizontalAlignment.Right; temps.VerticalAlignment = VerticalAlignment.Bottom; temps.Margin = new Thickness(0, 0, 16, 22); temps.IsHitTestVisible = false; fond.Children.Add(temps);

      StackPanel cmd = new StackPanel(); cmd.Orientation = Orientation.Horizontal; cmd.HorizontalAlignment = HorizontalAlignment.Left; cmd.VerticalAlignment = VerticalAlignment.Bottom; cmd.Margin = new Thickness(112, 0, 0, 10); fond.Children.Add(cmd);
      cmd.Children.Add(Bouton("arr", "Titre précédent", Forme(Arriere), 36, 16)); cmd.Children.Add(Bouton("lec", "Lecture ou pause", icone, 42, 17)); cmd.Children.Add(Bouton("av", "Titre suivant", Forme(Avant), 36, 16)); cmd.Children.Add(Bouton("aime", "Aimer", coeur, 36, 17));
      coeur.Data = Geometry.Parse("M12,20 S4,15.2 4,9.4 A4.4,4.4 0 0 1 12,7 A4.4,4.4 0 0 1 20,9.4 C20,15.2 12,20 12,20 Z"); coeur.Stroke = Brushes.White; coeur.StrokeThickness = 1.6; coeur.Stretch = Stretch.Uniform;
      StackPanel coin = new StackPanel(); coin.Orientation = Orientation.Horizontal; coin.HorizontalAlignment = HorizontalAlignment.Right; coin.VerticalAlignment = VerticalAlignment.Top; coin.Margin = new Thickness(0, 8, 8, 0); fond.Children.Add(coin);
      coin.Children.Add(Bouton("grand", "Revenir à Sillon", Trait("M5,5 L11,5 M5,5 L5,11 M5,5 L11,11 M19,19 L13,19 M19,19 L19,13 M19,19 L13,13"), 28, 11)); coin.Children.Add(Bouton("ferme", "Fermer le lecteur réduit", Trait("M6,6 L18,18 M18,6 L6,18"), 28, 10));

      // Un clic avance dans le titre, un glissé déplace la fenêtre.
      fond.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) {
        double x = e.GetPosition(fond).X, g = w.Left, h = w.Top; try { w.DragMove(); } catch { }
        if (Math.Abs(w.Left - g) + Math.Abs(w.Top - h) > 1) { Retenir(); return; }
        if (duree > 0 && x > 108) { pos = Math.Max(0, Math.Min(.995, x / L)) * duree; depuis = DateTime.UtcNow; Avancer(); Ordres.Add("va:" + (long)pos); }
      };
      // Clic droit : les mêmes choix que dans la grande fenêtre.
      choix.Children.Add(Choix("aime", "Ajouter aux titres aimés", false)); choixAime = (TextBlock)((Border)choix.Children[0]).Child;
      choix.Children.Add(Choix("mix", "Mix de ce titre", false)); choix.Children.Add(Choix("liste", "Ajouter à une playlist", true)); choix.Children.Add(Choix("album", "Voir l’album", true)); choix.Children.Add(Choix("artiste", "Voir l’artiste", true));
      panneau.CornerRadius = new CornerRadius(14); panneau.Padding = new Thickness(6); panneau.Width = 230; panneau.Child = choix; panneau.BorderThickness = new Thickness(1); panneau.BorderBrush = new SolidColorBrush(Color.FromArgb(40, 255, 255, 255));
      menu.Child = panneau; menu.AllowsTransparency = true; menu.StaysOpen = false; menu.Placement = PlacementMode.MousePoint; menu.PlacementTarget = fond;
      fond.MouseRightButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; if (plein) menu.IsOpen = true; };
      DispatcherTimer t = new DispatcherTimer(); t.Interval = TimeSpan.FromMilliseconds(250); t.Tick += delegate { Avancer(); }; t.Start();
      w.Closed += delegate { menu.IsOpen = false; t.Stop(); fil.BeginInvokeShutdown(DispatcherPriority.Background); };
      Appliquer(d); Placer();
    }
    public void Ouvrir(ManualResetEvent pret) { w.Show(); pret.Set(); Dispatcher.Run(); }
    public void Fermer() { try { fil.BeginInvoke(new Action(delegate { w.Close(); })); } catch { } }
    public void Montrer(Dictionary<string, string> d) { fil.BeginInvoke(new Action(delegate { Appliquer(d); })); }

    const string Lire1 = "M7,4.6 L7,19.4 C7,20.2 7.9,20.7 8.6,20.3 L20.2,12.9 C20.8,12.5 20.8,11.6 20.2,11.2 L8.6,3.7 C7.9,3.3 7,3.8 7,4.6 Z", Pause = "M5.5,4 H10.3 V20 H5.5 Z M13.7,4 H18.5 V20 H13.7 Z",
      Avant = "M5,5.3 L5,18.7 C5,19.5 5.9,19.9 6.5,19.4 L15,12.8 C15.5,12.4 15.5,11.6 15,11.2 L6.5,4.6 C5.9,4.1 5,4.5 5,5.3 Z M16.5,4.5 H19.5 V19.5 H16.5 Z", Arriere = "M19,5.3 L19,18.7 C19,19.5 18.1,19.9 17.5,19.4 L9,12.8 C8.5,12.4 8.5,11.6 9,11.2 L17.5,4.6 C18.1,4.1 19,4.5 19,5.3 Z M4.5,4.5 H7.5 V19.5 H4.5 Z";
    static System.Windows.Shapes.Path Forme(string g) { System.Windows.Shapes.Path p = new System.Windows.Shapes.Path(); p.Data = Geometry.Parse(g); p.Fill = Brushes.White; p.Stretch = Stretch.Uniform; return p; }
    static System.Windows.Shapes.Path Trait(string g) { System.Windows.Shapes.Path p = Forme(g); p.Fill = null; p.Stroke = Brushes.White; p.StrokeThickness = 1.6; return p; }
    Border Bouton(string ordre, string nom, System.Windows.Shapes.Path dessin, double cote, double taille) {
      Border b = new Border(); b.Width = b.Height = cote; b.CornerRadius = new CornerRadius(cote / 2); b.Background = Brushes.Transparent; b.ToolTip = nom; b.VerticalAlignment = VerticalAlignment.Center; b.Child = dessin;
      dessin.Width = dessin.Height = taille; dessin.HorizontalAlignment = HorizontalAlignment.Center; dessin.VerticalAlignment = VerticalAlignment.Center; dessin.IsHitTestVisible = false;
      b.MouseEnter += delegate { b.Background = new SolidColorBrush(Color.FromArgb(60, 255, 255, 255)); }; b.MouseLeave += delegate { b.Background = Brushes.Transparent; };
      b.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; };
      b.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; if (ordre == "ferme") w.Close(); else { if (ordre == "grand") Agrandir(); Ordres.Add(ordre); } };
      return b;
    }

    Border Choix(string ordre, string nom, bool grand) {
      TextBlock x = new TextBlock(); x.Text = nom; x.FontSize = 14; x.FontFamily = w.FontFamily; x.Foreground = Brushes.White; x.VerticalAlignment = VerticalAlignment.Center;
      Border b = new Border(); b.Height = 38; b.Padding = new Thickness(12, 0, 12, 0); b.CornerRadius = new CornerRadius(9); b.Background = Brushes.Transparent; b.Cursor = Cursors.Hand; b.Child = x;
      b.MouseEnter += delegate { b.Background = new SolidColorBrush(Color.FromArgb(44, 255, 255, 255)); }; b.MouseLeave += delegate { b.Background = Brushes.Transparent; };
      b.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; menu.IsOpen = false; if (grand) Agrandir(); Ordres.Add(ordre); };
      return b;
    }

    static string Champ(Dictionary<string, string> d, string k) { string v; return d.TryGetValue(k, out v) ? v : ""; }
    static double Nombre(Dictionary<string, string> d, string k) { double v; return double.TryParse(Champ(d, k), System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out v) ? v : 0; }
    static Color Teinte(Dictionary<string, string> d, string k, Color sinon) { string v = Champ(d, k); return Regex.IsMatch(v, "^[0-9a-f]{6}$") ? Color.FromRgb(Convert.ToByte(v.Substring(0, 2), 16), Convert.ToByte(v.Substring(2, 2), 16), Convert.ToByte(v.Substring(4, 2), 16)) : sinon; }
    void Appliquer(Dictionary<string, string> d) {
      titre.Text = Champ(d, "titre") != "" ? Champ(d, "titre") : "Rien en lecture"; artiste.Text = Champ(d, "artistes") != "" ? Champ(d, "artistes") : "Choisis un titre dans Sillon";
      pos = Nombre(d, "pos"); duree = Nombre(d, "duree"); joue = Champ(d, "joue") == "1"; depuis = DateTime.UtcNow;
      Color nuit = Teinte(d, "nuit", Color.FromRgb(27, 32, 48)), a = Teinte(d, "a", Color.FromRgb(120, 136, 210)), b = Teinte(d, "b", Color.FromRgb(120, 96, 160)), clair = Teinte(d, "clair", Colors.White);
      plein = Champ(d, "titre") != ""; if (!plein) menu.IsOpen = false; choixAime.Text = Champ(d, "aime") == "1" ? "Retirer des titres aimés" : "Ajouter aux titres aimés"; panneau.Background = new SolidColorBrush(nuit);
      fond.Background = new SolidColorBrush(nuit); vague.Fill = new LinearGradientBrush(a, b, 20); crete.Stroke = new SolidColorBrush(clair);
      icone.Data = Geometry.Parse(joue ? Pause : Lire1); icone.Fill = Brushes.White; icone.Stretch = Stretch.Uniform; coeur.Fill = Champ(d, "aime") == "1" ? Brushes.White : null;
      string u = Champ(d, "img"); if (u != image) { image = u; pochette.Source = Pochette(u); }
      Avancer();
    }
    // Seulement les images de Spotify, comme dans la page.
    static ImageSource Pochette(string u) {
      Uri x; if (!Uri.TryCreate(u, UriKind.Absolute, out x) || x.Scheme != "https" || !(x.Host.EndsWith(".scdn.co") || x.Host.EndsWith(".spotifycdn.com"))) return null;
      try { BitmapImage i = new BitmapImage(); i.BeginInit(); i.UriSource = x; i.DecodePixelWidth = 276; i.EndInit(); return i; } catch { return null; }
    }
    void Avancer() {
      double p = pos + (joue ? (DateTime.UtcNow - depuis).TotalMilliseconds : 0); if (p > duree) p = duree; double x = duree > 0 ? p / duree * L : 0;
      passe.Rect = new Rect(0, 0, x, H); ligne.Margin = new Thickness(Math.Max(0, x - 1), 50, 0, 0); ligne.Visibility = duree > 0 ? Visibility.Visible : Visibility.Collapsed;
      TimeSpan s = TimeSpan.FromMilliseconds(p); temps.Text = duree > 0 ? (int)s.TotalMinutes + ":" + s.Seconds.ToString("00") : "";
    }

    // Même place que la dernière fois, si elle est toujours sur un écran ; sinon en bas à droite.
    void Placer() {
      Rect z = SystemParameters.WorkArea; w.WindowStartupLocation = WindowStartupLocation.Manual; w.Left = z.Right - L - 20; w.Top = z.Bottom - H - 20;
      try { string[] m = File.ReadAllText(Memoire).Split(' '); double x = double.Parse(m[0], System.Globalization.CultureInfo.InvariantCulture), y = double.Parse(m[1], System.Globalization.CultureInfo.InvariantCulture);
        Rect e = new Rect(SystemParameters.VirtualScreenLeft, SystemParameters.VirtualScreenTop, SystemParameters.VirtualScreenWidth, SystemParameters.VirtualScreenHeight); if (e.Contains(new Rect(x, y, L, H))) { w.Left = x; w.Top = y; } } catch { }
    }
    void Retenir() { try { File.WriteAllText(Memoire, w.Left.ToString(System.Globalization.CultureInfo.InvariantCulture) + " " + w.Top.ToString(System.Globalization.CultureInfo.InvariantCulture)); } catch { } }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string classe, string titre);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int n);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    static void Agrandir() { IntPtr h = FindWindow("Chrome_WidgetWin_1", "Sillon"); if (h == IntPtr.Zero) return; if (IsIconic(h)) ShowWindow(h, 9); SetForegroundWindow(h); }

    public bool CapturerMenu(string fichier) {
      return (bool)fil.Invoke(new Func<bool>(delegate {
        menu.IsOpen = true; panneau.UpdateLayout(); bool ouvert = menu.IsOpen && panneau.ActualHeight > 150; RenderTargetBitmap r = new RenderTargetBitmap((int)panneau.ActualWidth * 2, (int)panneau.ActualHeight * 2, 192, 192, PixelFormats.Pbgra32); r.Render(panneau); menu.IsOpen = false;
        PngBitmapEncoder e = new PngBitmapEncoder(); e.Frames.Add(BitmapFrame.Create(r)); using (FileStream f = File.Create(fichier)) e.Save(f); return ouvert;
      }));
    }
    public bool Capturer(string fichier) {
      return (bool)fil.Invoke(new Func<bool>(delegate { RenderTargetBitmap r = new RenderTargetBitmap((int)L * 2, (int)H * 2, 192, 192, PixelFormats.Pbgra32); r.Render(fond); PngBitmapEncoder e = new PngBitmapEncoder(); e.Frames.Add(BitmapFrame.Create(r)); using (FileStream f = File.Create(fichier)) e.Save(f); return w.IsVisible && w.Topmost; }));
    }
  }
}
