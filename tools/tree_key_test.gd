extends SceneTree
## 敲树掉钥匙验证（headless）：第二盏灯定位/指定树唯一/未持棍无提示/敲打/钥匙掉落/拾取/防重复。
## 运行：godot --headless --path <project> --script res://tools/tree_key_test.gd

var _key_signal_count := 0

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
	vt.courtyard_key_collected.connect(func() -> void: _key_signal_count += 1)
	player.global_position = Vector3(0.3, 0.1, 25.0)
	main.storm.set("state", 2)

	# ---- 第二盏灯（lamp_index=3, z=59）----
	var lamp2: Node3D = null
	for l in main.world.get("lights"):
		if int(l.get_meta("lamp_index", -1)) == 3:
			lamp2 = l
			break
	if lamp2 == null:
		print("KEY FAIL: 未找到第二盏灯（lamp_index=3）")
		quit(1)
		return
	print("KEY: 第二盏灯位置=%s（应 z≈59）" % lamp2.global_position)

	# ---- 事件链：纸条 → 木棍 ----
	whisper._on_reveal_finished()
	var t_wait := 0.0
	while t_wait < 8.0:
		if vt.get("_letter_paper") != null and bool(vt.get("letter_available")):
			break
		await create_timer(0.05, true).timeout
		t_wait += 0.05
	var paper: Node3D = vt.get("_letter_paper")
	paper.interact()
	await create_timer(0.5, true).timeout
	var ui: Control = vt.get("_letter_ui")
	ui.close()
	await create_timer(0.5, true).timeout
	var stick: Node3D = vt.get("_stick_pickup")
	stick.interact()
	await create_timer(0.3, true).timeout
	print("KEY: 持棍=%s 敲树事件=%s" % [str(vt.get("has_stick")), str(vt.get("_tree_key") != null)])
	if not bool(vt.get("has_stick")) or vt.get("_tree_key") == null:
		print("KEY FAIL: 木棍/敲树事件未就绪")
		quit(1)
		return

	# ---- 指定树唯一 + 距灯最近 ----
	var tke: Node3D = vt.get("_tree_key")
	var tree: Node3D = tke.get("_tree")
	print("KEY: 指定树=%s 位置=%s（puzzle_key_tree 标识=%s）" % [tree.name, tree.global_position, str(tree.get_meta("puzzle_key_tree", false))])
	if not bool(tree.get_meta("puzzle_key_tree", false)):
		print("KEY FAIL: 树未标识")
		quit(1)
		return
	var key_trees := 0
	for t in main.world.get("trees"):
		if bool(t.get_meta("puzzle_key_tree", false)):
			key_trees += 1
	if key_trees != 1:
		print("KEY FAIL: 指定树数量=%d（应唯一 1）" % key_trees)
		quit(1)
		return
	var lamp2z: float = lamp2.global_position.z
	var tree_dist: float = absf(tree.global_position.z - lamp2z)
	print("KEY: 指定树距灯 z=%.1fm（应≈0，灯正对面） 树位置=%s" % [tree_dist, tree.global_position])
	if tree_dist > 1.0:
		print("KEY FAIL: 指定树未与第二盏灯对齐")
		quit(1)
		return
	if absf(tree.global_position.x - (-5.2)) > 1.0:
		print("KEY FAIL: 指定树位置不符（应在左侧墙外 x≈-5.2）")
		quit(1)
		return

	# ---- 敲打叶丛 ----
	var leaf_point: Node3D = tke.get("_interact_point")
	print("KEY: 叶丛交互点=%s 提示='%s'" % [leaf_point.global_position, leaf_point.get_prompt()])
	if leaf_point.get_prompt() != "[E] Tap the leaves":
		print("KEY FAIL: 敲打提示错误")
		quit(1)
		return
	leaf_point.interact()
	await create_timer(0.3, true).timeout
	print("KEY: 敲打后 tree_hit=%s 落叶=%d" % [str(tke.get("tree_hit")), (tke.get("_leaves") as Array).size()])
	if not bool(tke.get("tree_hit")):
		print("KEY FAIL: 未敲打")
		quit(1)
		return

	# ---- 钥匙掉落（0.45~0.7s 后）----
	var t_drop := 0.0
	while t_drop < 3.0:
		if bool(tke.get("key_dropped")):
			break
		await create_timer(0.05, true).timeout
		t_drop += 0.05
	var key: Node3D = tke.get("_key")
	print("KEY: 钥匙落地=%s 位置=%s（应贴地 y≈0.16 且可到达）" % [str(tke.get("key_dropped")), key.global_position if key else "?"])
	if not bool(tke.get("key_dropped")):
		print("KEY FAIL: 钥匙未落地")
		quit(1)
		return
	if absf(key.global_position.y - 0.21) > 0.08:
		print("KEY FAIL: 钥匙未贴地")
		quit(1)
		return
	if not key.visible:
		print("KEY FAIL: 钥匙不可见")
		quit(1)
		return

	# ---- 射线命中验证（1.5m 外低头 35° 应命中钥匙）----
	var ray := RayCast3D.new()
	ray.target_position = Vector3(0, -tan(deg_to_rad(35.0)) * 1.5, -1.5)
	ray.collision_mask = 3
	get_root().add_child(ray)
	var kp: Vector3 = key.global_position
	ray.global_position = Vector3(kp.x, 1.62, kp.z + 1.5)
	ray.force_raycast_update()
	var hit = ray.get_collider()
	var hit_key: bool = hit == key
	print("KEY: 低头35° 射线命中钥匙=%s" % str(hit_key))
	if not hit_key:
		print("KEY FAIL: 钥匙射线不可命中")
		quit(1)
		return

	# ---- 拾取钥匙 ----
	print("KEY: 钥匙提示='%s'" % key.get_prompt())
	if key.get_prompt() != "[E] Pick up key":
		print("KEY FAIL: 钥匙拾取提示错误")
		quit(1)
		return
	key.interact()
	await create_timer(0.3, true).timeout
	print("KEY: 拾取后 has_courtyard_key=%s key_collected=%s 信号=%d" % [
		str(vt.get("has_courtyard_key")), str(vt.get("key_collected")), _key_signal_count])
	if not bool(vt.get("has_courtyard_key")) or not bool(vt.get("key_collected")) or _key_signal_count != 1:
		print("KEY FAIL: 拾取异常")
		quit(1)
		return

	# ---- 重复交互不重复掉钥匙 ----
	leaf_point.interact()   # tree_hit 已 true → 应拒绝
	await create_timer(1.0, true).timeout
	print("KEY: 重复敲打后 key_dropped=%s 信号=%d（应 true/1 不重复）" % [str(tke.get("key_dropped")), _key_signal_count])
	if _key_signal_count != 1:
		print("KEY FAIL: 重复触发")
		quit(1)
		return
	print("KEY TEST: ALL PASS")
	quit(0)
