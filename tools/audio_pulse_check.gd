extends SceneTree
## 生成音频合成输出为 WAV，供包络脉冲分析（检测"直升机声"频率）。
## 运行：godot --headless --path <project> --script res://tools/audio_pulse_check.gd

const Synth := preload("res://scripts/audio_synth.gd")

func _write_wav(path: String, wav: AudioStreamWAV) -> void:
	var sr: int = wav.mix_rate
	var data: PackedByteArray = wav.data
	var f := FileAccess.open(path, FileAccess.WRITE)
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
	print("WAV WRITTEN " + path)

func _initialize() -> void:
	_write_wav("res://tools/canopy_fixed.wav", await Synth.rain_canopy())
	_write_wav("res://tools/rustle_fixed.wav", await Synth.rustle())
	quit(0)
