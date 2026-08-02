extends SceneTree
## 临时探测：GeometryInstance3D 阴影相关属性

func _initialize() -> void:
	var mi := MeshInstance3D.new()
	for p in mi.get_property_list():
		var n: String = p.name
		if "shadow" in n or "gi" in n or "cast" in n:
			print("  %s : %s" % [n, p.type])
	quit(0)
