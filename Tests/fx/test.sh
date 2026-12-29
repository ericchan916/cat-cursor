#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
mkdir -p qa/v151fx
swiftc -target "$(uname -m)-apple-macos14.0" Sources/{Affinity,AffinityEffects}.swift Tests/fx/main.swift -o qa/v151fx/test
qa/v151fx/test
