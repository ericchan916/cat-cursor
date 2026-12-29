#!/bin/zsh
set -eu
cd "${0:A:h:h:h}"
tmp=$(mktemp -d Tests/yarn/test-XXXXXX)
trap 'rm -rf "$tmp"' EXIT
cat Tests/yarn/YarnStub.txt > "$tmp/YarnLogic.swift"
sed -n '/^final class Yarn: NSObject {/,/^}/p' Sources/Overlay.swift >> "$tmp/YarnLogic.swift"
echo "extension YarnView {" >> "$tmp/YarnLogic.swift"
sed -n '/override func rightMouseDown/s/override func/func/p' Sources/Overlay.swift >> "$tmp/YarnLogic.swift"
echo "}" >> "$tmp/YarnLogic.swift"
swiftc -D JOY_LOGIC_TESTS -target "$(uname -m)-apple-macos14.0" Sources/{Pose,Toys,Follower,Affinity,AffinityInput,JoyPose,JoyMotion}.swift Tests/input/Surface.swift "$tmp/YarnLogic.swift" Tests/yarn/main.swift -o "$tmp/test"
"$tmp/test" "$tmp"
