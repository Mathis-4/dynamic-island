#!/usr/bin/env bash
# Installe l'appli sur un appareil simulé, l'ouvre, et vérifie que la page tourne et attend le PC. Usage : android.sh <apk> <captures> <nom>
set -euo pipefail
apk="$1"; dossier="$2"; nom="$3"; mkdir -p "$dossier"; dire() { echo "ok $*"; }
photo() { adb exec-out screencap -p > "$dossier/android-$nom-$1.png"; }
fin() { adb logcat -d > "$dossier/android-$nom-journal.txt" || true; }; trap fin EXIT
adb install -r "$apk"; adb logcat -c; adb shell am start -W -n app.sillon/.Principale
adb forward tcp:47822 tcp:47822
essai() { curl -s -o /dev/null -w '%{http_code}' -m 5 -H "Origin: $1" "http://127.0.0.1:47822/sillon/defi?code=xxxx" || true; }
# La porte ne s'ouvre que si la page a démarré, fait son calcul et appelé l'appli.
for i in $(seq 40); do [ "$(essai https://ailleurs.example)" = 403 ] && break; sleep 2; done
photo 1-ouverture
[ "$(essai https://ailleurs.example)" = 403 ] || { echo "La page n'attend pas le PC"; exit 1; }; dire "la page tourne et attend le PC"
sleep 4; photo 2-relier
adb shell pidof app.sillon > /dev/null; dire "l'appli est toujours ouverte"
adb shell input keyevent KEYCODE_HOME; sleep 2; adb shell am start -W -n app.sillon/.Principale; sleep 3; photo 3-retour; [ "$(essai https://ailleurs.example)" = 403 ]; dire "quitter puis revenir"
if adb logcat -d | grep -E "FATAL EXCEPTION|Uncaught (\(in promise\) )?[A-Z]|SyntaxError"; then echo "Erreur dans le journal"; exit 1; fi; dire "aucune erreur dans le journal"
