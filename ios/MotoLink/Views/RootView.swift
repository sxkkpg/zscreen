import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var tab = 0

    private var accent: Color { Color(hex: model.settings.appAccentHex) }

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label(model.t(.tabHome), systemImage: "gauge.with.dots.needle.67percent") }
                .tag(0)
            MirrorView()
                .tabItem { Label(model.t(.tabMirror), systemImage: "rectangle.on.rectangle") }
                .tag(1)
            SettingsView()
                .tabItem { Label(model.t(.tabSettings), systemImage: "gearshape") }
                .tag(2)
        }
        .tint(accent)
        .appFont(model.settings.fontStyle)
        .preferredColorScheme(model.settings.colorScheme)
        .overlay(alignment: .bottom) {
            if let toast = model.toast { ToastView(text: toast) }
        }
        .animation(.easeInOut(duration: 0.2), value: model.toast)
        .overlay {
            if model.dimmed {
                Color.black
                    .ignoresSafeArea()
                    .overlay(Text(model.t(.tapToWake)).font(.caption).foregroundStyle(.gray.opacity(0.35)))
                    .onTapGesture { model.toggleDim() }
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: model.dimmed)
        .fullScreenCover(isPresented: Binding(get: { !model.onboarded }, set: { model.onboarded = !$0 })) {
            OnboardingView()
                .environmentObject(model)
                .tint(accent)
                .appFont(model.settings.fontStyle)
                .preferredColorScheme(model.settings.colorScheme)
        }
        .onChange(of: tab) { t in
            model.mirrorTabOpen = (t == 1)
            // Only one side can own ports 10920-10922: free them before a broadcast starts.
            if t == 1 && model.mode == .bike { model.stop() }
        }
        .onChange(of: phase) { p in model.scenePhaseChanged(p) }
    }
}
