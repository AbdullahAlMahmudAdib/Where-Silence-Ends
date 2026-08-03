extends SceneTree
## 生成院门音效（程序合成，原创）：门锁晃动声 / 钥匙插入声 / 钥匙转动+锁弹开声。
## 运行：godot --headless --path <project> --script res://tools/gen_gate_sounds.gd

const SR := 44100

func _write_wav(path: String, samples: PackedFloat32Array) -> void:
	var n := samples.size()
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, s)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data.size())
	f.store_buffer("WAVE".to_ascii_buffer())
	f.store_buffer("fmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)
	f.store_16(1)
	f.store_32(SR)
	f.store_32(SR * 2)
	f.store_16(2)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data.size())
	f.store_buffer(data)
	f.close()
	print("WAV WRITTEN " + path)

## 门锁晃动：旧锁舌撞击锁壳——中高频金属共振几声 + 短促衰减（轻微，不吓人）
func _lock_rattle() -> PackedFloat32Array:
	var n := int(SR * 0.18)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for k in 3:
		var f0 := rng.randf_range(1800.0, 3800.0)
		var start := int(rng.randf_range(0.0, 0.05) * SR)
		var amp := rng.randf_range(0.25, 0.4)
		for i in int(0.12 * SR):
			var idx := start + i
			if idx >= n:
				break
			var t := float(i) / SR
			out[idx] += sin(TAU * f0 * t) * exp(-t * 26.0) * amp
			out[idx] += rng.randf_range(-1.0, 1.0) * exp(-t * 40.0) * amp * 0.5
	return out

## 钥匙插入锁孔：细金属滑入（高频摩擦滑音）+ 末尾轻咔
func _key_insert() -> PackedFloat32Array:
	var n := int(SR * 0.35)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in n:
		var t := float(i) / SR
		var f := 2600.0 + 2400.0 * smoothstep(0.0, 1.0, t)   # 滑入的摩擦音高
		out[i] += sin(TAU * f * t + rng.randf_range(-0.5, 0.5)) * 0.16 * exp(-t * 6.0)
		out[i] += rng.randf_range(-1.0, 1.0) * 0.1 * minf(t / 0.02, 1.0) * exp(-t * 9.0)
	# 末尾轻咔（钥匙到底）
	for i in range(int(0.26 * SR), n):
		var t := float(i - int(0.26 * SR)) / SR
		out[i] += sin(TAU * 4200.0 * t) * exp(-t * 55.0) * 0.3
	return out

## 钥匙转动+锁弹开：转动摩擦吱扭（中低频）+ 弹开清脆咔哒（高频撞击）
func _key_turn_unlock() -> PackedFloat32Array:
	var n := int(SR * 0.6)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 43
	# 转动：0.05~0.25s 金属吱扭（锯齿滑频）
	var phase := 0.0
	for i in range(int(0.05 * SR), int(0.28 * SR)):
		var t := float(i - int(0.05 * SR)) / SR
		var f := 500.0 + 900.0 * smoothstep(0.0, 1.0, t)
		phase += TAU * f / float(SR)
		var saw := 2.0 * (fmod(phase, TAU) / TAU - 0.5)
		out[i] += saw * 0.22 * smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.18, 0.23, t))
		out[i] += rng.randf_range(-1.0, 1.0) * 0.12 * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.18, 0.23, t))
	# 弹开：0.3s 一声清脆咔哒（锁舌弹回）
	var pop := int(0.3 * SR)
	for i in range(pop, n):
		var t := float(i - pop) / SR
		out[i] += sin(TAU * 3000.0 * t) * exp(-t * 60.0) * 0.35
		out[i] += rng.randf_range(-1.0, 1.0) * exp(-t * 90.0) * 0.25
	return out

func _initialize() -> void:
	_write_wav("res://assets/sounds/gate_lock_rattle.wav", _lock_rattle())
	_write_wav("res://assets/sounds/key_insert.wav", _key_insert())
	_write_wav("res://assets/sounds/key_turn_unlock.wav", _key_turn_unlock())
	quit(0)
