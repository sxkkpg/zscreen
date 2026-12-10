import SwiftUI
import ReplayKit
import EasyConnKit

struct BroadcastPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let v = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 80, height: 80))
        v.showsMicrophoneButton = false
        // Use the extension's real bundle id; sideloading tools may rewrite it.
        if let url = Bundle.main.builtInPlugInsURL?.appendingPathComponent("MotoLinkBroadcast.appex"),
           let id = Bundle(url: url)?.bundleIdentifier {
            v.preferredExtension = id
        }
        return v
    }

    func updateUIView(_ v: RPSystemBroadcastPickerView, context: Context) {}
}

struct MirrorView: View {
    @EnvironmentObject var model: AppModel

    private var accent: Color { Color(hex: model.settings.appAccentHex) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Panel {
                        Text(model.t(.mirrorTitle)).font(.headline)
                        StepLine(number: 1, text: model.t(.mirrorStep1), accent: accent)
                        StepLine(number: 2, text: model.t(.mirrorStep2), accent: accent)
                        StepLine(number: 3, text: model.t(.mirrorStep3), accent: accent)
                        HStack {
                            Spacer()
                            BroadcastPicker()
                                .frame(width: 80, height: 80)
                                .background(Color(.tertiarySystemGroupedBackground), in: Circle())
                            Spacer()
                        }
                        .padding(.vertical, 6)
                        Label(model.screenCaptured ? model.t(.mirrorActive) : model.t(.mirrorInactive),
                              systemImage: model.screenCaptured ? "dot.radiowaves.left.and.right" : "pause.circle")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(model.screenCaptured ? Color.green : Color.secondary)
                    }
                    Panel {
                        Text(model.t(.mirrorPicture)).font(.headline)
                        Picker("", selection: $model.fit) {
                            Text(model.t(.fitFit)).tag(PixelScaler.Fit.fit.rawValue)
                            Text(model.t(.fitFill)).tag(PixelScaler.Fit.fill.rawValue)
                        }
                        .pickerStyle(.segmented)
                        Toggle(model.t(.flipRotation), isOn: $model.flipRotation)
                        Text(model.t(.mirrorRotateHint)).font(.footnote).foregroundStyle(.secondary)
                    }
                    Panel {
                        Label(model.t(.mirrorLimitTitle), systemImage: "lock.iphone").font(.headline)
                        Text(model.t(.mirrorLimitBody)).font(.footnote).foregroundStyle(.secondary)
                        Toggle(model.t(.mirrorFallback), isOn: $model.settings.dashWhenMirrorStops)
                        if !model.locationOK {
                            Text(model.t(.mirrorFallbackHint)).font(.footnote).foregroundStyle(.orange)
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(model.t(.tabMirror))
        }
    }
}
