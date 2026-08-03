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
	quit(0)
