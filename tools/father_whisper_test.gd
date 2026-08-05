extends SceneTree
## 女孩童声事件验证（headless）：测试 A~E。
## 用程序生成的低音量正弦探针音频验证播放管道；最终女孩童声由用户提供（daughter_whisper_stream）。
## 运行：godot --headless --path <project> --script res://tools/father_whisper_test.gd

var main: Node
var storm: Node
var buddha: Node
var fw: Node
var player: Node3D
var play_count := 0
var reveal_t := -1.0
var play_t := -1.0

func _make_probe() -> AudioStreamWAV:
	# 1s 60Hz 低音量正弦（仅测试播放管道，非最终女孩童声）
	var n := 22050
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := int(3000.0 * sin(TAU * 60.0 * i / 22050.0))
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.stereo = false
	w.data = data
	return w

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()

func _run() -> void:
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	player = main.player
	storm = main.storm
	buddha = main.buddha
	fw = main.father_whisper
	if fw.daughter_whisper_stream == null:
		print("WHISPER FAIL: 默认女孩童声资源未加载（setup 应已加载 assets/sounds/daughter_whisper.ogg）")
		quit(1)
		return
	print("WHISPER: 默认女孩童声资源已加载（时长 %.2fs）" % fw.daughter_whisper_stream.get_length())
	fw.whisper_played.connect(func() -> void:
		play_count += 1
		play_t = Time.get_ticks_msec() / 1000.0)
	buddha.buddha_reveal_finished.connect(func() -> void:
		reveal_t = Time.get_ticks_msec() / 1000.0)

	# ---- 佛影生成（第二个路灯，渐进）----
	# 121MB GLB 后台加载实测约 18.2s：轮询窗口 30s（大于实际加载时间），记录实际等待
	player.global_position = Vector3(0, 0.1, 58.0)
	var t := 0.0
	while t < 30.0:
		if buddha.get("buddha_root") != null and buddha.get("_spawn_queue").size() == 0:
			break
		await create_timer(0.2, true).timeout
		t += 0.2
	if buddha.get("buddha_root") == null:
		print("WHISPER FAIL A: 佛影未生成（30s 超时，state=%s）" % buddha.state_name()); quit(1); return
	print("WHISPER: 佛影已生成（%.1fs 内资源就绪）" % t)

	# ---- 观察区 → 断电 → 雷暴 → ARMED ----
	player.global_position = Vector3(0, 0.1, 30.0)
	t = 0.0
	while t < 40.0:
		if int(buddha.get("state")) >= 1:   # ARMED 或 REVEALED（玩家默认望向佛，可能同窗口内连续发生）
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	if int(buddha.get("state")) < 1:
		print("WHISPER FAIL A: 未进入 ARMED"); quit(1); return

	# ---- REVEALED：望向佛 ----
	player.look_at(buddha.get("buddha_root").global_position, Vector3.UP)
	t = 0.0
	while t < 5.0:
		if buddha.get("state") == 2:
			break
		await create_timer(0.02, true).timeout
		t += 0.02
	if buddha.get("state") != 2:
		print("WHISPER FAIL A: 未进入 REVEALED"); quit(1); return

	# ---- 测试 A：等播放，检查 0.9~1.2s 延迟与单次 ----
	t = 0.0
	while t < 12.0:
		if play_count >= 1:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	if play_count < 1:
		print("WHISPER FAIL A: 未播放"); quit(1); return
	var delay := play_t - reveal_t
	print("WHISPER A: 佛影消失→女孩童声延迟=%.2fs（应 0.9~1.2）" % delay)
	if delay < 0.9 or delay > 1.2:
		print("WHISPER FAIL A: 延迟超窗"); quit(1); return

	# ---- 测试 B：声源在玩家左侧世界空间 ----
	var p: AudioStreamPlayer3D = fw.get_node_or_null("GirlVoicePlayer")
	if p == null:
		print("WHISPER FAIL B: 播放器不存在"); quit(1); return
	var rel: Vector3 = p.global_position - player.global_position
	var cam: Camera3D = player.get("camera") as Camera3D
	var left: Vector3 = -cam.global_transform.basis.x
	var fwd: Vector3 = -cam.global_transform.basis.z
	var horiz: Vector3 = rel; horiz.y = 0.0
	var hdist := horiz.length()
	var left_dot: float = horiz.normalized().dot(left)
	var back_dot: float = horiz.normalized().dot(fwd)
	print("WHISPER B: 水平距离=%.1fm 左侧点积=%.2f（应>0） 后方点积=%.2f（应<0） 高度=%.2fm" % [hdist, left_dot, back_dot, rel.y])
	if hdist < 5.0 or hdist > 7.5 or left_dot < 0.5 or back_dot > -0.05 or rel.y < 1.0 or rel.y > 1.6:
		print("WHISPER FAIL B: 声源位置不符合左侧偏后"); quit(1); return
	var fixed_pos: Vector3 = p.global_position

	# ---- 测试 C：玩家移动，声源固定 ----
	player.global_position = Vector3(3.0, 0.1, 35.0)
	await create_timer(0.2, true).timeout
	var moved: bool = p.global_position.distance_to(fixed_pos) < 0.01
	print("WHISPER C: 玩家移动后声源位置固定=%s（应 true，世界坐标不跟随）" % str(moved))
	if not moved:
		print("WHISPER FAIL C: 声源跟随了玩家"); quit(1); return

	# ---- 测试 D：暂停/恢复不重复 ----
	paused = true
	await create_timer(1.0, true).timeout   # 暂停中真实时间 1s（process_always）
	paused = false
	await create_timer(1.0, true).timeout
	print("WHISPER D: 暂停恢复后播放次数=%d（应 1）" % play_count)
	if play_count != 1:
		print("WHISPER FAIL D: 暂停恢复后重复播放"); quit(1); return

	# ---- 测试 E：重复进出触发区不重复 ----
	for i in 3:
		player.global_position = Vector3(0, 0.1, 70.0)
		await create_timer(0.4, true).timeout
		player.global_position = Vector3(0, 0.1, 30.0)
		player.look_at(buddha.get("buddha_root").global_position if buddha.get("buddha_root") != null else Vector3(0, 30, -120), Vector3.UP)
		await create_timer(0.5, true).timeout
	print("WHISPER E: 重复进出后播放次数=%d（应 1） triggered=%s" % [play_count, str(fw.get("daughter_whisper_triggered"))])
	if play_count != 1:
		print("WHISPER FAIL E: 重复触发"); quit(1); return

	print("WHISPER TEST: ALL PASS")
	quit(0)
