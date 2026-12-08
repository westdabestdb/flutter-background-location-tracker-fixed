#!/bin/sh
# Compiles the pure iOS gates and the saved pause state with
# tool/ios_gates_check/main.swift for macOS and runs the checks (the plugin has
# no Swift test target). Needs Xcode's swiftc. Exits non-zero when a check
# fails or the checks crash.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/ios_gates_check"
mkdir -p "$out"
xcrun swiftc -module-cache-path "$out/mc" -o "$out/check" \
  ios/Classes/SampleGate.swift ios/Classes/ResumeGates.swift \
  ios/Classes/SharedPrefsUtil.swift ios/Classes/CustomLogger.swift \
  tool/ios_gates_check/main.swift
status=0
"$out/check" > "$out/output" 2>&1 || status=$?
grep -v "SharedPrefsUtil:" "$out/output" || true
exit $status
