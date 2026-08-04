class_name KeyPickup
extends StaticBody3D
## 钥匙世界物件：程序建模（钥匙环 + 柄，金属材质），带黄色轮廓。
## 敲树后由 TreeKeyEvent 掉落到地面并激活拾取。
## 加入 interactable 组——仅 key_ready 且未被拾取时显示 "[E] 拾取钥匙"。

signal key_picked_up

var _outline: MeshInstance3D
var key_ready := false   # 落稳后才可拾取


func _ready() -> void:
	# 钥匙模型：钥匙环（Torus）+ 柄（Box），金属材质（手电下反光）
	var mi := MeshInstance3D.new()
	mi.name = "KeyMesh"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.022
	torus.outer_radius = 0.04
	mi.mesh = torus
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.72, 0.62, 0.38)   # 旧铜钥匙
	metal.roughness = 0.35
	metal.metallic = 0.85
	mi.material_override = metal
	mi.position = Vector3(0, 0.02, 0)
	add_child(mi)

	var stem := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.016, 0.06, 0.03)
	stem.mesh = bm
	stem.material_override = metal
	stem.position = Vector3(0, -0.035, 0.03)
	stem.rotation.x = deg_to_rad(20.0)
	add_child(stem)

	# 交互碰撞体（宽容盒：覆盖地面到 0.9m 高——玩家 1~2m 外低头 35~60° 均可命中）
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.3, 0.85, 0.3)
	col.shape = shape
	col.position = Vector3(0, 0.5, 0)
	add_child(col)
	add_to_group("interactable")

	# 黄色轮廓副本（双面放大；默认隐藏）
	_outline = MeshInstance3D.new()
	_outline.name = "KeyOutline"
	var om := TorusMesh.new()
	om.inner_radius = 0.022 * 0.92
	om.outer_radius = 0.045
	_outline.mesh = om
	var omat := StandardMaterial3D.new()
	omat.albedo_color = Color(0.98, 0.80, 0.38, 0.85)
	omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.cull_mode = BaseMaterial3D.CULL_DISABLED
	omat.roughness = 0.8
	_outline.material_override = omat
	_outline.position = mi.position
	_outline.visible = false
	add_child(_outline)

	visible = false   # 初始藏于叶丛，敲树后掉落时显示


func activate_pickup() -> void:
	key_ready = true


func get_prompt() -> String:
	if not key_ready:
		return ""
	return tr("INTERACT_PICK_UP_KEY")


func interact() -> void:
	if not key_ready:
		return
	key_picked_up.emit()


func set_outlined(on: bool) -> void:
	if _outline != null:
		_outline.visible = on
