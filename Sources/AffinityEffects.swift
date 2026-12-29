import AppKit
import QuartzCore

/// One short, click-through celebration at the spot where the interaction happened.
/// It has its own lifetime, independent of the character's animation and power trail.
@MainActor
final class AffinityEffects {
    private var window: NSWindow?
    private var celebrating = false
    private static let canvas = CGSize(width: 180, height: 108)

    func hide() {
        window?.orderOut(nil)
        window = nil
        celebrating = false
    }

    func show(_ event: AffinityEvent, level: Int, promoted: Bool, at point: CGPoint, size: CGFloat, preview: Bool = false, menu: CGRect? = nil, pattern: Int = 0, wideTitle: Bool = false) {
        guard promoted || preview || (!celebrating && (event == .pet || event == .yarn)) else { return }
        let festive = promoted || preview
        let screens = NSScreen.screens
        let anchor = menu.map { CGPoint(x:$0.midX,y:$0.midY) } ?? point
        guard let screen = screens.first(where: { $0.frame.contains(anchor) }) ??
            screens.min(by: { distance(anchor, $0.frame) < distance(anchor, $1.frame) }) else { return }
        hide()
        // Keep the portrait, level and score readable. Use the gap in the cat-ear header.
        let frame: CGRect
        if let menu {
            frame = Self.menuPlacement(menu,wideTitle:wideTitle,in:screen.visibleFrame)
        } else {
            frame = Self.placement(point, size:size, promoted:festive, level:level, in:screen.visibleFrame)
        }
        let panel = overlayWindow(frame.size, level: 2003)
        panel.setFrameOrigin(frame.origin)
        let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        panel.contentView = view
        guard let host = view.layer else { return }
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let timing = Timing(festive:festive, pattern:pattern, calm:calm)
        window = panel
        celebrating = promoted && !preview
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let art = Self.artwork(level, promoted: promoted, scale: screen.backingScaleFactor, calm: calm, preview: preview)
        art.position = CGPoint(x: frame.width / 2, y: frame.height / 2)
        art.setAffineTransform(CGAffineTransform(scaleX: frame.width / Self.canvas.width, y: frame.height / Self.canvas.height))
        host.addSublayer(art)
        CATransaction.setCompletionBlock { [weak self, weak panel] in
            DispatchQueue.main.async {
                guard let self, let panel, panel === self.window else { return }
                self.hide()
            }
        }
        // Commit the art and its initial hidden state atomically, without a flash
        // at the final position. Every part has a common host time.
        Self.animate(art,timing:timing)
        CATransaction.commit()
        panel.orderFrontRegardless()
    }

    private struct Timing {
        let festive: Bool
        let pattern: Int
        let calm: Bool
        var double: Bool { festive && pattern == 1 }
        var turn: Bool { festive && pattern == 2 }
        var duration: Double { calm ? 0.82 : (!festive ? 0.97 : double ? 1.58 : turn ? 1.52 : 1.30) }
        var peak: Double { !festive ? 0.30 : double ? 0.44 : turn ? 0.72 : 0.55 }
    }

    private struct Beat {
        let t, scale, x, y, angle, alpha: Double
        init(_ time: Double, _ scale: Double, _ x: Double, _ y: Double,
             _ angle: Double = 0, _ alpha: Double = 1) {
            self.t = time; self.scale = scale; self.x = x; self.y = y
            self.angle = angle; self.alpha = alpha
        }
    }

    /// Seconds from the start of the character's gesture. The badge stays readable
    /// while small hearts bounce, and glints twinkle slightly after the bounce.
    private static func score(_ part: CALayer, _ timing: Timing) -> [Beat] {
        let end = timing.duration, peak = timing.peak
        if timing.calm {
            return [Beat(0,1,0,0,0,0),Beat(0.10,1,0,0),Beat(0.60,1,0,0),Beat(end,1,0,0,0,0)]
        }
        let badge = part.name == "badge"
        let main = badge || part.name == "main"
        let star = part.name == "star", ring = part.name == "ring"
        let p = part.position
        let side = (p.x - 90) / 72
        let sector = (atan2(p.y - 53, p.x - 90) + .pi) / (2 * .pi)
        // A travelling ripple around the ring rather than rotation of the label.
        let delay = main ? 0 : (timing.turn ? 0.30 * (sector - 0.5) : 0.055 * side) + (star ? 0.08 : 0)
        let pulse = peak + delay
        let crest: Double = badge ? 1.035 : star ? 1.18 : 1.09
        let sweep: Double = timing.turn && !badge ? (ring ? 2.5 : 6) : 0
        let arc = main ? 1.5 : (ring || star ? 0.8 : 2.4)
        let twist: Double = badge ? 0 : star ? 0.65 : -side * 0.14
        let start = max(0, min(0.27, pulse - 0.31))
        let originX = ring ? 0 : -side * (star ? 4 : 8)
        let originY: Double = ring || star ? 0 : (badge ? -8 : -4)
        var beats = [Beat(0,0.35,originX,originY,0,0)]
        if start > 0 && !main { beats.append(Beat(start,0.35,originX,originY,-twist,0)) }
        beats.append(Beat(main ? 0.16 : start + 0.11,main ? 0.91 : 0.65,-sweep,main ? -2 : 0,-twist))
        beats.append(Beat(pulse,crest,0,arc,twist))
        if timing.double {
            // The first hop leads with the left side, the second answers on the right.
            beats.append(Beat(0.73,star ? 0.32 : main ? 0.96 : 0.72,0,main ? -1 : 0,0,star ? 0.24 : 1))
            beats.append(Beat(1.05 - delay * 0.70,crest,0,arc,-twist))
        } else if timing.turn {
            beats.append(Beat(pulse + 0.23,star ? 0.64 : 1,sweep,0,twist * 1.65))
        }
        beats.append(Beat(end - 0.26,star ? 0.83 : 1,0,0,twist * 0.4))
        beats.append(Beat(end,main ? 0.92 : 0.42,0,main ? 3 : 1,twist,0))
        return beats
    }

    /// Core Animation handles all interpolation. The offscreen sampler uses the
    /// identical cubic (linear time axis and smoothstep value axis).
    private static func animate(_ art: CALayer, timing: Timing, at sample: Double? = nil) {
        let now = CACurrentMediaTime()
        for part in art.sublayers ?? [] {
            let beats = score(part,timing)
            let p = part.position, base = part.affineTransform()
            if let sample {
                let i = beats.firstIndex { $0.t >= sample } ?? (beats.count - 1)
                let a = beats[max(0,i - 1)], b = beats[i]
                let u = min(1,max(0,(sample - a.t) / max(0.000001,b.t - a.t)))
                let f = u * u * (3 - 2 * u)
                func mix(_ x: Double, _ y: Double) -> Double { x + f * (y - x) }
                let k = mix(a.scale,b.scale)
                part.position = CGPoint(x:p.x + mix(a.x,b.x), y:p.y + mix(a.y,b.y))
                part.opacity = Float(mix(a.alpha,b.alpha))
                part.setAffineTransform(base.rotated(by:mix(a.angle,b.angle)).scaledBy(x:k,y:k))
                continue
            }
            let group = CAAnimationGroup()
            group.beginTime = now; group.duration = timing.duration; group.fillMode = .both
            let times = beats.map { NSNumber(value:$0.t / timing.duration) }
            let ease = CAMediaTimingFunction(controlPoints:1/3,0,2/3,1)
            func keys(_ name:String, _ values:[Double]) -> CAKeyframeAnimation {
                let a = CAKeyframeAnimation(keyPath:name)
                a.values = values; a.keyTimes = times; a.duration = timing.duration
                a.timingFunctions = Array(repeating:ease,count:beats.count - 1)
                return a
            }
            part.opacity = 0
            var tracks = [keys("opacity",beats.map { $0.alpha })]
            if !timing.calm {
                let initial = atan2(base.b,base.a)
                tracks += [keys("position.x",beats.map { p.x + $0.x }),
                           keys("position.y",beats.map { p.y + $0.y }),
                           keys("transform.scale",beats.map { $0.scale }),
                           keys("transform.rotation.z",beats.map { initial + $0.angle })]
            }
            group.animations = tracks
            part.add(group,forKey:"affinity")
        }
    }

    private func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        hypot(max(0, r.minX - p.x, p.x - r.maxX), max(0, r.minY - p.y, p.y - r.maxY))
    }

    /// Keep clear of the bell, toggle and raised paw. Long names move the
    /// bell into the usual gap, so use the outer side nearest the portrait.
    static func menuPlacement(_ menu:CGRect, wideTitle:Bool, in bounds:CGRect) -> CGRect {
        let k = min(wideTitle ? 0.85 : 105.0/180.0,bounds.width/canvas.width,bounds.height/canvas.height)
        let w = canvas.width*k, h = canvas.height*k
        let right = menu.maxX - 9, left = menu.minX + 9 - w
        let x = wideTitle ? (right + w <= bounds.maxX ? right : left) : menu.midX - 54
        let y = menu.maxY - (wideTitle ? 100 : 67.5) - h/2
        return CGRect(x:min(bounds.maxX-w,max(bounds.minX,x)), y:min(bounds.maxY-h,max(bounds.minY,y)),
                      width:w,height:h)
    }

    /// AppKit screen coordinates. Near the menu bar there is more room below the cat.
    static func placement(_ point: CGPoint, size: CGFloat, promoted: Bool, level: Int, in bounds: CGRect) -> CGRect {
        let k = min(1.15, max(promoted ? 0.92 : 0.70, size / 83), bounds.width/canvas.width, bounds.height/canvas.height)
        let w = canvas.width * k, h = canvas.height * k
        let base = point.y + size * (promoted ? 1.18 : 0.96) - (level < 5 && !promoted ? 24 : 7) * k
        let y = base + h <= bounds.maxY ? base : point.y - h - size * 0.28
        return CGRect(x: min(bounds.maxX - w, max(bounds.minX, (point.x - w / 2).rounded())),
                      y: min(bounds.maxY - h, max(bounds.minY, y.rounded())), width: w, height: h)
    }

    /// Renders the same resting keyframe for offscreen regression tests.
    static func preview(level: Int, promoted: Bool, scale: CGFloat = 2, pattern: Int = 0,
                        at time: Double? = nil, sample: Bool = false, calm: Bool = false) -> CGImage? {
        guard let c = CGContext(data: nil, width: Int(canvas.width * scale), height: Int(canvas.height * scale),
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: scale, y: scale)
        let art = artwork(level,promoted:promoted,scale:scale,calm:calm,preview:sample)
        if let time {
            animate(art,timing:Timing(festive:promoted || sample, pattern:pattern, calm:calm),at:time)
        }
        art.render(in:c)
        return c.makeImage()
    }

    private static func artwork(_ level: Int, promoted: Bool, scale: CGFloat, calm: Bool, preview: Bool = false) -> CALayer {
        let scene = CALayer()
        scene.frame = CGRect(origin: .zero, size: canvas)
        let pink = NSColor(srgbRed: 0.94, green: 0.26, blue: 0.42, alpha: 1)
        let yellow = NSColor(srgbRed: 1, green: 0.74, blue: 0.16, alpha: 1)
        let peach = NSColor(srgbRed: 1, green: 0.51, blue: 0.34, alpha: 1)
        let rose = NSColor(srgbRed: 1, green: 0.52, blue: 0.65, alpha: 1)
        func piece(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CALayer {
            let l = CALayer()
            l.bounds = CGRect(x: 0, y: 0, width: w, height: h); l.position = CGPoint(x: x, y: y)
            l.contentsScale = scale
            l.shadowColor = NSColor(srgbRed: 0.39, green: 0.09, blue: 0.2, alpha: 1).cgColor
            l.shadowOffset = CGSize(width: 0, height: -1.4); l.shadowRadius = 1.5; l.shadowOpacity = 0.35
            scene.addSublayer(l); return l
        }
        func paint(_ target: CALayer, _ path: CGPath, _ fill: NSColor, _ rim: CGFloat = 0) {
            let s = CAShapeLayer()
            s.frame = target.bounds; s.contentsScale = scale
            s.path = path; s.fillColor = fill.cgColor
            if rim > 0 { s.lineWidth = rim; s.lineJoin = .round; s.strokeColor = NSColor.white.cgColor }
            target.addSublayer(s)
        }
        func heart(_ x: CGFloat, _ y: CGFloat, _ d: CGFloat, _ color: NSColor, _ angle: CGFloat = 0, role: String = "heart", in parent: CALayer? = nil) {
            let l = piece(x, y, d, d)
            l.name = role
            if let parent { parent.addSublayer(l); l.shadowOpacity = 0 }
            let p = CGMutablePath()
            p.move(to: CGPoint(x: d * 0.5, y: d * 0.06))
            p.addCurve(to: CGPoint(x: d * 0.5, y: d * 0.77), control1: CGPoint(x: -0.48 * d, y: d * 0.68), control2: CGPoint(x: d * 0.24, y: 1.22 * d))
            p.addCurve(to: CGPoint(x: d * 0.5, y: d * 0.06), control1: CGPoint(x: d * 0.76, y: 1.22 * d), control2: CGPoint(x: 1.48 * d, y: d * 0.68))
            p.closeSubpath()
            paint(l, p, color, max(1.5, d * 0.10))
            paint(l, CGPath(ellipseIn: CGRect(x: 0.21*d, y: 0.60*d, width: 0.135*d, height: 0.16*d), transform: nil), .white.withAlphaComponent(0.8))
            l.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        }
        func spark(_ x: CGFloat, _ y: CGFloat, _ d: CGFloat) {
            let l = piece(x, y, d, d), p = CGMutablePath()
            l.name = "star"
            p.move(to: CGPoint(x: d/2, y: d))
            for pt in [CGPoint(x: d, y: d/2), CGPoint(x: d/2, y: 0), CGPoint(x: 0, y: d/2), CGPoint(x: d/2, y: d)] {
                p.addQuadCurve(to: pt, control: CGPoint(x: d/2, y: d/2))
            }
            p.closeSubpath()
            paint(l, p, yellow, 1.4)
        }
        func paw(_ x: CGFloat, _ y: CGFloat) {
            let l = piece(x, y, 24, 24)
            for r in [CGRect(x: 5, y: 2, width: 14, height: 11), CGRect(x: 0, y: 10, width: 6, height: 8),
                      CGRect(x: 6, y: 15, width: 6, height: 8), CGRect(x: 13, y: 15, width: 6, height: 8), CGRect(x: 19, y: 10, width: 6, height: 8)] {
                paint(l, CGPath(ellipseIn: r, transform: nil), rose, 1.4)
            }
            l.setAffineTransform(CGAffineTransform(rotationAngle: -0.32))
        }

        if level >= 5 && !calm {
            let colors = [pink, peach, yellow, rose]
            for i in 0..<8 {
                let angle = CGFloat(i) * .pi / 4
                heart(90 + 73 * cos(angle), 53 + 38 * sin(angle), 13, colors[i % 4], -cos(angle) * 0.34, role:"ring")
            }
        }
        if preview {
            heart(90,52,29,pink,role:"main")
            if !calm {
                spark(44,45,17); spark(136,47,17)
                heart(63,69,16,rose,0.35); heart(117,66,15,peach,-0.35)
            }
        } else if promoted {
            let text = "Lv.\(level)"
            let font = NSFont.systemFont(ofSize: 15, weight: .heavy)
            let width = (text as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
            let l = piece(90, 52, width + 42, 30)
            l.name = "badge"
            paint(l, CGPath(roundedRect: l.bounds, cornerWidth: 15, cornerHeight: 15, transform: nil),
                  NSColor(srgbRed: 0.76, green: 0.18, blue: 0.32, alpha: 1), 2)
            let title = CATextLayer()
            title.contentsScale = scale
            title.frame = CGRect(x: 30, y: 5.5, width: width + 2, height: 19)
            title.string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white])
            l.addSublayer(title)
            // Its highlight, heart and text must move in the same coordinate space.
            heart(17, 15, 17, yellow, 0.06, in:l)
            if !calm {
                if level >= 5 { spark(62, 86, 12); spark(118, 18, 12) }
                else { spark(28, 52, 15); spark(152, 37, 14) }
                if level < 5 { heart(62, 80, 14, rose, 0.26); heart(89, 85, 19, pink); heart(118, 80, 15, peach, -0.26) }
            }
        } else {
            heart(level == 1 || calm ? 90 : 82, 47, 23, pink, 0.17, role:"main")
            if !calm {
                if level >= 2 { heart(103, 61, 15, rose, -0.2) }
                if level >= 3 { spark(60, 61, 12); spark(102, 36, 9) }
                if level >= 4 { paw(125, 45) }
            }
        }
        return scene
    }
}
