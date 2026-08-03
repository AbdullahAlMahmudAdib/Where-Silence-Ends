class_name LeafSwishPoint
extends StaticBody3D
## 敲树叶丛交互点：挂在 TreeKeyEvent 下，get_prompt/interact 转发到事件控制器。
## 玩家射线命中本节点即可交互（方法在命中的节点上）。

var owner_event: Node   # TreeKeyEvent


func get_prompt() -> String:
	if owner_event == null:
		return ""
	return owner_event.get_prompt()


func interact() -> void:
	if owner_event != null:
		owner_event.interact()
