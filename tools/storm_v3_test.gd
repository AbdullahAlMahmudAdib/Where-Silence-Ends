extends SceneTree
## 临时五段视觉测试（第三轮雨视觉，验证后删除）：
## A 静止 10s / B 向前步行 10s / C 转身+横向移动 10s / D 一次完整阵风 10s / E 一次闪电。
## 同一机位 (-2, 0.1, 26) 望向红灯笼屋。运行：godot --path <project> --script res://tools/storm_v3_test.gd

var main: Node
var storm: Node
var player: Node3D
var _fps_sum := 0.0
var _fps_n := 0
var _fps_before := 0.0

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_sample_fps)
	_run()

func _sample_fps() -> void:
	if storm == null:
		return
	var st: int = storm.get("state")
	if st == 0:
		_fps_before = Engine.get_frames_per_second()
	elif st == 2 and storm.get("_rain_level") > 0.9:
		_fps_sum += Engine.get_frames_per_second()
		_fps_n += 1

func _shot(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("SAVED " + path)

func _set_view() -> void:
	player.global_position = Vector3(-2.0, 0.1, 26.0)
	player.look_at(Vector3(10.0, 2.0, -6.0), Vector3.UP)

func _dump_params() -> void:
	var v2: Node = storm.get("_rain_visual")
	print("== v2 节点结构 ==")
	for c in v2.get_children():
		if c is GPUParticles3D:
			var pm: ParticleProcessMaterial = c.process_material
			print("  %s amount=%d life=%.2f vel=%.0f-%.0f local_coords=%s ratio=%.2f spread=%.1f box=%s scale3d=%s~%s" % [
				c.name, c.amount, c.lifetime, pm.initial_velocity_min, pm.initial_velocity_max,
				c.local_coords, c.amount_ratio, pm.spread, pm.emission_box_extents, pm.scale_3d_min, pm.scale_3d_max])
			var mat: StandardMaterial3D = c.material_override
			print("     mat alpha=%.3f color=%s vertex_color=%s tex=%s" % [mat.albedo_color.a, mat.albedo_color, mat.vertex_color_use_as_albedo, mat.albedo_texture.resource_name if mat.albedo_texture else "none"])
	var legacy := storm.get_node_or_null("RainVisual_Legacy")
	print("== RainVisual_Legacy 存在=%s emitting=%s ==" % [legacy != null, storm.get("_rain_emitter").emitting])

func _run() -> void:
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	player = main.player
	storm = main.storm

	# 触发断电 → 雷暴
	player.global_position = Vector3(0, 0.1, 40.0)
	var t := 0.0
	while t < 30.0:
		if storm.get("_rain_level") > 0.95:
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	_dump_params()

	# A：静止 10 秒
	_set_view()
	print("SEG_A 静止 10s")
	await create_timer(5.0, true).timeout
	await _shot("res://tools/v3_segA_still.png")
	await create_timer(5.0, true).timeout

	# B：向前步行 10 秒（同出发点向 -z，约 3.6 m/s）
	_set_view()
	print("SEG_B 步行 10s")
	var walk := 0.0
	var shot_b := false
	while walk < 10.0:
		player.global_position.z -= 3.6 / 60.0
		if not shot_b and walk >= 5.0:
			shot_b = true
			await _shot("res://tools/v3_segB_walk.png")
		await create_timer(1.0 / 60.0, true).timeout
		walk += 1.0 / 60.0

	# C：转身 + 横向移动 10 秒
	_set_view()
	print("SEG_C 转身横移 10s")
	var yaw0 := player.rotation.y
	var c3 := 0.0
	var shot_c := false
	while c3 < 10.0:
		player.rotation.y = yaw0 + sin(c3 * 0.5) * 1.2      # 缓慢左右转身
		player.global_position.x = -2.0 + sin(c3 * 0.9) * 2.5   # 横向移动
		if not shot_c and c3 >= 5.0:
			shot_c = true
			await _shot("res://tools/v3_segC_turn.png")
		await create_timer(1.0 / 60.0, true).timeout
		c3 += 1.0 / 60.0

	# D：一次完整阵风 10 秒
	_set_view()
	print("SEG_D 等阵风（gust>0.55）…")
	t = 0.0
	while t < 120.0:
		if main.wind.gust_level() > 0.55:
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	print("SEG_D 阵风 10s gust=%.2f" % main.wind.gust_level())
	var g4 := 0.0
	var shot_d := false
	while g4 < 10.0:
		if not shot_d and main.wind.gust_level() > 0.6:
			shot_d = true
			await _shot("res://tools/v3_segD_gust.png")
		await create_timer(1.0 / 60.0, true).timeout
		g4 += 1.0 / 60.0

	# E：一次闪电（轮询 _flash 抓拍 + 记录材质透明度）
	_set_view()
	print("SEG_E 等闪电…")
	t = 0.0
	var caught := false
	while t < 60.0:
		var fl: float = storm.get("_flash")
		if fl > 0.5 and not caught:
			caught = true
			var v2: Node = storm.get("_rain_visual")
			var mid_a: float = v2.get_node("Rain_Mid").material_override.albedo_color.a
			var near_a: float = v2.get_node("Rain_Near").material_override.albedo_color.a
			await _shot("res://tools/v3_segE_flash.png")
			print("FLASH 时材质 alpha: mid=%.3f near=%.3f flash=%.2f（非纯白=颜色仍为蓝灰）" % [mid_a, near_a, fl])
			break
		await create_timer(0.01, true).timeout
		t += 0.01
	if not caught:
		print("SEG_E 未抓到闪电（60s 超时）")

	print("FPS_BEFORE=%.1f FPS_RAIN=%.1f" % [_fps_before, _fps_sum / maxf(_fps_n, 1)])
	print("V3 TEST DONE —— 停止，等待用户视觉检查")
	quit(0)
