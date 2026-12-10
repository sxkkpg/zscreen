#!/usr/bin/env python3
"""
Fake EasyConn/Carbit dash (ทำตัวเหมือนจอ Zontes 125X/150X) สำหรับทดสอบฝั่ง "มือถือ" โดยไม่ต้องมีรถ.

  python fake_dash.py --frames 60 --out pulled.h264
  python dash_test.py --host 127.0.0.1 --seconds 5      (อีกหน้าต่าง)

ตรวจ: probe, connect-back, CLIENT_INFO reply (ตรวจลายเซ็น RSA ของ HUID จริง), CHECK_SN result บน CAR_DATA,
APPSTATUS, QUERY_TIME JSON, ack คำสั่งที่ไม่รู้จัก, CONFIG_CAPTURE, DATA_START, ดึงเฟรมแบบ lock-step
และเช็กว่าเฟรมแรกเป็น SPS+PPS+IDR. จบแล้วถอดรหัส .h264 เป็น PNG (ถ้ามี ffmpeg).
"""
from __future__ import annotations

import argparse
import base64
import json
import queue
import shutil
import socket
import struct
import subprocess
import sys
import threading
import time

from cryptography.hazmat.primitives import serialization

sys.path.insert(0, __import__("os").path.dirname(__file__))
from dash_test import pxc_encode, pxc_read, req_encode, recv_exact, split_annexb  # noqa: E402

HUID = "ZT125TX0100421"
CLIENT_INFO = {
    "HUID": HUID, "HUName": "ZT-FAKE125X", "channel": "21340", "flavor": 65561,
    "sdkVersion": "0.9.29.1", "socketTimeoutPeriodWifi": 9, "supportScreenMirroring": True,
    "screenType": 1, "productType": 3, "mirrorMode": 1, "currentHUTime": 1234,
}


class Checks:
    def __init__(self):
        self.items: list[tuple[str, bool, str]] = []

    def __call__(self, name: str, ok: bool, detail: str = "") -> bool:
        self.items.append((name, ok, detail))
        print(f"  {'PASS' if ok else 'FAIL'}  {name} {detail}", flush=True)
        return ok


class Conn:
    """Socket + background reader so unsolicited frames (APPSTATUS, heartbeats) never block a check."""

    def __init__(self, host: str, port: int, kind: str):
        self.sock = socket.create_connection((host, port), timeout=5)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.kind = kind
        self.q: "queue.Queue" = queue.Queue()
        self.seen: list[int] = []
        if kind == "pxc":
            threading.Thread(target=self._pxc_reader, daemon=True).start()

    def _pxc_reader(self):
        try:
            self.sock.settimeout(None)
            while True:
                fr = pxc_read(self.sock)
                if fr is None:
                    break
                self.seen.append(fr[0])
                if fr[0] == 0x70000000:          # phone heartbeat -> ack like a dash
                    self.sock.sendall(pxc_encode(0x70000001))
                    continue
                self.q.put(fr)
        except OSError:
            pass
        self.q.put(None)

    def send_pxc(self, cmd: int, body: bytes | dict = b""):
        if isinstance(body, dict):
            body = json.dumps(body).encode()
        self.sock.sendall(pxc_encode(cmd, body))

    def expect(self, cmd: int, timeout: float = 4.0):
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            try:
                fr = self.q.get(timeout=max(0.01, end - time.monotonic()))
            except queue.Empty:
                break
            if fr is None:
                return None
            if fr[0] == cmd:
                return fr
        return None


def verify_signature(pub_b64: str, sig_b64: str, message: bytes) -> bool:
    pub = serialization.load_der_public_key(base64.b64decode(pub_b64)).public_numbers()
    sig = int.from_bytes(base64.b64decode(sig_b64), "big")
    k = (pub.n.bit_length() + 7) // 8
    em = pow(sig, pub.e, pub.n).to_bytes(k, "big")
    if not em.startswith(b"\x00\x01"):
        return False
    sep = em.index(b"\x00", 2)
    return set(em[2:sep]) == {0xFF} and em[sep + 1:] == message


def run(args) -> int:
    chk = Checks()
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind((args.bind, args.probe_port))
    srv.listen(2)
    srv.settimeout(args.wait)
    print(f"[fake dash] {CLIENT_INFO['HUName']} waiting for probe on {args.bind}:{args.probe_port}", flush=True)
    # Windows: บางโปรแกรม (เบราว์เซอร์/แอนติไวรัส/ตัวสแกนพอร์ต) ยิง HTTP มาที่พอร์ตบน localhost ได้
    # -> ไม่สนการเชื่อมต่อที่ไม่ใช่ probe ของ EasyConn แล้วรอตัวถัดไป
    deadline = time.monotonic() + args.wait
    while True:
        srv.settimeout(max(0.1, deadline - time.monotonic()))
        try:
            c, addr = srv.accept()
        except socket.timeout:
            chk("probe received", False, "(timeout)")
            return 1
        c.settimeout(5)
        try:
            fr = pxc_read(c)
        except (ValueError, OSError) as e:
            print(f"  skip  non-EasyConn connection from {addr[0]}:{addr[1]} ({str(e)[:60]})", flush=True)
            c.close()
            continue
        if fr is not None and fr[0] == 0x70000010:
            break
        c.close()
    chk("probe 0x70000010", True, fr[1].decode())
    c.sendall(pxc_encode(0x70000011, b'{"status":true}'))
    c.close()
    phone = addr[0]
    time.sleep(0.3)

    # ---- CAR_CTRL
    ctrl = Conn(phone, args.pxc_port, "pxc")
    ctrl.send_pxc(0x10000)
    chk("CAR_CTRL select ack 0x10001", ctrl.expect(0x10001) is not None)
    ctrl.send_pxc(0x10010, CLIENT_INFO)
    rep = ctrl.expect(0x10011)
    if chk("CLIENT_INFO reply 0x10011", rep is not None):
        info = json.loads(rep[1])
        chk("reply spoofs official package", info.get("package") == "com.cfmoto.cfmotointernational")
        chk("encryptedHUID = RSA(PKCS1 type1) of HUID",
            verify_signature(info["pubkey"], info["encryptedHUID"], HUID.encode()))
    ctrl.send_pxc(0x10690, {"usbSpeed": 0, "wifiSpeed": 0})
    chk("QUERY_SPEED reply 0x10691", ctrl.expect(0x10691) is not None)

    # ---- CAR_DATA
    data = Conn(phone, args.pxc_port, "pxc")
    data.send_pxc(0x20000)
    chk("CAR_DATA select ack 0x20001", data.expect(0x20001) is not None)
    app = data.expect(0x20020, timeout=3)
    chk("APPSTATUS 0x20020 on CAR_DATA (Zontes)", app is not None, app[1][:60].decode() if app else "")
    data.send_pxc(0x10780, {"log": "mdns success"})
    chk("unknown notify 0x10780 acked 0x10781", data.expect(0x10781) is not None)
    data.send_pxc(0x103E0, {"client_set": "easy_conn", "sn": "SNFAKE123"})
    chk("CHECK_SN ack 0x103e1", data.expect(0x103E1) is not None)
    res = data.expect(0x201C0)
    chk("CHECK_SN_RESULT on CAR_DATA", res is not None and b'"isOk":true' in res[1].replace(b" ", b""))
    data.send_pxc(0x201C1)
    ctrl.send_pxc(0x10450)
    qt = ctrl.expect(0x10451)
    chk("QUERY_TIME reply has Zontes time JSON", qt is not None and b"currentTime" in qt[1])
    stamp = struct.pack("<iiii", -2, 21340, 1, 0) + b"2026-12-05 20:00:00.123000000"
    ctrl.send_pxc(0x10600, stamp)
    ts = ctrl.expect(0x10601)
    chk("HU_TIME_SYNC echoed", ts is not None and ts[1] == stamp)
    ctrl.send_pxc(0x70000000)
    chk("heartbeat ack", ctrl.expect(0x70000001) is not None)

    # ---- media plane
    mctrl = Conn(phone, args.media_port, "media")
    body = struct.pack("<hhiiihhiBBBBBB2s", args.width, args.height, 30, 2, 2, 1, 5, 2_500_000,
                       0, 0, 0, 0, 0, 0, b"\0\0") + HUID.encode()
    mctrl.sock.sendall(req_encode(16, body))
    head = recv_exact(mctrl.sock, 8)
    t, ln, _ = struct.unpack("<hHi", head)
    rb = recv_exact(mctrl.sock, ln)
    enc, cw, ch = struct.unpack_from("<ihh", rb)
    chk("CONFIG_CAPTURE reply 17", t == 17, f"enc={enc} {cw}x{ch}")
    chk("capture rounded to /16", (cw, ch) == (args.width & ~15, args.height & ~15))
    mctrl.sock.sendall(req_encode(48))
    t, ln, _ = struct.unpack("<hHi", recv_exact(mctrl.sock, 8))
    recv_exact(mctrl.sock, ln)
    chk("GET_VERSION reply 49", t == 49)
    mctrl.sock.sendall(req_encode(112))
    t, ln, _ = struct.unpack("<hHi", recv_exact(mctrl.sock, 8))
    chk("DATA_START reply 113", t == 113)

    dsock = socket.create_connection((phone, args.data_port), timeout=9)  # 9 s = dash socket timeout
    pulled = bytearray()
    sizes, t0 = [], time.monotonic()
    first_types: list[int] = []
    try:
        for i in range(args.frames):
            if args.slow and i % 3 == 0: time.sleep(0.25)
            dsock.sendall(req_encode(114))
            n = struct.unpack("<i", recv_exact(dsock, 4))[0]
            au = recv_exact(dsock, n)
            if au is None:
                break
            if i == 0:
                first_types = [nal[0] & 0x1F for nal in split_annexb(bytearray(au) + b"\0\0\0\1")[0]]
            pulled += au
            sizes.append(n)
    except (OSError, TypeError) as e:
        chk("frame pull", False, f"stopped after {len(sizes)}: {e}")
    dur = time.monotonic() - t0
    chk(f"pulled {args.frames} frames lock-step", len(sizes) == args.frames,
        f"{len(sizes)} in {dur:.1f}s ≈ {len(sizes) / max(dur, 1e-3):.1f} fps, avg {sum(sizes) // max(len(sizes), 1)} B")
    chk("first frame = SPS+PPS+IDR", first_types[:3] == [7, 8, 5], f"nal types {first_types}")
    with open(args.out, "wb") as f:
        f.write(pulled)
    if shutil.which("ffmpeg") and pulled:
        png = args.out.rsplit(".", 1)[0] + ".png"
        r = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "h264", "-i", args.out,
                            "-vf", f"select=eq(n\\,{max(len(sizes) - 1, 0)})", "-frames:v", "1", png],
                           capture_output=True)
        probe = subprocess.run(["ffprobe", "-v", "error", "-count_frames", "-select_streams", "v:0",
                                "-show_entries", "stream=profile,width,height,nb_read_frames", "-of", "json",
                                args.out], capture_output=True, text=True)
        st = json.loads(probe.stdout or "{}").get("streams", [{}])[0]
        chk("stream decodes cleanly", r.returncode == 0 and int(st.get("nb_read_frames", 0)) == len(sizes),
            f"{st.get('profile')} {st.get('width')}x{st.get('height')} frames={st.get('nb_read_frames')} -> {png}")
    for s in (dsock, mctrl.sock, data.sock, ctrl.sock):
        s.close()
    srv.close()
    fails = [n for n, ok, _ in chk.items if not ok]
    print(f"[fake dash] {len(chk.items) - len(fails)}/{len(chk.items)} checks passed", flush=True)
    return 1 if fails else 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--bind", default="127.0.0.1")
    ap.add_argument("--probe-port", type=int, default=10930)
    ap.add_argument("--pxc-port", type=int, default=10922)
    ap.add_argument("--media-port", type=int, default=10921)
    ap.add_argument("--data-port", type=int, default=10920)
    ap.add_argument("--width", type=int, default=800)
    ap.add_argument("--height", type=int, default=416)
    ap.add_argument("--frames", type=int, default=60)
    ap.add_argument("--wait", type=int, default=30)
    ap.add_argument("--out", default="pulled.h264")
    ap.add_argument("--slow", action="store_true", help="pull slower than the source (backlog/keyframe recovery)")
    sys.exit(run(ap.parse_args()))
