extends SceneTree
## 世界边界围挡验证（headless）：
## A 越界点穿越测试——17 个候选逃逸点全部被不可见碰撞挡回（终点停在边界线上）：
##    道路两端（倒树+塌方）、左侧墙端外（墙延伸段）、右侧田野（端部围挡）、
##    房屋后方（边界墙）、房屋间隙（边界墙）、红灯笼户（房屋/院墙/院南北缘）
## B 剧情点可达性——道路全程、佛影视角区、木棍区、敲树/钥匙区、
##    院门→院内→门前（阈值挡在 10.0，敲门区 9.2~10.0 可达）
## C 围挡结构：WorldBoundaries 节点齐全；围挡内无黄色/自发光代理网格；
##    碰撞全部为 StaticBody3D（默认 layer 1）
## 运行：godot --headless --path <project> --script res://tools/boundary_test.gd

var main: Node
var world: Node
var _fail := 0

func _cross(pos: Vector3, dir: Vector3, name: String, expect_block: bool, min_move := 2.0) -> void:
	var body := CharacterBody3D.new()
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.75
	col.shape = shape
	col.position = Vector3(0, 0.88, 0)
	body.add_child(col)
	root.add_child(body)
	body.global_position = pos
	var start: Vector3 = body.global_position
	for i in 3400:
		body.velocity = dir * 5.0
		body.move_and_slide()
		if body.velocity.length() < 0.1:
			break
	var end: Vector3 = body.global_position
	var stopped: bool = body.velocity.length() < 0.1
	body.queue_free()
	var moved: float = end.distance_to(start)
	var ok := stopped if expect_block else moved >= min_move
	if not ok:
		_fail += 1
	print("BOUNDARY %s: %s（移动 %.1fm %s）%s" % ["PASS" if ok else "FAIL", name, moved, "阻挡" if stopped else "畅通", "" if ok else " ← 未达预期"])


func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.2, true).timeout
	main.ui._start_game()
	world = main.world

	# ============ A 越界点：全部应被挡回 ============
	await _cross(Vector3(0, 0.1, 102.0), Vector3(0, 0, 1), "道路起点 z=102→132", true)
	await _cross(Vector3(0, 0.1, -102.0), Vector3(0, 0, -1), "道路终点 z=-102→-132", true)
	await _cross(Vector3(3.5, 0.1, 102.0), Vector3(0, 0, 1), "右墙外田野 z=102→132", true)
	await _cross(Vector3(10.0, 0.1, 102.0), Vector3(0, 0, 1), "田野段 x=10 z=102→132", true)
	await _cross(Vector3(20.0, 0.1, 102.0), Vector3(0, 0, 1), "田野段 x=20 z=102→132", true)
	await _cross(Vector3(-2.0, 0.1, 40.0), Vector3(-1, 0, 0), "左墙 x=-2→-32", true)
	await _cross(Vector3(-2.0, 0.1, 109.5), Vector3(-1, 0, 0), "左墙端外 x=-2→-32（z=109.5）", true)
	await _cross(Vector3(-2.0, 0.1, 100.0), Vector3(-1, 0, 0), "左墙 x=-2→-32（z=100 内）", true)
	await _cross(Vector3(19.0, 0.1, 0.0), Vector3(1, 0, 0), "特户后方 x=19→49", true)
	await _cross(Vector3(19.0, 0.1, -45.0), Vector3(1, 0, 0), "房间隙 x=19→49（z=-45）", true)
	await _cross(Vector3(19.0, 0.1, 60.0), Vector3(1, 0, 0), "房间隙 x=19→49（z=60）", true)
	await _cross(Vector3(5.0, 0.1, -90.0), Vector3(1, 0, 0), "最南房前 x=5→35（z=-90）", true)
	await _cross(Vector3(5.0, 0.1, 90.0), Vector3(1, 0, 0), "最北房前 x=5→35（z=90）", true)
	await _cross(Vector3(9.0, 0.1, -2.0), Vector3(1, 0, 0), "特户房屋 x=9→39", true)
	await _cross(Vector3(4.0, 0.1, -2.0), Vector3(-1, 0, 0), "院内向外 x=4→-26（院墙）", true)
	await _cross(Vector3(3.0, 0.1, -6.5), Vector3(0, 0, -1), "院南缘→田野 z=-6.5→-36.5", true)
	await _cross(Vector3(2.8, 0.1, 4.0), Vector3(0, 0, 1), "院北缘→田野 z=4→34", true)

	# ============ B 剧情点可达性 ============
	await _cross(Vector3(0, 0.1, 30.0), Vector3(0, 0, -1), "道路下行 z=30→0", false, 8.0)
	await _cross(Vector3(0, 0.1, -60.0), Vector3(0, 0, -1), "道路下行 z=-60→-90（佛影视角）", false, 8.0)
	await _cross(Vector3(0.0, 0.1, 24.8), Vector3(1, 0, 0), "木棍区 x=0→+2（木棍在 1.85）", false, 1.2)
	await _cross(Vector3(-1.0, 0.1, 59.0), Vector3(0, 0, 1), "敲树区回走 z=59→75", false, 8.0)
	var gate: Node3D = world.courtyard_gate as Node3D
	gate.rotation.y = deg_to_rad(90.0)   # 模拟开锁后完全打开
	await _cross(Vector3(4.0, 0.1, -2.0), Vector3(1, 0, 0), "院门打开→院内→门前 x=4→10.5", false, 5.0)
	await _cross(Vector3(4.0, 0.1, -2.0), Vector3(-1, 0, 0), "院内向外 x=4→-26（院墙+门）", true)

	# ============ C 围挡结构 ============
	var wb: Node = world.find_child("WorldBoundaries", true, false)
	if wb == null:
		print("BOUNDARY FAIL: 未找到 WorldBoundaries")
		_fail += 1
		quit(1)
		return
	var names: Array = []
	for c in wb.get_children():
		names.append(c.name)
	var need := ["RoadStartBarrier", "RoadEndBarrier", "HousesBoundary", "BackTreeRows", "CourtyardVegetation"]
	for n in need:
		if not names.has(n):
			print("BOUNDARY FAIL: 缺少子节点 %s（现有 %s）" % [n, str(names)])
			_fail += 1
	var sb_total := 0
	var mesh_total := 0
	var yellow := 0
	for c in wb.find_children("*", "", true, false):
		if c is StaticBody3D:
			sb_total += 1
		if c is MeshInstance3D:
			mesh_total += 1
			var m: Mesh = (c as MeshInstance3D).mesh
			if m == null:
				continue
			for s in m.get_surface_count():
				var mat: Material = m.surface_get_material(s)
				if mat is BaseMaterial3D and (mat as BaseMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
					var a: Color = (mat as BaseMaterial3D).albedo_color
					if a.r > 0.8 and a.g > 0.6 and a.b < 0.4:
						yellow += 1
	print("BOUNDARY C: WorldBoundaries 子节点=%s StaticBody3D=%d MeshInstance3D=%d 黄色/自发光代理=%d（应 0）" % [str(names), sb_total, mesh_total, yellow])
	if sb_total < 10 or yellow > 0:
		print("BOUNDARY FAIL: 围挡碰撞过少或存在黄色代理网格")
		_fail += 1

	if _fail > 0:
		print("BOUNDARY TEST: %d 项失败" % _fail)
		quit(1)
	else:
		print("BOUNDARY TEST: ALL PASS")
		quit(0)
