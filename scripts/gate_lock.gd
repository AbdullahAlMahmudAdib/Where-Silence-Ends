class_name GateLock
extends StaticBody3D
## 院门门锁交互体：挂在门板自由端外侧的小碰撞体（interactable 组）。
## 玩家相机射线命中它才显示提示/交互——门板本身不参与交互，
## 保证"对准门锁位置"才能操作，不会整扇门都可交互。
## 挂在门板节点下随门旋转；开门后转入院内，自然离开交互位。

var owner_gate: Node3D   # CourtyardGate


func _ready() -> void:
	add_to_group("interactable")


func get_prompt() -> String:
	return owner_gate.get_prompt_for_lock() if owner_gate != null else ""


func interact() -> void:
	if owner_gate != null:
		owner_gate.interact_lock()
