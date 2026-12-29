import SwiftUI
import Combine

/// Only the visible, hovered or performing portrait owns a display link.
struct JoyPortrait: NSViewRepresentable {
    let model: Model
    let style: Style
    let watching: Bool
    final class Host: NSView {
        private let cat = CatView(frame:.zero)
        private let anim = Animator()
        private var link: CADisplayLink?, observation: AnyCancellable?
        private var previous = 0.0, watching = false
        private var motion = PortraitMotion()
        private var style: Style?
        private var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

        override init(frame:NSRect) {
            super.init(frame:frame)
            wantsLayer = true; layer?.masksToBounds = true
            addSubview(cat)
            anim.heading = -2.2; anim.seek(0)
        }
        required init?(coder:NSCoder) { fatalError() }
        override func hitTest(_ point:NSPoint) -> NSView? { nil }
        func observe(_ model:Model) {
            observation = model.portraitGesture.sink { [weak self] in self?.play($0) }
        }
        func update(_ s:Style, watching next:Bool) {
            if style != s { stop(); style = s; needsLayout = true }
            watching = next
            if watching && !reduced { animate() }
        }
        override func layout() {
            super.layout()
            guard let style, bounds.width > 4 else { return }
            let k: CGFloat = style.animal == .bunny ? 0.53 : (style.animal == .picture ? 0.81 : 0.65)
            cat.frame = CGRect(x:bounds.midX - 120*k, y:15 - 58*k, width:240*k, height:220*k)
            if link == nil { cat.render(anim, style) }
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { stop() }
            else { needsLayout = true; if watching && !reduced { animate() } }
        }
        func stop() {
            link?.invalidate(); link = nil; previous = 0
            motion = PortraitMotion(); anim.seek(0)
        }
        private func play(_ gesture: JoyKind?) {
            guard let style, window != nil else { return }
            if reduced { stop(); cat.render(anim,style); return }
            motion.play(gesture)
            if gesture != nil || motion.busy { animate() }
        }
        private func animate() {
            guard link == nil, window != nil else { return }
            let l = displayLink(target:self,selector:#selector(frame(_:)))
            previous = CACurrentMediaTime()
            link = l; l.add(to:.main, forMode:.common)
        }
        @objc private func frame(_ l:CADisplayLink) {
            guard let style, let window, window.isVisible else { stop(); return }
            if reduced { stop(); cat.render(anim,style); return }
            let dt = Float(min(0.06,max(1/240.0,l.timestamp-previous)))
            previous = l.timestamp
            let hz = Float(min(window.screen?.maximumFramesPerSecond ?? 60,
                                 motion.acting ? (ProcessInfo.processInfo.isLowPowerModeEnabled ? 60 : 120) : 30))
            if l.preferredFrameRateRange.preferred != hz {
                l.preferredFrameRateRange = CAFrameRateRange(minimum:min(30,hz),maximum:hz,preferred:hz)
            }
            var target:SIMD2<Float>?
            if watching {
                let point = convert(window.mouseLocationOutsideOfEventStream,from:nil)
                target = SIMD2(Float(max(-1,min(1,(point.x-bounds.midX)/max(1,bounds.midX)))),
                               Float(max(-1,min(1,(point.y-bounds.midY)/max(1,bounds.midY)))))
            }
            anim.step(dt)
            let joy = motion.sample(dt:dt,target:target,base:anim.pose,heading:anim.heading,eyes:anim.eyes)
            if !motion.busy && !watching { stop(); cat.render(anim,style) }
            else { cat.render(anim,style,joy:joy) }
        }
    }
    func makeNSView(context: Context) -> Host {
        let v = Host(frame:CGRect(x:0,y:0,width:104,height:100))
        v.observe(model); v.update(style,watching:watching)
        return v
    }
    func updateNSView(_ v: Host, context: Context) { v.update(style,watching:watching) }
    static func dismantleNSView(_ v: Host, coordinator: ()) { v.stop() }
}
