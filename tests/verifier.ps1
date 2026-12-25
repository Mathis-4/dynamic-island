# Contrôle de la pilule avant publication (lancé par GitHub Actions sur Windows, avec Windows PowerShell 5.1 comme sur le PC).
# Vérifie le format du fichier, la version, la syntaxe, la compilation du C#, l'interface, puis fait tourner la vraie pilule
# avec un faux Nox et des données inventées. Ne lance ni la tâche planifiée, ni la mise à jour, ni les fils musique et notifications.
param([string]$Sortie = (Join-Path $env:TEMP 'captures'))
$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
$fichier = Join-Path $racine 'island.ps1'
$script:echecs = @()
function Verifier($quoi, [bool]$ok, $detail = '') {
  if ($ok) { Write-Host "OK      $quoi" } else { Write-Host "ECHEC   $quoi  $detail"; $script:echecs += $quoi }
}
function Finir {
  if ($script:echecs.Count) { Write-Host "`n$($script:echecs.Count) contrôle(s) en échec"; [Environment]::Exit(1) }
  Write-Host "`nTout est bon"; [Environment]::Exit(0)
}

# ---------- 1. format, version, syntaxe ----------
$octets = [IO.File]::ReadAllBytes($fichier)
Verifier 'encodage UTF-8 avec BOM' ($octets[0] -eq 0xEF -and $octets[1] -eq 0xBB -and $octets[2] -eq 0xBF)
Verifier 'fins de ligne LF' ([Array]::IndexOf($octets, [byte]13) -lt 0)
$tok = $null; $errs = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($fichier, [ref]$tok, [ref]$errs)
Verifier 'syntaxe PowerShell' ($errs.Count -eq 0) (($errs | Select-Object -First 5 | ForEach-Object { "l.$($_.Extent.StartLineNumber) $($_.Message)" }) -join ' | ')
if ($errs.Count) { Finir }
$affectations = $ast.FindAll({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] }, $true)
function Code($nom) {   # le texte de l'affectation « $nom = … » tel qu'il est dans island.ps1
  $a = $affectations | Where-Object { $_.Left.Extent.Text -eq $nom } | Select-Object -First 1
  if (-not $a) { throw "affectation introuvable : $nom" }
  return $a.Extent.Text
}
. ([scriptblock]::Create((Code '$Version')))
$publiee = [IO.File]::ReadAllText((Join-Path $racine 'version.txt')).Trim()
Verifier "version identique aux deux endroits ($Version)" ($Version -eq $publiee) "version.txt = $publiee"

# ---------- 2. C# ----------
foreach ($n in '$NoxUrl', '$DefaultAccent', '$ChargeColor', '$HideInFullscreen', '$SuivreEcran', '$ChromeAdresse', '$ChromeDecalage', '$UpdateRepo', '$CSharp') { . ([scriptblock]::Create((Code $n))) }
$essai = $ast.FindAll({ param($n) $n -is [Management.Automation.Language.TryStatementAst] }, $true) | Where-Object { $_.Body.Extent.Text -match 'TypeDefinition \$CSharp' } | Select-Object -First 1
try { . ([scriptblock]::Create($essai.Body.Extent.Text.Trim().TrimStart('{').TrimEnd('}'))); Verifier 'compilation du C#' $true }
catch { Verifier 'compilation du C#' $false ((@($Error | Select-Object -First 8 | ForEach-Object { $_.ToString() })) -join "`n"); Finir }

# ---------- 3. interface ----------
$FontDir = Join-Path $racine 'fonts'
foreach ($n in '$FontUri', '$TitleFont', '$ThinFont', '$BodyFont', '[xml]$xaml') { . ([scriptblock]::Create((Code $n))) }
$noms = @{}
foreach ($x in $xaml.SelectNodes('//*')) { $v = $x.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml'); if ($v) { $noms[$v] = $true } }
$cites = [regex]::Matches($CSharp, '(?:\bE<[^>]+>|\bVis|\bVisKey|\bClick|\bRowClick|\bGoPage|\bShowPage|\bSetArt)\("([A-Za-z0-9]+)"\s*[),]') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
$absents = @($cites | Where-Object { -not $noms[$_] })
Verifier "éléments cités par le code présents dans l'interface ($($cites.Count))" ($absents.Count -eq 0) ($absents -join ', ')
if ($absents.Count) { Finir }

# ---------- 4. faux Nox (données inventées) ----------
$port = 18477
$faux = {
  param($port, $recus)
  $l = New-Object Net.HttpListener; $l.Prefixes.Add("http://localhost:$port/"); $l.Start()
  $h = [DateTime]::Now
  $rep = @{
    '/api/pouls' = '{"f":"1","occupe":false,"p":"a1"}'
    '/api/presse-papier' = '{"texte":"Texte du téléphone"}'
    '/api/widget' = '{"meteo":{"temp":12,"libelle":"Nuageux","min":8,"max":14},"agenda_liste":["Demain 09:00 · Exemple"],"attend":{"nombre":2,"premier":"Répondre à un exemple","autres":["Autre"]}}'
    '/api/etat' = '{"lumieres":{"allumees":1,"total":3,"pieces":[{"groupe":"1","nom":"Salon","allumee":true,"luminosite":60},{"groupe":"2","nom":"Chambre","allumee":false,"luminosite":0}]}}'
    '/api/carnet/semaine' = '{"jours":[{"date":"' + $h.ToString('yyyy-MM-dd') + '","evenements":[{"titre":"Exemple","debut":"23:50","fin":"23:55","journee":false,"lieu":"","lien":""}]}]}'
    '/api/conversation' = '{"occupe":false,"messages":[{"id":"1","role":"nox","texte":"Ceci est un message de test.","heure":"' + $h.ToString('s') + '"}]}'
  }
  while ($true) {
    $c = $l.GetContext()
    $chemin = $c.Request.Url.AbsolutePath
    if ($c.Request.HttpMethod -eq 'POST') { $recus.Enqueue($chemin); $t = '{"ok":true}' } else { $t = $rep[$chemin] }
    # 5.1 : faux site de paroles (phrases inventées)
    $q = [Uri]::UnescapeDataString($c.Request.Url.Query)
    $lrc = '[00:20.00]Première phrase inventée\n[01:00.00]Phrase en cours, inventée pour l''essai\n[02:00.00]Phrase suivante, inventée aussi\n[03:00.00]'
    if ($chemin -eq '/api/get' -and $q -like '*track_name=Chanson d''essai&artist_name=Artiste inventé&duration=200*') { $t = '{"duration":200.0,"syncedLyrics":"' + $lrc + '"}' }
    if ($chemin -eq '/api/search') { $t = '[]'; if ($q -like '*track_name=Autre titre&artist_name=Premier') { $t = '[{"duration":150.0,"syncedLyrics":"[00:01.00]Mauvaise version\n[00:02.00]Non"},{"duration":201.4,"syncedLyrics":"' + $lrc + '"}]' } }
    if (-not $t) { $c.Response.StatusCode = 404; $t = '{}' }
    $b = [Text.Encoding]::UTF8.GetBytes($t); $c.Response.ContentType = 'application/json; charset=utf-8'
    $c.Response.OutputStream.Write($b, 0, $b.Length); $c.Response.Close()
  }
}
$Here = Join-Path $env:TEMP 'pilule-test'; New-Item -ItemType Directory -Force -Path $Here, $Sortie | Out-Null
$LogPath = Join-Path $Here 'island.log'; $SkipPath = Join-Path $Here 'skip.txt'
Set-Content -Path $LogPath -Value 'test' -Encoding UTF8
. ([scriptblock]::Create((Code '$sync')))
$sync.parolesUrl = "http://localhost:$port"
. ([scriptblock]::Create((Code '$noxScript')))
$demarrer = $ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Start-Worker' }, $true) | Select-Object -First 1
. ([scriptblock]::Create($demarrer.Extent.Text))
$recus = [Collections.Concurrent.ConcurrentQueue[string]]::new()
$null = Start-Worker $faux @($port, $recus)
Start-Sleep -Milliseconds 800
$null = Start-Worker $noxScript @($sync, "http://localhost:$port")

# ---------- 5. la vraie fenêtre ----------
$script:cadre = $null; $script:reveil = $null
function Attendre([int]$ms) {
  $script:cadre = New-Object Windows.Threading.DispatcherFrame
  $script:reveil = New-Object Windows.Threading.DispatcherTimer
  $script:reveil.Interval = [TimeSpan]::FromMilliseconds($ms)
  $script:reveil.Add_Tick({ $script:reveil.Stop(); $script:cadre.Continue = $false })
  $script:reveil.Start()
  [Windows.Threading.Dispatcher]::PushFrame($script:cadre)
}
$prive = [Reflection.BindingFlags]'NonPublic,Public,Instance'
function Appeler($methode, $arguments) { $null = [Island.App].GetMethod($methode, $prive).Invoke($app, [object[]]$arguments) }
function Champ($nom) { return [Island.App].GetField($nom, $prive).GetValue($app) }
function Capturer($nom) {
  $r = $win.Content; $w = [int]$win.Width; $h = [int]$win.Height
  $v = New-Object Windows.Media.DrawingVisual; $dc = $v.RenderOpen(); $rect = New-Object Windows.Rect 0, 0, $w, $h
  $dc.DrawRectangle((New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromRgb(0x6A, 0x70, 0x78))), $null, $rect)
  $dc.DrawRectangle((New-Object Windows.Media.VisualBrush $r -Property @{ Stretch = 'None'; AlignmentX = 'Left'; AlignmentY = 'Top'; ViewboxUnits = 'Absolute'; Viewbox = $rect }), $null, $rect)
  $dc.Close()
  $b = New-Object Windows.Media.Imaging.RenderTargetBitmap ($w * 2), ($h * 2), 192, 192, ([Windows.Media.PixelFormats]::Pbgra32)
  $b.Render($v)
  $e = New-Object Windows.Media.Imaging.PngBitmapEncoder; $e.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($b))
  $f = [IO.File]::Create((Join-Path $Sortie "$nom.png")); $e.Save($f); $f.Close()
}
try {
  $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
  . ([scriptblock]::Create((Code '$cfg')))
  $app = New-Object Island.App($win, $sync, $cfg)
  $win.Show()
  Verifier "construction de l'interface" $true
} catch { Verifier "construction de l'interface" $false $_.Exception.ToString(); Finir }

Attendre 9000
Verifier 'Nox joignable (faux serveur)' ([bool]$sync.nox.ok) ([string]$sync.nox.error)
Verifier 'météo et agenda lus' ($sync.nox.widget -and $sync.nox.widget.meteo.temp -eq '12' -and @($sync.nox.widget.agenda).Count -eq 1)
Verifier 'texte du téléphone dans le presse-papiers du PC' ([Windows.Clipboard]::GetText() -eq 'Texte du téléphone') ([Windows.Clipboard]::GetText())
Capturer '01-reduite'
Appeler 'SetExpanded' @($true)
foreach ($p in 'PgNow', 'PgAgenda', 'PgMusic', 'PgNox', 'PgHouse', 'PgNotifs') { Appeler 'ShowPage' @($p, 0); Attendre 1300; Capturer ('02-' + $p.Substring(2).ToLower()) }
Appeler 'ShowPage' @('PgNow', 0)
Appeler 'NoxCmd' @('send:bonjour')
Attendre 2500
$r = $null; $chemins = @(); while ($recus.TryDequeue([ref]$r)) { $chemins += $r }
Verifier 'un message part bien vers Nox' ($chemins -contains '/api/conversation') ($chemins -join ', ')
Verifier "« Ce qui t'attend » en vedette" ($win.FindName('WKicker').Text -eq "Ce qui t'attend") $win.FindName('WKicker').Text
# fichier introuvable : Nox reste joignable et la pilule le dit
$avant = [int]$sync.noxEchec
Appeler 'NoxCmd' @('file:C:\introuvable-test.pdf')
Attendre 2500
Verifier 'fichier introuvable : signalé, Nox reste joignable' ([int]$sync.noxEchec -eq $avant + 1 -and $sync.nox.ok) ([string]$sync.noxEchecTexte)
# Nox injoignable : rien n'est mis de côté pour plus tard
$sync.nox = @{ ok = $false; state = 'down'; error = 'injoignable' }
$parti = [Island.App].GetMethod('NoxCmd', $prive).Invoke($app, [object[]]@('send:ne doit pas partir'))
Verifier 'Nox injoignable : rien ne part' ($parti -eq $false -and $sync.noxcmds.Count -eq 0)
Attendre 1500
Appeler 'SetExpanded' @($false)
$sync.nox = @{ ok = $true; state = 'online' }

# 5.0 : musique (pochette inventée) : le second galet se détache, l'ensemble reste centré et tient dans la fenêtre
$dv = New-Object Windows.Media.DrawingVisual; $dc = $dv.RenderOpen(); $rect = New-Object Windows.Rect 0, 0, 64, 64
$dc.DrawRectangle((New-Object Windows.Media.LinearGradientBrush ([Windows.Media.Color]::FromRgb(0xE3, 0x5D, 0x8C)), ([Windows.Media.Color]::FromRgb(0x3B, 0x4C, 0xC0)), 60), $null, $rect); $dc.Close()
$art = New-Object Windows.Media.Imaging.RenderTargetBitmap 64, 64, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32); $art.Render($dv); $art.Freeze()
$sync.playing = $true
$sync.timeline = @{ pos = 60.0; end = 200.0; at = [DateTime]::Now }
$sync.media = @{ key = 'essai'; title = 'Un titre de chanson assez long'; artist = 'Artiste inventé'; app = 'Spotify'; art = $art; color = [Island.Fx]::Dominant($art, [Windows.Media.Colors]::White) }
Attendre 900; Capturer '03-titre-suivant'
Attendre 6000; Capturer '04-musique'
$g2 = $win.FindName('Galet2'); $gauche = $win.FindName('Shape').Data.Bounds.Left; $droite = [Windows.Controls.Canvas]::GetLeft($g2) + $g2.Width
Verifier 'second galet visible et ensemble centré' ($g2.Visibility -eq 'Visible' -and [Math]::Abs($gauche + $droite - 600) -lt 2 -and $gauche -gt 8) "$gauche à $droite"
Appeler 'ShowToast' @([string][char]0xE767, '', '40', [Windows.Media.Colors]::White, 0.4, 2500); Appeler 'Refresh' @(); Attendre 1200; Capturer '05-volume'
Attendre 1500
Appeler 'SetExpanded' @($true); Attendre 1300; Capturer '06-musique-maintenant'
Appeler 'ShowPage' @('PgMusic', 0); Attendre 1300; Capturer '07-musique-page'
Verifier 'chanson sans paroles : la pilule reste comme avant' ($win.FindName('EPar').Visibility -eq 'Collapsed' -and $win.FindName('CTitleBox').Visibility -eq 'Visible')
Appeler 'SetExpanded' @($false)
# 5.1 : paroles (inventées) : phrase en cours et suivante, dans le galet puis dans la page Musique
function Chanson($cle, $titre, $artiste, $pos) {
  $sync.timeline = @{ pos = [double]$pos; end = 200.0; at = [DateTime]::Now }
  $sync.media = @{ key = $cle; title = $titre; artist = $artiste; app = 'Spotify'; art = $art; color = [Island.Fx]::Dominant($art, [Windows.Media.Colors]::White) }
}
function Lignes($p) { return $win.FindName($p + '1').Text + ' / ' + $win.FindName($p + '2').Text }
$attendu = "Phrase en cours, inventée pour l'essai / Phrase suivante, inventée aussi"
Chanson 'essai2' "Chanson d'essai" 'Artiste inventé' 61
Attendre 6000; Capturer '10-paroles'
Verifier 'paroles dans le galet' ($win.FindName('CParBox').Visibility -eq 'Visible' -and (Lignes 'CPar') -eq $attendu) (Lignes 'CPar')
$gauche = $win.FindName('Shape').Data.Bounds.Left; $droite = [Windows.Controls.Canvas]::GetLeft($g2) + $g2.Width
Verifier 'paroles : ensemble centré et dans la fenêtre' ([Math]::Abs($gauche + $droite - 600) -lt 2 -and $gauche -gt 8) "$gauche à $droite"
Appeler 'SetExpanded' @($true); Appeler 'ShowPage' @('PgMusic', 0); Attendre 1500; Capturer '11-paroles-page'
Verifier 'paroles dans la page Musique' ($win.FindName('EPar').Visibility -eq 'Visible' -and (Lignes 'EPar') -eq $attendu) (Lignes 'EPar')
Chanson 'essai3' 'Autre titre - Remastered 2011' 'Premier, Second' 1
Attendre 4000
Verifier 'paroles : second essai, et titre pendant l''introduction' ((Lignes 'EPar') -eq 'Autre titre - Remastered 2011 · Premier, Second / Première phrase inventée') (Lignes 'EPar')
Appeler 'SetExpanded' @($false); $sync.playing = $false; Attendre 900
Appeler 'ShowPeek' @($null, [string][char]0xE787, '#FFFFFF', '#33FFFFFF', 'Agenda', 'Exemple de rendez-vous', 'dans 15 min', 3000, $false); Appeler 'Refresh' @(); Attendre 1100; Capturer '08-agenda'
Appeler 'ShowPeek' @($null, '', '#FFFFFF', 'nox', 'Nox · feu vert', 'Envoyer ce message d''exemple ?', $null, 3000, $true); Appeler 'Refresh' @(); Attendre 1100; Capturer '09-accord'

# ---------- 6. journal ----------
$journal = Get-Content $LogPath -Encoding UTF8
Write-Host "`n--- journal ---"; $journal | ForEach-Object { Write-Host $_ }; Write-Host "---------------`n"
$graves = @($journal | Where-Object { $_ -match 'erreur : |introuvable : |NullReference|référence d.objet|object reference|maintenant : |cycle : ' })
Verifier "aucune erreur d'affichage dans le journal" ($graves.Count -eq 0) ($graves -join ' | ')
$sync.stop = $true
Finir
