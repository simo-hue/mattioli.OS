#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
xcrun swiftc ios/EvolveWatch/{Models,Shared,Words}.swift test/watch/JournalTests.swift -o "$temp/check"
"$temp/check"
