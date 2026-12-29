import AppKit

/// One frame of mouse state. The live app reads it from the system; the self-test feeds a script.
struct MouseSample {
    var p = CGPoint.zero
    var left = false, right = false, other = false        // currently held
    var leftClicks = 0, rightClicks = 0, otherClicks = 0  // new presses since last frame
    var scroll: CGFloat = 0
    var volume: Float? = nil                              // set when the volume just changed
    var busy = false, small = false, typed = false
}

/// Decides what the cat does and where it stands. Position is the cat's feet, in screen points.
final class Follower {
    private(set) var anim = Animator()
    var pos = CGPoint(x: 400, y: 400)
    var size: CGFloat = 1                 // points per rig unit
    var allowSleep = true
    var toy = Plaything.none              // what it plays with when nothing happens
    private(set) var shrink: CGFloat = 1
    private(set) var idle: Double = 0
    private(set) var gap: CGFloat = 0
    private(set) var cue: Act?            // set for the one frame where a move with a sound begins
    private var last: CGPoint?
    private var trail: CGPoint?           // dragged behind the pointer like a leash, so the cat faces where it is going
    private var velocity = 0.0
    private var wanted: Float = -2.3
    private var downAt: CGPoint?, dragging = false, scrollIdle: Double = 9
    private var landing: RollLanding?
    private var reversals: [(at: Double, speed: Double)] = [], dirX: CGFloat = 0, runX: CGFloat = 0, runStart: Double = 0
    private var clock: Double = 0, cooldown: Double = 0, nextStretch = 14.0
    private(set) var calm: Double = 0
    private var playFrom = 12.0, playFor = 15.0     // calm: no mouse and no keyboard

    // Finish on the paws, in the direction of the last wheel tick. Ease toward
    // the next full rotation, preserving the initial speed as far as space allows.
    private struct RollLanding {
        let distance: Float, duration: Float, tangent: Float
        var elapsed: Float = 0

        init(_ a: Animator) {
            let direction: Float = a.rollSpeed < 0 ? -1 : 1
            let angle = wrapAngle(a.rollAngle) * direction
            let remaining = angle > 0 ? 2 * Float.pi - angle : -angle
            distance = direction * remaining
            duration = max(0.09, remaining * 0.072)
            tangent = min(2.5, abs(a.rollSpeed) * duration / max(remaining, 0.001))
        }

        mutating func advance(_ dt: Float) -> Float {
            func position(_ t: Float) -> Float {
                let x = clamp01(t / duration)
                return distance * (smooth(x) + tangent * x * (1-x) * (1-x))
            }
            let previous = position(elapsed)
            elapsed += dt
            return (position(elapsed) - previous) / dt
        }
    }

    func step(_ dt: Double, _ m: MouseSample) {
        clock += dt; cooldown -= dt; cue = nil
        let from = last ?? m.p; last = m.p
        let dx = m.p.x - from.x, moved = hypot(dx, m.p.y - from.y)
        let wasIdle = idle
        if moved > 0.01 || m.leftClicks + m.rightClicks + m.otherClicks > 0 || m.scroll != 0 { idle = 0 } else { idle += dt }
        if idle < wasIdle { nextStretch = .random(in: 12...17) }
        if idle == 0 || m.typed { if calm > 0 { playFrom = .random(in: 11...14); playFor = .random(in: 14...20) }; calm = 0 } else { calm += dt }
        shrink += ((m.small ? 0.62 : 1) - shrink) * CGFloat(1 - exp(-12 * dt))
        let k = size * shrink, act = anim.act

        // Shake: several quick left-right reversals. Speed tells petting from shaking.
        // Clear on both press and release. A drag cannot donate its direction
        // changes to the next free shake, even when the final move and up coincide.
        if anim.held || m.left || m.right || m.other || m.leftClicks + m.rightClicks + m.otherClicks > 0 || m.scroll != 0 {
            reversals.removeAll(keepingCapacity:true)
            runX = 0; dirX = 0
        } else if dx != 0 {
            if dx * dirX < 0 {
                if abs(runX) > 14, clock - runStart < 0.6 { reversals.append((clock, Double(abs(runX)) / max(0.01, clock - runStart))) }
                runX = 0; runStart = clock
            }
            if runX == 0 { runStart = clock - dt }
            runX += dx; dirX = dx
        }
        reversals.removeAll { clock - $0.at > 1.3 }
        var shake: Act?
        if reversals.count >= 5, cooldown <= 0, !m.left {
            let v = reversals.map(\.speed).reduce(0, +) / Double(reversals.count)
            shake = v > 1100 ? .fall : .purr
            reversals.removeAll(); cooldown = 3
        }

        // Where to look and stand: paws just behind the pointer.
        let reach: Float = 33
        func paw(_ h: Float) -> CGPoint { let g = projectGround(cos(h) * reach, sin(h) * reach); return CGPoint(x: CGFloat(g.x) * k, y: CGFloat(g.y) * k - 1) }
        let to = CGPoint(x: m.p.x - pos.x, y: m.p.y - pos.y), dist = hypot(to.x, to.y)
        let tail = trail ?? m.p, pull = CGPoint(x: m.p.x - tail.x, y: m.p.y - tail.y), leash = hypot(pull.x, pull.y), reachLeash = 12 * k
        trail = tail
        // Rounding can leave the leash a fraction longer than its limit when
        // the mouse stops. Only a real movement should request a new heading.
        let settling = idle > 0.35 && !m.left && !m.right && !m.other && act != .fall && act != .purr
        if moved > 0 && leash > reachLeash {
            trail = CGPoint(x: m.p.x - pull.x / leash * reachLeash, y: m.p.y - pull.y / leash * reachLeash)
            wanted = atan2(Float(pull.y) / 0.62, Float(pull.x))
        }
        else if settling {
            // Settle facing the viewer, so the body never hides what the pointer is on for long.
            wanted = cos(wanted) <= 0 ? -2.35 : -0.8
        }
        let locked = (act == .fall || act == .purr) && !anim.finished
        if !locked || act == .fall && anim.t < 0.8 {
            var turn = wrapAngle(wanted - anim.heading)
            // Turn around through the front, so the face stays in view.
            if !settling && !locked, abs(turn) > 2.2, sin(wanted) < 0.4, sin(anim.heading + turn / 2) > 0.1 { turn -= turn > 0 ? 2 * .pi : -2 * .pi }
            // Face the viewer along the short arc. During the return, ease into
            // the pivot instead of launching another sprint around a still pointer.
            let limit: Float = settling ? 6 * smooth(Float((idle - 0.35)/0.12)) : locked ? 4 : 15
            let maxTurn = Float(dt) * limit
            let now = max(-maxTurn, min(maxTurn, turn * Float(1 - exp((settling ? -8 : -18) * dt))))
            anim.heading = wrapAngle(anim.heading + now)
            anim.turnRate += (now / Float(dt) - anim.turnRate) * Float(1 - exp(-20 * dt))
        } else { anim.turnRate = 0 }
        let q = paw(anim.heading), goal = CGPoint(x: m.p.x - q.x, y: m.p.y - q.y)
        let ex = goal.x - pos.x, ey = goal.y - pos.y, err = hypot(ex, ey)
        gap = dist
        var speed: CGFloat = 0
        // Busy spinning or purring: stay put, but glide along if the pointer leaves.
        let pullIn = locked ? max(0, 1 - 90 / max(err, 1)) : 1
        if pullIn > 0 {
            // Keep the relaxed gait for small corrections. Add damping at speed so the paws
            // catch up on a long sweep, with a bounded gap even across two displays.
            let chase = Double(smooth(Float((err - 12) / 65)))
            let rate = m.left ? 22.0 + 21 * chase : 11.0 + 19 * chase
            let limit: CGFloat = m.left ? 59 : 88
            let f = max(CGFloat(1 - exp(-rate * dt)), 1 - limit / max(1,err)) * pullIn
            pos.x += ex * f; pos.y += ey * f
            speed = err * f / CGFloat(dt)
        }
        let unit = speed / k   // rig units per second
        let push = (Double(unit) - velocity) * (1 - exp(-9 * dt)); velocity += push
        anim.push = max(-1, min(1, Float(push / dt) / 2200))

        // Pick the move, most urgent first.
        anim.held = m.left || m.right || m.other
        // Up and down can share a display tick. A new press starts its own drag.
        if m.leftClicks > 0 { downAt = m.p; dragging = false }
        if !m.left { downAt = nil; dragging = false } else if let d = downAt, hypot(m.p.x - d.x, m.p.y - d.y) > 6 { dragging = true }
        scrollIdle = m.scroll != 0 ? 0 : scrollIdle + dt
        if m.scroll != 0 || act != .roll { landing = nil }
        else if scrollIdle >= 0.055 && landing == nil { landing = RollLanding(anim) }
        let rolling = act == .roll && (landing.map { $0.elapsed < $0.duration } ?? true)
        let moving = unit > 26 || err > 9 * k
        if let s = shake {
            if s == .fall { wanted = cos(anim.heading) <= 0 ? -2.75 : -0.4 }
            anim.play(s, restart: true); cue = s
        }
        else if m.leftClicks > 0 { anim.play(.leftPaw, restart: true); cue = .leftPaw }
        else if m.rightClicks > 0 { anim.play(.rightPaw, restart: true); cue = .rightPaw }
        else if m.otherClicks > 0 { anim.play(.bothPaws, restart: true); cue = .bothPaws }
        else if dragging { anim.play(.drag) }
        else if let v = m.volume {
            anim.loudness = v
            let again = act == .meow
            anim.play(.meow, restart: true); cue = .meow
            if again { anim.step(0.13) }          // already talking: skip the pop-in
        }
        else if act.duration != nil, !anim.finished, !(moving && (act == .stretch || act == .wake) && dist > 70 * k) { }
        else if m.scroll != 0 || rolling { if act != .roll { cue = .roll }; anim.play(.roll) }
        else if moving {
            if act == .sleep, anim.t > 3, dist < 90 * k { anim.play(.wake) }
            else { anim.play(!settling && unit > (act == .run ? 190 : 260) ? .run : .walk) }
        }
        else if m.busy { anim.play(.loading) }
        else if act == .sleep, idle < 0.1 { anim.play(.wake) }
        else if idle > (toy == .none ? 40 : 80), allowSleep { anim.play(.sleep) }
        else if toy != .none, calm > playFrom {
            anim.toys = toy
            if calm < playFrom + playFor { anim.play(.play) } else { playFrom = calm + .random(in: 8...14); playFor = .random(in: 14...20); anim.play(.sit) }
        }
        else if idle > 6 { if idle > nextStretch { nextStretch = idle + .random(in: 14...24); anim.play(.stretch, restart: true) } else { anim.play(.sit) } }
        else { anim.play(.idle) }

        anim.gait = anim.act == .run ? Float(min(3.4, max(2, unit / 120))) : Float(min(2.6, max(1.1, unit / 55)))
        if m.scroll != 0 { anim.rollSpeed = max(4, min(16, Float(abs(m.scroll)) * 1.1 + 4)) * (m.scroll > 0 ? -1 : 1) }
        else if anim.act == .roll, let speed = landing?.advance(Float(dt)) { anim.rollSpeed = speed }
        anim.step(Float(dt))
    }
    // The overlay calls this when it (re)opens. Never resume a paused tumble,
    // held button, direction history or previous display's pointer trail.
    func jump(to p: CGPoint) {
        if last != nil { anim = Animator() }
        pos = p; last = p; trail = nil; wanted = anim.heading
        velocity = 0; gap = 0; shrink = 1; idle = 0; calm = 0; cue = nil
        downAt = nil; dragging = false; scrollIdle = 9; landing = nil
        reversals.removeAll(keepingCapacity:true); dirX = 0; runX = 0
        clock = 0; cooldown = 0; nextStretch = 14; playFrom = 12; playFor = 15
    }
}
