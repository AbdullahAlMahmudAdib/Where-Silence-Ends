extends Node3D
## 落叶系统：约 60 片叶子在巷道上空飘落、打旋、随风飘走。
## 每片叶子是一张 billboard 四边形（面向相机），在路灯灯光里被照亮。

const COUNT := 60
const AREA := Vector3(22.0, 6.0, 190.0)  # 覆盖整条巷子的包围盒

const TextureGenScript := preload("res://scripts/texture_gen.gd")

var _leaves: Array[MeshInstance3D] = []
var _vels: Array[Vector3] = []
var _sways: Array[Vector2] = []  # x: 摇摆相位 y: 摇摆速度
var _mats: Array[StandardMaterial3D] = []
var _tex: Texture2D
var _t := 0.0


func _ready() -> void:
	_tex = TextureGenScript.leaf()
	for i in COUNT:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_texture = _tex
		var shade := 0.75 + randf() * 0.25
		m.albedo_color = Color(shade, shade * 1.02, shade * 0.9, 1.0)
		m.roughness = 1.0
		_mats.append(m)

		var q := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		var s := randf_range(0.055, 0.13)
		mesh.size = Vector2(s, s * 1.5)
		q.mesh = mesh
		q.material_override = m
		add_child(q)
		_leaves.append(q)
		_vels.append(Vector3.ZERO)
		_sways.append(Vector2(randf() * TAU, randf_range(0.8, 2.2)))
		_respawn(i, true)


func _respawn(i: int, anywhere: bool) -> void:
	var pos := Vector3(
		randf_range(-AREA.x * 0.5, AREA.x * 0.5),
		randf_range(AREA.y * 0.3, AREA.y),
		randf_range(-AREA.z * 0.5, AREA.z * 0.5))
	if not anywhere:
		# 重生在道路上空，让叶子继续在灯光里飘
		pos = Vector3(randf_range(-5.0, 5.0), randf_range(3.0, 7.0), randf_range(-AREA.z * 0.5, AREA.z * 0.5))
	_leaves[i].position = pos
	_leaves[i].scale = Vector3.ONE * randf_range(0.7, 1.3)
	_vels[i] = Vector3(randf_range(-0.4, 0.4), randf_range(-0.12, -0.05), randf_range(-0.6, -0.3))


func _process(delta: float) -> void:
	_t += delta
	# 全局风（与天气同步的漂移）
	var wind := Vector3(0.5 + 0.8 * sin(_t * 0.3), 0.0, -1.0 + 0.6 * sin(_t * 0.19))
	for i in COUNT:
		var sway := _sways[i]
		var v := _vels[i]
		v.x += (wind.x + 0.35 * sin(sway.x) * 0.5 - v.x * 0.6) * delta * 2.5
		v.z += (wind.z * 0.4 + 0.3 * sin(sway.x * 1.3 + 2.0) - v.z * 0.8) * delta * 2.5
		v.y -= 0.35 * delta  # 缓慢下落
		sway.x += sway.y * delta
		_vels[i] = v
		var leaf := _leaves[i]
		leaf.position += v * delta
		# 叶片自旋（billboard 模式下旋转会被覆盖，改用轻微缩放模拟翻面）
		var s := 0.8 + 0.35 * sin(sway.x * 0.7)
		leaf.scale = Vector3(s, 1.0 / maxf(s, 0.5), 1.0)
		if leaf.position.y < -0.6:
			_respawn(i, false)
