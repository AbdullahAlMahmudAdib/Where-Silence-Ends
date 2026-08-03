class_name StickHolder
extends Node3D
## 第一人称持有木棍：挂在相机下（画面右下角），无手臂/手部模型。
## 行走时轻微上下/左右摆动（克制、不随帧率抖动）；暂停时停止。
## 仅预留后续敲树动画挂接接口（本轮不实现挥击）。

var _stick_mesh: MeshInstance3D
var _t := 0.0
var _player: Node3D

## 后续敲树动画挂接点（本轮只预留）
var knock_anim_anchor: Node3D


func setup(player: Node3D, cam: Camera3D) -> void:
	_player = player
	name = "HeldItemRoot"
	# 位置：画面右下角（相机局部坐标），不遮挡视野中央、不穿近裁剪面
	position = Vector3(0.42, -0.38, -0.75)
	rotation = Vector3(deg_to_rad(-8.0), deg_to_rad(14.0), deg_to_rad(-6.0))

	var holder := Node3D.new()
	holder.name = "HeldStick"
	holder.position = Vector3.ZERO
	add_child(holder)
	knock_anim_anchor = holder

	# 简化持有模型（圆柱，暗木色）
	_stick_mesh = MeshInstance3D.new()
	_stick_mesh.name = "HeldStickMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.022
	cyl.bottom_radius = 0.03
	cyl.height = 0.85
	cyl.radial_segments = 8
	_stick_mesh.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.24, 0.16)
	mat.roughness = 0.85
	_stick_mesh.material_override = mat
	_stick_mesh.rotation.x = deg_to_rad(-12.0)   # 斜握
	holder.add_child(_stick_mesh)

	visible = false
	cam.add_child(self)


## 显示/隐藏持有木棍
func show_stick(show: bool) -> void:
	visible = show
	_t = 0.0


## 行走摆动：极轻的上下/左右正弦，幅度小，暂停自动停止（节点随场景暂停）
func _process(delta: float) -> void:
	if not visible or _player == null:
		return
	_t += delta
	# 根据移动速度决定摆动幅度（静止基本稳定）
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length() if "velocity" in _player else 0.0
	var amp := clampf(speed / 4.0, 0.0, 1.0) * 0.012
	var t := _t * 2.2
	position.y = -0.38 + sin(t) * amp
	position.x = 0.42 + sin(t * 0.61 + 1.3) * amp * 0.6
