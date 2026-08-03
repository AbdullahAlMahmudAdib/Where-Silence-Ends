extends SceneTree
## 诊断截图：贴脸测量单扇窗户的实际渲染尺寸（1.5m 距离，窗户充满屏幕）。
## 相机悬浮对准窗户中心、关闭手电，排除干扰。
## 运行：godot --path <project> --resolution 1280x720 --script res://tools/window_shot.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.5, true).timeout
	main.ui._start_game()
	var player: Node3D = main.player
	# 找 z=26 房屋的第一层第一扇窗（发光 MeshInstance3D）
	var target: Node3D = null
	for h in main.world.houses:
		if absf((h as Node3D).position.z - 26.0) < 0.5:
			for c in h.find_children("*", "MeshInstance3D", true, false):
				var mi := c as MeshInstance3D
				if mi.mesh == null:
					continue
				for s in mi.mesh.get_surface_count():
					var m: Material = mi.mesh.surface_get_material(s)
					if m is StandardMaterial3D and (m as StandardMaterial3D).emission_enabled:
						target = c as Node3D
						break
				if target != null:
					break
			break
	if target == null:
		print("NO WINDOW FOUND")
		quit(1)
		return
	var wp: Vector3 = target.global_position
	print("WINDOW TARGET: 世界位置=%s 尺寸=%s" % [wp, (target as MeshInstance3D).mesh.size])
	# 悬浮 + 眼睛对准窗户中心 + 关手电
	player.input_enabled = false
	player.set("_flash_on", false)
	(player.get("flashlight") as Node3D).visible = false
	player.global_position = Vector3(wp.x - 1.5, wp.y - 1.62, wp.z)
	player.rotation.y = -PI / 2.0   # 面向 +x 看窗户
	await create_timer(0.6, true).timeout
	root.get_texture().get_image().save_png("res://tools/window_shot_1.png")
	print("SHOT DONE")
	quit(0)
