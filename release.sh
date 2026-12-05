#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
: ${SIGNING_IDENTITY:?Developer-ID-Application-Zertifikat als SIGNING_IDENTITY setzen}
: ${NOTARY_PROFILE:?Vorhandenes notarytool-Schlüsselbundprofil als NOTARY_PROFILE setzen}
[[ "$SIGNING_IDENTITY" == 'Developer ID Application: '* ]] || { print -u2 'Developer ID Application erforderlich.'; exit 1; }
version=$(python3 -c 'import json; print(json.load(open("AppVersion.json"))["version"])')
number=$(python3 -c 'import json; print(json.load(open("AppVersion.json"))["build"])')
job="$PWD/build/releases/$version-$number"
mkdir -p "$job"
# Persist the exact submitted bytes and submission IDs before waiting. Re-running resumes.
if [[ ! -e "$job/submitted-app.zip" ]]; then
    ./build.sh
    ditto 'build/Evnia Control.zip' "$job/submitted-app.zip"
fi
notarize() {
    local artifact=$1 report=$2
    local submission="${report:r}-submission.json"
    if [[ ! -s "$submission" ]]; then
        xcrun notarytool submit "$artifact" --keychain-profile "$NOTARY_PROFILE" --output-format json > "$submission.tmp"
        mv "$submission.tmp" "$submission"
    fi
    local id=$(/usr/bin/plutil -extract id raw -o - "$submission")
    xcrun notarytool info "$id" --keychain-profile "$NOTARY_PROFILE" --output-format json > "$report"
    local result=$(/usr/bin/plutil -extract status raw -o - "$report")
    if [[ "$result" == 'In Progress' ]]; then
        print -- "Apple prüft $id …"
        xcrun notarytool wait "$id" --keychain-profile "$NOTARY_PROFILE" --timeout "${NOTARY_WAIT_TIMEOUT:-45s}" --output-format json > "$report"
        result=$(/usr/bin/plutil -extract status raw -o - "$report")
    fi
    if [[ "$result" != Accepted ]]; then
        xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" "${report:r}-log.json" || true
        print -u2 -- "Notarisierung: $result. Bericht: $report"; exit 1
    fi
}
notarize "$job/submitted-app.zip" "$job/app.json"
staging=$(mktemp -d /private/tmp/evnia-release.XXXXXX)
trap 'rm -rf "$staging"' EXIT
ditto -x -k "$job/submitted-app.zip" "$staging"
app="$staging/Evnia Control.app"
[[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist") == "$number" ]]
xcrun stapler staple "$app"
xcrun stapler validate "$app"
codesign --verify --deep --strict "$app"
spctl --assess --type execute --verbose=2 "$app"
zip="$job/stapled-app.zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
final="$PWD/build/Evnia-Control-$version-arm64.dmg"
candidate="$job/Evnia-Control-$version-arm64.dmg"
if [[ ! -s "$job/dmg-submission.json" ]]; then
    ./package-dmg.sh --zip "$zip" --identity "$SIGNING_IDENTITY" --output "$candidate"
fi
notarize "$candidate" "$job/dmg.json"
xcrun stapler staple "$candidate"
xcrun stapler validate "$candidate"
codesign --verify --strict "$candidate"
spctl --assess --type open --context context:primary-signature --verbose=2 "$candidate"
ditto "$candidate" "$final"
(cd build; shasum -a 256 "${final:t}") > "$final.sha256"
ditto "$zip" 'build/Evnia Control.zip'
python3 - "$version" "$number" "$job" "$final" <<'PY'
import json,plistlib,pathlib,sys,datetime
version,build,job,dmg=sys.argv[1:]
job=pathlib.Path(job)
result=dict(status='Accepted',version=version,build=build,dmg=dmg,appSubmission=json.loads((job/'app-submission.json').read_text())['id'],dmgSubmission=json.loads((job/'dmg-submission.json').read_text())['id'],completedAt=datetime.datetime.utcnow())
(job/'release-result.plist').write_bytes(plistlib.dumps(result))
PY
./prepare-update-feed.sh
print -- "Developer-ID-signiert, notarisiert und Update-Dateien vorbereitet: $final"
