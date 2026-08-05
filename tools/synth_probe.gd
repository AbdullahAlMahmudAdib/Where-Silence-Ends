extends SceneTree
## 音频合成 / 程序化贴图单函数耗时（headless）
## 运行：godot --headless --path <project> --script res://tools/synth_probe.gd

var _pt := 0

func _tick(label: String) -> void:
	var now := Time.get_ticks_usec()
	print("PROBE %-24s %8.1f ms" % [label, (now - _pt) / 1000.0])
	_pt = now

func _initialize() -> void:
	var Synth := load("res://scripts/audio_synth.gd")
	var Tex := load("res://scripts/texture_gen.gd")
	_pt = Time.get_ticks_usec()
	# 音频（_ready 链中实际用到的合成）
	Synth.crickets(); _tick("crickets")
	Synth.cicadas(); _tick("cicadas")
	Synth.cicada_call(); _tick("cicada_call")
	Synth.door_creak_open(); _tick("door_creak_open")
	Synth.lamp_hum(); _tick("lamp_hum")
	# 贴图（world_gen 构建链实际用到的）
	Tex.grass(); _tick("tex.grass")
	Tex.dirt(); _tick("tex.dirt")
	Tex.leaf_litter(); _tick("tex.leaf_litter")
	Tex.leaf(); _tick("tex.leaf")
	Tex.bark(); _tick("tex.bark")
	Tex.brick_face(); _tick("tex.brick_face")
	Tex.light_pool(); _tick("tex.light_pool")
	Tex.moon(); _tick("tex.moon")
	quit(0)
