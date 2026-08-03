extends SceneTree
## 佛影 v002 验证（验证后删除）：同机位三张截图（闪电前/峰值/结束后）+ 客观检查。
## v002：佛影位于玩家前方道路尽头远处（x≈0、z<0），不再位于左侧树林。
## 运行：godot --path <project> --script res://tools/buddha_test.gd

var main: Node
var storm: Node
var buddha: Node
var player: Node3D
var HIDE_BUDDHA := OS.get_environment("BUDDHA_HIDE") == "1"   # 可见性对比：BUDDHA_HIDE=1 时隐藏佛像拍峰值
var _fps_sum := 0.0
var _fps_n := 0
var _fps_sum_road := 0.0
var _fps_n_road := 0
var _fps_sum_post := 0.0       # 显影完成后（无闪电帧）的道路前方视角
var _fps_n_post := 0
var _fps_sum_nobud := 0.0
var _fps_n_nobud := 0
var _fps_sum_flash := 0.0      # 只统计闪电帧（storm._flash > 0.3）
var _fps_n_flash := 0
var _looking_road := false     # 采样切到"望向道路前方"视角后为 true
var _post_reveal := false      # 显影闪电结束后
var _hidden_buddha := false    # 佛影隐藏后（边际成本测量）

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
		if _hidden_buddha:
			_fps_sum_nobud += Engine.get_frames_per_second()
			_fps_n_nobud += 1
		elif _post_reveal:
			_fps_sum_post += Engine.get_frames_per_second()
			_fps_n_post += 1
		elif _looking_road:
			_fps_sum_road += Engine.get_frames_per_second()
			_fps_n_road += 1
		else:
			_fps_sum += Engine.get_frames_per_second()
			_fps_n += 1

func _shot(path: String) -> void:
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

	# 触发断电 → 雷暴；玩家停在道路区段内（z 0~60 内），面朝道路前方（-Z，佛影方向）
	player.global_position = Vector3(0, 0.1, 30.0)
	var t := 0.0
	while t < 40.0:
		if buddha.get("state") == 1:   # ARMED
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	if buddha.get("state") != 1:
		print("FAIL: 未进入 ARMED（40s 超时）")
		quit(1)
		return

	# 客观项：佛像世界包围盒/位置/高度/距离
	var broot: Node3D = buddha.get("buddha_root")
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
	print("BUDDHA 高度检查: %.1fm（应 35~70m） 距离检查: %.1fm（应 100~180m）" % [aabb.size.y, dist])
	print("BUDDHA 道路区段: z=0~60 x=±20 玩家 z=%.1f 区域内=%s" % [player.global_position.z, player.global_position.z > 0.0 and player.global_position.z < 60.0])

	# 望向佛像（= 望向道路前方）→ REVEALED → 受控双闪（此后 FPS 采样进入"道路前方"桶）
	if HIDE_BUDDHA:
		broot.visible = false   # 对比用：佛像隐藏，仅保留位置用于触发
	_looking_road = true
	player.look_at(broot.global_position, Vector3.UP)
	t = 0.0
	while t < 5.0:
		if buddha.get("state") == 2:   # REVEALED
			break
		await create_timer(0.02, true).timeout
		t += 0.02
	print("BUDDHA 触发时点积: dot=%.2f（阈值 0.30，佛影在正前方看路即触发）" % buddha.get("_last_dot"))

	# 截图 1：闪电前（同一视角望向道路前方，闪光尚未执行，窗口 0.2~0.8s 内）
	await _shot("res://tools/buddha_shadow_before.png")

	# 截图 2：第二闪强度峰值（轮询 storm._flash > 0.8）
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
		print("FAIL: 未抓到佛影闪电峰值")
		quit(1)
		return

	# 等待闪电结束并恢复黑暗
	t = 0.0
	while t < 3.0:
		if storm.get("_flash") < 0.01:
			break
		await create_timer(0.02, true).timeout
		t += 0.02
	await create_timer(1.5, true).timeout
	await _shot("res://tools/buddha_shadow_after.png")

	# 客观项：只触发一次（离开道路区段再返回）
	player.global_position = Vector3(0, 0.1, 70.0)   # 离开区域
	await create_timer(1.0, true).timeout
	player.global_position = Vector3(0, 0.1, 30.0)   # 返回
	player.look_at(broot.global_position, Vector3.UP)
	await create_timer(3.0, true).timeout
	print("BUDDHA 防重入: state=%s flashes=%d（应 REVEALED/1）" % [buddha.state_name(), int(buddha.get("stats")["flashes"])])
	print("BUDDHA 节点数检查: 子节点=%d（应为 3：BuddhaRoot/RevealArea/共鸣）" % buddha.get_child_count())

	# 月光/曝光恢复
	print("BUDDHA 恢复: moon=%.2f exposure=%.2f（应 0.45/0.9）" % [main.moon_light.light_energy, main.environment.tonemap_exposure])
	# 显影后（无闪电帧）的道路前方视角采样 3s
	_post_reveal = true
	await create_timer(3.0, true).timeout
	_post_reveal = false

	# 边际成本：同一道路前方视角，隐藏佛像后连续采样
	buddha.visible = false
	_hidden_buddha = true
	await create_timer(1.0, true).timeout   # 静置
	await create_timer(3.0, true).timeout   # 这 3s 全部进 no-buddha 桶
	buddha.visible = true
	_hidden_buddha = false

	print("FPS_DEFAULT=%.1f FPS_ROAD_REVEAL=%.1f FPS_ROAD_POST=%.1f FPS_ROAD_NO_BUDDHA=%.1f FPS_FLASH_FRAMES=%.1f" % [_fps_sum / maxf(_fps_n, 1), _fps_sum_road / maxf(_fps_n_road, 1), _fps_sum_post / maxf(_fps_n_post, 1), _fps_sum_nobud / maxf(_fps_n_nobud, 1), _fps_sum_flash / maxf(_fps_n_flash, 1)])

	# 近景证明截图（测试专用）：相机移到佛像附近，展示代理造型与相对构图
	player.global_position = Vector3(0.0, 18.0, -75.0)
	player.look_at(broot.global_position + Vector3(0, 42.0, 0), Vector3.UP)
	await create_timer(0.4, true).timeout
	await _shot("res://tools/buddha_proxy_v002_closeup.png")
	print("BUDDHA TEST DONE")
	quit(0)
