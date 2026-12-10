import SwiftUI

/// First launch: what the app does, then every permission in one place.
struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var page = 0
    @State private var appeared = false

    private var accent: Color { Color(hex: model.settings.appAccentHex) }

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground).ignoresSafeArea()
            if page == 0 {
                welcome.transition(.asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .leading)).combined(with: .opacity))
            } else {
                permissions.transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .trailing)).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.88), value: page)
    }

    private var welcome: some View {
        VStack(spacing: 22) {
            Spacer()
            Image("Logo")
                .resizable()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
                .scaleEffect(appeared ? 1 : 0.8)
                .opacity(appeared ? 1 : 0)
                .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { appeared = true } }
            Text(AppInfo.name).font(.largeTitle.weight(.bold))
            Text(model.t(.obTagline))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)
            VStack(alignment: .leading, spacing: 14) {
                feature("gauge.with.dots.needle.33percent", model.t(.obF1))
                feature("lock.iphone", model.t(.obF2))
                feature("map", model.t(.obF3))
                feature("paintpalette", model.t(.obF4))
            }
            .padding(.horizontal, 32)
            Spacer()
            Picker("", selection: $model.settings.language) {
                Text("ไทย").tag(AppSettings.Language.th)
                Text("English").tag(AppSettings.Language.en)
            }
            .pickerStyle(.segmented)
            .frame(width: 220)
            Button(model.t(.obStart)) { page = 1 }
                .buttonStyle(FilledButtonStyle(color: accent))
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
        }
    }

    private var permissions: some View {
        VStack(spacing: 18) {
            Spacer().frame(height: 24)
            Text(model.t(.obPermTitle)).font(.title.weight(.bold))
            Text(model.t(.obPermBody))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            VStack(spacing: 12) {
                permission("network", model.t(.permNetwork), model.t(.obNetDetail), ok: model.localNetworkAsked) {
                    model.requestLocalNetwork()
                }
                permission("location.fill", model.t(.permLocation), model.t(.obLocDetail), ok: model.locationOK) {
                    model.requestLocation()
                }
                permission("camera.fill", model.t(.permCamera), model.t(.obCamDetail), ok: model.cameraOK) {
                    model.requestCamera()
                }
            }
            .padding(.horizontal, 16)
            Spacer()
            VStack(spacing: 10) {
                Button(model.t(.obAllowAll)) { model.requestAll() }
                    .buttonStyle(FilledButtonStyle(color: accent))
                Button(model.t(.obDone)) { model.onboarded = true }
                    .buttonStyle(TonalButtonStyle())
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private func feature(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title3).foregroundStyle(accent).frame(width: 30)
            Text(text).font(.subheadline)
        }
    }

    private func permission(_ icon: String, _ title: String, _ detail: String, ok: Bool,
                            action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 36, height: 36)
                .foregroundStyle(ok ? Color.white : accent)
                .background(ok ? Color.green : Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if ok {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.title3)
            } else {
                Button(model.t(.allow), action: action).font(.subheadline.weight(.semibold))
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
