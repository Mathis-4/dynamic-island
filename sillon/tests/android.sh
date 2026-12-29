#!/usr/bin/env bash
# Installe l'appli sur un appareil simulé, l'ouvre, et vérifie que la page tourne et attend le PC. Usage : android.sh <apk> <captures> <nom> <dossier de la version suivante> [apk avec faux compte]
set -euo pipefail
apk="$1"; dossier="$2"; nom="$3"; maj="$4"; mkdir -p "$dossier"; dire() { echo "ok $*"; }
# « -W » attend la réponse de l'appareil, qui se perd parfois juste après une réinstallation (blocage de 17 minutes le 29/12/2026) : on redemande alors sans attendre.
ouvrir() { timeout 40 adb shell am start -W -n app.sillon/.Principale || { echo "Ouverture sans réponse, redemandée"; adb shell am start -n app.sillon/.Principale; sleep 5; }; }
photo() { adb exec-out screencap -p > "$dossier/android-$nom-$1.png"; }
(cd "$maj" && exec python3 -m http.server 8099) > "$dossier/android-$nom-serveur.txt" 2>&1 & serveur=$!
fin() { kill $serveur || true; adb logcat -d > "$dossier/android-$nom-journal.txt" || true; }; trap fin EXIT
adb install -r "$apk"; adb logcat -c; ouvrir
adb forward tcp:27822 tcp:47822
essai() { curl -s -o /dev/null -w '%{http_code}' -m 5 -H "Origin: $1" "http://127.0.0.1:27822/sillon/defi?code=xxxx" || true; }
# La porte ne s'ouvre que si la page a démarré, fait son calcul et appelé l'appli.
for i in $(seq 40); do [ "$(essai https://ailleurs.example)" = 403 ] && break; sleep 2; done
photo 1-ouverture
[ "$(essai https://ailleurs.example)" = 403 ] || { echo "La page n'attend pas le PC"; exit 1; }; dire "la page tourne et attend le PC"
sleep 4; photo 2-relier
adb shell pidof app.sillon > /dev/null; dire "l'appli est toujours ouverte"
adb shell input keyevent KEYCODE_HOME; sleep 2; ouvrir; sleep 3; photo 3-retour; [ "$(essai https://ailleurs.example)" = 403 ]; dire "quitter puis revenir"
if adb logcat -d | grep -E "FATAL EXCEPTION|Uncaught (\(in promise\) )?[A-Z]|SyntaxError"; then echo "Erreur dans le journal"; exit 1; fi; dire "aucune erreur dans le journal"

# Une vraie mise à jour, avec les boutons que Mathis verra. L'autorisation d'installer est donnée d'avance : son écran change d'un appareil à l'autre.
version() { adb shell dumpsys package app.sillon | grep -m1 -o 'versionName=[0-9.]*' | cut -d= -f2; }
bouton() { adb shell uiautomator dump /sdcard/e.xml > /dev/null 2>&1 || return 1; adb exec-out cat /sdcard/e.xml > /tmp/e.xml; python3 - "$1" <<'P'
import re, sys
for n in re.findall(r'<node [^>]*>', open('/tmp/e.xml', encoding='utf-8').read()):
    t = re.search(r' text="([^"]*)"', n).group(1)
    if re.fullmatch(sys.argv[1], t.strip(), re.I):
        a, b, c, d = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n).groups()); print((a + c) // 2, (b + d) // 2); break
else: sys.exit(1)
P
}
appuyer() { local xy; for i in $(seq 20); do if xy="$(bouton "$1")"; then adb shell input tap $xy; return 0; fi; sleep 1; done; cp /tmp/e.xml "$dossier/android-$nom-ecran.txt" || true; photo bouton-absent; echo "Bouton absent : $1"; return 1; }
# Attend qu'un texte soit lisible à l'écran : la lecture échoue parfois tant que la page finit de s'afficher.
voir() { for i in $(seq 12); do bouton "$1" > /dev/null && return 0; sleep 1; done; cp /tmp/e.xml "$dossier/android-$nom-ecran.txt" || true; photo texte-absent; echo "Texte absent : $1"; return 1; }
# Les demandes : ouvertes depuis l'écran, puis la page des invités doit répondre alors qu'une autre appli est devant. Faux compte, fausses réponses de Spotify.
if [ "$nom" = tablette ]; then
  demo="$5"; adb install -r "$demo"; ouvrir; adb forward tcp:27823 tcp:47823; invite() { curl -s -m 14 -H "X-Sillon: 1" "$@" || true; }; sleep 6
  appuyer "got it" || true; appuyer "demandes"; appuyer "ouvrir les demandes"; sleep 3; if bouton "allow" > /dev/null; then appuyer "allow"; fi; sleep 2; bouton "fermer" > /dev/null; photo 8-demandes
  code="$(grep -o ':47823/[a-z0-9]\{4\}' /tmp/e.xml | head -1 | cut -d/ -f2)"; [ -n "$code" ] || { echo "Pas de code affiché"; exit 1; }; ici="http://127.0.0.1:27823/$code"
  invite "$ici/" | grep "Propose un titre" > /dev/null; dire "la page des invités est servie"
  adb shell input keyevent KEYCODE_HOME; sleep 20; adb shell dumpsys activity services app.sillon | grep "isForeground=true" > /dev/null
  r="$(invite -X POST -d "q=essai" "$ici/cherche")"; echo "$r"; echo "$r" | grep -q 'spotify:track:essai1'; r="$(invite -X POST -d "q=spotify:track:essai1&prenom=Invité" "$ici/demande")"; echo "$r"; echo "$r" | grep -q '"place":2'; dire "un invité cherche et propose pendant qu'une autre appli est devant"
  adb shell input keyevent KEYCODE_SLEEP; sleep 15; r="$(invite -X POST -d "" "$ici/suivi")"; echo "$r"; echo "$r" | grep -q '"place":2'; dire "et écran éteint"
  adb shell input keyevent KEYCODE_WAKEUP; sleep 1; adb shell wm dismiss-keyguard || true; ouvrir; sleep 3; photo 9-demande-recue; bouton "accepter" > /dev/null; dire "la demande attend sur la tablette"
  adb logcat -d | grep -o "SONDE.*" | tail -25 || true; python3 - "$dossier/android-$nom-9-demande-recue.png" <<'P'
import struct, sys, zlib
d = open(sys.argv[1], 'rb').read(); w, h, prof, typ = struct.unpack('>IIBB', d[16:26]); i, z = 8, b''
while i < len(d):
    n, t = struct.unpack('>I4s', d[i:i + 8]); z += d[i + 8:i + 8 + n] if t == b'IDAT' else b''; i += n + 12
o = 4 if typ == 6 else 3; r = zlib.decompress(z); pas = w * o; av = bytearray(pas); k = 0
for y in range(h):  # le fond, tout en bas à gauche, ne doit pas être noir
    f = r[k]; l = bytearray(r[k + 1:k + 1 + pas]); k += pas + 1
    for x in range(160 * o):
        a, b, c = (l[x - o] if x >= o else 0), av[x], (av[x - o] if x >= o else 0); e = a + b - c
        l[x] = (l[x] + (0, a, b, (a + b) // 2, min((a, b, c), key=lambda v: abs(e - v)))[f]) & 255
    av = l
    if y == h * 7 // 10: s = l[60 * o:60 * o + 3]; print('fond', list(s)); sys.exit(sum(s) < 12 and 'La lumière est noire')
P
  dire "la lumière est dessinée"
  if adb logcat -d | grep "Process: app.sillon"; then exit 1; fi
  adb shell pm clear app.sillon; adb install -r "$apk"
fi
# Le téléphone : l'écran voiture, debout, avec les playlists du faux compte.
if [ "$nom" = telephone ]; then
  adb install -r "$5"; ouvrir; sleep 8; appuyer "got it" || true; sleep 2; photo 8-voiture; voir "titres aimés"; dire "l'écran voiture montre les playlists"
  python3 -c 'import struct,sys; w,h=struct.unpack(">II",open(sys.argv[1],"rb").read()[16:24]); sys.exit(w>=h)' "$dossier/android-$nom-8-voiture.png"; dire "il est debout"
  appuyer "lumière auto"; sleep 1; voir "lumière douce"; dire "la lumière de l'écran se règle"
  # Ce que fait Spotify quand on appuie sur un bouton du volant : une annonce, sans toucher à Sillon.
  adb shell am broadcast -a com.spotify.music.metadatachanged --es id spotify:track:essai7 > /dev/null; sleep 5; photo 9-volant; adb logcat -d | grep -o "TITRE .*"; adb logcat -d | grep "TITRE Titre inventé 7" > /dev/null; dire "un titre changé au volant s'affiche"
  adb logcat -d | grep -E "Process: app.sillon|Uncaught (\(in promise\) )?[A-Z]" && exit 1; adb shell pm clear app.sillon; adb install -r "$apk"
fi
# La télé : la musique commence dans une autre appli, Sillon passe devant tout seul ; on le quitte pendant la musique, il ne revient pas.
if [ "$nom" = tele ]; then
  devant() { adb shell dumpsys activity activities | grep -m1 -E "mResumedActivity|topResumedActivity|ResumedActivity:" | grep -q "$1"; }; faux() { adb shell am start -W -n com.spotify.essai/.Lecteur "$@" > /dev/null; }
  adb install -r "$6"; adb shell input keyevent KEYCODE_HOME; faux; sleep 8; devant com.spotify.essai; faux --ez pause true; dire "sans autorisation, Sillon reste derrière"
  adb shell cmd appops set app.sillon SYSTEM_ALERT_WINDOW allow; adb shell cmd notification allow_listener app.sillon/app.sillon.Guet; adb shell settings get secure enabled_notification_listeners | grep -q app.sillon
  sleep 3; faux; for i in $(seq 15); do devant app.sillon && break; sleep 1; done; photo 3b-passe-devant; devant app.sillon; dire "la musique commence : Sillon passe devant"
  adb shell input keyevent KEYCODE_HOME; sleep 9; if devant app.sillon; then echo "Sillon revient alors qu'on l'a quitté"; exit 1; fi; dire "quitté pendant la musique, il ne revient pas"
  adb shell am force-stop com.spotify.essai
fi
avant="$(version)"; adb shell appops set app.sillon REQUEST_INSTALL_PACKAGES allow; adb shell am force-stop app.sillon; ouvrir; sleep 8; photo 4-nouvelle-version
[ "$nom" != tele ] && bouton "got it" > /dev/null && appuyer "got it" || true
# À la télé : laissée 30 s sans réponse, l'annonce s'efface ; elle doit revenir quand on quitte puis rouvre Sillon, sinon OK ne lance rien.
if [ "$nom" = tele ]; then sleep 32; photo 4b-rappel; adb shell input keyevent KEYCODE_HOME; sleep 2; ouvrir; sleep 7; photo 4c-revenue; adb shell input keyevent KEYCODE_DPAD_CENTER; else appuyer "mettre à jour"; fi
sleep 6; photo 5-accord; appuyer "update|install"
for i in $(seq 30); do [ "$(version)" = 99.0.0 ] && break; sleep 1; done; photo 6-apres
[ "$(version)" = 99.0.0 ] || { echo "Toujours en $(version)"; exit 1; }; dire "mise à jour de $avant vers $(version)"
ouvrir; sleep 6; [ "$(essai https://ailleurs.example)" = 403 ]; photo 7-rouverte; dire "la nouvelle version s'ouvre"
if adb logcat -d | grep "Process: app.sillon"; then exit 1; fi
