#!/bin/zsh
set -eu
cd "${0:A:h:h:h}"
tmp=$(mktemp -d Tests/motion/check-XXXXXX)
trap 'rm -rf "$tmp"' EXIT
swiftc -D JOY_LOGIC_TESTS -target "$(uname -m)-apple-macos14.0" Sources/{Pose,Toys,Follower,Affinity,JoyPose,JoyMotion}.swift Tests/input/Surface.swift Tests/motion/main.swift -o "$tmp/check"
"$tmp/check"
