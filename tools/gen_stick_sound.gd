extends SceneTree
## 生成拾取木棍的轻摩擦声（程序合成，原创无版权）：短促木料摩擦 + 轻微咔哒。
## 运行：godot --headless --path <project> --script res://tools/gen_stick_sound.gd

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

func _initialize() -> void:
	var n := int(SR * 0.35)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# 木料摩擦：带通噪声短促衰减 + 低频"咔" + 尾音
	for i in n:
		var t := float(i) / SR
		var nz := rng.randf_range(-1.0, 1.0)
		var env := exp(-t * 16.0) * minf(t / 0.012, 1.0)
		out[i] += nz * env * 0.5
		# 低频咔哒（拾起瞬间）
		out[i] += sin(TAU * 130.0 * t) * exp(-t * 26.0) * 0.4
		# 轻微中频摩擦（木纹）
		out[i] += sin(TAU * 620.0 * t + rng.randf() * 0.3) * exp(-t * 11.0) * 0.12
	_write_wav("res://assets/sounds/stick_pickup.wav", out)
	quit(0)
