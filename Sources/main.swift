import AppKit
import Carbon.HIToolbox
import SwiftUI

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = Model()
    private var reactions: AffinityEffects!
    private var bubble: CareBubble!
    private let schedule = CareSchedule(defaults:LocalProfile.settings)
    var overlay: Overlay!, item: NSStatusItem!, window: NSWindow?, panel: MenuPanel?
    private var hotKey: EventHotKeyRef?, iconWork: DispatchWorkItem?

    func applicationDidFinishLaunching(_ n: Notification) {
        let me = Bundle.main.bundleIdentifier ?? ""
        if LocalProfile.sandbox == nil, !me.isEmpty, NSRunningApplication.runningApplications(withBundleIdentifier: me).count > 1 { NSApp.terminate(nil); return }
        overlay = Overlay(); overlay.model = model
        reactions = AffinityEffects()
        bubble = CareBubble()
        installReminders()
        overlay.overControls = { [weak self] point in
            guard let self else { return false }
            if let panel = self.panel, panel.isVisible, panel.frame.contains(point) { return true }
            if let win = self.window, win.isVisible, win.isKeyWindow, win.frame.contains(point) { return true }
            return self.item.button?.window?.frame.contains(point) == true
        }
        model.onAffinity = { [weak self] event, level, promoted in
            guard let self, self.overlay.running else { return }
            if event == .pet && !promoted && self.model.moods &&
                self.overlay.follower.anim.act != .purr &&
                self.overlay.temper.continuingBurst(at:CACurrentMediaTime(),pouting:self.overlay.joy.pouting) { return }
            if event == .pet && !promoted && self.model.moods &&
                (self.overlay.temper.forgive(at:CACurrentMediaTime()) || self.overlay.joy.pouting) {
                self.bubble.hide()
                self.overlay.joy.request(.pet,level:level,promoted:false,remark:.forgive)
            } else if event == .pet && !promoted && self.overlay.follower.anim.act == .purr {
                // A real shake already has its own full-body animation.
                self.reactions.show(event, level:level, promoted:false,
                                    at:self.overlay.follower.pos, size:self.model.size * self.overlay.follower.shrink)
            } else {
                let tired = event == .pet && !promoted && self.model.moods &&
                    self.overlay.temper.tap(at:CACurrentMediaTime(),portrait:true)
                self.overlay.joy.request(event,level:level,promoted:promoted,remark:tired ? .tired : nil)
            }
        }
        model.onPreview = { [weak self] in
            guard let self, self.overlay.running else { return }
            let level = self.model.affinity.status(for:self.model.current.id).level
            self.overlay.ignoreControlClick()
            self.overlay.joy.request(.pet, level:level, promoted:false, preview:true)
        }
        overlay.onGesture = { [weak self] cue in
            guard let self else { return }
            self.bubble.hide()
            guard let cue else { self.reactions.hide(); self.model.portraitGesture.send(nil); return }
            self.model.portraitGesture.send(cue.kind)
            if let remark = cue.remark {
                self.reactions.hide(); self.say(remark)
                return
            }
            let wide = self.overlay.menuFrame != nil &&
                (self.model.current.title as NSString).size(withAttributes:[.font:NSFont.boldSystemFont(ofSize:19)]).width > 51
            self.reactions.show(cue.event, level:cue.level, promoted:cue.festive,
                                at:self.overlay.follower.pos, size:self.model.size * self.overlay.follower.shrink,
                                preview:cue.preview, menu:self.overlay.menuFrame, pattern:cue.effectPattern,wideTitle:wide)
        }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self; item.button?.action = #selector(openMenu); item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        model.onToggle = { [weak self] on in if on { self?.overlay.start() } else { self?.model.portraitGesture.send(nil); self?.reactions.hide(); self?.bubble.hide(); self?.overlay.stop() } }
        model.onStyle = { [weak self] in self?.bubble.hide(); self?.overlay.resetReactions(); self?.model.portraitGesture.send(nil); self?.reactions.hide(); self?.refreshIcons() }
        model.onLook = { [weak self] in guard let self else { return }; self.refreshIcons(); self.window?.backgroundColor = NSColor(hex: self.model.look.pageHex); self.overlay.yarn.recolor() }
        model.onLanguage = { [weak self] in self?.buildMainMenu() }
        refreshIcons(); registerHotKey(); buildMainMenu()
        if CommandLine.arguments.contains("--selftest") { SelfTest.run(overlay, model) ; return }
        if let i = CommandLine.arguments.firstIndex(of: "--film") { openStudio(); SelfTest.film(self, CommandLine.arguments[i + 1]); return }
        #if AFFINITY_TESTS
        if args.contains("--check-trails"), LocalProfile.sandbox != nil { checkTrails(self); return }
        if args.contains("--check-cadence"), LocalProfile.sandbox != nil { checkCadence(self); return }
        if args.contains("--check-affinity-live"), LocalProfile.sandbox != nil { checkLiveMenu(self); return }
        if args.contains("--check-affinity"), LocalProfile.sandbox != nil { runAffinityChecks(self); return }
        #endif
        if model.enabled && !args.contains("--menutest") { overlay.start() }
        let login = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !login, !CommandLine.arguments.contains("--background") {
            if !args.contains("--show-menu") { openStudio() }
            else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                    guard let self, self.panel == nil else { return }
                    self.openMenu()
                }
            }
        }
        if let i = CommandLine.arguments.firstIndex(of: "--snapstudio"), CommandLine.arguments.count > i + 1 {
            let p = CommandLine.arguments[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { SelfTest.snap(self.window!.windowNumber, p); print("arrow visible:", SystemPointer.visible); NSApp.terminate(nil) }
        }
        if let i = CommandLine.arguments.firstIndex(of: "--menutest"), CommandLine.arguments.count > i + 1 {
            let p = CommandLine.arguments[i + 1], b = item.button!; var ok = true
            func check(_ n: String, _ v: Bool, _ more: Any = "") { ok = ok && v; print(v ? "PASS" : "FAIL", n, more) }
            func after(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
            after(1.2) { b.performClick(nil); after(0.8) {
                let f = self.panel?.frame ?? .zero, s = MenuPanel.screen(f); check("a click opens the menu", self.panel?.isVisible == true && self.panel?.isKeyWindow == true)
                check("it is on the screen, under the menu bar", f.minX >= s.minX - 18 && f.maxX <= s.maxX + 18 && f.minY >= s.minY && f.maxY <= s.maxY + 18, "\(f) in \(s)")
                if let w = self.panel { SelfTest.snap(w.windowNumber, p) }
                b.performClick(nil); check("a second click closes it", self.panel == nil)
                b.performClick(nil); self.panel?.cancelOperation(nil); check("Escape closes it", self.panel == nil); exit(ok ? 0 : 1)
            } }
        }
    }
    @MainActor private func say(_ remark:Remark) {
        let defaults = LocalProfile.settings
        let key = "mood.line." + remark.rawValue
        let index = max(0,defaults.integer(forKey:key)) % 4
        defaults.set((index + 1) % 4,forKey:key)
        let text = L("care." + remark.rawValue + "." + String(index))
        let icon: String
        switch remark {
        case .tired: icon = "pawprint.fill"
        case .sulk: icon = "cloud.fill"
        case .forgive: icon = "heart.fill"
        case .welcome: icon = "sun.max.fill"
        }
        bubble.show(text,symbol:icon,near:overlay.follower.pos,size:model.size,look:model.look,
                    menu:overlay.menuFrame,prompt:"mood",duration:remark == .sulk ? 2.5 : 3.2)
        if remark == .tired {
            overlay.temper.sulk(at:CACurrentMediaTime())
            bubble.then(1.65) { [weak self] in self?.say(.sulk) }
        }
    }
    @MainActor private func notify(_ kind:CareKind, preview:Bool) {
        let symbol = kind == .water ? "drop.fill" : (kind == .rest ? "cup.and.saucer.fill" : "moon.stars.fill")
        bubble.show(schedule.line(kind,preview:preview),symbol:symbol,near:overlay.follower.pos,size:model.size,
                    look:model.look,menu:overlay.menuFrame,prompt:kind.rawValue)
    }
    @MainActor private func installReminders() {
        overlay.onInput = { [weak self] m in self?.bubble.moved(m) }
        overlay.onPrompt = { [weak self] safe in
            guard let self else { return }
            let ok = safe && self.bubble.panel == nil && self.window?.isKeyWindow != true &&
                NSWorkspace.shared.frontmostApplication != nil
            if let kind = self.schedule.due(now:Date(),active:self.overlay.follower.calm < 4,
                                            enabled:self.model.reminders,canShow:ok && self.overlay.follower.calm < 4) {
                self.notify(kind,preview:false)
            }
        }
        model.onCareMuted = { [weak self] keys in
            guard let self else { return }
            if let visible = self.bubble.prompt, keys.contains(visible) { self.bubble.hide() }
            guard keys.contains("mood") else { return }
            self.overlay.temper.mute()
            if self.overlay.joy.cancelRemarks() { self.model.portraitGesture.send(nil) }
        }
        model.onCarePreview = { [weak self] kind in
            guard let self, self.overlay.running else { return }
            self.overlay.ignoreControlClick()
            if let kind { self.notify(kind,preview:true) }
            else { self.overlay.joy.request(.pet,level:1,promoted:false,remark:.tired) }
        }
    }
    func applicationWillTerminate(_ n: Notification) { bubble?.hide(); reactions?.hide(); model.affinity.flush(); model.save(); overlay?.stop() }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows f: Bool) -> Bool { openStudio(); return true }

    /// The menu bar and Dock icons follow the chosen style.
    private func refreshIcons() {
        iconWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let s = self.model.current
            if let i = Still.head(s, px: 66) { let g = NSImage(cgImage: i, size: NSSize(width: 22, height: 22)); g.accessibilityDescription = "Cat Cursor"; self.item.button?.image = g }
            if let i = Still.appIcon(s, px: 512) { NSApp.applicationIconImage = NSImage(cgImage: i, size: NSSize(width: 256, height: 256)) }
        }
        iconWork = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: w)
    }

    /// Our own menu, drawn in Play.swift.
    @objc func openMenu() {
        overlay.ignoreControlClick()
        if let p = panel { p.close(); return }
        guard let b = item.button else { return }
        let v = CatMenu(model: model, yarnOut: overlay.yarn.present, throwYarn: { [weak self] in self?.panel?.close(); self?.yarn() }, customize: { [weak self] in self?.panel?.close(); self?.openStudio() }, quit: { NSApp.terminate(nil) })
        let p = MenuPanel(v, under: b) { [weak self] in self?.panel = nil; self?.overlay.menuFrame = nil; MainActor.assumeIsolated { self?.reactions.hide(); self?.bubble.hide() }; self?.item.button?.highlight(false) }
        panel = p; overlay.menuFrame = p.frame; p.makeKeyAndOrderFront(nil); DispatchQueue.main.async { p.makeFirstResponder(nil); b.highlight(self.panel != nil) }      // no ring around the first slider until Tab is pressed
    }
    @objc func toggle() { model.enabled.toggle() }
    @objc func yarn() {
        guard model.enabled else { return }
        overlay.ignoreControlClick()
        if overlay.yarn.present { overlay.yarn.remove() }
        else { overlay.yarn.toss(from: NSEvent.mouseLocation); model.reward(.yarn) }
    }

    @objc func openStudio() {
        if window == nil {
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 940, height: 730), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Cat Cursor"; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isReleasedWhenClosed = false; w.delegate = self
            w.backgroundColor = NSColor(hex: model.look.pageHex); w.contentView = NSHostingView(rootView: Studio(model: model)); w.center(); window = w
        }
        NSApp.setActivationPolicy(.regular); window?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    func windowWillClose(_ n: Notification) { model.save(); window?.contentView = nil; window = nil; NSApp.setActivationPolicy(.accessory) }

    private func buildMainMenu() {     // gives text fields copy/paste and the usual shortcuts
        let main = NSMenu(), a = NSMenuItem(), e = NSMenuItem(), w = NSMenuItem(); main.items = [a, e, w]
        let am = NSMenu(); am.addItem(withTitle: L("menu.hide"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"); am.addItem(withTitle: L("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); a.submenu = am
        let em = NSMenu(title: L("menu.edit")); for (t, s, k) in [("menu.undo", "undo:", "z"), ("menu.cut", "cut:", "x"), ("menu.copy", "copy:", "c"), ("menu.paste", "paste:", "v"), ("menu.selectAll", "selectAll:", "a")] { em.addItem(withTitle: L(t), action: Selector(s), keyEquivalent: k) }; e.submenu = em
        let wm = NSMenu(title: L("menu.window")); wm.addItem(withTitle: L("menu.close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"); wm.addItem(withTitle: L("menu.minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"); w.submenu = wm
        NSApp.mainMenu = main
    }
    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, p in Unmanaged<App>.fromOpaque(p!).takeUnretainedValue().toggle(); return noErr }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: 0x43415443, id: 1), GetApplicationEventTarget(), 0, &hotKey)
    }
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--sheet"), args.count > i + 1 { Still.sheet(args[i + 1]); exit(0) }
if let i = args.firstIndex(of: "--heroes"), args.count > i + 1 { Still.heroes(args[i + 1]); exit(0) }
if let i = args.firstIndex(of: "--toys"), args.count > i + 1 { Still.toys(args[i + 1]); exit(0) }
if let i = args.firstIndex(of: "--icon"), args.count > i + 2 { if let g = Still.appIcon(Style.builtins[0], px: Int(args[i + 1])!) { Still.png(g, args[i + 2]) }; exit(0) }
if let i = args.firstIndex(of: "--badges"), args.count > i + 1 { for s in Style.builtins { if let g = Still.badge(s, px: 144) { Still.png(g, "\(args[i + 1])/badge-\(s.id).png") }; for k in Look.allCases { if let g = Still.appIcon(s, px: 256, look: k) { Still.png(g, "\(args[i + 1])/icon-\(k.rawValue)-\(s.id).png") } }; if let g = Still.image(s, heading: -2.2, scale: 3) { Still.png(g, "\(args[i + 1])/\(s.id).png") } }; exit(0) }
if args.contains("--logictest") { exit(SelfTest.logic() ? 0 : 1) }
let app = NSApplication.shared
// A single overlay must own the system pointer. Test invocations stay isolated.
if LocalProfile.sandbox == nil, let other = NSRunningApplication.runningApplications(withBundleIdentifier: "local.catcursor").first {
    let alert = NSAlert()
    alert.messageText = "切换到 Cat Cursor 亲密版？"
    alert.informativeText = "原版正在运行。为避免屏幕上出现两个鼠标，切换时会正常退出原版。原版和它的存档都会保留。"
    alert.addButton(withTitle: "切换"); alert.addButton(withTitle: "取消")
    guard alert.runModal() == .alertFirstButtonReturn, other.terminate() else { exit(0) }
    let end = Date().addingTimeInterval(3)
    while !other.isTerminated && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    if !other.isTerminated { exit(0) }
}
let delegate = App()
app.delegate = delegate
if let i = args.firstIndex(of: "--langsheet"), args.count > i + 1 { SelfTest.langSheet(args[i + 1]); exit(0) }
app.setActivationPolicy(.accessory)
app.run()
