extends SceneTree
## 纸条事件验证（headless）：位置/贴地/交互锁定/正文/开关/可重复/首次信号一次。
## 运行：godot --headless --path <project> --script res://tools/letter_test.gd

var _first_signal_count := 0

func _make_probe(dur: float = 0.4) -> AudioStreamWAV:
	var n := int(22050 * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(1500.0 * sin(TAU * 90.0 * i / 22050.0)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.stereo = false
	w.data = data
	return w

func _initialize() -> void:
	var S: Node = get_root().get_node("Settings")
	if S != null:
		S.call("set_locale", "zh_CN")   # 正文断言为中文：测试确定性
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	var player: Node3D = main.player
	var whisper: Node = main.father_whisper
	var vt: Node = main.vase_throw
	whisper.daughter_whisper_stream = _make_probe()
	vt.whoosh_stream = _make_probe()
	vt.impact_stream = _make_probe()
	player.global_position = Vector3(0.3, 0.1, 25.0)
	main.storm.set("state", 2)
	vt.letter_read_first_time.connect(func() -> void: _first_signal_count += 1)

	# 触发 → 碎裂 → 血泊 → 纸条
	whisper._on_reveal_finished()
	var t := 0.0
	while t < 8.0:
		if bool(vt.get("letter_available")):
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("LETTER: 纸条可用=%s" % str(vt.get("letter_available")))
	if not bool(vt.get("letter_available")):
		print("LETTER FAIL: 纸条未出现")
		quit(1)
		return

	# 位置：花束旁、血泊外、贴地不悬浮
	var paper: Node3D = vt.get("_letter_paper")
	var impact: Vector3 = vt.get("_impact_pos")
	var pos: Vector3 = paper.global_position
	var dx: float = pos.x - impact.x
	var dz: float = pos.z - impact.z
	print("LETTER: 纸条位置=%s 相对撞击=(%.2f, %.2f)（应 x+0.42/z+0.28 血泊外）" % [pos, dx, dz])
	if absf(pos.y - 0.17) > 0.02:
		print("LETTER FAIL: 纸条悬浮/埋地")
		quit(1)
		return
	# 纸条不在血泊中央（距撞击 >0.3m）
	if sqrt(dx * dx + dz * dz) < 0.3:
		print("LETTER FAIL: 纸条在血泊中央")
		quit(1)
		return
	if not paper.is_in_group("interactable"):
		print("LETTER FAIL: 纸条不可交互")
		quit(1)
		return

	# 交互：E → 打开 UI → 锁定玩家
	paper.interact()
	await process_frame
	print("LETTER: 交互后 ui_open=%s letter_read=%s 玩家锁定=%s" % [str(vt.get("letter_ui_open")), str(vt.get("letter_read")), str(not player.input_enabled)])
	if not bool(vt.get("letter_ui_open")) or not bool(vt.get("letter_read")) or player.input_enabled:
		print("LETTER FAIL: 打开/锁定失败")
		quit(1)
		return
	# 首次信号
	print("LETTER: 首次信号计数=%d（应 1）" % _first_signal_count)
	if _first_signal_count != 1:
		print("LETTER FAIL: 首次信号异常")
		quit(1)
		return
	# UI 打开时重复 interact 不重复
	paper.interact()
	await process_frame
	print("LETTER: 打开时重复交互 ui_open=%s 首次信号=%d（应 true/1）" % [str(vt.get("letter_ui_open")), _first_signal_count])
	if _first_signal_count != 1:
		print("LETTER FAIL: 重复交互重复信号")
		quit(1)
		return

	# 正文检查（纸条正文已本地化：读实际 RichTextLabel 文本，按当前语言断言）
	var ui: Control = vt.get("_letter_ui")
	var txt: String = (ui.get("_text") as RichTextLabel).text
	print("LETTER: 正文含'fourth streetlight'=%s 含'stick'=%s 含'hidden among the leaves'=%s" % [str("fourth streetlight" in txt), str("stick" in txt), str("hidden among the leaves" in txt)])
	if "fourth streetlight" not in txt or "hidden among the leaves" not in txt:
		print("LETTER FAIL: 正文不完整")
		quit(1)
		return

	# 关闭：E/Esc 恢复控制
	ui.close()
	await process_frame
	print("LETTER: 关闭后玩家解锁=%s ui_open=%s" % [str(player.input_enabled), str(vt.get("letter_ui_open"))])
	if not player.input_enabled or bool(vt.get("letter_ui_open")):
		print("LETTER FAIL: 关闭失败")
		quit(1)
		return

	# 可再次查看（重复阅读不重复信号）
	paper.interact()
	await process_frame
	ui.close()
	await process_frame
	print("LETTER: 再次阅读后首次信号=%d（应仍 1）" % _first_signal_count)
	if _first_signal_count != 1:
		print("LETTER FAIL: 再次阅读重复信号")
		quit(1)
		return
	print("LETTER TEST: ALL PASS")
	quit(0)
