extends SceneTree
## 临时三段视觉测试（验证后删除）：同一位置 静止 10s → 步行 10s → 阵风 10s。
## 运行：godot --path <project> --script res://tools/storm_v2_test.gd
## 玩家直接观看窗口；每段各截一张图用于记录；结束后等待用户视觉检查。

var main: Node
var storm: Node
var player: Node3D
var _fps_sum := 0.0
var _fps_n := 0

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_sample_fps)
	_run()

func _sample_fps() -> void:
	if storm != null and storm.get("state") == 2 and storm.get("_rain_level") > 0.9:
		_fps_sum += Engine.get_frames_per_second()
		_fps_n += 1

## 观赏位：望向红灯笼屋（三段共用同一位置）
func _set_view() -> void:
	player.global_position = Vector3(-2.0, 0.1, 26.0)
	player.look_at(Vector3(10.0, 2.0, -6.0), Vector3.UP)

func _shot(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("SAVED " + path)

func _print_acceptance() -> void:
	var v2: Node = storm.get("_rain_visual")
	print("v2 children: " + str(v2.get_children().map(func(c): return c.name)))
	for c in v2.get_children():
		if c is GPUParticles3D:
			print("  %s local_coords=%s amount=%d amount_ratio=%.2f emitting=%s" % [c.name, c.local_coords, c.amount, c.amount_ratio, c.emitting])
	var legacy := storm.get_node_or_null("RainVisual_Legacy")
	if legacy != null:
		print("legacy node kept: %s (main emitting=%s, splash emitting=%s) —— 可随时重新启用" % [legacy.name, storm.get("_rain_emitter").emitting, storm.get("_splash_emitter").emitting])

func _run() -> void:
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	player = main.player
	storm = main.storm

	# 触发断电 → 雷暴，等待暴雨满开
	player.global_position = Vector3(0, 0.1, 40.0)
	var t := 0.0
	while t < 30.0:
		if storm.get("_rain_level") > 0.95:
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	_print_acceptance()

	# 段 1：静止 10 秒
	_set_view()
	print("SEG1 静止 10s 开始")
	await create_timer(5.0, true).timeout
	await _shot("res://tools/v2_seg1_still.png")
	await create_timer(5.0, true).timeout
	print("SEG1 结束")

	# 段 2：向前步行 10 秒（同出发点，向 -z 走，约 3.6 m/s）
	_set_view()
	print("SEG2 步行 10s 开始")
	var walk := 0.0
	var shot2 := false
	while walk < 10.0:
		player.global_position.z -= 3.6 / 60.0
		if not shot2 and walk >= 5.0:
			shot2 = true
			await _shot("res://tools/v2_seg2_walk.png")
		await create_timer(1.0 / 60.0, true).timeout
		walk += 1.0 / 60.0
	print("SEG2 结束")

	# 段 3：一次阵风期间 10 秒（回到同一位置，等 gust 峰）
	_set_view()
	print("SEG3 等待阵风（gust>0.55）…")
	t = 0.0
	while t < 120.0:
		if main.wind.gust_level() > 0.55:
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	print("SEG3 阵风 10s 开始 gust=%.2f" % main.wind.gust_level())
	var g3 := 0.0
	var shot3 := false
	while g3 < 10.0:
		if not shot3 and main.wind.gust_level() > 0.6:
			shot3 = true
			await _shot("res://tools/v2_seg3_gust.png")
		await create_timer(1.0 / 60.0, true).timeout
		g3 += 1.0 / 60.0
	print("SEG3 结束")

	print("FPS_RAIN=%.1f" % (_fps_sum / maxf(_fps_n, 1)))
	print("V2 TEST DONE —— 请进行视觉检查")
	quit(0)
