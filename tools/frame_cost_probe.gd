extends SceneTree
## 定位：分阶段构建期间"帧成本"来源（headless 下逐系统测量帧间隔）
## 运行：godot --headless --path <project> --script res://tools/frame_cost_probe.gd

var _frames: Array = []

func _process(_delta: float) -> bool:
	_frames.append(Time.get_ticks_usec())
	return false

func _initialize() -> void:
	var MainScript := load("res://scripts/main.gd")
	var main := Node3D.new()
	main.set_script(MainScript)
	root.add_child(main)   # 先入树（_setup_environment 需要 viewport）
	main.call("_sync_ready")
	await create_timer(0.1, true).timeout

	var measure := func(label: String) -> void:
		_frames.clear()
		await create_timer(0.3, true).timeout   # ~18 帧
		var gaps: Array = []
		for i in range(1, _frames.size()):
			gaps.append(float(_frames[i] - _frames[i - 1]) / 1000.0)
		gaps.sort()
		var n := gaps.size()
		print("FRAME %-16s 中位=%.1fms 平均=%.1fms 最大=%.1fms (n=%d)" % [label, gaps[n / 2], gaps.reduce(func(a, b): return a + b, 0.0) / n, gaps[n - 1], n])

	await measure.call("世界(无系统)")
	var player: Node = main.get("player")
	main.add_child(player)
	await measure.call("+player")

	var wind: Node = load("res://scripts/wind.gd").new()
	main.add_child(wind)
	await measure.call("+wind")

	var ambience: Node = load("res://scripts/ambience.gd").new()
	ambience.call("setup", main)
	main.add_child(ambience)
	await measure.call("+ambience")

	var storm: Node = load("res://scripts/storm.gd").new()
	storm.call("setup", main)
	main.add_child(storm)
	await measure.call("+storm")
	quit(0)
