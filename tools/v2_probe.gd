extends SceneTree
## 临时探测：雷暴中雾参数、雨线倾斜 vs 阵风、发光灯笼等（验证后删除）

var main: Node
var storm: Node

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()

func _run() -> void:
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	storm = main.storm
	main.player.global_position = Vector3(0, 0.1, 40.0)   # 触发断电 → 雷暴
	# 等暴雨满开
	var t := 0.0
	while t < 30.0:
		if storm.get("_rain_level") > 0.95:
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	# 采样 20s 内的阵风-倾斜关系
	var v2: Node = storm.get("_rain_visual")
	var pm: ParticleProcessMaterial = v2.get_node("Rain_Mid").process_material
	var samples: Array = []
	t = 0.0
	while t < 20.0 and samples.size() < 40:
		var g: float = main.wind.gust_level()
		var tilt: float = absf(pm.direction.z)   # 水平分量大小（|z| 分量体现倾斜）
		samples.append([g, tilt])
		await create_timer(0.5, true).timeout
		t += 0.5
	var corr := 0.0
	var g_avg := 0.0
	var t_avg := 0.0
	for s in samples:
		g_avg += s[0]
		t_avg += s[1]
	g_avg /= samples.size()
	t_avg /= samples.size()
	var num := 0.0
	var dg := 0.0
	var dt := 0.0
	for s in samples:
		num += (s[0] - g_avg) * (s[1] - t_avg)
		dg += (s[0] - g_avg) * (s[0] - g_avg)
		dt += (s[1] - t_avg) * (s[1] - t_avg)
	corr = num / sqrt(dg * dt)
	var min_t: float = 999.0
	var max_t := 0.0
	for s in samples:
		min_t = minf(min_t, s[1])
		max_t = maxf(max_t, s[1])
	print("GUST_TILT_CORR=%.2f tilt_min=%.3f tilt_max=%.3f gust_min=%.2f gust_max=%.2f" % [corr, min_t, max_t, g_avg - 0.5, g_avg + 0.5])
	print("FOG density=%.4f height=%.4f light=%.3f color=%s" % [main.environment.fog_density, main.environment.fog_height_density, main.environment.fog_light_energy, main.environment.fog_light_color])
	quit(0)
