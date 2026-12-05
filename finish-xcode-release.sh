#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
: ${NOTARY_PROFILE:?notarytool-Schlüsselbundprofil als NOTARY_PROFILE setzen}
: ${SIGNING_IDENTITY:?Developer-ID-Application-Zertifikat als SIGNING_IDENTITY setzen}
[[ "$SIGNING_IDENTITY" == 'Developer ID Application: '* ]] || { print -u2 -- "Developer-ID-Application-Zertifikat erforderlich."; exit 1; }
state="$PWD/build/xcode-notary-state.plist"
archive=$(/usr/bin/plutil -extract archivePath raw -o - "$state")
app_id=$(/usr/bin/plutil -extract submissionID raw -o - "$state")
[[ "$app_id" =~ '^[A-Fa-f0-9-]{36}$' ]] || { print -u2 -- "Ungültige Übermittlungs-ID."; exit 1; }
submitted_app="$archive/Submissions/$app_id/Evnia Control.app"
[[ -d "$submitted_app" ]] || { print -u2 -- "Die tatsächlich hochgeladene App fehlt: $submitted_app"; exit 1; }
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$submitted_app/Contents/Info.plist")
staging=$(mktemp -d /private/tmp/evnia-finish.XXXXXX)
trap 'rm -rf "$staging"' EXIT

wait_for_apple() {
    local job=$1 report=$2
    xcrun notarytool info "$job" --keychain-profile "$NOTARY_PROFILE" --output-format json > "$report"
    local result=$(/usr/bin/plutil -extract status raw -o - "$report")
    if [[ "$result" == 'In Progress' ]]; then
        print -- "Apple prüft Auftrag $job …"
        xcrun notarytool wait "$job" --keychain-profile "$NOTARY_PROFILE" --timeout "${NOTARY_WAIT_TIMEOUT:-20m}" --output-format json > "$report"
        result=$(/usr/bin/plutil -extract status raw -o - "$report")
    fi
    if [[ "$result" != Accepted ]]; then
        xcrun notarytool log "$job" --keychain-profile "$NOTARY_PROFILE" "${report:r}-log.json" || true
        print -u2 -- "Apple hat den Auftrag nicht angenommen: $result. Bericht: $report"
        exit 1
    fi
}

wait_for_apple "$app_id" "$PWD/build/notarization-app.json"
job_dir="$PWD/build/notary/$app_id"
mkdir -p "$job_dir"
candidate_zip="$job_dir/Evnia-Control-${version}-arm64-candidate-app.zip"
candidate="$job_dir/Evnia-Control-${version}-arm64-candidate.dmg"
final="$PWD/build/Evnia-Control-${version}-arm64.dmg"
submission="$job_dir/dmg-submission.json"

if [[ ! -e "$submission" ]]; then
    # Xcode re-signs during upload. Use the exact submitted app, not the earlier ZIP.
    ditto --norsrc --noextattr "$submitted_app" "$staging/Evnia Control.app"
    app="$staging/Evnia Control.app"
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    codesign --verify --deep --strict "$app"
    spctl --assess --type execute --verbose=2 "$app"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$candidate_zip"
    ./package-dmg.sh --zip "$candidate_zip" --identity "$SIGNING_IDENTITY" --output "$candidate"
    xcrun notarytool submit "$candidate" --keychain-profile "$NOTARY_PROFILE" --output-format json > "$submission.tmp"
    mv "$submission.tmp" "$submission"
    cp "$submission" "$PWD/build/notarization-dmg-submission.json"
else
    [[ -e "$candidate" || -e "$final" ]] || { print -u2 -- "Der bereits eingereichte DMG-Kandidat fehlt. Nicht erneut hochladen."; exit 1; }
fi

dmg_id=$(/usr/bin/plutil -extract id raw -o - "$submission")
wait_for_apple "$dmg_id" "$PWD/build/notarization-dmg.json"
if [[ ! -e "$candidate" ]]; then candidate="$final"; fi
xcrun stapler staple "$candidate"
xcrun stapler validate "$candidate"
codesign --verify --strict "$candidate"
spctl --assess --type open --context context:primary-signature --verbose=2 "$candidate"
ditto "$candidate_zip" 'build/Evnia Control.zip'
if [[ "$candidate" != "$final" ]]; then
    mv -f "$candidate" "$final"
    rm -f "$candidate.sha256"
fi
(cd "${final:h}"
 shasum -a 256 "${final:t}") > "$final.sha256"
python3 - "$final" "$app_id" "$dmg_id" <<'PY'
import datetime, plistlib, sys
with open('build/release-result.plist', 'wb') as f:
    plistlib.dump({'status':'Accepted', 'dmg':sys.argv[1], 'appSubmission':sys.argv[2],
                  'dmgSubmission':sys.argv[3], 'completedAt':datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)},f)
PY
print -- "Developer-ID-signiert, notarisiert und geprüft: $final"
