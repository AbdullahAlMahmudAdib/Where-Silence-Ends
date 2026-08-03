extends SceneTree
## 佛影淡出验证（headless）：手动触发 _do_reveal_flash → 双闪后 5s 淡出 → 整体隐藏。
## 运行：godot --headless --path <project> --script res://tools/buddha_fade_check.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var buddha: Node = main.buddha
	var broot: Node3D = buddha.get("buddha_root")
	var mat: StandardMaterial3D = buddha.get("_buddha_mat")
	print("FADE: 初始 alpha=%.2f visible=%s" % [mat.albedo_color.a, broot.visible])
	# 直接触发双闪显影（含淡出序列）
	buddha._do_reveal_flash()
	await create_timer(1.5, true).timeout
	print("FADE: 双闪后 1.5s alpha=%.2f（应 ≈1.0，淡出尚未开始）" % mat.albedo_color.a)
	await create_timer(5.0, true).timeout
	print("FADE: 6.5s 后 alpha=%.2f visible=%s（应 0.0 / false）" % [mat.albedo_color.a, broot.visible])
	await create_timer(1.0, true).timeout
	var ok: bool = mat.albedo_color.a < 0.01 and not broot.visible
	print("FADE: %s" % ("PASS" if ok else "FAIL"))
	print("BUDDHA FADE CHECK DONE")
	quit(0)
