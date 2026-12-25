extends SceneTree
func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	await process_frame
	var ui: Node = main.ui
	var prompt: Control = ui.get("_prompt")
	print("ANCHOR: 提示 anchors l=%s t=%s 偏移=%s,%s size=%s" % [prompt.anchor_left, prompt.anchor_top, prompt.offset_left, prompt.offset_top, prompt.size])
	print("ANCHOR: 提示 global=%s rect=%s" % [prompt.global_position, prompt.get_global_rect()])
	var li: Control = (load("res://scripts/letter_ui.gd")).new()
	var layer := CanvasLayer.new()
	get_root().add_child(layer)
	layer.add_child(li)
	li.setup(main.vase_throw, main.player)
	li.open()
	await process_frame
	var paper: Control = li.get("_paper")
	print("ANCHOR: 纸条面板 anchors l=%s t=%s 偏移=%s,%s size=%s" % [paper.anchor_left, paper.anchor_top, paper.offset_left, paper.offset_top, paper.size])
	print("ANCHOR: 纸条 global=%s rect=%s" % [paper.global_position, paper.get_global_rect()])
	var vp: Viewport = get_root()
	print("ANCHOR: content_scale_size=%s mode=%s aspect=%s" % [vp.content_scale_size, vp.content_scale_mode, vp.content_scale_aspect])
	# 断言（Phase 4 强化）：锚点/偏移/尺寸/画布尺寸不符必须失败
	var fails := 0
	if prompt == null or paper == null:
		fails += 1
		print("ANCHOR FAIL: prompt/paper 节点缺失")
	else:
		if not is_equal_approx(prompt.anchor_left, 0.5) or not is_equal_approx(prompt.anchor_top, 0.5) \
				or absf(prompt.offset_left + 350.0) > 1.0 or absf(prompt.offset_top - 300.0) > 1.0 \
				or prompt.size.distance_to(Vector2(700, 50)) > 1.0:
			fails += 1
			print("ANCHOR FAIL: 提示锚点/偏移/尺寸不符")
		if not is_equal_approx(paper.anchor_left, 0.0) or not is_equal_approx(paper.anchor_top, 0.0) \
				or absf(paper.offset_left - 680.0) > 1.0 or absf(paper.offset_top - 260.0) > 1.0 \
				or paper.size.distance_to(Vector2(560, 560)) > 1.0:
			fails += 1
			print("ANCHOR FAIL: 纸条面板锚点/偏移/尺寸不符")
	if vp.content_scale_size != Vector2i(1920, 1080):
		fails += 1
		print("ANCHOR FAIL: content_scale_size=%s（应 1920x1080）" % vp.content_scale_size)
	if fails > 0:
		print("UI ANCHOR CHECK FAIL (%d 项)" % fails)
		quit(1)
		return
	print("ANCHOR PASS")
	quit(0)
