#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
mkdir -p qa/metal
original=Tests/metal/Original.swift.txt
if [[ ! -f "$original" ]]; then original=../src/Renderer.swift; fi
function buildRendererTest {
    local name="$1" sourcePath="$2"
    shift 2
    # Expose the same private method for CPU timings in disposable test builds only.
    sed 's/private func encode(/func encode(/' "$sourcePath" > "qa/metal/$name.swift"
    swiftc -O -target "$(uname -m)-apple-macos14.0" Sources/{Rig,Pose,Toys,Style}.swift \
        "qa/metal/$name.swift" "$@" Tests/metal/main.swift -o "qa/metal/$name"
}
if [[ -f "$original" ]]; then
    # Two independent checks: isolate the CPU upload change with identical shaders,
    # then compare against the unmodified original renderer (only its class is renamed).
    {
        sed '/^final class Renderer {/,$d' Sources/Renderer.swift
        sed -n '/^final class Renderer {/,$p' "$original"
    } > qa/metal/old-upload.swift
    sed 's/Renderer/OriginalRenderer/g' "$original" > qa/metal/original.swift
    buildRendererTest baseline qa/metal/old-upload.swift
    buildRendererTest candidate Sources/Renderer.swift -D COMPARE_COLORS qa/metal/original.swift Sources/JoyPose.swift Tests/metal/Colors.swift
    echo "当前着色器、原版缓冲上传"
    qa/metal/baseline qa/metal/baseline.bgra
else
    echo "缺少原版渲染器，跳过原版画面及性能对照"
    buildRendererTest candidate Sources/Renderer.swift
fi
echo "优化版"
qa/metal/candidate qa/metal/candidate.bgra
if [[ -f "$original" ]]; then
    cmp qa/metal/{baseline,candidate}.bgra
    echo "同一着色器下，两种缓冲上传方式的全画幅和裁切渲染逐字节一致"
fi
