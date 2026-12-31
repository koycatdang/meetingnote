#!/bin/bash
# Compiles the app's code, without its launcher, together with tests/main.swift. Usage: tests/build.sh <output>
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -O -swift-version 5 -target arm64-apple-macosx15.0 $(ls app/*.swift | grep -v Entry.swift) tests/main.swift \
  -import-objc-header app/bridge.h -Ivendor/tinyasr/include -Lvendor/tinyasr/target/release -ltinyasr \
  -Fvendor/Sparkle -framework Sparkle -Xlinker -rpath -Xlinker "$PWD/vendor/Sparkle" -o "$1"
