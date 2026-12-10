import SwiftUI

struct AboutView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image("Logo")
                        .resizable()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppInfo.name).font(.title3.weight(.bold))
                        Text("\(model.t(.version)) \(AppInfo.version)").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                Link(destination: AppInfo.repository) {
                    IconLabel(title: model.t(.sourceCode), icon: "chevron.left.forwardslash.chevron.right", color: .black)
                }
            }
            Section(model.t(.credits)) {
                Link("RideScreen AA (mgb1982)", destination: URL(string: "https://github.com/mgb1982/ridescreen-aa")!)
                Link("OpenCfMoto (zanderp)", destination: URL(string: "https://github.com/zanderp/open-cfmoto")!)
                Link("Zoontes_Navigate (james0058)", destination: URL(string: "https://github.com/james0058/Zoontes_Navigate")!)
            }
            Section(model.t(.license)) {
                Text("GNU AGPL-3.0").font(.subheadline)
                Text("Not affiliated with Zontes, CFMoto or Carbit.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(model.t(.about))
    }
}

struct LogView: View {
    @EnvironmentObject var model: AppModel
    @State private var showMirror = false

    private var text: String { showMirror ? model.broadcastLog() : model.logs.joined(separator: "\n") }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Text(text)
                    .font(.system(.caption2, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding()
                Color.clear.frame(height: 1).id("bottom")
            }
            .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
        }
        .navigationTitle(model.t(.log))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("", selection: $showMirror) {
                    Text("App").tag(false)
                    Text("Mirror").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                ShareLink(item: text) { Image(systemName: "square.and.arrow.up") }
            }
        }
    }
}
