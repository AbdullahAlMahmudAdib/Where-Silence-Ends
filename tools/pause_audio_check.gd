extends SceneTree
## 暂停音频验证：paused=true 时风声/环境声播放器应停止（不再有"直升机声"残留）。
## 运行：godot --headless --path <project> --script res://tools/pause_audio_check.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	var wind: Node = main.wind
	var amb: Node = main.ambience
	var w_players: Array = wind.get("_players")
	var w1: AudioStreamPlayer3D = w_players[0]
	var crickets: AudioStreamPlayer = amb.get("_crickets")
	print("PAUSE: 暂停前 wind_low playing=%s crickets playing=%s" % [str(w1.playing), str(crickets.playing)])
	paused = true
	await create_timer(0.4, true).timeout   # 暂停中真实时间
	var w1b: bool = w1.playing
	var cb: bool = crickets.playing
	print("PAUSE: 暂停中 wind_low playing=%s crickets playing=%s" % [str(w1b), str(cb)])
	paused = false
	await create_timer(0.3, true).timeout
	print("PAUSE: 恢复后 wind_low playing=%s" % str(w1.playing))
	var ok: bool = (not w1b) and (not cb)
	print("PAUSE: %s" % ("PASS（暂停时环境声停止）" if ok else "FAIL（暂停时仍在响）"))
	quit(0)
