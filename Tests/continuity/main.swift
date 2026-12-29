import Foundation
import simd
func L(_ key: String) -> String { key }
struct Look { static let now = Look(); let accentHex = "C23A54" }
for hz in [30,60,120] {
 let dt=1.0/Double(hz)
 let f=Follower()
 f.jump(to:.zero)
 var input=AffinityInput()
 var joy=JoyMotion()
 var temper=Temper(),t=300.0
 var signals=[String]()
 func tick(_ sample:MouseSample=MouseSample(),menu:Bool=false) {
   t += dt
   f.step(dt,sample)
   for event in input.sample(sample,cue:f.cue,action:f.anim.act,ignored:menu,dt:dt) {
     let tired = event == .click && temper.tap(at:t,portrait:false,count:input.clickCount)
     if tired {joy.request(.click,level:1,promoted:false,remark:.tired)}
   }
   _ = joy.step(dt,sample,f.anim)
   if let cue=joy.began { if cue.remark == .tired {temper.sulk(at:t)}; signals.append(cue.remark?.rawValue ?? cue.kind.rawValue) }
 }
 func pat() {
    if f.anim.act != .purr && temper.continuingBurst(at:t,pouting:joy.pouting) {return}
    if temper.forgive(at:t) || joy.pouting { joy.request(.pet,level:1,promoted:false,remark:.forgive) }
    else { let tired=temper.tap(at:t,portrait:true);joy.request(.pet,level:1,promoted:false,remark:tired ? .tired : nil) }
 }
 for i in 0..<hz*2 {
    let pressed = i%(hz/10)==0
    tick(MouseSample(left:pressed,leftClicks:pressed ? 1 : 0),menu:true)
    if pressed {pat()}
 }
 print("持续点击头像",hz,signals)
 precondition(signals.filter{$0=="tired"}.count==1 && !signals.contains("forgive"))
 for _ in 0..<hz/2 {tick()}
 pat();for _ in 0..<hz/4 {tick()}
 precondition(signals.last=="forgive")
 print("中断0.5秒再摸头",signals.last!)
 var pm=PortraitMotion()
 let a=Animator()
 a.heading = -2.2;a.seek(0)
 func display(_ point:SIMD2<Float>?) -> JoyPose {
   a.step(Float(dt))
   return pm.sample(dt:Float(dt),target:point,base:a.pose,heading:a.heading,eyes:a.eyes)
 }
 for _ in 0..<(hz/2-1){_ = display(SIMD2(1,1))}
 let start=display(SIMD2(1,1)),end=display(nil)
 print("悬停0.5秒刚移出头像",hz,"睁眼",start.pose.eyeOpen,end.pose.eyeOpen,"耳朵",start.pose.earBack,end.pose.earBack,"尾巴",start.pose.tailSide,end.pose.tailSide)
 precondition(abs(start.pose.eyeOpen-end.pose.eyeOpen)<0.43 && abs(start.pose.earBack-end.pose.earBack)<0.11)
 precondition(abs(start.pose.tailSide-end.pose.tailSide)<0.12)
 for _ in 1...hz { _=display(nil) }
 precondition(!pm.busy)
 pm.play(.twirl)
 for _ in 0..<Int(0.70*Double(hz)) { _=display(nil) }
 let mid=display(nil)
 pm.play(nil)
 let recover=display(nil)
 precondition(mid.pose.lift>22 && recover.pose.lift>0.78*mid.pose.lift && abs(wrapAngle(recover.heading-mid.heading))<0.5)
 for _ in 0...hz/4 { _=display(nil) }
 precondition(!pm.busy)
 f.jump(to:.zero); input=AffinityInput()
 var events = [String]()
 let x=CGPoint(x:20,y:0)
 for sample in [MouseSample(left:true,leftClicks:1),MouseSample(p:x,left:true),MouseSample(p:x,left:true,leftClicks:1),MouseSample(p:x,left:true),MouseSample(p:x)] {
    f.step(dt,sample)
    events.append(contentsOf:input.sample(sample,cue:f.cue,action:f.anim.act,ignored:false,dt:dt).map{$0.rawValue})
 }
 print("拖动后在同帧释放和再次按下，停一帧后释放",hz,events)
 precondition(events==["drag","click"])
 var multi=AffinityInput(), burst=Temper(), shown=0
 for n in [2,3,1,2,2] {
     let recorded = multi.sample(MouseSample(leftClicks:n),cue:.leftPaw,action:.leftPaw,ignored:false,dt:dt)
     precondition(recorded == [.click] && multi.clickCount == n)
     if burst.tap(at:t,portrait:false,count:multi.clickCount) { shown += 1 }
     t += dt
 }
 precondition(shown==1)
 var running=JoyMotion()
 running.request(.pet,level:4,promoted:true)
 for _ in 0...(hz/2){ _=running.step(dt,MouseSample(),a) }
 precondition(running.active != nil)
 precondition(running.step(dt,MouseSample(),a,reduced:true)==nil && running.interrupted && !running.busy)
}

var mood = Temper()
precondition(mood.tap(at:10,portrait:false,count:10))
mood.sulk(at:10)
mood.mute()
precondition(!mood.forgive(at:12))
precondition(!mood.tap(at:13,portrait:false,count:10))
precondition(!mood.tap(at:99.99,portrait:false,count:10))
precondition(mood.tap(at:100,portrait:false,count:10))
precondition(!mood.returned(at:100,active:true,safe:true))
precondition(!mood.returned(at:740,active:true,safe:true))
precondition(mood.returned(at:741,active:true,safe:true))
mood.mute()
for t in [742.0,1400,1401] {precondition(!mood.returned(at:t,active:true,safe:true))}
for promoted in [true,false] {
    var motion = JoyMotion()
    let a=Animator()
    motion.request(.pet,level:1,promoted:false,remark:.welcome)
    precondition(!motion.cancelRemarks() && !motion.busy)
    motion.request(.pet,level:3,promoted:promoted)
    precondition(!motion.cancelRemarks())
    for _ in 0..<9 { _=motion.step(1/60,MouseSample(),a) }
    precondition(!motion.cancelRemarks() && motion.active?.kind == (promoted ? .doubleHop : .nuzzle))
}
print("静音后保留冷却，问候取消不影响摸头或升级")
