import SwiftUI

struct CarePane: View {
    @ObservedObject var model: Model
    let back: () -> Void
    var body: some View {
        let look = model.look
        VStack(spacing:6) {
            HStack {
                Text(L("care.title")).font(.system(size:16,weight:.bold,design:.rounded))
                Spacer()
                Button(action:back) {
                    Label(L("care.back"), systemImage:"chevron.left")
                        .font(.system(size:12,weight:.bold)).foregroundStyle(look.soft)
                        .padding(.horizontal,10).frame(height:28).background(.white,in:Capsule())
                }.buttonStyle(.plain)
            }
            row("water","drop.fill")
            row("rest","cup.and.saucer.fill")
            row("night","moon.stars.fill")
            row("mood","pawprint.fill")
        }.padding(.horizontal,17).frame(maxHeight:.infinity,alignment:.top)
    }

    private func row(_ key:String, _ symbol:String) -> some View {
        let name = L("care." + key), info = L("care." + key + ".info")
        let enabled = Binding<Bool>(
            get:{ !model.mutedPrompts.contains(key) },
            set:{ on in
                if on { model.mutedPrompts.remove(key) } else { model.mutedPrompts.insert(key) }
            })
        return HStack(spacing:6) {
            Button { model.onCarePreview?(CareKind(rawValue:key)) } label: {
                HStack(spacing:9) {
                    Image(systemName:symbol).frame(width:21)
                        .foregroundStyle(model.look == .yarn ? model.look.accent : model.look.soft)
                    VStack(alignment:.leading,spacing:3) {
                        Text(name).font(.system(size:13,weight:.bold))
                        Text(info).font(.system(size:11.5,weight:.medium)).foregroundStyle(model.look.soft)
                    }.lineLimit(2).minimumScaleFactor(0.87)
                    Spacer(minLength:0)
                    Image(systemName:"play.circle").font(.system(size:16,weight:.medium)).foregroundStyle(model.look.soft)
                }.frame(height:48).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(!model.enabled)
             .help(L("care.preview") + " · " + name).accessibilityLabel(L("care.preview") + " · " + name)
            Toggle(isOn:enabled) { EmptyView() }.toggleStyle(PlayToggle(look:model.look,style:model.current,plain:true))
                .accessibilityLabel(name).accessibilityHint(info)
        }
    }
}
