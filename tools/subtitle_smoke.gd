extends SceneTree
## 冒烟：真实最终三句音频（final_girl_line1/2/3.ogg）走逐句播放+字幕流程
## 断言：三句依次播放、字幕三句依次出现、final_dialogue_finished 在
## 第三句结束后约 0.15s 才置位、总时长 ≈ 9.888+3×0.15。
var _played_t := -1.0
var _t0 := 0.0

func _initialize() -> void:
	var S: Node = get_root().get_node("Settings")
	if S != null:
		S.call("set_locale", "zh_CN")   # 字幕正文断言为中文：测试确定性
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	var gr: Node = main.girl_reveal
	var ss: Node = main.subtitle_system
	var label: Label = ss.find_child("SubtitleLabel", true, false) as Label
	main.vase_throw.set("courtyard_gate_opened", true)
	main.vase_throw.courtyard_gate_opened_signal.emit()
	var player: Node3D = main.player
	player.global_position = (main.world.special_door as Node3D).global_position + Vector3(-1.8, 0.1, 0)
	main.storm.set("state", 2)
	_t0 = Time.get_ticks_msec() / 1000.0
	(main.world.special_door_interact_area as Node3D).interact()
	var texts: Array = []
	var line1_play_t := -1.0
	var t := 0.0
	var done_t := -1.0
	while t < 20.0:
		var vp: AudioStreamPlayer3D = gr.find_child("GirlVoicePlayer", true, false) as AudioStreamPlayer3D
		if vp != null and vp.playing and line1_play_t < 0:
			line1_play_t = t
		if bool(ss.visible) and label.text != "" and not texts.has(label.text):
			texts.append(label.text)
			print("SMOKE: 字幕出现 t=%.2f \"%s\" 播放中=%s" % [t, label.text, str(vp != null and vp.playing)])
		if bool(gr.final_dialogue_finished):
			done_t = t
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("SMOKE: 三句字幕=%s 首句播放 %.2fs → 完成 %.2fs（总 %.2fs，应 ≈10.3s=9.888+3×0.15）" % [str(texts), line1_play_t, done_t, done_t - line1_play_t])
	var ok: bool = texts.size() == 3 and line1_play_t > 0 and done_t > 0
	if not ok:
		print("SMOKE FAIL"); quit(1); return
	var total: float = done_t - line1_play_t
	if total < 9.5 or total > 11.5:
		print("SMOKE FAIL: 总时长异常 %.2f" % total); quit(1); return
	print("SMOKE: PASS"); quit(0)
