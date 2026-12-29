#!/bin/zsh
set -eu
cd "${0:A:h:h:h}"
tmp=$(mktemp -d Tests/continuity/check-XXXXXX)
trap 'rm -rf "$tmp"' EXIT
swiftc -D JOY_LOGIC_TESTS -target "$(uname -m)-apple-macos14.0" Sources/{Pose,Toys,Follower,Affinity,AffinityInput,JoyPose,JoyMotion,PortraitMotion}.swift Tests/input/Surface.swift Tests/continuity/main.swift -o "$tmp/check"
"$tmp/check"
