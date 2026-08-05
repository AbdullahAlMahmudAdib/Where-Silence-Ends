extends SceneTree
## 隔离测量：系统节点 setup 的独立成本（无世界生成干扰）
## 运行：godot --headless --path <project> --script res://tools/systems_probe.gd

var _pt := 0

func _tick(label: String) -> void:
	var now := Time.get_ticks_usec()
	print("SYS %-28s %8.1f ms" % [label, (now - _pt) / 1000.0])
	_pt = now

func _initialize() -> void:
	var MainScript := load("res://scripts/main.gd")
	var main := Node3D.new()
	main.set_script(MainScript)
	root.add_child(main)

	_pt = Time.get_ticks_usec()
	var Sub := load("res://ui/subtitle_system.tscn")
	_tick("load subtitle tscn")
	var ss := (Sub as PackedScene).instantiate()
	_tick("subtitle instantiate")
	main.add_child(ss)
	_tick("subtitle add_child")

	var FW := load("res://scripts/father_whisper_event.gd")
	var fw: Node = FW.new()
	fw.call("setup", main)
	_tick("whisper setup")
	main.add_child(fw)
	_tick("whisper add_child")

	var VT := load("res://scripts/vase_throw_controller.gd")
	var vt: Node = VT.new()
	vt.call("setup", main)
	_tick("vase setup")
	main.add_child(vt)
	_tick("vase add_child")

	var GR := load("res://scripts/girl_reveal_event.gd")
	var gr: Node = GR.new()
	gr.call("setup", main)
	_tick("girl setup")
	main.add_child(gr)
	_tick("girl add_child")

	var UI := load("res://scripts/ui.gd")
	var ui: Node = UI.new()
	ui.call("setup", main)
	_tick("ui setup+build")
	main.add_child(ui)
	_tick("ui add_child")
	quit(0)
