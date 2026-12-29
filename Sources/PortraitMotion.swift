import Foundation

/// A small, local look-at response for the menu portrait only. Normalized
/// coordinates never leave the view or get written to the profile.
struct PortraitMotion {
    private var look = SIMD3<Float>.zero
    private var age:Float = 0
    private var resting:Pose?
    private var gesture: JoyKind?, elapsed:Float = 0
    private var retreat:PoseReturn?, last:JoyPose?
    var acting: Bool { gesture != nil || retreat != nil }
    var busy: Bool { acting || look.z > 0.002 }

    mutating func play(_ next:JoyKind?) {
        if let last, gesture != nil || retreat != nil { retreat = PoseReturn(last) }
        gesture = next; elapsed = 0
    }

    mutating func sample(dt:Float, target:SIMD2<Float>?, base:Pose, heading:Float, eyes:EyeMode) -> JoyPose {
        let goal = target.map { SIMD3<Float>($0.x,$0.y,1) } ?? .zero
        let rate:Float = target == nil ? 16 : 11
        look += (goal - look) * (1 - exp(-rate*dt))
        if resting == nil { resting = base }
        if target != nil { age += dt }
        // Hold the current blink phase on exit and dissolve the whole gesture,
        // including the ambient tail pose, as the head eases back to rest.
        let response = smooth(look.z)
        var p = JoyPose.blend(resting ?? base, base, response)
        // Head leads, ear and tail respond a moment later. Ease back to the
        // exact open-menu pose, even if the pointer leaves mid-blink.
        let interest = look.z
        let lift = smooth((age - 0.12) / 0.25) * smooth((0.88 - age) / 0.36)
        let blink = smooth((age - 0.37) / 0.10) * smooth((0.70 - age) / 0.16)
        let wag = sin(age * 4.6) * smooth(age / 0.24) * exp(-age*0.48)
        p.headYaw += 0.28*interest + 0.44*look.x
        p.headRoll += 0.14*look.x + 0.085*lift*response
        p.headPitch += 0.13*look.y + 0.05*lift*response
        p.head.z += 2*interest + 1.2*look.y
        p.earBack += 0.24*lift*response
        p.eyeOpen *= 1 - blink*response
        p.tailSide += 0.34*wag*response
        p.tailCurl += 0.055*wag*response
        var current = JoyPose(pose:p,heading:heading,eyes:eyes,weight:0)
        if let kind = gesture {
            elapsed += dt
            if elapsed < kind.duration {
                current = JoyPose.sample(kind,time:elapsed,from:p,heading:heading,eyes:eyes)
            } else { gesture = nil }
        }
        if retreat != nil {
            if let blended = retreat?.advance(to:current,dt:dt,duration:0.19) { current = blended }
            else { retreat = nil }
        }
        last = current
        return current
    }
}
