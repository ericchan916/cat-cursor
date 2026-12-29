import SwiftUI

// SwiftUI.State as a property wrapper also builds in Command Line Tools without the State macro plug-in.
typealias CursorState<Value> = SwiftUI.State<Value>

struct AffinityMeter: View {
    @ObservedObject var affinity: Affinity
    let id: String
    let look: Look
    let model: Model
    var body: some View {
        let state = affinity.status(for: id)
        let shade = look == .yarn ? look.accent : Color.hex("9D5C10")
        let title = L("bond.title"), stage = L("bond.stage.\(min(5, state.level))")
        let today = L("bond.today", ["n": String(state.today)])
        let fraction = CGFloat(state.total) / CGFloat(max(1, state.goal))
        let score = "\(state.total) / \(state.goal)"
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "heart.fill").font(.system(size: 13)).foregroundStyle(Color.hex("D94463"))
                Text(title).font(.system(size: 13, weight: .bold, design: .rounded))
                Button { model.onPreview?() } label: {
                    HStack(spacing:4) {
                        Text("Lv.\(state.level) · \(stage)")
                        Image(systemName:"play.circle.fill").font(.system(size:13))
                    }.foregroundStyle(shade).padding(.leading,1)
                     .font(.system(size:11.5,weight:.bold,design:.rounded)).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(!model.enabled)
                 .help(L("bond.preview")).accessibilityLabel(L("bond.preview"))
                Spacer(minLength: 2)
                Text(today).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(look.soft)
            }.lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 10) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(look == .yarn ? Color.hex("E8D9CD") : .hex("EEDFB9"))
                        if fraction > 0 {
                            Capsule().fill(look == .yarn ? Color.hex("D64B68") : .hex("C98C20"))
                                .frame(width: max(4, geo.size.width * fraction))
                        }
                    }
                }.frame(height: 7)
                Text(score).font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(look.soft).fixedSize()
            }
        }
        .padding(.horizontal, 18).frame(height: 37)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title).accessibilityValue("Lv.\(state.level) \(stage) · \(score) · \(today)")
        .animation(.easeInOut(duration: 0.28), value: state.total)
        .help(L("bond.help"))
    }
}

struct AffinityPortrait: View {
    let style: Style
    let model: Model
    @CursorState private var hovering = false
    var body: some View {
        Button {
            guard model.enabled else { return }
            model.petFromMenu()
        } label: {
            JoyPortrait(model:model,style:style,watching:hovering && model.enabled).frame(width:104,height:100)
                .allowsHitTesting(false)
                .overlay(alignment: .topTrailing) {
                    if hovering && model.enabled {
                        Image(systemName: "heart.fill").font(.system(size: 12))
                            .foregroundStyle(Color.hex("D94463")).padding(5)
                            .background(.white, in: Circle())
                            .offset(x: -5, y: 6)
                    }
                }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!model.enabled).opacity(model.enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .help(L("bond.pet")).accessibilityLabel(L("bond.pet"))
    }
}
