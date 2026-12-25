extends SceneTree
## 最终门洞 + 制作名单全链路验证（headless）：
## A 新游戏启动：开始页无制作名单、主菜单正常
## B 门洞交互：院门未开不能隔墙敲门 → 开门后院内对准真门显示 [E] 敲门（真实射线；
##   门板中心/上半部/下半部均解析）→ 门前无可见网格（黄色平面已删）→
##   移开视线提示消失 → 按 E 只敲门、门洞无伪门板（伪门已删）
## C 最终结局：三句台词（探针）播完 → final_dialogue_finished → 等约 0.8s →
##   淡黑开始（真门为 GLB 内建网格非独立对象，无开门动画）→ 制作名单
## D 制作名单：淡黑 + 环境音淡出 → 制作名单出现一次 → 结束按钮 →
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
	var S: Node = root.get_node("Settings")
	if S != null:
		S.call("set_locale", "zh_CN")   # 提示/名单断言为中文：测试确定性
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	ui = main.ui
	world = main.world
	gr = main.girl_reveal
	door = world.special_door as Node3D
	area = world.special_door_interact_area as Node3D
	player = main.player as Node3D
	gr.dialogue_line1_stream = _make_probe(0.8)
	gr.dialogue_line2_stream = _make_probe(0.8)
	gr.dialogue_line3_stream = _make_probe(0.8)
	ui._start_game()          # 进入游戏（input_enabled=true）
	await create_timer(0.5, true).timeout

	# ============ 测试 A：新游戏启动 ============
	# 标题覆盖层已迁往独立主界面：游戏场景直接开始、无标题节点、无制作名单
	var has_title := ui.get("_title") != null
	var credits_visible: bool = (ui._credits_box as Control).visible
	print("TEST A: 无标题覆盖层=%s Credits 层可见=%s credits_started=%s（应 true/false/false）" % [str(not has_title), str(credits_visible), str(ui.credits_started)])
	if has_title or credits_visible or bool(ui.credits_started):
		print("TEST FAIL A: 新游戏显示标题覆盖层或播放了制作名单")
		quit(1)
		return
	print("TEST A: PASS（新游戏直接开始，无标题覆盖层，无制作名单）")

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
	if ui._prompt.text != "[E] Knock" or ui._prompt.modulate.a < 0.5:
		print("TEST FAIL B2: 对准门未显示 [E] 敲门（射线被遮挡或条件不满足）")
		quit(1)
		return
	# B2b 对准真门门板（GLB 内建木门，墙面处）上/中/下三处：都解析为敲门提示
	# （真实墙面在 house.x-4.25；门板 1.5×2.3，中心 y=1.15）
	var house: Node3D = world.get("special_house") as Node3D
	var panel_x: float = house.global_position.x - 4.31
	var cam2: Camera3D = player.get("camera")
	var aims := {"上半部": Vector3(panel_x, 2.0, -2.0), "中心": Vector3(panel_x, 1.15, -2.0), "下半部": Vector3(panel_x, 0.5, -2.0)}
	var aim_ok := true
	for k in aims.keys():
		player.rotation.y = atan2(-(aims[k].x - cam2.global_position.x), -(aims[k].z - cam2.global_position.z))
		player.head.rotation.x = asin((aims[k].y - cam2.global_position.y) / cam2.global_position.distance_to(aims[k]))
		await create_timer(0.15, true).timeout
		var h2 = player.get("ray").get_collider()
		var hit_ok: bool = h2 != null and h2.is_in_group("interactable")
		var prompt_ok: bool = ui._prompt.text == "[E] Knock"
		print("TEST B2b: 对准真门%s → hit=%s interactable=%s 提示=\"%s\"（应 true/[E] 敲门）" % [k, h2.name if h2 else "无", str(hit_ok), ui._prompt.text])
		if not hit_ok or not prompt_ok:
			aim_ok = false
	# B2c 门前无可见网格（黄色暖光平面已删）；真门碰撞与交互区贴合门面
	var door_meshes := door.find_children("*", "MeshInstance3D", true, false).size()
	# 交互区距门根（门局部 +z 朝玩家；世界 x 偏移取负号还原）
	var area_face_z: float = -(area.global_position - door.global_position).x
	var panel_front: float = area_face_z + 0.05   # 交互区薄盒 0.1：玩家侧 = 中心 + 0.05
	print("TEST B2c: 门前可见网格数=%d（应 0） 交互区中心距门根=%.3f（玩家侧应在门板前 0.03~0.08m）" % [door_meshes, area_face_z])
	if door_meshes != 0 or panel_front < 0.16 or panel_front > 0.21:
		print("TEST FAIL B2c: 门前仍有可见网格或交互区未贴合门面")
		quit(1)
		return
	if not aim_ok:
		print("TEST FAIL B2b: 对准真门门板未显示 [E] 敲门")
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
	# B4 按 E → 只敲门；门洞无门板可开（程序化门框/门板已删除）
	player.rotation.y = -PI / 2.0
	await create_timer(0.3, true).timeout
	player._do_interact()   # 模拟真实按 E
	var t := 0.0
	while t < 1.5:
		if gr.get_node_or_null("KnockAudioPlayer") != null:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	var knock_played: bool = gr.get_node_or_null("KnockAudioPlayer") != null
	await create_timer(0.6, true).timeout
	var fake_panel: Node3D = door.find_child("DoorPanel", true, false)
	var fake_pivot: Node3D = door.find_child("HouseDoorPivot", true, false)
	print("TEST B4: 敲门声播放=%s 提示=\"%s\"（应空） 门洞无门板=%s 无门轴=%s（应 true/true，伪门已删）" % [str(knock_played), area.get_prompt(), str(fake_panel == null), str(fake_pivot == null)])
	if not knock_played or area.get_prompt() != "" or fake_panel != null or fake_pivot != null:
		print("TEST FAIL B4: E 未走敲门流程/提示未隐藏/伪门节点仍存在")
		quit(1)
		return
	print("TEST B: PASS")

	# ============ 测试 C：最终结局（严格时序，门洞无开门动画） ============
	# C1 剪影出现（挂 special_house 下，全树递归查找）
	t = 0.0
	while t < 6.0:
		if main.find_child("GirlSilhouette", true, false) != null:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("TEST C1: 剪影出现=%s（应 true）" % str(main.find_child("GirlSilhouette", true, false) != null))
	if main.find_child("GirlSilhouette", true, false) == null:
		print("TEST FAIL C1: 剪影未出现")
		quit(1)
		return
	# C2 台词播放中尚未进入结局（淡黑未开始）
	t = 0.0
	while t < 4.0:
		var vp: AudioStreamPlayer3D = main.find_child("GirlVoicePlayer", true, false) as AudioStreamPlayer3D
		if vp != null and vp.playing:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("TEST C2: 台词播放中 淡黑=%.3f（应 ≈0）" % (ui._fade as ColorRect).color.a)
	if (ui._fade as ColorRect).color.a > 0.05:
		print("TEST FAIL C2: 台词播放期间已提前进入结局")
		quit(1)
		return
	# C2b 暂停恢复不跳过台词直接结局：台词播放中暂停 0.3s → 恢复 → 淡黑仍未开始
	paused = true
	await create_timer(0.3, true).timeout
	paused = false
	await create_timer(0.2, true).timeout
	print("TEST C2b: 暂停恢复后 淡黑=%.3f（应 ≈0，未跳过台词）" % (ui._fade as ColorRect).color.a)
	if (ui._fade as ColorRect).color.a > 0.05:
		print("TEST FAIL C2b: 暂停恢复后已进入结局（跳过台词）")
		quit(1)
		return
	# C3 台词真实播放完成 → final_dialogue_finished=true 瞬间淡黑未开始（再等约 0.8s）
	t = 0.0
	while t < 8.0:
		if bool(gr.final_dialogue_finished):
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("TEST C3: final_dialogue_finished=%s 时淡黑=%.3f（应 true/≈0，0.8s 后才进入结局）" % [str(gr.final_dialogue_finished), (ui._fade as ColorRect).color.a])
	if not bool(gr.final_dialogue_finished) or (ui._fade as ColorRect).color.a > 0.05:
		print("TEST FAIL C3: 台词结束瞬间已淡黑（未等约 0.8s）")
		quit(1)
		return
	# C4 停顿约 0.8s 后淡黑才开始（fade alpha 上升）
	var fin_ms: int = Time.get_ticks_msec()
	t = 0.0
	var fade_ms: int = -1
	while t < 4.0:
		if (ui._fade as ColorRect).color.a > 0.05:
			fade_ms = Time.get_ticks_msec()
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	var fade_delay := (fade_ms - fin_ms) / 1000.0 if fade_ms > 0 else -1.0
	print("TEST C4: 台词结束后 %.2fs 淡黑开始（应 ≥0.6）" % fade_delay)
	if fade_delay < 0.6:
		print("TEST FAIL C4: 台词结束后未等待约 0.8s 就进入结局")
		quit(1)
		return
	# C5 门洞无任何可见网格（黄色暖光平面已删，伪门板已删）：
	# door 下无 MeshInstance3D，只有碰撞（洞口封堵 + 真门碰撞 + 交互区）
	var door_meshes_c5 := door.find_children("*", "MeshInstance3D", true, false).size()
	var colliders := door.find_children("*", "CollisionShape3D", true, false).size()
	print("TEST C5: 门洞可见网格=%d（应 0） 碰撞体=%d（应 ≥1 洞口封堵）" % [door_meshes_c5, colliders])
	if door_meshes_c5 != 0 or colliders < 1:
		print("TEST FAIL C5: 门洞残留可见网格或洞口无封堵碰撞")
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
		"Where Silence Ends", "Director / Writer / Designer / QA", "Xiaoshengbaby",
		"Programming & Technical Implementation / Environment & Art / Sound Design", "Deepseek V4 Flash Official Release",
		"Tools", "Godot 4.8", "Blender", "Linux Port & Development", "Adib Mahmud", "Thank You for Playing",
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
	# 返回标题 → 切回独立主界面（菜单无 Credits 概念）；再次开始不残留
	current_scene = main
	var back_btn: Button = null
	for b in ui._end_buttons.find_children("*", "Button", true, false):
		if b.text == "Return to Title":
			back_btn = b as Button
			break
	back_btn.pressed.emit()
	await create_timer(1.2, true).timeout
	var menu: Node = get_root().get_node_or_null("MainMenu")
	var game_gone: bool = get_root().get_node_or_null("Main") == null
	print("TEST D: 返回标题后当前场景=MainMenu=%s 游戏场景已卸载=%s（应 true/true）" % [str(menu != null), str(game_gone)])
	if menu == null or not game_gone:
		print("TEST FAIL D: 返回标题未切回独立主界面")
		quit(1)
		return
	# 从主界面再次开始新游戏：credits 不残留。
	# 分阶段初始化中 ui 在末段阶段（约第 20 阶段）才赋值，须等 Main 出现且 ui 就绪
	current_scene = menu
	menu._on_start_pressed()
	var new_main: Node = null
	var wt := 0.0
	while wt < 60.0:
		await create_timer(0.2, true).timeout
		wt += 0.2
		new_main = get_root().get_node_or_null("Main")
		if new_main != null and new_main.get("ui") != null:
			break
	var new_ui: Node = new_main.get("ui") if new_main != null else null
	var reset_ok: bool = new_ui != null and not bool(new_ui.credits_started) \
		and not (new_ui._credits_box as Control).visible
	print("TEST D: 再次开始后新场景 credits_started=%s Credits 层可见=%s（应 false/false）" % [str(new_ui.credits_started if new_ui else "?"), str((new_ui._credits_box as Control).visible if new_ui else "?")])
	if not reset_ok:
		print("TEST FAIL D: 再次开始新游戏残留制作名单")
		quit(1)
		return
	print("TEST D: PASS")

	print("FINAL DOOR/ENDING TEST: ALL PASS")
	quit(0)
