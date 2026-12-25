# Installation / réparation de Sillon, le lecteur Spotify perso. Usage : voir README.md
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$dep = 'Mathis-4/dynamic-island'
$sha = (Invoke-RestMethod -UseBasicParsing "https://api.github.com/repos/$dep/commits/main").sha
$b = "https://raw.githubusercontent.com/$dep/$sha/"
$base = Join-Path $env:LOCALAPPDATA 'Sillon'; $app = Join-Path $base 'app'; $tmp = Join-Path $base 'app.installation'
New-Item -ItemType Directory -Force $base | Out-Null
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*\Sillon\app\sillon\sillon.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force; Wait-Process -Id $_.ProcessId -Timeout 5 -ErrorAction SilentlyContinue }
# Son lecteur aussi (reconnu à son chemin exact) : resté seul, il garderait l'adresse de Sillon.
Get-Process soloist -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq "$base\soloist\soloist.exe" } | Stop-Process -Force -ErrorAction SilentlyContinue
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
foreach ($f in ([string](Invoke-RestMethod -UseBasicParsing ($b + 'sillon/fichiers.txt'))) -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }) {
  $d = Join-Path $tmp $f; New-Item -ItemType Directory -Force (Split-Path $d) | Out-Null
  Invoke-WebRequest -UseBasicParsing ($b + $f) -OutFile $d
}
# Seule l'appli est remplacée : le lecteur, sa clé et les réglages restent.
foreach ($x in $app, "$base\app.neuf", "$base\app.avant", "$base\essai.txt", "$base\refus.txt") { if (Test-Path $x) { Remove-Item $x -Recurse -Force } }
Rename-Item $tmp 'app'
$cible = Join-Path $env:WINDIR 'System32\conhost.exe'
$args2 = '--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $app 'sillon\sillon.ps1') + '"'
$sh = New-Object -ComObject WScript.Shell
foreach ($dossier in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) {
  $l = $sh.CreateShortcut((Join-Path $dossier 'Sillon.lnk')); $l.TargetPath = $cible; $l.Arguments = $args2; $l.WorkingDirectory = $base
  $l.IconLocation = (Join-Path $app 'sillon\appli\sillon.ico') + ',0'; $l.Save()
}
Start-Process $cible $args2
Write-Host ('Sillon ' + (Get-Content (Join-Path $app 'sillon\version.txt') -Raw).Trim() + ' est installé et ouvert. Raccourci « Sillon » sur le Bureau et dans le menu Démarrer.') -ForegroundColor Green
