# Autorise Sillon, sur le Fire TV, à passer devant quand la musique commence. À lancer une fois depuis le PC, sur le même réseau.
# Deux autorisations et rien d'autre, données par l'outil officiel d'Android (adb), sans rien installer sur le PC.
$ancien = $ErrorActionPreference; $ErrorActionPreference = 'Stop'
function Adb { & $script:outil -P 5047 @args 2>&1 | ForEach-Object { "$_" } }
$dossier = Join-Path $env:TEMP 'sillon-adb'; $script:outil = Join-Path $dossier 'platform-tools\adb.exe'
try {
  Write-Host 'Sur la télé : Paramètres, Ma Fire TV, Options pour les développeurs, « Débogage ADB » activé.'
  $ip = (Read-Host 'Adresse IP de la télé (Paramètres, Ma Fire TV, À propos, Réseau)').Trim()
  if ($ip -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { throw "« $ip » n'est pas une adresse IP." }
  if (-not (Test-Path $script:outil)) {
    Write-Host 'Téléchargement de l''outil d''Android (Google)...'
    New-Item -ItemType Directory -Force $dossier | Out-Null; $zip = Join-Path $dossier 'outil.zip'
    $ProgressPreference = 'SilentlyContinue'; Invoke-WebRequest -UseBasicParsing 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip' -OutFile $zip; Expand-Archive -Force $zip $dossier
  }
  $ErrorActionPreference = 'Continue'; $tele = "${ip}:5555"
  Adb connect $tele | Out-Null; Write-Host 'Accepte le message sur la télé (« Autoriser le débogage »).'
  $pret = $false; foreach ($i in 1..45) { if ("$(Adb -s $tele get-state)".Trim() -eq 'device') { $pret = $true; break }; Start-Sleep 2; if ($i % 5 -eq 0) { Adb connect $tele | Out-Null } }
  if (-not $pret) { throw 'La télé n''a pas répondu. Vérifie l''adresse et le débogage ADB, puis relance.' }
  if ("$(Adb -s $tele shell pm path app.sillon)" -notmatch 'package:') { throw 'Sillon n''est pas installé sur cet appareil.' }
  Adb -s $tele shell cmd appops set app.sillon SYSTEM_ALERT_WINDOW allow | Out-Null
  Adb -s $tele shell cmd notification allow_listener app.sillon/app.sillon.Guet | Out-Null
  $a = "$(Adb -s $tele shell cmd appops get app.sillon SYSTEM_ALERT_WINDOW)" -match 'allow'; $b = "$(Adb -s $tele shell settings get secure enabled_notification_listeners)" -match 'app\.sillon'
  Write-Host ('Passer devant : ' + $(if ($a) { 'autorisé' } else { 'REFUSÉ' })); Write-Host ('Savoir que la musique commence : ' + $(if ($b) { 'autorisé' } else { 'REFUSÉ' }))
  if ($a -and $b) { Write-Host 'C''est fait. Ouvre Sillon une fois sur la télé, puis tu peux couper le débogage ADB.' -ForegroundColor Green } else { Write-Host 'Copie ces lignes à Claude.' -ForegroundColor Yellow }
} catch { Write-Host $_.Exception.Message -ForegroundColor Red }
finally { $ErrorActionPreference = 'Continue'; if (Test-Path $script:outil) { Adb kill-server | Out-Null }; $ErrorActionPreference = $ancien }
