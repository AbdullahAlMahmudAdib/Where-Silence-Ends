extends SceneTree
## 标题画面/制作名单/暂停按钮验证（headless）：
## A 开始页不显示制作名单（Credits 不在标题下、credits_started=false）/
##   制作名单内容在结局 start_credits 后逐行精确匹配（9 行含《乡间小巷》）/
## B 进入游戏后暂停菜单按钮（继续/返回标题/退出）/
## C 返回标题按钮：重载场景回标题画面（状态重置，credits 隐藏）。
## 运行：godot --headless --path <project> --script res://tools/ui_title_test.gd

var main: Node

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout

	# ---- 测试 A：开始页不显示制作名单（启动即播放 bug 回归）----
	var ui: Node = main.ui
	var title: Control = ui._title
	var has_credits_in_title := false
	for c in title.find_children("*", "VBoxContainer", true, false):
		if c.name == "Credits":
			has_credits_in_title = true
	print("UI A: 标题下含 Credits 节点=%s（应 false） credits_started=%s（应 false）" % [str(has_credits_in_title), str(ui.credits_started)])
	if has_credits_in_title or bool(ui.credits_started):
		print("UI FAIL A: 开始页仍显示/播放制作名单")
		quit(1)
		return
	if ui._credits_box != null and ui._credits_box.visible:
		print("UI FAIL A: 结局 Credits 层初始可见")
		quit(1)
		return
	var title_text: String = ui._title_label.text
	if title_text != "乡间小巷":
		print("UI FAIL A: 标题文字=%q" % title_text)
		quit(1)
		return
	print("UI A: 标题《%s》正常，开始页无制作名单 PASS" % title_text)

	# ---- 测试 A2：结局制作名单内容（start_credits 后 9 行精确匹配）----
	ui.start_credits()
	var credits: Array = ui._credit_labels
	var expected := [
		"《乡间小巷》",
		"导演 / 编剧 / 策划 / 测试",
		"晓圣baby",
		"程序与技术实现 / 场景与美术 / 声音设计",
		"Deepseek V4 Flash正式版",
		"使用工具",
		"Godot 4.7",
		"Blender",
		"感谢游玩",
	]
	var ok := credits.size() == expected.size()
	if ok:
		for i in expected.size():
			var t: String = credits[i].text
			if t != expected[i]:
				print("UI FAIL A2: 第%d行名单文字不符: 期望=%q 实际=%q" % [i + 1, expected[i], t])
				ok = false
				break
	if not ok:
		print("UI FAIL A2: 制作名单行数=%d（应 9）" % credits.size())
		quit(1)
		return
	print("UI A2: 制作名单 9 行文字精确匹配 PASS（含《乡间小巷》）")
	# 结局层可见 + 不重复启动
	if not ui._credits_box.visible or not bool(ui.credits_started):
		print("UI FAIL A2: 结局 Credits 层未显示")
		quit(1)
		return
	ui.start_credits()   # 重复调用应无效果（只播放一次）
	await create_timer(0.2, true).timeout
	if ui._credit_labels.size() != expected.size():
		print("UI FAIL A2: start_credits 重复调用重复构建")
		quit(1)
		return
	print("UI A2: start_credits 仅启动一次 PASS")

	# ---- 测试 B：开始游戏 → 暂停菜单三按钮 ----
	ui._start_game()
	await create_timer(0.9, true).timeout
	ui.toggle_pause()
	await create_timer(0.3, true).timeout
	var buttons: Array = []
	for b in ui._pause_panel.find_children("*", "Button", true, false):
		buttons.append(b.text)
	var want := ["继 续 游 戏", "返 回 标 题", "退 出 游 戏"]
	print("UI B: 暂停按钮=%s" % buttons)
	if buttons.size() != 3 or buttons[0] != want[0] or buttons[1] != want[1] or buttons[2] != want[2]:
		print("UI FAIL B: 暂停按钮缺失或顺序错误")
		quit(1)
		return

	# ---- 测试 C：返回标题按钮 → 场景重载回标题画面（credits 重置）----
	ui.toggle_pause()   # 先恢复，再模拟暂停中点击
	await create_timer(0.3, true).timeout
	# 将测试场景设为 current_scene，使 reload_current_scene 可工作
	current_scene = main
	var btn: Button = null
	for b in ui._pause_panel.find_children("*", "Button", true, false):
		if b.text == "返 回 标 题":
			btn = b as Button
			break
	paused = true
	btn.pressed.emit()
	await create_timer(1.2, true).timeout
	var new_main: Node = get_root().get_node_or_null("Main")
	var paused_after := paused
	var new_ui: Node = new_main.get("ui") if new_main != null else null
	var credits_reset: bool = new_ui != null and not bool(new_ui.credits_started) \
		and not (new_ui._credits_box as Control).visible
	print("UI C: 重载后 paused=%s 新场景=%s 标题可见=%s credits 重置=%s" % [str(paused_after), str(new_main != null and new_main != main), str(new_main != null and not bool(new_ui._started)), str(credits_reset)])
	if paused_after or new_main == null or new_main == main or bool(new_ui._started) or not credits_reset:
		print("UI FAIL C: 返回标题未正常工作或 credits 未重置")
		quit(1)
		return
	print("UI TITLE TEST: ALL PASS")
	quit(0)
