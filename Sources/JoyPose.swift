import Foundation
import simd

enum JoyKind: String, CaseIterable {
    case cheer, doubleHop, twirl, nuzzle, highFive, bow, pout

    var duration: Float {
        switch self {
        case .cheer: return 1.26
        case .doubleHop: return 1.60
        case .twirl: return 1.54
        case .nuzzle: return 1.04
        case .highFive: return 0.97
        case .bow: return 1.02
        case .pout: return 4.15
        }
    }
}

/// A short performance layered over the live animator. Sampling has no side effects:
/// the follower and the ordinary animation keep running underneath throughout.
struct JoyPose {
    var pose: Pose
    var heading: Float
    var eyes: EyeMode
    var weight: Float = 1

    static func sample(_ kind: JoyKind, time: Float, from pose: Pose, heading: Float, eyes: EyeMode) -> JoyPose {
        let u = time / kind.duration
        guard u > 0 && u < 1 else { return JoyPose(pose: pose, heading: heading, eyes: eyes, weight: 0) }
        func span(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
            smooth((u - a) / (b - a)) * smooth((d - u) / (d - c))
        }

        var p = Pose()
        var weight = span(0, 0.18, 0.80, 1)
        var turn: Float = 0
        var smile: Float = 0
        var expression = EyeMode.happy
        let phase = 2 * Float.pi * u

        switch kind {
        case .cheer, .doubleHop, .twirl:
            let twice = kind == .doubleHop
            let spin = kind == .twirl
            let second = twice && u >= 0.455
            let launch: Float = twice ? (second ? 0.51 : 0.155) : 0.20
            let land: Float = twice ? (second ? 0.798 : 0.40) : (spin ? 0.74 : 0.674)
            let flight = clamp01((u - launch) / (land - launch))
            let arc = 4 * flight * (1 - flight)
            let arms = span(launch - 0.035, launch + 0.114, land - 0.115, land + 0.018)
            let dip = span(0.012, 0.113, 0.119, 0.20)
            let reload = twice ? span(0.40, 0.447, 0.452, 0.51) : 0
            let finish: Float = twice ? 0.798 : land
            let cushion = span(finish, finish + 0.055, finish + 0.057, finish + 0.147)
            // Loose joints settle after the torso. Keep the rebound above planted paws.
            let settle = span(finish + 0.055, finish + 0.138, finish + 0.142, finish + 0.21)
            let earLag = span(finish - 0.002, finish + 0.060, finish + 0.068, finish + 0.148)
                + (twice ? 0.68 * span(0.398, 0.452, 0.458, 0.535) : 0)
            let push = span(launch - 0.04, launch + 0.018, launch + 0.028, launch + 0.10)
            let crouch = (twice ? span(0, 0.071, 0.080, 0.155) : dip) + 0.74 * reload + 0.82 * cushion
            let lean: Float = twice ? (second ? -1 : 1) : 0
            let reach = lean * arms
            let up: Float = (twice ? 46 : 57.5) * arms
            // Sweep outward before lifting, and carry the raised paw with the head tilt.
            let spread = 31 * arms + 8 * sin(arms * .pi)
            let wave: Float = twice ? 0 : 2.4 * arms * sin(phase * 3)
            let height: Float = twice ? (second ? 29 : 18) : (spin ? 31 : 28)

            // Push off from both hind feet, reach out, then put the feet down before
            // bending the legs. Only the centre of mass follows the ballistic arc.
            weight = span(0, twice ? 0.122 : 0.17, finish + 0.054, 1)
            p.lift = height * arc
            p.squash = 0.048 * arc - 0.087 * crouch + 0.017 * settle
            p.hip += V3(8 * arms, -3 * reach, -7 * arms - 6 * crouch)
            p.chest += V3(-5 * arms, 4 * reach, 9 * arms - 9 * crouch)
            p.head += V3(-7 * arms, 5 * reach, 10 * arms - 10 * crouch)
            p.fl += V3(-6 * arms, spread + 5 * reach, up + 9 * reach + wave)
            p.fr += V3(-6 * arms, -spread + 5 * reach, up - 9 * reach - wave)
            p.hl += V3(15 * arms, 8 * arms, 1.5 * arms - 2 * reach)
            p.hr += V3(15 * arms, -8 * arms, 1.5 * arms + 2 * reach)
            p.headRoll = -0.31 * reach + 0.105 * sin(phase * 2) * arc
            p.headPitch += 0.25 * arms - 0.12 * crouch - 0.046 * earLag + 0.041 * settle
            p.earBack = 0.33 * crouch + 0.28 * arc + 0.19 * push + 0.30 * earLag
            p.mouth = 0.96 * arms
            p.tailUp = 0.7 + 0.26 * crouch - 0.46 * arms + 0.21 * earLag - 0.10 * settle
            p.tailSide = -0.95 + 0.29 * sin(phase * 1.5)
            p.tailCurl = 0.16 + 0.085 * sin(phase * 2 - 0.8)
            smile = span(launch - 0.025, launch + 0.045, land + 0.012, land + 0.083)
            if twice { smile = span(0.13, 0.2, 0.81, 0.88) }
            if spin {
                // Wind up, hold eye contact through the turn, let the tail trail.
                let winding = span(0, 0.144, 0.158, 0.30)
                turn = 2 * .pi * smooth(flight) - 0.44 * winding + 0.18 * cushion
                p.headYaw = -0.41 * sin(2 * .pi * flight) + 0.34 * winding
                p.headRoll += 0.18 * arc
                p.tailSide += 1.95 * arc
                p.tailSideCurl = 0.15 * arc
                p.hl.x -= 10 * arms
                p.hr.x += 8 * arms
            }

        case .pout:
            // Shake the front paws in turn, swivel on the haunches and peek back.
            let shake = span(0.03,0.095,0.265,0.355)
            let away = span(0.34,0.495,0.79,0.945)
            let peek = span(0.649,0.755,0.805,0.91)
            let flinch = span(0.579,0.611,0.618,0.656)
            let blink = span(0.639,0.654,0.661,0.676)
            let wave = sin(phase * 10.5) * shake
            weight = span(0,0.072,0.936,1)
            p.hip = V3(-9,0,18); p.chest = V3(4,0,36)
            p.hl = V3(3,11,5); p.hr = V3(3,-11,5)
            p.fl = V3(14 + 14*shake,7 + 12*shake,5 + 20*shake + 9*wave)
            p.fr = V3(14 + 14*shake,-7 - 12*shake,5 + 20*shake - 9*wave)
            p.head = V3(9,0,60 + 1.8*wave - 4*away + 3*shake)
            p.earBack = 0.50*shake + 0.36*away - 0.2*peek + 0.24*flinch
            p.headRoll = -0.17*wave + 0.27*peek
            p.headPitch = 0.16 + 0.18*shake + 0.25*peek
            p.headYaw = -peek - 0.1*flinch
            p.mouth = shake*(0.4 + 0.22*sin(phase*9))
            p.tailUp = 0.40 + 0.25*peek
            p.tailSide = (0.68 - 0.32*away)*sin(phase*3.7) + 0.25*flinch
            p.tailSideCurl = 0.18*sin(phase*3.7 - 0.9)
            p.tailCurl = 0.06
            turn = 2.84*away - 0.90*peek
            expression = .closed
            smile = span(0.04,0.096,0.39,0.45) + blink

        case .nuzzle, .highFive:
            // Sit on the haunches so a paw or cheek can come forward independently.
            p.hip = V3(-8, 0, 17)
            p.chest = V3(4, 0, 38)
            p.head = V3(9, 0, 63)
            p.fl = V3(12, 6, 5)
            p.fr = V3(12, -6, 5)
            p.hl = V3(5, 11, 5)
            p.hr = V3(5, -11, 5)
            p.hipR = 18
            p.tailBase = V3(-13, 0, -10)
            p.tailUp = 0.08 + 0.14 * sin(phase)
            p.tailSide = -1.12
            p.tailSideCurl = -0.19
            p.tailCurl = 0.18 + 0.075 * sin(phase - 0.6)
            if kind == .nuzzle {
                let lean = span(0.08, 0.35, 0.64, 0.928)
                let rub = span(0.31, 0.55, 0.598, 0.84)
                p.chest += V3(3, 10, -1) * lean
                p.head += V3(6 * lean, 18 * lean, 11 * rub - 7 * lean)
                p.headRoll = 0.33 * lean - 0.83 * rub
                p.headPitch += 0.07 * lean + 0.23 * rub
                p.headYaw = -0.28 * lean
                p.earBack = 0.43 * lean
                p.tailCurl += 0.085 * rub
                p.earBack += 0.23 * span(0.53,0.62,0.633,0.78)
                p.tailSideCurl += 0.16 * span(0.4,0.68,0.72,0.944)
                smile = span(0.15, 0.304, 0.65, 0.815)
                expression = .closed
            } else {
                let raise = span(0.108, 0.34, 0.704, 0.899)
                let wave = sin((u - 0.276) * 8 * .pi) * raise
                p.fl += V3(-5 * raise, 32 * raise + 4 * wave + 8 * sin(raise * .pi), 53 * raise - 8 * wave)
                p.chest += V3(2, -1, 3) * raise
                p.head += V3(7 * raise, -6 * raise, 3 * raise + 2 * wave)
                p.headRoll = 0.32 * raise + 0.075 * wave
                p.headPitch += 0.16 * raise
                p.mouth = 0.69 * raise
                p.earBack = 0.35 * span(0.57, 0.65, 0.67, 0.78)
                smile = span(0.282, 0.36, 0.64, 0.746)
            }

        case .bow:
            let stretch = span(0.032, 0.334, 0.68, 0.93)
            let wiggle = sin(phase * 2.75 - 0.9) * stretch
            turn = 0.7 * stretch
            p.hip += V3(3 * stretch, 7 * wiggle, 5 * stretch)
            p.chest += V3(4, 0, -15) * stretch
            p.head += V3(stretch, -2 * wiggle, -17 * stretch + 1.1 * wiggle)
            p.fl += V3(22, 7, 0) * stretch
            p.fr += V3(22, -7, 0) * stretch
            p.headYaw = -0.47 * stretch
            p.headPitch += 0.18 * stretch
            p.headRoll = -0.13 * wiggle
            p.tailUp += 0.27 * stretch
            p.tailSide = -0.62 * wiggle
            p.tailSideCurl = 0.25 * stretch
            p.tailCurl += 0.064 * wiggle
            p.earBack = 0.31 * stretch
            smile = span(0.588, 0.67, 0.707, 0.826)
        }

        p.eyeOpen = 1 - smile
        let look = heading + wrapAngle(-Float.pi / 2 - heading) * weight + turn
        let mode = weight < 0.5 ? eyes : (smile > 0.7 ? expression : .open)
        return JoyPose(pose: blend(pose, p, weight), heading: wrapAngle(look), eyes: mode, weight: weight)
    }

    static func blend(_ base: Pose, _ target: Pose, _ weight: Float) -> Pose {
        if weight <= 0 { return base }
        if weight >= 1 { return target }
        // Pose is a packed collection of Float joints, as in Pose.spring.
        var result = base
        withUnsafeMutableBytes(of: &result) { dst in
            withUnsafeBytes(of: target) { src in
                let x = dst.bindMemory(to: Float.self), y = src.bindMemory(to: Float.self)
                for i in x.indices { x[i] = mix(x[i], y[i], weight) }
            }
        }
        return result
    }
}

#if !JOY_LOGIC_TESTS
extension JoyPose {
    /// Keep the claws beyond the cheeks and behind the dog's floppy ears.
    /// Leave extra clearance for custom head, ear, body and tail sizes.
    func fitting(_ style: Style) -> JoyPose {
        var result = self
        var p = pose
        let size = clamp01((style.head - 1) * 4)
        let breadth = clamp01((style.chub - 1) / 0.35)
        // The lowest part of a play bow and the side lean are tight on large heads.
        let bow = weight * smooth((p.fl.x - 25) / 10) * smooth((24 - p.chest.z) / 5)
        let shake = weight * smooth((p.fl.x - 17) / 9) * smooth((p.chest.z - 29) / 5)
        p.head.z += 6 * size * bow + 4 * size * shake
        if style.animal == .dog {
            let floppy = clamp01((style.ears - 1) * 2)
            let lean = weight * smooth((p.head.y - 6) / 12)
            p.earBack += (0.5 * bow + 0.35 * shake) * floppy
            p.headRoll *= 1 - 0.93 * lean * floppy
            p.head.z += (7 * lean + (3 + 6 * (1 - size)) * bow + 8 * shake * (1 - size)) * floppy
        }
        let left = weight * smooth((p.fl.y - 20) / 14)
        let right = weight * smooth((-p.fr.y - 20) / 14)
        let lifted = max(left, right)
        if lifted > 0 {
            p.fl.y += 6 * max(size, breadth) * left
            p.fr.y -= 6 * max(size, breadth) * right
            p.head.x += 6 * size * lifted
            if style.animal == .dog {
                p.fl.x -= 11 * left
                p.fr.x -= 11 * right
                p.head.x += 3 * lifted
                p.earBack *= 1 - lifted
                p.headYaw *= 1 - 0.85 * lifted
            }
        }
        if style.accessory == .collar || style.accessory == .bow || style.accessory == .cape {
            // Stretch into the leap so a broad chest can't poke through the neck band.
            let stretch = 0.20 * p.lift * max(size, breadth) * weight
            p.head.z += stretch
            p.lift -= stretch
            p.chestR -= 3.5 * breadth * lifted
        }
        let bulk = breadth * weight * smooth((p.hip.z - 18) / 8)
        p.hl.y += 5 * bulk
        p.hr.y -= 5 * bulk
        p.hip.z += 3 * bulk
        if style.accessory == .cape {
            // Route the tail around one side of the cape throughout the spin.
            let sweep = smooth(weight * 2)
            let trail = sin(sweep * .pi)
            p.tailBase += (V3(-3, -15.5 - 2 * bulk, -2) - p.tailBase) * sweep
            p.tailBase.x -= (2 + min(style.fluff, 3) * 2.4) * trail
            if style.animal == .dog {
                // A dog's raised forearms move backwards to clear its ears.
                p.tailBase.x -= 6 * lifted
            }
            p.tailSide = mix(p.tailSide, -1.39, sweep * sweep)
            p.tailUp = mix(p.tailUp, min(p.tailUp, 0.26), sweep) - 0.57 * trail
        } else {
            p.tailBase *= 1 + 0.54 * bulk
        }
        result.pose = p
        guard style.animal == .bunny else { return result }
        // Long ears trail further back as they approach the canvas edge.
        let height = (pose.head.z * (1 + pose.squash) + pose.lift) * 0.9075
        let ears = (10 + 46 * style.ears * 0.94) * style.head * 1.1
        let room = canvasH - originU.y - height - 3.6 - 3.4 * style.outlineWidth
        let flex = clamp01((ears - room + 11) / 49) * smooth(weight * 2)
        guard flex > 0 else { return result }
        result.pose.earBack += 0.73 * flex
        result.pose.headPitch += 0.135 * flex
        result.pose.lift *= 1 - 0.12 * flex
        return result
    }
}
#endif
