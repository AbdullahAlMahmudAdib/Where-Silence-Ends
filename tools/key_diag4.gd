extends SceneTree
func _initialize() -> void:
	var k: Node = (load("res://scripts/key_pickup.gd") as GDScript).new()
	get_root().add_child(k)
	k.global_position = Vector3(0, 0.21, 0)
	await process_frame
	# 射线命中测试（盒 0.285-1.135）
	for vis in [false, true]:
		k.visible = vis
		var ray := RayCast3D.new()
		ray.target_position = Vector3(0, -1.05, -1.5)   # 35° 1.5m
		ray.collision_mask = 3
		get_root().add_child(ray)
		ray.global_position = Vector3(0, 1.62, 1.5)
		ray.force_raycast_update()
		var hit = ray.get_collider()
		print("D4: visible=%s 命中=%s is_key=%s" % [str(vis), hit.name if hit else "无", str(hit == k)])
		ray.queue_free()
	quit(0)
