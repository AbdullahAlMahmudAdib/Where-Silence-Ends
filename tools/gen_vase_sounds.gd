extends SceneTree
## 生成花瓶投掷音效：陶瓷碎裂撞击声 + 破风声（程序合成，写入 assets/sounds/）。
## 运行：godot --headless --path <project> --script res://tools/gen_vase_sounds.gd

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

## 陶瓷碎裂撞击声：冲击爆响 + 高频叮当碎片 + 低频咚 + 碎片滑动尾音（约 0.9s）
func _impact() -> PackedFloat32Array:
	var n := int(SR * 0.9)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# 冲击：白噪声 0.03s 高频爆响
	for i in int(0.03 * SR):
		var t := float(i) / SR
		out[i] += rng.randf_range(-1, 1) * exp(-t * 90.0) * 0.9
	# 低频"咚"：180Hz 指数衰减
	for i in int(0.25 * SR):
		var t := float(i) / SR
		out[i] += sin(TAU * 180.0 * t) * exp(-t * 18.0) * 0.55
	# 碎片叮当：8 个随机高频共振（1500~5200Hz），随机延迟与衰减
	for k in 8:
		var f0 := rng.randf_range(1500.0, 5200.0)
		var start := int(rng.randf_range(0.0, 0.12) * SR)
		var dur := rng.randf_range(0.08, 0.25)
		var amp := rng.randf_range(0.15, 0.4)
		var ph := rng.randf() * TAU
		for i in int(dur * SR):
			var idx := start + i
			if idx >= n:
				break
			var t := float(i) / SR
			out[idx] += sin(TAU * f0 * t + ph) * exp(-t * 22.0) * amp
	# 滑动尾音：带通噪声 0.4s 衰减（碎片擦地）
	for i in int(0.4 * SR):
		var t := float(i) / SR
		var nz := rng.randf_range(-1, 1)
		out[int(0.25 * SR) + i] += nz * exp(-t * 8.0) * 0.25
	# 提响 +6dB（撞击声需明显大于女孩童声；峰值截幅留给播放器控制）
	for i in n:
		out[i] *= 2.0
	return out

## 破风声：带通噪声扫频（"嗖"），0.5s 渐入渐出
func _whoosh() -> PackedFloat32Array:
	var n := int(SR * 0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	# 简单带通：白噪声通过差分滤波近似（低频到中频扫频感用幅度调制）
	for i in n:
		var t := float(i) / SR
		var nz := rng.randf_range(-1, 1)
		# 包络：渐入渐出
		var env := minf(t / 0.12, 1.0) * minf((0.5 - t) / 0.15, 1.0)
		# 慢速幅度起伏（风声感）
		env *= 0.6 + 0.4 * sin(TAU * 9.0 * t)
		out[i] = nz * env * 0.5
	# 提响 +4.5dB
	for i in n:
		out[i] *= 1.68
	return out

func _initialize() -> void:
	_write_wav("res://assets/sounds/vase_impact.wav", _impact())
	_write_wav("res://assets/sounds/vase_whoosh.wav", _whoosh())
	quit(0)
