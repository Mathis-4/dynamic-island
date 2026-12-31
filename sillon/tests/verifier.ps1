# Contrôle de Sillon sous Windows PowerShell 5.1, avec un faux Soloist (compilé ici). Données inventées.
param([string]$Sortie = (Join-Path $env:TEMP 'sillon-captures'))
$ErrorActionPreference = 'Stop'
$rac = Split-Path (Split-Path $PSScriptRoot); $base = Join-Path $env:TEMP 'sillon-essai'; $port = 47999; $u = "http://127.0.0.1:$port"
New-Item -ItemType Directory -Force $Sortie | Out-Null
if (Test-Path $base) { Remove-Item $base -Recurse -Force }
$n = 0; function Ok($c, $t) { if (-not $c) { throw "ÉCHEC : $t" }; $script:n++; Write-Host "ok $script:n $t" }
foreach ($f in 'sillon.ps1', 'installer.ps1', 'android\ouvrir-sur-tele.ps1') { $e = $null; [void][Management.Automation.Language.Parser]::ParseFile("$rac\sillon\$f", [ref]$null, [ref]$e); Ok (-not $e) "$f : syntaxe $e"; $o = [IO.File]::ReadAllBytes("$rac\sillon\$f"); Ok ($o[0] -eq 0xEF -and $o[1] -eq 0xBB) "$f : accents (BOM)" }
$v = (Get-Content "$rac\sillon\version.txt" -Raw).Trim()
Ok (Select-String -Path "$rac\sillon\sillon.ps1" -SimpleMatch -Pattern "`$Version = '$v'" -Quiet) "version $v identique aux deux endroits"
$l = Get-Content "$rac\sillon\fichiers.txt" | Where-Object { $_ }; foreach ($f in $l) { if (-not (Test-Path "$rac\$f")) { throw "fichier manquant : $f" } }
foreach ($f in Get-ChildItem "$rac\sillon\appli") { if ("sillon/appli/$($f.Name)" -notin $l) { throw "oublié dans fichiers.txt : $($f.Name)" } }; Ok $true 'liste des fichiers complète'

function Lancer { Start-Process powershell.exe ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Port {1} -Base "{2}" -SansFenetre -SansMaj' -f "$rac\sillon\sillon.ps1", $port, $base) -PassThru -WindowStyle Hidden -RedirectStandardError "$env:TEMP\sillon-err.txt" }
function Local($o, $h = @{ 'X-Sillon' = '1' }) { $a = @{ Uri = "$u/local$o"; Headers = $h; UseBasicParsing = $true; TimeoutSec = 5 }; if ($o) { $a.Method = 'POST' }; Invoke-RestMethod @a }
function Attendre($f, $t, $s = 40) { for ($i = 0; $i -lt $s * 4; $i++) { try { if (& $f) { Ok $true $t; return } } catch { }; Start-Sleep -Milliseconds 250 }; Get-Content "$env:TEMP\sillon-err.txt", "$base\sillon.log" -ErrorAction SilentlyContinue; throw "attendu : $t" }
function Code($chemin, $h = @{}) { try { [int](Invoke-WebRequest -UseBasicParsing "$u$chemin" -Headers $h -TimeoutSec 5).StatusCode } catch { [int]$_.Exception.Response.StatusCode } }
function Brut($t) { $c = New-Object Net.Sockets.TcpClient('127.0.0.1', $port); $s = $c.GetStream(); $b = [Text.Encoding]::ASCII.GetBytes($t); $s.Write($b, 0, $b.Length); $r = (New-Object IO.StreamReader($s)).ReadLine(); $c.Close(); $r }
$p = Lancer
try {
  Attendre { (Local '').etat -eq 'absent' } 'le programme démarre, lecteur absent'
  $r = Invoke-WebRequest -UseBasicParsing "$u/"; Ok ($r.Content -match 'appli.js' -and $r.Headers['Content-Security-Policy'] -match "default-src 'none'") 'page servie avec ses protections'
  Ok ((Code '/appli.js') -eq 200 -and (Code '/polices/AlbertSans-Regular.ttf') -eq 200 -and (Code '/polices/MonaSans.woff2') -eq 200 -and (Code '/retour?code=x') -eq 200) 'script, police, retour de connexion'
  Ok ((Code '/../sillon.ps1') -eq 404 -and (Code '/polices/..%5Csillon.ps1') -eq 404) 'aucun autre fichier accessible'
  Ok ((Brut "GET /..\sillon.ps1 HTTP/1.1`r`nHost: 127.0.0.1:$port`r`n`r`n") -match '404') 'chemin détourné refusé'
  Ok ((Brut "GET / HTTP/1.1`r`nHost: site.example:$port`r`n`r`n") -match '403') 'autre nom de site refusé'
  Ok ((Code '/local') -eq 403 -and (Code '/local' @{ 'X-Sillon' = '1'; Origin = 'https://site.example' }) -eq 403) 'ordres réservés à la page de Sillon'

  $q = [Net.HttpWebRequest]::Create("$u/local/niveau"); $q.Headers['X-Sillon'] = '1'; $q.Timeout = 5000; $rep = $q.GetResponse(); $fl = $rep.GetResponseStream(); $fl.ReadTimeout = 3000; $lus = 0; while ($lus -lt 20) { if ($fl.ReadByte() -lt 0) { break }; $lus++ }; $q.Abort()
  Ok ($lus -eq 20 -and (Code '/local/niveau') -eq 403) 'niveau sonore envoyé en continu, à la page seulement'
  # Lecteur réduit : la vraie fenêtre, d'abord par le serveur, puis dessinée ici pour la capture.
  $m = '/local/mini?titre=Papier%20calque%20%C3%A9t%C3%A9&artistes=Ana%20Sol%2C%20Le%20Quai&duree=200000&pos=90000&joue=1&aime=1&nuit=1b2030&a=6f7fc4&b=7a5fa8&clair=dfe4ff'
  $q = [Net.HttpWebRequest]::Create("$u$m"); $q.Headers['X-Sillon'] = '1'; $q.Timeout = 15000; $rep = $q.GetResponse(); $fl = $rep.GetResponseStream(); $fl.ReadTimeout = 9000; $o1 = $fl.ReadByte(); $o2 = $fl.ReadByte()
  $w = New-Object Net.WebClient; $w.Headers['X-Sillon'] = '1'; $r2 = $w.UploadString("$u$m", ''); $q.Abort()
  Ok ($o1 -eq 10 -and $o2 -eq 10 -and $r2 -eq '{}' -and (Code '/local/mini') -eq 403) 'lecteur réduit ouvert, à la demande de la page seulement'
  Add-Type -Path "$rac\sillon\mini.cs" -ReferencedAssemblies WindowsBase, PresentationCore, PresentationFramework, System.Xaml
  [SillonMini]::Polices = "$rac\fonts"; [SillonMini]::Memoire = "$base\mini.txt"
  $d = [Delegate]::CreateDelegate([Action[IO.Stream, string]], [SillonMini].GetMethod('Servir')); $mem = New-Object IO.MemoryStream; $a = $d.BeginInvoke($mem, $m.Split('?')[1], $null, $null); Start-Sleep 3
  Ok ([SillonMini]::Capturer("$Sortie\lecteur-reduit.png")) 'lecteur réduit visible, toujours au-dessus'
  Ok ([SillonMini]::CapturerMenu("$Sortie\lecteur-reduit-menu.png")) 'clic droit du lecteur réduit'
  # Faux Soloist : écrit ws.port, ou sort avec le code demandé dans code.txt ; setup-api-key réussit.
  New-Item -ItemType Directory -Force "$base\soloist" | Out-Null
  Add-Type -OutputAssembly "$base\soloist\soloist.exe" -OutputType ConsoleApplication -TypeDefinition 'using System; using System.IO; using System.Threading; public static class P { public static int Main(string[] a) { if (a[0] == "setup-api-key") return 0; string d = a[Array.IndexOf(a, "--data-dir") + 1]; File.WriteAllLines(Path.Combine(d, "args.txt"), a); string c = Path.Combine(d, "code.txt"); if (File.Exists(c)) return int.Parse(File.ReadAllText(c)); File.WriteAllText(Path.Combine(d, "ws.port"), "50123"); Thread.Sleep(600000); return 0; } }'
  Attendre { (Local '').etat -eq 'cle' } 'lecteur présent, clé demandée'
  [void](Local '/cle'); Attendre { $x = Local ''; $x.etat -eq 'marche' -and $x.ws -eq 50123 } 'clé saisie, lecteur en marche'
  $a = Get-Content "$base\soloist-donnees\args.txt"; Ok ($a -contains 'Sillon' -and $a -contains '127.0.0.1:0' -and $a -contains "$base\soloist-donnees") 'lecteur lancé sur ce PC seulement'
  Set-Content "$base\soloist-donnees\code.txt" '10' -NoNewline; Get-Process soloist | Stop-Process -Force; Attendre { (Local '').etat -eq 'expire' } 'version expirée reconnue'
  Remove-Item "$base\soloist-donnees\code.txt"; [void](Local '/cle'); Attendre { (Local '').etat -eq 'marche' } 'relance'
  # Installation par-dessus un Sillon ouvert : programme coupé net, lecteur resté seul. Il ne doit pas garder l'adresse.
  Stop-Process -Id $p.Id -Force; $p.WaitForExit(); $seul = Get-Process soloist; Ok $seul 'programme coupé net, lecteur encore là'
  $p = Lancer; Attendre { (Local '').etat -eq 'marche' } 'Sillon redémarre quand même'; Ok $seul.HasExited 'l''ancien lecteur est arrêté'

  $edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
  # Edge met parfois plus de 6 s à se fermer après la page : sans signe de vie, Sillon s'arrête, comme prévu, et la suite échoue.
  $garde = Start-Job { param($u) while ($true) { try { [void](Invoke-RestMethod "$u/local" -Headers @{ 'X-Sillon' = '1' } -UseBasicParsing -TimeoutSec 5) } catch { }; Start-Sleep 1 } } -ArgumentList $u
  if (Test-Path $edge) { $im = Join-Path $Sortie 'sillon-connexion.png'; Start-Process $edge '--headless=new', '--disable-gpu', '--no-first-run', "--user-data-dir=$env:TEMP\sillon-edge", '--window-size=1440,900', '--virtual-time-budget=4000', "--screenshot=$im", "$u/" -Wait; Ok (Test-Path $im) 'la page s''ouvre dans Edge' }
  Stop-Job $garde; Remove-Job $garde -Force
  [void](Local '/attends'); [void](Local '/fin'); Start-Sleep 9; Ok (-not $p.HasExited) 'il patiente pendant la page de Spotify'
  [void](Local ''); [void](Local '/fin'); Start-Sleep 3; [void](Local ''); Start-Sleep 7; Ok (-not $p.HasExited) 'un rechargement ne l''arrête pas'
  [void](Local '/fin'); Ok $p.WaitForExit(20000) 'fenêtre fermée, programme arrêté'
  Ok (-not (Get-Process soloist -ErrorAction SilentlyContinue)) 'et le lecteur aussi'
} finally { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }; Get-Process soloist -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$base*" } | Stop-Process -Force; Get-Content "$base\sillon.log" -ErrorAction SilentlyContinue }

# Le vrai Soloist : options toujours acceptées ? (avertissement seulement, il dépend du site de Spotify)
try {
  $z = "$env:TEMP\soloist-vrai.zip"; $ProgressPreference = 'SilentlyContinue'; Invoke-WebRequest -UseBasicParsing -TimeoutSec 120 'https://soloist-builds.spotifycdn.com/soloist_release_windows_x86_64.zip' -OutFile $z
  Expand-Archive $z "$env:TEMP\soloist-vrai" -Force; $x = Get-ChildItem "$env:TEMP\soloist-vrai" -Recurse -Filter soloist.exe | Select-Object -First 1
  $ErrorActionPreference = 'Continue'
  Write-Host "Soloist : $($x.FullName.Replace($env:TEMP, ''))  signature $((Get-AuthenticodeSignature $x.FullName).Status)"; & $x.FullName --version 2>&1 | ForEach-Object { "$_" }
  $aide = (& $x.FullName --help 2>&1 | Out-String); foreach ($o in '--device-name', '--ws', '--initial-volume', '--cache-size', '--data-dir', '--cache-dir', 'setup-api-key') { if ($aide -notmatch [regex]::Escape($o)) { Write-Host "::warning::Soloist n'annonce plus l'option $o" } else { Write-Host "option $o : ok" } }
} catch { Write-Host "::warning::Vrai Soloist non essayé : $_" }
exit 0
