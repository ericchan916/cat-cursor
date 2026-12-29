import AppKit
import CoreAudio
import QuartzCore

/// Hides the real arrow system-wide. A background app needs this window-server property for the hide to stick.
enum SystemPointer {
    private typealias Conn = @convention(c) () -> Int32
    private typealias SetProp = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    private static var hidden = 0
    private static let ready: Bool = {
        let h = dlopen(nil, RTLD_NOW)
        guard let a = dlsym(h, "_CGSDefaultConnection") ?? dlsym(h, "CGSMainConnectionID"), let b = dlsym(h, "CGSSetConnectionProperty") else { return false }
        let c = unsafeBitCast(a, to: Conn.self)()
        return unsafeBitCast(b, to: SetProp.self)(c, c, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
    }()
    private static let isVisible: (@convention(c) () -> UInt32)? = dlsym(dlopen(nil, RTLD_NOW), "CGCursorIsVisible").map { unsafeBitCast($0, to: (@convention(c) () -> UInt32).self) }
    static var visible: Bool { (isVisible?() ?? 1) != 0 }

    static func hide() {
        guard ready else { return }
        if hidden == 0 { if CGDisplayHideCursor(CGMainDisplayID()) == .success { hidden = 1 } }
        else if visible {       // macOS brings the arrow back when apps activate: release our hide and take it again
            CGDisplayShowCursor(CGMainDisplayID()); CGDisplayHideCursor(CGMainDisplayID())
        }
    }
    static func show() { if hidden > 0 { CGDisplayShowCursor(CGMainDisplayID()); hidden = 0 } }
}

enum SystemVolume {
    static func read() -> Float? {
        var dev = AudioDeviceID(0), n = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &dev) == noErr else { return nil }
        var v = Float32(0); n = 4
        a = AudioObjectPropertyAddress(mSelector: AudioObjectPropertySelector(0x766D7663) /* 'vmvc' main volume */, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(dev, &a, 0, nil, &n, &v) == noErr else { return nil }
        var mute = UInt32(0); n = 4
        a.mSelector = kAudioDevicePropertyMute
        if AudioObjectGetPropertyData(dev, &a, 0, nil, &n, &mute) == noErr, mute == 1 { return 0 }
        return v
    }
}

func overlayWindow(_ size: CGSize, level: Int) -> NSWindow {
    let w = NSPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.ignoresMouseEvents = true; w.hidesOnDeactivate = false; w.isReleasedWhenClosed = false
    w.level = NSWindow.Level(level); w.animationBehavior = .none
    w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    return w
}

final class Overlay: NSObject {
    let follower = Follower()
    private var affinityInput = AffinityInput()
    var joy = JoyMotion()
    var temper = Temper()
    var onPrompt: ((Bool) -> Void)?
    var onInput: ((MouseSample) -> Void)?
    private var checkAfter = 0.0
    func resetReactions() { joy = JoyMotion(); temper = Temper(); power.hide() }
    var onGesture: ((JoyCue?) -> Void)?
    private var pollInFlight = false, pollEpoch = 0
    private var lastFrame: CGRect?, lastDot: CGPoint?
    private var activeRate: Float = 60
    private var reducedMotion = false
    var menuFrame: CGRect?
    var overControls: ((CGPoint) -> Bool)?
    private var ignoreThrough = 0.0
    func ignoreControlClick() { ignoreThrough = CACurrentMediaTime() + 0.12 }
    private let cat = CatView(frame: .zero)
    private let win = overlayWindow(CGSize(width: 100, height: 100), level: 2001)
    private let dotWin = overlayWindow(CGSize(width: 96, height: 96), level: 2002)
    private let dot = CALayer(), glyph = CALayer()
    private var link: CADisplayLink?, before: CFTimeInterval = 0, slow: Double = 0, tick = 0
    private var counts = SIMD3<UInt32>(repeating:0), keys: UInt32 = 0, typingHidden = false, fade: CGFloat = 1
    private var scroll: CGFloat = 0, monitors: [Any] = [], volume: Float?, volumeEvent: Float?, busyUntil: CFTimeInterval = 0, menuOpen = false, observers: [NSObjectProtocol] = []
    private var arrowSig = "", glyphSig = ""
    let yarn = Yarn(), power = PowerLayer()
    /// Self-test only: replaces the real mouse.
    var script: ((Double) -> MouseSample?)?
    private var scriptT = 0.0
    private(set) var running = false
    var model: Model!

    override init() {
        super.init()
        win.contentView = cat
        let v = NSView(); v.wantsLayer = true; dotWin.contentView = v
        dot.bounds = CGRect(x: 0, y: 0, width: 9, height: 9); dot.cornerRadius = 4.5; dot.position = CGPoint(x: 48, y: 48)
        dot.borderWidth = 1.5; dot.borderColor = NSColor.white.cgColor; dot.backgroundColor = NSColor(white: 0.25, alpha: 0.95).cgColor
        dot.shadowOpacity = 0.3; dot.shadowRadius = 1.5; dot.shadowOffset = .zero
        v.layer!.addSublayer(dot); v.layer!.addSublayer(glyph)
    }

    func start() {
        guard !running else { return }
        running = true; before = 0; affinityInput = AffinityInput(); scroll = 0; ignoreControlClick()
        counts = readCounts(); keys = CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)
        volume = nil; volumeEvent = nil; menuOpen = false; slow = 0.21
        lastFrame = nil; lastDot = nil; fade = 1; typingHidden = false; tick = 0
        updateRate()
        yarn.onControl = { [weak self] in self?.ignoreControlClick() }
        arrowSig = Self.signature(NSCursor.arrow)
        follower.jump(to: CGPoint(x: NSEvent.mouseLocation.x + 60, y: NSEvent.mouseLocation.y + 30))
        win.orderFrontRegardless(); dotWin.orderFrontRegardless()
        let onScroll: (NSEvent) -> Void = { [weak self] e in self?.scroll += e.scrollingDeltaY == 0 ? e.scrollingDeltaX : e.scrollingDeltaY }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel, handler: onScroll) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { onScroll($0); return $0 }) { monitors.append(l) }
        let nc = NSWorkspace.shared.notificationCenter
        observers = [nc.addObserver(forName: NSWorkspace.willLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in self?.busyUntil = CACurrentMediaTime() + 12 },
                     nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in self?.busyUntil = min(self?.busyUntil ?? 0, CACurrentMediaTime() + 0.8) }]
        makeLink()
    }
    func stop() {
        guard running else { return }
        running = false; pollEpoch &+= 1; resetReactions(); link?.invalidate(); link = nil
        monitors.forEach(NSEvent.removeMonitor); monitors = []
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver); observers = []
        win.orderOut(nil); dotWin.orderOut(nil); power.hide(); yarn.remove(); SystemPointer.show()
    }
    private func makeLink() {
        link?.invalidate()
        link = win.displayLink(target: self, selector: #selector(frame(_:)))
        link?.add(to: .main, forMode: .common)       // .common keeps the cat alive while menus are open
    }

    private func readCounts() -> SIMD3<UInt32> {
        SIMD3(CGEventSource.counterForEventType(.combinedSessionState,eventType:.leftMouseDown),
              CGEventSource.counterForEventType(.combinedSessionState,eventType:.rightMouseDown),
              CGEventSource.counterForEventType(.combinedSessionState,eventType:.otherMouseDown))
    }
    private static func signature(_ c: NSCursor) -> String { "\(c.image.size)\(c.hotSpot)" }

    private func sample() -> MouseSample {
        var m = MouseSample(); m.p = NSEvent.mouseLocation
        let b = NSEvent.pressedMouseButtons; m.left = b & 1 != 0; m.right = b & 2 != 0; m.other = b & 4 != 0
        let c = readCounts()
        m.leftClicks = Int(c[0] &- counts[0]); m.rightClicks = Int(c[1] &- counts[1]); m.otherClicks = Int(c[2] &- counts[2]); counts = c
        m.scroll = scroll; scroll = 0; m.volume = volumeEvent; volumeEvent = nil
        m.busy = CACurrentMediaTime() < busyUntil; m.small = menuOpen
        let keyCount = CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)
        m.typed = keyCount != keys; keys = keyCount
        return m
    }

    private func updateRate() {
        reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let maximum = Float(win.screen?.maximumFramesPerSecond ?? 60)
        activeRate = min(max(60, maximum), ProcessInfo.processInfo.isLowPowerModeEnabled || reducedMotion ? 60 : 120)
    }

    private func slowPoll() {
        updateRate()
        // Query the window server and CoreAudio off the display-link thread. Never queue up
        // multiple queries. A stale result from before a restart must not trigger a meow.
        if !pollInFlight {
            pollInFlight = true
            let epoch = pollEpoch
            DispatchQueue.global(qos:.utility).async { [weak self] in
                let v = SystemVolume.read()
                let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
                let menu = list.contains { ($0[kCGWindowLayer as String] as? Int) == 101 }
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.pollInFlight = false
                    guard self.running, self.pollEpoch == epoch else { return }
                    if let v {
                        if let old = self.volume, abs(old - v) > 0.004 { self.volumeEvent = v }
                        self.volume = v
                    }
                    self.menuOpen = menu
                }
            }
        }
        // Only the arrow is replaced. Text, hand and resize pointers carry meaning, so show those as they are.
        if model.showDot, let c = NSCursor.currentSystem {
            let sig = Self.signature(c)
            if sig != glyphSig {
                glyphSig = sig
                CATransaction.begin(); CATransaction.setDisableActions(true)
                if sig == arrowSig { glyph.isHidden = true; dot.isHidden = false }
                else {
                    var r = CGRect(origin: .zero, size: c.image.size)
                    glyph.contents = c.image.cgImage(forProposedRect: &r, context: nil, hints: [.ctm: NSAffineTransform(transform: AffineTransform(scale: 2))])
                    glyph.frame = CGRect(x: 48 - c.hotSpot.x, y: 48 - (c.image.size.height - c.hotSpot.y), width: c.image.size.width, height: c.image.size.height)
                    glyph.isHidden = false; dot.isHidden = true
                }
                CATransaction.commit()
            }
        }
    }

    @objc private func frame(_ l: CADisplayLink) {
        let now = l.timestamp, dt = before == 0 ? 1 / 60.0 : min(0.09, max(1 / 240.0, now - before)); before = now
        tick += 1; slow += dt
        if slow > 0.2 { slow = 0; if script == nil { slowPoll() } }
        var m: MouseSample
        if let s = script { scriptT += dt; guard let x = s(scriptT) else { NSApp.terminate(nil); return }; m = x } else { m = sample() }

        if model.hidePointer, script == nil { if tick % 6 == 0 { SystemPointer.hide() } } else { SystemPointer.show() }
        let k = CGFloat(model.size) / 100
        follower.size = k; follower.allowSleep = model.naps; follower.toy = model.toy
        let wasP = follower.pos
        follower.step(dt, m)
        if script == nil {
            if let c = follower.cue { model.sound(c) }
            let relevant = m.leftClicks > 0 || m.rightClicks > 0 || m.otherClicks > 0 || m.scroll != 0 || follower.cue != nil
            let ignored = yarn.isHeld || now < ignoreThrough || (relevant && overControls?(m.p) == true)
            for event in affinityInput.sample(m, cue: follower.cue, action: follower.anim.act, ignored: ignored, dt: dt) {
                let huff = event == .click && model.moods && temper.tap(at:now,portrait:false,count:affinityInput.clickCount)
                model.reward(event)
                if huff { joy.request(.click,level:1,promoted:false,remark:.tired) }
            }
        }

        // Step aside while typing, like the normal pointer does.
        if m.typed, model.hideTyping, script == nil, follower.idle > 0.3 { typingHidden = true }
        if follower.idle < 0.05 || follower.calm > 30 && follower.anim.act == .play { typingHidden = false }      // the typing is long over: come back and play
        if !model.hideTyping { typingHidden = false }
        if script == nil {
            onInput?(m)
            if now >= checkAfter {
                checkAfter = now + 1
                let safe = follower.calm > 0.65 && follower.calm < 45 && !typingHidden && !joy.busy
                    && !m.left && !m.right && !m.other && !m.busy && menuFrame == nil && !yarn.moving
                    && [.sit,.idle].contains(follower.anim.act)
                let greet = model.moods && temper.returned(at:Date.timeIntervalSinceReferenceDate,
                        active:follower.calm < 2,safe:safe)
                if greet { joy.request(.pet,level:1,promoted:false,remark:.welcome) }
                onPrompt?(safe && !greet)
            }
        }
        let animation = joy.step(dt,m,follower.anim,reduced:reducedMotion)
        if let cue = joy.began { onGesture?(cue) }
        else if joy.interrupted { onGesture?(nil) }
        // Over the portrait and meter, let the large portrait do the trick alone. Always
        // retain the actual pointer marker, including when the user has disabled the dot.
        let overPortrait = menuFrame.map { r in
            r.contains(m.p) && m.p.y >= r.maxY - 211 && (m.p.y < r.maxY - 151 || m.p.x >= r.midX + 14)
        } ?? false
        let stepAside = overPortrait && (!model.hidePointer || model.showDot)
        let target: CGFloat = typingHidden || stepAside ? 0 : 1
        fade += (target - fade) * CGFloat(1 - exp(-(typingHidden ? 10 : 32) * dt))
        if abs(target - fade) < 0.003 { fade = target }
        let alpha = fade * CGFloat(model.opacity)
        // Keep the window display link live while the content is hidden.
        let windowAlpha = max(0.01,alpha)
        if win.alphaValue != windowAlpha { win.alphaValue = windowAlpha }
        if cat.isHidden != (alpha == 0) { cat.isHidden = alpha == 0 }

        let q = k * (follower.shrink < 0.995 ? follower.shrink : 1)
        let style = model.current
        if alpha > 0 {
            let pixel = win.backingScaleFactor
            func align(_ value: CGFloat) -> CGFloat { (value * pixel).rounded() / pixel }
            let rect = CGRect(x:align(follower.pos.x - CGFloat(originU.x) * q), y:align(follower.pos.y - CGFloat(originU.y) * q),
                              width:align(CGFloat(canvasW) * q), height:align(CGFloat(canvasH) * q))
            if lastFrame?.size != rect.size { win.setFrame(rect, display:false) }
            else if lastFrame?.origin != rect.origin { win.setFrameOrigin(rect.origin) }
            lastFrame = rect
            cat.render(follower.anim,style,joy:animation)
        }
        power.step(dt,style,follower,k:q,alpha:alpha)

        let showDot = model.showDot && model.hidePointer && !typingHidden
        let dotAlpha: CGFloat = showDot ? 1 : 0
        if dotWin.alphaValue != dotAlpha { dotWin.alphaValue = dotAlpha }
        if showDot, lastDot != m.p {
            dotWin.setFrameOrigin(CGPoint(x:m.p.x - 48, y:m.p.y - 48)); lastDot = m.p
        }
        let threw = yarn.step(dt, pointer: m.p, held: m.left, catDrag: false)
        if threw && script == nil { model.reward(.yarn) }

        // Napping costs next to nothing: drop the frame rate when little is happening.
        let quiet = !joy.busy && (alpha == 0 || follower.idle > 1.5) && hypot(follower.pos.x - wasP.x, follower.pos.y - wasP.y) < 0.05 && !yarn.moving && !power.showing && follower.anim.act != .play
        let want: Float = quiet ? (follower.anim.act == .sleep && follower.idle > 45 ? 15 : 30) : activeRate
        if l.preferredFrameRateRange.preferred != want {
            l.preferredFrameRateRange = CAFrameRateRange(minimum:quiet ? 15 : 30, maximum:want, preferred:want)
        }
    }

    var windowNumber: Int { win.windowNumber }
}

/// A ball of yarn that lives on the screen. Drag it, throw it, or let the cat bump into it.
final class Yarn: NSObject {
    private var win: NSWindow?, view: YarnView?
    private var c = CGPoint.zero, v = CGVector.zero, spin: CGFloat = 0, grabbed = false, lastP = CGPoint.zero
    private let r: CGFloat = 17
    var moving: Bool { win != nil && (grabbed || hypot(v.dx, v.dy) > 3) }
    var present: Bool { win != nil }
    var isHeld: Bool { grabbed }
    var onControl: (() -> Void)?
    private var grabOrigin: CGPoint?, travelled = false

    func toss(from p: CGPoint) {
        if win == nil {
            let w = overlayWindow(CGSize(width: 64, height: 64), level: 2000); w.ignoresMouseEvents = false
            let y = YarnView(frame: CGRect(x: 0, y: 0, width: 64, height: 64)); y.owner = self
            w.contentView = y; win = w; view = y
        }
        c = CGPoint(x: p.x, y: p.y); v = CGVector(dx: .random(in: 380...620) * (Bool.random() ? 1 : -1), dy: .random(in: -300...300))
        win?.orderFrontRegardless(); place()
    }
    func remove() { win?.orderOut(nil); win = nil; view = nil; grabbed = false; grabOrigin = nil; travelled = false }
    func recolor() { view?.needsDisplay = true }
    func grab() { grabbed = true; grabOrigin = NSEvent.mouseLocation; lastP = grabOrigin ?? c; travelled = false; v = .zero }
    private func place() { win?.setFrameOrigin(CGPoint(x: c.x - 32, y: c.y - 32)) }

    @discardableResult
    func step(_ dt: Double, pointer p: CGPoint, held: Bool, catDrag: Bool) -> Bool {
        guard win != nil else { return false }
        var threw = false
        let d = CGFloat(dt), pv = CGVector(dx: (p.x - lastP.x) / d, dy: (p.y - lastP.y) / d); lastP = p
        if grabbed {
            // A flick can start and end between two display ticks. Sample the release too.
            if held || pv.dx != 0 || pv.dy != 0 {
                if let from = grabOrigin, hypot(p.x-from.x,p.y-from.y) > 12 { travelled = true }
                let blend = CGFloat(1 - exp(-26 * dt))
                v.dx += (pv.dx - v.dx) * blend; v.dy += (pv.dy - v.dy) * blend
                spin -= (p.x - c.x) / r; c = p
            }
            if !held {
                grabbed = false; grabOrigin = nil
                let s = hypot(v.dx, v.dy)
                threw = travelled && s > 120
                if s > 1600 { v.dx *= 1600 / s; v.dy *= 1600 / s }
            }
        } else {
            let ox = c.x - p.x, oy = c.y - p.y, dd = hypot(ox, oy), sp = hypot(pv.dx, pv.dy)
            if !held, dd < r + 4, sp > 420 { let n = max(dd, 1), push = min(700, sp * 0.45); v = CGVector(dx: ox / n * push * 0.4 + pv.dx / sp * push, dy: oy / n * push * 0.4 + pv.dy / sp * push) }
            c.x += v.dx * d; c.y += v.dy * d; spin -= v.dx * d / r
            let f = CGFloat(exp(-1.5 * dt)); v.dx *= f; v.dy *= f
            if hypot(v.dx, v.dy) < 3 { v = .zero }
            let scr = (NSScreen.screens.first { $0.frame.contains(c) } ?? NSScreen.screens.min { a, b in hypot(a.frame.midX - c.x, a.frame.midY - c.y) < hypot(b.frame.midX - c.x, b.frame.midY - c.y) })?.visibleFrame ?? .zero
            let b = scr.insetBy(dx: r, dy: r)
            if c.x < b.minX { c.x = b.minX; v.dx = abs(v.dx) * 0.7 }; if c.x > b.maxX { c.x = b.maxX; v.dx = -abs(v.dx) * 0.7 }
            if c.y < b.minY { c.y = b.minY; v.dy = abs(v.dy) * 0.7 }; if c.y > b.maxY { c.y = b.maxY; v.dy = -abs(v.dy) * 0.7 }
        }
        if moving { place(); view?.spin = spin; view?.needsDisplay = true }
        return threw
    }
}

final class YarnView: NSView {
    weak var owner: Yarn?
    var spin: CGFloat = 0
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func hitTest(_ p: NSPoint) -> NSView? { hypot(p.x - 32, p.y - 32) < 20 ? self : nil }
    override func mouseDown(with e: NSEvent) { owner?.grab() }
    override func rightMouseDown(with e: NSEvent) { owner?.onControl?(); owner?.remove() }
    override func draw(_ d: NSRect) {
        let c = NSGraphicsContext.current!.cgContext, r: CGFloat = 16, gold = NSColor(hex: Look.now.accentHex).cgColor, dark = NSColor(hex: Look.now == .yarn ? "8E2239" : "B98A1E").cgColor
        c.setFillColor(NSColor(white: 0, alpha: 0.14).cgColor); c.fillEllipse(in: CGRect(x: 20, y: 11, width: 34, height: 11))
        let tail = CGMutablePath(); tail.move(to: CGPoint(x: 38, y: 18)); tail.addCurve(to: CGPoint(x: 61, y: 15), control1: CGPoint(x: 48, y: 8), control2: CGPoint(x: 52, y: 22))
        c.setLineCap(.round)
        c.addPath(tail); c.setStrokeColor(.white); c.setLineWidth(4.6); c.strokePath()
        c.setFillColor(.white); c.fillEllipse(in: CGRect(x: 32 - r - 1.8, y: 32 - r - 1.8, width: 2 * r + 3.6, height: 2 * r + 3.6))
        c.addPath(tail); c.setStrokeColor(gold); c.setLineWidth(2); c.strokePath()
        c.translateBy(x: 32, y: 32); c.rotate(by: spin)
        c.addEllipse(in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)); c.clip(); c.setFillColor(gold); c.fill(CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
        c.setStrokeColor(dark); c.setLineWidth(1.1)
        for (g, n) in [(0.5, 5), (-1.0, 4), (2.2, 4)] as [(CGFloat, Int)] {
            c.saveGState(); c.rotate(by: g)
            for i in 0..<n { let y = 3 + CGFloat(i) * 3.2; c.move(to: CGPoint(x: -r, y: y - 5)); c.addQuadCurve(to: CGPoint(x: r * 0.7, y: y - 3), control: CGPoint(x: 0, y: y + 7)); c.strokePath() }
            c.restoreGState()
        }
    }
}
