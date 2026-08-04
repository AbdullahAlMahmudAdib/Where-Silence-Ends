extends SceneTree
## 房门/制作名单问题诊断（headless，修复前快照）：
## 输出：special_door 节点树、房屋 GLB 子树中的门类网格、knock_mode/回调状态、
## 从院内玩家位置朝门的射线命中节点+owner、E 键实际调用链、girl_reveal/vase_throw 状态。
## 运行：godot --headless --path <project> --script res://tools/door_diag.gd

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	await _dump()
	quit(0)

var main: Node


func _dump() -> void:
	var world: Node = main.get("world")
	var door: Node3D = world.get("special_door")
	var house: Node3D = world.get("special_house")
	print("========== 房门结构诊断 ==========")
	print("special_door=%s pos=%s rot=%s" % [door.name, door.global_position, door.rotation_degrees])
	print("special_door script=%s groups=%s" % [door.get_script().resource_path if door.get_script() else "?", door.get_groups()])
	var area: Node3D = world.get("special_door_interact_area")
	print("  interactable 组=%s（应 false：E 不能直接开门）" % str(door.is_in_group("interactable")))
	print("  house_door_opened=%s" % door.get("house_door_opened"))
	print("  HouseDoorInteractArea=%s pos=%s layer=%s" % [area.name if area else "?", area.global_position if area else "?", area.get("collision_layer") if area else "?"])
	_dump_tree(door, "  ")

	print("========== 特殊房屋子树（门类/半门网格） ==========")
	var doorish := 0
	for c in house.find_children("*", "MeshInstance3D", true, false):
		var n := c.name.to_lower()
		if "door" in n or "men" in n or "half" in n or "plank" in n or "board" in n:
			doorish += 1
			print("  [GLB门类] %s (%s) pos=%s rot=%s" % [c.name, c.get_parent().name, c.position, c.rotation_degrees])
	# 注意：按节点名搜索查不到"网格内部"的门板——house_01.glb 整栋是单个
	# MeshInstance3D（House，6 surface），闭合木门是 wood surface 里的门板盒
	# （1.5×2.3，z∈[-0.75,0.75]），与窗框共享同一 surface，不是独立对象。
	print("  GLB 门类节点数=%d（仅按节点名；门板在单网格 surface 内，见 door.gd 注释）" % doorish)
	var sb_count := 0
	for c in house.find_children("*", "StaticBody3D", true, false):
		sb_count += 1
		print("  [StaticBody3D] %s script=%s" % [c.name, c.get_script().resource_path if c.get_script() else "none"])
	print("  房屋 StaticBody3D 数量=%d" % sb_count)

	print("========== 交互链状态 ==========")
	var gr: Node = main.get("girl_reveal")
	var vt: Node = main.get("vase_throw")
	print("girl_reveal.girl_reveal_triggered=%s (ending_started 等价)" % gr.get("girl_reveal_triggered"))
	print("vase_throw.courtyard_gate_opened=%s" % vt.get("courtyard_gate_opened"))
	print("ui._started=%s" % main.ui.get("_started"))

	print("========== 院内玩家朝向门：射线命中 ==========")
	var player: Node3D = main.get("player")
	main.ui._start_game()
	player.input_enabled = true
	player.global_position = Vector3(8.0, 0.1, -2.0)
	player.rotation.y = -PI / 2.0   # 面向 -x（门方向）
	# 镜头直接对准门中心：门在 x≈front-0.15，front=-4.25 → 门 x≈-4.4
	var cam: Camera3D = player.get("camera")
	var door_pos: Vector3 = door.global_position
	var to_door: Vector3 = (door_pos - cam.global_position).normalized()
	player.rotation.y = atan2(-to_door.x, -to_door.z)
	var pitch: float = asin(to_door.y)
	player.head.rotation.x = pitch
	await create_timer(0.3, true).timeout
	var ray: RayCast3D = player.get("ray")
	var hit := ray.get_collider()
	print("  相机 pos=%s → 门 pos=%s" % [cam.global_position, door_pos])
	print("  ray hit node=%s  class=%s" % [hit.name if hit else "无", hit.get_class() if hit else "?"])
	if hit != null:
		print("  hit script=%s  owner_path=%s" % [hit.get_script().resource_path if hit.get_script() else "none", (hit as Node).get_path()])
		print("  hit 是否 interactable 组=%s" % hit.is_in_group("interactable"))
		print("  hit 是否 special_door=%s  hit 是否 house=%s" % [hit == door, hit == house])
	print("  door 碰撞体列表：")
	for col in door.find_children("*", "CollisionShape3D", true, false):
		var c := col as CollisionShape3D
		print("    %s shape=%s pos=%s" % [c.name, c.shape.size if c.shape is BoxShape3D else c.shape, c.global_position])
	# 模拟 E：player._do_interact()
	var prompt_before = main.ui.get("_prompt_shown") if main.ui.has_method("get") else null
	if hit != null:
		for col2 in hit.find_children("*", "CollisionShape3D", true, false):
			var c2 := col2 as CollisionShape3D
			print("    hit 碰撞盒: %s size=%s" % [c2.name, c2.shape.size if c2.shape is BoxShape3D else c2.shape])
	print("  提示当前=%s（_prompt_shown）" % prompt_before)
	print("  >>> 模拟按 E：player._do_interact()")
	player._do_interact()
	await create_timer(1.5, true).timeout
	print("  E 后 door.rotation=%s（door 本体）" % door.rotation_degrees)
	var pivot: Node3D = door.get("_pivot") as Node3D
	print("  E 后 door._pivot.rotation_degrees=%s" % (pivot.rotation_degrees if pivot else "无pivot"))
	print("  E 后 girl_reveal_triggered=%s" % gr.get("girl_reveal_triggered"))
	print("  E 后 房屋内是否出现剪影=%s" % (house.find_child("GirlSilhouette", true, false) != null))
	# 未开院门时提示（应为空）
	print("========== 未开院门时交互区提示（应空） ==========")
	print("  area.get_prompt()=\"%s\"" % area.get_prompt())
	print("========== 诊断结束 ==========")


func _dump_tree(n: Node, ind: String) -> void:
	for c in n.get_children():
		var extra := ""
		var s = c.get_script()
		if s != null:
			extra = " script=%s" % s.resource_path
		if c is CollisionShape3D:
			extra += " shape=%s" % str(c.shape.size) if c.shape is BoxShape3D else ""
		if c is MeshInstance3D:
			extra += " mesh=%s size=%s" % [c.mesh.resource_path if c.mesh != null and c.mesh.resource_path != "" else c.mesh.get_class() if c.mesh else "?", c.mesh.size if c.mesh is BoxMesh else c.mesh.get_class() if c.mesh else "?"]
		print("%s%s (%s)%s" % [ind, c.name, c.get_class(), extra])
		if c.get_child_count() > 0 and c.get_child_count() < 12:
			_dump_tree(c, ind + "  ")
