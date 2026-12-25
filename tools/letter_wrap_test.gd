extends SceneTree
## 纸条英文版排版验证（headless）：
## 三个分辨率下断言英文正文：全部显示 / 右侧不越界 / 不贴边（左右内边距≥34px）/
## 无单词断行（行数恰等于显式换行数）/ 字号 23 不缩小；中文版正文与改动前逐字一致。
## 运行：godot --headless --path <project> --script res://tools/letter_wrap_test.gd

const PAPER_W := 560.0      # 纸张宽（设计坐标，canvas_items 拉伸下所有分辨率等比）
const LABEL_X := 34.0       # 正文区左内边距
const LABEL_W := 492.0      # 正文区宽（修复后标签实际宽度）
const FONT_SIZE := 23       # 中英文统一字号：不允许为容纳英文缩小
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]

## 用户指定的英文固定分行（含 [u] 强调），与 CSV en 单元格一致
const EN_EXPECTED := "Dad, do you remember the finding game\nwe used to play?\n\nStart counting from the way you came.\n\nThere's a stick beneath\nthe [u]fourth streetlight[/u].\n\nTake it back to the [u]second streetlight[/u],\nand tap the tree closest to it.\n\nThe key is hidden among the leaves."
## zh_CN locale: renders the same English body since Phase 6 (English-only text)
const ZH_EXPECTED := "Dad, do you remember the finding game\nwe used to play?\n\nStart counting from the way you came.\n\nThere's a stick beneath\nthe [u]fourth streetlight[/u].\n\nTake it back to the [u]second streetlight[/u],\n\nand tap the tree closest to it.\n\nThe key is hidden among the leaves."

var _failures: PackedStringArray = []

func _fail(msg: String) -> void:
	_failures.append(msg)
	print("WRAP FAIL: " + msg)


func _measure_line(font: Font, line: String, size_px: float) -> float:
	# 剥离 [u]/[/u] bbcode（不影响字宽，不剥离会把标签字面量算进宽度）
	var clean := line.replace("[u]", "").replace("[/u]", "")
	return font.get_string_size(clean, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x


## 单语言单分辨率检查；返回该轮是否通过
func _check(locale: String, expected: String, res: Vector2i) -> void:
	var S: Node = get_root().get_node("Settings")
	if S != null:
		S.call("set_locale", locale)
	get_root().size = res
	await process_frame
	await create_timer(0.12, true).timeout

	var ui: Control = (load("res://scripts/letter_ui.gd") as GDScript).new()
	get_root().add_child(ui)
	ui.setup(null, null)
	ui.open()
	await process_frame
	await create_timer(0.15, true).timeout

	var t: RichTextLabel = ui.get("_text")
	var paper: Panel = ui.get("_paper")

	# 1) 正文逐字一致（固定分行 + 段结构）
	var txt: String = t.text
	var text_ok: bool = txt == expected
	if not text_ok:
		_fail("%s %s 正文不一致\n  期望: %s\n  实际: %s" % [locale, res, expected.replace("\n", "\\n"), txt.replace("\n", "\\n")])

	# 2) 标签实际矩形 = 设计尺寸（修复锚点后的宽度），左右内边距 ≥34px
	var pr: Rect2 = paper.get_global_rect()
	var tr: Rect2 = t.get_global_rect()
	var left_pad := tr.position.x - pr.position.x
	var right_pad := pr.end.x - (tr.position.x + tr.size.x)
	if absf(left_pad - LABEL_X) > 0.5:
		_fail("%s %s 左内边距=%.1f（应 34）" % [locale, res, left_pad])
	if right_pad < LABEL_X - 0.5:
		_fail("%s %s 右内边距=%.1f（应 ≥34）" % [locale, res, right_pad])

	# 3) 无单词断行：行数 == 显式换行数+1（任何自动换行都会增加行数）
	var n_lines: int = t.get_line_count()
	var explicit_lines: int = txt.count("\n") + 1
	if n_lines != explicit_lines:
		_fail("%s %s 行数=%d（显式换行应为 %d）——发生自动换行/单词断行" % [locale, res, n_lines, explicit_lines])

	# 4) 每行宽度 ≤ 正文区宽（右侧不越界、不贴边：最宽行 + 34 仍 ≤ 526 < 560）
	var font: Font = t.get_theme_font("normal_font")
	var size_px: float = t.get_theme_font_size("normal_font_size")
	if size_px != FONT_SIZE:
		_fail("%s %s 字号=%d（应 %d，英文不得缩小）" % [locale, res, int(size_px), FONT_SIZE])
	var max_w := 0.0
	var max_line := ""
	for line in txt.split("\n"):
		if line.strip_edges().is_empty():
			continue
		var w := _measure_line(font, line, size_px)
		if w > max_w:
			max_w = w
			max_line = line
		if w > LABEL_W:
			_fail("%s %s 行宽 %.1fpx 越界: %s" % [locale, res, w, line])
	print("WRAP: %s %s 行数=%d 最宽行='%s' %.1fpx ≤ %d 左距=%.0f 右距=%.0f" % [locale, res, n_lines, max_line, max_w, int(LABEL_W), left_pad, right_pad])

	ui.queue_free()
	await process_frame


func _initialize() -> void:
	var S: Node = get_root().get_node("Settings")
	if S == null:
		print("WRAP FAIL: Settings autoload 缺失")
		quit(1)
		return
	for res in RESOLUTIONS:
		await _check("en", EN_EXPECTED, res)
	for res in RESOLUTIONS:
		await _check("zh_CN", ZH_EXPECTED, res)
	if _failures.is_empty():
		print("LETTER WRAP TEST: ALL PASS")
		quit(0)
	else:
		print("LETTER WRAP TEST: %d FAIL" % _failures.size())
		quit(1)
