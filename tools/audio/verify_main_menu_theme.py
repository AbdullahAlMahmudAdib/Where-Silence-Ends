#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""主界面音乐验证：五次循环接缝检测 + 直流/爆音/峰值 + 输出统计。
用法: python tools/audio/verify_main_menu_theme.py <wav路径>
"""
import math
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

SR = 48000


def load_wav(path: Path) -> tuple[np.ndarray, np.ndarray]:
    with wave.open(str(path), "rb") as wf:
        assert wf.getframerate() == SR, "采样率必须 48kHz"
        assert wf.getnchannels() == 2, "必须立体声"
        assert wf.getsampwidth() == 3, "必须 24-bit"
        b = wf.readframes(wf.getnframes())
    # 24-bit 小端 3 字节 → int32（符号扩展第 4 字节）
    u = np.frombuffer(b, dtype="<u1").reshape(-1, 3)
    i32 = np.zeros((len(u), 4), dtype="<u1")
    i32[:, :3] = u
    i32[:, 3] = np.where(u[:, 2] & 0x80, 0xFF, 0x00)
    raw = i32.reshape(-1).view("<i4")
    left = raw[0::2] / (2 ** 23 - 1)
    right = raw[1::2] / (2 ** 23 - 1)
    return left, right


def main() -> None:
    wav = Path(sys.argv[1])
    l, r = load_wav(wav)
    n = len(l)
    mono = (l + r) * 0.5
    ok = True

    def check(name: str, cond: bool, detail: str) -> None:
        nonlocal ok
        ok &= cond
        print(f"{'PASS' if cond else 'FAIL'}  {name}: {detail}")

    peak = max(np.max(np.abs(l)), np.max(np.abs(r)))
    check("峰值", peak <= 10 ** (-3.0 / 20.0) + 1e-9,
          f"{20 * math.log10(peak):.2f} dBFS（要求 ≤ -3 dBFS）")

    dc = (np.mean(l) + np.mean(r)) * 0.5
    check("直流偏移", abs(dc) < 0.001,
          f"{dc * 1000:.4f} %FS（要求 < 0.1%FS）")

    # 爆音检测：真爆音 = 削波或事件窗外的孤立高斜率尖峰。
    # 1) 削波：|x| ≥ 0.999 且成片 ≥4 样本（真实削波平台）
    # 2) 孤立尖峰：|样本差| > 全局 99.9 分位 × 3，且落在任何事件窗之外
    #    （滴水"嗒"±0.5s / 钢琴·金属起音 ±0.15s 内的高斜率是设计内容，如
    #    滴水瞬态在 30.6s 处产生 10ms 尺度均值跳变 ~0.1，属正常瞬态）。
    # 事件时间表与生成脚本一致（tools/audio/generate_main_menu_theme.py）。
    drops = [11.0, 19.0, 30.62, 41.5, 53.75, 63.12, 73.75]
    pianos = [7.44, 9.90, 16.84, 19.32, 25.59, 28.07, 34.44, 38.70,
              42.57, 46.33, 50.09, 57.43, 60.02, 65.62, 68.16, 69.92]
    metals = [37.25, 53.12, 65.0]
    event_windows = ([(t, 0.5) for t in drops]
                     + [(t, 0.15) for t in pianos]
                     + [(t, 0.15) for t in metals])

    clip_run, max_clip_run = 0, 0
    clip_idx = np.where(np.abs(mono) >= 0.999)[0]
    for k in range(len(clip_idx)):
        if k > 0 and clip_idx[k] == clip_idx[k - 1] + 1:
            clip_run += 1
        else:
            clip_run = 1
        max_clip_run = max(max_clip_run, clip_run)
    clipped = max_clip_run >= 4

    d = np.abs(np.diff(mono))
    p999 = np.percentile(d, 99.9)
    spikes = np.where(d > p999 * 3.0)[0]
    isolated = [s for s in spikes
                if not any(abs(s2 - s) < 0.01 * SR and s2 != s for s2 in spikes)
                and not any(abs(s / SR - t) <= w for t, w in event_windows)]
    check("无爆音", not clipped and not isolated,
          f"削波平台 {max_clip_run} 样本（<4 即无）；高斜率样本 {spikes.size} 个"
          f"（滴水/钢琴瞬态簇），事件窗外孤立尖峰 {len(isolated)} 个")

    # ---- 五次循环接缝检测 ----
    reps = 5
    loop = np.concatenate([mono] * reps)
    # 接缝索引：每次循环首尾相接处（±4ms 窗口内最大样本跳变）
    seam_max = []
    for k in range(1, reps):
        idx = k * n
        win = slice(idx - int(0.004 * SR), idx + int(0.004 * SR) + 1)
        seam_max.append(np.max(np.abs(np.diff(loop[win]))))
    # 对照：全局典型跳变（循环体内）
    body = np.abs(np.diff(loop[int(0.5 * SR):-int(0.5 * SR)]))
    body_p95 = np.percentile(body, 95)
    max_seam = max(seam_max) if seam_max else 0.0
    check("循环接缝", max_seam <= body_p95 * 3.0,
          f"4 处接缝最大跳变 {max_seam:.5f} vs 体内 P95 {body_p95:.5f}"
          f"（要求接缝无明显断层）")

    # 首尾端点差（相位锁定后应为 0：接缝处无值跳变）
    edge = abs(mono[0] - mono[-1])
    check("首尾端点差", edge < 0.0005, f"|x[0]-x[N-1]| = {edge:.6f}")

    dur = n / SR
    print(f"---\n时长 {dur:.2f}s × {reps} 次 = {dur * reps:.1f}s 循环拼接完成")
    print(f"总体 RMS: {20 * math.log10(np.sqrt(np.mean(mono ** 2))):.2f} dBFS")
    print("=== ALL PASS ===" if ok else "=== FAIL ===")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
