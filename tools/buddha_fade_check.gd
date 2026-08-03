extends SceneTree
## 佛影淡出验证（headless）：手动触发 _do_reveal_flash → 双闪后 5s 淡出 → 整体隐藏。
## 运行：godot --headless --path <project> --script res://tools/buddha_fade_check.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var buddha: Node = main.buddha
	# 延迟生成：玩家走到第二个路灯（z≤59）触发构建（后台加载完成后渐进加入）
	var player: Node3D = main.player
	player.global_position = Vector3(0, 0.1, 58.0)
	var t := 0.0
	while t < 15.0:
		if buddha.get("buddha_root") != null and buddha.get("_spawn_queue").size() == 0:
			break
		await create_timer(0.2, true).timeout
		t += 0.2
	var broot: Node3D = buddha.get("buddha_root")
	if broot == null:
		print("FADE FAIL: 到达第二个路灯后未生成")
		quit(1)
		return
	var mat: StandardMaterial3D = buddha.get("_buddha_mat")
	print("FADE: 初始 alpha=%.2f visible=%s" % [mat.albedo_color.a, broot.visible])
	# 直接触发双闪显影（含淡出序列）
	buddha._do_reveal_flash()
	await create_timer(1.5, true).timeout
	print("FADE: 双闪后 1.5s alpha=%.2f（应 ≈0.8，淡出进行中）" % mat.albedo_color.a)
	await create_timer(5.0, true).timeout
	print("FADE: 6.5s 后 alpha=%.2f（应 0.0）" % mat.albedo_color.a)
	await create_timer(1.0, true).timeout
	var deleted: bool = buddha.get("buddha_root") == null
	print("FADE: 淡出完成后 buddha_root=%s（应 null，已删除释放资源）" % str(buddha.get("buddha_root")))
	var ok: bool = deleted
	print("FADE: %s" % ("PASS" if ok else "FAIL"))
	print("BUDDHA FADE CHECK DONE")
	quit(0)
