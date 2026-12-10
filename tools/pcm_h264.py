"""
Tiny H.264 Baseline encoder for mostly-static pictures (the "screen off" path of MotoLink).

- IDR: every macroblock is I_PCM (raw YUV, lossless).
- P:   macroblocks that changed since the last frame are I_PCM, the rest are P_Skip (copied).
       An unchanged frame is ~10 bytes.

No DCT, no motion search, no dependencies: cheap enough to run on the CPU while iOS keeps the hardware
encoder away from a locked/background app. Bit-exact twin of ios/.../SoftwareH264Encoder.swift.
"""
from __future__ import annotations


class BitWriter:
    def __init__(self) -> None:
        self.out = bytearray()
        self.cur = 0
        self.n = 0

    def u(self, bits: int, value: int) -> None:
        for i in range(bits - 1, -1, -1):
            self.cur = (self.cur << 1) | ((value >> i) & 1)
            self.n += 1
            if self.n == 8:
                self.out.append(self.cur)
                self.cur = 0
                self.n = 0

    def ue(self, value: int) -> None:
        v = value + 1
        length = v.bit_length()
        self.u(length - 1, 0)
        self.u(length, v)

    def se(self, value: int) -> None:
        self.ue(2 * value - 1 if value > 0 else -2 * value)

    def align_zero(self) -> None:
        while self.n:
            self.u(1, 0)

    def raw(self, data: bytes) -> None:  # caller must be byte aligned
        assert self.n == 0
        self.out += data

    def trailing(self) -> bytes:
        self.u(1, 1)
        self.align_zero()
        return bytes(self.out)


def nal(nal_ref_idc: int, nal_type: int, rbsp: bytes) -> bytes:
    """Start code + header + emulation-prevented payload."""
    out = bytearray(b"\x00\x00\x00\x01")
    out.append((nal_ref_idc << 5) | nal_type)
    zeros = 0
    for b in rbsp:
        if zeros >= 2 and b <= 3:
            out.append(3)
            zeros = 0
        out.append(b)
        zeros = zeros + 1 if b == 0 else 0
    return bytes(out)


class PcmSkipEncoder:
    LOG2_MAX_FRAME_NUM = 4  # frame_num is 4 bits

    def __init__(self, width: int, height: int):
        assert width % 16 == 0 and height % 16 == 0, "size must be a multiple of 16"
        self.w, self.h = width, height
        self.mbw, self.mbh = width // 16, height // 16
        self.prev: bytes | None = None
        self.frame_num = 0
        self.idr_id = 0
        self.force_key = True

    # -- parameter sets
    def sps(self) -> bytes:
        b = BitWriter()
        b.u(8, 66)            # profile_idc Baseline
        b.u(8, 0b11000000)    # constraint_set0/1 = constrained baseline
        b.u(8, 31)            # level 3.1
        b.ue(0)               # sps id
        b.ue(self.LOG2_MAX_FRAME_NUM - 4)
        b.ue(2)               # pic_order_cnt_type 2 (no B frames)
        b.ue(1)               # max_num_ref_frames
        b.u(1, 0)             # gaps_in_frame_num_allowed
        b.ue(self.mbw - 1)
        b.ue(self.mbh - 1)
        b.u(1, 1)             # frame_mbs_only
        b.u(1, 1)             # direct_8x8_inference
        b.u(1, 0)             # frame_cropping
        b.u(1, 0)             # vui
        return nal(3, 7, b.trailing())

    def pps(self) -> bytes:
        b = BitWriter()
        b.ue(0); b.ue(0)      # pps id, sps id
        b.u(1, 0)             # CAVLC
        b.u(1, 0)             # bottom_field_pic_order_in_frame_present
        b.ue(0)               # num_slice_groups_minus1
        b.ue(0); b.ue(0)      # num_ref_idx_l0/l1_default_active_minus1
        b.u(1, 0); b.u(2, 0)  # weighted pred / bipred
        b.se(0); b.se(0); b.se(0)  # pic_init_qp/qs, chroma_qp_index_offset
        b.u(1, 1)             # deblocking_filter_control_present
        b.u(1, 0)             # constrained_intra_pred
        b.u(1, 0)             # redundant_pic_cnt_present
        return nal(3, 8, b.trailing())

    # -- macroblock helpers
    def _mb_yuv(self, bgra: bytes, mx: int, my: int) -> bytes:
        """One macroblock as I_PCM samples: 256 Y, 64 Cb, 64 Cr (BT.601 video range, 2x2 averaged chroma)."""
        stride = self.w * 4
        y = bytearray(256)
        cb = bytearray(64)
        cr = bytearray(64)
        for cj in range(8):
            for ci in range(8):
                su = sv = 0
                for dj in (0, 1):
                    row = my * 16 + cj * 2 + dj
                    for di in (0, 1):
                        col = mx * 16 + ci * 2 + di
                        o = row * stride + col * 4
                        bb, gg, rr = bgra[o], bgra[o + 1], bgra[o + 2]
                        y[(cj * 2 + dj) * 16 + ci * 2 + di] = ((66 * rr + 129 * gg + 25 * bb + 128) >> 8) + 16
                        su += ((-38 * rr - 74 * gg + 112 * bb + 128) >> 8) + 128
                        sv += ((112 * rr - 94 * gg - 18 * bb + 128) >> 8) + 128
                cb[cj * 8 + ci] = (su + 2) >> 2
                cr[cj * 8 + ci] = (sv + 2) >> 2
        return bytes(y + cb + cr)

    def _changed(self, cur: bytes, mx: int, my: int) -> bool:
        if self.prev is None:
            return True
        stride = self.w * 4
        for r in range(16):
            o = (my * 16 + r) * stride + mx * 64
            if cur[o:o + 64] != self.prev[o:o + 64]:
                return True
        return False

    # -- encode
    def encode_bgra(self, bgra: bytes) -> tuple[bytes, bool]:
        """bgra: width*height*4 bytes. Returns (Annex-B access unit, is_keyframe)."""
        key = self.force_key or self.prev is None
        b = BitWriter()
        b.ue(0)                                   # first_mb_in_slice
        b.ue(7 if key else 5)                     # slice_type I / P (all slices same type)
        b.ue(0)                                   # pps id
        b.u(self.LOG2_MAX_FRAME_NUM, 0 if key else self.frame_num)
        if key:
            b.ue(self.idr_id)
            b.u(1, 0); b.u(1, 0)                  # no_output_of_prior_pics, long_term_reference
        else:
            b.u(1, 0)                             # num_ref_idx_active_override
            b.u(1, 0)                             # ref_pic_list_modification_flag_l0
            b.u(1, 0)                             # adaptive_ref_pic_marking_mode
        b.se(0)                                   # slice_qp_delta
        b.ue(1)                                   # disable_deblocking_filter_idc = 1 (off)

        skip = 0
        for my in range(self.mbh):
            for mx in range(self.mbw):
                if not key and not self._changed(bgra, mx, my):
                    skip += 1
                    continue
                if not key:
                    b.ue(skip)                    # mb_skip_run
                    skip = 0
                    b.ue(30)                      # mb_type I_PCM in a P slice (5 + 25)
                else:
                    b.ue(25)                      # mb_type I_PCM in an I slice
                b.align_zero()                    # pcm_alignment_zero_bit
                b.raw(self._mb_yuv(bgra, mx, my))
        if not key and skip:
            b.ue(skip)
        slice_nal = nal(3 if key else 2, 5 if key else 1, b.trailing())

        self.prev = bytes(bgra)
        if key:
            self.force_key = False
            self.idr_id = (self.idr_id + 1) % 2
            self.frame_num = 1
            return self.sps() + self.pps() + slice_nal, True
        self.frame_num = (self.frame_num + 1) % (1 << self.LOG2_MAX_FRAME_NUM)
        return slice_nal, False
