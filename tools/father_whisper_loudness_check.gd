extends SceneTree
## 响度链路理论验证：音频文件电平 + 播放器增益 + 3D 线性衰减，对比暴雨底噪。
## headless Dummy 音频驱动无法捕获混合输出，此脚本按 Godot 衰减公式计算 6m 处电平。
## 运行：godot --headless --path <project> --script res://tools/father_whisper_loudness_check.gd

func _initialize() -> void:
	# 音频文件实测电平（ffmpeg volumedetect）
	var audio_mean_db := -23.4
	var audio_max_db := -5.8
	var player_vol_db := 4.0
	var unit_size := 6.0
	var dist := 6.0   # 设计距离：左侧 6m
	# Godot INVERSE_DISTANCE_CLAMPED 模型：距离 ≤ unit_size 时增益 0dB（不放大）
	var att_db := 0.0 if dist <= unit_size else 20.0 * log(unit_size / dist) / log(10.0)
	var total_db := audio_mean_db + player_vol_db + att_db
	var peak_db := audio_max_db + player_vol_db + att_db
	var rain_db := -14.0   # 暴雨底噪参考（storm _rain_bed 总线电平约 -14dB）
	print("LOUD: 音频 mean=%.1f/max=%.1f dBFS 播放器 vol=%.1f dB 6m 衰减=%.1f dB（CLAMPED unit %.1f）" % [audio_mean_db, audio_max_db, player_vol_db, att_db, unit_size])
	print("LOUD: 6m 处女孩童声 mean=%.1f dBFS / 峰值=%.1f dBFS（峰值 ≤0 无削波）" % [total_db, peak_db])
	print("LOUD: 相对暴雨底噪（-14）差距=%.1f dB；相对初版链路（-50）提升=%.1f dB" % [total_db - rain_db, total_db + 50.0])
	print("LOUD: %s" % ("PASS（无削波且显著强于初版）" if peak_db <= 0.0 and total_db > -20.0 else "FAIL"))
	quit(0)
