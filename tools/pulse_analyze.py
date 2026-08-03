# -*- coding: utf-8 -*-
"""分析 WAV 包络：脉冲检测（直升机声）= 包络存在陡峭台阶（块突变）。
平滑正弦涌动（修复后）台阶度低；block 相位突变（修复前）台阶度高。
用法: python pulse_analyze.py <file.wav>"""
import sys
import wave
import struct
import math

def analyze(path):
    w = wave.open(path, 'rb')
    sr = w.getframerate()
    n = w.getnframes()
    data = w.readframes(n)
    w.close()
    samples = struct.unpack('<%dh' % n, data)
    # 10ms RMS 包络（100Hz 帧率，可分辨 8Hz 平滑正弦与突变脉冲）
    win = max(1, int(sr * 0.01))
    env = []
    for i in range(0, n - win, win):
        s = 0.0
        for j in range(i, i + win):
            v = samples[j] / 32768.0
            s += v * v
        env.append(math.sqrt(s / win))
    mean = sum(env) / len(env) if env else 1.0
    # 突变率 = 陡峭帧间差分（>0.5×均值）的帧占比。
    # block 相位突变（修复前）→ 每 0.22/0.35s 一次突变 → 2~4.5%；
    # 平滑正弦（修复后）→ 仅循环接缝 1 帧 → ≈0.03%。
    mut = 0.0
    for i in range(1, len(env)):
        d = abs(env[i] - env[i - 1])
        if d > 0.5 * max(mean, 1e-6):
            mut += 1.0
    mut_rate = mut / max(len(env) - 1, 1) * 100.0
    # 主周期（自相关，滞后 5~100 帧 = 0.05s~1s）
    best_lag, best_val = 0, 0.0
    m = len(env)
    for lag in range(5, min(100, m // 2)):
        num = sum(env[i] * env[i + lag] for i in range(m - lag))
        den = math.sqrt(sum(v * v for v in env[:m - lag]) * sum(v * v for v in env[lag:]))
        if den > 0:
            r = num / den
            if r > best_val:
                best_val = r
                best_lag = lag
    freq = 1.0 / (best_lag * 0.01) if best_lag else 0.0
    verdict = "PULSE(突变率>1%)" if mut_rate > 1.0 else "SMOOTH(平滑涌动)"
    print("%s: 突变率=%.2f%% 主周期=%.2fs(%.1fHz) 相关=%.3f -> %s" % (
        path, mut_rate, best_lag * 0.01, freq, best_val, verdict))

for p in sys.argv[1:]:
    analyze(p)
