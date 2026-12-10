import SwiftUI
import PhotosUI

/// Everything about the picture on the bike, with a live preview on top.
struct DashDesignView: View {
    @EnvironmentObject var model: AppModel
    @State private var photo: PhotosPickerItem?

    var body: some View {
        Form {
            Section {
                Group {
                    if let img = model.dashPreview {
                        Image(uiImage: img).resizable()
                    } else {
                        Color.black
                    }
                }
                    .aspectRatio(800.0 / 416.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            } header: {
                Text(model.t(.preview))
            }

            Section(model.t(.presets)) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(DashTheme.presets) { preset in
                            Button { model.settings.theme = preset } label: { swatch(preset) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section(model.t(.dashColors)) {
                ColorPicker(model.t(.colorBackground), selection: hexBinding($model.settings.theme.background), supportsOpacity: false)
                ColorPicker(model.t(.colorText), selection: hexBinding($model.settings.theme.text), supportsOpacity: false)
                ColorPicker(model.t(.colorSecondary), selection: hexBinding($model.settings.theme.secondary), supportsOpacity: false)
                ColorPicker(model.t(.colorAccent), selection: hexBinding($model.settings.theme.accent), supportsOpacity: false)
                ColorPicker(model.t(.colorAlert), selection: hexBinding($model.settings.theme.alert), supportsOpacity: false)
            }

            Section {
                Picker(model.t(.layout), selection: $model.settings.layout) {
                    Text(model.t(.layoutClassic)).tag(AppSettings.DashLayout.classic)
                    Text(model.t(.layoutBig)).tag(AppSettings.DashLayout.bigSpeed)
                    Text(model.t(.layoutMinimal)).tag(AppSettings.DashLayout.minimal)
                }
                Picker(model.t(.font), selection: $model.settings.fontStyle) {
                    Text(model.t(.fontStandard)).tag(AppSettings.FontStyle.standard)
                    Text(model.t(.fontRounded)).tag(AppSettings.FontStyle.rounded)
                    Text(model.t(.fontMono)).tag(AppSettings.FontStyle.mono)
                    Text(model.t(.fontCondensed)).tag(AppSettings.FontStyle.condensed)
                }
                Picker(model.t(.unit), selection: $model.settings.unit) {
                    Text("km/h").tag(AppSettings.SpeedUnit.kmh)
                    Text("mph").tag(AppSettings.SpeedUnit.mph)
                }
                .pickerStyle(.segmented)
                Toggle(model.t(.clock24), isOn: $model.settings.clock24h)
            }

            Section(model.t(.fields)) {
                Toggle(model.t(.fieldClock), isOn: $model.settings.showClock)
                Toggle(model.t(.fieldHeading), isOn: $model.settings.showHeading)
                Toggle(model.t(.fieldTrip), isOn: $model.settings.showTrip)
                Toggle(model.t(.fieldMax), isOn: $model.settings.showMax)
                Toggle(model.t(.fieldBattery), isOn: $model.settings.showBattery)
                Stepper(alertLabel, value: $model.settings.speedAlert, in: 0...250, step: 10)
            }

            Section {
                PhotosPicker(selection: $photo, matching: .images) {
                    Label(model.t(.choosePhoto), systemImage: "photo")
                }
                if model.settings.hasBackgroundImage {
                    VStack(alignment: .leading) {
                        Text("\(model.t(.photoOpacity)): \(Int(model.settings.backgroundOpacity * 100))%")
                        Slider(value: $model.settings.backgroundOpacity, in: 0.1...1)
                    }
                    Button(model.t(.removePhoto), role: .destructive) { model.setBackgroundImage(nil) }
                }
            } header: {
                Text(model.t(.background))
            }

            Section {
                VStack(alignment: .leading) {
                    Text("\(model.t(.safeArea)): \(Int(model.settings.safeBottom * 100))%")
                    Slider(value: $model.settings.safeBottom, in: 0...0.3, step: 0.01)
                }
            } footer: {
                Text(model.t(.safeAreaHint))
            }
        }
        .navigationTitle(model.t(.dashSection))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: photo) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    await MainActor.run { model.setBackgroundImage(img) }
                }
                await MainActor.run { photo = nil }
            }
        }
    }

    private var alertLabel: String {
        let unit = model.settings.unit == .kmh ? "km/h" : "mph"
        let value = model.settings.speedAlert == 0 ? model.t(.speedAlertOff) : "\(model.settings.speedAlert) \(unit)"
        return "\(model.t(.speedAlert)): \(value)"
    }

    private func swatch(_ t: DashTheme) -> some View {
        let selected = model.settings.theme == t
        return VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color(hex: t.background))
                HStack(spacing: 4) {
                    Text("88").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: t.text))
                    RoundedRectangle(cornerRadius: 2).fill(Color(hex: t.accent)).frame(width: 4, height: 22)
                }
            }
            .frame(width: 72, height: 44)
            .overlay(RoundedRectangle(cornerRadius: 10)
                .stroke(selected ? Color(hex: model.settings.appAccentHex) : Color.primary.opacity(0.1), lineWidth: selected ? 3 : 1))
            Text(t.id.capitalized).font(.caption2)
        }
    }
}
