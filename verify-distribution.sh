#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
version=$(python3 -c 'import json; print(json.load(open("AppVersion.json"))["version"])')
number=$(python3 -c 'import json; print(json.load(open("AppVersion.json"))["build"])')
dmg="$PWD/build/Evnia-Control-$version-arm64.dmg"
workspace=$(mktemp -d /private/tmp/evnia-verify.XXXXXX)
mounted=false
cleanup() {
 if $mounted; then hdiutil detach "$workspace/mounted" -quiet; fi
 rm -rf "$workspace"
}
trap cleanup EXIT
codesign --verify --strict --verbose=2 "$dmg"
codesign -dvv "$dmg"
xcrun stapler validate "$dmg"
spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
hdiutil verify "$dmg"
(cd build; shasum -a 256 -c "${dmg:t}.sha256")
mkdir "$workspace/mounted" "$workspace/submitted"
ditto -x -k "build/releases/$version-$number/submitted-app.zip" "$workspace/submitted"
hdiutil attach "$dmg" -readonly -nobrowse -mountpoint "$workspace/mounted" -quiet
mounted=true
app="$workspace/mounted/Evnia Control.app"
codesign --verify --deep --strict --verbose=2 "$app"
codesign -dvv "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=2 "$app"
lipo -archs "$app/Contents/MacOS/EvniaControl"
[[ $(readlink "$workspace/mounted/Programme") == /Applications ]]
[[ -f "$workspace/mounted/Installation.txt" && -f "$workspace/mounted/.VolumeIcon.icns" ]]
python3 - "$app" "$workspace/submitted/Evnia Control.app" "$version" "$number" <<'PY'
import pathlib,plistlib,sys,hashlib,json
app,submitted=map(pathlib.Path,sys.argv[1:3]);version,build=sys.argv[3:]
info=plistlib.loads((app/'Contents/Info.plist').read_bytes())
assert info['CFBundleShortVersionString']==version and info['CFBundleVersion']==build
assert info['LSMinimumSystemVersion']=='13.0'
c=json.load(open('Updates/config.json'))
assert info['SUFeedURL']==c['feedURL'] and info['SUPublicEDKey']==c['publicEDKey']
assert info['SURequireSignedFeed'] and info['SUVerifyUpdateBeforeExtraction']
assert not info['SUEnableAutomaticChecks'] and not info['SUAutomaticallyUpdate']
files=[p for p in submitted.rglob('*') if p.is_file()]
for source in files:
 target=app/source.relative_to(submitted)
 assert target.is_file() and hashlib.sha256(source.read_bytes()).digest()==hashlib.sha256(target.read_bytes()).digest(),str(target)
extra={str(p.relative_to(app)) for p in app.rglob('*') if p.is_file()}-{str(p.relative_to(submitted)) for p in files}
assert extra <= {'Contents/CodeResources'},extra
assert (app/'Contents/Resources/Sparkle-LICENSE').is_file()
print('PASS',len(files),'submitted app files byte-identical, stapled ticket only; version, update configuration, bundled license and installation contents correct.')
PY
hdiutil detach "$workspace/mounted" -quiet
mounted=false
cat "$dmg.sha256"
print 'PASS final distribution verification.'
