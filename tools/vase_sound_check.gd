extends SceneTree
func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await process_frame
	await process_frame
	var vt: Node = main.vase_throw
	var w: AudioStream = vt.get("whoosh_stream")
	var i: AudioStream = vt.get("impact_stream")
	print("SOUND: whoosh=%s impact=%s" % [w.resource_path if w else "null", i.resource_path if i else "null"])
	# 断言（Phase 4 强化）：两条流必须存在、路径正确且时长 > 0
	var ok: bool = w != null and i != null \
		and w.resource_path == "res://assets/sounds/vase_whoosh.wav" \
		and i.resource_path == "res://assets/sounds/vase_impact.wav" \
		and w.get_length() > 0.0 and i.get_length() > 0.0
	if not ok:
		print("SOUND FAIL: whoosh/impact 资源缺失、路径不符或时长为 0")
		quit(1)
		return
	print("SOUND PASS")
	quit(0)
