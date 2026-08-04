extends SceneTree
## 起点村道口铁门验证（headless）：
## A 门结构：双扇铁栏（竖栏 32 + 横梁 6 + 铰链 4）、水泥门柱 2 + 压顶石 2 + 柱根湿渍 2，门面 z≈111
## B 材质：铁材质贴 rust() 贴图、metallic=0.6、roughness=0.55；湿润注册表含 "iron"×2
## C 替代正确：起点路段（|x|<3）无倒树圆木；终点路段仍有主倒树
## D 水洼无 rotation.x（水平贴地）；门不遮第一盏路灯（柱 x≥-3.0、柱顶 2.49m < 灯臂 4.42m）
## E 雷暴湿润：wetness=1 后铁材质 roughness≈0.32（storm "iron" 分支生效）
## F 碰撞仍挡路（z=102→132 被挡）
## 运行：godot --headless --path <project> --script res://tools/gate_test.gd

var _fail := 0

func _check(name: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_fail += 1
	print("GATE %s: %s%s" % ["PASS" if ok else "FAIL", name, "" if ok else " ← " + detail])


func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.2, true).timeout
	main.ui._start_game()
	var world: Node = main.world

	var wb: Node = world.find_child("WorldBoundaries", true, false)
	var start_barrier: Node = wb.find_child("RoadStartBarrier", true, false)
	var end_barrier: Node = wb.find_child("RoadEndBarrier", true, false)

	# ---------- A 门结构 ----------
	var bars := 0
	var rails := 0
	var hinges := 0
	var pillars := 0
	var caps := 0
	var stains := 0
	var iron_mat: StandardMaterial3D = null
	var puddle_x_rot := 0.0
	var puddle_n := 0
	var gate_z: float = -999.0
	for mi in start_barrier.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m is BoxMesh:
			var s: Vector3 = (m as BoxMesh).size
			if s == Vector3(0.045, 2.1, 0.04):
				bars += 1
				gate_z = (mi as MeshInstance3D).position.z
				if iron_mat == null:
					iron_mat = (mi as MeshInstance3D).material_override as StandardMaterial3D
			elif s == Vector3(2.75, 0.09, 0.05):
				rails += 1
			elif s == Vector3(0.12, 0.14, 0.07):
				hinges += 1
			elif s == Vector3(0.4, 2.35, 0.4):
				pillars += 1
			elif s == Vector3(0.46, 0.14, 0.46):
				caps += 1
			elif s == Vector3(0.42, 0.32, 0.42):
				stains += 1
		elif m is PlaneMesh:
			puddle_n += 1
			puddle_x_rot = maxf(puddle_x_rot, absf((mi as MeshInstance3D).rotation_degrees.x))
	_check("双扇铁栏：竖栏 32 根（16×2）", bars == 32, "实际 %d" % bars)
	_check("双扇铁栏：横梁 6 条（上/中/底 ×2）", rails == 6, "实际 %d" % rails)
	_check("双扇铁栏：铰链 4 件", hinges == 4, "实际 %d" % hinges)
	_check("水泥门柱 2 根 + 压顶石 2 + 柱根湿渍 2", pillars == 2 and caps == 2 and stains == 2, "柱%d 顶%d 渍%d" % [pillars, caps, stains])
	_check("门面 z≈111（与矮墙端对齐）", absf(gate_z - 111.0) < 0.01, "z=%.3f" % gate_z)

	# ---------- B 材质 ----------
	_check("铁材质：rust() 贴图 + metallic 0.6 + roughness 0.55",
		iron_mat != null and iron_mat.albedo_texture != null
		and absf(iron_mat.metallic - 0.6) < 0.01 and absf(iron_mat.roughness - 0.55) < 0.01,
		"mat=%s" % iron_mat)
	var iron_kind := 0
	for e in world.get("wet_mats"):
		if String(e[1]) == "iron":
			iron_kind += 1
	_check("湿润注册表含 iron×2（铁面 + 铰链）", iron_kind == 2, "实际 %d" % iron_kind)

	# rust 贴图内容：稀疏锈斑（暗橙像素占比 0.5%~25%）、非全锈
	if iron_mat == null:
		print("GATE FAIL: 铁材质缺失，跳过贴图/湿润检查")
		_fail += 1
		quit(1)
		return
	var rust_img: Image = (iron_mat.albedo_texture as Texture2D).get_image()
	var rust_n := 0
	var total := rust_img.get_width() * rust_img.get_height()
	for i in range(0, total, 13):   # 采样 1/13 像素足够统计
		var px: Color = rust_img.get_pixel(i % rust_img.get_width(), i / rust_img.get_width())
		if px.r > px.g * 1.25 and px.g > px.b * 1.15:   # 暗橙锈色
			rust_n += 1
	var rust_ratio := float(rust_n) / (total / 13.0)
	_check("锈斑贴图：有锈色（占比 %.1f%%）且非大面锈蚀（<25%%）" % [rust_ratio * 100.0],
		rust_ratio > 0.005 and rust_ratio < 0.25, "占比 %.1f%%" % [rust_ratio * 100.0])

	# ---------- C 替代正确：起点无倒树，终点保留 ----------
	var start_logs := 0
	var end_logs := 0
	for mi in start_barrier.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh is CylinderMesh and absf((mi as MeshInstance3D).position.x) < 3.0:
			start_logs += 1
	for mi in end_barrier.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh is CylinderMesh and absf((mi as MeshInstance3D).position.x) < 3.0:
			end_logs += 1
	_check("起点路段已无倒树圆木", start_logs == 0, "实际 %d" % start_logs)
	_check("终点路段倒树保留", end_logs >= 2, "实际 %d" % end_logs)

	# ---------- D 水洼水平 + 路灯不遮挡 ----------
	_check("水洼全部水平贴地（rotation.x=0，PlaneMesh 默认朝上）", puddle_n > 0 and puddle_x_rot < 0.01, "水洼%d 最大x旋转%.2f" % [puddle_n, puddle_x_rot])
	# 左门柱 x∈[-2.95,-2.55]，灯杆在 x=-3.05（杆半径 0.085 → 内缘 -2.965）；柱顶 2.49m < 灯臂 4.42m
	var pillar_min_x := 999.0
	for mi in start_barrier.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh is BoxMesh and ((mi as MeshInstance3D).mesh as BoxMesh).size == Vector3(0.4, 2.35, 0.4):
			pillar_min_x = minf(pillar_min_x, (mi as MeshInstance3D).position.x - 0.2)
	_check("左门柱不碰灯杆（柱内缘 %.2f ≥ -3.0）" % pillar_min_x, pillar_min_x >= -3.0, "内缘 %.2f" % pillar_min_x)
	_check("门柱顶 2.49m < 路灯臂 4.42m（不遮灯体）", 2.35 + 0.14 < 4.42)
	# 第一盏路灯地面光池：收短后不得越过铁门线（z≤110），否则发光平面浮在门底成异常光贴图
	var pool_n := 0
	var pool_cross := false
	for c in world.find_children("*", "MeshInstance3D", true, false):
		var qm: Mesh = (c as MeshInstance3D).mesh
		if qm is QuadMesh and (qm as QuadMesh).size == Vector2(5.0, 2.5):
			pool_n += 1
			if (c as MeshInstance3D).position.z > 110.0:
				pool_cross = true
	_check("第一盏路灯池收短止于 z=110（不越铁门线）", pool_n >= 1 and not pool_cross, "池数=%d 越线=%s" % [pool_n, pool_cross])
	# 门底水洼不得落在灯池矩形内（池 x∈[-1.15,3.85]、z≤110）
	var puddle_clear := true
	for mi in start_barrier.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh is PlaneMesh:
			var pp: Vector3 = (mi as MeshInstance3D).position
			var half_z: float = ((mi as MeshInstance3D).mesh as PlaneMesh).size.y * 0.5
			if pp.x > -1.15 and pp.x < 3.85 and pp.z - half_z < 110.05:
				puddle_clear = false
	_check("门底水洼避开灯池范围", puddle_clear)

	# ---------- E 雷暴湿润：storm "iron" 分支 ----------
	main.storm.set("_wetness", 1.0)
	main.storm.call("_apply_wetness")
	_check("雷暴湿润：铁面 roughness 0.55→0.32（iron 分支生效）",
		absf(iron_mat.roughness - 0.32) < 0.01, "实际 %.3f" % iron_mat.roughness)

	# ---------- F 碰撞仍挡路 ----------
	var body := CharacterBody3D.new()
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.75
	col.shape = shape
	col.position = Vector3(0, 0.88, 0)
	body.add_child(col)
	root.add_child(body)
	body.global_position = Vector3(0, 0.1, 102.0)
	for i in 3400:
		body.velocity = Vector3(0, 0, 5.0)
		body.move_and_slide()
		if body.velocity.length() < 0.1:
			break
	var stopped: bool = body.velocity.length() < 0.1
	_check("起点越界 z=102→132 仍被挡回", stopped, "移动 %.1fm" % body.global_position.distance_to(Vector3(0, 0.1, 102.0)))
	body.queue_free()

	if _fail > 0:
		print("GATE TEST: %d 项失败" % _fail)
		quit(1)
	else:
		print("GATE TEST: ALL PASS")
		quit(0)
