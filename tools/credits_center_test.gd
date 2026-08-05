extends SceneTree
## 制作名单水平居中验证（headless）——只测居中，不改任何游戏代码：
## 在 1280×720 / 1920×1080 / 2560×1440 / 3840×2160 四种分辨率、
## zh_CN / en 两种语言下分别测量（每个组合用独立 SubViewport 强制视口尺寸，
## 避免 headless 下 root 窗口尺寸被限制）：
##   text_error    = 文字块中心.x - 视口水平中心.x
##   buttons_error = 按钮块中心.x - 视口水平中心.x
##   axis_error    = 文字块中心.x - 按钮块中心.x
## 验收：三者绝对值均 <= 2px（文字块/按钮块都以真实屏幕水平中心为轴）。
## 同时打印英文最长职务行实际宽度，确认不越界、不拉偏。
## 运行：godot --headless --path <project> --script res://tools/credits_center_test.gd

const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const LOCALES := ["zh_CN", "en"]
const TOLERANCE := 2.0

func _initialize() -> void:
	var S: Node = root.get_node("Settings")
	if S != null:
		S.call("set_locale", "zh_CN")
	var any_fail := false
	for loc in LOCALES:
		if S != null:
			S.call("set_locale", loc)
		print("=== 语言 %s ===" % loc)
		for res in RESOLUTIONS:
			var sv := SubViewport.new()
			sv.size = res
			sv.own_world_3d = false
			root.add_child(sv)
			var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
			sv.add_child(main)
			await create_timer(1.0, true).timeout   # 世界/UI 构建完成
			var ui: Node = main.ui
			ui.start_credits()
			await create_timer(0.3, true).timeout   # 初始布局完成
			var vp_size: Vector2 = ui.get_viewport().get_visible_rect().size
			var viewport_center_x: float = vp_size.x * 0.5
			var text_block: Control = ui._credits_vbox
			var buttons_block: Control = ui._end_buttons
			var text_center: float = text_block.get_global_rect().get_center().x
			var buttons_center: float = buttons_block.get_global_rect().get_center().x
			var text_error: float = text_center - viewport_center_x
			var buttons_error: float = buttons_center - viewport_center_x
			var axis_error: float = text_center - buttons_center
			# 英文职务行实际宽度（拆两行后取最宽一行）
			var max_role_w := 0.0
			for i in ui._credit_labels.size():
				var t: String = str(ui._credit_labels[i].text)
				if t.contains("Programming") or t.contains("Technical"):
					max_role_w = maxf(max_role_w, (ui._credit_labels[i] as Control).size.x)
			print("[%d×%d] vp=%.0f×%.0f text_c=%.1f buttons_c=%.1f text_error=%+.2f buttons_error=%+.2f axis_error=%+.2f 角色行宽=%.1f" \
				% [res.x, res.y, vp_size.x, vp_size.y, text_center, buttons_center, text_error, buttons_error, axis_error, max_role_w])
			if absf(text_error) > TOLERANCE or absf(buttons_error) > TOLERANCE or absf(axis_error) > TOLERANCE:
				any_fail = true
			# 按钮文字（返回标题 / 退出游戏）——每个语言测一次即可
			if res == RESOLUTIONS[0]:
				var btn_texts: Array = []
				for b in buttons_block.find_children("*", "Button", true, false):
					btn_texts.append(b.text)
				print("  按钮=%s" % [str(btn_texts)])
			sv.queue_free()
			await create_timer(0.2, true).timeout   # SubViewport 释放后再起下一个

	if any_fail:
		print("CREDITS CENTER TEST: FAIL（存在超出 ±%dpx 的居中误差）" % int(TOLERANCE))
		quit(1)
	else:
		print("CREDITS CENTER TEST: ALL PASS（全部分辨率/语言：文字块与按钮块均居中，误差 <= ±%dpx）" % int(TOLERANCE))
		quit(0)
