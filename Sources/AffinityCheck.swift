#if AFFINITY_TESTS
import SwiftUI
import AppKit

@MainActor
func runAffinityChecks(_ app: App) {
    let m = app.model
    let out = Store.folder
    m.language = "zh-Hans"; m.sounds = false
    let picked = m.custom.first { $0.name == "Mimi" }?.id ?? "calico"
    m.selected = picked
    // Isolated model checks. Native menu images are captured in checkLiveMenu.
    let now = Date()
    for i in 1...14 { m.affinity.earn(.pet, for: picked, now: now.addingTimeInterval(-Double(i)*7200)) }
    func check(_ test: @autoclosure ()->Bool, _ desc:String) {
        guard test() else { print("FAIL",desc); exit(1) }
        print("PASS",desc)
    }
    let screen = CGRect(x:-1680,y:-180,width:1680,height:1050)
    for side in [CGFloat(36),72,150] {
        for x in [screen.minX,screen.midX,screen.maxX] {
            for y in [screen.minY,screen.midY,screen.maxY] {
                let area = CGRect(x:x-side*0.53,y:y+side*0.35,width:side*1.06,height:side*0.65)
                let frame = CareBubble.place(size:CGSize(width:312,height:88),anchor:area,in:screen)
                precondition(screen.contains(frame) && !area.intersects(frame))
            }
        }
    }
    print("PASS 27 bubble edge cases")
    var raw = AffinityInput()
    let first = raw.sample(MouseSample(leftClicks: 1, scroll: 4), cue: .leftPaw, action: .leftPaw, ignored: false, dt: 1/60)
    check(first == [.click,.scroll], "wheel and button in the same frame")
    _ = raw.sample(MouseSample(left: true, leftClicks: 1), cue:.leftPaw, action:.leftPaw, ignored:false, dt:1/60)
    let drag = raw.sample(MouseSample(left:true), cue:nil, action:.drag, ignored:false, dt:1/60)
    let release = raw.sample(MouseSample(), cue:.purr, action:.purr, ignored:false, dt:1/60)
    check(drag == [.drag] && release.isEmpty,"no pet for a drag release")
    let start = m.affinity.status(for: picked).total
    check(start == 42, "fixture")
    var input = AffinityInput()
    let follower = Follower()
    let center = CGPoint(x:500, y:500)
    follower.jump(to:center)
    func step(_ sample:MouseSample, ignored:Bool=false){
        follower.step(1/60, sample)
        for event in input.sample(sample, cue:follower.cue, action:follower.anim.act, ignored: ignored, dt: 1/60) { m.reward(event) }
    }
    func points()->Int { m.affinity.status(for:m.current.id).total }
    for _ in 0..<180 { step(MouseSample(p:center)) }
    step(MouseSample(p:center, leftClicks:1), ignored:true)
    check(points()==42, "idle and app controls")
    step(MouseSample(p:center, leftClicks:1))
    step(MouseSample(p:center, rightClicks:1))
    check(points()==43, "single click and cooldown")
    step(MouseSample(p:center, left:true,leftClicks:1))
    for i in 1...100 { step(MouseSample(p:CGPoint(x:500+i, y:500),left:true)) }
    step(MouseSample(p:center))
    check(points()==45, "drag only once")
    for _ in 0..<60 { step(MouseSample(p:center,scroll:3)) }
    check(points()==46, "scroll")
    for i in 0..<150 { step(MouseSample(p:CGPoint(x:500+21*sin(Double(i)*0.32),y:500))) }
    check(points()==49, "gentle petting without sound")
    m.petFromMenu()
    check(points()==49, "portrait shares pet cooldown")
    m.reward(.yarn)
    check(points()==51, "throw yarn")
    m.selected="midnight"; check(points()==0,"separate profiles")
    m.petFromMenu(); check(points()==3, "portrait gesture")
    m.edit { $0.accessory = .santa }
    check(points()==3 && m.selected != "midnight", "customizing keeps score")
    m.selected=picked; check(points()==51, "switch back")
    m.affinity.flush()
    check(Affinity(folder:out).status(for:picked).total == 51,"relaunch")
    m.onToggle=nil
    m.enabled=false; m.petFromMenu(); m.reward(.scroll); check(points()==51, "off")
    m.enabled=true; m.selected="marmalade"
    for i in 1...33 { m.affinity.earn(.pet,for:m.selected,now:now.addingTimeInterval(-Double(i)*60)) }
    var promoted=false
    m.onAffinity = { event,level,new in promoted = event == .click && level==2 && new }
    m.reward(.click); check(promoted && points()==100, "promotion")
    for level in 1...5 {
        if let cg = AffinityEffects.preview(level:level,promoted:false) {
            Still.png(cg,out.appendingPathComponent("level-\(level).png").path)
        }
    }
    if let cg = AffinityEffects.preview(level:3,promoted:true) {
        Still.png(cg,out.appendingPathComponent("celebrate.png").path)
    }
    m.affinity.flush()
    exit(0)
}
#endif
#if AFFINITY_TESTS
@MainActor
func checkLiveMenu(_ app: App) {
    let model = app.model, fs = Store.folder
    model.language="zh-Hans"; model.sounds=false; model.size=58.65
    model.selected=model.custom.first { $0.name=="Mimi" }?.id ?? "calico"
    if model.current.name != "Mimi" { model.edit { $0.name = "Mimi" } }
    let now = Date()
    for i in (1...14).reversed() {
        model.affinity.earn(.pet,for:model.current.id,now:now.addingTimeInterval(-Double(i)*60))
    }
    let frame=NSScreen.main!.visibleFrame
    let p=CGPoint(x:frame.maxX-180, y:frame.maxY-230)
    var scripted = MouseSample(p:p)
    app.overlay.script = { _ in scripted }
    app.overlay.start()
    func after(_ delay:Double, _ f:@escaping @MainActor ()->Void) {
        DispatchQueue.main.asyncAfter(deadline:.now()+delay) { f() }
    }
    func snap(_ w:NSWindow, _ file:String) {
        SelfTest.snap(w.windowNumber, fs.appendingPathComponent(file + ".png").path)
    }
    func fx()->NSWindow? { NSApp.windows.first { $0.isVisible && $0.level.rawValue==2003 } }
    func click(_ x:Double, _ top:Double) {
        if app.panel == nil { app.openMenu(); RunLoop.main.run(until:Date().addingTimeInterval(0.15)) }
        guard let win=app.panel else { exit(19) }
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event=NSEvent.mouseEvent(with:kind,location:CGPoint(x:x,y:win.frame.height-top),modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:win.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!
            win.sendEvent(event)
        }
    }
    func checkCare(_ menu:NSWindow) {
        let total = model.affinity.status(for:model.current.id).total
        func message(_ name:String) {
            guard let w=NSApp.windows.first(where: {$0.isVisible && $0.level.rawValue==2004}),
                  w.ignoresMouseEvents, !w.frame.intersects(menu.frame.insetBy(dx:18,dy:18)),
                  w.screen?.visibleFrame.contains(w.frame) == true else { print("气泡失败",name, "菜单",menu.isVisible,menu.frame,"气泡",NSApp.windows.filter {$0.level.rawValue==2004}.map {($0.isVisible,$0.frame)}); exit(28) }
            snap(w,name)
        }
        func play() {
            scripted.p = CGPoint(x:menu.frame.minX+156,y:menu.frame.maxY-435)
            click(156,435)
            after(0.62) {
                guard app.overlay.joy.active?.kind == .pout else { exit(30) }
                message("tired"); snap(menu,"shake")
                model.mutedPrompts.insert("water")
                guard app.overlay.joy.pouting else {exit(51)}
                model.mutedPrompts.remove("water")
                after(1.63) {
                    message("sulk");snap(menu,"sulk-pose")
                    guard model.affinity.status(for:model.current.id).total == total else {exit(31)}
                    scripted.p = CGPoint(x:menu.frame.minX+250,y:menu.frame.maxY-101)
                    after(0.20) {
                        guard !app.overlay.joy.pouting else {exit(33)}
                        click(250,101)
                    }
                    after(0.73) {
                        guard app.overlay.joy.active?.kind == .nuzzle && app.overlay.joy.active?.remark == .forgive else {exit(32)}
                        message("forgive"); snap(menu,"pardon")
                        click(265,232)
                        after(0.25) {
                            snap(menu,"back")
                            app.overlay.joy.request(.pet,level:1,promoted:false,remark:.welcome)
                            model.mutedPrompts.insert("mood")
                            after(0.25) {
                                guard app.overlay.joy.active == nil, !app.overlay.joy.busy else {exit(52)}
                                model.mutedPrompts.remove("mood")
                                print("PASS care, playfulness, turn away, make up, independent mute")
                                finish(menu)
                            }
                        }
                    }
                }
            }
        }
        func languages(_ i:Int) {
            let codes = ["fr","ja","en","es","zh-Hans"]
            if i == codes.count {
                model.look = .yarn
                after(0.27) { switches() }
                return
            }
            let code = codes[i]
            model.look = i % 2 == 0 ? .parts : .yarn
            model.language = code
            after(0.24) { snap(menu,"care-" + code); languages(i+1) }
        }
        click(104,78)
        after(0.36) { languages(0) }
        func switches() {
            snap(menu,"care")
            click(263,275)
            after(0.2) {
                guard !model.reminders.contains(.water) else {exit(25)}
                snap(menu,"water-off")
                click(263,275)
                after(0.2) {
                    guard model.reminders.contains(.water) else {exit(26)}
                    click(156,275)
                    after(0.27) { message("water"); click(156,327)
                        after(0.27) { message("rest"); click(156,381)
                            after(0.27) { message("night"); play() }
                        }
                    }
                }
            }
        }
    }
    // SwiftUI ImageRenderer cannot reproduce the live Metal portrait or AppKit
    // scroll view. Capture the complete native window with the two themes instead.
    func mainMenus(_ i:Int, _ first:String) {
        let codes = ["zh-Hans","fr","ja","es","en"]
        if i == codes.count * 2 {
            print("PASS 5 languages, both native themes")
            app.panel?.close(); app.overlay.stop(); model.affinity.flush(); exit(0)
        }
        let language = codes[i/2]
        model.language = language
        model.look = i % 2 == 0 ? .yarn : .parts
        model.selected = i % 2 == 0 ? first : "midnight"
        if app.panel == nil { app.openMenu() }
        after(0.32) {
            guard let shown = app.panel, shown.isVisible else {exit(54)}
            snap(shown,language + "-" + model.look.rawValue)
            mainMenus(i+1,first)
        }
    }
    func finish(_ menu:NSWindow) {
        let levels = [JoyKind.cheer,.doubleHop,.twirl]
        let score = model.affinity.status(for:model.current.id).total
        scripted.p = CGPoint(x:menu.frame.minX+169,y:menu.frame.maxY-174)
        func throwAndClose() {
            click(168,309)
            after(0.32) {
                guard app.overlay.yarn.present,model.affinity.status(for:model.current.id).total==score+2,
                      app.overlay.joy.active?.kind == .bow else {exit(17)}
                app.yarn()
                guard !app.overlay.yarn.present,model.affinity.status(for:model.current.id).total==score+2 else {exit(18)}
                print("PASS throw, play bow, then put away")
                mainMenus(0,model.selected)
            }
        }
        func checkLongName() {
            model.edit { $0.name = "今天也要记得喝水的猫咪" }
            scripted.p = CGPoint(x:menu.frame.minX+169,y:menu.frame.maxY-174)
            after(0.34) {
                click(167,174)
                after(0.52) {
                    guard let w=fx(), w.ignoresMouseEvents,
                          !w.frame.intersects(menu.frame.insetBy(dx:18,dy:18)),
                          w.screen?.visibleFrame.contains(w.frame) == true else {exit(43)}
                    snap(menu,"wide"); snap(w,"wide-fx")
                    scripted.p = p
                    model.edit { $0.name = "Mimi" }
                    after(0.3) {
                        guard fx()==nil, model.affinity.status(for:model.current.id).total==score else {exit(44)}
                        print("PASS wide name & overlay reset")
                        throwAndClose()
                    }
                }
            }
        }
        func preview(_ i:Int) {
            if i == levels.count {
                scripted.p = p
                after(0.24) {
                    guard !app.overlay.joy.busy, fx()==nil, let cat=NSApp.window(withWindowNumber:app.overlay.windowNumber),
                          cat.alphaValue > 0.90,cat.contentView?.isHidden == false else {exit(24)}
                    print("PASS resumes tracking after movement")
                    checkLongName()
                }
                return
            }
            click(167,174)
            after(0.55) {
                guard model.affinity.status(for:model.current.id).total==score,
                      let cat=NSApp.window(withWindowNumber:app.overlay.windowNumber),cat.contentView?.isHidden == true,
                      let cue=app.overlay.joy.active, cue.kind==levels[i], cue.preview && !cue.promoted,
                      let w=fx(),w.ignoresMouseEvents,menu.isKeyWindow else {
                    print("预览未通过", i, "分数",model.affinity.status(for:model.current.id).total, score,
                          "跟随隐藏",NSApp.window(withWindowNumber:app.overlay.windowNumber)?.contentView?.isHidden == true,
                          "当前动作",app.overlay.follower.anim.act,"庆祝",String(describing:app.overlay.joy.active),
                          "特效穿透",fx()?.ignoresMouseEvents == true,"原面板",app.panel === menu,"焦点",menu.isKeyWindow)
                    exit(Int32(20+i))
                }
                print("PASS preview", cue.kind.rawValue, score)
                snap(menu,"preview-\(i)"); snap(w,"preview-fx-\(i)")
                after(i == 2 ? 0.06 : 1.35) { preview(i+1) }
            }
        }
        after(0.36) { preview(0) }
    }
    after(0.55) {
        app.item.button!.performClick(nil)
        after(0.5) {
            guard let menu=app.panel else { exit(11) }
            snap(menu,"menu")
            click(250,101)
            after(0.50) {
                let score=model.affinity.status(for:model.current.id).total
                print("portrait",score)
                guard score == 45, app.overlay.joy.active?.kind == .nuzzle, let live=fx(),live.ignoresMouseEvents, menu.isKeyWindow else {exit(12)}
                snap(live,"heart");snap(menu,"plus")
                print("PASS portrait, non-intercepting heart, focus")
                after(0.85) {
                    guard fx()==nil else { exit(13) }
                    print("PASS cleared")
                    for i in (1...18).reversed() {model.affinity.earn(.pet,for:model.current.id,now:now.addingTimeInterval(-Double(i)*90))}
                    guard model.affinity.status(for:model.current.id).total == 99 else { exit(14) }
                    click(250,101)
                    after(0.62) {
                        guard let w=fx(),w.ignoresMouseEvents,app.overlay.joy.active?.kind == .cheer, model.affinity.status(for:model.current.id).level==2 else {exit(15)}
                        snap(w,"levelup");snap(menu,"up")
                        SelfTest.snap(app.overlay.windowNumber,fs.appendingPathComponent("leap.png").path)
                        print("PASS level up")
                        after(1.0) {
                            guard fx()==nil else {exit(16)}
                            checkCare(menu)
                        }
                    }
                }
            }
        }
    }
}
#endif

#if AFFINITY_TESTS
/// Counts actual display-link callbacks under a repeatable pointer path, without sampling
/// or moving the user's pointer. The native renderer and the cursor panel remain active.
@MainActor
func checkCadence(_ app:App) {
    let model = app.model
    model.language = "zh-Hans"; model.sounds = false; model.size = 58.65
    model.selected = model.custom.first { $0.name == "Mimi" }?.id ?? "calico"
    let center = NSScreen.main!.visibleFrame
    let base = CGPoint(x:center.maxX-245,y:center.maxY-220)
    var times = [Double](), active = [Double](), rest = [Double]()
    var requested = false
    func result(_ name:String, _ samples:[Double]) {
        guard samples.count > 6 else { exit(38) }
        let gaps = zip(samples,samples.dropFirst()).map { ($1-$0)*1000 }.sorted()
        let fps = Double(samples.count - 1)/(samples.last! - samples.first!)
        print(name,String(format:"%.1f 次/秒，帧间隔中位数 %.2f 毫秒，95 分位 %.2f 毫秒",fps,gaps[gaps.count/2],gaps[gaps.count*95/100]))
    }
    app.overlay.script = { t in
        let point = CGPoint(x:base.x + sin(min(t,3.5)*4)*150,y:base.y + cos(min(t,3.5)*4)*60)
        let now = CACurrentMediaTime()
        if (0.6...3.4).contains(t) { times.append(now) }
        if (5.5...6.8).contains(t) { rest.append(now) }
        if t >= 7 && !requested {
            requested = true;app.overlay.joy.request(.click,level:3,promoted:true)
        }
        if (7.25...8.50).contains(t) { active.append(now) }
        if t > 8.95 {
            result("跟随",times); result("静止",rest); result("连跳",active)
            guard !app.overlay.joy.busy else {exit(39)}
            app.overlay.stop(); exit(0)
        }
        return MouseSample(p:point)
    }
    DispatchQueue.main.asyncAfter(deadline:.now()+18) { exit(40) }
    app.overlay.start()
}
#endif

#if AFFINITY_TESTS
@MainActor
func checkTrails(_ app:App) {
    let o = app.overlay!, model = app.model, folder = Store.folder
    let screen = NSScreen.main!.frame
    let cases = Style.builtins.filter { $0.power != .none }
    let path = CGPoint(x:screen.midX,y:screen.midY)
    model.sounds=false; model.size=58.65
    var measured = Set<Power>(), index = -1
    var started=0.0, stamps=[Double](), gaps=[Double]()
    o.script = { t in
        let i=Int(t/1.45)
        if i >= cases.count {
            guard measured.count == 6 && gaps.count > 100 else { exit(71) }
            let hz = Double(gaps.count)*1000/gaps.reduce(0,+)
            let p95 = gaps.sorted()
            print("六种拖尾实机通过，显示回调",hz,"次/秒，95 分位间隔",p95[p95.count*95/100],"毫秒")
            o.stop(); exit(0)
        }
        if i != index {
            started = t; index=i; model.selected=cases[i].id; stamps.removeAll(keepingCapacity:true)
            guard !o.power.showing else { exit(72) }
        }
        let name = cases[i].power
        if t-started>0.54 && !measured.contains(name) && o.power.showing {
            measured.insert(name)
            SelfTest.snap(o.power.windowNumber,folder.appendingPathComponent(name.rawValue+".png").path)
        }
        if t-started>0.84 { let now=CACurrentMediaTime(); if let prev=stamps.last { gaps.append((now-prev)*1000) }; stamps.append(now) }
        let pos=CGPoint(x:path.x+260*cos(t*4.1),y:path.y+160*sin(t*5.2))
        return MouseSample(p:pos)
    }
    DispatchQueue.main.asyncAfter(deadline:.now()+20) { exit(73) }
    o.start()
}
#endif
