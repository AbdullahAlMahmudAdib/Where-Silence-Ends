extends SceneTree
## 临时：真实窗口截图（中/英各一张），供目检后删除

func _shot(path: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("SHOT SAVED: ", path)

func _initialize() -> void:
	var S := root.get_node("Settings")
	S.set_locale("zh_CN")
	var menu: Node = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await create_timer(2.2, true).timeout
	_shot("C:/Users/pc/AppData/Local/Temp/menu_shot_zh.png")
	S.set_locale("en")
	await create_timer(0.6, true).timeout
	_shot("C:/Users/pc/AppData/Local/Temp/menu_shot_en.png")
	quit(0)
