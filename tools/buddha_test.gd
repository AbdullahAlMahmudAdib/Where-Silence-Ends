extends SceneTree
## 佛影 v004 验证（正式模型）：延迟生成 + 触发双闪 + 淡出删除 + FPS 采样。
## v004 变更：佛像在玩家到达第二个路灯（z≤59）时才生成（开局不加载 121MB 高模）；
## 双闪显影后 5s 慢速淡出并直接删除（释放资源）。
## 运行：godot --path <project> --script res://tools/buddha_test.gd

var main: Node
var storm: Node
var buddha: Node
var player: Node3D
var _fps_sum := 0.0
var _fps_n := 0
var _fps_sum_road := 0.0
var _fps_n_road := 0
var _fps_sum_post := 0.0       # 显影完成后（佛像淡出/已删除）的道路前方视角
var _fps_n_post := 0
var _fps_sum_flash := 0.0      # 只统计闪电帧（storm._flash > 0.3）
var _fps_n_flash := 0
var _looking_road := false     # 采样切到"望向道路前方"视角后为 true
var _post_reveal := false      # 显影闪电结束后

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_sample_fps)
	_run()

func _sample_fps() -> void:
	if storm != null and storm.get("state") == 2 and storm.get("_rain_level") > 0.9:
		if storm.get("_flash") > 0.3:
			_fps_sum_flash += Engine.get_frames_per_second()
			_fps_n_flash += 1
		if _post_reveal:
			_fps_sum_post += Engine.get_frames_per_second()
			_fps_n_post += 1
		elif _looking_road:
			_fps_sum_road += Engine.get_frames_per_second()
			_fps_n_road += 1
		else:
			_fps_sum += Engine.get_frames_per_second()
			_fps_n += 1

func _shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP SHOT " + path + "（headless 无显示输出）")
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("SAVED " + path)

func _run() -> void:
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	player = main.player
	storm = main.storm
	buddha = main.buddha

	# 1) 延迟生成检查：开局佛像不存在，玩家走到第二个路灯（z≤59）后构建
	# （121MB GLB 后台线程加载实测约 18.2s，_try_spawn 每帧重试，资源就绪即生成——
	# 轮询等待 30s 并记录实际加载时间；同时等渐进队列清空，保证下方 AABB 覆盖全部部件）
	print("BUDDHA 开局: buddha_root=%s（应 null，未生成）" % str(buddha.get("buddha_root")))
	player.global_position = Vector3(0, 0.1, 58.0)
	var tw := 0.0
	while tw < 30.0:
		var broot0: Node3D = buddha.get("buddha_root")
		if broot0 != null and int(buddha.get("_spawn_queue").size()) == 0:
			break
		await create_timer(0.2, true).timeout
		tw += 0.2
	var broot: Node3D = buddha.get("buddha_root")
	if broot == null:
		print("FAIL: 到达第二个路灯（z=58）后佛影未生成（30s 超时，buddha_root=null）")
		quit(1)
		return
	print("BUDDHA 延迟生成: OK（z=58 触发构建，%.1fs 内资源就绪，开局未加载）" % tw)

	# 2) 回观察区触发断电 → 雷暴；等待 ARMED 或 REVEALED。
	# ARMED 是瞬态（玩家默认朝前望佛时可能同窗口内连续发生），0.1s 轮询可能只
	# 观察到 REVEALED——两者都视为"已武装"通过，不依赖必须采样到 ARMED。
	player.global_position = Vector3(0, 0.1, 30.0)
	var t := 0.0
	var armed_seen := 0
	while t < 40.0:
		var st: int = int(buddha.get("state"))
		if st >= 1:   # ARMED 或 REVEALED
			armed_seen = st
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	if int(buddha.get("state")) < 1:
		print("FAIL: 未进入 ARMED/REVEALED（40s 超时，state=%s）" % buddha.state_name())
		quit(1)
		return
	if armed_seen == 2:
		print("BUDDHA: 观察时已处于 REVEALED（ARMED 瞬态未采样到，属正常时序）")

	# 3) 客观项：佛像世界包围盒/位置/高度/距离
	var aabb := AABB()
	var first := true
	for mi in broot.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.get_aabb()
		b = mi.global_transform * b
		aabb = b if first else aabb.merge(b)
		first = false
	var dist: float = player.global_position.distance_to(broot.global_position)
	print("BUDDHA: world_origin=%s size=%s 总高=%.1fm 距离玩家=%.1fm" % [aabb.position, aabb.size, aabb.size.y, dist])
	print("BUDDHA 位置检查: x=%.1f（应≈0 道路中轴） z=%.1f（应 < -100 道路尽头远处）" % [broot.global_position.x, broot.global_position.z])
	print("BUDDHA 高度检查: %.1fm（应≈80，BUDDHA_HEIGHT） 距离检查: %.1fm（应 100~180m）" % [aabb.size.y, dist])
	# 断言（Phase 4 强化）：高度/轴线/距离不符必须失败
	if absf(aabb.size.y - 80.0) > 2.0 or absf(broot.global_position.x) > 0.5 \
			or broot.global_position.z > -100.0 or dist < 100.0 or dist > 180.0:
		print("FAIL: 佛像客观项不符（高=%.1f x=%.1f z=%.1f 距=%.1f）" % [aabb.size.y, broot.global_position.x, broot.global_position.z, dist])
		quit(1)
		return

	# 4) 望向佛像（= 望向道路前方）→ REVEALED → 受控双闪（此后 FPS 采样进入"道路前方"桶）
	_looking_road = true
	if int(buddha.get("state")) == 1:   # 仍 ARMED：主动朝前望触发
		player.look_at(broot.global_position, Vector3.UP)
	t = 0.0
	while t < 5.0:
		if int(buddha.get("state")) == 2:   # REVEALED
			break
		await create_timer(0.02, true).timeout
		t += 0.02
	print("BUDDHA 触发时点积: dot=%.2f（阈值 0.30，佛影在正前方看路即触发）" % buddha.get("_last_dot"))
	# 断言（Phase 4 强化）：必须进入 REVEALED
	if int(buddha.get("state")) != 2:
		print("FAIL: 未进入 REVEALED（state=%s）" % buddha.state_name())
		quit(1)
		return

	# 截图 1/2：闪电前与第二闪强度峰值。若 REVEALED 后双闪已在轮询间隙执行完
	# （_flash_in<0），峰值不可重现——跳过抓拍（佛影出现/淡出/删除链已由后续断言覆盖）。
	var flash_pending: float = float(buddha.get("_flash_in"))
	if flash_pending >= 0.0:
		await _shot("res://tools/buddha_shadow_before.png")
		t = 0.0
		var caught := false
		while t < 6.0:
			if storm.get("_flash") > 0.8:
				await _shot("res://tools/buddha_shadow_peak.png")
				print("BUDDHA 峰值抓拍: flash=%.2f" % storm.get("_flash"))
				caught = true
				break
			await create_timer(0.005, true).timeout
			t += 0.005
		if not caught:
			print("FAIL: 未抓到佛影闪电峰值（_flash_in=%.1f，双闪应已执行）" % flash_pending)
			quit(1)
			return
	else:
		print("BUDDHA: 双闪已在轮询间隙完成（_flash_in=%.1f），跳过闪电前/峰值抓拍" % flash_pending)

	# 等待闪电结束并恢复黑暗
	t = 0.0
	while t < 3.0:
		if storm.get("_flash") < 0.01:
			break
		await create_timer(0.02, true).timeout
		t += 0.02
	await create_timer(1.5, true).timeout
	await _shot("res://tools/buddha_shadow_after.png")

	# 5) 防重入：离开道路区段再返回（佛像可能在淡出/已删除，只用 state/flashes 检查）
	player.global_position = Vector3(0, 0.1, 70.0)
	await create_timer(1.0, true).timeout
	player.global_position = Vector3(0, 0.1, 30.0)
	await create_timer(3.0, true).timeout
	print("BUDDHA 防重入: state=%s flashes=%d（应 REVEALED/1）" % [buddha.state_name(), int(buddha.get("stats")["flashes"])])
	# 断言（Phase 4 强化）：双闪恰一次、防重入状态正确（子节点数与淡出时序相关，不作硬断言）
	if int(buddha.get("state")) != 2 or int(buddha.get("stats")["flashes"]) != 1:
		print("FAIL: 防重入不符（state=%s flashes=%s）" % [buddha.state_name(), str(buddha.get("stats")["flashes"])])
		quit(1)
		return
	print("BUDDHA 节点数检查: 子节点=%d（应为 2：RevealArea/共鸣；BuddhaRoot 淡出后删除）" % buddha.get_child_count())

	# 6) 淡出删除验证：双闪结束后 0.5s 起 5s 淡出 → buddha_root 应被删除
	t = 0.0
	while t < 10.0:
		if buddha.get("buddha_root") == null:
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	print("BUDDHA 淡出删除: buddha_root=%s（应 null，已释放 121MB 高模）" % str(buddha.get("buddha_root")))
	if buddha.get("buddha_root") != null:
		print("FAIL: 淡出后佛像未被删除")
		quit(1)
		return

	# 月光/曝光恢复
	print("BUDDHA 恢复: moon=%.2f exposure=%.2f（应 0.45/0.9）" % [main.moon_light.light_energy, main.environment.tonemap_exposure])
	# 断言（Phase 4 强化）：显影后月光/曝光必须恢复
	if absf(main.moon_light.light_energy - 0.45) > 0.02 or absf(main.environment.tonemap_exposure - 0.9) > 0.02:
		print("FAIL: 月光/曝光未恢复（moon=%.2f exposure=%.2f）" % [main.moon_light.light_energy, main.environment.tonemap_exposure])
		quit(1)
		return
	# 显影后（佛像已删除）的道路前方视角采样 3s
	_post_reveal = true
	await create_timer(3.0, true).timeout
	_post_reveal = false

	print("FPS_DEFAULT=%.1f FPS_ROAD_REVEAL=%.1f FPS_ROAD_POST_AFTER_DELETE=%.1f FPS_FLASH_FRAMES=%.1f" % [_fps_sum / maxf(_fps_n, 1), _fps_sum_road / maxf(_fps_n_road, 1), _fps_sum_post / maxf(_fps_n_post, 1), _fps_sum_flash / maxf(_fps_n_flash, 1)])
	print("BUDDHA TEST PASS")
	print("BUDDHA TEST DONE")
	quit(0)
