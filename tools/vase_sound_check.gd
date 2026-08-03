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
	quit(0)
