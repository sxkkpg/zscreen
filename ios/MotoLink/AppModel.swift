import Foundation
import SwiftUI
import UIKit
import Network
import AVFoundation
import EasyConnKit

@MainActor
final class AppModel: ObservableObject {
    enum Mode: Equatable { case off, bike, demo }

    // settings
    @Published var settings: AppSettings { didSet { settingsChanged(from: oldValue) } }

    // pairing
    @Published private(set) var qr: QrData?

    // live state
    @Published private(set) var mode: Mode = .off
    @Published private(set) var state: SessionState = .idle { didSet { stateChanged(from: oldValue) } }
    @Published private(set) var dash = DashInfo()
    @Published private(set) var snapshot = DashSnapshot()
    @Published private(set) var hardwareEncoder = true
    @Published private(set) var fps = 0
    @Published private(set) var kbps = 0
    @Published private(set) var phoneIP = ""
    @Published private(set) var screenCaptured = UIScreen.main.isCaptured
    @Published private(set) var logs: [String] = []
    @Published var dimmed = false
    @Published var toast: String?
    /// Rendered off the main thread whenever the look or the live values change.
    @Published private(set) var dashPreview: UIImage?

    // onboarding / permissions
    @Published var onboarded: Bool { didSet { UserDefaults.standard.set(onboarded, forKey: "onboarded") } }
    @Published private(set) var cameraOK = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    @Published private(set) var locationOK = false
    @Published private(set) var localNetworkAsked = UserDefaults.standard.bool(forKey: "lnAsked")

    // video settings shared with the broadcast extension
    @Published var dashFps: Int { didSet { SharedSettings.store.set(dashFps, forKey: SharedSettings.Key.dashFps) } }
    @Published var dashKbps: Int { didSet { SharedSettings.store.set(dashKbps, forKey: SharedSettings.Key.dashKbps) } }
    @Published var mirrorFps: Int { didSet { SharedSettings.store.set(mirrorFps, forKey: SharedSettings.Key.mirrorFps) } }
    @Published var mirrorKbps: Int { didSet { SharedSettings.store.set(mirrorKbps, forKey: SharedSettings.Key.mirrorKbps) } }
    @Published var keyInterval: Int { didSet { SharedSettings.store.set(keyInterval, forKey: SharedSettings.Key.keyInterval) } }
    @Published var fit: String { didSet { SharedSettings.store.set(fit, forKey: SharedSettings.Key.fit) } }
    @Published var flipRotation: Bool { didSet { SharedSettings.store.set(flipRotation, forKey: SharedSettings.Key.flipRotation) } }
    @Published var bikeHost: String {
        didSet {
            // Assigning inside didSet does not re-run the observer, so clean and save in one go.
            let clean = Self.sanitizeHost(bikeHost)
            if clean != bikeHost { bikeHost = clean }
            SharedSettings.store.set(clean, forKey: SharedSettings.Key.bikeHost)
        }
    }
    @Published var forceSoftware: Bool {
        didSet {
            UserDefaults.standard.set(forceSoftware, forKey: "forceSoftware")
            session?.setForceSoftware(forceSoftware)
        }
    }

    let preview = DashPreviewRenderer()
    private var session: EasyConnSession?
    private var demoDash: DemoDash?
    private let dashboard: DashboardSource
    private let location = LocationProvider()
    private var lnBrowser: NWBrowser?
    private var savedBrightness: CGFloat = 0.5
    private var frameCount = 0, byteCount = 0
    private var statsTimer: Timer?
    private var captureWatch: Timer?
    private var backgroundImage: CGImage?
    private var inBackground = false
    private let logFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f }()
    /// Set while the Mirror tab is open, so a broadcast that starts then is ours.
    var mirrorTabOpen = false {
        didSet {
            if mirrorTabOpen { armMirrorFallback() }
            else if !UIScreen.main.isCaptured { disarmMirrorFallback() }   // don't keep GPS running for nothing
        }
    }
    private var previewTask: Task<Void, Never>?
    private var lastPreviewAt = Date.distantPast
    private var mirrorArmed = false

    var isRunning: Bool { mode != .off }
    var lang: AppSettings.Language { settings.language }
    func t(_ key: L) -> String { key.text(settings.language) }

    init() {
        let s = AppSettings.load()
        settings = s
        dashFps = SharedSettings.dashFps
        dashKbps = SharedSettings.dashKbps
        mirrorFps = SharedSettings.mirrorFps
        mirrorKbps = SharedSettings.mirrorKbps
        keyInterval = Int(SharedSettings.keyInterval)
        fit = SharedSettings.fit.rawValue
        flipRotation = SharedSettings.flipRotation
        bikeHost = SharedSettings.bikeHost ?? ""
        forceSoftware = UserDefaults.standard.bool(forKey: "forceSoftware")
        onboarded = UserDefaults.standard.bool(forKey: "onboarded")
        let img = s.hasBackgroundImage ? BackgroundImageStore.load() : nil
        backgroundImage = img
        dashboard = DashboardSource(style: DashStyle(settings: s, image: img))
        // Pairing code lives in the Keychain; move it over from older versions that kept it in UserDefaults.
        if let legacy = UserDefaults.standard.string(forKey: "qrRaw") {
            if SecureStore.set(legacy, for: "qrRaw") { UserDefaults.standard.removeObject(forKey: "qrRaw") }
        }
        if let raw = SecureStore.string("qrRaw") ?? UserDefaults.standard.string(forKey: "qrRaw") {
            qr = QrData.parse(raw)
        }

        location.onUpdate = { [weak self] snap in
            Task { @MainActor in
                guard let self else { return }
                self.dashboard.update(snap)
                guard !self.inBackground else { return }
                self.snapshot = snap
                if self.state != .streaming && Date().timeIntervalSince(self.lastPreviewAt) > 1 { self.schedulePreview() }
            }
        }
        location.onAuthorization = { [weak self] ok in Task { @MainActor in self?.locationOK = ok } }
        locationOK = location.authorized
        refreshNetwork()
        schedulePreview()

        NotificationCenter.default.addObserver(forName: UIScreen.capturedDidChangeNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            Task { @MainActor in self?.captureChanged() }
        }
    }

    // MARK: settings

    private func settingsChanged(from old: AppSettings) {
        settings.save()
        if old.hasBackgroundImage != settings.hasBackgroundImage {
            backgroundImage = settings.hasBackgroundImage ? BackgroundImageStore.load() : nil
        }
        dashboard.setStyle(DashStyle(settings: settings, image: backgroundImage))
        schedulePreview()
        if old.keepScreenOn != settings.keepScreenOn {
            UIApplication.shared.isIdleTimerDisabled = settings.keepScreenOn && isRunning
        }
    }

    var dashStyle: DashStyle { DashStyle(settings: settings, image: backgroundImage) }

    /// Re-render the preview image shortly after the last change (colour pickers fire many updates).
    func schedulePreview() {
        previewTask?.cancel()
        let style = dashStyle
        let snap = Self.previewSnapshot(snapshot)
        previewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 40_000_000)
            guard !Task.isCancelled else { return }
            let image = await Task.detached(priority: .userInitiated) {
                DashboardSource.previewImage(style: style, snap: snap)
            }.value
            guard !Task.isCancelled, let self else { return }
            self.dashPreview = image
            self.lastPreviewAt = Date()
        }
    }

    /// Without a GPS fix the preview uses typical riding values, so the layout is visible.
    static func previewSnapshot(_ live: DashSnapshot) -> DashSnapshot {
        guard !live.hasFix else { return live }
        var s = live
        s.hasFix = true
        s.speedKmh = 87
        s.heading = 48
        s.tripKm = 23.4
        s.maxKmh = 112
        s.battery = max(s.battery, 76)
        return s
    }

    var previewIsSample: Bool { !snapshot.hasFix }

    private var stateSince = Date()

    /// One line of advice under the status, depending on what is happening and for how long.
    func statusHint(now: Date = Date()) -> String? {
        let elapsed = now.timeIntervalSince(stateSince)
        switch state {
        case .idle:
            if qr == nil && bikeHost.isEmpty { return t(.hintScanFirst) }
            if phoneIP.isEmpty { return t(.hintJoinWifi) }
            return nil
        case .probing:
            return mode == .bike && elapsed > 8 ? t(.hintProbingLong) : nil
        case .waitingForBike, .handshaking:
            return elapsed > 8 ? t(.hintWaitingLong) : nil
        case .streaming:
            return mode == .demo ? t(.hintDemo) : t(.hintStreaming)
        case .failed:
            return nil
        }
    }

    private func stateChanged(from old: SessionState) {
        guard old != state else { return }
        stateSince = Date()
        switch state {
        case .streaming: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .failed: UINotificationFeedbackGenerator().notificationOccurred(.error)
        default: break
        }
    }

    func setBackgroundImage(_ image: UIImage?) {
        if let image, BackgroundImageStore.save(image) {
            backgroundImage = BackgroundImageStore.load()
            settings.hasBackgroundImage = true
            dashboard.setStyle(DashStyle(settings: settings, image: backgroundImage))
        } else {
            BackgroundImageStore.remove()
            backgroundImage = nil
            settings.hasBackgroundImage = false
        }
    }

    func resetSettings() {
        settings = AppSettings()
        setBackgroundImage(nil)
        dashFps = 10; dashKbps = 800; mirrorFps = 15; mirrorKbps = 1500; keyInterval = 2
        fit = PixelScaler.Fit.fit.rawValue; flipRotation = false; bikeHost = ""; forceSoftware = false
    }

    private static func sanitizeHost(_ s: String) -> String {
        String(s.filter { $0.isNumber || $0 == "." }.prefix(15))
    }

    // MARK: permissions

    func requestCamera() {
        AVCaptureDevice.requestAccess(for: .video) { ok in Task { @MainActor in self.cameraOK = ok } }
    }

    func requestLocation() { location.requestAuthorization() }

    /// iOS has no direct API for the Local Network prompt: browsing for the dash's Bonjour service shows it.
    func requestLocalNetwork() {
        let b = NWBrowser(for: .bonjour(type: "_EasyConn._tcp", domain: nil), using: .tcp)
        b.stateUpdateHandler = { _ in }
        b.start(queue: .main)
        lnBrowser = b
        localNetworkAsked = true
        UserDefaults.standard.set(true, forKey: "lnAsked")
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            self?.lnBrowser?.cancel()
            self?.lnBrowser = nil
        }
    }

    func requestAll() {
        // One prompt at a time: iOS may drop a request that arrives while another alert is up.
        Task { @MainActor in
            requestLocalNetwork()
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            requestLocation()
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            requestCamera()
        }
    }

    // MARK: pairing / network

    func handleScanned(_ raw: String) {
        guard raw.count < 2048, let parsed = QrData.parse(raw) else {
            showToast(t(.qrInvalid))
            log("QR rejected (not an EasyConn pairing code)")      // never log the content: it may hold a password
            return
        }
        qr = parsed
        if SecureStore.set(raw, for: "qrRaw") {
            UserDefaults.standard.removeObject(forKey: "qrRaw")
        } else {
            UserDefaults.standard.set(raw, forKey: "qrRaw")   // fallback so pairing still survives a relaunch
        }
        showToast(t(.qrSaved))
        log("QR saved: Wi-Fi \(parsed.ssid), modelId \(parsed.modelId ?? "-")")
        if parsed.supportsP2p && !parsed.supportsAp { log(t(.wifiDirectWarn)) }
    }

    func copyPassword() {
        guard let pwd = qr?.pwd else { return }
        // Expire from the clipboard after two minutes so the password doesn't linger.
        UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: pwd]],
                                      options: [.expirationDate: Date().addingTimeInterval(120)])
        showToast(t(.passwordCopied))
    }

    func openWifiSettings() {
        if let u = URL(string: "App-prefs:WIFI"), UIApplication.shared.canOpenURL(u) {
            UIApplication.shared.open(u)
        } else if let u = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(u)
        }
    }

    func refreshNetwork() {
        phoneIP = LocalNetwork.wifi()?.ip ?? ""
    }

    func showToast(_ text: String) {
        toast = text
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self?.toast == text { self?.toast = nil }
        }
    }

    // MARK: sessions

    func startBike() { start(.bike) }
    func startDemo() { start(.demo) }

    private func start(_ m: Mode) {
        guard mode == .off else { return }
        if m == .bike && UIScreen.main.isCaptured {
            log("Mirror is running and owns the ports: stop the broadcast first")
            return
        }
        var cfg = SharedSettings.sessionConfig(fps: dashFps, kbps: dashKbps)
        let b = UIScreen.main.nativeBounds
        cfg.phoneScreen = (Int(b.width), Int(b.height))
        if m == .demo {
            cfg.bikeHost = "127.0.0.1"
            cfg.requireWifi = false
            let d = DemoDash()
            d.onLog = { [weak self] line in Task { @MainActor in self?.log(line) } }
            do { try d.start() } catch { log("demo dash failed: \(error)"); return }
            demoDash = d
        }
        do {
            let s = try EasyConnSession(config: cfg, source: dashboard)
            s.onLog = { [weak self] line in Task { @MainActor in self?.log(line) } }
            s.onState = { [weak self] st in Task { @MainActor in self?.state = st } }
            s.onDashInfo = { [weak self] d in Task { @MainActor in self?.dash = d } }
            s.onEncoderChange = { [weak self] hw in Task { @MainActor in self?.hardwareEncoder = hw } }
            let renderer = preview
            s.onAccessUnit = { [weak self] au, key in
                renderer.enqueue(au, isKey: key)
                Task { @MainActor in self?.countFrame(au.count) }
            }
            if forceSoftware { s.setForceSoftware(true) }
            try s.start()
            session = s
            mode = m
            preview.reset()
            location.start(background: true)
            UIApplication.shared.isIdleTimerDisabled = settings.keepScreenOn
            startStats()
            log(m == .demo ? "demo mode started" : "connecting to the bike (\(dashFps) fps, \(dashKbps) kbps)")
        } catch {
            demoDash?.stop(); demoDash = nil
            state = .failed(error.localizedDescription)
            log("start failed: \(error)")
        }
    }

    func stop() {
        session?.stop()
        session = nil
        demoDash?.stop()
        demoDash = nil
        mode = .off
        state = .idle
        if !mirrorArmed { location.stop() }
        statsTimer?.invalidate(); statsTimer = nil
        fps = 0; kbps = 0
        preview.reset()
        UIApplication.shared.isIdleTimerDisabled = false
        if dimmed { toggleDim() }
    }

    func resetTrip() { location.resetTrip() }

    private func countFrame(_ bytes: Int) {
        frameCount += 1
        byteCount += bytes
    }

    private func startStats() {
        statsTimer?.invalidate()
        statsTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.fps = self.frameCount
                self.kbps = self.byteCount * 8 / 1000
                self.frameCount = 0
                self.byteCount = 0
            }
        }
    }

    /// Brightness 0 plus a black overlay: the panel draws almost nothing while the app stays in front.
    func toggleDim() {
        if dimmed {
            UIScreen.main.brightness = savedBrightness
        } else {
            savedBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 0
        }
        dimmed.toggle()
    }

    // MARK: Mirror -> dashboard when the phone locks

    /// Keep the app alive (location) while a broadcast may run, so that when iOS ends it on lock we can
    /// put the dashboard on the bike instead of leaving it blank.
    private func armMirrorFallback() {
        guard settings.dashWhenMirrorStops, location.authorized, qr != nil || !bikeHost.isEmpty else { return }
        mirrorArmed = true
        location.start(background: true)
        captureWatch?.invalidate()
        // Backup for the notification, which is not always delivered to a background app.
        captureWatch = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.captureChanged() }
        }
    }

    private func disarmMirrorFallback() {
        mirrorArmed = false
        captureWatch?.invalidate(); captureWatch = nil
        if mode == .off { location.stop() }
    }

    private func captureChanged() {
        let now = UIScreen.main.isCaptured
        guard now != screenCaptured else { return }
        screenCaptured = now
        if now {
            // A broadcast started: it needs the ports.
            if mode == .bike { stop() }
            log("screen sharing started")
        } else {
            log("screen sharing ended")
            guard mirrorArmed, settings.dashWhenMirrorStops, mode == .off else { return }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 2_000_000_000)   // let the extension release the ports
                guard let self, self.mode == .off, !UIScreen.main.isCaptured else { return }
                self.log("switching the bike to the dashboard")
                self.startBike()
                if self.inBackground { self.session?.appDidEnterBackground() }
            }
        }
    }

    // MARK: app lifecycle

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            inBackground = false
            refreshNetwork()
            preview.enabled = true
            session?.resumeHardware()
            if mode != .off { startStats() }
            snapshot = location.snapshot
            if !mirrorTabOpen && !UIScreen.main.isCaptured && mode == .off { disarmMirrorFallback() }
            if settings.autoConnect, onboarded, mode == .off, qr != nil, !mirrorTabOpen, !UIScreen.main.isCaptured {
                startBike()
            }
        case .background:
            inBackground = true
            if dimmed { toggleDim() }               // never leave the phone stuck at zero brightness
            preview.enabled = false                 // nobody can see it: skip the decode
            statsTimer?.invalidate(); statsTimer = nil
            session?.appDidEnterBackground()        // keep streaming with the screen-off encoder
        default:
            break
        }
    }

    // MARK: log

    func log(_ s: String) {
        logs.append("\(logFmt.string(from: Date())) \(s)")
        if logs.count > 500 { logs.removeFirst(logs.count - 500) }
    }

    func broadcastLog() -> String {
        guard let url = SharedSettings.logURL, let text = try? String(contentsOf: url) else {
            return SharedSettings.groupAvailable ? "(no Mirror log yet)" :
                "(App Group was removed when the app was signed: the Mirror log is not available, Mirror itself still works)"
        }
        return String(text.suffix(20_000))
    }

    var statusText: String {
        switch state {
        case .idle: return t(.stIdle)
        case .probing: return mode == .demo ? t(.stProbingDemo) : t(.stProbing)
        case .waitingForBike: return t(.stWaiting)
        case .handshaking: return t(.stHandshake)
        case .streaming: return mode == .demo ? t(.stStreamingDemo) : t(.stStreaming)
        case .failed(let why):
            if why == EasyConnSession.localNetworkDenied { return t(.lnDenied) }
            return "\(t(.stFailed)): \(why)"
        }
    }

    var statusColor: Color {
        switch state {
        case .streaming: return .green
        case .failed: return .red
        case .idle: return .gray
        default: return .orange
        }
    }
}

/// The dashboard background photo, kept as a small JPEG in Application Support.
enum BackgroundImageStore {
    private static var url: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("dash-background.jpg")
    }

    /// Scales to cover 800x416 (the dash) and stores it; returns false if anything fails.
    static func save(_ image: UIImage) -> Bool {
        guard let url else { return false }
        let target = CGSize(width: 800, height: 416)
        let scale = max(target.width / max(image.size.width, 1), target.height / max(image.size.height, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let out = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(x: (target.width - size.width) / 2, y: (target.height - size.height) / 2,
                                  width: size.width, height: size.height))
        }
        guard let data = out.jpegData(compressionQuality: 0.85) else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            return false
        }
    }

    static func load() -> CGImage? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)?.cgImage
    }

    static func remove() {
        if let url { try? FileManager.default.removeItem(at: url) }
    }
}
