extends SceneTree
## 起点村道口铁门渲染截图：
## ① 远景：站路灯下望向村口（无手电）——月光/灯池下的铁门剪影
## ② 近景 + 手电——湿润铁面与锈斑细节
## ③ 雷暴湿润状态（强制 wetness=1 预览 storm "iron" 分支后的反光）
## 运行：godot --path <project> --resolution 1280x720 --script res://tools/gate_shot.gd

func _shot(player: Node3D, path: String) -> void:
	root.get_texture().get_image().save_png(path)
	print("SHOT SAVED: %s" % path)

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.5, true).timeout
	main.ui._start_game()
	var player: Node3D = main.player
	player.input_enabled = false
	var light3d: Node3D = player.get("flashlight") as Node3D

	# ① 远景：路灯下望村口铁门（门在 z=111，第一盏路灯 z=110）
	player.set("_flash_on", false)
	light3d.visible = false
	player.global_position = Vector3(0.0, 1.62, 99.0)
	player.rotation.y = PI   # 面向 +z（朝门）
	await create_timer(0.8, true).timeout
	_shot(player, "res://tools/gate_shot_far.png")

	# ② 近景 + 手电
	player.global_position = Vector3(0.0, 1.62, 105.0)
	player.set("_flash_on", true)
	light3d.visible = true
	await create_timer(0.8, true).timeout
	_shot(player, "res://tools/gate_shot_flash.png")

	# ③ 雷暴湿润状态（只调材质，不影响光照）
	main.storm.set("_wetness", 1.0)
	main.storm.call("_apply_wetness")
	await create_timer(0.8, true).timeout
	_shot(player, "res://tools/gate_shot_wet.png")

	# ④ 左门柱 + 路灯关系近景（验证不遮挡灯体）
	player.global_position = Vector3(-1.6, 1.62, 103.5)
	player.rotation.y = PI * 0.78   # 略偏左看柱与灯
	await create_timer(0.8, true).timeout
	_shot(player, "res://tools/gate_shot_pillar.png")

	print("GATE SHOT DONE")
	quit(0)
