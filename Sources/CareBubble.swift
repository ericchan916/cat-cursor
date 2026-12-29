import AppKit
import SwiftUI

/// A separate click-through panel. Fits beside either the real cursor or the menu,
/// without ever stealing focus, asking for notifications, or recording input.
@MainActor
final class CareBubble {
    private(set) var panel:NSWindow?
    private var dismissal: DispatchWorkItem?
    private var followup: DispatchWorkItem?
    private var origin:CGPoint?
    private(set) var prompt: String?
    private var courtesy = false
    private var protectUntil = 0.0

    static func place(size:CGSize, anchor:CGRect, in frame:CGRect) -> CGRect {
        let margin:CGFloat = 7
        let left = anchor.minX - margin - size.width, right = anchor.maxX + margin
        let x = right + size.width <= frame.maxX || left < frame.minX ? right : left
        func fit(_ n:CGFloat,_ lo:CGFloat,_ hi:CGFloat) -> CGFloat { max(lo,min(hi,n.rounded())) }
        return CGRect(x:fit(x,frame.minX,frame.maxX-size.width),
                      y:fit(anchor.midY-size.height/2,frame.minY,frame.maxY-size.height),
                      width:size.width,height:size.height)
    }
    func hide() {
        dismissal?.cancel(); dismissal = nil; followup?.cancel(); followup = nil
        panel?.orderOut(nil); panel = nil; origin = nil; prompt = nil
    }
    func moved(_ m:MouseSample) {
        guard let origin, CACurrentMediaTime() > protectUntil else { return }
        if m.scroll != 0 || m.typed || m.rightClicks > 0 || (!courtesy && (m.left || m.leftClicks > 0))
            || hypot(origin.x - m.p.x,origin.y - m.p.y) > 28 { hide() }
    }
    func then(_ delay:Double,_ action:@escaping @MainActor () -> Void) {
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.panel != nil else { return }
            MainActor.assumeIsolated { action() }
        }
        followup = task; DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:task)
    }
    func show(_ text:String, symbol:String, near point:CGPoint, size:CGFloat, look:Look,
              menu:CGRect?, prompt:String, duration:Double = 5.5) {
        hide()
        let anchor = menu.map { CGRect(x:$0.minX+14,y:$0.maxY-132,width:$0.width-28,height:72) }
            ?? CGRect(x:point.x-size*0.53,y:point.y+size*0.35,width:size*1.06,height:size*0.65)
        let midpoint = CGPoint(x:anchor.midX,y:anchor.midY)
        guard let screen = NSScreen.screens.first(where:{ $0.frame.contains(midpoint) })
                ?? NSScreen.screens.first(where:{ $0.frame.contains(point) }) ?? NSScreen.main else { return }
        let safe = screen.visibleFrame.insetBy(dx:5,dy:5)
        let font = NSFont.systemFont(ofSize:14,weight:.semibold)
        let lineWidth = (text as NSString).size(withAttributes:[.font:font]).width
        var displayText = text
        if lineWidth > 240, let i = text.dropFirst(text.count/3).firstIndex(of:"，") {
            displayText.insert("\n",at:text.index(after:i))
        }
        let widest = displayText.components(separatedBy:"\n").map {
            ($0 as NSString).size(withAttributes:[.font:font]).width
        }.max() ?? lineWidth
        let width = min(245,ceil(widest)+4,safe.width-80)
        let body = HStack(alignment:.center,spacing:9) {
            Image(systemName:symbol).font(.system(size:16,weight:.semibold))
                .foregroundStyle(look == .yarn ? look.accent : look.soft).accessibilityHidden(true)
            Text(displayText).font(Font(font)).foregroundStyle(Color.hex("49292B"))
                .lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                .frame(width:width,alignment:.leading)
        }.padding(.horizontal,14).padding(.vertical,11)
            .background(look.card,in:RoundedRectangle(cornerRadius:17,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:17,style:.continuous).stroke(look.soft.opacity(0.24),lineWidth:1))
            .compositingGroup().shadow(color:.black.opacity(0.16),radius:4,x:0,y:2).padding(8)
            .preferredColorScheme(.light)
        let host = NSHostingView(rootView:body)
        let box = Self.place(size:host.fittingSize,anchor:anchor,in:safe)
        let win = overlayWindow(box.size,level:2004)
        win.contentView = host; win.setFrameOrigin(box.origin)
        self.panel = win; self.prompt = prompt; courtesy = prompt == "mood"; origin = NSEvent.mouseLocation
        protectUntil = CACurrentMediaTime() + 0.18
        // Give the text a brief fade, with no movement of the window or focus.
        let gentle = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if gentle { win.alphaValue = 0 }
        win.orderFrontRegardless()
        if gentle {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.13
                context.timingFunction = CAMediaTimingFunction(name:.easeOut)
                win.animator().alphaValue = 1
            }
        }
        NSAccessibility.post(element:host,notification:.announcementRequested,
            userInfo:[.announcement:text,.priority:NSAccessibilityPriorityLevel.low.rawValue])
        let task = DispatchWorkItem { [weak self,weak win] in
            guard let self, let win, self.panel === win else { return }
            guard gentle else { self.hide(); return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name:.easeIn)
                win.animator().alphaValue = 0
            } completionHandler: { [weak self,weak win] in
                DispatchQueue.main.async {
                    guard let self, let win, self.panel === win else { return }
                    self.hide()
                }
            }
        }
        dismissal = task
        DispatchQueue.main.asyncAfter(deadline:.now()+duration,execute:task)
    }
}
