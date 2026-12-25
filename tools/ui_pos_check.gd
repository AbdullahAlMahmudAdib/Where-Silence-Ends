extends SceneTree
func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	await process_frame
	var vp: Viewport = get_root()
	print("UI: 视口尺寸=%s" % vp.get_visible_rect().size)
	var ui: Node = main.ui
	var prompt: Control = ui.get("_prompt")
	print("UI: 提示 global_position=%s size=%s（中心应≈960,540）" % [prompt.global_position, prompt.size])
	var pause: Control = ui.get("_pause_panel")
	print("UI: 暂停面板 anchors=%s size=%s" % [pause.get_anchor(SIDE_LEFT), pause.size])
	# 纸条 UI 测试
	var vt: Node = main.vase_throw
	# 直接触发纸条出现（缩短流程：手动创建）
	var li: Control = null
	var letter_ui := load("res://scripts/letter_ui.gd")
	var layer := CanvasLayer.new()
	get_root().add_child(layer)
	li = letter_ui.new()
	layer.add_child(li)
	li.setup(vt, main.player)
	li.open()
	await process_frame
	var paper: Control = li.get("_paper")
	print("UI: 纸条面板 global_position=%s size=%s（应居中 680,260 附近）" % [paper.global_position, paper.size])
	li.close()
	# 断言（Phase 4 强化）：视口/提示位置/暂停锚点/纸条位置不符必须失败
	var fails := 0
	if vp.get_visible_rect().size.distance_to(Vector2(1920, 1080)) > 1.0:
		fails += 1
		print("UI FAIL: 视口尺寸=%s（应 1920x1080）" % vp.get_visible_rect().size)
	if prompt == null or prompt.global_position.distance_to(Vector2(260.5, 826.5)) > 2.0:
		fails += 1
		print("UI FAIL: 提示位置=%s（应 ≈(260.5,826.5)）" % (prompt.global_position if prompt else "null"))
	if pause == null or not is_equal_approx(pause.get_anchor(SIDE_LEFT), 0.0):
		fails += 1
		print("UI FAIL: 暂停面板锚点缺失/非 0")
	if paper == null or paper.global_position.distance_to(Vector2(680, 260)) > 2.0 \
			or paper.size.distance_to(Vector2(560, 560)) > 1.0:
		fails += 1
		print("UI FAIL: 纸条位置/尺寸不符")
	if fails > 0:
		print("UI POS CHECK FAIL (%d 项)" % fails)
		quit(1)
		return
	print("UI POS PASS")
	quit(0)
