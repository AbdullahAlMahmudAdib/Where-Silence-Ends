extends SceneTree
## 临时 API 探测2：GPUParticles3D transform_align / trail；ParticleProcessMaterial 曲线属性

func _initialize() -> void:
	var g := GPUParticles3D.new()
	print("== GPUParticles3D ==")
	for p in g.get_property_list():
		var n: String = p.name
		if n.contains("transform") or n.contains("trail") or n.contains("amount_ratio") or n.contains("local") or n.contains("random"):
			print("  %s : %s" % [n, p.type])
	print("  transform_align enum: %s" % str(g.get("transform_align")))
	var pm := ParticleProcessMaterial.new()
	print("== ParticleProcessMaterial ==")
	for p in pm.get_property_list():
		var n: String = p.name
		if n.contains("ramp") or n.contains("curve") or n.contains("random") or n.contains("color"):
			print("  %s : %s" % [n, p.type])
	quit(0)
