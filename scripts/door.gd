class_name Door
extends StaticBody3D
## 红灯笼户的门洞锚点（根节点即 HouseDoorRoot）。
##
## 程序化门框盒与门板盒已删除：它们曾悬在 GLB 前墙外约 1.2m（GLB 前墙
## 比规格面凸出 1.32m，world_gen 以 front-1.32 放置门根），视觉上形成
## 门洞外一套多余的"伪门"，且开门动画只旋转门板盒。GLB（house_01.glb）
## 前墙本身只有门洞开口（宽约 2.0m、高约 3.9m），没有可分离的真门网格。
##
## 现在的门洞即"门"：本节点贴在洞口前缘，只保留
## - 洞口透明静态碰撞：整洞封住，结局前玩家无法进入未制作的室内；
## - 洞口暖光平面（断电/复明联动，灯光亮起时洞口透出室内暖光）。
##
## 玩家对门的唯一交互是 HouseDoorInteractArea（world_gen 创建）→ 敲门 →
## 最终剧情（GirlRevealEvent）。本节点不属于 interactable 组，E 永远无法
## "开门"；结局时门洞无门板可旋转，台词播放完成后直接淡黑进入制作名单。

const AudioSynthScript := preload("res://scripts/audio_synth.gd")

## 门洞几何（局部坐标；门根贴在洞口前缘，即门根 z=0 与世界前墙外表面重合）
const OPENING_CENTER_Y := 1.95    # 洞口竖直中心（高 3.9m，从地面 0 到 3.9）
const OPENING_WIDTH := 2.0        # 洞口宽度（局部 x → 世界 z）
const OPENING_HEIGHT := 3.9       # 洞口高度（世界 y）

var _glow_plane: MeshInstance3D


## 构建门洞锚点（由 world_gen 调用）
func build_door() -> void:
	name = "HouseDoorRoot"

	# 洞口透出的暖光（面向玩家：PlaneMesh FACE_Z 法线 +z 局部 → 世界 -x 朝院/朝路）
	_glow_plane = MeshInstance3D.new()
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.1, 0.07, 0.04)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.68, 0.32)
	glow_mat.emission_energy_multiplier = 1.6
	var glow_mesh := PlaneMesh.new()
	glow_mesh.orientation = PlaneMesh.FACE_Z   # 竖直面（默认 FACE_Y 水平）
	glow_mesh.size = Vector2(1.8, 3.0)
	_glow_plane.mesh = glow_mesh
	_glow_plane.material_override = glow_mat
	_glow_plane.position = Vector3(0, 1.5, 0.04)   # 洞口前缘外约 4cm（不埋进墙体）
	add_child(_glow_plane)

	# 洞口透明静态碰撞：整洞封住（宽度与洞口同宽、通高）。
	# 门洞两侧 0.05m 余量由墙体自身封闭；结局前玩家无法进入未制作的室内。
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(OPENING_WIDTH, OPENING_HEIGHT, 0.3)
	col.shape = shape
	col.position = Vector3(0, OPENING_CENTER_Y, 0)
	add_child(col)


## 断电/复明联动：洞口暖光开关（红灯笼户整体灯光的一部分）。
## on=true 恢复常态亮度 1.6；on=false 全灭（emission 归零）。
func set_interior_glow(on: bool) -> void:
	if _glow_plane == null:
		return
	var m := _glow_plane.material_override as StandardMaterial3D
	if m != null:
		m.emission_energy_multiplier = 1.6 if on else 0.0
