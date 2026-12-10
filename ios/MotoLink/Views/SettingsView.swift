import SwiftUI
import EasyConnKit

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var scanning = false
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Form {
                look
                connection
                video
                permissions
                help
                Section {
                    Button(role: .destructive) { confirmReset = true } label: {
                        IconLabel(title: model.t(.resetSettings), icon: "arrow.counterclockwise", color: .red)
                    }
                } footer: {
                    Text("\(AppInfo.name) \(AppInfo.version)")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }
            }
            .navigationTitle(model.t(.tabSettings))
            .fullScreenCover(isPresented: $scanning) {
                QRScannerView { code in
                    scanning = false
                    model.handleScanned(code)
                }
                .environmentObject(model)
            }
            .confirmationDialog(model.t(.resetConfirm), isPresented: $confirmReset, titleVisibility: .visible) {
                Button(model.t(.resetSettings), role: .destructive) { model.resetSettings() }
            }
        }
    }

    // MARK: sections

    private var look: some View {
        Section {
            NavigationLink { DashDesignView() } label: {
                IconLabel(title: model.t(.dashSection), icon: "gauge.with.dots.needle.67percent", color: Color(hex: model.settings.theme.accent))
            }
            Picker(selection: $model.settings.appearance) {
                Text(model.t(.appearanceSystem)).tag(AppSettings.Appearance.system)
                Text(model.t(.appearanceDark)).tag(AppSettings.Appearance.dark)
                Text(model.t(.appearanceLight)).tag(AppSettings.Appearance.light)
            } label: {
                IconLabel(title: model.t(.appearance), icon: "circle.lefthalf.filled", color: .indigo)
            }
            Picker(selection: $model.settings.language) {
                Text(model.t(.languageSystem)).tag(AppSettings.Language.system)
                Text("ไทย").tag(AppSettings.Language.th)
                Text("English").tag(AppSettings.Language.en)
            } label: {
                IconLabel(title: model.t(.language), icon: "character.bubble", color: .blue)
            }
            Picker(selection: $model.settings.fontStyle) {
                Text(model.t(.fontStandard)).tag(AppSettings.FontStyle.standard)
                Text(model.t(.fontRounded)).tag(AppSettings.FontStyle.rounded)
                Text(model.t(.fontMono)).tag(AppSettings.FontStyle.mono)
                Text(model.t(.fontCondensed)).tag(AppSettings.FontStyle.condensed)
            } label: {
                IconLabel(title: model.t(.font), icon: "textformat", color: .pink)
            }
            ColorPicker(selection: hexBinding($model.settings.appAccentHex), supportsOpacity: false) {
                IconLabel(title: model.t(.appColor), icon: "paintpalette.fill", color: Color(hex: model.settings.appAccentHex))
            }
        } header: {
            Text(model.t(.appearance))
        } footer: {
            Text(model.t(.appFontNote))
        }
    }

    private var connection: some View {
        Section(model.t(.connection)) {
            Button { scanning = true } label: {
                IconLabel(title: model.qr == nil ? model.t(.scanQR) : model.t(.rescan), icon: "qrcode.viewfinder", color: .orange)
            }
            .foregroundStyle(.primary)
            if let qr = model.qr {
                LabeledContent {
                    Text(qr.ssid).foregroundStyle(.secondary)
                } label: {
                    IconLabel(title: model.t(.bikeWifi), icon: "wifi", color: .blue)
                }
                Button { model.copyPassword() } label: {
                    IconLabel(title: model.t(.copyPassword), icon: "doc.on.doc", color: .gray)
                }
                .foregroundStyle(.primary)
            }
            Toggle(isOn: $model.settings.autoConnect) {
                IconLabel(title: model.t(.autoConnect), icon: "bolt.horizontal.fill", color: .green)
            }
            Toggle(isOn: $model.settings.keepScreenOn) {
                IconLabel(title: model.t(.keepScreenOn), icon: "sun.max.fill", color: .yellow)
            }
            LabeledContent {
                TextField(model.t(.bikeIPPlaceholder), text: $model.bikeHost)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            } label: {
                IconLabel(title: model.t(.bikeIP), icon: "network", color: .teal)
            }
        }
    }

    private var video: some View {
        Section {
            Stepper("\(model.t(.dashFps)): \(model.dashFps)", value: $model.dashFps, in: 5...30, step: 5)
            Stepper("\(model.t(.dashKbps)): \(model.dashKbps)", value: $model.dashKbps, in: 400...3000, step: 200)
            Stepper("\(model.t(.mirrorFps)): \(model.mirrorFps)", value: $model.mirrorFps, in: 10...30, step: 5)
            Stepper("\(model.t(.mirrorKbps)): \(model.mirrorKbps)", value: $model.mirrorKbps, in: 800...4000, step: 250)
            Stepper("\(model.t(.keyframe)): \(model.keyInterval)", value: $model.keyInterval, in: 1...4)
            Toggle(model.t(.forceSoftware), isOn: $model.forceSoftware)
        } header: {
            Text(model.t(.video))
        } footer: {
            Text(model.t(.videoHint))
        }
    }

    private var permissions: some View {
        Section(model.t(.permissions)) {
            PermissionRow(title: model.t(.permCamera), ok: model.cameraOK, allowTitle: model.t(.allow)) { model.requestCamera() }
            PermissionRow(title: model.t(.permLocation), ok: model.locationOK, allowTitle: model.t(.allow)) { model.requestLocation() }
            PermissionRow(title: model.t(.permNetwork), ok: model.localNetworkAsked, allowTitle: model.t(.allow)) { model.requestLocalNetwork() }
            Button(model.t(.openAppSettings)) {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
        }
    }

    private var help: some View {
        Section(model.t(.help)) {
            NavigationLink { HelpView() } label: {
                IconLabel(title: model.t(.helpTitle), icon: "questionmark", color: .blue)
            }
            NavigationLink { LogView() } label: {
                IconLabel(title: model.t(.log), icon: "doc.text.magnifyingglass", color: .gray)
            }
            Button { model.onboarded = false } label: {
                IconLabel(title: model.t(.showOnboarding), icon: "sparkles", color: .purple)
            }
            .foregroundStyle(.primary)
            NavigationLink { AboutView() } label: {
                IconLabel(title: model.t(.about), icon: "info", color: .gray)
            }
        }
    }
}
