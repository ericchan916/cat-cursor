import AppKit
import simd
func L(_ key:String)->String { key }
struct Look { static let now = Look(); let accentHex = "C23A54" }
func overlayWindow(_ size: CGSize, level: Int) -> NSWindow { fatalError("离屏测试不应创建窗口") }
let renderer = SparkRenderer.shared
let screen = CGRect(x:-1024,y:-50,width:1024,height:640)
var count=0, area=0.0, misses=0, uncovered=0, worst=0
func compare(_ sparks:[Spark],_ box:CGRect,_ scale:CGFloat) {
    let big = renderer.image(sparks,screen,scale:scale)!
    let small = renderer.image(sparks,box,scale:scale,projection:screen)!
    let a=big.dataProvider!.data!, b=small.dataProvider!.data!
    let l=CFDataGetBytePtr(a)!, r=CFDataGetBytePtr(b)!
    let x=Int((box.minX-screen.minX)*scale), y=Int((screen.maxY-box.maxY)*scale)
    for i in 0..<big.height {
        for j in 0..<big.width {
            let row=i-y, col=j-x
            let offset=i*big.bytesPerRow + j*4
            if row<0 || row>=small.height || col<0 || col>=small.width {
                if l[offset+3] != 0 { uncovered += 1 }
            } else {
                let origin=row*small.bytesPerRow+col*4
                for k in 0...3 {
                    let diff=abs(Int(l[offset+k])-Int(r[origin+k]))
                    if diff>2 { misses += 1 }
                    worst=max(worst,diff)
                }
            }
        }
    }
    count+=1
}
var seen = Set<Power>()
for s in Style.builtins where s.power != .none {
    seen.insert(s.power)
    var viewport = SparkViewport()
    let p=Powers()
    for i in 0..<170 {
        let t = Double(i)/60.0
        let pos=CGPoint(x:screen.midX + 500*sin(t*3),y:screen.midY+312*cos(t*4))
        p.step(1/60,s.power,style:s,feet:pos,k:0.72,act:i<115 ? .run : .sit,cue: i%37==0 ? .bothPaws : nil,paw:pos)
        let sparks=p.sparks(s,k:0.72)
        if let box=viewport.region(sparks,in:screen) {
            precondition(screen.contains(box))
            area += box.width*box.height/(screen.width*screen.height)
            if [1,30,74,111,132].contains(i) { compare(sparks,box,i==74 ? 2 : 1) }
        }
    }
    p.clear()
    precondition(p.empty)
}
precondition(seen.count == 6)
for n in [1,85,86,96,512] {
    var viewport = SparkViewport()
    var sparks=[Spark]()
    for i in 0..<n {
        let x = Float(-500+i%27)
        let y = Float(180+i%46)
        sparks.append(Spark(ab:SIMD4(x,y,x+8,y+11),color:SIMD4(1,0.3,0.3,0.8),shape:SIMD4(0.32,0.4,Glow.bolt.rawValue,0)))
    }
    compare(sparks,viewport.region(sparks,in:screen)!,1)
}
print("六种特效，抽查",count,"帧，范围外有效像素",uncovered,"通道差值超过2",misses,"最大误差",worst,"平均绘制区域占比",area/Double(170*seen.count))
precondition(count >= 30 && uncovered == 0 && misses < 64 && worst <= 8 && area/Double(170*seen.count)<0.85)

let display = CGRect(x:0,y:0,width:2056,height:1290)
var drawn = 0.0
for s in Style.builtins where s.power != .none {
    var viewport = SparkViewport()
    let p=Powers()
    for i in 0..<240 {
        let t=Double(i)/120
        let cursor = CGPoint(x:display.midX+260*cos(t*4.1),y:display.midY+160*sin(t*5.2))
        p.step(1/120,s.power,style:s,feet:cursor,k:0.5865,act:.run,cue:nil,paw:cursor)
        if let b=viewport.region(p.sparks(s,k:0.5865),in:display) {drawn+=b.width*b.height/(display.width*display.height)}
    }
}
print("2056×1290 pt 轨迹测试，1440 帧平均绘制区域占比",drawn/1440)
precondition(drawn>0 && drawn/1440 < 0.32)
