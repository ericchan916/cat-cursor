import Foundation

/// A reaction is drawn over the current pose. It never holds or moves the pointer.
struct JoyCue {
    let kind: JoyKind
    let level: Int
    let event: AffinityEvent
    var promoted = false
    var preview = false
    var remark: Remark?
    var festive: Bool { promoted || preview }
    var effectPattern: Int { kind == .doubleHop ? 1 : kind == .twirl ? 2 : 0 }

    static func celebration(_ index: Int) -> JoyKind {
        switch index % 3 {
        case 0: return .cheer
        case 1: return .doubleHop
        default: return .twirl
        }
    }
}

/// Return from the last *displayed* pose, including an interrupted transition.
/// Keep the turn unwrapped while the base moves through +pi or -pi. The marker
/// and real input never wait for this short visual settle.
struct PoseReturn {
    let origin: JoyPose
    private var elapsed: Float = 0
    private var turn: Float = 0
    init(_ origin: JoyPose) { self.origin = origin }

    mutating func advance(to target: JoyPose, dt: Float, duration: Float) -> JoyPose? {
        elapsed += dt
        guard elapsed < duration else { return nil }
        let u = elapsed / duration
        let t = mix(u,smooth(u),0.68)
        turn += wrapAngle(target.heading - origin.heading - turn)
        var p = JoyPose.blend(origin.pose,target.pose,t)
        // A wheel impulse can arrive while a paw is still in the air.
        p.rollY = origin.pose.rollY + wrapAngle(target.pose.rollY - origin.pose.rollY) * t
        return JoyPose(pose:p,heading:origin.heading + turn*t,
                       eyes:t < 0.4 ? origin.eyes : target.eyes,weight:mix(origin.weight,target.weight,t))
    }
}

struct JoyMotion {
    private var pending: JoyCue?
    private(set) var active: JoyCue?
    private(set) var began: JoyCue?
    private(set) var interrupted = false
    private(set) var elapsed: Float = 0
    private var anchor: CGPoint?
    private var quiet = 0.0, waiting = 0.0
    private var last: JoyPose?
    private var leaving: PoseReturn?
    private var nextPreview = 0, nextPaw = false
    var pouting: Bool { active?.kind == .pout || pending?.kind == .pout }
    var busy: Bool { pending != nil || active != nil || leaving != nil }

    mutating func request(_ event: AffinityEvent, level: Int, promoted: Bool, preview: Bool = false, remark: Remark? = nil) {
        guard promoted || (pending?.promoted != true && active?.promoted != true) else { return }
        let kind: JoyKind
        if promoted {
            kind = JoyCue.celebration(max(0,level - 2))
        } else if let remark {
            switch remark {
            case .tired, .sulk: kind = .pout
            case .welcome: kind = .highFive
            case .forgive: kind = .nuzzle
            }
        } else if preview {
            kind = JoyCue.celebration(nextPreview)
            nextPreview = (nextPreview + 1) % 3
        } else if event == .pet {
            kind = nextPaw ? .highFive : .nuzzle
            nextPaw.toggle()
        } else if event == .yarn {
            kind = .bow
        } else { return }
        pending = JoyCue(kind:kind, level:level, event:event, promoted:promoted, preview:preview, remark:remark)
        quiet = 0; waiting = 0; anchor = nil
        release()
    }

    // Turning off chatter must not cancel an earned celebration or an ordinary pat.
    mutating func cancelRemarks() -> Bool {
        if pending?.remark != nil { pending = nil }
        guard active?.remark != nil else { return false }
        release()
        return true
    }

    private mutating func release() {
        if let last { leaving = PoseReturn(last) }
        active = nil; last = nil
    }

    mutating func step(_ dt: Double, _ m: MouseSample, _ a: Animator, reduced: Bool = false) -> JoyPose? {
        began = nil; interrupted = false
        guard busy else { return nil }
        let pressing = m.left || m.right || m.other || m.leftClicks + m.rightClicks + m.otherClicks > 0
        let moved = anchor.map { hypot(m.p.x - $0.x, m.p.y - $0.y) > 4 } ?? false
        let interrupt = (pressing && !pouting) || a.act == .drag || m.scroll != 0 || m.volume != nil || m.typed || moved
        if anchor == nil || interrupt { anchor = m.p }
        if let cue = pending {
            waiting += dt
            let blocked = interrupt || a.act == .drag || a.act == .roll || a.act == .fall || a.act == .purr ||
                (cue.promoted && !a.finished && [.leftPaw,.rightPaw,.bothPaws,.meow].contains(a.act))
            quiet = blocked ? 0 : quiet + dt
            // Defer a real promotion until the button is released. Never play a stale gesture.
            if quiet >= 0.065 {
                pending = nil; began = cue; elapsed = 0; anchor = m.p
                if !reduced { active = cue }
            } else if waiting > (cue.promoted ? 12 : 3) { pending = nil }
        }
        if reduced {
            interrupted = active != nil
            active = nil; leaving = nil; last = nil; return nil
        }
        if interrupt, active != nil { interrupted = true; release() }
        let base = JoyPose(pose:a.pose, heading:a.heading + a.spin, eyes:a.eyes, weight:0)
        var current = base
        if let cue = active {
            elapsed += Float(dt)
            if elapsed >= cue.kind.duration { active = nil; last = nil }
            else {
                current = JoyPose.sample(cue.kind,time:elapsed,from:base.pose,heading:base.heading,eyes:base.eyes)
            }
        }
        if leaving != nil {
            if let mixed = leaving?.advance(to:current, dt:Float(dt), duration:0.099) {
                current = mixed
            } else { leaving = nil }
        }
        last = active == nil && leaving == nil ? nil : current
        return last
    }
}

enum Remark: String, CaseIterable { case tired, sulk, forgive, welcome }

/// Only retain a short click count. No event coordinates, keystrokes or app names.
struct Temper {
    private var clicks: [Double] = [], pets: [Double] = []
    private var nextHuff = 0.0
    private var lastActive: Double?, lastWelcome = -3600.0
    private var homecoming: Double?
    private var until = -1.0
    private var previousPet = -1.0
    /// One continuous burst on the portrait should not both cause a huff and
    /// forgive it. A short pause marks a new, intentional pat.
    mutating func continuingBurst(at now:Double, pouting:Bool) -> Bool {
        let repeated = now - previousPet < 0.36
        previousPet = now
        return repeated && (now < until || pouting)
    }
    // A mute ends the conversation. Do not start it again just because the
    // user tried the switch twice while the cooldown was still running.
    mutating func mute() {
        let huff = nextHuff, welcome = lastWelcome
        self = Temper()
        nextHuff = huff; lastWelcome = welcome
    }

    mutating func sulk(at now:Double) { until = now + 8 }
    mutating func forgive(at now:Double) -> Bool {
        guard now < until else { return false }
        until = -1; return true
    }

    mutating func tap(at now:Double, portrait:Bool, count:Int = 1) -> Bool {
        guard now >= nextHuff else { return false }
        clicks.removeAll { now - $0 > 3 }
        pets.removeAll { now - $0 > 3 }
        if portrait { pets.append(now) }
        else { clicks.append(contentsOf: repeatElement(now,count:min(10,max(0,count)))) }
        guard clicks.count >= 10 || pets.count >= 5 else { return false }
        clicks.removeAll(keepingCapacity:true); pets.removeAll(keepingCapacity:true)
        nextHuff = now + 90
        return true
    }

    mutating func returned(at now:Double, active:Bool, safe:Bool) -> Bool {
        if active {
            if let lastActive, now - lastActive >= 600, now - lastWelcome > 1800 { homecoming = now }
            lastActive = now
        }
        guard let arrival = homecoming else { return false }
        if now - arrival > 16 { homecoming = nil; return false }
        guard safe, now - arrival > 0.8 else { return false }
        homecoming = nil; lastWelcome = now
        return true
    }
}
