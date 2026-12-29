#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
tmp=$(mktemp -d Tests/joy/test-XXXXXX)
trap 'rm -rf "$tmp"' EXIT
swiftc -O -target "$(uname -m)-apple-macos14.0" Sources/{Pose,Rig,Style,Toys,JoyPose}.swift \
    Tests/joy/main.swift -o "$tmp/check"
"$tmp/check"
