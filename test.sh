#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 -O Data.swift QuotaSync.swift Tests.swift -o build/data-check
build/data-check "$@"
swiftc -swift-version 5 -O WindowTracking.swift WindowTests.swift -o build/window-check
build/window-check
