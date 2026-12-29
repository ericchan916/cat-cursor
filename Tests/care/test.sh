#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
temp="$(mktemp -d Tests/care/.run.XXXXXXXX)"
trap 'rm -rf "$temp"' EXIT
mkdir -p "$temp/Languages" "$temp/store"
cp Languages/*.json "$temp/Languages/"
swiftc -target "$(uname -m)-apple-macos14.0" Sources/{Lang,CareSchedule}.swift Tests/care/main.swift -o "$temp/check"
"$temp/check" "$temp/store"
