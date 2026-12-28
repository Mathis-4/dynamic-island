#!/usr/bin/env bash
# Fabrique la fausse appli de musique des essais. Usage : construire.sh <sortie.apk> <clé.p12> <fichier-mot-de-passe>
set -euo pipefail
ici="$(cd "$(dirname "$0")" && pwd)"; t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT; plate=/usr/lib/android-sdk/platforms/android-23/android.jar; mkdir "$t/classes"
aapt2 link -o "$t/a.apk" -I "$plate" --manifest "$ici/AndroidManifest.xml"
javac -nowarn -source 8 -target 8 -encoding UTF-8 -bootclasspath "$plate" -d "$t/classes" $(find "$ici/src" -name '*.java') 2>/dev/null
(cd "$t" && dalvik-exchange --dex --min-sdk-version=26 --output=classes.dex classes >/dev/null && zip -q a.apk classes.dex)
zipalign -f 4 "$t/a.apk" "$t/b.apk"; apksigner sign --ks "$2" --ks-pass "file:$3" --out "$1" "$t/b.apk"; rm -f "$1.idsig"
