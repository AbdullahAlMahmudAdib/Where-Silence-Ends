extends SceneTree
## 游戏场景 UI 验证（headless）——标题画面已迁往独立主界面 ui/main_menu.tscn：
## A 游戏场景加载后无标题覆盖层（ui._title 不存在）、直接开始新一局
##   （input_enabled=true）、credits_started=false、Credits 层隐藏
## A2 结局制作名单内容在 start_credits 后逐行精确匹配（9 行含《乡间小巷》）且只启动一次
## B 暂停菜单按钮（继续/返回标题/退出）
## C 暂停"返回标题"→ 切回独立主界面（MainMenu）：暂停解除、游戏场景卸载、
##   主菜单无 Credits、默认焦点在"开始游戏"
## 运行：godot --headless --path <project> --script res://tools/ui_title_test.gd

var main: Node

func _initialize() -> void:
	var S: Node = root.get_node("Settings")
	if S != null:
		S.call("set_locale", "zh_CN")   # 暂停按钮断言为中文：测试确定性
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout

	# ---- 测试 A：游戏场景无标题覆盖层、直接开始、不显示制作名单 ----
	var ui: Node = main.ui
	var has_title := ui.get("_title") != null
	print("UI A: 无标题覆盖层=%s credits_started=%s Credits 层可见=%s 玩家可输入=%s（应 true/false/false/true）" % [str(not has_title), str(ui.credits_started), str((ui._credits_box as Control).visible), str(bool(main.player.get("input_enabled")))])
	if has_title or bool(ui.credits_started) or (ui._credits_box as Control).visible:
		print("UI FAIL A: 游戏场景仍含标题覆盖层或显示制作名单")
		quit(1)
		return
	if not bool(main.player.get("input_enabled")):
		print("UI FAIL A: 游戏场景未直接开始（玩家不可输入）")
		quit(1)
		return
	print("UI A: 新一局直接开始，无标题覆盖层，无制作名单 PASS")

	# ---- 测试 A2：结局制作名单内容（start_credits 后 9 行精确匹配）----
	ui.start_credits()
	var credits: Array = ui._credit_labels
	var expected := [
		"Where Silence Ends",
		"Director / Writer / Designer / QA",
		"Xiaoshengbaby",
		"Programming & Technical Implementation / Environment & Art / Sound Design",
		"Deepseek V4 Flash Official Release",
		"Tools",
		"Godot 4.8",
		"Blender",
		"Linux Port & Development",
		"Adib Mahmud",
		"Thank You for Playing",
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
	print("UI A2: 制作名单 9 行文字精确匹配 PASS（含 Where Silence Ends）")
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

	# ---- 测试 B：暂停菜单三按钮 ----
	ui.toggle_pause()
	await create_timer(0.3, true).timeout
	var buttons: Array = []
	for b in ui._pause_panel.find_children("*", "Button", true, false):
		buttons.append(b.text)
	var want := ["Resume", "Return to Title", "Quit"]
	print("UI B: 暂停按钮=%s" % [str(buttons)])
	if buttons.size() != 3 or buttons[0] != want[0] or buttons[1] != want[1] or buttons[2] != want[2]:
		print("UI FAIL B: 暂停按钮缺失或顺序错误")
		quit(1)
		return

	# ---- 测试 C：返回标题按钮 → 切回独立主界面（credits 重置、暂停解除）----
	ui.toggle_pause()   # 先恢复，再模拟暂停中点击
	await create_timer(0.3, true).timeout
	current_scene = main
	var btn: Button = null
	for b in ui._pause_panel.find_children("*", "Button", true, false):
		if b.text == "Return to Title":
			btn = b as Button
			break
	paused = true
	btn.pressed.emit()
	await create_timer(1.2, true).timeout
	var menu: Node = get_root().get_node_or_null("MainMenu")
	var game_gone: bool = get_root().get_node_or_null("Main") == null
	var paused_after := paused
	print("UI C: 暂停解除=%s 当前场景=MainMenu=%s 游戏场景已卸载=%s（应 true/true/true）" % [str(not paused_after), str(menu != null), str(game_gone)])
	if paused_after or menu == null or not game_gone:
		print("UI FAIL C: 返回标题未切回主界面或暂停未解除")
		quit(1)
		return
	# 主界面无 Credits；默认焦点回到"开始游戏"
	if not menu.find_children("*Credits*", "", true, false).is_empty():
		print("UI FAIL C: 主界面含 Credits 节点")
		quit(1)
		return
	if not (menu._menu_buttons[0] as Button).has_focus():
		print("UI FAIL C: 主界面默认焦点不在'开始游戏'")
		quit(1)
		return
	print("UI C: 返回标题切回主界面（无名单残留、焦点在开始游戏） PASS")

	print("UI TITLE TEST: ALL PASS")
	quit(0)
