import Foundation

func L(_ key: String) -> String { key }
struct Look { static let now = Look(); let accentHex = "C23A54" }

private let origin = CGPoint(x:500,y:360)
private let compare = CommandLine.arguments.contains("--measure")
private var errors = 0
private func check(_ pass: Bool, _ description:String) {
    if !pass { print("  未通过",description); errors += 1 }
}
func point(_ x:Double,_ y:Double) -> CGPoint { CGPoint(x:origin.x+x,y:origin.y+y) }
func degrees(_ x:Float)->String { String(format:"%.1f",x * 180 / .pi) }
for hz in [30,60,90,120] {
    let dt = 1.0 / Double(hz)
    func fresh(_ size: CGFloat = 0.5865) -> Follower {
        let f = Follower()
        f.size = size
        f.jump(to:origin)
        for _ in 1...hz { f.step(dt,MouseSample(p:origin)) }
        return f
    }
    var stuck = 0, restart = 0, wrongWay = 0
    var peak:Float=0
    for size in [0.36,0.5865,1,1.5] {
        for x in stride(from:-180,through:180,by:12) {
            let f = fresh(size)
            for i in 1...hz {
                let t = Double(i)*dt
                f.step(dt,MouseSample(p:point(Double(x)*t,320*t)))
            }
            var distance: Float = 0
            var ran = false
            let start = f.anim.heading
            for i in 1...(2*hz) {
                let before = f.anim.heading
                f.step(dt, MouseSample(p:point(Double(x),320)))
                if Double(i)*dt > 0.34 {
                    let delta = abs(wrapAngle(f.anim.heading-before))
                    peak = max(peak,delta/Float(dt))
                    distance += delta
                    if f.anim.act == .run {ran = true}
                }
            }
            if ran { restart+=1 }
            if distance > abs(wrapAngle(start-f.anim.heading)) + 0.18 { wrongWay+=1 }
            if sin(f.anim.heading) > -0.6 { stuck+=1 }
        }
    }
    print("\(hz)Hz · 向上停止后仍背对 \(stuck)，绕远 \(wrongWay)，再次奔跑 \(restart)，最大转向角速度 \(degrees(peak)) 度/秒")
    check(stuck==0 && wrongWay==0 && restart==0 && peak < 8,"停下后自然回头")
    var falseAlarm = 0, paid = 0
    for amp in [35.0,150.0] {
        for held in 0...3 {
            let f = fresh()
            for i in 0...hz {
                let x = amp*sin(Double(i)*dt*2 * .pi*3)
                let sample = MouseSample(p:point(x,0),left:held==1,right:held==2,other:held==3,leftClicks:held==1 && i==0 ? 1 : 0)
                f.step(dt,sample)
                if f.cue == .purr || f.cue == .fall {
                    if held == 0 { if f.cue == (amp < 50 ? .purr : .fall) { paid+=1 } }
                    else {falseAlarm+=1}
                }
            }
            f.step(dt, MouseSample(p:origin))
            if f.cue == .purr || f.cue == .fall {falseAlarm+=1}
        }
    }
    print("  拖动误触 \(falseAlarm)，正常轻晃、快晃命中 \(paid)/2")
    check(falseAlarm==0 && paid==2,"拖动、摇晃区分")
    var worstRestart: Float = 0, reverse = 0, badStop = 0
    for sign in [-1.0,1.0] {
        for amt in [1.0,4.0,11.0] {
            for ticks in stride(from:1,through:hz,by:max(1,hz/9)) {
                for quiet in [0.33,0.35,0.4,0.55,1.0] {
                    let f = fresh()
                    for _ in 1...ticks { f.step(dt,MouseSample(p:origin,scroll:amt*sign)) }
                    var rewound = false
                    for _ in 1...Int((quiet/dt).rounded(.up)) {
                        let before=f.anim.pose.rollY
                        f.step(dt,MouseSample(p:origin))
                        if wrapAngle(f.anim.pose.rollY-before)*Float(sign)>0.003 {rewound=true}
                    }
                    if rewound {reverse+=1}
                    if quiet==1.0 && (f.anim.act != .idle || abs(wrapAngle(f.anim.pose.rollY))>0.01) {badStop+=1}
                    let before=f.anim.pose.rollY
                    f.step(dt,MouseSample(p:origin,scroll:amt*sign))
                    worstRestart=max(worstRestart,abs(wrapAngle(f.anim.pose.rollY-before)))
                }
            }
        }
    }
    print("  再次滚动最大跳角 \(degrees(worstRestart)) 度，反向倒卷 \(reverse)，未停稳 \(badStop)")
    check(worstRestart<Float(dt)*22 && reverse==0 && badStop==0,"滚动接续")
    let resumed = fresh()
    for _ in 1...(hz/4) { resumed.step(dt,MouseSample(p:origin,scroll:4)) }
    let newStart = point(-1500,550)
    resumed.jump(to:newStart)
    resumed.step(dt,MouseSample(p:newStart))
    check(resumed.anim.act != .roll && abs(resumed.anim.pose.rollY)<0.001,"重新启用时不继续上次滚动")
    let p = fresh()
    for i in 1...hz { p.step(dt, MouseSample(p:point(15*dt*Double(i),0))) }
    check(p.idle < dt && p.calm < dt,"低速移动仍算使用中")
    var largest:Float=0
    for amp in [35.0,150.0] {
        for delay in 0..<hz {
            let f = fresh()
            for i in 0...(hz*2) {
                f.step(dt,MouseSample(p:point(amp*sin(Double(i)*dt*2 * .pi*3),0)))
                if f.anim.act == .purr || f.anim.act == .fall {break}
            }
            for _ in 0..<delay {f.step(dt,MouseSample(p:origin))}
            let prev=f.anim.heading+f.anim.spin
            f.step(dt,MouseSample(p:origin,leftClicks:1))
            largest=max(largest,abs(wrapAngle(prev-f.anim.heading-f.anim.spin)))
            check(f.anim.act == .leftPaw,"点击立即生效")
        }
    }
    print("  旋转被点击打断的最大跳角 \(degrees(largest)) 度")
    check(largest < Float(dt)*21,"打断时不瞬移")
}
if errors>0 && !compare {exit(1)}
