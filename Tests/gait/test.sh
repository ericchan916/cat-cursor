#!/bin/zsh
set -eu
cd "${0:A:h:h:h}"
tmp=$(mktemp -d Tests/gait/check-XXXXXX)
trap 'rm -rf "$tmp"' EXIT
swiftc -O -target "$(uname -m)-apple-macos14.0" Sources/{Pose,Toys,Follower}.swift Tests/input/Surface.swift Tests/gait/main.swift -o "$tmp/test"
"$tmp/test"
