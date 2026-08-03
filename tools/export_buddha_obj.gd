extends SceneTree
## 临时工具：导出 Buddha_Proxy_v002 网格为 OBJ + MTL（Blender 查看用）。
## 模型平移到原点（保留 1.22 高度缩放与部件布局），材质为冷灰褐。
## 运行：godot --headless --path <project> --script res://tools/export_buddha_obj.gd

func _initialize() -> void:
	var buddha = load("res://scripts/buddha_apparition_controller.gd").new()
	root.add_child(buddha)
	await process_frame
	await process_frame
	var broot: Node3D = buddha.get("buddha_root")
	_export_obj(broot)
	_export_mtl()
	print("EXPORT DONE")
	quit(0)


func _export_obj(broot: Node3D) -> void:
	var v: PackedStringArray = PackedStringArray()
	var f: PackedStringArray = PackedStringArray()
	var base := 1
	var part := 0
	for mi in broot.find_children("*", "MeshInstance3D", true, false):
		# 保留缩放（1.22 高度）但把平移归零 → 模型位于原点、底座贴地
		var t: Transform3D = mi.global_transform
		t.origin -= broot.global_position
		var m: Mesh = mi.mesh
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var inds: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			v.append("o part_%d" % part)
			for i in verts.size():
				var p: Vector3 = t * verts[i]
				v.append("v %.4f %.4f %.4f" % [p.x, p.y, p.z])
				var n: Vector3 = (t.basis * norms[i]).normalized()
				v.append("vn %.4f %.4f %.4f" % [n.x, n.y, n.z])
			if inds.size() > 0:
				for j in range(0, inds.size(), 3):
					f.append("f %d//%d %d//%d %d//%d" % [base + inds[j], base + inds[j], base + inds[j + 1], base + inds[j + 1], base + inds[j + 2], base + inds[j + 2]])
			else:
				for j in range(0, verts.size(), 3):
					f.append("f %d//%d %d//%d %d//%d" % [base + j, base + j, base + j + 1, base + j + 1, base + j + 2, base + j + 2])
			base += verts.size()
			part += 1
	var txt := "mtllib buddha_proxy_v002.mtl\n" + "\n".join(v) + "\n" + "usemtl stone\n" + "\n".join(f) + "\n"
	var file := FileAccess.open("res://tools/buddha_proxy_v002.obj", FileAccess.WRITE)
	file.store_string(txt)
	file.close()
	print("OBJ verts=%d faces=%d" % [base - 1, f.size()])


func _export_mtl() -> void:
	var txt := """newmtl stone
Kd 0.36 0.35 0.33
Ka 0.36 0.35 0.33
Ks 0.0 0.0 0.0
Ns 10
d 1.0
illum 1
"""
	var file := FileAccess.open("res://tools/buddha_proxy_v002.mtl", FileAccess.WRITE)
	file.store_string(txt)
	file.close()
