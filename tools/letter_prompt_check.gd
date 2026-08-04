extends SceneTree
func _initialize() -> void:
	var S: Node = get_root().get_node("Settings")
	if S != null:
		S.call("set_locale", "zh_CN")   # 提示断言为中文：测试确定性
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	var player: Node3D = main.player
	var whisper: Node = main.father_whisper
	var vt: Node = main.vase_throw
	var n := int(22050 * 0.3)
	var data := PackedByteArray(); data.resize(n * 2)
	for i in n: data.encode_s16(i * 2, int(1500.0 * sin(TAU * 90.0 * i / 22050.0)))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = 22050; w.stereo = false; w.data = data
	whisper.daughter_whisper_stream = w
	vt.whoosh_stream = w
	vt.impact_stream = w
	player.global_position = Vector3(0.3, 0.1, 25.0)
	main.storm.set("state", 2)
	whisper._on_reveal_finished()
	var t := 0.0
	while t < 8.0:
		if bool(vt.get("letter_available")): break
		await create_timer(0.05, true).timeout
		t += 0.05
	var paper: Node3D = vt.get("_letter_paper")
	# 模拟玩家射线命中（低头 35° 1.8m 外）
	var ray := RayCast3D.new()
	ray.target_position = Vector3(0, -tan(deg_to_rad(35.0)) * 1.8, -1.8)
	ray.collision_mask = 3
	get_root().add_child(ray)
	var pp: Vector3 = paper.global_position
	ray.global_position = Vector3(pp.x, 1.62, pp.z + 1.8)
	ray.force_raycast_update()
	var hit = ray.get_collider()
	var is_paper: bool = hit == paper
	var has_prompt: bool = hit != null and hit.has_method("get_prompt")
	var prompt: String = hit.get_prompt() if has_prompt else ""
	var has_interact: bool = hit != null and hit.has_method("interact")
	print("PROMPT: 命中根节点=%s 有get_prompt=%s 提示='%s' 有interact=%s" % [str(is_paper), str(has_prompt), prompt, str(has_interact)])
	# 完整交互链：E → interact → UI 打开
	if has_interact:
		hit.interact()
		await process_frame
		print("PROMPT: E 交互后 ui_open=%s letter_read=%s" % [str(vt.get("letter_ui_open")), str(vt.get("letter_read"))])
	if not is_paper or not has_prompt or prompt != "[E] 查看纸条" or not has_interact or not bool(vt.get("letter_ui_open")):
		print("PROMPT FAIL")
		quit(1)
	print("PROMPT TEST: PASS")
	quit(0)
