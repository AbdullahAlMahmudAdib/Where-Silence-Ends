extends SceneTree
## 门前黄色平面 + 真门交互诊断（headless，修复后验证）：
## 输出：门根/交互区/真门碰撞位置、门根下可见网格数（黄色平面应消失）、
## 交互区距门面偏移、从院内瞄真门（中心/上/下/墙）的射线命中与提示。
## 运行：godot --headless --path <project> --script res://tools/yellow_plane_diag.gd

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
	var area: Node3D = world.get("special_door_interact_area")
	var wall_x: float = house.global_position.x - 4.25   # 真实墙外表面
	print("========== 修复后门结构诊断 ==========")
	print("house pos=%s  真实墙面 x=%.3f" % [house.global_position, wall_x])
	print("door(HouseDoorRoot) pos=%s rot=%s（应贴墙面：x 差=%.3f）" % [door.global_position, door.rotation_degrees, door.global_position.x - wall_x])
	var meshes := door.find_children("*", "MeshInstance3D", true, false)
	print("door 下可见网格数=%d（应 0：黄色暖光平面已删）" % meshes.size())
	for mi in meshes:
		print("  [残留网格] %s (%s) pos=%s" % [mi.name, mi.get_class(), mi.global_position])
	var area_local_z: float = -(area.global_position - door.global_position).x   # 门局部 +z 朝玩家
	var face_front: float = area_local_z + 0.05   # 交互区玩家侧 = 中心 + 半厚
	print("interact_area pos=%s → 门局部中心 z=%.3f，玩家侧 z=%.3f（门板前表面 0.13，偏移=%.3f，应 0.03~0.08）" % [area.global_position, area_local_z, face_front, face_front - 0.13])
	# 碰撞列表
	print("door 子树碰撞：")
	for c in door.find_children("*", "StaticBody3D", true, false):
		for col in c.find_children("*", "CollisionShape3D", true, false):
			var cs := col as CollisionShape3D
			print("  %s/%s size=%s pos=%s layer=%d interactable=%s" % [c.name, col.name, cs.shape.size if cs.shape is BoxShape3D else cs.shape, col.global_position, c.collision_layer, c.is_in_group("interactable")])
	print("========== 院内玩家瞄真门：射线命中与提示 ==========")
	var player: Node3D = main.get("player")
	main.ui._start_game()
	player.input_enabled = true
	main.vase_throw.set("courtyard_gate_opened", true)
	main.vase_throw.courtyard_gate_opened_signal.emit()
	var cam: Camera3D = player.get("camera")
	var ray: RayCast3D = player.get("ray")
	player.global_position = Vector3(wall_x - 1.8, 0.1, -2.0)
	# 门板中心（真实墙面处）：x=wall_x-0.06（面板前表面 -4.38 → 距墙 -0.13，中心 -0.06）
	var panel_x: float = wall_x - 0.06
	for k in ["门板中心", "门板上半部", "门板下半部", "墙面(门旁)"]:
		var p: Vector3 = {
			"门板中心": Vector3(panel_x, 1.15, -2.0), "门板上半部": Vector3(panel_x, 2.0, -2.0),
			"门板下半部": Vector3(panel_x, 0.5, -2.0), "墙面(门旁)": Vector3(wall_x, 1.5, -4.5),
		}[k]
		var to_p: Vector3 = (p - cam.global_position).normalized()
		player.rotation.y = atan2(-to_p.x, -to_p.z)
		player.head.rotation.x = asin(to_p.y)
		await create_timer(0.15, true).timeout
		var hit = ray.get_collider()
		print("  %s → hit=%s (%s) interactable=%s prompt=\"%s\"" % [k, hit.name if hit else "无", hit.get_class() if hit else "?", hit.is_in_group("interactable") if hit else "?", area.get_prompt()])
	print("========== 诊断结束 ==========")
