#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
version=$(python3 -c 'import json; print(json.load(open("AppVersion.json"))["version"])')
number=$(python3 -c 'import json; print(json.load(open("AppVersion.json"))["build"])')
repository=$(python3 -c 'import json; print(json.load(open("Updates/config.json"))["repository"])')
account=$(python3 -c 'import json; print(json.load(open("Updates/config.json"))["keychainAccount"])')
sparkle=$(./prepare-sparkle.sh)
folder="$PWD/build/updates/$version"
mkdir -p "$folder"
dmg="$PWD/build/Evnia-Control-$version-arm64.dmg"
xcrun stapler validate "$dmg"
codesign --verify --strict "$dmg"
spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
ditto "$dmg" "$folder/${dmg:t}"
ditto "$dmg.sha256" "$folder/${dmg:t}.sha256"
cp "Updates/$version.txt" "$folder/${dmg:t:r}.txt"
"$sparkle/bin/generate_appcast" --account "$account" --download-url-prefix "https://github.com/$repository/releases/download/v$version/" --link "https://github.com/$repository/releases" --embed-release-notes --maximum-deltas 0 --maximum-versions 1 "$folder"
python3 - "$folder/appcast.xml" "$version" "$number" <<'PY'
import pathlib,sys,xml.etree.ElementTree as ET
p,version,build=sys.argv[1:]; data=pathlib.Path(p).read_bytes()
root=ET.fromstring(data); ns='{http://www.andymatuschak.org/xml-namespaces/sparkle}'
item=root.find('./channel/item'); enclosure=item.find('enclosure')
assert item.find(ns+'version').text==build
assert item.find(ns+'shortVersionString').text==version
assert enclosure.attrib[ns+'edSignature']
assert enclosure.attrib['url'].startswith('https://github.com/')
assert b'<!-- sparkle-signatures:\n' in data and b'edSignature: ' in data
print('PASS signed appcast, signed update archive, HTTPS release URL and expected build.')
PY
print -- "Für GitHub Releases v$version: $folder"
