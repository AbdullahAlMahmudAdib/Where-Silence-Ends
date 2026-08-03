extends SceneTree
## 诊断：转储所有房屋中的发光 MeshInstance3D（名称/位置/旋转/发光色），
## 查找"垂直于窗户的黄色贴图"来源。
## 运行：godot --headless --path <project> --script res://tools/window_dump.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(2.0, true).timeout
	var world: Node = main.world
	var n := 0
	for h in world.houses:
		var hpos: Vector3 = h.position
		for c in h.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi.mesh == null:
				continue
			var yellow := false
			for s in mi.mesh.get_surface_count():
				var m: Material = mi.mesh.surface_get_material(s)
				if m is StandardMaterial3D and (m as StandardMaterial3D).emission_enabled:
					var e: Color = (m as StandardMaterial3D).emission
					if e.r > 0.5 and e.g > 0.3 and e.b < 0.6:
						yellow = true
			if not yellow:
				continue
			n += 1
			var ry: float = rad_to_deg(mi.global_rotation.y)
			print("WINDOW: house=%s child=%s local_pos=%s rot_y=%.1f° rel_house=%s" % [h.name, c.name, mi.position, ry, mi.position.distance_to(hpos - hpos)])
	print("WINDOW DUMP: 黄色发光面总数=%d" % n)
	quit(0)
