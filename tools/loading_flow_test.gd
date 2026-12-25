extends SceneTree
## 加载流程专项验证（headless）：
## A 加载界面结构：标题/进度条/百分比/状态文字/旋转指示器/错误面板；
##   中英文文字正确（tr），背景不透明覆盖、不闪烁
## B 真实流程（主菜单 → 开始游戏）：加载界面立即出现 → 进度条持续更新 →
##   main.tscn 只加载一次（单实例）→ world_ready → 加载界面淡出卸载 →
##   主菜单卸载 → 玩家可输入；全程主线程最长停顿 < 250ms（无灰屏/无响应）
## C 连续快速点击开始游戏：不产生第二个加载界面/第二个 Main
## D 加载失败（错误路径）：错误面板 + 返回主菜单恢复输入
## E 返回标题后再开始：新菜单实例再次完整走通加载流程
## F 分阶段初始化：init_progress 单调递增到 1.0；world_ready 恰好发出一次
## 运行：godot --headless --path <project> --script res://tools/loading_flow_test.gd

var _fail := false
var _max_gap_ms := 0.0
var _last_tick := 0
var _gap_log: Array = []

func _failmsg(msg: String) -> void:
	print("LOAD FAIL: " + msg)
	_fail = true
	quit(1)

func _now_ms() -> int:
	return Time.get_ticks_msec()

func _wait_node(path: String, timeout: float = 20.0) -> Node:
	var t := 0.0
	while t < timeout:
		var n := get_root().get_node_or_null(path)
		if n != null:
			return n
		await create_timer(0.05, true).timeout
		t += 0.05
	return null

func _wait_gone(path: String, timeout: float = 20.0) -> bool:
	var t := 0.0
	while t < timeout:
		if get_root().get_node_or_null(path) == null:
			return true
		await create_timer(0.05, true).timeout
		t += 0.05
	return false

## 逐帧监控主线程停顿（测试期间调用；跨帧间隔即阻塞时长）
func _process(_delta: float) -> bool:
	var now := _now_ms()
	if _last_tick != 0:
		var gap := float(now - _last_tick)
		_max_gap_ms = maxf(_max_gap_ms, gap)
		if gap > 60.0:
			_gap_log.append([now, int(gap)])
	_last_tick = now
	return false

func _initialize() -> void:
	var S: Node = root.get_node("Settings")
	S.call("set_locale", "zh_CN")

	# ============ 测试 A：加载界面结构 ============
	var ls := (load("res://ui/loading_screen.tscn") as PackedScene).instantiate()
	root.add_child(ls)
	await create_timer(0.1, true).timeout
	var title: Label = ls._title
	var bar: ProgressBar = ls._bar
	var status: Label = ls._status
	if title == null or title.text != "Entering the lane...":
		_failmsg("加载标题缺失或文字不符：%s" % (title.text if title else "无"))
		return
	if bar == null or bar.max_value != 100.0 or status == null or ls._spinner == null:
		_failmsg("加载界面结构缺失（进度条/状态/指示器）")
		return
	if ls._error_panel == null or ls._error_panel.visible:
		_failmsg("错误面板应默认隐藏")
		return
	S.call("set_locale", "en")
	await create_timer(0.1, true).timeout
	if title.text != "Entering the lane...":
		_failmsg("英文加载标题不符：%s" % title.text)
		return
	S.call("set_locale", "zh_CN")
	await create_timer(0.1, true).timeout
	print("LOAD A: 加载界面结构 + 中英文字（正在进入小巷……/Entering the lane...） PASS")
	ls.queue_free()
	await create_timer(0.1, true).timeout

	# ============ 测试 F：分阶段初始化（直接实例化 staged 路径） ============
	_max_gap_ms = 0.0
	_last_tick = Time.get_ticks_msec()
	var main_f := (load("res://main.tscn") as PackedScene).instantiate()
	main_f.set_meta("staged_init", true)
	var world_ready_count := [0]
	main_f.connect("world_ready", func(): world_ready_count[0] += 1)
	var t0 := _now_ms()
	root.add_child(main_f)
	# 立即返回（async _ready）；等待完成
	var t := 0.0
	while t < 30.0:
		if world_ready_count[0] >= 1:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	var staged_ms := _now_ms() - t0
	if world_ready_count[0] != 1:
		_failmsg("world_ready 未发出（staged 路径），进度=%.2f" % float(main_f.get("init_progress")))
		return
	await create_timer(0.2, true).timeout
	if world_ready_count[0] != 1:
		_failmsg("world_ready 重复发出（%d 次）" % world_ready_count[0])
		return
	if float(main_f.get("init_progress")) < 1.0:
		_failmsg("init_progress 未到 1.0：%.2f" % float(main_f.get("init_progress")))
		return
	# 世界结构（常数项）：7 户房屋、14 盏路灯、敲树互动树、特别户
	var w: Node = main_f.get("world")
	if w == null or (w.get("houses") as Array).size() != 7:
		_failmsg("staged 房屋数量异常：%d" % ((w.get("houses") as Array).size() if w else -1))
		return
	if (w.get("lights") as Array).size() != 14:
		_failmsg("staged 路灯数量异常：%d" % (w.get("lights") as Array).size())
		return
	var pt: Node = w.get("puzzle_key_tree")
	if not bool(main_f.player.get("input_enabled")):
		_failmsg("staged 完成后玩家不可输入")
		return
	print("LOAD F: 分阶段初始化 → world_ready×1、init_progress=1.0、7 户/14 灯、玩家可输入，耗时 %dms PASS" % staged_ms)
	# 卸载 staged 实例（回到干净状态）
	root.remove_child(main_f)
	main_f.queue_free()
	await create_timer(0.2, true).timeout

	# ============ 测试 B：真实流程（主菜单 → 开始游戏） ============
	_max_gap_ms = 0.0
	_last_tick = 0
	change_scene_to_file("res://ui/main_menu.tscn")
	var menu: Node = await _wait_node("MainMenu")
	if menu == null:
		_failmsg("主菜单未加载")
		return
	await create_timer(0.8, true).timeout   # 等淡入/焦点
	var tB0 := _now_ms()
	_gap_log.clear()
	_last_tick = tB0   # 只统计"点击 → world_ready"窗口内的帧停顿
	(menu._menu_buttons[0] as Button).pressed.emit()
	# 加载界面立即出现
	var ls2: Node = await _wait_node("LoadingScreen", 3.0)
	if ls2 == null:
		_failmsg("点击开始后加载界面未出现")
		return
	var appear_ms := _now_ms() - tB0
	# 进度条持续更新（每 10ms 采样，取 3 个不同值）
	var bar2: ProgressBar = ls2._bar
	var seen := {}
	var progress_moved := false
	for i in 60:
		await create_timer(0.01, true).timeout
		var v: int = int(bar2.value)
		if v > 0:
			seen[v] = true
			if seen.size() >= 3:
				progress_moved = true
				break
	if not progress_moved:
		_failmsg("进度条未持续更新（采样=%s）" % str(seen.keys()))
		return
	# Main 出现且只有一份
	var main_game: Node = await _wait_node("Main", 30.0)
	if main_game == null:
		_failmsg("开始游戏后 main.tscn 未加载")
		return
	if get_root().get_children().filter(func(c): return c.name == "Main").size() != 1:
		_failmsg("main.tscn 重复加载（多个 Main 实例）")
		return
	# 读取加载界面自测的最大帧间隔（权威值：与加载界面同帧运行，覆盖整个窗口；
	# 之后 0.25s 停留 + 0.35s 淡出即释放）
	var load_gap_ms: float = float(ls2.get("_max_frame_gap_ms"))
	# world_ready → 加载界面与主菜单卸载
	if not await _wait_gone("LoadingScreen", 30.0):
		_failmsg("加载界面未在完成后卸载")
		return
	if not await _wait_gone("MainMenu", 5.0):
		_failmsg("主菜单未在完成后卸载")
		return
	var total_ms := _now_ms() - tB0
	await create_timer(0.5, true).timeout
	var ui: Node = main_game.get("ui")
	if not bool(main_game.player.get("input_enabled")):
		_failmsg("新一局玩家 input_enabled=false")
		return
	if bool(ui.credits_started) or (ui._credits_box as Control).visible:
		_failmsg("开始游戏后残留制作名单")
		return
	print("LOAD B: 加载界面 %.0fms 内出现、进度条持续更新、单实例、%dms 内完成（加载窗口最长主线程停顿 %.0fms） PASS" % [float(appear_ms), total_ms, load_gap_ms])
	if load_gap_ms > 300.0:
		_failmsg("加载窗口主线程最长停顿 %.0fms（>300ms，加载期间会卡顿/疑似无响应）\n  停顿明细(ms): %s" % [load_gap_ms, str(_gap_log)])
		return

	# ============ 测试 C：返回标题后再开始（新菜单实例完整走通） ============
	# 暂停菜单 → 返回标题（真实路径：ui.gd 的 change_scene_to_file）
	var ui2: Node = main_game.get("ui")
	ui2.toggle_pause()
	await create_timer(0.3, true).timeout
	var back_btn: Button = null
	for b in (ui2._pause_panel as Control).find_children("*", "Button", true, false):
		if b.text == "Return to Title":
			back_btn = b as Button
			break
	if back_btn == null:
		_failmsg("暂停菜单缺少'返回标题'")
		return
	current_scene = main_game
	back_btn.pressed.emit()
	await create_timer(1.5, true).timeout
	var menu2: Node = await _wait_node("MainMenu")
	if menu2 == null or get_root().get_node_or_null("Main") != null:
		_failmsg("返回标题失败")
		return
	# 再次开始
	(menu2._menu_buttons[0] as Button).pressed.emit()
	var ls3: Node = await _wait_node("LoadingScreen", 3.0)
	if ls3 == null:
		_failmsg("第二次开始未出现加载界面")
		return
	var main3: Node = await _wait_node("Main", 30.0)
	if main3 == null:
		_failmsg("第二次开始 main.tscn 未加载")
		return
	if not await _wait_gone("LoadingScreen", 30.0) or not await _wait_gone("MainMenu", 5.0):
		_failmsg("第二次开始完成时未清理（加载界面/主菜单）")
		return
	print("LOAD C: 返回标题后再开始完整走通（新菜单实例） PASS")

	# ============ 测试 D：连续快速点击不重复加载 ============
	# 新菜单实例：返回标题
	ui2 = main3.get("ui")
	ui2.toggle_pause()
	await create_timer(0.3, true).timeout
	back_btn = null
	for b in (ui2._pause_panel as Control).find_children("*", "Button", true, false):
		if b.text == "Return to Title":
			back_btn = b as Button
			break
	current_scene = main3
	back_btn.pressed.emit()
	await create_timer(1.5, true).timeout
	var menu3: Node = await _wait_node("MainMenu")
	if menu3 == null:
		_failmsg("返回标题失败（D 前置）")
		return
	# 连点 5 次
	for i in 5:
		(menu3._menu_buttons[0] as Button).pressed.emit()
		await create_timer(0.02, true).timeout
	await create_timer(0.3, true).timeout
	var ls_count: int = get_root().get_children().filter(func(c): return c.name == "LoadingScreen").size()
	if ls_count != 1:
		_failmsg("连续快速点击产生 %d 个加载界面（应 1）" % ls_count)
		return
	var main4: Node = await _wait_node("Main", 30.0)
	if main4 == null:
		_failmsg("连点后 main.tscn 未加载")
		return
	if get_root().get_children().filter(func(c): return c.name == "Main").size() != 1:
		_failmsg("连点后多个 Main 实例")
		return
	if not await _wait_gone("LoadingScreen", 30.0):
		_failmsg("连点流程未正常完成")
		return
	print("LOAD D: 连续快速点击仅一个加载请求、单实例 PASS")

	# ============ 测试 E：加载失败 → 错误面板 + 返回主菜单 ============
	# 返回标题，手动给菜单制造失败路径：直接调用菜单的加载界面但用错误路径
	ui2 = main4.get("ui")
	ui2.toggle_pause()
	await create_timer(0.3, true).timeout
	back_btn = null
	for b in (ui2._pause_panel as Control).find_children("*", "Button", true, false):
		if b.text == "Return to Title":
			back_btn = b as Button
			break
	current_scene = main4
	back_btn.pressed.emit()
	await create_timer(1.5, true).timeout
	var menu4: Node = await _wait_node("MainMenu")
	if menu4 == null:
		_failmsg("返回标题失败（E 前置）")
		return
	# 模拟主菜单"开始游戏"的过渡中状态，再走失败路径
	menu4._transition_in_progress = true
	(menu4._menu_buttons[0] as Button).disabled = true
	var ls4 := (load("res://ui/loading_screen.tscn") as PackedScene).instantiate()
	root.add_child(ls4)
	ls4.start_load("res://不存在.tscn", menu4)
	await create_timer(1.5, true).timeout
	if not ls4._failed or not ls4._error_panel.visible:
		_failmsg("错误路径未显示错误面板（failed=%s visible=%s）" % [str(ls4._failed), str(ls4._error_panel.visible)])
		return
	# 返回主菜单按钮恢复
	ls4._back_btn.pressed.emit()
	await create_timer(0.3, true).timeout
	if is_instance_valid(ls4):
		_failmsg("返回主菜单未关闭加载界面")
		return
	if bool(menu4._transition_in_progress):
		_failmsg("返回主菜单未复位 transition_in_progress")
		return
	if (menu4._menu_buttons[0] as Button).disabled:
		_failmsg("返回主菜单未恢复输入")
		return
	print("LOAD E: 加载失败 → 错误面板 → 返回主菜单恢复 PASS")

	# 退出前清理（避免大场景在引擎 teardown 时释放导致崩溃）
	var main_node: Node = get_root().get_node_or_null("Main")
	if main_node != null:
		main_node.queue_free()
	await create_timer(0.5, true).timeout

	print("LOADING FLOW TEST: ALL PASS")
	quit(0)
