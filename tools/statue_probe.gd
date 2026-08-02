extends SceneTree
## 临时探测：Kenney 雕像候选模型（包围盒/原点/材质/面数），验证后删除

func _initialize() -> void:
	for f in ["statue_head", "statue_block", "statue_obelisk", "statue_column"]:
		var path := "res://assets/kenney_nature/Models/FBX format/%s.fbx" % f
		var scene: PackedScene = load(path)
		if scene == null:
			print("%s: 无法加载" % f)
			continue
		var inst: Node3D = scene.instantiate()
		root.add_child(inst)
		await process_frame
		# 包围盒（世界空间，合并所有 MeshInstance3D）
		var aabb := AABB()
		var first := true
		var tris := 0
		var mats: Array = []
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = mi.get_aabb()
			b = mi.global_transform * b
			if first:
				aabb = b
				first = false
			else:
				aabb = aabb.merge(b)
			var m: Mesh = mi.mesh
			for s in m.get_surface_count():
				var arr := m.surface_get_arrays(s)
				if arr.size() > Mesh.ARRAY_INDEX:
					var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
					tris += idx.size() / 3
				var mat: Material = m.surface_get_material(s)
				if mat != null:
					mats.append(mat.resource_name)
		print("%s: size=%s origin=%s tris=%d mats=%s" % [f, aabb.size, aabb.position, tris, mats])
		inst.queue_free()
	quit(0)
