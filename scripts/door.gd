class_name Door
extends StaticBody3D
## 红灯笼户的房门锚点（根节点即 HouseDoorRoot）。
##
## 真实房门几何（house_01.glb）：GLB 整体是单个网格（House，6 个 surface），
## 前墙外表面恰好在规格面 front=-d*0.5（无 1.32m 凸出——凸出的只有门槛，
## 门槛 x∈[-5.575,-5.45]、y∈[0.2,0.4]、z∈[-1.3,1.3]）。墙面上带一扇闭合的
## 木门面板（wood surface 3：门板 1.5m 宽 × 2.3m 高，z∈[-0.75,0.75]、y∈[0,2.3]，
## 嵌在门框内，门框立柱 z≈±0.85、楣梁 y∈[2.36,2.54]）。
##
## 重要：真门面板与窗框共享同一 surface（wood），不是独立网格——无法单独旋转，
## 属于"情况 B"。要做出开门动画，需先在 Blender 中把门板拆成独立对象。
## 本轮不做开门动画：结局链为台词播放完 → 约 0.8s → 淡黑 → 制作名单。
##
## 本节点贴在真实墙面（world_gen 以 front 放置），只保留：
## - 洞口封堵碰撞（整洞 2.0×3.9，结局前玩家无法进入未制作的室内；墙面本身
##   由房屋大碰撞盒封住，此盒确保洞口区域同样被物理封堵）；
## - RealHouseDoorCollision：与真门面板同尺寸的薄碰撞（1.5×2.3），interactable，
##   射线命中真门任意位置都能解析到敲门（与 HouseDoorInteractArea 同一转发）；
## - HouseDoorInteractArea 由 world_gen 创建（紧贴门面 0.06m，覆盖整扇门）。
##
## 曾被误放的"门缝暖光"发光平面（悬在墙外 1.32m 的黄色平面）已删除；
## 断电/复明联动只作用于窗户、红灯笼与门口闪灯。

const DoorInteractAreaScript := preload("res://scripts/door_interact_area.gd")

## 门洞几何（局部坐标；门根 z=0 与真实墙外表面重合）
const OPENING_CENTER_Y := 1.95    # 洞口竖直中心（高 3.9m，从地面 0 到 3.9）
const OPENING_WIDTH := 2.0        # 洞口宽度（局部 x → 世界 z）
const OPENING_HEIGHT := 3.9       # 洞口高度（世界 y）
## 真门面板几何（GLB wood surface：门板盒 1.5×2.3，前表面比墙面凸出 0.13m）
const DOOR_PANEL_W := 1.5         # 门板宽度（局部 x → 世界 z）
const DOOR_PANEL_H := 2.3         # 门板高度（世界 y）
const DOOR_PANEL_FRONT := 0.13    # 门板前表面距门根（局部 +z → 世界 -x 朝玩家）


## 构建房门锚点（由 world_gen 调用）
func build_door() -> void:
	name = "HouseDoorRoot"

	# 洞口透明静态碰撞：整洞封住（宽度与洞口同宽、通高）。
	# 门洞两侧 0.05m 余量由墙体自身封闭；结局前玩家无法进入未制作的室内。
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(OPENING_WIDTH, OPENING_HEIGHT, 0.3)
	col.shape = shape
	col.position = Vector3(0, OPENING_CENTER_Y, 0)
	add_child(col)

	# 真门面板碰撞（RealHouseDoorCollision）：与 GLB 门板同尺寸、贴面板位置。
	# interactable（脚本同交互区）→ 射线命中真门任意可见部分都解析为敲门。
	var door_body := DoorInteractAreaScript.new()
	door_body.name = "RealHouseDoorCollision"
	door_body.position = Vector3(0, DOOR_PANEL_H * 0.5, DOOR_PANEL_FRONT - 0.05)
	add_child(door_body)
	var body_col := CollisionShape3D.new()
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(DOOR_PANEL_W, DOOR_PANEL_H, 0.1)
	body_col.shape = body_shape
	door_body.add_child(body_col)
