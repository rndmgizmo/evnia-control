#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
# Xcode's Organizer can notarize through the signed-in Apple Account without
# copying credentials out of Xcode or storing passwords in build scripts.
archive=${1:-"$HOME/Library/Developer/Xcode/Archives/$(TZ=Europe/Berlin date +%Y-%m-%d)/Evnia Control $(TZ=Europe/Berlin date +%H.%M.%S).xcarchive"}
archive=${archive:A}
[[ ! -e "$archive" ]] || { print -u2 -- "Archiv existiert bereits: $archive"; exit 1; }
staging=$(mktemp -d /private/tmp/evnia-archive.XXXXXX)
trap 'rm -rf "$staging"' EXIT
mkdir -p "$staging/archive/Products/Applications"
ditto -x -k 'build/Evnia Control.zip' "$staging/archive/Products/Applications"
app="$staging/archive/Products/Applications/Evnia Control.app"
codesign --verify --deep --strict "$app"
details=$(codesign -dvv "$app" 2>&1)
[[ "$details" == *"Authority=Developer ID Application:"* ]] || { print -u2 -- "Developer-ID-Signatur erforderlich."; exit 1; }
team=$(print -r -- "$details" | sed -n 's/^TeamIdentifier=//p')
authority=$(print -r -- "$details" | sed -n 's/^Authority=\(Developer ID Application:.*\)/\1/p')
python3 - "$app/Contents/Info.plist" "$staging/archive/Info.plist" "$team" "$authority" <<'PY'
import datetime, plistlib, sys
with open(sys.argv[1], 'rb') as f:
    app = plistlib.load(f)
archive = {
    'ArchiveVersion': 2,
    'CreationDate': datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None),
    'Name': 'Evnia Control',
    'SchemeName': 'EvniaControl',
    'ApplicationProperties': {
        'ApplicationPath': 'Applications/Evnia Control.app',
        'Architectures': ['arm64'],
        'CFBundleIdentifier': app['CFBundleIdentifier'],
        'CFBundleShortVersionString': app['CFBundleShortVersionString'],
        'CFBundleVersion': app['CFBundleVersion'],
        'SigningIdentity': sys.argv[4],
        'Team': sys.argv[3],
    },
}
with open(sys.argv[2], 'wb') as f:
    plistlib.dump(archive, f)
PY
mkdir -p "${archive:h}"
ditto --norsrc --noextattr "$staging/archive" "$archive"
codesign --verify --deep --strict "$archive/Products/Applications/Evnia Control.app"
print -- "Xcode-Archiv: $archive"
