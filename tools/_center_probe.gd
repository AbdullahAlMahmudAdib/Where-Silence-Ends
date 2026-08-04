extends SceneTree
## 临时：主菜单 / 暂停菜单水平居中测量（验收后删除）
## 运行：godot --headless --path <project> --script res://tools/_center_probe.gd

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _wait_for_node(path: String, timeout: float = 8.0) -> Node:
	var t := 0.0
	while t < timeout:
		var n := get_root().get_node_or_null(path)
		if n != null:
			return n
		await create_timer(0.1, true).timeout
		t += 0.1
	return null


func _cx(r: Rect2) -> float:
	return r.get_center().x


func _report(tag: String, vp: Vector2, items: Array) -> void:
	var vcx: float = vp.x * 0.5
	var s := "PROBE %s/%s vp=%s vcx=%.1f" % [tag, str(root.size), str(vp), vcx]
	for it in items:
		s += " | %s=%s cx=%.1f err=%.2f" % [it[0], str(it[1]), _cx(it[1]), _cx(it[1]) - vcx]
	print(s)


func _initialize() -> void:
	var S: Node = root.get_node("Settings")

	# ---- 主菜单 ----
	var menu: Node = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await create_timer(1.0, true).timeout
	var vp := Vector2(1920, 1080)
	for size in [Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(1280, 720)]:
		root.size = size
		for locale in ["zh_CN", "en"]:
			S.call("set_locale", locale)
			await create_timer(0.2, true).timeout
			var col: Control = menu.get_node("FullScreenCenter/MenuColumn")
			_report("MENU", vp, [
				["列", col.get_global_rect()],
				["标题", (menu.get_node("FullScreenCenter/MenuColumn/TitleLabel") as Control).get_global_rect()],
				["按钮组", (menu.get_node("FullScreenCenter/MenuColumn/MenuButtons") as Control).get_global_rect()],
			])
	menu.queue_free()
	await create_timer(0.3, true).timeout

	# ---- 暂停菜单 ----
	change_scene_to_file("res://main.tscn")
	var main: Node = await _wait_for_node("Main")
	if main == null:
		print("PROBE FAIL: main.tscn 未加载")
		quit(1)
		return
	await create_timer(1.0, true).timeout
	var ui: Node = main.get("ui")
	ui.toggle_pause()
	await create_timer(0.4, true).timeout
	for size in [Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(1280, 720)]:
		root.size = size
		for locale in ["zh_CN", "en"]:
			S.call("set_locale", locale)
			await create_timer(0.2, true).timeout
			var panel: Control = ui._pause_panel
			var box: Control = panel.get_node("FullScreenCenter/PauseMenuContent") as Control
			var items: Array = [["面板", panel.get_global_rect()], ["内容盒", box.get_global_rect()]]
			var i := 0
			for c in box.get_children():
				if c is Label or c is Button:
					items.append(["子%d(%s)" % [i, c.name], (c as Control).get_global_rect()])
					i += 1
			_report("PAUSE", vp, items)
	print("PROBE DONE")
	quit(0)
