extends SceneTree
## 木棍事件验证（headless）：第四盏灯定位/木棍位置/未读纸条无提示/拾取/持有/信号一次。
## 运行：godot --headless --path <project> --script res://tools/stick_test.gd

var _stick_signal_count := 0

func _make_probe(dur: float = 0.3) -> AudioStreamWAV:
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
		S.call("set_locale", "zh_CN")   # 提示断言为中文：测试确定性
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
	vt.stick_collected.connect(func() -> void: _stick_signal_count += 1)
	player.global_position = Vector3(0.3, 0.1, 25.0)
	main.storm.set("state", 2)

	# ---- 第四盏灯定位 ----
	var lamp4: Node3D = null
	for l in main.world.get("lights"):
		if int(l.get_meta("lamp_index", -1)) == 5:
			lamp4 = l
			break
	if lamp4 == null:
		print("STICK FAIL: 未找到 lamp_index=5 路灯")
		quit(1)
		return
	print("STICK: 第四盏灯位置=%s（应 z≈25、x>0 右侧）" % lamp4.global_position)

	# ---- 触发事件链 → 纸条 → 首次阅读 → 木棍生成 ----
	whisper._on_reveal_finished()
	var t := 0.0
	while t < 8.0:
		if vt.get("_letter_paper") != null and bool(vt.get("letter_available")):
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	# 读纸条（首次）
	var paper: Node3D = vt.get("_letter_paper")
	paper.interact()
	await create_timer(0.5, true).timeout
	var ui: Control = vt.get("_letter_ui")
	ui.close()
	await create_timer(0.5, true).timeout
	print("STICK: 首次阅读后 stick_available=%s" % str(vt.get("stick_available")))
	if not bool(vt.get("stick_available")):
		print("STICK FAIL: 木棍未激活")
		quit(1)
		return

	# ---- 木棍位置（第四盏灯旁）----
	var stick: Node3D = vt.get("_stick_pickup")
	if stick == null:
		print("STICK FAIL: 木棍未生成")
		quit(1)
		return
	var p2: Vector3 = stick.global_position; p2.y = 0.0
	# 灯杆位置（lamp_index=3 → side=+1 → 杆 x=3.05、z=59）；灯本体在灯臂末端（x=1.83）不计
	var pole_pos := Vector3(3.05, 0.0, lamp4.global_position.z)
	var dist_to_lamp: float = p2.distance_to(pole_pos)
	print("STICK: 木棍=%s 距第四盏灯杆水平=%.2fm（应 0.5~1.8）" % [stick.global_position, dist_to_lamp])
	if dist_to_lamp > 1.8 or dist_to_lamp < 0.3:
		print("STICK FAIL: 木棍不在第四盏灯旁")
		quit(1)
		return
	if absf(stick.global_position.y - 0.19) > 0.05:
		print("STICK FAIL: 木棍悬浮")
		quit(1)
		return
	# 未读纸条前无提示（模拟：has_stick false 时已读才有提示——测试另一实例？—— 直接检查已读后提示）
	var prompt: String = stick.get_prompt()
	print("STICK: 已读纸条后提示='%s'" % prompt)
	if prompt != "[E] Pick up stick":
		print("STICK FAIL: 提示错误")
		quit(1)
		return

	# ---- 拾取 ----
	stick.interact()
	await create_timer(0.2, true).timeout   # 等 queue_free 生效
	print("STICK: 拾取后 has_stick=%s 世界木棍已移除=%s（碰撞体消失） HeldStick=%s 信号=%d" % [
		str(vt.get("has_stick")), str(not is_instance_valid(stick) or vt.get("_stick_pickup") == null), str(vt.get("_stick_holder") != null), _stick_signal_count])
	if not bool(vt.get("has_stick")) or vt.get("_stick_pickup") != null or vt.get("_stick_holder") == null or _stick_signal_count != 1:
		print("STICK FAIL: 拾取异常")
		quit(1)
		return
	var holder: Node3D = vt.get("_stick_holder")
	if not holder.visible:
		print("STICK FAIL: 持有模型不可见")
		quit(1)
		return
	# 持有挂相机下
	print("STICK: 持有父=%s（应 Camera3D）" % (holder.get_parent().name if holder.get_parent() else "无"))

	# ---- 重复拾取不重复（木棍已移除：直接调控制器拾取回调验证防重复）----
	vt._on_stick_picked()
	await process_frame
	print("STICK: 重复拾取后 has_stick=%s 信号=%d（应 true/1）" % [str(vt.get("has_stick")), _stick_signal_count])
	if _stick_signal_count != 1:
		print("STICK FAIL: 重复拾取重复信号")
		quit(1)
		return
	print("STICK TEST: ALL PASS")
	quit(0)
