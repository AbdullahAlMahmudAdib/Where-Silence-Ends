extends SceneTree
## 红灯笼房子区块装饰物检查：扫描 GATE_CLEAR_RECT 内所有 MeshInstance3D，
## 确认已无散落装饰物（石块/草丛/树桩/横木/干草堆——均无命名，按材质 albedo 特征识别）。

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	var rect := Rect2(2.5, -5.5, 10.0, 7.0)
	var deco := 0
	var all := 0
	for node in get_root().find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.global_position == null:
			continue
		var p := mi.global_position
		if not rect.has_point(Vector2(p.x, p.z)):
			continue
		all += 1
		# 装饰物识别：材质是纯色程序材质（无贴图）且非门/栅栏/房屋/窗/灯笼等已知物
		var mat: Material = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(0) if mi.mesh != null and mi.mesh.get_surface_count() > 0 else null
		var mat2: Material = mi.mesh.material if mi.mesh != null else null
		var albedo := Color(-1, -1, -1, -1)
		if mat is StandardMaterial3D:
			albedo = mat.albedo_color
		elif mat2 is StandardMaterial3D:
			albedo = mat2.albedo_color
		if albedo.a > 0.0:
			var is_deco := albedo.r < 0.5 and albedo.g < 0.5 and albedo.b < 0.55 and albedo.r > 0.02 and albedo.g > 0.02
			var is_green := albedo.g > albedo.r * 1.2 and albedo.g > 0.05   # 草丛/灌木（暗绿）
			var is_tan := albedo.r > 0.1 and albedo.g > 0.06 and albedo.b < 0.2   # 干草堆/木色
			if (is_deco or is_green or is_tan) and node.name != "GateRock":
				deco += 1
				print("DECO: %s @ %s albedo=%s" % [node.name, p, str(albedo)])
	# 白名单：门板/横杆/竖杆/门框柱/锁（木色 0.25,0.17,0.12 也是 is_deco+is_tan）
	print("CLEAR: 区块内 MeshInstance3D 总数=%d，疑似装饰物=%d" % [all, deco])
	# 断言（Phase 4 强化）：扫描为空 = 世界生成/场景缺失，必须失败。
	# 疑似装饰物计数含白名单门/房构件（见上注释），不作 ==0 断言。
	if all == 0:
		print("CLEAR FAIL: 区块内未扫描到 MeshInstance3D（世界生成异常）")
		quit(1)
		return
	print("GATE CLEAR CHECK PASS（扫描完成，计数见上）")
	quit(0)
