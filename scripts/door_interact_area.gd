class_name DoorInteractArea
extends StaticBody3D
## HouseDoorInteractArea：房门唯一的人工交互体（interactable 组）。
## 覆盖整扇门的中心区域（门板全高+全宽，不含门框/装饰），挂在 HouseDoorRoot 下，
## 位于门板外侧（院内侧）约 0.2m——射线命中门的任意可见部分都解析到这里，
## 门框、门锁、上半门板等小碰撞体不会抢走交互。
## 碰撞层=2（仅交互射线命中，不参与玩家物理移动，也不会挡路）。
## 交互条件与敲门逻辑全部转发到剧情控制器（GirlRevealEvent，owner_event）。

var owner_event: Node   # GirlRevealEvent（最终阶段控制器）


func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 2     # 仅射线层：不挡玩家移动/其他碰撞
	collision_mask = 0


func get_prompt() -> String:
	if owner_event == null:
		return ""
	return owner_event.get_door_prompt()


func interact() -> void:
	if owner_event != null:
		owner_event.knock()
