#!/usr/bin/env python3
"""
MotoLink dash test — ทดสอบว่าเชื่อมกับจอ EasyConn/Carbit (Zontes 125X/150X ฯลฯ) และให้จอดึงภาพได้จริงไหม
โดยใช้โน้ตบุ๊ก (Windows/Linux/macOS) แทนมือถือ ก่อนลงแอป iOS

ขั้นตอนที่สคริปต์ทำ (โปรโตคอลตาม RideScreen AA / OpenCfMoto, AGPL-3.0):
  1. เปิด TCP server ที่พอร์ต 10920, 10921, 10922 (ฝั่ง "มือถือ" เป็น server)
  2. ส่ง probe ไปที่จอ :10930 แล้วรอจอต่อกลับมา
  3. ตอบ handshake (CLIENT_INFO + RSA, CHECK_SN, heartbeat, APPSTATUS/เวลา สำหรับ Zontes)
  4. จอขอขนาดภาพ (CONFIG_CAPTURE) แล้วดึงเฟรม H.264 ทีละเฟรม -> เราส่ง test pattern จาก ffmpeg
  5. สรุปผลแต่ละขั้น + บันทึก log และ CLIENT_INFO ของจอไว้ในโฟลเดอร์เดียวกัน

ต้องมี: Python 3.9+, `pip install cryptography`, และ ffmpeg อยู่ใน PATH
"""
from __future__ import annotations

import argparse
import json
import os
import queue
import shutil
import socket
import struct
import subprocess
import sys
import threading
import time
import uuid
from datetime import datetime

try:
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric import rsa
except ImportError:  # pragma: no cover
    sys.exit("ต้องติดตั้งก่อน: pip install cryptography")

# ---------------------------------------------------------------- constants
PORT_DATA, PORT_MEDIA_CTRL, PORT_PXC, PORT_PROBE = 10920, 10921, 10922, 10930

CMD_CAR_CTRL, CMD_CAR_DATA = 0x10000, 0x20000
CMD_CLIENT_INFO, CMD_CLIENT_INFO_RLY = 0x10010, 0x10011
CMD_QUERY_SPEED, CMD_QUERY_SPEED_RLY = 0x10690, 0x10691
CMD_CHECK_SN, CMD_CHECK_SN_ACK, CMD_CHECK_SN_RESULT = 0x103E0, 0x103E1, 0x201C0
CMD_HU_TIME_SYNC, CMD_HU_TIME_SYNC_ACK = 0x10600, 0x10601
CMD_HU_QUERY_TIME, CMD_HU_QUERY_TIME_ACK = 0x10450, 0x10451
CMD_APPSTATUS_FG = 0x20020
CMD_HEARTBEAT, CMD_HEARTBEAT_ACK = 0x70000000, 0x70000001
CMD_PROBE, CMD_PROBE_ACK = 0x70000010, 0x70000011

REQ_CONFIG_CAPTURE, RLY_CONFIG_CAPTURE = 16, 17
REQ_TOUCH = 32
REQ_GET_VERSION, RLY_GET_VERSION = 48, 49
REQ_HEARTBEAT, RLY_HEARTBEAT = 64, 65
REQ_CONFIG_EXT, RLY_CONFIG_EXT = 96, 97
REQ_DATA_START, RLY_DATA_START = 112, 113
REQ_DATA_NEXT = 114

# CLIENT_INFO "channel" ของจอ Zontes ที่ต้องการ APPSTATUS + เวลาแบบ OEM (125X/150X = 21340)
ZONTES_CHANNELS = {"21340", "21334", "21322", "34808"}
SPOOFED_PACKAGE = "com.cfmoto.cfmotointernational"
DEFAULT_GATEWAYS = ["192.168.3.1", "192.168.0.1", "192.168.49.1", "192.168.4.1", "192.168.1.1"]


# ---------------------------------------------------------------- logging
class Log:
    def __init__(self, path: str | None):
        self.lock = threading.Lock()
        self.f = open(path, "w", encoding="utf-8") if path else None
        self.t0 = time.monotonic()

    def __call__(self, msg: str) -> None:
        line = f"[{time.monotonic() - self.t0:7.2f}s] {msg}"
        with self.lock:
            print(line, flush=True)
            if self.f:
                self.f.write(line + "\n")
                self.f.flush()


# ---------------------------------------------------------------- framing
def pxc_encode(cmd: int, payload: bytes = b"") -> bytes:
    total = 16 + len(payload)
    cmd32 = cmd & 0xFFFFFFFF
    return struct.pack("<IIII", cmd32, total, cmd32 ^ total, 0) + payload


def recv_exact(sock: socket.socket, n: int) -> bytes | None:
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            return None
        buf += chunk
    return bytes(buf)


def pxc_read(sock: socket.socket) -> tuple[int, bytes] | None:
    head = recv_exact(sock, 16)
    if head is None:
        return None
    cmd, total, magic, _ = struct.unpack("<IIII", head)
    if cmd ^ total != magic or total < 16 or total > 4 * 1024 * 1024:
        raise ValueError(f"bad PXC header cmd=0x{cmd:x} total={total} magic=0x{magic:x}")
    body = recv_exact(sock, total - 16) if total > 16 else b""
    if body is None:
        return None
    return cmd, body


def req_encode(cmd_type: int, body: bytes = b"", token: int = 0) -> bytes:
    return struct.pack("<hHi", cmd_type, len(body), token) + body


def req_read(sock: socket.socket) -> tuple[int, int, bytes] | None:
    head = recv_exact(sock, 8)
    if head is None:
        return None
    cmd_type, length, token = struct.unpack("<hHi", head)
    body = recv_exact(sock, length) if length else b""
    if body is None:
        return None
    return cmd_type, token, body


# ---------------------------------------------------------------- RSA (Carbit RSAUtil)
class RsaKeys:
    """1024-bit RSA, X.509 SubjectPublicKeyInfo base64, HUID 'encrypted with the private key'
    = PKCS#1 v1.5 type-1 padding of the raw bytes, no hash (Java Cipher RSA/ECB/PKCS1Padding + private key)."""

    def __init__(self) -> None:
        self.key = rsa.generate_private_key(public_exponent=65537, key_size=1024)
        der = self.key.public_key().public_bytes(
            serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo)
        import base64
        self.pub_b64 = base64.b64encode(der).decode()

    def sign_raw(self, data: bytes) -> str:
        import base64
        nums = self.key.private_numbers()
        n, d = nums.public_numbers.n, nums.d
        k = (n.bit_length() + 7) // 8
        if len(data) > k - 11:
            raise ValueError("HUID too long for RSA block")
        em = b"\x00\x01" + b"\xff" * (k - 3 - len(data)) + b"\x00" + data
        sig = pow(int.from_bytes(em, "big"), d, n).to_bytes(k, "big")
        return base64.b64encode(sig).decode()


# ---------------------------------------------------------------- H.264 source (ffmpeg)
class FfmpegSource:
    """ffmpeg testsrc -> H.264 Baseline 3.1 Annex-B, split into access units (SPS/PPS before each IDR)."""

    def __init__(self, width: int, height: int, fps: int, bitrate_k: int, log: Log):
        self.width, self.height, self.fps, self.log = width, height, fps, log
        self.frames: "queue.Queue[bytes]" = queue.Queue(maxsize=8)
        self.proc: subprocess.Popen | None = None
        self.stopped = False
        ffmpeg = shutil.which("ffmpeg")
        if not ffmpeg:
            raise RuntimeError("ไม่เจอ ffmpeg ใน PATH (Windows: winget install Gyan.FFmpeg)")
        vf = ("drawbox=x=0:y=0:w=iw:h=ih*0.30:color=black@0.6:t=fill,"
              "drawtext=text='ZScreen TEST %{localtime\\:%H\\\\\\:%M\\\\\\:%S}':"
              "x=20:y=h*0.06:fontsize=h*0.14:fontcolor=white")
        args = [ffmpeg, "-hide_banner", "-loglevel", "error", "-re",
                "-f", "lavfi", "-i", f"testsrc2=size={width}x{height}:rate={fps}",
                "-vf", vf,
                "-c:v", "libx264", "-preset", "ultrafast", "-tune", "zerolatency",
                "-profile:v", "baseline", "-level", "3.1", "-pix_fmt", "yuv420p",
                "-b:v", f"{bitrate_k}k", "-maxrate", f"{bitrate_k}k", "-bufsize", f"{bitrate_k // 2}k",
                "-g", str(fps), "-keyint_min", str(fps), "-sc_threshold", "0", "-bf", "0",
                "-threads", "1", "-x264-params", "repeat-headers=1:aud=0:slices=1:sliced-threads=0",
                "-f", "h264", "-"]
        try:
            self.proc = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        except OSError as e:
            raise RuntimeError(f"เปิด ffmpeg ไม่ได้: {e}")
        # drawtext ต้องมี fontconfig; ถ้า ffmpeg build ไม่มี drawtext ให้ลองใหม่แบบไม่มีข้อความ
        time.sleep(0.4)
        if self.proc.poll() is not None:
            err = self.proc.stderr.read().decode(errors="replace").strip()
            log(f"[VIDEO] ffmpeg ไม่รับ drawtext ({err[:120]}) -> ใช้ test pattern ไม่มีข้อความ")
            vf_idx = args.index("-vf")
            del args[vf_idx:vf_idx + 2]
            self.proc = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        threading.Thread(target=self._reader, daemon=True, name="ffmpeg-reader").start()
        log(f"[VIDEO] ffmpeg {width}x{height}@{fps} Baseline 3.1 {bitrate_k}kbps")

    def _reader(self) -> None:
        buf = bytearray()
        pending: list[bytes] = []
        has_vcl = False
        out = self.proc.stdout
        while not self.stopped:
            chunk = out.read1(65536) if hasattr(out, "read1") else out.read(4096)
            if not chunk:
                break
            buf += chunk
            nals, buf = split_annexb(buf)
            for nal in nals:
                t = nal[0] & 0x1F
                if t in (6, 9):          # SEI / AUD: จอที่ทดสอบกับ MediaCodec ไม่เคยเห็น
                    continue
                # access unit ใหม่เริ่มที่ SPS/PPS หรือ slice ที่ first_mb_in_slice == 0 (บิตแรก = 1)
                starts_new = t in (7, 8) or (t in (1, 5) and len(nal) > 1 and nal[1] & 0x80)
                if starts_new and has_vcl:
                    self._put(b"".join(b"\x00\x00\x00\x01" + n for n in pending))
                    pending, has_vcl = [], False
                pending.append(nal)
                has_vcl = has_vcl or t in (1, 5)

    def _put(self, au: bytes) -> None:
        # คุมจังหวะให้เท่า fps จริง (ffmpeg -re กับ lavfi บางเวอร์ชันไม่หน่วง)
        self.count = getattr(self, "count", 0) + 1
        if not hasattr(self, "t0"):
            self.t0 = time.monotonic()
        delay = self.t0 + self.count / self.fps - time.monotonic()
        if delay > 0:
            time.sleep(delay)
        is_key = au[4] & 0x1F == 7
        if getattr(self, "awaiting_key", False):
            if not is_key:
                return                   # อย่าส่ง P-frame ที่เฟรมอ้างอิงถูกทิ้งไปแล้ว
            self.awaiting_key = False
        try:
            self.frames.put_nowait(au)
        except queue.Full:
            # จอตามไม่ทัน: ทิ้งเฟรมเก่าทั้งหมดแล้วรอ keyframe ถัดไป (ทิ้ง P-frame เดี่ยวๆ ภาพจะแตก)
            with self.frames.mutex:
                self.frames.queue.clear()
            if is_key:
                self.frames.put_nowait(au)
            else:
                self.awaiting_key = True

    def next_frame(self, timeout: float) -> bytes | None:
        try:
            return self.frames.get(timeout=timeout)
        except queue.Empty:
            return None

    def stop(self) -> None:
        self.stopped = True
        if self.proc and self.proc.poll() is None:
            self.proc.kill()


class PcmSource:
    """Screen-off path of the iOS app: raw frames -> PcmSkipEncoder (I_PCM + P_Skip). Lets you check on the
    real bike that the dash also accepts the stream iOS sends while the phone is locked."""

    def __init__(self, width: int, height: int, fps: int, log: Log):
        from pcm_h264 import PcmSkipEncoder
        self.width, self.height, self.fps, self.log = width, height, fps, log
        self.enc = PcmSkipEncoder(width, height)
        self.frames: "queue.Queue[bytes]" = queue.Queue(maxsize=4)
        self.latest: bytes | None = None
        self.stopped = False
        ffmpeg = shutil.which("ffmpeg")
        if not ffmpeg:
            raise RuntimeError("ไม่เจอ ffmpeg ใน PATH")
        # เปลี่ยนภาพแค่ 1 ครั้ง/วิ (เหมือนหน้าปัดตอนดับจอ) ที่เหลือเป็นเฟรม skip ขนาด ~10 ไบต์
        src = (f"testsrc2=size={width}x{height}:rate=1,"
               "drawtext=text='ZScreen PCM %{localtime\\:%H\\\\\\:%M\\\\\\:%S}':"
               "x=20:y=h*0.06:fontsize=h*0.14:fontcolor=white:box=1:boxcolor=black@0.6")
        args = [ffmpeg, "-hide_banner", "-loglevel", "error", "-re", "-f", "lavfi", "-i", src,
                "-f", "rawvideo", "-pix_fmt", "bgra", "-"]
        self.proc = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        time.sleep(0.4)
        if self.proc.poll() is not None:
            args[args.index(src)] = f"testsrc2=size={width}x{height}:rate=1"
            self.proc = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        threading.Thread(target=self._reader, daemon=True).start()
        threading.Thread(target=self._encoder, daemon=True).start()
        log(f"[VIDEO] PCM/skip software encoder {width}x{height}@{fps} (iOS screen-off path)")

    def _reader(self) -> None:
        size = self.width * self.height * 4
        while not self.stopped:
            raw = self.proc.stdout.read(size)
            if not raw or len(raw) < size:
                break
            self.latest = raw

    def _encoder(self) -> None:
        t0, n = time.monotonic(), 0
        while not self.stopped:
            if self.latest is None:
                time.sleep(0.05)
                continue
            au, _key = self.enc.encode_bgra(self.latest)
            n += 1
            try:
                self.frames.put(au, timeout=1)
            except queue.Full:
                pass
            delay = t0 + n / self.fps - time.monotonic()
            if delay > 0:
                time.sleep(delay)

    def next_frame(self, timeout: float) -> bytes | None:
        try:
            return self.frames.get(timeout=timeout)
        except queue.Empty:
            return None

    def stop(self) -> None:
        self.stopped = True
        if self.proc.poll() is None:
            self.proc.kill()


def split_annexb(buf: bytearray) -> tuple[list[bytes], bytearray]:
    """Return complete NAL units (without start codes); keep the trailing partial NAL in the buffer."""
    starts = []
    i, n = 0, len(buf)
    while i + 3 <= n:
        if buf[i] == 0 and buf[i + 1] == 0:
            if buf[i + 2] == 1:
                starts.append((i, 3)); i += 3; continue
            if i + 4 <= n and buf[i + 2] == 0 and buf[i + 3] == 1:
                starts.append((i, 4)); i += 4; continue
        i += 1
    if len(starts) < 2:
        return [], buf
    nals = []
    for (s, sl), (e, _) in zip(starts, starts[1:]):
        nal = bytes(buf[s + sl:e])
        if nal:
            nals.append(nal)
    last = starts[-1][0]
    return nals, bytearray(buf[last:])


# ---------------------------------------------------------------- the phone side
class PhoneSession:
    def __init__(self, args: argparse.Namespace, log: Log):
        self.args, self.log = args, log
        self.keys = RsaKeys()
        self.phone_uuid = str(uuid.uuid4())
        self.client_info: dict | None = None
        self.channel = ""
        self.car_data: socket.socket | None = None
        self.send_locks: dict[int, threading.Lock] = {}
        self.capture = None            # (w, h)
        self.source: FfmpegSource | PcmSource | None = None
        self.frames_sent = 0
        self.first_frame_at: float | None = None
        self.stop = threading.Event()
        self.steps = {k: False for k in ("probe", "connect_back", "client_info", "check_sn",
                                         "media_opened", "config_capture", "data_start", "frames")}
        self.extra_cmds: list[str] = []
        self.listeners: list[socket.socket] = []

    # -- helpers
    def _send(self, sock: socket.socket, data: bytes) -> None:
        lock = self.send_locks.setdefault(id(sock), threading.Lock())
        with lock:
            sock.sendall(data)

    def _pxc(self, sock: socket.socket, cmd: int, payload: bytes = b"") -> None:
        self._send(sock, pxc_encode(cmd, payload))

    def _json(self, obj: dict) -> bytes:
        return json.dumps(obj, separators=(",", ":")).encode()

    @property
    def is_zontes(self) -> bool:
        return self.channel in ZONTES_CHANNELS

    # -- listeners
    def start_listeners(self) -> None:
        for port, role in ((PORT_PXC, "pxc"), (PORT_MEDIA_CTRL, "media"), (PORT_DATA, "media")):
            s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            try:
                s.bind((self.args.bind, port))
            except OSError as e:
                sys.exit(f"เปิดพอร์ต {port} ไม่ได้ ({e}) — มีโปรแกรมอื่นใช้อยู่หรือเปล่า?")
            s.listen(4)
            s.settimeout(0.5)
            self.listeners.append(s)
            threading.Thread(target=self._accept_loop, args=(s, port, role), daemon=True).start()
        self.log(f"[NET] listening on {self.args.bind}:10920-10922")

    def _accept_loop(self, srv: socket.socket, port: int, role: str) -> None:
        while not self.stop.is_set():
            try:
                conn, addr = srv.accept()
            except socket.timeout:
                continue
            except OSError:
                return
            conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            self.steps["connect_back"] = True
            self.log(f"[:{port}] <<< dash connected from {addr[0]}:{addr[1]}")
            target = self._pxc_loop if role == "pxc" else self._media_loop
            threading.Thread(target=target, args=(conn, port), daemon=True).start()

    # -- probe
    def probe(self, hosts: list[str]) -> str | None:
        body = self._json({"phoneType": "Android", "packageName": SPOOFED_PACKAGE})
        for attempt in range(1, self.args.probe_rounds + 1):
            for host in hosts:
                self.log(f"[PROBE] #{attempt} -> {host}:{self.args.probe_port}")
                try:
                    with socket.create_connection((host, self.args.probe_port), timeout=3) as s:
                        s.settimeout(4)
                        s.sendall(pxc_encode(CMD_PROBE, body))
                        r = pxc_read(s)
                except (OSError, ValueError) as e:
                    self.log(f"[PROBE] {host}: {e}")
                    continue
                if r and r[0] == CMD_PROBE_ACK and b"true" in r[1]:
                    self.log(f"[PROBE] accepted by {host}: {r[1].decode(errors='replace')}")
                    self.steps["probe"] = True
                    return host
                self.log(f"[PROBE] {host} answered {r and hex(r[0])} {r and r[1][:80]}")
            time.sleep(1)
        return None

    # -- control plane
    def _heartbeat(self, sock: socket.socket) -> None:
        while not self.stop.is_set():
            time.sleep(2)
            try:
                self._pxc(sock, CMD_HEARTBEAT)
            except OSError:
                return

    def _appstatus(self, sock: socket.socket) -> None:
        waited = 0.0
        while self.client_info is None and waited < 3:
            time.sleep(0.1); waited += 0.1
        if not self.is_zontes:
            self.log(f"[APPSTATUS] skip (channel={self.channel or '-'})")
            return
        body = self._json({"displayRotation": 0, "width": 1170, "height": 2532,
                           "enableAccessibility": False, "enableAOAHid": True, "mode": 2})
        time.sleep(0.13)
        n = 0
        while not self.stop.is_set():
            try:
                self._pxc(sock, CMD_APPSTATUS_FG, body)
            except OSError:
                return
            n += 1
            if n <= 2:
                self.log(f"[APPSTATUS] -> 0x20020 FOREGROUND #{n}")
            time.sleep(1)

    def _client_info_reply(self) -> bytes:
        huid = (self.client_info or {}).get("HUID") or (self.client_info or {}).get("huid") or ""
        return self._json({
            "pxcVersion": "1.0.2", "phoneUUID": self.phone_uuid,
            "phoneBrand": "Apple", "phoneModel": "iPhone", "phoneOsVersion": "35", "phoneOs": "Android",
            "package": SPOOFED_PACKAGE, "versionCode": 126, "token": 0,
            "pubkey": self.keys.pub_b64,
            "encryptedHUID": self.keys.sign_raw(huid.encode()) if huid else "",
            "bluetoothName": "MotoLink", "supportH264IFrame": True, "supportFunction": 0,
            "supportSyncCorrectTime": False, "appVersionFingerPrint": "motolink-test",
        })

    @staticmethod
    def _time_sync_ack(req: bytes) -> bytes:
        text = req[16:].decode(errors="replace")
        if len(req) >= 45 and len(text) >= 19 and text[:1].isdigit() and not text.startswith("1970"):
            return req                       # echo: ไม่ไปยุ่งนาฬิกาที่ถูกอยู่แล้ว
        stamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S.%f")[:23] + "000000"
        return bytes(16) + stamp.encode()

    @staticmethod
    def _query_time_body() -> bytes:
        now_ms = int(time.time() * 1000)
        offset_ms = int(datetime.now().astimezone().utcoffset().total_seconds() * 1000)
        dt = datetime.now()
        date_time = dt.strftime("%d.%m.%Y %H:%M:%S") + f":{dt.microsecond // 1000:03d}"
        tz = time.tzname[0] if time.tzname else "Asia/Bangkok"
        return json.dumps({"time": now_ms, "currentTime": now_ms + offset_ms,
                           "currentTimeZone": tz, "dateTime": date_time},
                          separators=(",", ":")).encode()

    def _pxc_loop(self, sock: socket.socket, port: int) -> None:
        name = f":{port}"
        try:
            while not self.stop.is_set():
                fr = pxc_read(sock)
                if fr is None:
                    break
                cmd, body = fr
                if cmd == CMD_CAR_CTRL:
                    name = f":{port}/CAR_CTRL"
                    self.log(f"[{name}] dash selected CAR_CTRL")
                    self._pxc(sock, cmd + 1)
                    threading.Thread(target=self._heartbeat, args=(sock,), daemon=True).start()
                elif cmd == CMD_CAR_DATA:
                    name = f":{port}/CAR_DATA"
                    self.car_data = sock
                    self.log(f"[{name}] dash selected CAR_DATA")
                    self._pxc(sock, cmd + 1)
                    threading.Thread(target=self._heartbeat, args=(sock,), daemon=True).start()
                    threading.Thread(target=self._appstatus, args=(sock,), daemon=True).start()
                elif cmd == CMD_CLIENT_INFO:
                    try:
                        self.client_info = json.loads(body.decode("utf-8", "replace"))
                    except json.JSONDecodeError:
                        self.client_info = {"raw": body.decode("utf-8", "replace")}
                    self.channel = str(self.client_info.get("channel", "")).strip()
                    self.steps["client_info"] = True
                    ci = self.client_info
                    self.log(f"[{name}] CLIENT_INFO HUName={ci.get('HUName')} channel={self.channel} "
                             f"sdk={ci.get('sdkVersion')} touch={ci.get('supportScreenTouch')}")
                    self._save_client_info()
                    self._pxc(sock, CMD_CLIENT_INFO_RLY, self._client_info_reply())
                elif cmd == CMD_QUERY_SPEED:
                    self._pxc(sock, CMD_QUERY_SPEED_RLY)
                elif cmd == CMD_CHECK_SN:
                    sn = ""
                    try:
                        sn = json.loads(body).get("sn", "")
                    except (json.JSONDecodeError, AttributeError):
                        pass
                    self.steps["check_sn"] = True
                    self.log(f"[{name}] CHECK_SN -> ok")
                    self._pxc(sock, CMD_CHECK_SN_ACK)
                    result = self._json({"isOk": True, "errCode": 0, "errMsg": "", "id": sn,
                                         "client_set": "easy_conn"})
                    target = self.car_data if (self.is_zontes and self.car_data) else sock
                    self._pxc(target, CMD_CHECK_SN_RESULT, result)
                elif cmd == CMD_HEARTBEAT:
                    self._pxc(sock, CMD_HEARTBEAT_ACK)
                elif cmd == CMD_HU_TIME_SYNC:
                    self._pxc(sock, CMD_HU_TIME_SYNC_ACK, self._time_sync_ack(body))
                elif cmd == CMD_HU_QUERY_TIME:
                    reply = self._query_time_body() if self.is_zontes else b""
                    self.log(f"[{name}] QUERY_TIME -> 0x10451 {'zontes json' if reply else 'empty'}")
                    self._pxc(sock, CMD_HU_QUERY_TIME_ACK, reply)
                elif cmd & 1:
                    pass                      # การ ack ของจอเอง (0x10001+...) ไม่ต้องตอบ
                else:
                    tag = f"0x{cmd:x}"
                    if tag not in self.extra_cmds:
                        self.extra_cmds.append(tag)
                    text = body[:120].decode("utf-8", "replace")
                    self.log(f"[{name}] cmd={tag} len={len(body)} {text} -> ack 0x{cmd + 1:x}")
                    self._pxc(sock, cmd + 1)
        except (OSError, ValueError) as e:
            self.log(f"[{name}] error: {e}")
        finally:
            self.log(f"[{name}] closed")
            sock.close()

    def _save_client_info(self) -> None:
        if not self.args.out_dir:
            return
        path = os.path.join(self.args.out_dir, "dash_client_info.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(self.client_info, f, ensure_ascii=False, indent=2)

    # -- media plane
    def _media_loop(self, sock: socket.socket, port: int) -> None:
        name = f":{port}"
        self.steps["media_opened"] = True
        waiting = False
        try:
            while not self.stop.is_set():
                r = req_read(sock)
                if r is None:
                    break
                cmd_type, _token, body = r
                if cmd_type == REQ_CONFIG_CAPTURE:
                    w, h = struct.unpack_from("<HH", body, 0) if len(body) >= 4 else (800, 384)
                    fps = struct.unpack_from("<i", body, 4)[0] if len(body) >= 8 else 0
                    enc = struct.unpack_from("<i", body, 8)[0] if len(body) >= 12 else 2
                    ext = body[29] if len(body) >= 30 else 0
                    cw, ch = w & ~15, h & ~15
                    self.capture = (cw, ch)
                    self.steps["config_capture"] = True
                    self.log(f"[{name}] CONFIG_CAPTURE dash wants {w}x{h} fps={fps} enc={enc} -> {cw}x{ch}")
                    self._send(sock, req_encode(RLY_CONFIG_CAPTURE,
                                                struct.pack("<ihhB", enc or 2, cw, ch, ext)))
                elif cmd_type == REQ_GET_VERSION:
                    self._send(sock, req_encode(RLY_GET_VERSION, struct.pack("<ii", 3, 1)))
                elif cmd_type == REQ_HEARTBEAT:
                    self._send(sock, req_encode(RLY_HEARTBEAT))
                elif cmd_type == REQ_CONFIG_EXT:
                    self._send(sock, req_encode(RLY_CONFIG_EXT, b'{"state":0}'))
                elif cmd_type == REQ_DATA_START:
                    self.steps["data_start"] = True
                    self._start_video()
                    self._send(sock, req_encode(RLY_DATA_START))
                elif cmd_type == REQ_DATA_NEXT:
                    if not waiting:
                        name = f":{port}/DATA"
                    waiting = True
                    self._serve_one_frame(sock, name)
                elif cmd_type == REQ_TOUCH:
                    if len(body) >= 12:
                        self.log(f"[{name}] touch {body[:12].hex()}")
                else:
                    self.log(f"[{name}] media cmdType={cmd_type} len={len(body)}")
        except (OSError, ValueError) as e:
            self.log(f"[{name}] error: {e}")
        finally:
            self.log(f"[{name}] closed")
            sock.close()

    def _start_video(self) -> None:
        if self.source is not None:
            return
        w, h = self.capture or (800, 384)
        try:
            if self.args.encoder == "pcm":
                self.source = PcmSource(w, h, self.args.fps, self.log)
            else:
                self.source = FfmpegSource(w, h, self.args.fps, self.args.bitrate, self.log)
        except RuntimeError as e:
            self.log(f"[VIDEO] {e}")

    def _serve_one_frame(self, sock: socket.socket, name: str) -> None:
        if self.source is None:
            self._start_video()
        if self.source is None:
            return
        au = self.source.next_frame(timeout=5)
        if au is None:
            self.log(f"[{name}] no frame from ffmpeg within 5s")
            return
        self._send(sock, struct.pack("<i", len(au)) + au)
        self.frames_sent += 1
        if self.frames_sent == 1:
            self.first_frame_at = time.monotonic()
            self.steps["frames"] = True
        if self.frames_sent in (1, 2, 3) or self.frames_sent % (self.args.fps * 10) == 0:
            kind = "IDR" if au[4] & 0x1F == 7 else "P"
            self.log(f"[{name}] frame #{self.frames_sent} {kind} {len(au)} bytes")

    def shutdown(self) -> None:
        self.stop.set()
        for s in self.listeners:
            try:
                s.close()
            except OSError:
                pass
        if self.source:
            self.source.stop()


# ---------------------------------------------------------------- main
def local_ipv4s() -> list[str]:
    ips = set()
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ips.add(info[4][0])
    except socket.gaierror:
        pass
    for probe in DEFAULT_GATEWAYS:
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
                s.connect((probe, 9))
                ips.add(s.getsockname()[0])
        except OSError:
            pass
    return sorted(ip for ip in ips if not ip.startswith("127."))


def candidate_hosts(explicit: str | None) -> list[str]:
    out: list[str] = []
    if explicit:
        out.append(explicit)
    for ip in local_ipv4s():
        if ip.startswith(("192.168.", "10.", "172.")):
            gw = ".".join(ip.split(".")[:3] + ["1"])
            if gw not in out:
                out.append(gw)
    for gw in DEFAULT_GATEWAYS:
        if gw not in out:
            out.append(gw)
    return out


def summary(sess: PhoneSession, log: Log) -> bool:
    labels = [
        ("probe", "จอตอบ probe :10930"),
        ("connect_back", "จอต่อกลับมาที่เครื่องเรา"),
        ("client_info", "ได้ CLIENT_INFO ของจอ"),
        ("check_sn", "ผ่าน CHECK_SN"),
        ("media_opened", "จอเปิดช่องภาพ 10921/10920"),
        ("config_capture", "จอขอขนาดภาพ"),
        ("data_start", "จอสั่งเริ่มสตรีม"),
        ("frames", "จอดึงเฟรมภาพได้"),
    ]
    log("=" * 60)
    log("สรุปผล")
    for key, text in labels:
        log(f"  {'✅' if sess.steps[key] else '❌'} {text}")
    if sess.capture:
        log(f"  ขนาดภาพที่จอขอ: {sess.capture[0]}x{sess.capture[1]}")
    if sess.frames_sent and sess.first_frame_at:
        dur = max(time.monotonic() - sess.first_frame_at, 0.001)
        log(f"  ส่งไป {sess.frames_sent} เฟรม (~{sess.frames_sent / dur:.1f} fps)")
    if sess.extra_cmds:
        log(f"  คำสั่งพิเศษที่จอส่งมา (ack แล้ว): {', '.join(sess.extra_cmds)}")
    ok = all(sess.steps.values())
    log("ผลรวม: " + ("ผ่าน — จอรับภาพจากเครื่องเราได้ 🎉" if ok else "ยังไม่ผ่าน — ดูขั้นแรกที่ ❌ แล้วส่ง log มาดู"))
    log("=" * 60)
    return ok


def main() -> int:
    # คอนโซล Windows ภาษาไทย (cp874) พิมพ์ ✅/🎉 ไม่ได้: แทนด้วย ? แทนที่จะ crash
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(errors="replace")
    ap = argparse.ArgumentParser(description="ทดสอบการเชื่อม + ดึงภาพ กับจอ EasyConn/Carbit")
    ap.add_argument("--host", help="IP ของจอ (ปกติเดาให้เองจาก gateway)")
    ap.add_argument("--bind", default="0.0.0.0", help="IP ที่จะเปิด server (default ทุก interface)")
    ap.add_argument("--probe-port", type=int, default=PORT_PROBE)
    ap.add_argument("--probe-rounds", type=int, default=5)
    ap.add_argument("--seconds", type=int, default=45, help="ส่งภาพนานกี่วินาทีหลังเฟรมแรก")
    ap.add_argument("--fps", type=int, default=15)
    ap.add_argument("--bitrate", type=int, default=1500, help="kbps")
    ap.add_argument("--encoder", choices=["x264", "pcm"], default="x264",
                    help="x264 = แบบ hardware encoder ตอนเปิดจอ, pcm = แบบที่ iOS ใช้ตอนดับจอ")
    ap.add_argument("--wait", type=int, default=30, help="รอจอต่อกลับนานกี่วินาที")
    ap.add_argument("--out-dir", default=os.path.dirname(os.path.abspath(__file__)))
    args = ap.parse_args()

    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    log = Log(os.path.join(args.out_dir, f"dash_test_{stamp}.log") if args.out_dir else None)
    log(f"MotoLink dash test · python {sys.version.split()[0]} · local IPs {local_ipv4s()}")

    sess = PhoneSession(args, log)
    sess.start_listeners()
    hosts = candidate_hosts(args.host)
    try:
        host = sess.probe(hosts)
        if not host:
            log("❌ ไม่มีจอตอบ probe — ต่อ Wi-Fi ของรถอยู่ไหม? จอต้องอยู่หน้า QR / Screen Navigation")
            summary(sess, log)
            return 2
        deadline = time.monotonic() + args.wait
        while time.monotonic() < deadline and not sess.steps["frames"]:
            time.sleep(0.2)
        if sess.steps["frames"]:
            log(f"[TEST] จอกำลังดึงภาพ — ดูที่จอรถ, จะส่งต่ออีก {args.seconds}s (Ctrl+C เพื่อหยุด)")
            end = time.monotonic() + args.seconds
            while time.monotonic() < end:
                time.sleep(0.5)
        else:
            log(f"[TEST] ครบ {args.wait}s แล้วจอยังไม่ดึงภาพ")
    except KeyboardInterrupt:
        log("[TEST] หยุดโดยผู้ใช้")
    finally:
        ok = summary(sess, log)
        sess.shutdown()
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
