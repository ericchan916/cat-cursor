import AppKit
import Metal
import QuartzCore

// The rig uses these settings types, but rendering it needs no menu, event tap or user defaults.
func L(_ key: String) -> String { key }
enum Power: String, Codable { case none, lightning, fire, ice, quake, shadow, stars }
struct Look { static let now = Look(); let accentHex = "C23A54" }

let renderer = Renderer.shared
let full = CGRect(x: 0, y: 0, width: 240, height: 220)
let cropped = CGRect(x: 60, y: 18, width: 120, height: 166)
let styles = Style.builtins.filter { $0.animal != .picture }
let frames = styles.enumerated().map { index, style in
    buildRig(Pose(), style: style, heading: -2 + Float(index) / 8, eyes: index.isMultiple(of: 2) ? .happy : .open,
             spinner: -1, time: 0.3, wind: 0.7)
}

func render(_ frame: RigFrame, _ crop: CGRect, _ scale: CGFloat) -> Data {
    let image = renderer.image(frame, crop: crop, scale: scale)!
    let data = image.dataProvider!.data! as Data
    precondition(data.count == Int(crop.width * scale) * Int(crop.height * scale) * 4 && data.contains { $0 != 0 })
    return data
}

// Force the exact boundary and a non-pooled oversized case, in addition to all real models.
func padded(_ count: Int) -> RigFrame {
    var frame = frames[0]
    frame.prims += Array(repeating: frame.prims.last!, count: count - frame.prims.count)
    frame.u.view.z = Float(count)
    return frame
}

let all = frames + [padded(51), padded(52), padded(105)]
let expected = all.map { render($0, full, 0.5) }
// Use a detached layer: exercise draw/present without creating a window or changing the cursor.
let layer = CAMetalLayer()
layer.device = renderer.device
layer.drawableSize = CGSize(width: 120, height: 110)
autoreleasepool { precondition(layer.nextDrawable() != nil) }
for (index, frame) in all.enumerated() {
    autoreleasepool {
        renderer.draw(frame, in: layer)
        precondition(render(frame, full, 0.5) == expected[index])
    }
}
var output = Data()
for (index, frame) in all.enumerated() {
    output.append(expected[index])
    output.append(render(frame, cropped, 1.5))
}
try output.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
DispatchQueue.concurrentPerform(iterations: all.count * 12) { i in
    autoreleasepool {
        let index = i % all.count
        precondition(render(all[index], full, 0.5) == expected[index], "并发绘制像素不一致，帧号 \(index)")
    }
}
print("\(frames.count) 款内置模型及 3 组边界测试，图元个数 \(frames.map { $0.prims.count })，\(all.count * 12) 次并发绘制通过")

// Keep more large draws uncommitted than the pool can hold, then submit in reverse.
// An index-based ring that reuses a buffer too soon must produce a pixel mismatch.
let cape = styles.first { $0.animal == .fox && $0.accessory == .cape }!
let delayed = (0..<18).map { i in
    buildRig(Pose(), style: cape, heading: Float(i) / 3, eyes: .happy, spinner: -1,
             time: Float(i) * 0.1, wind: 1)
}
let reference = delayed.map { render($0, full, 0.5) }
let target = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 120, height: 110, mipmapped: false)
target.usage = .renderTarget
target.storageMode = renderer.device.hasUnifiedMemory ? .shared : .managed
let queued: [(MTLTexture, MTLCommandBuffer)] = delayed.map { frame in
    let tex = renderer.device.makeTexture(descriptor: target)!
    let cb = renderer.encode(frame, to: tex, scale: 0.5)!
    if target.storageMode == .managed {
        let blit = cb.makeBlitCommandEncoder()!
        blit.synchronize(resource: tex)
        blit.endEncoding()
    }
    return (tex, cb)
}
for (_, cb) in queued.reversed() { cb.commit() }
for (index, (tex, cb)) in queued.enumerated() {
    cb.waitUntilCompleted()
    precondition(cb.status == .completed)
    var bytes = [UInt8](repeating: 0, count: tex.width * tex.height * 4)
    tex.getBytes(&bytes, bytesPerRow: tex.width * 4, from: MTLRegionMake2D(0, 0, tex.width, tex.height), mipmapLevel: 0)
    precondition(Data(bytes) == reference[index], "延迟提交的画面被其他帧覆盖")
}
print("\(queued.count) 帧延迟逆序提交通过")

// Reuse a tiny render target. Exclude presentation, GPU work, readback and completion waits from CPU timing.
let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 12, height: 11, mipmapped: false)
descriptor.usage = .renderTarget
let texture = renderer.device.makeTexture(descriptor: descriptor)!
func benchmark(_ frame: RigFrame) {
    var samples = [UInt64]()
    for iteration in -100..<1500 {
        autoreleasepool {
            let start = DispatchTime.now().uptimeNanoseconds
            let cb = renderer.encode(frame, to: texture, scale: 0.05)!
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            cb.commit()
            cb.waitUntilCompleted()
            precondition(cb.status == .completed)
            if iteration >= 0 { samples.append(elapsed) }
        }
    }
    samples.sort()
    print("\(frame.prims.count * MemoryLayout<Prim>.stride) 字节，CPU 编码中位数 \(samples[samples.count / 2]) 纳秒，P95 \(samples[samples.count * 95 / 100]) 纳秒")
}
benchmark(frames.first!)
benchmark(frames.max { $0.prims.count < $1.prims.count }!)

#if COMPARE_COLORS
try checkColors()
#endif
