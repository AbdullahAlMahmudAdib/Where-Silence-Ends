extends SceneTree
## 探针（临时）：转储英文纸条翻译实际内容 + 用真实字体测量目标分行每行宽度。
## 运行：godot --headless --path <project> --script res://tools/_letter_measure.gd

func _measure(font: Font, text: String, size_px: float) -> Vector2:
	var s: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px)
	return s

func _initialize() -> void:
	# 1) 转储 en 翻译实际内容（P4 单元格有异常引号，确认导入结果）
	var res: Translation = load("res://localization/game_text.en.translation")
	TranslationServer.add_translation(res)
	print("== en 翻译转储 ==")
	for i in range(1, 7):
		var key := "NOTE_BODY_P%d" % i
		var v: String = TranslationServer.translate(key)
		print("%s = %s" % [key, v.replace("\n", "\\n")])

	# 2) 目标英文固定分行（用户指定）
	var target := [
		"Dad, do you remember the finding game",
		"we used to play?",
		"Start counting from the way you came.",
		"There's a stick beneath",
		"the fourth streetlight.",
		"Take it back to the second streetlight,",
		"and tap the tree closest to it.",
		"The key is hidden among the leaves.",
	]
	# 3) 当前 CSV 英文（未分行，每段一行）——验证用户反馈的越界
	var current := [
		"Dad, do you remember the finding game we used to play?",
		"Start counting from the way you came.",
		"There's a stick beneath the fourth streetlight.",
		"Take it back to the second streetlight,",
		"and tap the tree closest to it.",
		"The key is hidden among the leaves.",
	]

	# 与 letter_ui.gd 相同的字体链
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["KaiTi", "楷体", "SimSun", "Songti SC", "Microsoft YaHei"])
	var font := FontVariation.new()
	font.base_font = sf
	font.variation_embolden = 0.2

	print("== 可用宽 = 492px（Label 尺寸）==")
	for size_px in [23, 21, 20]:
		print("-- 字号 %dpx --" % size_px)
		var max_w := 0.0
		for line in target:
			var w: float = _measure(font, line, size_px).x
			max_w = maxf(max_w, w)
			print("  目标行 %-46s %6.1fpx %s" % [line, w, "<=" if w <= 492.0 else ">> 越界!"])
		print("  目标分行最宽 %.1fpx（可用 492，推荐余量 ≤480）" % max_w)
	print("-- 当前未分行（23px）--")
	for line in current:
		var w: float = _measure(font, line, 23).x
		print("  现状行 %-56s %6.1fpx %s" % [line, w, "<=" if w <= 492.0 else ">> 越界!"])

	# 4) 实际 UI 几何：实例化 LetterUI，转储标签实际矩形/内容高度/行数
	var ui: Control = (load("res://scripts/letter_ui.gd") as GDScript).new()
	get_root().add_child(ui)
	ui.setup(null, null)
	ui.open()   # 不锁玩家（controller/player 均为 null，open 空安全）
	await process_frame
	await create_timer(0.15, true).timeout
	var t: RichTextLabel = ui.get("_text")
	var paper: Panel = ui.get("_paper")
	var btn: Button = ui.get("_close_btn")
	print("== 实际几何（设计分辨率 1920×1080）==")
	print("paper rect=%s size=%s" % [paper.get_global_rect(), paper.size])
	print("text  rect=%s size=%s anchors=%s" % [t.get_global_rect(), t.size, t.get_anchor(SIDE_RIGHT)])
	print("btn   rect=%s size=%s" % [btn.get_global_rect(), btn.size])
	print("text  line_count=%d content_height=%d" % [t.get_line_count(), t.get_content_height()])
	print("en 正文=%s" % t.text.replace("\n", "\\n"))
	quit(0)
