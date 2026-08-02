extends SceneTree
## 临时探测：雷声 WAV 内容响度（峰值/RMS/各段 RMS）+ 总线表对持续音的读数

func _wav_stats(wav: AudioStreamWAV) -> Dictionary:
	var b := wav.data
	var n := b.size() / 2
	var peak := 0.0
	var sum_sq := 0.0
	var sum_sq_impact := 0.0
	var n_impact := 0
	var sum_sq_tail := 0.0
	var n_tail := 0
	for i in n:
		var v: float = b.decode_s16(i * 2) / 32767.0
		var a := absf(v)
		peak = maxf(peak, a)
		sum_sq += v * v
		var t := float(i) / wav.mix_rate
		if t < 0.6:
			sum_sq_impact += v * v
			n_impact += 1
		else:
			sum_sq_tail += v * v
			n_tail += 1
	return {
		"peak_db": 20.0 * log(maxf(peak, 1e-6)) / log(10.0),
		"rms_db": 20.0 * log(maxf(sqrt(sum_sq / n), 1e-6)) / log(10.0),
		"rms_impact_db": 20.0 * log(maxf(sqrt(sum_sq_impact / n_impact), 1e-6)) / log(10.0),
		"rms_tail_db": 20.0 * log(maxf(sqrt(sum_sq_tail / n_tail), 1e-6)) / log(10.0),
		"len_s": float(n) / wav.mix_rate,
	}

func _initialize() -> void:
	for name in ["thunder_strike", "thunder_rumble"]:
		var wav := AudioSynth.new().call(name) as AudioStreamWAV
		var s := _wav_stats(wav)
		print("%s: len=%.1fs peak=%.1fdB rms=%.1fdB impact0.6s=%.1fdB tail=%.1fdB" % [name, s.len_s, s.peak_db, s.rms_db, s.rms_impact_db, s.rms_tail_db])
	# 校准：持续 1kHz 正弦 0dB 2D 播放 → 总线表读数
	var sine := AudioStreamGenerator.new()
	var p2 := AudioStreamPlayer2D.new()
	p2.bus = "Effects"
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 44100
	wav.stereo = false
	var n := 44100
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var v := 0.8 * sin(TAU * 1000.0 * float(i) / 44100.0)
		bytes.encode_s16(i * 2, int(v * 32767.0))
	wav.data = bytes
	p2.stream = wav
	root.add_child(p2)
	p2.play()
	var peak := -999.0
	for k in 120:
		peak = maxf(peak, AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index("Effects"), 0))
		await create_timer(1.0 / 60.0, true).timeout
	print("CALIBRATE_1K_SINE_0.8: bus peak=%.1fdB" % peak)
	quit(0)
