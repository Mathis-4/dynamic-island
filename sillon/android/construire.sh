#!/usr/bin/env bash
# Fabrique sillon.apk (tablette, télé et téléphone) avec les outils Android d'Ubuntu :
#   sudo apt-get install aapt apksigner zipalign libandroid-23-java dalvik-exchange default-jdk-headless
# Usage : construire.sh <sortie.apk> [clé.p12 fichier-mot-de-passe]. Sans clé, une clé d'essai jetable est faite.
# Pour les essais : VERSION_ESSAI et SOURCE_ESSAI remplacent la version et l'adresse des mises à jour.
set -euo pipefail
ici="$(cd "$(dirname "$0")" && pwd)"; sortie="$(realpath -m "$1")"; t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
plate=/usr/lib/android-sdk/platforms/android-23/android.jar
v="${VERSION_ESSAI:-$(tr -d '\r\n ' < "$ici/../version.txt")}"; source="${SOURCE_ESSAI:-https://raw.githubusercontent.com/Mathis-4/dynamic-island/appli-android/}"; IFS=. read -r a b c <<< "$v"; code=$((a * 10000 + b * 100 + c))
mkdir -p "$t/assets/appli/polices" "$t/res" "$t/gen" "$t/classes"
cp "$ici"/../appli/*.{html,css,js,svg} "$ici"/page/* "$t/assets/appli/"; cp "$ici"/../../fonts/{MonaSans.woff2,AlbertSans-Regular.ttf,AlbertSans-SemiBold.ttf,AlbertSansFin-Light.ttf,AlbertSansTitre-Medium.ttf,OFL-AlbertSans.txt,OFL-MonaSans.txt} "$t/assets/appli/polices/"
# Pour les essais seulement : PAGE_ESSAI est chargé avant la page (faux compte, fausses réponses de Spotify).
if [ -n "${PAGE_ESSAI:-}" ]; then cp "$PAGE_ESSAI" "$t/assets/appli/essai.js"; for p in index voiture; do sed -i 's|<script type="module"|<script src="essai.js"></script>&|' "$t/assets/appli/$p.html"; grep -q essai.js "$t/assets/appli/$p.html"; done; fi
cp -r "$ici/res/." "$t/res/"; echo "<resources><string name=\"version\">$v</string><string name=\"source\">$source</string></resources>" > "$t/res/values/version.xml"
aapt2 compile --dir "$t/res" -o "$t/res.zip"
aapt2 link -o "$t/base.apk" -I "$plate" --manifest "$ici/AndroidManifest.xml" --version-name "$v" --version-code "$code" -A "$t/assets" --java "$t/gen" "$t/res.zip"
mkdir -p "$t/bouchons"; javac -nowarn -source 8 -target 8 -d "$t/bouchons" -bootclasspath "$plate" "$ici/bouchons/android/webkit/RenderProcessGoneDetail.java" 2>/dev/null
javac -nowarn -source 8 -target 8 -encoding UTF-8 -bootclasspath "$plate" -classpath "$t/bouchons" -d "$t/classes" $(find "$ici/src" "$t/gen" -name '*.java') 2>&1 | grep -v "^Picked up\|warning" || true
test -f "$t/classes/app/sillon/Principale.class"
(cd "$t" && dalvik-exchange --dex --min-sdk-version=26 --output=classes.dex classes >/dev/null && zip -q base.apk classes.dex)
zipalign -f 4 "$t/base.apk" "$t/aligne.apk"
if [ $# -ge 3 ]; then cle="$2"; mdp="file:$3"; else cle="$t/essai.p12"; mdp=pass:essaiessai; keytool -genkeypair -keystore "$cle" -storetype PKCS12 -storepass essaiessai -alias sillon -keyalg RSA -keysize 2048 -validity 30 -dname CN=Essai >/dev/null 2>&1; fi
mkdir -p "$(dirname "$sortie")"; apksigner sign --ks "$cle" --ks-key-alias sillon --ks-pass "$mdp" --v1-signing-enabled true --v2-signing-enabled true --out "$sortie" "$t/aligne.apk"
rm -f "$sortie.idsig"; apksigner verify --min-sdk-version 26 "$sortie"; echo "sillon.apk $v ($code) : $(stat -c %s "$sortie") octets"
