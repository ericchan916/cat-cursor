#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
temp="$(mktemp -d Tests/affinity/.run.XXXXXXXX)"
trap 'rm -rf "$temp"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" Sources/Affinity.swift Tests/affinity/main.swift -o "$temp/check"
"$temp/check" "$temp"
