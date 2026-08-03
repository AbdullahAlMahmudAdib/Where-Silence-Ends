extends SceneTree
## 风暴时序验证：先打雷再下雨（前兆远雷必须早于暴雨开始）。
## 运行：godot --headless --path <project> --script res://tools/storm_order_check.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.ui._start_game()
	var player: Node3D = main.player
	var storm: Node = main.storm
	player.global_position = Vector3(0, 0.1, 40.0)
	var t := 0.0
	var thunder_t := -1.0   # 第一声雷（前兆远雷）时刻
	var rain_t := -1.0      # 暴雨开始（雨势过半）时刻
	var flash_t := -1.0     # 首道闪电时刻
	while t < 60.0:
		if thunder_t < 0.0 and int(storm.get("stats")["thunders"]) > 0:
			thunder_t = t
		if rain_t < 0.0 and float(storm.get("_rain_level")) > 0.5:
			rain_t = t
		if flash_t < 0.0 and int(storm.get("stats")["flashes"]) > 0:
			flash_t = t
		if rain_t >= 0.0 and thunder_t >= 0.0:
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	print("STORM ORDER: 首雷 T=%.1fs  暴雨 T=%.1fs  首闪 T=%.1fs" % [thunder_t, rain_t, flash_t])
	var ok: bool = thunder_t >= 0.0 and rain_t > thunder_t
	if ok and flash_t > thunder_t:
		print("STORM ORDER: PASS（前兆远雷先于暴雨与闪电）")
	else:
		print("STORM ORDER: FAIL（雷 %s 雨 %s）" % [str(thunder_t), str(rain_t)])
		quit(1)
	print("STORM ORDER CHECK DONE")
	quit(0)
