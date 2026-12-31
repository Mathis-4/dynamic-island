# Sillon : lecteur Spotify perso. Ce programme sert la page à la fenêtre Edge et fait tourner Soloist,
# le lecteur officiel de Spotify. Il n'écoute que sur ce PC (127.0.0.1). Rien n'est envoyé ailleurs qu'à Spotify, GitHub (mises à jour) et LRCLIB (titre, artiste et durée, pour les paroles).
param([int]$Port = 47821, [string]$Base = (Join-Path $env:LOCALAPPDATA 'Sillon'), [switch]$SansFenetre, [switch]$SansMaj, [int]$Duree = 0)
$ErrorActionPreference = 'Stop'
$Version = '1.10.2'
$Ici = $PSScriptRoot
$Url = "http://127.0.0.1:$Port/"
$ZipSoloist = 'https://soloist-builds.spotifycdn.com/soloist_release_windows_x86_64.zip'
$Dep = 'Mathis-4/dynamic-island'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
New-Item -ItemType Directory -Force $Base | Out-Null
Set-Location $Base
$Journal = Join-Path $Base 'sillon.log'
if ((Test-Path $Journal) -and (Get-Item $Journal).Length -gt 200KB) { Remove-Item $Journal }
function Noter($m) { try { Add-Content -Path $Journal -Encoding UTF8 -Value ((Get-Date -Format 's') + ' ' + $m) } catch { } }

function Ouvrir-Fenetre {
  if ($SansFenetre) { return }
  $edge = $null
  foreach ($r in 'HKCU:', 'HKLM:') { if (-not $edge) { $edge = (Get-ItemProperty "$r\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\msedge.exe" -ErrorAction SilentlyContinue).'(default)' } }
  if ($edge -and (Test-Path $edge)) { Start-Process $edge "--app=$Url", '--window-size=1440,900' } else { Start-Process $Url }
}

# Une seule instance : relancer Sillon rouvre simplement la fenêtre.
$premier = $false
$verrou = New-Object Threading.Mutex($true, "Local\Sillon-$Port", [ref]$premier)
if (-not $premier) { Ouvrir-Fenetre; exit 0 }

# Version qui ne s'est jamais ouverte : retour à la précédente.
$Essai = Join-Path $Base 'essai.txt'; $Avant = Join-Path $Base 'app.avant'; $App = Join-Path $Base 'app'; $Neuf = Join-Path $Base 'app.neuf'
if (-not $SansMaj) {
  if ((Test-Path $Essai) -and (Test-Path $Avant) -and $Ici -like "$App\*") {
    Noter "la version $Version ne s'est pas ouverte, retour à la précédente"
    try {
      Set-Content (Join-Path $Base 'refus.txt') $Version
      Remove-Item $Essai; Remove-Item "$App.mauvais" -Recurse -Force -ErrorAction SilentlyContinue
      Rename-Item $App 'app.mauvais'; Rename-Item $Avant 'app'
      $verrou.ReleaseMutex(); $verrou.Dispose()
      Start-Process (Join-Path $env:WINDIR 'System32\conhost.exe') ('--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $App 'sillon\sillon.ps1') + '"')
      exit 0
    } catch { Noter "retour impossible : $_" }
  }
  if (Test-Path $Avant) { Set-Content $Essai $Version }
}

Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISortie { [PreserveSig] int Activate(ref Guid id, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISorties { int f(); [PreserveSig] int GetDefaultAudioEndpoint(int flux, int role, out ISortie s); }
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class Sorties { }
[ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ICompteur { [PreserveSig] int GetPeakValue(out float v); }

public static class SillonServeur {
  public static string Racine, Polices, Version = "";
  public static volatile string Etat = "demarre";
  public static volatile int Ws, Silence, Attend;
  public static volatile bool Fin, Vu, Joue;
  public static ConcurrentQueue<string> Ordres = new ConcurrentQueue<string>();
  public static Action<Stream, string> Mini;   // le lecteur réduit (mini.cs)
  static TcpListener ecoute; static string hote, origine;
  static readonly Regex Nom = new Regex(@"^[A-Za-z0-9-]+\.(html|css|js|svg|ico|ttf|woff2)$");
  static readonly Dictionary<string, string> Types = new Dictionary<string, string> {
    { ".html", "text/html; charset=utf-8" }, { ".css", "text/css; charset=utf-8" }, { ".js", "text/javascript; charset=utf-8" }, { ".svg", "image/svg+xml" }, { ".ico", "image/x-icon" }, { ".ttf", "font/ttf" }, { ".woff2", "font/woff2" } };
  const string Csp = "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; font-src 'self'; img-src 'self' https://*.scdn.co https://*.spotifycdn.com; connect-src 'self' http://*:47822 https://api.spotify.com https://accounts.spotify.com https://lrclib.net ws://127.0.0.1:*; media-src blob:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";

  // Sans cela, Soloist hérite de nos connexions et les garde ouvertes si Sillon est coupé net.
  [DllImport("kernel32.dll")] static extern bool SetHandleInformation(IntPtr h, int masque, int valeur);
  static void Garder(Socket s) { SetHandleInformation(s.Handle, 1, 0); }
  public static void Demarrer(int port) {
    hote = "127.0.0.1:" + port; origine = "http://" + hote;
    ecoute = new TcpListener(IPAddress.Loopback, port); ecoute.ExclusiveAddressUse = true; Garder(ecoute.Server); ecoute.Start();
    Thread t = new Thread(delegate() { while (true) { TcpClient c; try { c = ecoute.AcceptTcpClient(); Garder(c.Client); } catch { return; } ThreadPool.QueueUserWorkItem(delegate { Servir(c); }); } });
    t.IsBackground = true; t.Start();
  }
  public static void Arreter() { try { ecoute.Stop(); } catch { } }

  static void Servir(TcpClient c) {
    try { using (c) { c.ReceiveTimeout = 5000; c.NoDelay = true; c.SendTimeout = 10000; using (NetworkStream s = c.GetStream()) {
      StringBuilder b = new StringBuilder(); byte[] un = new byte[2048]; string tete = null;
      while (b.Length < 32768) { int n = s.Read(un, 0, un.Length); if (n <= 0) return; b.Append(Encoding.ASCII.GetString(un, 0, n)); int f = b.ToString().IndexOf("\r\n\r\n", StringComparison.Ordinal); if (f >= 0) { tete = b.ToString(0, f); break; } }
      if (tete == null) return;
      string[] l = tete.Split(new string[] { "\r\n" }, StringSplitOptions.None); string[] p = l[0].Split(' ');
      Dictionary<string, string> h = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
      for (int i = 1; i < l.Length; i++) { int d = l[i].IndexOf(':'); if (d > 0) h[l[i].Substring(0, d)] = l[i].Substring(d + 1).Trim(); }
      string v; if (p.Length < 3 || !h.TryGetValue("Host", out v) || v != hote) { Repondre(s, "403 Forbidden", "text/plain", new byte[0]); return; }
      string chemin = p[1].Split('?')[0];
      if (chemin == "/local" || chemin.StartsWith("/local/")) { Local(s, p[0], chemin, p[1].IndexOf('?') < 0 ? "" : p[1].Substring(p[1].IndexOf('?') + 1), h); return; }
      if (p[0] != "GET") { Repondre(s, "405 Method Not Allowed", "text/plain", new byte[0]); return; }
      string nom = chemin == "/" || chemin == "/retour" ? "index.html" : chemin.Substring(1), dossier = Racine;
      if (nom.StartsWith("polices/")) { nom = nom.Substring(8); dossier = Polices; }
      string plein = Path.Combine(dossier, Nom.IsMatch(nom) ? nom : "-");
      if (!Nom.IsMatch(nom) || !File.Exists(plein)) { Repondre(s, "404 Not Found", "text/plain", new byte[0]); return; }
      Repondre(s, "200 OK", Types[Path.GetExtension(nom)], File.ReadAllBytes(plein));
    } } } catch { }
  }
  // Réservé à la page de Sillon : un autre site ne peut pas envoyer cet en-tête (pas de CORS).
  static void Local(NetworkStream s, string m, string chemin, string requete, Dictionary<string, string> h) {
    string v; bool ok = h.TryGetValue("X-Sillon", out v) && v == "1"; if (h.TryGetValue("Origin", out v) && v != origine) ok = false;
    if (!ok) { Repondre(s, "403 Forbidden", "text/plain", new byte[0]); return; }
    if (chemin == "/local/niveau") { Niveau(s); return; }
    if (chemin == "/local/mini") {
      if (Mini == null) { Repondre(s, "404 Not Found", "text/plain", new byte[0]); return; }
      if (m == "GET") { Flux(s); Mini(s, requete); } else { Mini(null, requete); Repondre(s, "200 OK", "application/json", Encoding.ASCII.GetBytes("{}")); }
      return; }
    Silence = 0; Joue = h.TryGetValue("X-Joue", out v) && v == "1";
    if (chemin == "/local/fin" && m == "POST") Fin = true;
    else { Fin = false; Vu = true;
      if (m == "GET") Attend = 0;
      if (chemin == "/local/attends" && m == "POST") Attend = 900;
      if (m == "POST" && (chemin == "/local/installer" || chemin == "/local/cle") && Ordres.Count < 3) { Ordres.Enqueue(chemin.Substring(7)); if (chemin == "/local/installer") Etat = "telecharge"; } }
    Repondre(s, "200 OK", "application/json", Encoding.UTF8.GetBytes("{\"etat\":\"" + Etat + "\",\"ws\":" + Ws + ",\"version\":\"" + Version + "\"}"));
  }
  // Niveau de la sortie audio de Windows (comme la barre du mélangeur), 30 fois par seconde, un octet à chaque fois.
  // Rien n'est enregistré ni analysé : ce chiffre fait seulement onduler la lumière à l'écran.
  static void Niveau(NetworkStream s) {
    Flux(s); ICompteur m = null; byte[] un = new byte[1];
    for (int i = 0; ; i++) {
      if (i % 90 == 0) { m = null; try { ISortie d; object o; Guid g = typeof(ICompteur).GUID; if (((ISorties)new Sorties()).GetDefaultAudioEndpoint(0, 1, out d) == 0 && d != null && d.Activate(ref g, 23, IntPtr.Zero, out o) == 0) m = (ICompteur)o; } catch { } }
      float v = 0; try { if (m != null) m.GetPeakValue(out v); } catch { m = null; }
      un[0] = (byte)Math.Max(0, Math.Min(255, v * 255)); s.Write(un, 0, 1); Thread.Sleep(33);
    }
  }
  static void Flux(NetworkStream s) {
    byte[] t = Encoding.ASCII.GetBytes("HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n"); s.Write(t, 0, t.Length);
  }
  static void Repondre(NetworkStream s, string code, string type, byte[] corps) {
    byte[] t = Encoding.ASCII.GetBytes("HTTP/1.1 " + code + "\r\nContent-Type: " + type + "\r\nContent-Length: " + corps.Length + "\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: " + Csp + "\r\nConnection: close\r\n\r\n");
    s.Write(t, 0, t.Length); s.Write(corps, 0, corps.Length); s.Flush();
  }
}
'@

[SillonServeur]::Racine = Join-Path $Ici 'appli'
[SillonServeur]::Polices = Join-Path (Split-Path $Ici) 'fonts'
[SillonServeur]::Version = $Version
# Lecteur réduit : s'il ne se compile pas, le reste de Sillon marche quand même.
try {
  Add-Type -Path (Join-Path $Ici 'mini.cs') -ReferencedAssemblies WindowsBase, PresentationCore, PresentationFramework, System.Xaml
  [SillonMini]::Polices = [SillonServeur]::Polices; [SillonMini]::Memoire = Join-Path $Base 'mini.txt'
  [SillonServeur]::Mini = [Delegate]::CreateDelegate([Action[IO.Stream, string]], [SillonMini].GetMethod('Servir'))
} catch { Noter "lecteur réduit : $_" }
# Un lecteur oublié par un arrêt brutal (installation par-dessus) gardait l'adresse de Sillon : on l'arrête avant de la prendre.
$DirSolo = Join-Path $Base 'soloist'; $Exe = Join-Path $DirSolo 'soloist.exe'
function Arreter-Solo {
  [SillonServeur]::Ws = 0
  # Seulement notre exemplaire, reconnu à son chemin exact.
  Get-Process soloist -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $Exe } | ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue; Wait-Process -Id $_.Id -Timeout 5 -ErrorAction SilentlyContinue }
  $script:solo = $null
}
Arreter-Solo
for ($i = 0; ; $i++) { try { [SillonServeur]::Demarrer($Port); $panne = $null; break } catch { $panne = $_; if ($i -ge 10) { break }; Start-Sleep -Seconds 1 } }
if ($panne) {
  Noter "port $Port occupé : $panne"
  $verrou.ReleaseMutex(); $verrou.Dispose()
  if (-not $SansFenetre) { (New-Object -ComObject WScript.Shell).Popup("Sillon ne peut pas démarrer : un autre programme utilise son adresse ($Port). Redémarre le PC et réessaie.", 0, 'Sillon', 48) | Out-Null }
  exit 1
}
Noter "Sillon $Version démarre"
Ouvrir-Fenetre

# --- Soloist ---
$Donnees = Join-Path $Base 'soloist-donnees'; $CleOk = Join-Path $Donnees 'sillon-cle.txt'
$Cache = Join-Path $Base 'soloist-cache'; $Zip = Join-Path $Base 'soloist.zip'
New-Item -ItemType Directory -Force $Donnees, $Cache | Out-Null
$solo = $null; $saisie = $null; $chute = 0; $attente = 0; $charge = $null; $majSolo = $false; $soloDepuis = Get-Date
function Etat($e) { if ([SillonServeur]::Etat -ne $e) { [SillonServeur]::Etat = $e; Noter "lecteur : $e" } }
function Demarrer-Solo {
  Remove-Item (Join-Path $Donnees 'ws.port') -ErrorAction SilentlyContinue
  $script:solo = Start-Process $Exe ('--device-name Sillon --ws 127.0.0.1:0 --initial-volume 40 --cache-size 1024 --data-dir "{0}" --cache-dir "{1}"' -f $Donnees, $Cache) -WindowStyle Hidden -PassThru -RedirectStandardError (Join-Path $Base 'soloist.log')
  $null = $script:solo.Handle   # sans cela, le code de sortie est perdu
  $script:soloDepuis = Get-Date; Etat 'demarre'
}
function Telecharger-Solo {
  if ($script:charge) { return }
  Etat 'telecharge'; $script:client = New-Object Net.WebClient; $script:charge = $script:client.DownloadFileTaskAsync($ZipSoloist, $Zip); $script:chargeDepuis = Get-Date
}
function Poser-Solo {
  $tmp = Join-Path $Base 'soloist.neuf'; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
  Expand-Archive $Zip $tmp -Force; Remove-Item $Zip
  $e = Get-ChildItem $tmp -Recurse -Filter soloist.exe | Select-Object -First 1
  if (-not $e) { throw 'soloist.exe absent du zip' }
  $sig = Get-AuthenticodeSignature $e.FullName
  Noter "signature de soloist.exe : $($sig.Status)"
  if ($sig.Status -notin 'Valid', 'NotSigned', 'UnknownError') { throw "signature refusée : $($sig.Status)" }
  Arreter-Solo
  Remove-Item $DirSolo -Recurse -Force -ErrorAction SilentlyContinue
  Move-Item $e.Directory.FullName $DirSolo; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
  Set-Content (Join-Path $DirSolo 'pose.txt') (Get-Date -Format 's')
  $script:chute = 0; $script:attente = 0
}
function Suivre-Solo {
  $o = $null
  while ([SillonServeur]::Ordres.TryDequeue([ref]$o)) {
    if ($o -eq 'installer') { Telecharger-Solo }
    if ($o -eq 'cle' -and (Test-Path $Exe) -and -not $script:saisie) { Arreter-Solo; $script:saisie = Start-Process $Exe ('setup-api-key --data-dir "{0}"' -f $Donnees) -PassThru; $null = $script:saisie.Handle; Etat 'cle' }
  }
  if ($script:charge) {
    if (-not $script:charge.IsCompleted) { if (((Get-Date) - $script:chargeDepuis).TotalMinutes -gt 10) { $script:client.CancelAsync() }; if (-not (Test-Path $Exe) -or -not $script:solo) { return } }
    else { $t = $script:charge; $script:charge = $null; try { if ($t.IsFaulted -or $t.IsCanceled) { throw 'téléchargement interrompu' }; Poser-Solo } catch { Noter "soloist : $_"; if (-not (Test-Path $Exe)) { Etat 'echec'; return }; if ($script:solo) { Etat 'marche' } } }
  }
  if ($script:saisie) { if (-not $script:saisie.HasExited) { return }; if ($script:saisie.ExitCode -eq 0) { Set-Content $CleOk 'ok' }; $script:saisie = $null; $script:chute = 0; $script:attente = 0 }
  if (-not (Test-Path $Exe)) { if ([SillonServeur]::Etat -ne 'echec') { Etat 'absent' }; return }
  if (-not (Test-Path $CleOk)) { Etat 'cle'; return }
  if ($script:solo) {
    if (-not $script:solo.HasExited) {
      $f = Join-Path $Donnees 'ws.port'
      if ([SillonServeur]::Ws -eq 0 -and (Test-Path $f)) { $n = 0; if ([int]::TryParse((Get-Content $f -Raw).Trim(), [ref]$n) -and $n -gt 0) { [SillonServeur]::Ws = $n; Etat 'marche' } }
      if ($script:chute -and ((Get-Date) - $script:soloDepuis).TotalMinutes -gt 5) { $script:chute = 0 }
      return
    }
    $code = $script:solo.ExitCode; $script:solo = $null; [SillonServeur]::Ws = 0; Noter "soloist s'est arrêté (code $code)"
    if ($code -eq 10) { Etat 'expire'; $script:chute = 99; if (-not $script:majSolo -and -not $SansMaj) { $script:majSolo = $true; Telecharger-Solo }; return }
    $script:chute++; $script:attente = 3 * $script:chute
  }
  if ($script:chute -ge 99) { return }
  if ($script:chute -ge 4) { Etat 'erreur'; return }
  if ($script:attente -gt 0) { $script:attente--; return }
  Demarrer-Solo
}

# --- Mises à jour de Sillon : préparées pendant l'écoute, posées à la fermeture ---
function Chercher-Maj {
  $e = @{ 'User-Agent' = 'Sillon' }
  $sha = (Invoke-RestMethod -UseBasicParsing -TimeoutSec 15 -Headers $e "https://api.github.com/repos/$Dep/commits/main").sha
  if ($sha -notmatch '^[0-9a-f]{40}$') { throw 'réponse GitHub inattendue' }
  $b = "https://raw.githubusercontent.com/$Dep/$sha/"
  $v = ([string](Invoke-RestMethod -UseBasicParsing -TimeoutSec 15 ($b + 'sillon/version.txt'))).Trim()
  if ($v -notmatch '^\d+\.\d+\.\d+$' -or [version]$v -le [version]$Version) { return }
  if ((Test-Path "$Base\refus.txt") -and (Get-Content "$Base\refus.txt" -Raw).Trim() -eq $v) { return }
  Remove-Item $Neuf, "$Neuf.tmp" -Recurse -Force -ErrorAction SilentlyContinue
  foreach ($f in ([string](Invoke-RestMethod -UseBasicParsing -TimeoutSec 15 ($b + 'sillon/fichiers.txt'))) -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }) {
    if ($f -notmatch '^(sillon|fonts)/([A-Za-z0-9-]+/)?[A-Za-z0-9-]+\.[a-z0-9]+$') { throw "nom refusé : $f" }
    $d = Join-Path "$Neuf.tmp" $f; New-Item -ItemType Directory -Force (Split-Path $d) | Out-Null
    Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 ($b + $f) -OutFile $d
  }
  $ps = Join-Path "$Neuf.tmp" 'sillon\sillon.ps1'; $err = $null
  [void][Management.Automation.Language.Parser]::ParseFile($ps, [ref]$null, [ref]$err)
  if ($err -or -not (Select-String -Path $ps -SimpleMatch "`$Version = '$v'" -Quiet)) { throw "version $v illisible" }
  Rename-Item "$Neuf.tmp" 'app.neuf'; Noter "version $v prête"
}
function Poser-Maj {
  if (-not (Test-Path $Neuf) -or $Ici -notlike "$App\*") { return }
  Remove-Item $Avant -Recurse -Force -ErrorAction SilentlyContinue
  Rename-Item $App 'app.avant'
  try { Rename-Item $Neuf 'app'; Noter 'mise à jour posée' } catch { Rename-Item $Avant 'app'; throw }
}

$tours = 0
try {
  $pose = Join-Path $DirSolo 'pose.txt'
  if (-not $SansMaj -and (Test-Path $pose) -and ((Get-Date) - (Get-Item $pose).LastWriteTime).TotalDays -gt 45) { $majSolo = $true; Telecharger-Solo }
  while ($true) {
    try { Suivre-Solo } catch { Noter "lecteur : $_"; $chute++; $attente = 5 }
    $tours++
    if ([SillonServeur]::Vu -and (Test-Path $Essai)) { Remove-Item $Essai -ErrorAction SilentlyContinue }
    if ($tours -eq 20 -and -not $SansMaj) { try { Chercher-Maj } catch { Noter "mise à jour : $_" } }
    if ($Duree -and $tours -ge $Duree) { break }
    # Fermeture de la fenêtre : on s'arrête 6 s après, sauf si elle revient (rechargement, page de Spotify).
    [SillonServeur]::Silence++
    if ([SillonServeur]::Attend -gt 0) { [SillonServeur]::Attend-- }
    elseif ([SillonServeur]::Fin -and [SillonServeur]::Silence -gt 6) { break }
    elseif ([SillonServeur]::Silence -gt 180 -and -not [SillonServeur]::Joue) { break }
    Start-Sleep -Seconds 1
  }
} finally {
  if ($saisie -and -not $saisie.HasExited) { Stop-Process -Id $saisie.Id -Force -ErrorAction SilentlyContinue }
  Arreter-Solo; [SillonServeur]::Arreter()
  if (-not $SansMaj) { try { Poser-Maj } catch { Noter "mise à jour : $_" } }
  Noter 'Sillon est fermé'
  $verrou.ReleaseMutex()
}
