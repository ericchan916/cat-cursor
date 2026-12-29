import AppKit
import simd

// Use the app's actual skeleton without launching UI or using any saved profile.
func L(_ key: String) -> String { key }
enum Power: String, Codable { case none, lightning, fire, ice, quake, shadow, stars }
struct Look { static let now = Look(); let accentHex = "C23A54" }

var base = Pose()
base.headRoll = 0.26
base.mouth = 0.08
let heading: Float = -2.3
func frame(_ kind: JoyKind, _ u: Float) -> JoyPose {
    JoyPose.sample(kind, time: kind.duration * u, from: base, heading: heading, eyes: .open)
}

let apex = frame(.cheer, 0.44)
precondition(apex.eyes == .happy && apex.pose.fl.z > 59 && apex.pose.fr.z > 59)
precondition(apex.pose.mouth > 0.5 && apex.pose.lift > 25)
precondition(frame(.cheer, 0.13).pose.squash < 0 && frame(.cheer, 0.72).pose.squash < 0)
precondition(frame(.doubleHop, 0.28).pose.headRoll < 0 && frame(.doubleHop, 0.65).pose.headRoll > 0)
precondition(frame(.nuzzle, 0.55).eyes == .closed && frame(.nuzzle, 0.55).pose.head.y > 14)
precondition(frame(.highFive, 0.46).pose.fl.z > 65 && frame(.highFive, 0.46).pose.fr.z < 6)
precondition(frame(.bow, 0.5).pose.chest.z < 23 && frame(.bow, 0.5).pose.fl.x > 30)

let halfway = JoyPose.blend(base, apex.pose, 0.5)
precondition(halfway.fl == (base.fl + apex.pose.fl) * 0.5)
precondition(JoyPose.blend(base, apex.pose, 0).headRoll == base.headRoll)
precondition(JoyPose.blend(base, apex.pose, 1).tailSide == apex.pose.tailSide)

var large = Style.builtins.first { $0.animal == .bunny }!
large.head = 1.25
large.ears = 1.5
large.outlineWidth = 2
var long = large
long.animal = .cat
long.tail = 1.3
long.fluff = 3
long.chub = 1.35
long.accessory = .collar
var dog = long
dog.id = "long-ears"
dog.animal = .dog
dog.accessory = .collar
var fox = long
fox.id = "long-tail"
fox.animal = .fox
fox.accessory = .cape
var styles = Style.builtins.filter { $0.animal != .picture } + [large, long, dog, fox]
// Test the entire movement, including the approach and recovery. A smaller
// head puts the tips of floppy ears closer to the forearms than a large one.
for animal in Animal.allCases where animal != .picture {
    for accessory in Accessory.allCases {
        for scale: Float in [0.8, 1, 1.25] {
            var style = long
            style.id = "\(animal)-\(accessory)-\(scale)"
            style.head = scale
            style.animal = animal
            style.accessory = accessory
            styles.append(style)
        }
    }
}

// Orthographic projection preserves depth in z. Screen overlap alone is fine.
// Check the actual volume swept by the paw, forearm and outer tail instead.
func intersects(_ a: Prim, _ b: Prim) -> Bool {
    let r = max(a.a.w, a.b.w) + max(b.a.w, b.b.w)
    let box = simd_max(simd_min(a.a, a.b), simd_min(b.a, b.b)) - simd_min(simd_max(a.a, a.b), simd_max(b.a, b.b))
    if max(box.x, box.y, box.z) > r { return false }
    for i in 0...4 {
        let p = a.a + (a.b - a.a) * (Float(i) / 4)
        for k in 0...4 {
            let q = b.a + (b.b - b.a) * (Float(k) / 4)
            let d = p - q
            if d.x*d.x + d.y*d.y + d.z*d.z < (p.w + q.w) * (p.w + q.w) { return true }
        }
    }
    return false
}
func checkClearance(_ rig: RigFrame, _ name: @autoclosure () -> String) {
    let paws = rig.prims.filter { $0.info.x == Part.paw.rawValue }
    let forearms = rig.prims.filter { $0.info.x == Part.forelow.rawValue }
    let head = rig.prims.filter { $0.info.x == Part.head.rawValue || $0.info.x == Part.ear.rawValue || $0.info.x == Part.muzzle.rawValue }
    let extras = rig.prims.filter { $0.info.x == Part.acc.rawValue }
    let tail = rig.prims.filter { $0.info.x == Part.tail.rawValue && $0.info.y >= 0.33 }
    for arm in forearms + paws.prefix(2) {
        precondition(!(head + extras).contains { intersects(arm, $0) }, "前爪与头耳或配件相交 " + name())
    }
    for point in tail {
        precondition(!(head + extras + paws + forearms).contains { intersects(point, $0) }, "尾巴与头耳、四肢或配件相交 " + name())
    }
}

var contacts = 0
var count = 0
for kind in JoyKind.allCases {
    for end: Float in [-1, 0, 1, 2] {
        let j = frame(kind, end)
        precondition(j.fitting(large).pose.earBack == base.earBack)
        precondition(j.pose.headRoll == base.headRoll && j.pose.mouth == base.mouth)
        precondition(j.pose.fl == base.fl && j.heading == heading && j.eyes == .open)
    }
    var previous = frame(kind, 0)
    var turns: Float = 0
    var jumps = 0
    let steps = max(180, Int(ceil(kind.duration * 120)))
    for i in 0...steps {
        let u = Float(i) / Float(steps)
        let j = frame(kind, u)
        if j.pose.lift > 0 && previous.pose.lift <= 0 { jumps += 1 }
        let turn = wrapAngle(j.heading - previous.heading)
        precondition(abs(turn) < 0.15 && abs(j.pose.lift - previous.pose.lift) < 3)
        turns += turn
        previous = j
        for style in styles {
            let f = j.fitting(style)
            let rig = buildRig(f.pose, style: style, heading: f.heading, eyes: f.eyes, spinner: -1, time: u * kind.duration)
            for primitive in rig.prims {
                for v in [primitive.a, primitive.b] {
                    let r = v.w + style.outlineWidth * 3.4
                    precondition(v.x >= r && v.x <= canvasW - r && v.y >= r && v.y <= canvasH - r,
                                 "\(kind.rawValue) \(style.id) \(u) \(v)")
                }
            }
            checkClearance(rig, "\(kind.rawValue) \(style.id) \(u)")
            contacts += 1
            count += 1
        }
    }
    precondition(abs(turns - (kind == .twirl ? 2 * .pi : 0)) < 0.001)
    switch kind {
    case .doubleHop: precondition(jumps == 2)
    case .cheer, .twirl: precondition(jumps == 1)
    default: precondition(jumps == 0)
    }
}
print("\(JoyKind.allCases.count) 种动作的起止姿态、插值、表情、抛物线、转身和 \(count) 帧骨骼边界检查均通过，其中 \(contacts) 帧检查了三维间距。")

// Position of the head after the renderer applies the body stretch and lift.
// A landing should compress the body after the feet touch down.
for kind in [JoyKind.cheer, .doubleHop, .twirl] {
    var prior = Pose()
    var travel: Float = 0
    func height(_ p: Pose) -> Float { p.head.z * (1 + p.squash) + p.lift }
    for i in 1...Int(kind.duration * 120) {
        let pose = frame(kind, Float(i) / 120 / kind.duration).pose
        travel = max(travel, abs(height(pose) - height(prior)))
        prior = pose
    }
    precondition(travel < (kind == .doubleHop ? 2.8 : 2.4))
    print(kind.rawValue, "每秒 120 次采样，头部单帧最大垂直位移", travel)
}
