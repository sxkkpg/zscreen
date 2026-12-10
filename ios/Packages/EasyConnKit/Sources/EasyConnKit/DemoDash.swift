import Foundation
import Network

/// A pretend motorcycle dash living inside the app (loopback), so the whole pipeline — probe, handshake,
/// capture size, lock-step frame pulls — runs on the phone without a bike. Behaves like a Zontes 125X/150X.
public final class DemoDash {
    public var onLog: ((String) -> Void)?
    public private(set) var framesPulled = 0

    private let q = DispatchQueue(label: "easyconn.demodash")
    private let probePort: UInt16
    private let pxcPort: UInt16, mediaPort: UInt16, dataPort: UInt16
    private let width: Int, height: Int
    private var listener: NWListener?
    private var conns = [NWConnection]()
    private var running = false

    public init(probePort: UInt16 = 10930, pxcPort: UInt16 = 10922, mediaPort: UInt16 = 10921, dataPort: UInt16 = 10920,
                width: Int = 800, height: Int = 416) {
        self.probePort = probePort; self.pxcPort = pxcPort; self.mediaPort = mediaPort; self.dataPort = dataPort
        self.width = width; self.height = height
    }

    public func start() throws {
        let p = NWParameters.tcp
        p.allowLocalEndpointReuse = true
        p.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: probePort)!)
        let l = try NWListener(using: p)
        l.newConnectionHandler = { [weak self] c in self?.q.async { self?.onProbe(c) } }
        l.start(queue: q)
        listener = l
        running = true
        log("demo dash listening on 127.0.0.1:\(probePort)")
    }

    public func stop() {
        q.sync {
            running = false
            listener?.cancel(); listener = nil
            conns.forEach { $0.cancel() }; conns.removeAll()
        }
    }

    private func log(_ s: String) { onLog?("[DEMO] " + s) }

    // MARK: probe -> connect back

    private func onProbe(_ c: NWConnection) {
        c.start(queue: q)
        c.receive(minimumIncompleteLength: 16, maximumLength: 4096) { [weak self] data, _, _, _ in
            guard let self, let data else { c.cancel(); return }
            var parser = PxcFrameParser()
            guard let f = try? parser.feed(data).first, f.cmd == PxcCmd.mdnsRespond else { c.cancel(); return }
            c.send(content: PxcFrame(cmd: PxcCmd.mdnsRespondAck, payload: Data(#"{"status":true}"#.utf8)).encoded(),
                   completion: .contentProcessed { _ in c.cancel() })
            self.q.asyncAfter(deadline: .now() + 0.3) { self.connectBack() }
        }
    }

    private func open(_ port: UInt16) -> NWConnection {
        let c = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        conns.append(c)
        c.start(queue: q)
        drain(c, enabled: port != dataPort)
        return c
    }

    /// Control sockets: read and ignore whatever the phone says (acks, APPSTATUS, heartbeats).
    private func drain(_ c: NWConnection, enabled: Bool) {
        guard enabled else { return }
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] _, _, done, err in
            if done || err != nil { return }
            self?.drain(c, enabled: true)
        }
    }

    private func pxc(_ c: NWConnection, _ cmd: Int32, _ json: String = "") {
        c.send(content: PxcFrame(cmd: cmd, payload: Data(json.utf8)).encoded(), completion: .contentProcessed { _ in })
    }

    private func connectBack() {
        guard running else { return }
        log("dash connecting back")
        let ctrl = open(pxcPort)
        pxc(ctrl, PxcCmd.channelCarCtrl)
        pxc(ctrl, PxcCmd.clientInfo,
            #"{"HUID":"DEMO150X0000001","HUName":"MotoLink-Demo","channel":"21340","sdkVersion":"0.9.29.1","socketTimeoutPeriodWifi":9}"#)
        pxc(ctrl, PxcCmd.querySpeed, #"{"usbSpeed":0,"wifiSpeed":0}"#)
        q.asyncAfter(deadline: .now() + 0.2) {
            let data = self.open(self.pxcPort)
            self.pxc(data, PxcCmd.channelCarData)
            self.pxc(data, PxcCmd.checkSn, #"{"client_set":"easy_conn","sn":"DEMO"}"#)
            self.q.asyncAfter(deadline: .now() + 0.2) { self.startMedia() }
        }
    }

    private func startMedia() {
        guard running else { return }
        let media = open(mediaPort)
        var body = Data()
        body.appendLE(Int16(width)); body.appendLE(Int16(height))
        body.appendLE(Int32(30)); body.appendLE(Int32(2))
        body.append(Data(count: 20))
        for r in [ReqBase(cmdType: ReqCmd.configCapture, body: body), ReqBase(cmdType: ReqCmd.getVersion),
                  ReqBase(cmdType: ReqCmd.dataStart)] {
            media.send(content: r.encoded(), completion: .contentProcessed { _ in })
        }
        q.asyncAfter(deadline: .now() + 0.2) {
            let dataSock = self.open(self.dataPort)
            self.pull(dataSock)
        }
    }

    /// Lock-step: ask for one frame, read [len][access unit], ask for the next.
    private func pull(_ c: NWConnection) {
        guard running else { return }
        c.send(content: ReqBase(cmdType: ReqCmd.dataNext).encoded(), completion: .contentProcessed { _ in })
        c.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] head, _, done, err in
            guard let self, let head, head.count == 4, !done, err == nil else { return }
            let h = [UInt8](head)
            var n = 0
            for k in 0..<4 { n |= Int(h[k]) << (8 * k) }      // little-endian length
            guard n > 0, n < 8_000_000 else { self.log("bad frame size \(n)"); return }
            c.receive(minimumIncompleteLength: n, maximumLength: n) { body, _, done2, err2 in
                guard body?.count == n, !done2, err2 == nil else { return }
                self.framesPulled += 1
                if self.framesPulled == 1 { self.log("first frame pulled (\(n) bytes)") }
                self.pull(c)
            }
        }
    }
}
