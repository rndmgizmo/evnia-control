#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

app_zip="$PWD/build/Evnia Control.zip"
output=""
identity="-"
preview=false
while (( $# )); do
    case "$1" in
        --zip) app_zip=${2:?ZIP fehlt}; shift 2 ;;
        --output) output=${2:?Ausgabepfad fehlt}; shift 2 ;;
        --identity) identity=${2:?Signaturidentität fehlt}; shift 2 ;;
        --preview) preview=true; shift ;;
        *) print -u2 -- "Unbekannte Option: $1"; exit 2 ;;
    esac
done
app_zip=${app_zip:A}
staging=$(mktemp -d /private/tmp/evnia-dmg.XXXXXX)
mounted=false
cleanup() {
    if $mounted; then hdiutil detach "$staging/mounted" -quiet || true; fi
    rm -rf "$staging"
}
trap cleanup EXIT
mkdir -p "$staging/contents" "$staging/mounted"
ditto -x -k "$app_zip" "$staging/contents"
app="$staging/contents/Evnia Control.app"
codesign --verify --deep --strict "$app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
details=$(codesign -dvv "$app" 2>&1)
if ! $preview; then
    [[ "$details" == *"Authority=Developer ID Application:"* ]] || { print -u2 -- "Für ein Release ist eine Developer-ID-Application-Signatur erforderlich."; exit 1; }
    xcrun stapler validate "$app"
    [[ "$identity" != - ]] || { print -u2 -- "Für ein Release ist auch das DMG mit Developer ID zu signieren."; exit 1; }
fi
suffix=""
if $preview; then suffix="-preview"; fi
if [[ -z "$output" ]]; then output="$PWD/build/Evnia-Control-${version}-arm64${suffix}.dmg"; fi
output=${output:A}
mkdir -p "${output:h}"
ln -s /Applications "$staging/contents/Programme"
cat > "$staging/contents/Installation.txt" <<'TEXT'
Evnia Control

1. Eine bereits laufende Evnia-Control-App beenden.
2. „Evnia Control“ in den Ordner „Programme“ ziehen.
3. Die App aus „Programme“ öffnen und das Installationslaufwerk auswerfen.

Der Monitor benötigt die USB-Upstream-Verbindung zum Mac.
Diese Version ist für Macs mit Apple Silicon und macOS 13 oder neuer.

Für Teams- und Discord-Statuslicht muss Evnia Control in den
macOS-Einstellungen unter Datenschutz & Sicherheit für Bedienungshilfen
bzw. Gerätesteuerung und Datenzugriff freigegeben werden.

Die lokale Statuserkennung ist Beta. Die App nimmt kein Audio auf und
sendet keine Chat-Inhalte an einen Server.
TEXT
if $preview; then
    cat >> "$staging/contents/Installation.txt" <<'TEXT'

VORSCHAUVERSION
Dieses Paket ist noch nicht als vollständig notarisierter Release
freigegeben. Es ist für die lokale Prüfung, nicht zur Veröffentlichung.
TEXT
fi
cp Assets/AppIcon.icns "$staging/contents/.VolumeIcon.icns"
if xcrun --find SetFile >/dev/null 2>&1; then xcrun SetFile -a C "$staging/contents"; fi
hdiutil create -quiet -volname "Evnia Control" -srcfolder "$staging/contents" -fs HFS+ -format UDZO "$staging/package.dmg"
sign_options=(--force --sign "$identity" --identifier local.evniamac.control.dmg)
if [[ "$identity" != - ]]; then sign_options+=(--timestamp); else sign_options+=(--timestamp=none); fi
codesign "${sign_options[@]}" "$staging/package.dmg"
codesign --verify --strict "$staging/package.dmg"
hdiutil verify "$staging/package.dmg" > "$staging/verify.txt"
hdiutil attach "$staging/package.dmg" -readonly -nobrowse -mountpoint "$staging/mounted" -quiet
mounted=true
codesign --verify --deep --strict "$staging/mounted/Evnia Control.app"
[[ $(readlink "$staging/mounted/Programme") == /Applications ]]
cmp "$app/Contents/MacOS/EvniaControl" "$staging/mounted/Evnia Control.app/Contents/MacOS/EvniaControl"
hdiutil detach "$staging/mounted" -quiet
mounted=false
mv -f "$staging/package.dmg" "$output"
(cd "${output:h}"
 shasum -a 256 "${output:t}") > "$output.sha256"
print -- "DMG geprüft: $output"
