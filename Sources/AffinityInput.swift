import Foundation

/// A press is either a click or a drag. Wheel and mouse button actions can arrive together.
/// No coordinates, input contents or samples are retained.
struct AffinityInput {
    private var pendingClicks = 0
    private(set) var clickCount = 0
    private var scrollGap = 1.0
    private var wasDragging = false

    mutating func sample(_ mouse: MouseSample, cue: Act?, action: Act,
                         ignored: Bool, dt: Double) -> [AffinityEvent] {
        var events: [AffinityEvent] = []
        scrollGap += dt
        clickCount = 0
        defer { if !mouse.left { wasDragging = false } }
        guard !ignored else {
            pendingClicks = 0
            if mouse.scroll != 0 { scrollGap = 0 }
            if mouse.left { wasDragging = true }
            return events
        }
        // Several downs may have arrived before the next refresh. Count the
        // completed taps, leaving only the last held button eligible for a drag.
        let count = min(10,pendingClicks + max(0,min(10,mouse.leftClicks)))
        pendingClicks = mouse.left && count > 0 ? 1 : 0
        clickCount = count - pendingClicks + max(0,min(10,mouse.rightClicks)) + max(0,min(10,mouse.otherClicks))
        if pendingClicks > 0 && mouse.left && action == .drag {
            pendingClicks = 0
            wasDragging = true
            events.append(.drag)
        }
        if clickCount > 0 { events.append(.click) }
        // Read the wheel directly. A paw animation can take precedence over a roll.
        if mouse.scroll != 0 {
            if scrollGap >= 0.32 { events.append(.scroll) }
            scrollGap = 0
        }
        // Reversals from a held drag can trigger the original purr just as the button is released.
        if cue == .purr && !wasDragging { events.append(.pet) }
        return events
    }
}
