import Foundation
func L(_ key:String)->String { key }
let affinity = Affinity(folder: URL(fileURLWithPath:CommandLine.arguments[1]))
func simulate(_ name:String, _ steps:[MouseSample]){
 let f = Follower(), p = CGPoint(x:500,y:500)
 f.jump(to:p)
 var i=AffinityInput()
 var events:[String]=[]
 for (index,m) in (steps+Array(repeating: MouseSample(p:p),count:80)).enumerated(){
 f.step(1/60,m)
 for e in i.sample(m,cue:f.cue,action:f.anim.act,ignored:false,dt:1/60){
   let points=affinity.earn(e,for:name)
   events.append("\(index):\(e.rawValue)+\(points)")
 }
 }
 print(name,events.joined(separator:", "),affinity.status(for:name).total)
}
let p=CGPoint(x:500,y:500)
let click=MouseSample(p:p,leftClicks:1), start=MouseSample(p:p,left:true,leftClicks:1), scroll=MouseSample(p:p,scroll:3)
let pause = MouseSample(p:p)
let moves = (1...60).map{ MouseSample(p: CGPoint(x:500+21*sin(Double($0)*0.32),y:500),left:true) }
simulate("一般拖动",[start,MouseSample(p:CGPoint(x:514,y:500),left:true),pause])
simulate("持续左右拖动",[start]+moves+[pause])
simulate("点击后 100ms 滚动",[click]+Array(repeating:pause,count:5)+[scroll])
simulate("点击后 500ms 滚动",[click]+Array(repeating:pause,count:29)+[scroll])
simulate("同帧点击与滚动",[MouseSample(p:p,leftClicks:1,scroll:3)])
simulate("持续滚动",Array(repeating:scroll,count:60))
simulate("轻晃",moves.map{ MouseSample(p:$0.p) })
affinity.flush()
struct Look { static let now = Look(); let accentHex = "C23A54" }
simulate("快速双击",[click,pause,click])
simulate("按住左键后滚动",[start,MouseSample(p:p,left:true,scroll:3),pause])
simulate("拖动结束三秒后再轻晃",[start]+moves+[pause]+Array(repeating:pause,count:180)+moves.map{MouseSample(p:$0.p)})
var test = AffinityInput()
precondition(test.sample(start,cue:.leftPaw,action:.leftPaw,ignored:true,dt:1/60).isEmpty)
precondition(test.sample(pause,cue:nil,action:.idle,ignored:false,dt:1/60).isEmpty)
precondition(test.sample(scroll,cue:nil,action:.leftPaw,ignored:true,dt:1/60).isEmpty)
precondition(test.sample(scroll,cue:nil,action:.leftPaw,ignored:false,dt:1/60).isEmpty)
precondition(test.sample(scroll,cue:nil,action:.leftPaw,ignored:false,dt:0.32)==[.scroll])
print("控件交互排除、滚动间隔通过")
for (name,expected) in ["一般拖动":2, "持续左右拖动":2, "点击后 100ms 滚动":2, "点击后 500ms 滚动":2,"同帧点击与滚动":2,"持续滚动":1,"轻晃":3,"快速双击":1,"按住左键后滚动":2,"拖动结束三秒后再轻晃":5] {
 precondition(affinity.status(for:name).total==expected)
}
affinity.flush()
