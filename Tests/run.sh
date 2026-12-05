#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
mkdir -p build/module-cache
xcrun swiftc -swift-version 5 -O -module-cache-path "$PWD/build/module-cache" \
  Sources/Monitor.swift Sources/Controls.swift Sources/Catalog.swift \
  Sources/USBDeviceInterface.swift Sources/StateLoader.swift Sources/ConnectionLifecycle.swift Tests/main.swift \
  -o build/state-tests -framework IOKit
build/state-tests
