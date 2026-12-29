import Foundation
func L(_ key:String)->String {key}
struct Look {static let now = Look(); let accentHex="C23A54"}
let p=CGPoint(x:500,y:500)
let neutral=MouseSample(p:p)
let f = Follower()
f.jump(to:p)
let hzList = [30,60,90,120]
let slot = URL(fileURLWithPath:CommandLine.arguments[1])
let score = Affinity(folder:slot)
for hz in hzList {
  let dt = 1 / Double(hz)
  for (level,threshold,kind) in [(2,100,JoyKind.cheer),(3,300,.doubleHop),(4,700,.twirl),(5,1500,.cheer),(6,2500,.doubleHop)] {
    let id = "\(hz)-\(level)"
    let base = Date()
    for n in 0..<((threshold-1)/3) {
      score.earn(.pet,for:id,now:base.addingTimeInterval(Double(n+1)*(-61)))
    }
    while score.status(for:id).total < threshold-1 { score.earn(.click,for:id,now:base.addingTimeInterval(Double(score.status(for:id).total)*(-61))) }
    let previous = score.status(for:id)
    precondition(score.earn(.click,for:id,now:base)==1)
    let after = score.status(for:id)
    precondition(after.level==level && after.total==threshold)
    var joy=JoyMotion()
    joy.request(.click, level:after.level,promoted:previous.level < after.level)
    joy.request(.pet, level:after.level,promoted:false,preview:true)
    for _ in 1...hz {
      let drag=MouseSample(p:p,left:true)
      f.step(dt,drag)
      _=joy.step(dt,drag,f.anim)
      precondition(joy.began==nil && joy.active==nil)
    }
    var started=0
    for _ in 1...(hz*3) {
      f.step(dt,neutral)
      _=joy.step(dt,neutral,f.anim)
      if let begin=joy.began {
        precondition(begin.kind==kind && begin.promoted && !begin.preview)
        started+=1
      }
    }
    precondition(started==1 && !joy.busy)
    precondition(score.earn(.click,for:id,now:base)==0)
    var cycle:[JoyKind] = []
    for i in 0..<7 {
      joy.request(.pet,level:level,promoted:false,preview:i<4)
      for _ in 1...hz*2 {
        f.step(dt,neutral)
        _=joy.step(dt,neutral,f.anim)
        if let begin=joy.began { precondition(begin.preview==(i<4)); cycle.append(begin.kind) }
      }
    }
    precondition(cycle==[.cheer,.doubleHop,.twirl,.cheer,.nuzzle,.highFive,.nuzzle])
    precondition(score.status(for:id).total==threshold)
    joy.request(.yarn,level:level,promoted:false)
    for _ in 0..<hz/2 { _=joy.step(dt,neutral,f.anim) }
    precondition(joy.active?.kind == .bow)
    joy=JoyMotion()
    for _ in 1...hz { precondition(joy.step(dt,neutral,f.anim)==nil && !joy.busy) }
  }
  print("PASS \(hz)Hz 档案等级 2-6、真实升级优先、按键延后、预览循环、摸头轮换、扔球和切换清空")
  for m in [MouseSample(p:CGPoint(x:660,y:500)),MouseSample(p:p,left:true,leftClicks:1),MouseSample(p:p,rightClicks:1),MouseSample(p:p,scroll:4),MouseSample(p:p,volume:0.5),MouseSample(p:p,typed:true)] {
    var joy=JoyMotion()
    joy.request(.pet,level:2,promoted:true)
    for _ in 1...hz/2 {_=joy.step(dt,neutral,f.anim)}
    precondition(joy.active != nil)
    for _ in 1...Int(ceil(0.10/dt)) {_=joy.step(dt,m,f.anim)}
    precondition(!joy.busy && joy.active==nil)
  }
  var joy=JoyMotion()
  joy.request(.pet,level:2,promoted:true)
  var began=0
  for _ in 1...hz {
    precondition(joy.step(dt,neutral,f.anim,reduced:true)==nil)
    if joy.began != nil { began+=1 }
  }
  precondition(began==1 && !joy.busy)
  print("PASS \(hz)Hz 六种打断和减少动态效果")
  var rejected=[String]()
  for (dx,d,expect) in [(0.0,0.25,false),(10,0.12,false),(220,0.2,true),(70,1,false),(25,0.05,true),(26,0.03,true)] {
    let y=Yarn()
    y.toss(from:p)
    y.grab()
    var input=AffinityInput()
    let follow=Follower()
    var events=[AffinityEvent]()
    follow.jump(to:p)
    var t=0.0
    repeat {
      let sample=MouseSample(p:CGPoint(x:p.x+dx*min(1,t/d), y:p.y),left:t<d,leftClicks:t==0 ? 1 : 0)
      follow.step(dt,sample)
      events.append(contentsOf:input.sample(sample,cue:follow.cue,action:follow.anim.act,ignored:y.isHeld,dt:dt))
      if y.step(dt,pointer:sample.p,held:sample.left,catDrag:false) { events.append(.yarn) }
      t+=dt
    } while t<=d+0.05
    if events != (expect ? [.yarn] : []) { rejected.append("\(dx)pt / \(d)s -> \(events)") }
  }
  precondition(rejected.isEmpty, rejected.description)
  print("YARN \(hz)Hz 不符 \(rejected)")
}
let y = Yarn()
y.toss(from:p)
var ignoreThrough=0.0
y.onControl = {ignoreThrough = 0.12}
let yView=YarnView(frame: .zero)
yView.owner=y
yView.rightMouseDown(with:NSEvent())
precondition(!y.present)
let right=MouseSample(p:p,right:true,rightClicks:1)
var input=AffinityInput()
f.step(1/60,right)
precondition(input.sample(right,cue:f.cue,action:f.anim.act,ignored:y.isHeld || 1/60.0 < ignoreThrough,dt:1/60).isEmpty)
print("右键收起不会产生点击积分")
score.flush()

for mode in [MouseSample(p:p,scroll:1),MouseSample(p:p,left:true,leftClicks:1),MouseSample(p:CGPoint(x:480,y:520))] {
var joy=JoyMotion()
joy.request(.click,level:2,promoted:true)
for _ in 1...40 { f.step(1/60,neutral); _=joy.step(1/60,neutral,f.anim) }
precondition(joy.active != nil)
_=joy.step(0.08,mode,f.anim)
precondition(joy.interrupted && joy.active == nil)
_=joy.step(0.08,neutral,f.anim)
precondition(!joy.interrupted && !joy.busy)
}
print("PASS 80ms 长帧内按键、滚轮与移动均有一次取消回调")
