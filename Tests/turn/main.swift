import Foundation
func L(_ key:String)->String {key}
struct Look {static let now = Look(); let accentHex="C23A54"}
for hz in [60,120] {
    let dt=1.0/Double(hz)
    var found=0
    var worst:Float=0
    for dx in stride(from:-150, through:150, by:2) {
        let f=Follower()
        let p=CGPoint(x:500,y:400)
        f.jump(to:p)
        for _ in 1...hz {f.step(dt,MouseSample(p:p))}
        let dst=CGPoint(x:500+dx,y:800)
        for i in 1...hz/8 {
            let progress = CGFloat(i) / CGFloat(hz/8)
            let here=CGPoint(x:p.x+CGFloat(dx)*progress,y:p.y+400*progress)
            f.step(dt,MouseSample(p:here))
        }
        var joy=JoyMotion()
        joy.request(.click,level:2,promoted:true)
        var before:Float=0
        var heading:Float=0
        var frames=0
        for i in 0...hz*2 {
            let sample=MouseSample(p:dst,leftClicks:i==0 ? 1 : 0)
            f.step(dt,sample)
            if let a=joy.step(dt,sample,f.anim) {
                let diff=abs(wrapAngle(a.heading-before))
                if frames>0 && diff>0.7 {
                    if diff>worst {print("大幅转头: \(hz)Hz dx=\(dx) i=\(i) 动画前后 \(before)->\(a.heading) 跟随前后 \(heading)->\(f.anim.heading) 差异 \(diff*180 / .pi)°");worst=diff}
                    found+=1
                }
                before=a.heading
                heading=f.anim.heading
                frames+=1
            }
        }
    }
    print("\(hz) Hz 151 种向上滑动后点击+升级，大角度突变共 \(found) 次")
    precondition(found == 0)
}
for hz in [60,120] {
    let dt=1.0/Double(hz)
    var found=0
    var worst:Float=0
    for i in 0..<hz {
        for j in 0..<20 {
            let f=Follower()
            let p=CGPoint(x:500,y:400)
            f.jump(to:p)
            for _ in 1...hz {f.step(dt,MouseSample(p:p))}
            var joy=JoyMotion()
            joy.request(.click,level:4,promoted:true)
            var before:Float=0
            for _ in 1...(hz/4+i) {
                f.step(dt,MouseSample(p:p))
                if let a=joy.step(dt,MouseSample(p:p),f.anim) {before=a.heading}
            }
            let angle=2.0*Double.pi*Double(j)/20.0
            var heading=f.anim.heading
            for k in 1...hz/8 {
                let here=CGPoint(x:p.x+cos(angle)*Double(k)*750*dt,y:p.y+sin(angle)*Double(k)*750*dt)
                let sample=MouseSample(p:here)
                f.step(dt,sample)
                if let a=joy.step(dt,sample,f.anim) {
                    let diff=abs(wrapAngle(a.heading-before))
                    if diff>1.3 {
                        if diff>worst {print("打断转头: \(hz)Hz time=\(Double(hz/4+i)*dt) angle=\(angle) k=\(k) 动画前后 \(before)->\(a.heading) 跟随前后 \(heading)->\(f.anim.heading) 差异 \(diff*180 / .pi)°");worst=diff}
                        found+=1
                    }
                    before=a.heading
                    heading=f.anim.heading
                }
            }
        }
    }
    print("\(hz) Hz \(hz*20) 种转身后移动打断，大角度突变共 \(found) 次")
    precondition(found == 0)
}
