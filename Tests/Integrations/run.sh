#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/../.."
xcrun swiftc -swift-version 5 -O -module-cache-path "$PWD/build/module-cache" \
  Sources/Monitor.swift Sources/Controls.swift Sources/Catalog.swift Sources/USBDeviceInterface.swift \
  Sources/StateLoader.swift Sources/IntegrationCore.swift Sources/IntegrationLighting.swift Sources/AccessibilityTreeScanner.swift \
  Tests/Integrations/main.swift -o build/integration-tests -framework IOKit
build/integration-tests
