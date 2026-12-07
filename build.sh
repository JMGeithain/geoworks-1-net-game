#!/bin/sh
# Net (deutsch) und NET-Game (englisch) fuer das Ensemble-1.2-Profil bauen.
# Aufruf: SDK=/pfad/zu/pcgeos-1-sdk-v2 sh build.sh
#   -> out/NET.GEO (deutsch) und out/en/NETGAME.GEO (englisch)
set -eu
cd "$(dirname "$0")"
HERE=$(pwd)
SDK=${SDK:-"$HERE/../pcgeos-1-sdk-v2"}
if [ ! -f "$SDK/sdk.pl" ]; then
    echo "SDK nicht gefunden: $SDK" >&2
    echo "SDK auf das pcgeos-1-sdk-v2-Verzeichnis setzen." >&2
    exit 2
fi
mkdir -p "$HERE/out"
python3 "$HERE/tools/build_icon.py" "$HERE/icon/icon_net.pcx" "$HERE/out/icon"

# ---- deutsch: Net -----------------------------------------------------
: > "$HERE/app/lang.inc"
(cd "$SDK" && perl sdk.pl check --project "$HERE/app" && perl sdk.pl build --project "$HERE/app" >/dev/null)
# Hilfetext und Formatlaeufe fuer das echte Hilfefenster (Chunks 0x8a/0x8e).
NET_LANG=de python3 "$HERE/tools/gen_helptext.py" 8a 8e "$HERE/out"
SDK="$SDK" perl "$HERE/tools/postbuild.pl" \
    "$SDK/build/net/net.geo" "$HERE/out/NET.GEO" "$HERE/out/icon" 484 338 de
echo "Gebaut: $HERE/out/NET.GEO"

# ---- englisch: NET-Game -----------------------------------------------
# Gleiche Quelle; lang.inc schaltet die Texte um.
EN="$HERE/out/app_en"
rm -rf "$EN"
mkdir -p "$EN" "$HERE/out/en"
cp "$HERE"/app/*.nasm "$HERE"/app/*.inc "$EN"/
echo '%define LANG_EN 1' > "$EN/lang.inc"
sed -e 's/"name": "net"/"name": "netgame"/' \
    -e 's/"long_name": "Net"/"long_name": "NET-Game"/' \
    -e 's/"token": "NETG"/"token": "NETE"/' "$HERE/app/project.json" > "$EN/project.json"
(cd "$SDK" && perl sdk.pl check --project "$EN" && perl sdk.pl build --project "$EN" >/dev/null)
NET_LANG=en python3 "$HERE/tools/gen_helptext.py" 8a 8e "$HERE/out/en"
SDK="$SDK" perl "$HERE/tools/postbuild.pl" \
    "$SDK/build/netgame/netgame.geo" "$HERE/out/en/NETGAME.GEO" "$HERE/out/icon" 484 338 en
echo "Gebaut: $HERE/out/en/NETGAME.GEO"
