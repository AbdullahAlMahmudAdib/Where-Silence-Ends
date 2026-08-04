extends SceneTree
## 最终房门 + 制作名单全链路验证（headless）：
## A 新游戏启动：开始页无制作名单、主菜单正常
## B 房门交互：院门未开不能隔墙敲门 → 开门后院内对准门显示 [E] 敲门（真实射线）→
##   移开视线提示消失 → 按 E 只敲门、门不开、上半门板不动
## C 最终开门：三句台词（探针）播完 → 整扇门作为整体自动打开 35°、门板碰撞同步、
##   按 E 不能提前/重复开门
## D 制作名单：房门打开 → 淡黑 + 环境音淡出 → 制作名单出现一次 → 结束按钮 →
##   返回标题后 credits 重置，再次开始不残留
## 运行：godot --headless --path <project> --script res://tools/final_door_ending_test.gd

var main: Node
var gr: Node
var ui: Node
var world: Node
var door: Node3D
var area: Node3D
var player: Node3D

func _make_probe(dur: float = 0.8) -> AudioStreamWAV:
	var n := int(22050 * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := int(2000.0 * sin(TAU * 90.0 * i / 22050.0))
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.stereo = false
	w.data = data
	return w

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	ui = main.ui
	world = main.world
	gr = main.girl_reveal
	door = world.special_door as Node3D
	area = world.special_door_interact_area as Node3D
	player = main.player as Node3D
	gr.final_girl_dialogue_stream = _make_probe(0.8)
	ui._start_game()          # 进入游戏（input_enabled=true）
	await create_timer(0.5, true).timeout

	# ============ 测试 A：新游戏启动 ============
	var title: Control = ui._title
	var has_credits := false
	for c in title.find_children("*", "VBoxContainer", true, false):
		if c.name == "Credits":
			has_credits = true
	print("TEST A: 标题可见=%s 标题下无 Credits=%s credits_started=%s（应全 true/false）" % [str(title.visible), str(not has_credits), str(ui.credits_started)])
	if not title.visible or has_credits or bool(ui.credits_started):
		print("TEST FAIL A: 开始页显示或播放了制作名单")
		quit(1)
		return
	print("TEST A: PASS（开始页正常，无制作名单）")

	# ============ 测试 B：房门交互 ============
	# B1 院门未开：不能隔墙敲
	print("TEST B1: 院门未开时提示=\"%s\"（应空）" % area.get_prompt())
	if area.get_prompt() != "":
		print("TEST FAIL B1: 未开院门已可敲门")
		quit(1)
		return
	# B2 院门开 + 玩家进院对准门：真实射线命中交互区 → [E] 敲门
	main.vase_throw.set("courtyard_gate_opened", true)
	main.vase_throw.courtyard_gate_opened_signal.emit()
	player.global_position = door.global_position + Vector3(-1.8, 0.1, 0)
	player.rotation.y = -PI / 2.0   # 面向 +x（门方向）
	await create_timer(0.4, true).timeout
	print("TEST B2: 玩家=%s 距交互区=%.2fm 提示=\"%s\" 透明度=%.2f（应 [E] 敲门 且可见）" % [player.global_position, player.global_position.distance_to(area.global_position), ui._prompt.text, ui._prompt.modulate.a])
	if ui._prompt.text != "[E] 敲门" or ui._prompt.modulate.a < 0.5:
		print("TEST FAIL B2: 对准门未显示 [E] 敲门（射线被遮挡或条件不满足）")
		quit(1)
		return
	# B3 移开视线 → 提示消失（set_prompt("") 淡出 alpha，不清文本）
	player.rotation.y = 0.0   # 面向 +z（不看门）
	await create_timer(0.6, true).timeout
	print("TEST B3: 移开视线后提示透明度=%.2f（应 <0.05 已淡出）" % ui._prompt.modulate.a)
	if ui._prompt.modulate.a >= 0.05:
		print("TEST FAIL B3: 移开视线提示未消失")
		quit(1)
		return
	# B4 按 E → 只敲门；门不开、上半门板不动
	player.rotation.y = -PI / 2.0
	await create_timer(0.3, true).timeout
	var pivot: Node3D = door.get("_pivot") as Node3D
	player._do_interact()   # 模拟真实按 E
	var t := 0.0
	while t < 1.5:
		if gr.get_node_or_null("KnockSoundPlayer") != null:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	var knock_played: bool = gr.get_node_or_null("KnockSoundPlayer") != null
	await create_timer(0.6, true).timeout
	print("TEST B4: 敲门声播放=%s 门轴旋转=%.1f°（应 0） 提示=\"%s\"（应空）" % [str(knock_played), pivot.rotation_degrees.y, area.get_prompt()])
	if not knock_played or absf(pivot.rotation_degrees.y) > 0.01 or area.get_prompt() != "":
		print("TEST FAIL B4: E 未走敲门流程/门被打开/提示未隐藏")
		quit(1)
		return
	var panel_mi: Node3D = pivot.find_child("DoorPanel", true, false)
	var panel_col: Node3D = pivot.find_child("DoorPanelCollider", true, false)
	print("TEST B4: 门板网格=%s 门板碰撞=%s（同挂门轴） 旋转=%.1f°（应 0）" % [str(panel_mi != null), str(panel_col != null), pivot.rotation_degrees.y])
	if panel_mi == null or panel_col == null:
		print("TEST FAIL B4: 门板/门板碰撞未挂在统一门轴下")
		quit(1)
		return
	print("TEST B: PASS")

	# ============ 测试 C：最终开门（严格时序） ============
	# C0 敲门后 nudge 锁死：模拟雷暴阵风再吹，门不得动（保持 0°）
	var nudge_deg: float = pivot.rotation_degrees.y
	door.nudge_open()
	await create_timer(0.6, true).timeout
	print("TEST C0: 敲门后强风再吹门轴=%.1f°（应 0，nudge 已锁死）" % pivot.rotation_degrees.y)
	if absf(pivot.rotation_degrees.y - nudge_deg) > 0.01:
		print("TEST FAIL C0: 敲门后门仍可被阵风吹开")
		quit(1)
		return
	# C1 剪影出现时门仍关（剪影挂在 special_house 下，全树递归查找）
	t = 0.0
	while t < 6.0:
		if main.find_child("GirlSilhouette", true, false) != null:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("TEST C1: 剪影出现时门轴=%.1f°（应 0）" % pivot.rotation_degrees.y)
	if absf(pivot.rotation_degrees.y) > 0.01:
		print("TEST FAIL C1: 剪影出现前门已被打开")
		quit(1)
		return
	# C2 台词播放中门仍关（声源挂 GirlRevealEvent 下，全树递归查找）
	t = 0.0
	while t < 4.0:
		var vp: AudioStreamPlayer3D = main.find_child("GirlVoicePlayer", true, false) as AudioStreamPlayer3D
		if vp != null and vp.playing:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("TEST C2: 台词播放中门轴=%.1f°（应 0）" % pivot.rotation_degrees.y)
	if absf(pivot.rotation_degrees.y) > 0.01:
		print("TEST FAIL C2: 台词播放期间门已被打开")
		quit(1)
		return
	# C2b 暂停恢复不跳过台词直接开门：台词播放中暂停 0.3s → 恢复 → 门仍关
	paused = true
	await create_timer(0.3, true).timeout
	paused = false
	await create_timer(0.2, true).timeout
	print("TEST C2b: 暂停恢复后门轴=%.1f°（应 0，未跳过台词）" % pivot.rotation_degrees.y)
	if absf(pivot.rotation_degrees.y) > 0.01:
		print("TEST FAIL C2b: 暂停恢复后门已开（跳过台词）")
		quit(1)
		return
	# C3 台词真实播放完成 → final_dialogue_finished=true 瞬间门仍关（再等约 0.8s 才开）
	t = 0.0
	while t < 8.0:
		if bool(gr.final_dialogue_finished):
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("TEST C3: final_dialogue_finished=%s 时门轴=%.1f°（应 true/0）" % [str(gr.final_dialogue_finished), pivot.rotation_degrees.y])
	if not bool(gr.final_dialogue_finished) or absf(pivot.rotation_degrees.y) > 0.01:
		print("TEST FAIL C3: 台词结束后门未等 0.8s 就打开")
		quit(1)
		return
	# C4 停顿约 0.8s 后门才开始自动打开
	var fin_ms: int = Time.get_ticks_msec()
	t = 0.0
	var open_ms: int = -1
	while t < 4.0:
		if absf(pivot.rotation_degrees.y) > 0.5:
			open_ms = Time.get_ticks_msec()
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	var open_delay := (open_ms - fin_ms) / 1000.0 if open_ms > 0 else -1.0
	print("TEST C4: 台词结束后 %.2fs 门开始打开（应 ≥0.6）" % open_delay)
	if open_delay < 0.6:
		print("TEST FAIL C4: 台词结束后未等待约 0.8s 就开门")
		quit(1)
		return
	# 等待开门动画完成（2.5s）
	await create_timer(2.8, true).timeout
	var open_deg: float = pivot.rotation_degrees.y
	var col_deg: float = (panel_col as Node3D).global_rotation_degrees.y
	var pivot_deg: float = pivot.global_rotation_degrees.y
	print("TEST C: 门轴=%.1f°（应 30~45） 门板碰撞全局=%.1f° 门轴全局=%.1f°（应同步）" % [open_deg, col_deg, pivot_deg])
	if open_deg < 30.0 or open_deg > 45.0:
		print("TEST FAIL C: 开门角度不在 30~45° 范围")
		quit(1)
		return
	if absf(col_deg - pivot_deg) > 0.5:
		print("TEST FAIL C: 门板碰撞未随门轴同步旋转")
		quit(1)
		return
	# E 不能重复/提前开门：再按 E 无效果
	var deg_before: float = pivot.rotation_degrees.y
	area.interact()
	await create_timer(0.5, true).timeout
	print("TEST C: 再按 E 后门轴=%.1f°（应不变）" % pivot.rotation_degrees.y)
	if absf(pivot.rotation_degrees.y - deg_before) > 0.01:
		print("TEST FAIL C: E 可重复/再次开门")
		quit(1)
		return
	await create_timer(1.0, true).timeout   # 不循环：停留 35° 不动
	if absf(pivot.rotation_degrees.y - deg_before) > 0.01:
		print("TEST FAIL C: 开门循环播放")
		quit(1)
		return
	print("TEST C: PASS")

	# ============ 测试 D：制作名单 ============
	t = 0.0
	while t < 6.0:
		if bool(ui.credits_started):
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	print("TEST D: credits_started=%s 淡黑=%.2f 名单层可见=%s" % [str(ui.credits_started), (ui._fade as ColorRect).color.a, str(ui._credits_box.visible)])
	if not bool(ui.credits_started) or not ui._credits_box.visible or (ui._fade as ColorRect).color.a < 0.9:
		print("TEST FAIL D: 制作名单未在淡黑后出现")
		quit(1)
		return
	var amb := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient"))
	print("TEST D: 环境音总线=%.1fdB（应 ≤-50 淡出）" % amb)
	if amb > -50.0:
		print("TEST FAIL D: 环境音未淡出")
		quit(1)
		return
	var expected := [
		"《乡间小巷》", "导演 / 编剧 / 策划 / 测试", "晓圣baby",
		"程序与技术实现 / 场景与美术 / 声音设计", "Deepseek V4 Flash正式版",
		"使用工具", "Godot 4.7", "Blender", "感谢游玩",
	]
	var labels: Array = ui._credit_labels
	var ok := labels.size() == expected.size()
	if ok:
		for i in expected.size():
			if labels[i].text != expected[i]:
				ok = false
				break
	if not ok:
		print("TEST FAIL D: 制作名单内容不符（%d 行）" % labels.size())
		quit(1)
		return
	# 名单结束后才显示返回标题/退出游戏
	t = 0.0
	var buttons_visible := false
	while t < 14.0:
		if bool(ui._end_buttons.visible) and (ui._end_buttons as Control).modulate.a > 0.5:
			buttons_visible = true
			break
		await create_timer(0.2, true).timeout
		t += 0.2
	print("TEST D: 名单 9 行精确匹配=%s 结束按钮可见=%s" % [str(ok), str(buttons_visible)])
	if not buttons_visible:
		print("TEST FAIL D: 制作名单结束后未显示返回标题/退出游戏")
		quit(1)
		return
	# 返回标题 → credits 重置；再次开始不残留
	current_scene = main
	var back_btn: Button = null
	for b in ui._end_buttons.find_children("*", "Button", true, false):
		if b.text == "返 回 标 题":
			back_btn = b as Button
			break
	back_btn.pressed.emit()
	await create_timer(1.2, true).timeout
	var new_main: Node = get_root().get_node_or_null("Main")
	var new_ui: Node = new_main.get("ui") if new_main != null else null
	var reset_ok: bool = new_ui != null and not bool(new_ui.credits_started) \
		and not (new_ui._credits_box as Control).visible
	print("TEST D: 返回标题后新场景 credits_started=%s Credits 层可见=%s（应 false/false）" % [str(new_ui.credits_started if new_ui else "?"), str((new_ui._credits_box as Control).visible if new_ui else "?")])
	if not reset_ok:
		print("TEST FAIL D: 返回标题后制作名单未重置")
		quit(1)
		return
	# 再次开始新游戏：credits 保持隐藏
	(new_ui as Node)._start_game()
	await create_timer(0.5, true).timeout
	print("TEST D: 再次开始后 credits_started=%s（应 false，不残留）" % str(new_ui.credits_started))
	if bool(new_ui.credits_started) or (new_ui._credits_box as Control).visible:
		print("TEST FAIL D: 再次开始新游戏残留制作名单")
		quit(1)
		return
	print("TEST D: PASS")

	print("FINAL DOOR/ENDING TEST: ALL PASS")
	quit(0)
