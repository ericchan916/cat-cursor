#!/bin/zsh
set -eu
cd "${0:A:h:h:h}"
tmp=$(mktemp -d Tests/trails/check-XXXXXX)
trap 'rm -rf "$tmp"' EXIT
swiftc -j 6 -O -target "$(uname -m)-apple-macos14.0" Sources/{Pose,Toys,Follower,Style,Rig,Renderer,Powers}.swift Tests/trails/main.swift -o "$tmp/check"
"$tmp/check"
