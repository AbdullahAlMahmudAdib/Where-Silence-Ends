extends SceneTree
## 诊断：转储特殊户 GLB 前墙几何，找出真实窗户洞口（y 范围），
## 并与暖光窗贴图 quad（special_window）对比，定位女孩剪影应放置的高度。
## 运行：godot --headless --path <project> --script res://tools/window_geo_diag.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.5, true).timeout
	var world: Node = main.world
	var house: Node3D = world.special_house as Node3D
	var win: Node3D = world.special_window as Node3D
	print("==== 暖光窗 quad ====")
	print("special_window pos=%s（房屋局部）" % house.to_local(win.global_position))
	var qm: PlaneMesh = win.mesh
	print("quad size=%s" % qm.size)
	print("quad 全局 AABB=%s" % win.get_aabb())

	print("==== 特殊户 GLB 网格 surface 材料与 AABB ====")
	for c in house.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var m: Mesh = mi.mesh
		print("MI %s surfaces=%d aabb=%s" % [c.name, m.get_surface_count(), m.get_aabb()])
		for s in m.get_surface_count():
			var mat: Material = m.surface_get_material(s)
			print("  surface %d mat=%s" % [s, mat.resource_name if mat else "?"])

	print("==== 前墙（x≈front）顶点 y 分布找窗洞 ====")
	# house_01.glb 前墙在房屋局部 x=-4.25（front=-d*0.5，d=8.5）
	var front_x: float = house.global_position.x - 4.25
	print("front 全局 x=%s" % front_x)
	# 只取玻璃面（surface 4）与木框面（surface 3）在第一层窗附近的顶点（z 约 ±3.78）
	for c in house.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null or c.name != "House":
			continue
		var m: Mesh = mi.mesh
		for s in [3, 4]:
			var arr := m.surface_get_arrays(s)
			if arr.is_empty():
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			print("surface %d（%s）顶点总数=%d" % [s, m.surface_get_material(s).resource_name, verts.size()])
			# 前墙 ±0.3 内的全部顶点（z, y）
			var hits := []
			for v in verts:
				var gv: Vector3 = mi.to_global(v)
				if absf(gv.x - front_x) > 0.3:
					continue
				hits.append([gv.z, gv.y])
			if s == 4:
				for e in hits:
					print("  glass z=%.2f y=%.2f" % [e[0], e[1]])
			else:
				# 按 z 分桶（2m）打印 y 范围
				var bz := {}
				for e in hits:
					var key := int(e[0] * 0.5)
					var r: Array = bz.get(key, [999.0, -999.0])
					r[0] = minf(r[0], e[1]); r[1] = maxf(r[1], e[1])
					bz[key] = r
				var bk := bz.keys()
				bk.sort()
				for k in bk:
					print("  frame z∈[%.2f,%.2f] y∈[%.2f, %.2f]" % [float(k) * 2.0, float(k) * 2.0 + 2.0, bz[k][0], bz[k][1]])
	quit(0)
	var collected := {}  # int(y*2) → count（按 0.5m 桶）
	var by_surface := {} # surf -> [min_y, max_y]
	for c in house.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var m: Mesh = mi.mesh
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			if arr.is_empty():
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ymin := 999.0
			var ymax := -999.0
			var front_hits := 0
			for v in verts:
				var gv: Vector3 = mi.to_global(v)
				if absf(gv.x - front_x) < 0.3:
					front_hits += 1
					var key := int(gv.y * 2.0)
					collected[key] = int(collected.get(key, 0)) + 1
					ymin = minf(ymin, gv.y)
					ymax = maxf(ymax, gv.y)
			if front_hits > 0:
				print("  surface %d: 前墙顶点数=%d y范围=[%.2f, %.2f]" % [s, front_hits, ymin, ymax])
	print("前墙 y 分布（0.5m 桶，只列有顶点的桶）：")
	var keys := collected.keys()
	keys.sort()
	for k in keys:
		print("  y∈[%.1f, %.1f] 顶点=%d" % [float(k) * 0.5, float(k) * 0.5 + 0.5, collected[k]])
	quit(0)
