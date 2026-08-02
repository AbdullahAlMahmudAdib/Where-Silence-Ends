extends SceneTree

func _initialize() -> void:
	var methods := AudioServer.get_method_list()
	for m in methods:
		var n: String = m.name
		if "peak" in n or "listener" in n or "bus" in n and "volume" in n:
			print("AudioServer.%s" % n)
	quit(0)
