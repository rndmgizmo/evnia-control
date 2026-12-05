#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/../.."
folder=${1:?Pfad zum Update-Ordner fehlt}
python3 - "$folder" <<'PY'
from pathlib import Path
import sys,json,re,xml.etree.ElementTree as ET
p=Path(sys.argv[1]); raw=(p/'appcast.xml').read_bytes();root=ET.fromstring(raw)
enclosure=root.find('./channel/item/enclosure');ns='{http://www.andymatuschak.org/xml-namespaces/sparkle}'
name=enclosure.attrib['url'].rsplit('/',1)[1]
assert len((p/name).read_bytes())==int(enclosure.attrib['length'])
sig=re.search(rb'<!-- sparkle-signatures:\nedSignature: (\S+)\nlength: (\d+)\n-->',raw)
assert sig
files=[dict(file=name,signature=enclosure.attrib[ns+'edSignature'],length=int(enclosure.attrib['length'])),dict(file='appcast.xml',signature=sig[1].decode(),length=int(sig[2]))]
(p/'verification.json').write_text(json.dumps(dict(files=files)))
PY
xcrun swiftc -swift-version 5 Tests/Updates/main.swift -o build/update-signature-tests
build/update-signature-tests "$folder"
