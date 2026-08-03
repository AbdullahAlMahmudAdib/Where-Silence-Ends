extends SceneTree
## 生成敲树/钥匙音效（程序合成，原创）：抽打枝叶声 / 金属钥匙落地声 / 金属拾取声。
## 运行：godot --headless --path <project> --script res://tools/gen_key_sounds.gd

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

## 抽打枝叶：中高频噪声短促 + 叶片沙沙尾音
func _swish() -> PackedFloat32Array:
	var n := int(SR * 0.4)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in n:
		var t := float(i) / SR
		var nz := rng.randf_range(-1.0, 1.0)
		out[i] = nz * exp(-t * 14.0) * minf(t / 0.01, 1.0) * 0.6
		out[i] += sin(TAU * 280.0 * t) * exp(-t * 9.0) * 0.2
	return out

## 金属钥匙落地：高频叮当（多个共振） + 短尾音
func _key_drop() -> PackedFloat32Array:
	var n := int(SR * 0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 22
	for k in 5:
		var f0 := rng.randf_range(2200.0, 5200.0)
		var start := int(rng.randf_range(0.0, 0.08) * SR)
		var amp := rng.randf_range(0.2, 0.4)
		for i in int(0.2 * SR):
			var idx := start + i
			if idx >= n:
				break
			var t := float(i) / SR
			out[idx] += sin(TAU * f0 * t) * exp(-t * 20.0) * amp
	return out

## 金属拾取：短促高音 + 摩擦尾
func _key_pick() -> PackedFloat32Array:
	var n := int(SR * 0.25)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for i in n:
		var t := float(i) / SR
		out[i] += sin(TAU * 3400.0 * t) * exp(-t * 30.0) * 0.3
		out[i] += rng.randf_range(-1, 1) * exp(-t * 22.0) * 0.15
	return out

func _initialize() -> void:
	_write_wav("res://assets/sounds/tree_swish.wav", _swish())
	_write_wav("res://assets/sounds/key_drop.wav", _key_drop())
	_write_wav("res://assets/sounds/key_pick.wav", _key_pick())
	quit(0)
