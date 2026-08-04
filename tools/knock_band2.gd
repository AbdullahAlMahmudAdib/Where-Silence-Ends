extends SceneTree
## 诊断：door_knock_three() WAV 分频段 RMS（差分法：lowpass(hi)-lowpass(lo)），
## 修正 highpass 增益系数导致的误测。
func _initialize() -> void:
	var AudioSynthScript := preload("res://scripts/audio_synth.gd")
	var wav: AudioStreamWAV = AudioSynthScript.door_knock_three()
	var bytes: PackedByteArray = wav.data
	var sr := wav.mix_rate
	var n := bytes.size() / 2
	var all := PackedFloat32Array()
	all.resize(n)
	for i in n:
		all[i] = bytes.decode_s16(i * 2) / 32767.0
	var bands: Array = [["0-150Hz", 0.0, 150.0], ["150-800Hz", 150.0, 800.0], ["800-4000Hz", 800.0, 4000.0], ["全频", 0.0, 20000.0]]
	for b in bands:
		var name: String = b[0]
		var lo: float = b[1]
		var hi: float = b[2]
		var buf: PackedFloat32Array
		if hi >= 20000.0:
			buf = all.duplicate()
		elif lo <= 0.0:
			buf = AudioSynthScript.lowpass(all.duplicate(), hi)
		else:
			var lhi: PackedFloat32Array = AudioSynthScript.lowpass(all.duplicate(), hi)
			var llo: PackedFloat32Array = AudioSynthScript.lowpass(all.duplicate(), lo)
			buf = PackedFloat32Array()
			buf.resize(n)
			for i in n:
				buf[i] = lhi[i] - llo[i]
		for k in [[0.0, 0.28], [0.28, 0.56], [0.56, 0.9]]:
			var i0 := int(k[0] * sr)
			var i1 := int(k[1] * sr)
			var rmsv := 0.0
			var peak := 0.0
			for i in range(i0, i1):
				var v: float = buf[i]
				rmsv += v * v
				peak = maxf(peak, absf(v))
			rmsv = sqrt(rmsv / (i1 - i0))
			print("频段 %s 敲击%02d: rms=%.4f peak=%.4f" % [name, int(k[0] * 100), rmsv, peak])
	quit(0)
