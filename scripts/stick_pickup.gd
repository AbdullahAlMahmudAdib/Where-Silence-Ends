class_name StickPickup
extends StaticBody3D
## 第四盏路灯旁的掉落粗树枝：自然木枝（程序建模，湿润粗糙表面），
## 加入 interactable 组——仅当 letter_read==true 且 has_stick==false 时显示
## "[E] 拾取木棍"。位置固定（第四盏灯杆旁路肩），不随其他系统变化。

signal stick_picked_up   # 玩家拾取时发出（控制器设置状态并显示持有模型）

const STICK_LEN := 1.1      # 长 1.1m（0.8~1.1 上限，更醒目）
const STICK_R := 0.036      # 粗 7.2cm（足以敲打低处树枝，明显可见）

var _controller: Node
var stick_available := false


func setup(controller: Node) -> void:
	_controller = controller
	# 木棍模型：主体圆柱 + 根部小节疤（自然树枝感）
	var mi := MeshInstance3D.new()
	mi.name = "StickMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = STICK_R * 0.8
	cyl.bottom_radius = STICK_R * 1.15
	cyl.height = STICK_LEN
	cyl.radial_segments = 8
	mi.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.47, 0.38, 0.26)   # 湿木材（比泥土亮一档，手电/路灯下可见）
	mat.roughness = 0.7
	mat.metallic = 0.0
	mi.material_override = mat
	# 平躺地面，微倾（自然掉落）
	mi.rotation.x = deg_to_rad(88.0)
	mi.rotation.z = deg_to_rad(14.0)
	mi.position = Vector3(0, 0.015, 0)
	add_child(mi)

	# 交互碰撞体（宽容盒：0.6m 高，玩家低头即可命中）
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.3, 0.6, 0.3)
	col.shape = shape
	col.position = Vector3(0, 0.3, 0)
	add_child(col)
	add_to_group("interactable")


func get_prompt() -> String:
	# 仅读纸条后且未拾取时显示
	if _controller == null:
		return ""
	if not bool(_controller.get("letter_read")) or bool(_controller.get("has_stick")):
		return ""
	return "[E] 拾取木棍"


func interact() -> void:
	if _controller == null:
		return
	if not bool(_controller.get("letter_read")) or bool(_controller.get("has_stick")):
		return
	if not stick_available:
		return
	stick_picked_up.emit()
