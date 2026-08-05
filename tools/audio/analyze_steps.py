#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""定位 WAV 中 10ms 窗口直流阶跃位置（判断是否为瞬态设计内容）。
用法: python tools/audio/analyze_steps.py <wav路径>"""
import sys
import wave
from pathlib import Path

import numpy as np


def main() -> None:
    path = Path(sys.argv[1])
    with wave.open(str(path), "rb") as wf:
        b = wf.readframes(wf.getnframes())
    u = np.frombuffer(b, dtype="<u1").reshape(-1, 3)
    i32 = np.zeros((len(u), 4), dtype="<u1")
    i32[:, :3] = u
    i32[:, 3] = np.where(u[:, 2] & 0x80, 0xFF, 0x00)
    raw = i32.reshape(-1).view("<i4")
    mono = (raw[0::2] + raw[1::2]) * 0.5 / (2 ** 23 - 1)

    win = int(0.01 * 48000)
    segs = [float(np.mean(mono[i:i + win])) for i in range(0, len(mono) - win, win)]
    jumps = [(i, abs(segs[i + 1] - segs[i])) for i in range(len(segs) - 1)]
    jumps.sort(key=lambda x: -x[1])

    drops = [11.0, 19.0, 30.6, 41.5, 53.75, 63.12, 73.75]
    pianos = [7.44, 9.90, 16.84, 19.32, 25.59, 28.07, 34.44, 38.70,
              42.57, 46.33, 50.09, 57.43, 60.02, 65.62, 68.16, 69.92]
    for i, v in jumps[:6]:
        t = i * win / 48000
        nd = min(drops, key=lambda x: abs(x - t))
        np_ = min(pianos, key=lambda x: abs(x - t))
        print(f"跳变 {v:.5f} @ {t:7.2f}s  最近滴水 {nd:6.2f}s 最近钢琴 {np_:6.2f}s")


if __name__ == "__main__":
    main()
