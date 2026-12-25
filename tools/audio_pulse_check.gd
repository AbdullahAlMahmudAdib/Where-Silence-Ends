extends SceneTree
## 生成音频合成输出为 WAV，供包络脉冲分析（检测"直升机声"频率）。
## 运行：godot --headless --path <project> --script res://tools/audio_pulse_check.gd

const Synth := preload("res://scripts/audio_synth.gd")

func _write_wav(path: String, wav: AudioStreamWAV) -> bool:
	if wav == null or wav.data.size() == 0:
		print("WAV FAIL: 空音频流 " + path)
		return false
	var sr: int = wav.mix_rate
	var data: PackedByteArray = wav.data
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("WAV FAIL: 无法打开写入 " + path)
		return false
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data.size())
	f.store_buffer("WAVE".to_ascii_buffer())
	f.store_buffer("fmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)                     # PCM
	f.store_16(1)                     # mono
	f.store_32(sr)
	f.store_32(sr * 2)
	f.store_16(2)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data.size())
	f.store_buffer(data)
	f.close()
	var rf := FileAccess.open(path, FileAccess.READ)
	if rf == null or rf.get_length() <= 44:
		print("WAV FAIL: 写后文件缺失/过小 " + path)
		return false
	print("WAV WRITTEN " + path)
	return true

func _initialize() -> void:
	# 断言（Phase 4 强化）：任一合成 WAV 写失败/为空必须失败
	var ok1: bool = _write_wav("res://tools/canopy_fixed.wav", await Synth.rain_canopy())
	var ok2: bool = _write_wav("res://tools/rustle_fixed.wav", await Synth.rustle())
	if not ok1 or not ok2:
		print("AUDIO PULSE CHECK FAIL")
		quit(1)
		return
	print("AUDIO PULSE CHECK PASS")
	quit(0)
