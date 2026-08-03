extends SceneTree
## 空资源验证：未配置 daughter_whisper_stream 时，事件触发应安全跳过播放并输出警告（不崩溃、不播放）。
## 运行：godot --headless --path <project> --script res://tools/father_whisper_nostream_check.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var fw: Node = main.father_whisper
	var play_count := 0
	fw.whisper_played.connect(func() -> void: play_count += 1)
	fw.daughter_whisper_stream = null   # 显式清空资源，验证空资源安全跳过路径
	# 模拟：风暴 active + 佛影消失信号（stream 为 null）
	main.storm.set("state", 2)
	fw._on_reveal_finished()
	await create_timer(2.0, true).timeout
	print("NOSTREAM: 触发后播放次数=%d（应 0） triggered=%s" % [play_count, str(fw.get("daughter_whisper_triggered"))])
	if play_count != 0 or not bool(fw.get("daughter_whisper_triggered")):
		print("NOSTREAM FAIL")
		quit(1)
	print("NOSTREAM: PASS（安全跳过，事件已置位不再重复）")
	quit(0)
