#!/bin/sh
# Compiles the pure iOS gates with tool/ios_gates_check/main.swift for macOS and runs the
# checks (the plugin has no Swift test target). Needs Xcode's swiftc.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/ios_gates_check"
mkdir -p "$out"
xcrun swiftc -module-cache-path "$out/mc" -o "$out/check" \
  ios/Classes/SampleGate.swift ios/Classes/ResumeGates.swift \
  ios/Classes/SharedPrefsUtil.swift ios/Classes/CustomLogger.swift \
  tool/ios_gates_check/main.swift
"$out/check" | grep -v "SharedPrefsUtil:"
