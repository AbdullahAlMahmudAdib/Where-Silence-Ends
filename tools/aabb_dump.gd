extends SceneTree
## 转储窗户贴图的全局变换 AABB（渲染端真实占位）
func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(2.0, true).timeout
	for h in main.world.houses:
		for c in h.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi.mesh == null:
				continue
			var is_win := false
			for s in mi.mesh.get_surface_count():
				var m: Material = mi.mesh.surface_get_material(s)
				if m is StandardMaterial3D and (m as StandardMaterial3D).emission_enabled:
					is_win = true
			if not is_win:
				continue
			var laabb: AABB = mi.mesh.get_aabb()
			var gaabb: AABB = mi.get_aabb()
			print("WIN: rot=%s 局部AABB=%s 全局AABB=%s" % [mi.global_rotation, laabb, gaabb])
	quit(0)
