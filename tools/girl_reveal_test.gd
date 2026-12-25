extends SceneTree
## 最终阶段验证（headless）：A 院门未开门口无提示 / 开门后不触发（须敲门）/
## B 门口 [E] 敲门（HouseDoorInteractArea）+ 房屋灯光亮起 /
## C 剪影出现（GirlSilhouette，位置/朝向）+ girl_revealed 仅一次 / D 台词播放（GirlVoicePlayer，响度配置）/
## E 暂停恢复不重复 / F 重复敲门不重复 / G 空资源安全跳过 / H 默认音频资源。
## 运行：godot --headless --path <project> --script res://tools/girl_reveal_test.gd

var main: Node
var gr: Node
var world: Node
var door: Node3D
var area: Node3D
var revealed_count := 0    # 类成员（lambda 捕获按值，局部变量不生效）
var finished_count := 0
var finished2 := 0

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
		S.call("set_locale", "zh_CN")   # 提示断言为中文：测试确定性
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	gr = main.girl_reveal
	world = main.world
	door = world.special_door as Node3D
	area = world.special_door_interact_area as Node3D
	var player: Node3D = main.player
	# 探针音频（测试管道；正式资源由 @export 提供）——三句各自独立，逐句播放+字幕
	gr.dialogue_line1_stream = _make_probe(0.8)
	gr.dialogue_line2_stream = _make_probe(0.8)
	gr.dialogue_line3_stream = _make_probe(0.8)
	# 玩家到红灯笼户门口（院内，距交互区 1.2~2.0m）
	player.global_position = door.global_position + Vector3(-1.8, 0.1, 0)
	main.storm.set("state", 2)
	gr.girl_revealed.connect(func() -> void: revealed_count += 1)
	gr.dialogue_finished.connect(func() -> void: finished_count += 1)

	# ---- 测试 A：院门未开时门口无敲门提示；开门后不触发（须敲门）----
	print("GIRL A: 院门未开时门口提示=\"%s\"（应空，不显示敲门）" % area.get_prompt())
	if area.get_prompt() != "":
		print("GIRL FAIL A: 院门未开已显示敲门提示")
		quit(1)
		return
	print("GIRL A: 木门不属于 interactable 组=%s（应 true，E 无法直接开门）" % (not door.is_in_group("interactable")))
	if door.is_in_group("interactable"):
		print("GIRL FAIL A: 木门仍在 interactable 组，可能被 E 直接开门")
		quit(1)
		return
	main.vase_throw.set("courtyard_gate_opened", true)   # 与真实开门一致：先置状态再发信号
	main.vase_throw.courtyard_gate_opened_signal.emit()
	await create_timer(3.0, true).timeout
	print("GIRL A: 开门后无触发 girl_revealed=%d（应 0，须敲门）" % revealed_count)
	if revealed_count != 0 or world.special_house.find_child("GirlSilhouette", true, false) != null:
		print("GIRL FAIL A: 开门即触发，违反'须敲门'")
		quit(1)
		return

	# ---- 测试 B：院门开后门口提示 [E] 敲门 → 敲门 → 房屋灯光亮起 ----
	print("GIRL B: 门口提示=\"%s\"（应 [E] 敲门）" % area.get_prompt())
	if area.get_prompt() != "[E] Knock":
		print("GIRL FAIL B: 门口提示错误")
		quit(1)
		return
	area.interact()   # 模拟玩家按 E（敲门交互区）
	var t := 0.0
	while t < 1.5:
		if gr.get_node_or_null("KnockAudioPlayer") != null and (gr.get_node_or_null("KnockAudioPlayer") as AudioStreamPlayer3D).playing:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	if gr.get_node_or_null("KnockAudioPlayer") == null:
		print("GIRL FAIL B: 敲门声未播放")
		quit(1)
		return
	# 灯光在敲门声结束后约 0.8~1.2s 亮起：等待 house_lit（最长 3s）再断言
	t = 0.0
	while t < 3.0 and not bool(gr.get("house_lit")):
		await create_timer(0.05, true).timeout
		t += 0.05
	# 灯光亮起：所有窗户锁定 1.7 + 门口灯泡稳定
	var steady_ok := 0
	var flicker_light: Node = null
	for c in world.special_house.get_children():
		if c.get("steady_level") != null and float(c.get("steady_level")) == 1.7:
			steady_ok += 1
		if c.get("broken") != null and bool(c.get("broken")):
			flicker_light = c
	print("GIRL B: 敲门声播放中 窗户锁定=%d 个（应 4） 门口灯泡仍在闪=%s（应 false）" % [steady_ok, str(flicker_light != null)])
	if steady_ok != 4 or flicker_light != null:
		print("GIRL FAIL B: 房屋灯光未正确亮起")
		quit(1)
		return
	# 敲门后提示立即消失 + 门洞无门板（伪门已删，E 永远无法开门）
	print("GIRL B: 敲门后提示=\"%s\"（应空） 门洞门轴节点=%s（应 null，伪门已删）" % [area.get_prompt(), door.get("_pivot")])
	if area.get_prompt() != "" or door.get("_pivot") != null:
		print("GIRL FAIL B: 敲门后提示未消失或门轴仍存在")
		quit(1)
		return

	# ---- 测试 C：剪影出现 + girl_revealed 仅一次 ----
	t = 0.0
	while t < 5.0:
		if revealed_count >= 1:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	if revealed_count < 1:
		print("GIRL FAIL C: 剪影未显现（girl_revealed 未发出）")
		quit(1)
		return
	var sil: Node3D = world.special_house.find_child("GirlSilhouette", true, false) as Node3D
	if sil == null:
		print("GIRL FAIL C: 未找到 GirlSilhouette 节点")
		quit(1)
		return
	var win: Node3D = world.special_window
	var dist: float = sil.global_position.distance_to(win.global_position)
	var rot_ok: bool = absf(rad_to_deg(sil.rotation.y)) > 85.0 and absf(rad_to_deg(sil.rotation.y)) < 95.0
	# 剪影底边贴近窗户下沿：QuadMesh 半高 0.55，底边 = 中心 Y - 0.55（应≈0.95+0.03=0.98）
	var bottom: float = sil.global_position.y - 0.55
	var bottom_ok: bool = bottom > 0.93 and bottom < 1.03
	# 头顶仍完整在窗洞内（窗洞 1.15~2.45；头顶 = 中心 Y + 0.385）
	var head_top: float = sil.global_position.y + 0.385
	var head_ok: bool = head_top > 1.4 and head_top < 2.45
	print("GIRL C: 剪影已显现 距窗=%.2fm 朝向=%.1f° 底边y=%.2f（应≈0.98，贴近窗下沿） 头顶y=%.2f（应在窗洞内）" % [dist, rad_to_deg(sil.rotation.y), bottom, head_top])
	if dist > 0.3 or not rot_ok or not bottom_ok or not head_ok:
		print("GIRL FAIL C: 剪影位置/朝向/底边高度错误")
		quit(1)
		return

	# ---- 测试 D：最终台词播放（GirlVoicePlayer，窗前，响度配置达标）----
	var p: AudioStreamPlayer3D = null
	t = 0.0
	while t < 2.5:
		p = gr.get_node_or_null("GirlVoicePlayer") as AudioStreamPlayer3D
		if p != null and p.playing:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	if p == null or not p.playing:
		print("GIRL FAIL D: 台词未播放")
		quit(1)
		return
	var voice_dist: float = p.global_position.distance_to(win.global_position)
	print("GIRL D: 台词播放中 声源距窗=%.2fm 音量=%.1fdB（应≥8 显著可闻） unit=%s" % [voice_dist, p.volume_db, str(p.unit_size)])
	if voice_dist > 0.3 or p.volume_db < 8.0 or p.unit_size < 9.0:
		print("GIRL FAIL D: 声源不在窗前或音量配置过低")
		quit(1)
		return

	# ---- 测试 E：暂停/恢复不重复 ----
	paused = true
	await create_timer(1.0, true).timeout
	paused = false
	await create_timer(1.0, true).timeout
	print("GIRL E: 暂停恢复后 girl_revealed=%d（应 1）" % revealed_count)
	if revealed_count != 1:
		print("GIRL FAIL E: 暂停恢复后重复显影")
		quit(1)
		return

	# ---- 测试 F：重复敲门不重复 ----
	area.interact()
	area.interact()
	await create_timer(0.5, true).timeout
	print("GIRL F: 重复敲门后 girl_revealed=%d（应 1）" % revealed_count)
	if revealed_count != 1:
		print("GIRL FAIL F: 重复显影")
		quit(1)
		return

	# ---- 测试 G：空资源安全跳过（新实例，不崩溃；按配置后备时长等待后 dialogue_finished
	# 发出，绝不提前开门）----
	var gr2: Node = (load("res://scripts/girl_reveal_event.gd") as GDScript).new()
	gr2.name = "GirlRevealTest2"
	gr2.setup(main)
	gr2.dialogue_line1_stream = null   # 显式清空三句资源，验证空资源安全跳过路径
	gr2.dialogue_line2_stream = null
	gr2.dialogue_line3_stream = null
	main.add_child(gr2)
	gr2.dialogue_finished.connect(func() -> void: finished2 += 1)
	area.interact()   # 敲门交互区已被 gr2 接管
	# 后备等待 = (1.2+2.5+2.5) 台词 + 3×0.15 保留 + 1.5s + 1.0s 句间停顿 ≈ 9.15s；最长等 13s
	t = 0.0
	while t < 13.0:
		if finished2 >= 1:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("GIRL G: 空资源跳过 dialogue_finished=%d（应 1） 无崩溃" % finished2)
	if finished2 != 1:
		print("GIRL FAIL G: 空资源未安全跳过")
		quit(1)
		return

	# ---- 测试 H：默认正式音频资源已加载（三句独立；1.78s / 4.41s / 3.70s）----
	var gr3: Node = (load("res://scripts/girl_reveal_event.gd") as GDScript).new()
	gr3.name = "GirlRevealTest3"
	gr3.setup(main)
	main.add_child(gr3)
	var dl1: float = gr3.dialogue_line1_stream.get_length()
	var dl2: float = gr3.dialogue_line2_stream.get_length()
	var dl3: float = gr3.dialogue_line3_stream.get_length()
	print("GIRL H: 默认三句台词资源已加载（时长 %.2f / %.2f / %.2fs）" % [dl1, dl2, dl3])
	if dl1 < 1.0 or dl2 < 3.0 or dl3 < 3.0:
		print("GIRL FAIL H: 默认资源未加载或过短")
		quit(1)
		return

	print("GIRL TEST: ALL PASS")
	quit(0)
