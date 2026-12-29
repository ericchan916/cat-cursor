import AppKit
import ImageIO
func overlayWindow(_ size: CGSize, level: Int) -> NSWindow { fatalError("离屏检查不应创建桌面窗口") }
MainActor.assumeIsolated {
    let folder = URL(fileURLWithPath:"qa/v151fx/previews")
    try! FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    for l in [1,2,3,4,5,10000] {
        for promoted in [false,true] {
            let image = AffinityEffects.preview(level:l,promoted:promoted,scale:3)!
            let file = folder.appendingPathComponent("\(l)-\(promoted).png")
            let dst = CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil)!
            CGImageDestinationAddImage(dst,image,nil)
            precondition(CGImageDestinationFinalize(dst))
            for size: CGFloat in [36,72,150] {
                let screen = CGRect(x:-1680,y:-150,width:1680,height:1000)
                for x: CGFloat in [-1680,-840,0] {
                    for y: CGFloat in [-150,600,850] {
                        let p = CGPoint(x:x,y:y)
                        let box = AffinityEffects.placement(p,size:size,promoted:promoted,level:l,in:screen)
                        precondition(screen.contains(box))
                    }
                }
            }
        }
    }
    for bounds in [CGRect(x:-1680,y:-120,width:1680,height:1050),CGRect(x:0,y:0,width:880,height:600)] {
        for centered in [bounds.minX + 160,bounds.midX,bounds.maxX - 160] {
            let menu = CGRect(x:centered - 168,y:bounds.maxY - 511,width:336,height:526)
            for wide in [true,false] {
                let frame = AffinityEffects.menuPlacement(menu,wideTitle:wide,in:bounds)
                precondition(bounds.contains(frame))
                if wide { precondition(!frame.intersects(menu.insetBy(dx:18,dy:18))) }
                else { precondition(frame.midY > menu.maxY - 70 && frame.midX < menu.midX) }
            }
        }
    }
    // Exercise the actual shape / text layers at 24 samples per second.
    // Check that artwork including its shadow never hits a hard canvas edge.
    var frames = 0
    for (level,promoted,sample) in [(1,false,false),(4,false,false),(1,true,true),(5,true,true),(2,true,false),(10000,true,false)] {
        for pattern in 0...2 {
            let duration = !promoted ? 0.97 : [1.30,1.58,1.52][pattern]
            for i in 0...Int(ceil(duration * 24)) {
                autoreleasepool {
                    let t = Double(i)/24
                    let img = AffinityEffects.preview(level:level,promoted:promoted,scale:1,pattern:pattern,at:t,sample:sample)!
                    let data = img.dataProvider!.data!
                    let bytes = CFDataGetBytePtr(data)!
                    let w = img.width, h = img.height
                    func alpha(_ x: Int, _ y: Int) -> UInt8 { bytes[y*img.bytesPerRow + x*4 + 3] }
                    for x in 0..<w {
                        precondition(alpha(x,0) < 8 && alpha(x,h-1) < 8)
                    }
                    for y in 0..<h {
                        precondition(alpha(0,y) < 8 && alpha(w-1,y) < 8)
                    }
                    if i == 0 || t >= duration {
                        precondition((data as Data).allSatisfy { $0 == 0 })
                    } else if t > 0.24 && t < duration-0.27 {
                        precondition((data as Data).contains(255))
                    }
                    frames += 1
                }
            }
        }
    }
    let calm = [0.2,0.5].map { t in
        AffinityEffects.preview(level:10000,promoted:true,scale:2,pattern:2,at:t,calm:true)!.dataProvider!.data! as Data
    }
    precondition(calm[0] == calm[1])
    let hops = [0.44,0.73,1.05].map { t in
        AffinityEffects.preview(level:3,promoted:true,scale:2,pattern:1,at:t)!.dataProvider!.data! as Data
    }
    func coverage(_ d: Data) -> Int { stride(from:3,to:d.count,by:4).reduce(0) { $0 + Int(d[$1]) } }
    precondition(coverage(hops[0]) > coverage(hops[1]) && coverage(hops[2]) > coverage(hops[1]))
    print("特效静帧、边缘、\(frames) 个动态采样帧、双跳节拍与减少动态效果通过")
}
