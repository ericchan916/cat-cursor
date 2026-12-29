import AppKit
import simd

// Compare against the original shader on the exact same poses, independently
// of the byte-for-byte comparison between the two upload implementations.
func checkColors() throws {
    let original = OriginalRenderer.shared
    let current = Renderer.shared
    let styles = Style.builtins.filter { $0.animal != .picture }
    let full = CGRect(x: 0, y: 0, width: 240, height: 220)

    // A standing fox has dark socks now. Explicitly constrain changes to its lower legs.
    var changed = 0
    for style in styles {
        for heading: Float in [-1.57, -1.9, -2.3, -3.14, 1.57] {
            let rig = buildRig(Pose(), style: style, heading: heading, eyes: .open, spinner: -1, time: 0)
            let a = original.image(rig, crop: full, scale: 1)!.dataProvider!.data! as Data
            let b = current.image(rig, crop: full, scale: 1)!.dataProvider!.data! as Data
            if a == b { continue }
            precondition(style.id == "fox", "静态外观发生意外变化，\(style.id) \(heading)")
            let ankles = rig.prims.filter { $0.info.x == 4 || $0.info.x == 6 }
            for i in a.indices where a[i] != b[i] {
                let xy = V2(Float(i / 4 % 240) + 0.5, 219.5 - Float(i / 4 / 240))
                precondition(ankles.contains { leg in
                    let start = V2(leg.a.x, leg.a.y), end = V2(leg.b.x, leg.b.y)
                    let delta = end - start
                    let t = clamp01(dot(xy - start, delta) / max(dot(delta, delta), 0.01))
                    return length(xy - (start + delta * t)) < 10
                }, "狐狸腿部以外的站姿花纹改变")
                changed += 1
            }
        }
    }
    precondition(changed > 0)
    print("\(styles.count * 5) 张站姿对比通过，差异只在狐狸下肢")

    let samples: [(String, JoyKind, Float)] = [
        ("fox", .twirl, 0.43), ("fox", .twirl, 0.47), ("fox", .twirl, 0.51),
        ("fox", .cheer, 0.37), ("puppy", .cheer, 0.37),
        ("calico", .cheer, 0.37), ("calico", .nuzzle, 0.46), ("bear", .doubleHop, 0.25),
        ("emberfox", .cheer, 0.37), ("bunny", .cheer, 0.37)
    ]
    let size = 260
    let sheet = CGContext(data: nil, width: size * 5, height: size * 4, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    sheet.setFillColor(CGColor(red: 0.5, green: 0.54, blue: 0.65, alpha: 1))
    sheet.fill(CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
    for (i, (id, kind, fraction)) in samples.enumerated() {
        let style = styles.first { $0.id == id }!
        let time = kind.duration * fraction
        let j = JoyPose.sample(kind, time: time, from: Pose(), heading: -2.3, eyes: .open).fitting(style)
        let frame = buildRig(j.pose, style: style, heading: j.heading, eyes: j.eyes, spinner: -1, time: time)
        let box = kind == .twirl ? CGRect(x: 55, y: 67, width: 130, height: 130)
                                : CGRect(x: CGFloat(frame.head.x) - 32.5, y: CGFloat(frame.head.y) - 32.5, width: 65, height: 65)
        let scale: CGFloat = kind == .twirl ? 2 : 4
        let a = original.image(frame, crop: box, scale: scale)!
        let b = current.image(frame, crop: box, scale: scale)!
        let before = a.dataProvider!.data! as Data, after = b.dataProvider!.data! as Data
        precondition(before != after, "未能复现并修正第 \(i + 1) 个样本的颜色问题")
        if kind == .twirl {
            let paws = frame.prims.filter { $0.info.x == 7 }
            for paw in paws.prefix(2) {
                let x = Int((paw.a.x - Float(box.minX)) * 2)
                let y = Int((Float(box.maxY) - paw.a.y) * 2)
                let pixel = (y * b.width + x) * 4
                precondition(after[pixel + 1] < 90, "狐狸前爪中心有白条")
            }
        } else if kind == .nuzzle {
            let darker = stride(from: 1, to: before.count, by: 4).filter { Int(before[$0]) - Int(after[$0]) > 40 }
            precondition(darker.count > 100, "眯眼线条没有明显加深")
        }
        for (row, image) in [a, b].enumerated() {
            sheet.draw(image, in: CGRect(x: (i % 5) * size, y: (3 - i / 5 * 2 - row) * size, width: size, height: size))
        }
    }
    let data = NSBitmapImageRep(cgImage: sheet.makeImage()!).representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: "qa/metal/颜色修正对照.png"))
    print("10 组颜色修正已对照，见 qa/metal/颜色修正对照.png。每组上方为原版，下方为修正版。")
}
