#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p build/module-cache
sparkle=$(./prepare-sparkle.sh)
Assets/build-icon.sh
staging=$(mktemp -d /private/tmp/evnia-build.XXXXXX)
trap 'rm -rf "$staging"' EXIT
mkdir -p "$staging/Evnia Control.app/Contents/MacOS" "$staging/Evnia Control.app/Contents/Resources"
xcrun swiftc -swift-version 5 -target arm64-apple-macosx13.0 -O -module-cache-path "$PWD/build/module-cache" Sources/*.swift -o "$staging/Evnia Control.app/Contents/MacOS/EvniaControl" -framework AppKit -framework IOKit -framework ApplicationServices -framework ServiceManagement -framework SwiftUI -F "$sparkle" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks
mkdir -p "$staging/Evnia Control.app/Contents/Frameworks"
ditto "$sparkle/Sparkle.framework" "$staging/Evnia Control.app/Contents/Frameworks/Sparkle.framework"
cp "$sparkle/LICENSE" "$staging/Evnia Control.app/Contents/Resources/Sparkle-LICENSE"
cp ThirdParty/evnia-LICENSE "$staging/Evnia Control.app/Contents/Resources/evnia-LICENSE"
cp -R Integrations "$staging/Evnia Control.app/Contents/Resources/Integrations"
cp Assets/AppIcon.icns "$staging/Evnia Control.app/Contents/Resources/AppIcon.icns"
cat > "$staging/Evnia Control.app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>EvniaControl</string>
<key>CFBundleIdentifier</key><string>local.evniamac.control</string>
<key>CFBundleName</key><string>Evnia Control</string>
<key>CFBundleDisplayName</key><string>Evnia Control</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleShortVersionString</key><string>0.7.0</string>
<key>CFBundleVersion</key><string>11</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>local.evniamac.status</string><key>CFBundleURLSchemes</key><array><string>evnia-control</string></array><key>CFBundleTypeRole</key><string>Editor</string></dict></array>
</dict></plist>
PLIST
python3 - "$staging/Evnia Control.app/Contents/Info.plist" <<'PYINFO'
import json, plistlib, sys
from urllib.parse import urlparse
config=json.load(open('Updates/config.json'))
assert urlparse(config['feedURL']).scheme=='https'
p=sys.argv[1]
with open(p,'rb') as f: info=plistlib.load(f)
version=json.load(open('AppVersion.json'))
info['CFBundleShortVersionString']=version['version']; info['CFBundleVersion']=version['build']
info.update(SUFeedURL=config['feedURL'],SUPublicEDKey=config['publicEDKey'],SUEnableAutomaticChecks=False,
            SUAutomaticallyUpdate=False,SUAllowsAutomaticUpdates=False,SUEnableSystemProfiling=False,
            SUVerifyUpdateBeforeExtraction=True,SURequireSignedFeed=True,SUScheduledCheckInterval=86400)
with open(p,'wb') as f: plistlib.dump(info,f)
PYINFO
xattr -cr "$staging/Evnia Control.app"
signing_identity=${SIGNING_IDENTITY:--}
signing_options=(--force --options runtime --sign "$signing_identity")
if [[ "$signing_identity" == - ]]; then
    signing_options=(--force --sign - --timestamp=none)
else
    signing_options+=(--timestamp)
fi
framework="$staging/Evnia Control.app/Contents/Frameworks/Sparkle.framework"
# Sign all nested code inside out, without --deep signing or release entitlements.
codesign "${signing_options[@]}" "$framework/Versions/B/XPCServices/Installer.xpc" "$framework/Versions/B/XPCServices/Downloader.xpc" "$framework/Versions/B/Autoupdate" "$framework/Versions/B/Updater.app" "$framework" "$staging/Evnia Control.app"
codesign --verify --deep --strict "$staging/Evnia Control.app"
ditto -c -k --sequesterRsrc --keepParent "$staging/Evnia Control.app" "build/Evnia Control.zip"
ditto --norsrc --noextattr "$staging/Evnia Control.app" "build/Evnia Control.app"
