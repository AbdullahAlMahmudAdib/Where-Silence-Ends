#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
《乡间小巷》主界面背景音乐生成脚本（完全原创、程序化合成，无任何外部采样）。

设计概念（v001）：
  "父亲站在一条熟悉但已经陌生的小巷入口。"
  - 调式：D 羽调式五声（D F G A C），阴郁、安静、有中国地域感但不堆砌刻板民乐音色；
  - 节奏：48 BPM 作内部网格但完全弱化拍点——没有任何打击乐、没有小节感，
    听感是"慢呼吸"而非"歌曲"；
  - 层次：
      1. 暗色持续 pad（D2-A2-D3 纯五/八度，微失谐对产生缓慢合唱拍频 + 周期精确 LFO 呼吸）
      2. 稀疏旧琴键单音（非谐性泛音 + 木击瞬态建模老钢琴；v002 旋律动机化：
         下行大二度"叹息"动机 D4-C4 / A3-G3 反复 + 一次 F4-E4 偏音半音叹息 + C5 高点；
         v003 第二段低八度再现（回忆远去），16 个音、力度 ppp~mp、人性化抖动）
      3. 檐下滴水（v002 新增"抓耳"标志声：短促"嗒" + 木桶/铁皮共鸣尾，v003 扩至 7 滴）
      4. 极远的金属/玻璃泛音（E5——D 羽的偏音，隐约的不安；3 次，第二次段更远）
      5. 极轻的空气噪声（粉红噪声 + 高通/低通，周期精确 LFO 调制，模拟雨前湿风）
  - 留白：最后钢琴 @ 70s（3s 渐隐推平）后 5 秒完全安静（仅 pad+空气）。
  - 二胡：用户表示"后续可以添加一些二胡"（2026-08-04 反馈）——程序化合成二胡易出
    廉价 MIDI 味，v003 未加入；后续若做，需滑音/揉弦建模，见项目记忆。

无缝循环实现（硬性要求）：
  - 所有正弦振荡器频率锁定为 k / DUR（k 为整数）→ 相位在 t=0 与 t=DUR 完全一致，
    波形值与导数连续，接缝处无任何瞬态；
  - 所有音符/金属事件全部落在循环内部，衰减到 < -60 dB 后才到达接缝；
  - 噪声层用 0.75s 等功率（sin^2）首尾交叉循环化——稳态噪声上不可闻；
  - 因此不需要在 Godot 端做交叉淡化，WAV 本身首尾无缝。

输出：
  - assets/audio/music/main_menu_theme_v001.wav（24-bit 48kHz 立体声母版）
  - 峰值 ≈ -7.0 dBFS（仍满足"峰值不超过约 -3 dBFS"）
  - 整体响度 ≈ -19 LUFS（ebur128 实测 -16.0 @ 峰值 -4 → 峰值每降 1 dB 响度约降 1 LU；
    落于 -22 ~ -18 LUFS 目标区间且更"藏在雨声后面"）
"""

import argparse
import math
import sys
import wave
from pathlib import Path

import numpy as np

SR = 48000
DUR = 75.0          # 秒：无缝循环周期（任务上限；v003 由 60s 加长——用户反馈"还没开始就结束"）
N = int(SR * DUR)   # 总样本数
BEAT = 1.25         # 48 BPM → 1.25 s/拍
RNG = np.random.default_rng(20260804)   # 固定种子：输出可复现（原创、无随机版权问题）

# ---------- 通用工具 ----------

def cycles(freq_hz: float) -> float:
    """相位锁定：频率 = m·SR/(N-1)（m 为整数）。
    这使得离散样本域中 x[0] 与 x[N-1] 精确相等（值与斜率都连续）——
    比 k/DUR 的"整数周期"更进一步：在真实采样网格上首尾无缝。"""
    return round(freq_hz * (N - 1) / SR) * SR / (N - 1)


def lfo_phase(cycles_per_loop: int) -> np.ndarray:
    """周期精确 LFO：在 N-1 样本上完成 cycles_per_loop 个整周期 → 首尾值一致。"""
    n = np.arange(N, dtype=np.float64)
    return np.sin(2.0 * np.pi * cycles_per_loop * n / (N - 1))


def sine_track(freq_hz: float, t0: float, dur: float,
               phase0: float = 0.0) -> np.ndarray:
    """t0 起、dur 长的单正弦（周期精确），相位从 phase0 开始（默认 0 → 首样本为 0，无瞬态）。"""
    n = max(int(math.ceil((t0 + dur) * SR)) - int(t0 * SR), 1)
    t = (np.arange(n, dtype=np.float64) + int(t0 * SR)) / SR
    return np.sin(2.0 * np.pi * freq_hz * t + phase0)


def pad_to(buf: np.ndarray, t0: float) -> np.ndarray:
    """把从 0 开始的缓冲补零到绝对时间 t0（事件放进整轨坐标）。
    事件均在循环内部 → lead + len(buf) <= N，不跨接缝。"""
    lead = int(t0 * SR)
    if lead <= 0:
        return buf if lead == 0 else buf[-lead:]
    out = np.zeros(lead + len(buf), dtype=np.float64)
    out[lead:lead + len(buf)] = buf
    return out


# ---------- 层 1：暗色持续 pad（立体声，微合唱宽度） ----------

def synth_pad() -> tuple[np.ndarray, np.ndarray]:
    """D2 - A2 - D3 纯五/八度堆叠；每音 ±3 音分失谐对（L/R 反向 → 微宽）。
    振幅 = 基幅 × (0.8 + 0.2·sin(2π·3t/T)) × (0.9 + 0.1·sin(2π·5t/T))
    两个 LFO 均为整数周期（3 与 5 周期/60s），首尾振幅一致。"""
    freqs = [cycles(73.4167), cycles(110.0), cycles(146.833)]   # D2, A2, D3
    base_amp = [0.22, 0.14, 0.10]

    t = np.arange(N, dtype=np.float64) / SR
    lfo_a = 0.75 + 0.25 * lfo_phase(3)   # 3 个整周期/循环（v002 呼吸感加深）
    lfo_b = 0.85 + 0.15 * lfo_phase(5)   # 5 个整周期/循环
    lfo = lfo_a * lfo_b

    def osc(freq_hz: float, amp: float, k_shift: int) -> np.ndarray:
        f = cycles(freq_hz + k_shift / DUR)   # Δk 个周期 = 约 3 音分失谐（同样相位锁定）
        w = np.sin(2.0 * np.pi * f * t)
        w += 0.35 * np.sin(2.0 * np.pi * f * 2.0 * t)   # 弱二次谐波（暖），相位 0 → 首样本 0
        return w * amp

    left = np.zeros(N, dtype=np.float64)
    right = np.zeros(N, dtype=np.float64)
    for f, a in zip(freqs, base_amp):
        left += osc(f, a, +5)   # +5 周期 ≈ +2.7 音分
        right += osc(f, a, -5)  # -5 周期 ≈ -2.7 音分
    # 中央 D2 更重（根基不动）
    left += osc(freqs[0], base_amp[0] * 0.6, 0)
    right += osc(freqs[0], base_amp[0] * 0.6, 0)
    return left * lfo, right * lfo


# ---------- 层 2：稀疏旧琴键单音（老钢琴建模） ----------

# D 羽五声 + 两个偏音金属泛音；音高统一锁定整数周期（与节拍/循环无关，纯音高精度）
NOTE_NAMES = {
    "D4": 293.66, "F4": 349.23, "A3": 220.00, "G4": 392.00,
    "C5": 523.25, "A4": 440.00, "D3": 146.83,
    "C4": 261.63, "E4": 329.63, "G3": 196.00,
    "C3": 130.81, "E3": 164.81,
}
METAL_E5 = 659.25   # E5：D 羽的偏音（变宫）——隐约不安

# 事件表 [拍, 音名, 力度]；节拍点全部避开接缝（最后事件衰减完距接缝 > 6 s）。
# v002 旋律动机化（用户反馈"不抓耳"）：
# - 下行大二度"叹息"动机：D4-C4、A3-G3（移低再现）、结尾 D4 原位收束——可记忆的识别元素；
# - 一次 F4-E4 半音"偏音叹息"（E 为 D 羽偏音 → 隐约不安）；
# - 弧线：低弱起 → C5 高点（回望）→ 回落收在 D；依然稀疏、不成哼唱旋律。
# v003 加长至 75s（用户反馈"太短"）：第二段"回忆远去"低八度再现
# （动机 A/B 低八度、偏音低八度、最后回望 D4），力度整体更弱、更远。
PIANO_EVENTS = [
    (6.0, "D4", 0.42),   # 起点：回忆的第一个音
    (8.0, "C4", 0.36),   # 动机 A：下行大二度叹息
    (13.5, "A3", 0.40),  # 动机 B 开头（移低）
    (15.5, "G3", 0.34),  # 动机 B 再现
    (20.5, "F4", 0.46),  # 羽音上行
    (22.5, "E4", 0.30),  # 偏音叹息：F→E 半音（不安，极轻）
    (27.5, "C5", 0.52),  # 高点：回望（全曲最响）
    (31.0, "A4", 0.42),  # 回落
    (34.0, "G4", 0.38),  # 下行
    (37.0, "F4", 0.42),  # 停在羽音
    (40.0, "D4", 0.46),  # 第一段收束回 D（动机 A 原位暗示）
    (46.0, "D3", 0.30),  # —— 第二段：回忆远去，低八度再现 ——
    (48.0, "C3", 0.26),  # 动机 A 低八度
    (52.5, "G3", 0.28),  # 动机 B 变体
    (54.5, "E3", 0.22),  # 偏音低八度（最弱）
    (56.0, "D4", 0.26),  # 最后回望（70s，尾部 3s 渐隐推平，接缝前静默）
]

# 檐下滴水（v002 新增"抓耳"标志声）：短促"嗒" + 木桶/铁皮共鸣尾，
# v003 扩为 7 滴（第二段 2 滴更低更弱），位置有呼吸感，音量低于钢琴但高于金属。
# [拍, 共鸣基频(Hz), 力度]
DROP_EVENTS = [
    (8.8, 220.0, 0.55),
    (15.2, 330.0, 0.38),
    (24.5, 278.0, 0.48),
    (33.2, 196.0, 0.55),
    (43.0, 262.0, 0.35),
    (50.5, 294.0, 0.30),   # 第二段：更弱更远
    (59.0, 208.0, 0.26),   # 73.75s：共鸣尾 <0.9s，远离接缝 ✓
]

# 非谐性泛音：[倍频, 相对幅度, 衰减常数 τ(s)]
PARTIALS = [
    (1.0, 1.00, 5.2),
    (2.0, 0.55, 4.2),
    (3.0, 0.30, 3.3),
    (4.02, 0.18, 2.6),   # 高泛音轻微非谐（钢琴弦特性）
    (5.05, 0.10, 2.0),
    (6.10, 0.05, 1.5),
]


def synth_piano_note(f0_hz: float, vel: float, t0: float) -> np.ndarray:
    """一个旧琴键音：非谐泛音指数衰减 + 2ms 木质敲击瞬态。
    泛音起音相位错开 → 无同步点击；整体声像居中。"""
    f0 = cycles(f0_hz)
    n = int((DUR - t0) * SR)
    t = np.arange(n, dtype=np.float64) / SR
    note = np.zeros(n, dtype=np.float64)
    for mult, amp, tau in PARTIALS:
        f = cycles(f0 * mult)
        ph = RNG.uniform(0.0, 2.0 * np.pi)
        note += amp * np.sin(2.0 * np.pi * f * t + ph) * np.exp(-t / tau)
    # 木质敲击瞬态：3 kHz 高通噪声，2 ms 指数消失
    click_n = min(n, int(0.02 * SR))
    click = RNG.standard_normal(click_n).astype(np.float64)
    click -= np.convolve(click, np.ones(64) / 64.0, mode="same")   # 高通
    click *= np.exp(-np.arange(click_n) / (0.002 * SR))
    note[:click_n] += click * 0.10 * vel
    # 攻击 2 ms 淡入 + 尾部推平（衰减余音必须在接缝前完全静音；
    # v003 推平窗口 3s——长衰减钢琴尾音 3s 音乐性渐隐，掩蔽下不可闻）
    att = min(n, int(0.002 * SR))
    note[:att] *= np.linspace(0.0, 1.0, att)
    tail = max(att, int((DUR - t0 - 3.0) * SR))
    if tail < n:
        ramp = np.linspace(1.0, 0.0, n - tail) ** 2
        note[tail:] *= ramp
    return note * vel * 0.85


# ---------- 层 3：极远金属/玻璃泛音（E5 偏音） ----------

METAL_EVENTS = [
    (29.8, 0.16),   # 避开 C5 高点（27.5），v002 略增存在感
    (42.5, 0.13),
    (52.0, 0.10),   # v003 第二段再现：更远更轻
]


# ---------- 层 2.5：檐下滴水（v002 新增"抓耳"标志声） ----------

def synth_drop_note(f0_hz: float, vel: float, t0: float) -> np.ndarray:
    """屋檐滴水：8ms 高频"嗒"（噪声瞬态，模拟水珠触面）+ 250ms 低频共鸣尾
    （木桶/铁皮意象：基频 + 2.8 倍弱泛音，指数衰减）。
    位置呼吸感由事件表控制；音量低于钢琴、高于金属。"""
    f0 = cycles(f0_hz)
    n = int((DUR - t0) * SR)
    t = np.arange(n, dtype=np.float64) / SR
    out = np.zeros(n, dtype=np.float64)
    # "嗒"：2~8kHz 噪声瞬态，8ms 指数消失
    click_n = min(n, int(0.008 * SR))
    click = RNG.standard_normal(click_n).astype(np.float64)
    click -= np.convolve(click, np.ones(16) / 16.0, mode="same")   # 高通
    click *= np.exp(-np.arange(click_n) / (0.002 * SR))
    out[:click_n] += click * 0.35 * vel
    # 共鸣尾：基频 + 2.8 倍弱泛音，300ms 指数衰减，起音 2ms
    body = (np.sin(2.0 * np.pi * f0 * t)
            + 0.22 * np.sin(2.0 * np.pi * cycles(f0 * 2.8) * t))
    env = np.minimum(t / 0.002, 1.0) * np.exp(-t / 0.12)
    out += body * env * 0.55 * vel
    tail = int((DUR - t0 - 0.2) * SR)
    if tail < n:
        out[tail:] *= np.linspace(1.0, 0.0, n - tail) ** 2
    return out


def synth_metal_note(f0_hz: float, vel: float, t0: float) -> np.ndarray:
    """E5 正弦 + 2.0113 倍谐波（整数周期）→ 约 7 Hz 拍频的"玻璃"颤动；
    0.5 s 远距离渐显 + 4 s 指数衰减，音量极轻。"""
    f1 = cycles(f0_hz)
    f2 = cycles(f0_hz * 2.0113)
    n = int((DUR - t0) * SR)
    t = np.arange(n, dtype=np.float64) / SR
    w = np.sin(2.0 * np.pi * f1 * t) + 0.25 * np.sin(2.0 * np.pi * f2 * t)
    env = np.minimum(t / 0.5, 1.0) * np.exp(-np.maximum(t - 0.5, 0.0) / 1.4)
    out = w * env * vel
    tail = int((DUR - t0 - 1.0) * SR)   # 金属衰减 τ1.4s：-60dB ≈ 9.7s，最后 1s 推平
    if tail < n:
        out[tail:] *= np.linspace(1.0, 0.0, n - tail) ** 2
    return out


# ---------- 层 4：极轻空气噪声（雨前湿风） ----------

def synth_air() -> np.ndarray:
    """粉红噪声（1/f^1.2）→ 400 Hz 高通 + 6 kHz 低通 → 0.75 s 等功率首尾交叉循环化
    → 周期精确 LFO（0.0833 Hz 深 + 0.05 Hz 浅）调制。"""
    rng = np.random.default_rng(7)
    white = rng.standard_normal(N + int(0.75 * SR)).astype(np.float64)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(len(white), 1.0 / SR)
    freqs[0] = 1.0
    pink = spec / np.maximum(freqs, 1e-6) ** 1.2
    noise = np.fft.irfft(pink)[:N].real
    noise /= np.max(np.abs(noise))
    # 简单 IIR 高通/低通（一阶，因果；对稳态噪声足够）
    def hp1(x: np.ndarray, fc: float) -> np.ndarray:
        a = math.exp(-2.0 * math.pi * fc / SR)
        y = np.empty_like(x)
        y[0] = 0.0
        for i in range(1, len(x)):
            y[i] = a * (y[i - 1] + x[i] - x[i - 1])
        return y

    def lp1(x: np.ndarray, fc: float) -> np.ndarray:
        a = math.exp(-2.0 * math.pi * fc / SR)
        y = np.empty_like(x)
        y[0] = x[0] * (1 - a)
        for i in range(1, len(x)):
            y[i] = a * y[i - 1] + (1 - a) * x[i]
        return y

    noise = lp1(hp1(noise, 400.0), 6000.0)
    noise /= np.max(np.abs(noise)) * 0.5
    # 0.75 s 等功率交叉：尾 0.75 s 渐出、头 0.75 s 渐入
    xl = int(0.75 * SR)
    head = noise[:xl] * np.sin(np.linspace(0.0, 0.5 * np.pi, xl)) ** 2
    tail = noise[-xl:] * np.sin(np.linspace(0.0, 0.5 * np.pi, xl))[::-1] ** 2
    cross = head + tail
    out = noise.copy()
    out[:xl] = cross[:xl]
    out[-xl:] = cross[-xl:]
    # 周期精确 LFO 呼吸（首尾一致）
    lfo = 0.35 + 0.45 * lfo_phase(5)
    lfo *= 0.85 + 0.15 * lfo_phase(3)
    out = out * lfo * 0.10
    # 端点对齐：交叉窗端点样本值不同 → 单样本对齐到 x[0]，
    # 1/48000 s 的误差在 6 kHz 低通后不可闻，但接缝处样本严格连续
    out[-1] = out[0]
    return out


# ---------- 混音 / 归一化 ----------

def normalize(stereo: tuple[np.ndarray, np.ndarray], peak_db: float = -4.0) -> tuple[np.ndarray, np.ndarray]:
    peak = max(np.max(np.abs(stereo[0])), np.max(np.abs(stereo[1])))
    gain = 10.0 ** (peak_db / 20.0) / peak
    return stereo[0] * gain, stereo[1] * gain


def render() -> tuple[np.ndarray, np.ndarray]:
    left = np.zeros(N, dtype=np.float64)
    right = np.zeros(N, dtype=np.float64)

    pl, pr = synth_pad()
    left += pl
    right += pr
    print(f"[pad]    peak_L={np.max(np.abs(pl)):.4f} peak_R={np.max(np.abs(pr)):.4f}")

    for beat, name, vel in PIANO_EVENTS:
        t0 = beat * BEAT
        jitter = RNG.uniform(-0.08, 0.08) * BEAT        # 人性化 ±0.1 拍
        v = vel * RNG.uniform(0.94, 1.06)
        note = synth_piano_note(NOTE_NAMES[name], v, t0 + jitter)
        buf = pad_to(note, t0 + jitter)
        left[:len(buf)] += buf
        right[:len(buf)] += buf
        print(f"[piano]  {name:>3} @ {t0 + jitter:6.2f}s  vel={v:.2f}  peak={np.max(np.abs(note)):.4f}")

    for beat, vel in METAL_EVENTS:
        t0 = beat * BEAT
        m = synth_metal_note(METAL_E5, vel, t0)
        buf = pad_to(m, t0)
        left[:len(buf)] += buf
        right[:len(buf)] += buf
        print(f"[metal]  E5 @ {t0:6.2f}s  peak={np.max(np.abs(m)):.4f}")

    for beat, f0, vel in DROP_EVENTS:
        t0 = beat * BEAT
        d = synth_drop_note(f0, vel, t0)
        buf = pad_to(d, t0)
        left[:len(buf)] += buf
        right[:len(buf)] += buf
        print(f"[drop]   {f0:.0f}Hz @ {t0:6.2f}s  peak={np.max(np.abs(d)):.4f}")

    air = synth_air()
    left += air
    right += air
    print(f"[air]    peak={np.max(np.abs(air)):.4f}")

    l, r = normalize((left, right))
    return l, r


def write_wav(path: Path, stereo: tuple[np.ndarray, np.ndarray]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.empty(N * 2, dtype=np.int32)
    pcm[0::2] = np.clip(stereo[0], -1.0, 1.0) * (2 ** 23 - 1)
    pcm[1::2] = np.clip(stereo[1], -1.0, 1.0) * (2 ** 23 - 1)
    # 24-bit 小端：int32 → 取低 3 字节（int32 高位符号位恰好在第 4 字节，
    # 24-bit 符号位在第 3 字节高位——值域 ±2^23 时两表示法位模式相同）
    b32 = pcm.astype("<i4").view("<u1").reshape(-1, 4)
    b24 = b32[:, :3].ravel().tobytes()
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(3)          # 24-bit
        wf.setframerate(SR)
        wf.writeframes(b24)


def report(stereo: tuple[np.ndarray, np.ndarray]) -> None:
    l, r = stereo
    peak = max(np.max(np.abs(l)), np.max(np.abs(r)))
    dc = (np.mean(l) + np.mean(r)) * 0.5
    rms = math.sqrt(np.mean(l ** 2 + r ** 2) * 0.5)
    print(f"--- 渲染报告 ---")
    print(f"时长        {DUR:.1f} s @ {SR} Hz 立体声 24-bit")
    print(f"峰值        {20 * math.log10(peak):.2f} dBFS")
    print(f"直流偏移    {dc * 1000:.4f} %FS")
    print(f"RMS         {20 * math.log10(rms):.2f} dBFS")
    print(f"样本数      {N} / 声道")


def main() -> None:
    ap = argparse.ArgumentParser(description="生成主界面背景音乐 v001")
    ap.add_argument("--out", default="assets/audio/music/main_menu_theme_v001.wav")
    ap.add_argument("--peak-db", type=float, default=-7.0)
    args = ap.parse_args()

    l, r = render()
    l, r = normalize((l, r), args.peak_db)
    out = Path(args.out)
    write_wav(out, (l, r))
    report((l, r))
    print(f"WAV 已写入: {out.resolve()}")


if __name__ == "__main__":
    sys.exit(main())
