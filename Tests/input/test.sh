#!/bin/zsh
set -eu
cd "${0:A:h:h:h}"
tmp=$(mktemp -d Tests/input/check-XXXXXX)
trap 'rm -rf "$tmp"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" Sources/{Pose,Toys,Follower,Affinity,AffinityInput}.swift Tests/input/{Surface,main}.swift -o "$tmp/check"
"$tmp/check" "$tmp"
