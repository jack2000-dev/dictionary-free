#!/bin/bash
# Type-checks the app for iOS APIs without Xcode, using the Mac Catalyst half of the macOS SDK.
# The Command Line Tools lack the SwiftUI macro plugin, so @State is replaced by a stand-in.
set -euo pipefail
cd "$(dirname "$0")/.."

sdk=$(xcrun --show-sdk-path)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

while IFS= read -r file; do
  out="$tmp/$(basename "$file")"
  { echo "#sourceLocation(file: \"$file\", line: 1)"; sed 's/@State\([^A-Za-z]\)/@ShimState\1/g' "$file"; } > "$out"
done < <(find App -name '*.swift')

cat > "$tmp/_Shim.swift" <<'S'
import SwiftUI
@propertyWrapper struct ShimState<Value>: DynamicProperty {
    init(wrappedValue: Value) {}
    init(initialValue: Value) {}
    var wrappedValue: Value { get { fatalError() } nonmutating set {} }
    var projectedValue: Binding<Value> { fatalError() }
}
S

xcrun swiftc -swift-version 6 -typecheck -D DEBUG -target arm64-apple-ios26.0-macabi -sdk "$sdk" \
  -Fsystem "$sdk/System/iOSSupport/System/Library/Frameworks" \
  -I "$sdk/System/iOSSupport/usr/lib/swift" "$tmp"/*.swift
echo "Type check passed"
