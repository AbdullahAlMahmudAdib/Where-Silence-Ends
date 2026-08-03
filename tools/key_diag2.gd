extends SceneTree
func _initialize() -> void:
	var k: Node = (load("res://scripts/key_pickup.gd") as GDScript).new()
	get_root().add_child(k)
	await process_frame
	var names: Array = []; for c in k.get_children(): names.append(c.name); print("DIAG2: 子节点=%s" % str(names))
	print("DIAG2: 可见=%s 层=%s" % [k.visible, k.collision_layer])
	quit(0)
