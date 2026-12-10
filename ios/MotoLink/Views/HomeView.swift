import SwiftUI
import EasyConnKit

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var scanning = false

    private var accent: Color { Color(hex: model.settings.appAccentHex) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    previewPanel
                    controls
                    if model.isRunning {
                        stats.transition(.move(edge: .top).combined(with: .opacity))
                    } else {
                        setupPanel.transition(.opacity)
                    }
                    tipPanel
                }
                .padding(16)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.isRunning)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(AppInfo.name)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Image("Logo")
                        .resizable()
                        .frame(width: 30, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .accessibilityHidden(true)
                }
            }
            .fullScreenCover(isPresented: $scanning) {
                QRScannerView { code in
                    scanning = false
                    model.handleScanned(code)
                }
                .environmentObject(model)
            }
        }
    }

    // MARK: preview

    private var previewPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                StatusDot(color: model.statusColor, active: isBusy)
                Text(model.statusText)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .animation(.easeInOut(duration: 0.2), value: model.statusText)
                Spacer()
                if model.mode == .demo {
                    Text("DEMO")
                        .font(.caption2.weight(.heavy))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(accent, in: Capsule())
                        .foregroundStyle(.white)
                }
            }
            ZStack {
                if model.state == .streaming {
                    DashPreviewView(renderer: model.preview)
                        .transition(.opacity)
                } else {
                    // Before streaming, show what the bike will get with the current look.
                    if let img = model.dashPreview {
                        Image(uiImage: img)
                            .resizable()
                            .opacity(model.isRunning ? 0.35 : 1)
                            .transition(.opacity)
                    } else {
                        Color.black
                    }
                    if model.isRunning { ProgressView().tint(.white).scaleEffect(1.3) }
                }
            }
            .aspectRatio(800.0 / 416.0, contentMode: .fit)
            .animation(.easeInOut(duration: 0.35), value: model.state == .streaming)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.08)))
            TimelineView(.periodic(from: .now, by: 2)) { context in
                if let hint = model.statusHint(now: context.date) {
                    Label(hint, systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
            if model.state != .streaming && model.previewIsSample {
                Text(model.t(.sampleValues)).font(.caption).foregroundStyle(.secondary)
            }
            if !model.dash.name.isEmpty {
                Text("\(model.dash.name) · \(model.dash.captureWidth)×\(model.dash.captureHeight)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: controls

    private var isBusy: Bool {
        switch model.state {
        case .probing, .waitingForBike, .handshaking: return true
        default: return false
        }
    }

    private var canConnect: Bool { model.qr != nil || !model.bikeHost.isEmpty }

    private var controls: some View {
        VStack(spacing: 10) {
            if model.isRunning {
                Button { model.stop() } label: { Label(model.t(.stop), systemImage: "stop.fill") }
                    .buttonStyle(FilledButtonStyle(color: .red))
                HStack(spacing: 10) {
                    Button { model.toggleDim() } label: { Label(model.t(.dim), systemImage: "moon.fill") }
                    Button { model.resetTrip() } label: { Label(model.t(.resetTrip), systemImage: "arrow.counterclockwise") }
                }
                .buttonStyle(TonalButtonStyle())
            } else {
                Button { model.startBike() } label: { Label(model.t(.connect), systemImage: "bolt.horizontal.fill") }
                    .buttonStyle(FilledButtonStyle(color: accent))
                    .disabled(!canConnect)
                    .opacity(canConnect ? 1 : 0.45)
                Button { model.startDemo() } label: { Label(model.t(.demo), systemImage: "play.rectangle") }
                    .buttonStyle(TonalButtonStyle())
            }
        }
    }

    private var stats: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            StatTile(icon: "speedometer", title: model.t(.speed), value: speedText)
            StatTile(icon: "map", title: model.t(.trip), value: tripText)
            StatTile(icon: model.hardwareEncoder ? "cpu" : "moon.zzz", title: model.t(.encoder),
                     value: model.hardwareEncoder ? model.t(.hardware) : model.t(.screenOff))
            StatTile(icon: "waveform.path.ecg", title: model.t(.sending), value: "\(model.fps) fps · \(model.kbps) kbps")
        }
    }

    private var speedText: String {
        guard model.snapshot.hasFix else { return model.t(.waitingGPS) }
        if model.settings.unit == .mph {
            return "\(Int((Double(model.snapshot.speedKmh) * 0.621371).rounded())) mph"
        }
        return "\(model.snapshot.speedKmh) km/h"
    }

    private var tripText: String {
        model.settings.unit == .mph
            ? String(format: "%.1f mi", model.snapshot.tripKm * 0.621371)
            : String(format: "%.1f km", model.snapshot.tripKm)
    }

    // MARK: setup

    private var setupPanel: some View {
        Panel {
            Text(model.t(.setupTitle)).font(.headline)
            step(1, done: model.qr != nil, title: model.qr.map { "QR · \($0.ssid)" } ?? model.t(.scanQR)) {
                Button(model.qr == nil ? model.t(.scanQR) : model.t(.rescan)) { scanning = true }
            }
            step(2, done: model.qr != nil && !model.phoneIP.isEmpty,
                 title: "\(model.t(.step2Title)) · \(model.phoneIP.isEmpty ? model.t(.notOnWifi) : model.phoneIP)") {
                Menu(model.t(.doIt)) {
                    Button(model.t(.copyPassword)) { model.copyPassword() }.disabled(model.qr == nil)
                    Button(model.t(.openWifi)) { model.openWifiSettings() }
                    Button(model.t(.refreshIP)) { model.refreshNetwork() }
                }
            }
            step(3, done: false, title: model.t(.step3Title)) { EmptyView() }
        }
    }

    private func step<Trailing: View>(_ n: Int, done: Bool, title: String,
                                      @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(done ? Color.green : Color(.tertiarySystemGroupedBackground))
                    .frame(width: 28, height: 28)
                if done {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                } else {
                    Text("\(n)").font(.caption.weight(.bold))
                }
            }
            Text(title).font(.subheadline).lineLimit(2)
            Spacer()
            trailing().font(.subheadline.weight(.semibold))
        }
    }

    private var tipPanel: some View {
        VStack(spacing: 12) {
            Panel {
                Label(model.t(.lockTipTitle), systemImage: "lock.iphone").font(.headline)
                Text(model.t(.lockTipBody)).font(.footnote).foregroundStyle(.secondary)
            }
            NavigationLink { HelpView() } label: {
                HStack {
                    IconLabel(title: model.t(.helpLink), icon: "questionmark", color: .blue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
}
