class_name AudioSynth
## 程序化音效合成器：所有环境音（风、灯嗡鸣、吱呀、脚步、蟋蟀）
## 都在运行时用数学生成，无需外部音频文件，且永不重样。

const SR := 44100

# ---------- 基础工具 ----------

static func make_wav(data: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	wav.loop_begin = 0
	wav.loop_end = data.size()
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32767.0))
	wav.data = bytes
	return wav


static func make_stereo_wav(l: PackedFloat32Array, r: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	wav.loop_begin = 0
	wav.loop_end = l.size()
	var bytes := PackedByteArray()
	bytes.resize(l.size() * 4)
	for i in l.size():
		bytes.encode_s16(i * 4, int(clampf(l[i], -1.0, 1.0) * 32767.0))
		bytes.encode_s16(i * 4 + 2, int(clampf(r[i], -1.0, 1.0) * 32767.0))
	wav.data = bytes
	return wav


# ---------- 合成音频落盘缓存 ----------
## 程序化合成是加载耗时大头（窗口模式实测 ~88s）。首次合成后把结果写入
## user://audio_cache/，后续加载直接读盘（毫秒级），加载时长降到世界生成级别。
## 缓存键 = 函数名 + 种子 + 版本：改音色参数时 bump AUDIO_CACHE_VERSION 使旧缓存失效。
## 缓存命中跳过合成与让帧（无主线程占用）；缓存损坏时回退重新合成。

const AUDIO_CACHE_VERSION := 1
const AUDIO_CACHE_DIR := "user://audio_cache/"


## 读取合成缓存；未命中/损坏返回 null（调用方回退合成）
static func _load_cache(name: String, seed_val: int, loop: bool) -> AudioStreamWAV:
	var p := AUDIO_CACHE_DIR + "%s_%d_v%d.wav" % [name, seed_val, AUDIO_CACHE_VERSION]
	if not FileAccess.file_exists(p):
		return null
	var wav := AudioStreamWAV.load_from_file(p)
	if wav == null:
		push_warning("[AudioSynth] 缓存损坏，回退合成：%s" % p)
		return null
	# wav 文件不含 loop 元数据：按调用方需求恢复（loop_end 按格式换算为帧数）
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	if loop:
		wav.loop_begin = 0
		wav.loop_end = wav.data.size() / (4 if wav.stereo else 2)
	return wav


## 保存合成结果到缓存（失败只告警，不阻断流程）
static func _save_cache(name: String, seed_val: int, wav: AudioStreamWAV) -> void:
	DirAccess.make_dir_recursive_absolute(AUDIO_CACHE_DIR)
	var p := AUDIO_CACHE_DIR + "%s_%d_v%d.wav" % [name, seed_val, AUDIO_CACHE_VERSION]
	var err := wav.save_to_wav(p)
	if err != OK:
		push_warning("[AudioSynth] 缓存写入失败（err=%d）：%s" % [err, p])


## 一阶低通滤波（就地处理）
static func lowpass(data: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / float(SR))
	var y := 0.0
	for i in data.size():
		y += a * (data[i] - y)
		data[i] = y
	return data


## 一阶高通滤波（就地处理）
static func highpass(data: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / float(SR))
	var y := 0.0
	var prev := 0.0
	for i in data.size():
		var x := data[i]
		y = a * (y + x - prev)
		prev = x
		data[i] = y
	return data


## 带通：低通 - 低通，参数为上下截止频率
static func bandpass(data: PackedFloat32Array, low: float, high: float) -> PackedFloat32Array:
	var lo := lowpass(data.duplicate(), high)
	var hi := lowpass(data.duplicate(), low)
	for i in data.size():
		data[i] = lo[i] - hi[i]
	return data


static func normalize(data: PackedFloat32Array, peak: float = 0.8) -> PackedFloat32Array:
	var m := 0.0001
	for i in data.size():
		m = maxf(m, absf(data[i]))
	for i in data.size():
		data[i] *= peak / m
	return data


static func white_noise(n: int, seed_val: int = -1) -> PackedFloat32Array:
	if seed_val >= 0:
		seed(seed_val)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = randf() * 2.0 - 1.0
	return out


static func brown_noise(n: int, seed_val: int = -1) -> PackedFloat32Array:
	if seed_val >= 0:
		seed(seed_val)
	var out := PackedFloat32Array()
	out.resize(n)
	var acc := 0.0
	for i in n:
		acc += (randf() * 2.0 - 1.0) * 0.045
		acc = clampf(acc, -0.6, 0.6)
		out[i] = acc
	return normalize(out, 0.45)


# ---------- 分块合成原语（加载分阶段用） ----------
## 与上面的公共原语算法完全一致，但合成循环内可逐块让帧（yield_cb 传入时
## 每约 0.37s 音频 await 一次回调；不传回调时同步完成，行为与公共原语一致）。
## 仅被带 yield_cb 的重合成函数调用（调用方须 await）。
static func _noise_chunked(n: int, seed_v: int, cb: Callable) -> PackedFloat32Array:
	seed(seed_v)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = randf() * 2.0 - 1.0
		if cb.is_valid() and (i & 0x3FFF) == 0:
			await cb.call()
	return out


static func _brown_chunked(n: int, seed_v: int, cb: Callable) -> PackedFloat32Array:
	seed(seed_v)
	var out := PackedFloat32Array()
	out.resize(n)
	var acc := 0.0
	for i in n:
		acc += (randf() * 2.0 - 1.0) * 0.045
		acc = clampf(acc, -0.6, 0.6)
		out[i] = acc
		if cb.is_valid() and (i & 0x3FFF) == 0:
			await cb.call()
	return normalize(out, 0.45)


static func _lowpass_chunked(data: PackedFloat32Array, cutoff: float, cb: Callable) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / float(SR))
	var y := 0.0
	for i in data.size():
		y += a * (data[i] - y)
		data[i] = y
		if cb.is_valid() and (i & 0x3FFF) == 0:
			await cb.call()
	return data


static func _highpass_chunked(data: PackedFloat32Array, cutoff: float, cb: Callable) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / float(SR))
	var y := 0.0
	var prev := 0.0
	for i in data.size():
		var x := data[i]
		y = a * (y + x - prev)
		prev = x
		data[i] = y
		if cb.is_valid() and (i & 0x3FFF) == 0:
			await cb.call()
	return data


static func _bandpass_chunked(data: PackedFloat32Array, low: float, high: float, cb: Callable) -> PackedFloat32Array:
	var lo := await _lowpass_chunked(data.duplicate(), high, cb)
	var hi := await _lowpass_chunked(data.duplicate(), low, cb)
	for i in data.size():
		data[i] = lo[i] - hi[i]
		if cb.is_valid() and (i & 0x3FFF) == 0:
			await cb.call()
	return data


# ---------- 具体音色 ----------

## 风——低频轰鸣层（闷响）
static func wind_low(seed_val: int = 101, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("wind_low", seed_val, true)
	if cached != null:
		return cached
	var wav := make_wav(await _brown_chunked(SR * 8, seed_val, yield_cb), true)
	_save_cache("wind_low", seed_val, wav)
	return wav


## 风——中频呼啸层
static func wind_mid(seed_val: int = 202, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("wind_mid", seed_val, true)
	if cached != null:
		return cached
	var n := await _noise_chunked(SR * 6, seed_val, yield_cb)
	await _lowpass_chunked(n, 850.0, yield_cb)
	var wav := make_wav(normalize(n, 0.5), true)
	_save_cache("wind_mid", seed_val, wav)
	return wav


## 风——高频嘶嘶层（"嗖嗖"的气声）
static func wind_hiss(seed_val: int = 303, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("wind_hiss", seed_val, true)
	if cached != null:
		return cached
	var n := await _noise_chunked(SR * 5, seed_val, yield_cb)
	await _bandpass_chunked(n, 900.0, 5200.0, yield_cb)
	var wav := make_wav(normalize(n, 0.35), true)
	_save_cache("wind_hiss", seed_val, wav)
	return wav


## 树叶沙沙声（"梳梳"的细响）
static func rustle(seed_val: int = 404, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("rustle", seed_val, true)
	if cached != null:
		return cached
	var n := await _noise_chunked(SR * 8, seed_val, yield_cb)
	await _bandpass_chunked(n, 2500.0, 6500.0, yield_cb)
	# 阵发性包络：连续慢正弦（5.8Hz 平滑涌动）。
	# 注意：旧版用 0.35s 块相位突变，每 0.35s 一次响度跳变 → 2.9Hz 脉冲（"直升机声"）。
	for i in n.size():
		var mod := 0.55 + 0.45 * sin(float(i) * 0.00164)
		n[i] *= mod * mod
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	var wav := make_wav(normalize(n, 0.3), true)
	_save_cache("rustle", seed_val, wav)
	return wav


## 远处风声哨音（低频谐振，阵风来时）
static func whistle_gust(seed_val: int = 505, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("whistle_gust", seed_val, false)
	if cached != null:
		return cached
	var n := await _noise_chunked(SR * 7, seed_val, yield_cb)
	await _bandpass_chunked(n, 380.0, 640.0, yield_cb)
	for i in n.size():
		var t := float(i) / SR
		var env := smoothstep(0.0, 1.8, t) * (1.0 - smoothstep(3.4, 7.0, t))
		n[i] *= env
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	var wav := make_wav(normalize(n, 0.5), false)
	_save_cache("whistle_gust", seed_val, wav)
	return wav


## 路灯交流嗡鸣（50/100/150Hz，带慢抖）
static func lamp_hum(seed_val: int = 606) -> AudioStreamWAV:
	var n := SR * 3
	var out := PackedFloat32Array()
	out.resize(n)
	var wob := 0.0
	var wob_target := 0.0
	for i in n:
		var t := float(i) / SR
		if i % 3000 == 0:
			wob_target = randf()
		wob = lerpf(wob, wob_target, 0.002)
		var am := 0.85 + 0.15 * wob
		var s := sin(TAU * 50.0 * t) * 1.0 \
			+ sin(TAU * 100.0 * t + 1.3) * 0.55 \
			+ sin(TAU * 150.0 * t + 2.1) * 0.3 \
			+ (randf() * 2.0 - 1.0) * 0.06
		out[i] = s * am
	return make_wav(normalize(out, 0.6), true)


## 门轴吱呀——开门（音调上扬 + 顿挫）
static func door_creak_open(seed_val: int = 707) -> AudioStreamWAV:
	var n := SR
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / SR
		var f := 180.0 + 520.0 * smoothstep(0.0, 1.0, t)
		phase += TAU * f / float(SR)
		var stutter := 0.6 + 0.4 * sin(TAU * 9.5 * t)
		var saw := 2.0 * (fmod(phase, TAU) / TAU - 0.5)
		out[i] = saw * stutter * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.8, 1.0, t))
	var squeak := white_noise(n, seed_val)
	bandpass(squeak, 1400.0, 3200.0)
	for i in n:
		var t := float(i) / SR
		out[i] = out[i] * 0.75 + squeak[i] * 0.22 * (0.5 + 0.5 * sin(TAU * 7.0 * t)) * smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.75, 1.0, t))
	return make_wav(normalize(out, 0.7), false)


## 门轴吱呀——关门（音调下沉，末尾一声闷响）
static func door_creak_close(seed_val: int = 808) -> AudioStreamWAV:
	var n := SR
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / SR
		var f := 620.0 - 400.0 * smoothstep(0.0, 0.75, t)
		phase += TAU * f / float(SR)
		var stutter := 0.6 + 0.4 * sin(TAU * 11.0 * t)
		var saw := 2.0 * (fmod(phase, TAU) / TAU - 0.5)
		out[i] = saw * stutter * smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.7, 1.0, t))
	var squeak := white_noise(n, seed_val)
	bandpass(squeak, 1200.0, 3000.0)
	for i in n:
		var t := float(i) / SR
		out[i] = out[i] * 0.7 + squeak[i] * 0.2 * (0.5 + 0.5 * sin(TAU * 8.0 * t)) * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.7, 1.0, t))
	# 末尾"砰"的关门闷响
	var thud_i := int(0.82 * SR)
	var thud_phase := 0.0
	for i in range(thud_i, n):
		var t := float(i - thud_i) / SR
		thud_phase += TAU * 52.0 / float(SR)
		out[i] += 0.7 * sin(thud_phase) * exp(-t * 14.0)
		out[i] += 0.25 * (randf() * 2.0 - 1.0) * exp(-t * 30.0)
	return make_wav(normalize(out, 0.8), false)


## 敲门声——两声"咚咚"（木门，低闷厚实；最终阶段门口敲门）
static func door_knock(seed_val: int = 2102) -> AudioStreamWAV:
	var n := int(0.45 * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var wood := white_noise(n, seed_val)
	bandpass(wood, 400.0, 1800.0)
	for i in n:
		var t := float(i) / SR
		# 两声：t=0 与 t=0.22，各为衰减低音（木门共鸣）+ 噪声瞬态（敲击摩擦）
		var body := 0.0
		for k: float in [0.0, 0.22]:
			var dt: float = t - k
			if dt >= 0.0:
				body += 0.75 * sin(TAU * 82.0 * dt) * exp(-dt * 26.0)
		var transient := 0.5 * exp(-t * 30.0) + 0.5 * exp(-maxf(t - 0.22, 0.0) * 30.0)
		out[i] = body + wood[i] * 0.8 * transient
	return make_wav(normalize(out, 0.75), false)


## 敲门声——三声"咚"（最终阶段敲门：t=0 / 0.35 / 0.80，节奏 0.35s + 0.45s）。
## 频段设计（修复"听不到敲门声"的根因：旧版 88% 能量在 82Hz 亚低频，
## 150Hz 以上可闻内容 ≈0，暴雨中小扬声器上完全被盖住）：
## - 82Hz 低音"咚"（门板共鸣，提供体感低频）；
## - 265Hz 中频"笃"（木盒共振——普通扬声器可闻的主体）；
## - 500~2600Hz 噪声瞬态"咔"（敲击摩擦，音量比旧版提高约 1 倍，穿透雨墙）。
static func door_knock_three(seed_val: int = 2103) -> AudioStreamWAV:
	var n := int(0.9 * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var wood := white_noise(n, seed_val)
	bandpass(wood, 500.0, 2600.0)
	for i in n:
		var t := float(i) / SR
		# 三声：t=0 / 0.35 / 0.80，各为低音共鸣 + 中频木盒共振 + 噪声瞬态
		var body := 0.0
		var thock := 0.0
		var transient := 0.0
		for k: float in [0.0, 0.35, 0.8]:
			var dt: float = t - k
			if dt >= 0.0:
				body += 0.6 * sin(TAU * 82.0 * dt) * exp(-dt * 22.0)
				thock += 0.55 * sin(TAU * 265.0 * dt) * exp(-dt * 42.0)
				transient += 1.0 * exp(-dt * 55.0)
		out[i] = body + thock + wood[i] * 0.9 * transient
	return make_wav(normalize(out, 0.85), false)


## 脚步——柏油/石板路面
static func footstep_road(seed_val: int = 909) -> AudioStreamWAV:
	var n := int(0.22 * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / SR
		phase += TAU * 58.0 / float(SR)
		out[i] = 0.85 * sin(phase) * exp(-t * 26.0)
	var scuff := white_noise(n, seed_val)
	lowpass(scuff, 520.0)
	for i in n:
		var t := float(i) / SR
		out[i] += scuff[i] * 0.5 * exp(-t * 40.0)
	# 鞋底微小的接触脆响
	var click := white_noise(n, seed_val + 1)
	bandpass(click, 1800.0, 3600.0)
	for i in n:
		var t := float(i) / SR
		out[i] += click[i] * 0.18 * exp(-t * 90.0)
	return make_wav(normalize(out, 0.55), false)


## 脚步——草地/泥地
static func footstep_grass(seed_val: int = 1001) -> AudioStreamWAV:
	var n := int(0.26 * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / SR
		phase += TAU * 46.0 / float(SR)
		out[i] = 0.5 * sin(phase) * exp(-t * 18.0)
	var scuff := white_noise(n, seed_val)
	lowpass(scuff, 900.0)
	for i in n:
		var t := float(i) / SR
		out[i] += scuff[i] * 0.7 * exp(-t * 22.0)
	return make_wav(normalize(out, 0.5), false)


## 蟋蟀夜鸣（立体声环绕，8 秒循环）
static func crickets(seed_val: int = 1102, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("crickets", seed_val, true)
	if cached != null:
		return cached
	var n := SR * 8
	var l := PackedFloat32Array()
	var r := PackedFloat32Array()
	l.resize(n)
	r.resize(n)
	seed(seed_val)
	var t := 0.0
	while t < 8.0:
		t += 0.35 + randf() * 0.9
		if t >= 8.0:
			break
		var i0 := int(t * SR)
		var chirps := 3 + randi() % 4
		var pan := randf() * 2.0 - 1.0
		var f := 4100.0 + randf() * 600.0
		for c in chirps:
			var ci := i0 + int(c * 0.11 * SR)
			if ci >= n:
				break
			var phase := 0.0
			for i in range(ci, min(ci + int(0.05 * SR), n)):
				phase += TAU * f / float(SR)
				var env := sin(PI * float(i - ci) / float(int(0.05 * SR)))
				var s := sin(phase) * env * 0.14
				l[i] += s * (0.5 - pan * 0.5)
				r[i] += s * (0.5 + pan * 0.5)
			if yield_cb.is_valid():
				await yield_cb.call()
	var wav := make_stereo_wav(l, r, true)
	_save_cache("crickets", seed_val, wav)
	return wav


## 蝉鸣（真实感：无数只单蝉错开叠成的声墙）
## 单只特征：快速拉起→持续数秒→戛然而止；尖亮干燥、电流/金属摩擦质感
## （高频点击 + 少量噪声）；多只错相叠加 → 无缝隙声墙；事件跨循环环绕 → 无缝循环
## yield_cb：可选逐帧让出回调（加载分阶段用）。传入时每合成约 0.75s 音频
## 就 await 一次回调（调用方应 await 本函数；不传回调时同步完成，行为不变）。
static func cicadas(seed_val: int = 1301, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("cicadas", seed_val, true)
	if cached != null:
		return cached
	var dur := 10.0
	var n := int(SR * dur)
	var l := PackedFloat32Array()
	var r := PackedFloat32Array()
	l.resize(n)
	r.resize(n)
	seed(seed_val)
	var TABLE := 1024
	var tbl := PackedFloat32Array()
	tbl.resize(TABLE)
	for i in TABLE:
		tbl[i] = sin(TAU * float(i) / TABLE)
	var NOISE := 2048
	var nz := PackedFloat32Array()
	nz.resize(NOISE)
	for i in NOISE:
		nz[i] = randf() * 2.0 - 1.0
	var CLICK := 256
	var clk := PackedFloat32Array()
	clk.resize(CLICK)
	for i in CLICK:
		clk[i] = exp(-float(i) / CLICK * 8.0)
	# 单只蝉鸣事件：错开起止（任意时刻约 4-7 只在鸣）
	var t := 0.0
	while t < dur:
		t += 0.30 + randf() * 0.75
		if t >= dur:
			break
		var i0 := int(t * SR)
		var call_len := 2.5 + randf() * 2.5      # 持续 2.5-5 秒
		var attack := 0.15 + randf() * 0.25      # 快速拉起 0.15-0.4s
		var carrier := 4600.0 + randf() * 1500.0
		var click_rate := 160.0 + randf() * 220.0
		var am_rate := 22.0 + randf() * 12.0
		var pan := randf() * 2.0 - 1.0
		var amp := 0.10 + randf() * 0.09
		var cphase := 0.0
		var click_pos := 0.0
		var n_call := int(call_len * SR)
		var am_phase := randf() * TAU
		var chunk := 0
		for k in n_call:
			var i := (i0 + k) % n                # 跨循环环绕写入 → 无缝
			var tt := float(k) / SR
			var env := 1.0
			if tt < attack:
				var a := tt / attack
				env = a * a * (3.0 - 2.0 * a)     # 平滑迅速拉起
			elif tt > call_len - 0.08:
				env = maxf(0.0, (call_len - tt) / 0.08)   # 突然收住
			if env <= 0.001:
				continue
			# 载波随拉起微微升高（"从低处拉高"）
			var f := carrier * (0.94 + 0.06 * minf(1.0, tt / maxf(attack, 0.001)))
			# 细碎 AM（"知知"质感）
			var am := 0.72 + 0.28 * sin(TAU * am_rate * tt + am_phase)
			click_pos += click_rate / float(SR)
			if click_pos >= 1.0:
				click_pos -= 1.0
				cphase = 0.0
			var kc := int(click_pos * CLICK)
			# 点击 = 高频正弦 × 快衰减 + 少量噪声（金属/电流感）
			var s := (tbl[int(cphase / TAU * TABLE) & (TABLE - 1)] * 0.85 + nz[int(click_pos * NOISE)] * 0.4) \
				* clk[kc] * env * am * amp
			cphase += TAU * f / float(SR)
			if cphase >= TAU:
				cphase -= TAU
			l[i] += s * (0.5 - pan * 0.5)
			r[i] += s * (0.5 + pan * 0.5)
			# 每约 0.37s 音频让出一帧（加载界面保持响应）
			chunk += 1
			if yield_cb.is_valid() and (chunk & 0x3FFF) == 0:
				await yield_cb.call()
	var wav := make_stereo_wav(l, r, true)
	_save_cache("cicadas", seed_val, wav)
	return wav


## 单只蝉鸣（近处 3D 音源用）：快速拉起 → 持续 2-4 秒 → 骤停，单声道
static func cicada_call(seed_val: int = 1401, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("cicada_call", seed_val, false)
	if cached != null:
		return cached
	var call_len := 2.0 + randf() * 2.0
	var attack := 0.15 + randf() * 0.25
	var n := int(call_len * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	seed(seed_val)
	var TABLE := 1024
	var tbl := PackedFloat32Array()
	tbl.resize(TABLE)
	for i in TABLE:
		tbl[i] = sin(TAU * float(i) / TABLE)
	var NOISE := 2048
	var nz := PackedFloat32Array()
	nz.resize(NOISE)
	for i in NOISE:
		nz[i] = randf() * 2.0 - 1.0
	var CLICK := 256
	var clk := PackedFloat32Array()
	clk.resize(CLICK)
	for i in CLICK:
		clk[i] = exp(-float(i) / CLICK * 8.0)
	var carrier := 4600.0 + randf() * 1400.0
	var click_rate := 170.0 + randf() * 200.0
	var am_rate := 22.0 + randf() * 12.0
	var am_phase := randf() * TAU
	var cphase := 0.0
	var click_pos := 0.0
	for k in n:
		var tt := float(k) / SR
		var env := 1.0
		if tt < attack:
			var a := tt / attack
			env = a * a * (3.0 - 2.0 * a)
		elif tt > call_len - 0.08:
			env = maxf(0.0, (call_len - tt) / 0.08)
		if env <= 0.001:
			continue
		var f := carrier * (0.94 + 0.06 * minf(1.0, tt / maxf(attack, 0.001)))
		var am := 0.72 + 0.28 * sin(TAU * am_rate * tt + am_phase)
		click_pos += click_rate / float(SR)
		if click_pos >= 1.0:
			click_pos -= 1.0
			cphase = 0.0
		var kc := int(click_pos * CLICK)
		var s := (tbl[int(cphase / TAU * TABLE) & (TABLE - 1)] * 0.85 + nz[int(click_pos * NOISE)] * 0.4) \
			* clk[kc] * env * am
		cphase += TAU * f / float(SR)
		if cphase >= TAU:
			cphase -= TAU
		out[k] = s
		if yield_cb.is_valid() and (k & 0x3FFF) == 0:
			await yield_cb.call()
	var wav := make_wav(normalize(out, 0.5), false)
	_save_cache("cicada_call", seed_val, wav)
	return wav


# ---------- 雷暴雨音效 ----------

## 暴雨底噪：立体声宽频雨幕（数千雨滴汇聚的嘶嘶声墙，带缓慢涌动）
static func rain_heavy(seed_val: int = 1501, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("rain_heavy", seed_val, true)
	if cached != null:
		return cached
	var dur := 8.0
	var n := int(SR * dur)
	var l := PackedFloat32Array()
	var r := PackedFloat32Array()
	l.resize(n)
	r.resize(n)
	for ch in 2:
		var out := l if ch == 0 else r
		var nz := await _noise_chunked(n, seed_val + ch * 17, yield_cb)
		await _bandpass_chunked(nz, 450.0, 5200.0, yield_cb)
		var cnt := 0
		# 两路缓慢 LFO 叠加：雨幕"涌动"而不是死板的嘶声
		for i in n:
			var t := float(i) / SR
			var mod := 0.78 + 0.22 * sin(TAU * 0.21 * t + ch * 2.4) * sin(TAU * 0.083 * t)
			out[i] = nz[i] * mod
			cnt += 1
			if yield_cb.is_valid() and (cnt & 0x3FFF) == 0:
				await yield_cb.call()
	var wav := make_stereo_wav(l, r, true)
	_save_cache("rain_heavy", seed_val, wav)
	return wav


## 道路雨击：雨点砸在柏油/泥地上的"噼啪"高频冲击
static func rain_road(seed_val: int = 1601, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("rain_road", seed_val, true)
	if cached != null:
		return cached
	var dur := 6.0
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	seed(seed_val)
	var t := 0.0
	var drops := 0
	while t < dur - 0.05:
		t += 0.015 + randf() * 0.075
		var i0 := int(t * SR)
		var klen := int((0.006 + randf() * 0.02) * SR)
		var f := 700.0 + randf() * 2400.0
		var phase := 0.0
		for k in klen:
			if i0 + k >= n:
				break
			phase += TAU * f / float(SR)
			out[i0 + k] += sin(phase) * exp(-float(k) / float(klen) * 7.0) * (0.25 + randf() * 0.45)
		drops += 1
		if yield_cb.is_valid() and (drops & 0x1F) == 0:
			await yield_cb.call()
	var nz := await _noise_chunked(n, seed_val + 9, yield_cb)
	await _bandpass_chunked(nz, 500.0, 2800.0, yield_cb)
	for i in n:
		out[i] += nz[i] * 0.4
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	var wav := make_wav(normalize(out, 0.5), true)
	_save_cache("rain_road", seed_val, wav)
	return wav


## 树冠雨声：雨打叶片的中频沙沙（更密、更软）
static func rain_canopy(seed_val: int = 1701, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("rain_canopy", seed_val, true)
	if cached != null:
		return cached
	var n := int(SR * 6)
	var nz := await _noise_chunked(n, seed_val, yield_cb)
	await _bandpass_chunked(nz, 700.0, 3800.0, yield_cb)
	# 叶片受击的阵发性：连续慢正弦（8.3Hz 平滑涌动）。
	# 注意：旧版用 0.22s 块相位突变，每 0.22s 一次响度跳变 → 4.5Hz 脉冲（"直升机声"）。
	for i in n:
		var mod := 0.55 + 0.45 * sin(float(i) * 0.00237)
		nz[i] *= mod
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	var wav := make_wav(normalize(nz, 0.4), true)
	_save_cache("rain_canopy", seed_val, wav)
	return wav


## 屋檐/铁皮雨声：雨打瓦檐铁皮的清脆撞击 + 少量滴水
static func rain_eaves(seed_val: int = 1801, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("rain_eaves", seed_val, true)
	if cached != null:
		return cached
	var dur := 6.0
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	seed(seed_val)
	var t := 0.0
	var drops := 0
	while t < dur - 0.04:
		t += 0.03 + randf() * 0.12
		var i0 := int(t * SR)
		var klen := int((0.004 + randf() * 0.012) * SR)
		var f := 1800.0 + randf() * 3500.0
		var phase := 0.0
		for k in klen:
			if i0 + k >= n:
				break
			phase += TAU * f / float(SR)
			out[i0 + k] += sin(phase) * exp(-float(k) / float(klen) * 9.0) * (0.2 + randf() * 0.5)
		# 滴水（低频"嗒"）
		if randf() < 0.25:
			var dlen := int(0.02 * SR)
			var df := 300.0 + randf() * 500.0
			var dph := 0.0
			for k in dlen:
				if i0 + k >= n:
					break
				dph += TAU * df / float(SR)
				out[i0 + k] += 0.5 * sin(dph) * exp(-float(k) / float(dlen) * 4.0)
		drops += 1
		if yield_cb.is_valid() and (drops & 0x1F) == 0:
			await yield_cb.call()
	var wav := make_wav(normalize(out, 0.5), true)
	_save_cache("rain_eaves", seed_val, wav)
	return wav


## 雷声——近雷：短促低频冲击（"轰"）+ 较长滚雷，共约 5 秒。
## 关键：先归一化冲击主体，再把滚雷按目标 RMS 叠加（避免整体归一化把滚雷再次压没）。
static func thunder_strike(seed_val: int = 1901, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("thunder_strike", seed_val, false)
	if cached != null:
		return cached
	var dur := 5.0
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	seed(seed_val)
	# 冲击：55→25Hz 下滑正弦爆音（开头的"轰"）
	var impact_i := int(0.4 * SR)
	var phase := 0.0
	for i in impact_i:
		var t := float(i) / SR
		var f := 55.0 - 30.0 * smoothstep(0.0, 0.4, t)
		phase += TAU * f / float(SR)
		out[i] += 0.9 * sin(phase) * exp(-t * 5.0)
	# 开头的碎裂声（高亢的"咔"）
	var crk := await _noise_chunked(n, seed_val + 9, yield_cb)
	await _highpass_chunked(crk, 2400.0, yield_cb)
	for i in n:
		var t := float(i) / SR
		if t < 0.14:
			out[i] += crk[i] * 0.5 * (1.0 - t / 0.14)
	# 低频轰鸣底
	var boom := await _noise_chunked(n, seed_val, yield_cb)
	await _lowpass_chunked(boom, 90.0, yield_cb)
	for i in n:
		var t := float(i) / SR
		out[i] += boom[i] * 0.6 * exp(-t * 1.2)
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	# 1) 冲击主体先归一化（峰值 0.95）
	out = normalize(out, 0.95)
	# 2) 滚雷：棕噪声低通 + 中频带通双层的断续隆隆；
	#    0.15s 渐入避免与冲击同时堆叠，再按目标 RMS 叠加
	var rum := await _brown_chunked(n, seed_val + 5, yield_cb)
	await _lowpass_chunked(rum, 220.0, yield_cb)
	var rum2 := await _noise_chunked(n, seed_val + 7, yield_cb)
	await _bandpass_chunked(rum2, 250.0, 900.0, yield_cb)
	var roll := PackedFloat32Array()
	roll.resize(n)
	for i in n:
		var t := float(i) / SR
		var env := 0.0
		env += 0.6 * exp(-t * 0.5)
		if t > 0.7:
			var tt := t - 0.7
			env += 0.4 * exp(-tt * 0.8) * (0.5 + 0.5 * sin(TAU * 0.55 * tt + 1.0))
		if t > 1.8:
			var tt := t - 1.8
			env += 0.25 * exp(-tt * 0.55) * (0.5 + 0.5 * sin(TAU * 0.4 * tt + 2.0))
		env *= 0.75 + 0.25 * sin(t * 47.0)          # 断裂的隆隆质感
		env *= smoothstep(0.0, 0.15, t)             # 渐入
		roll[i] = (rum[i] * 0.9 + rum2[i] * 0.35) * env
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	var rms := 0.0
	for i in n:
		rms += roll[i] * roll[i]
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	rms = sqrt(rms / n)
	var k := 0.5 / maxf(rms, 0.0001)   # 滚雷段 RMS ≈ -6dB，明显压过雨墙
	for i in n:
		out[i] += roll[i] * k
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	# 3) 最终软限幅：只压超 1.0 的峰值
	for i in n:
		out[i] = clampf(out[i], -1.0, 1.0)
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	var wav := make_wav(out, false)
	_save_cache("thunder_strike", seed_val, wav)
	return wav


## 雷声——远雷：更长的滚雷（约 7 秒），无冲击爆音，按目标 RMS 直接缩放
static func thunder_rumble(seed_val: int = 2001, yield_cb: Callable = Callable()) -> AudioStreamWAV:
	var cached := _load_cache("thunder_rumble", seed_val, false)
	if cached != null:
		return cached
	var dur := 7.0
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	seed(seed_val)
	var rum := await _brown_chunked(n, seed_val, yield_cb)
	await _lowpass_chunked(rum, 180.0, yield_cb)
	var rum2 := await _noise_chunked(n, seed_val + 3, yield_cb)
	await _bandpass_chunked(rum2, 220.0, 800.0, yield_cb)
	for i in n:
		var t := float(i) / SR
		var env := 0.0
		env += 0.55 * exp(-t * 0.7)
		if t > 1.2:
			var tt := t - 1.2
			env += 0.4 * exp(-tt * 0.6) * (0.5 + 0.5 * sin(TAU * 0.45 * tt + 2.3))
		if t > 3.0:
			var tt := t - 3.0
			env += 0.3 * exp(-tt * 0.4) * (0.4 + 0.6 * sin(TAU * 0.33 * tt + 0.7))
		env *= 0.7 + 0.3 * sin(t * 33.0)
		out[i] += (rum[i] * 0.9 + rum2[i] * 0.3) * env
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	# 按目标 RMS 缩放（约 -9dB），不经过整体归一化（避免被峰值拉低）
	var rms := 0.0
	for i in n:
		rms += out[i] * out[i]
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	rms = sqrt(rms / n)
	var k := 0.36 / maxf(rms, 0.0001)
	for i in n:
		out[i] *= k
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	for i in n:
		out[i] = clampf(out[i], -1.0, 1.0)
		if yield_cb.is_valid() and (i & 0x3FFF) == 0:
			await yield_cb.call()
	var wav := make_wav(out, false)
	_save_cache("thunder_rumble", seed_val, wav)
	return wav


## 佛影低频空间共鸣：极轻、短促、难以明确辨认（不盖雷雨，无宗教旋律）
static func buddha_resonance(seed_val: int = 2101) -> AudioStreamWAV:
	var dur := 2.8
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	seed(seed_val)
	for i in n:
		var t := float(i) / SR
		var env := smoothstep(0.0, 0.6, t) * (1.0 - smoothstep(1.8, 2.8, t))
		var s := 0.5 * sin(TAU * 52.0 * t) + 0.3 * sin(TAU * 55.5 * t + 1.3) + 0.2 * sin(TAU * 104.0 * t + 0.7)
		out[i] = s * env
	return make_wav(normalize(out, 0.45), false)


## UI 微响（手电开关、菜单）
static func click(seed_val: int = 1203) -> AudioStreamWAV:
	var n := int(0.06 * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / SR
		phase += TAU * (1600.0 - 900.0 * t) / float(SR)
		out[i] = 0.5 * sin(phase) * exp(-t * 60.0)
	var nz := white_noise(n, seed_val)
	highpass(nz, 3000.0)
	for i in n:
		out[i] += nz[i] * 0.3 * exp(-float(i) / SR * 120.0)
	return make_wav(normalize(out, 0.5), false)
