import Foundation
import simd
func L(_ key: String) -> String { key }
struct Look { static let now = Look(); let accentHex = "C23A54" }

let still = MouseSample()
for hz in [30.0,60,120] {
    let dt = 1/hz, f = Follower()
    f.jump(to:.zero)
    var joy = JoyMotion()
    var signals = [JoyCue]()
    func run(_ seconds:Double, _ m:MouseSample = still, reduced:Bool = false) {
        for _ in 0..<Int((seconds * hz).rounded(.up)) {
            f.step(dt,m)
            if let j = joy.step(dt,m,f.anim,reduced:reduced) {
                precondition(!reduced && j.heading.isFinite && simd_length(j.pose.head).isFinite)
            }
            if let signal = joy.began { signals.append(signal) }
        }
    }
    for event in [AffinityEvent.click,.drag,.scroll] { joy.request(event,level:1,promoted:false) }
    precondition(!joy.busy)
    for level in 2...7 {
        let start = signals.count
        joy.request(.drag,level:level,promoted:true)
        run(dt,MouseSample(left:true,leftClicks:1))
        run(1,MouseSample(p:CGPoint(x:85,y:0),left:true))
        precondition(f.anim.act == .drag && signals.count == start)
        joy.request(.pet,level:level,promoted:false)
        run(0.4)
        precondition(signals.count == start+1 && signals.last!.promoted)
        precondition(joy.active!.kind == [JoyKind.cheer,.doubleHop,.twirl][(level-2)%3])
        run(1.8)
        precondition(!joy.busy && signals.count == start+1)
    }
    for action in [JoyKind.nuzzle,.highFive,.bow] {
        joy.request(action == .bow ? .yarn : .pet,level:1,promoted:false)
        run(0.25)
        precondition(joy.active?.kind == action)
        run(1.5)
    }
    for action in [JoyKind.cheer,.doubleHop,.twirl,.cheer] {
        joy.request(.pet,level:1,promoted:false,preview:true)
        run(0.5)
        precondition(joy.active?.kind == action && joy.active!.preview && !joy.active!.promoted)
        run(1.75)
    }
    for interrupt in [MouseSample(left:true,leftClicks:1),MouseSample(rightClicks:1),MouseSample(typed:true),
                      MouseSample(scroll:1),MouseSample(volume:0.3),MouseSample(p:CGPoint(x:5,y:0))] {
        joy.request(.click,level:2,promoted:true)
        run(0.55)
        precondition(joy.active != nil)
        run(dt,interrupt)
        precondition(joy.interrupted && joy.active == nil)
        run(0.12)
        precondition(!joy.busy)
        run(2)
    }
    joy.request(.click,level:2,promoted:true)
    run(0.5,reduced:true)
    precondition(!joy.busy && signals.last?.level == 2)
    joy.request(.scroll,level:3,promoted:true)
    run(0.85,MouseSample(scroll:3))
    precondition(joy.active == nil)
    run(0.65)
    precondition(joy.active?.kind == .doubleHop)
    run(1.8)
    precondition(!joy.busy)
    print("通过",Int(hz),"Hz 的升级顺序、拖放、滚动、预览、打断与减少动态效果测试")
}

var temper = Temper()
for i in 0..<10 { precondition(temper.tap(at:Double(i)*0.25,portrait:false) == (i == 9)) }
for i in 0..<70 { precondition(!temper.tap(at:3+Double(i),portrait:true)) }
for i in 0..<5 { precondition(temper.tap(at:100+Double(i)*0.3,portrait:true) == (i == 4)) }
temper.sulk(at:101)
precondition(temper.forgive(at:106))
precondition(!temper.forgive(at:107))
temper.sulk(at:109)
precondition(!temper.forgive(at:118))
precondition(!temper.returned(at:200,active:true,safe:true))
precondition(!temper.returned(at:801,active:true,safe:false))
precondition(temper.returned(at:803,active:true,safe:true))
precondition(!temper.returned(at:805,active:true,safe:true))
precondition(!temper.returned(at:1450,active:true,safe:false))
precondition(!temper.returned(at:1452,active:true,safe:true))
print("连点、摸头、间隔、和好与久别问候通过")
for portrait in [true,false] {
    var stream = Temper()
    precondition(!stream.tap(at:0,portrait:portrait))
    let count = portrait ? 5 : 10
    for i in 1...count {
        let triggered = stream.tap(at:2.5 + Double(i)*0.2,portrait:portrait)
        if i == count { precondition(triggered) }
    }
}
print("滚动统计窗口通过")
