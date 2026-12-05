#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/../.."
xcrun swiftc -swift-version 5 Sources/LoginItemManager.swift Tests/Login/main.swift -o build/login-tests -framework AppKit -framework ServiceManagement
build/login-tests
