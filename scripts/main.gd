extends Node3D
## 主场景（游戏场景）：搭建世界环境（夜空、月光、雾、后期），
## 并编排世界生成、玩家、风声与环境事件、UI。
## 只由主界面"开始游戏"后加载（res://main.tscn）；项目启动场景是
## ui/main_menu.tscn。Audio Bus 由 Settings 单例（autoload）创建与持久化，
## 本场景不再负责总线。
## 注意：跨文件引用一律用 preload，不依赖全局类缓存，冷启动也不会失败。

const WorldGenScript := preload("res://scripts/world_gen.gd")
const TextureGenScript := preload("res://scripts/texture_gen.gd")
const PlayerScript := preload("res://scripts/player.gd")
const WindScript := preload("res://scripts/wind.gd")
const AmbienceScript := preload("res://scripts/ambience.gd")
const UIScript := preload("res://scripts/ui.gd")
const StormScript := preload("res://scripts/storm.gd")
const BuddhaApparitionScript := preload("res://scripts/buddha_apparition_controller.gd")
const FatherWhisperEventScript := preload("res://scripts/father_whisper_event.gd")
const VaseThrowEventScript := preload("res://scripts/vase_throw_controller.gd")
const GirlRevealEventScript := preload("res://scripts/girl_reveal_event.gd")
const SubtitleScene := preload("res://ui/subtitle_system.tscn")

var player
var world
var wind
var ambience
var ui
var storm
var buddha
var subtitle_system: Node    # 统一对白字幕系统（层 2：高于交互提示，低于淡黑/名单/暂停）
var father_whisper: Node   # 佛影结束后的一次性左侧女孩童声事件
var vase_throw: Node       # 女孩童声结束后的一次性左侧花瓶飞入碎裂事件
var girl_reveal: Node      # 院门打开后的最终阶段：窗前女儿剪影 + 最终三句台词
var environment: Environment   # 后期环境（雷暴闪电时临时提曝光）
var houses: Array = []
var flicker_lights: Array = []
var moon_light: DirectionalLight3D

## 分阶段初始化进度（0..1）：加载界面把 80% 之后的部分映射到进度条。
## 只由 _staged_ready 更新；同步路径（直接实例化）恒为 0。
var init_progress := 0.0

## 分阶段初始化完成信号：加载界面收到后才隐藏加载界面并允许玩家输入
signal world_ready


func _ready() -> void:
	# 游戏场景只在"开始游戏"后加载：直接进入新一局（不再有标题画面）
	# 由加载界面启动的实例走分阶段初始化（_staged_ready 协程，帧间让出）；
	# 直接实例化（测试/调试）走同步路径，行为与旧版完全一致。
	if get_meta("staged_init", false):
		_staged_ready()
		return
	_sync_ready()


## 同步路径：与旧版完全一致（单帧内完成全部初始化）
func _sync_ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# 世界
	world = WorldGenScript.new()
	add_child(world)
	world.build()
	houses = world.houses
	flicker_lights = world.flicker_lights

	_setup_environment()
	_setup_moon()

	# 玩家（新一局：直接开始，出生点与朝向为初始默认）
	player = PlayerScript.new()
	player.position = Vector3(0, 0.1, 88.0)
	player.input_enabled = true
	add_child(player)

	# 风声
	wind = WindScript.new()
	add_child(wind)

	# 环境事件
	ambience = AmbienceScript.new()
	ambience.setup(self)
	add_child(ambience)

	# 雷暴事件（全巷断电完成后自动启动）
	storm = StormScript.new()
	storm.setup(self)
	add_child(storm)

	# 佛影事件（暴雨稳定后，玩家朝道路前方望时一次性显现）
	buddha = BuddhaApparitionScript.new()
	buddha.name = "BuddhaApparition"
	buddha.setup(self)
	add_child(buddha)

	# 统一对白字幕系统（screen space，层 2：高于交互提示层 1，低于淡黑/名单/暂停层 3）
	subtitle_system = SubtitleScene.instantiate()
	subtitle_system.name = "SubtitleSystem"
	# 读取主界面保存的字幕开关（Settings 单例，与主界面同一份配置）
	add_child(subtitle_system)
	subtitle_system.set_subtitles_enabled(Settings.subtitles_enabled)

	# 佛影结束后的一次性左侧女孩童声事件（监听 buddha_reveal_finished）
	father_whisper = FatherWhisperEventScript.new()
	father_whisper.name = "FatherWhisper"
	father_whisper.setup(self)
	add_child(father_whisper)

	# 女孩童声结束后的一次性左侧花瓶飞入碎裂事件（监听 whisper_finished）
	vase_throw = VaseThrowEventScript.new()
	vase_throw.name = "VaseThrow"
	vase_throw.setup(self)
	add_child(vase_throw)

	# 最终阶段：门口 [E] 敲门 → 房屋灯光亮起 → 窗前女儿剪影 + 最终三句台词
	girl_reveal = GirlRevealEventScript.new()
	girl_reveal.name = "GirlRevealEvent"
	girl_reveal.setup(self)
	add_child(girl_reveal)

	# UI
	ui = UIScript.new()
	ui.setup(self)
	add_child(ui)
	player.ui = ui

	player.setup_registry(world.lights)


# ---------- 分阶段初始化（加载流程用）----------
## 重型初始化拆成若干阶段，每阶段执行后让出一帧并汇报 init_progress；
## 全部完成后才捕获鼠标、开放玩家输入并发出 world_ready。
## 生成内容/随机序列与同步路径逐项一致（只是让帧，不改任何生成逻辑）。
func _staged_ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # 加载期间保留鼠标（失败可返回主菜单）
	player = PlayerScript.new()
	player.input_enabled = false                  # world_ready 后才允许输入
	player.position = Vector3(0, 0.1, 88.0)

	var stages: Array = []
	# —— 资源预热（GLB / 程序化贴图首份，各自一阶段）——
	for p in _preload_paths():
		stages.append(_preload_stage(p))
	for t in _prewarm_textures():
		stages.append(_prewarm_stage(t))
	# —— 世界生成（world_gen 分块，共 45 块）——
	world = WorldGenScript.new()
	add_child(world)
	for s in world.build_stages():
		stages.append(s)
	# —— 环境与玩家 ——
	stages.append(func(): _setup_environment())
	stages.append(func(): _setup_moon())
	stages.append(func():
		add_child(player))
	# —— 系统节点（音频重的节点各自内部按流让帧）——
	var wind_script := func():
		wind = WindScript.new()
		wind.set_meta("staged_build", true)
		add_child(wind)
	stages.append(wind_script)
	var ambience_script := func():
		ambience = AmbienceScript.new()
		ambience.setup(self)
		ambience.set_meta("staged_build", true)
		add_child(ambience)
	stages.append(ambience_script)
	var storm_script := func():
		storm = StormScript.new()
		storm.setup(self)
		storm.set_meta("staged_build", true)
		add_child(storm)
	stages.append(storm_script)
	stages.append(func():
		buddha = BuddhaApparitionScript.new()
		buddha.name = "BuddhaApparition"
		buddha.setup(self)
		add_child(buddha))
	stages.append(func():
		subtitle_system = SubtitleScene.instantiate()
		subtitle_system.name = "SubtitleSystem"
		add_child(subtitle_system)
		subtitle_system.set_subtitles_enabled(Settings.subtitles_enabled))
	stages.append(func():
		father_whisper = FatherWhisperEventScript.new()
		father_whisper.name = "FatherWhisper"
		father_whisper.setup(self)
		add_child(father_whisper))
	stages.append(func():
		vase_throw = VaseThrowEventScript.new()
		vase_throw.name = "VaseThrow"
		vase_throw.setup(self)
		add_child(vase_throw))
	stages.append(func():
		girl_reveal = GirlRevealEventScript.new()
		girl_reveal.name = "GirlRevealEvent"
		girl_reveal.setup(self)
		add_child(girl_reveal))
	stages.append(func():
		ui = UIScript.new()
		ui.setup(self)
		add_child(ui)
		player.ui = ui)
	stages.append(func(): player.setup_registry(world.lights))

	# —— 逐阶段执行：每阶段至少让出一帧 ——
	var total := stages.size()
	for i in total:
		(stages[i] as Callable).call()
		init_progress = float(i + 1) / float(total)
		await get_tree().process_frame

	# —— 等待音频脚本的分阶段构建全部完成（world_ready 时一切就绪；同时避免
	#    挂起协程在场景卸载时崩溃）——
	# 上限 3600 帧（约 60s，与加载界面看门狗一致）：音频协程全部完成后才置位
	# staged_build_done（见 wind/ambience/storm._build_staged），必须等到完成，
	# 否则合成协程会在游戏开局后继续占用主线程造成卡顿。
	for a in [wind, ambience, storm]:
		var t := 0.0
		while not bool(a.get_meta("staged_build_done", false)):
			await get_tree().process_frame
			t += 1.0
			if t > 3600.0:
				break   # 保险上限（约 60s），不阻塞流程

	# —— 等待佛影高模（121MB）后台加载完成：保证玩家到达触发区（z≤59）时
	#    立即可用、事件不延后。音频落盘缓存后加载流程（~15s）快于 GLB 加载
	#    （~18s），若不等待，玩家 7s 走到触发区时 GLB 仍在加载、佛影迟到 ——
	var bt := 0.0
	while ResourceLoader.load_threaded_get_status(BuddhaApparitionScript.BUDDHA_GLB) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		bt += 1.0
		if bt > 3600.0:
			break   # 保险上限（约 60s），不阻塞流程

	# —— 完成：捕获鼠标、开放输入、通知加载界面 ——
	houses = world.houses
	flicker_lights = world.flicker_lights
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.input_enabled = true
	world_ready.emit()


## 资源预热清单：世界生成期间同步 load() 的 GLB（首次解析较慢，提前在分阶段中逐份加载）
func _preload_paths() -> Array:
	var paths: Array = ["res://assets/trees/tree_10.glb"]
	for i in 6:
		paths.append("res://assets/houses/house_0%d.glb" % i)
	return paths


func _preload_stage(path: String) -> Callable:
	return func(): load(path)


## 程序化贴图首份预热（同参数纹理全局只生成一次，首份生成后其余全部命中缓存）
func _prewarm_textures() -> Array:
	return [
		func(): TextureGenScript.grass(),
		func(): TextureGenScript.dirt(),
		func(): TextureGenScript.leaf_litter(),
		func(): TextureGenScript.leaf(),
		func(): TextureGenScript.bark(),
		func(): TextureGenScript.brick_face(),
		func(): TextureGenScript.light_pool(),
		func(): TextureGenScript.moon(),
	]


func _prewarm_stage(gen: Callable) -> Callable:
	return func(): gen.call()


# ---------- 世界环境（夜 + 雾 + 后期）----------
func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.006, 0.012, 0.032)
	sky_mat.sky_horizon_color = Color(0.045, 0.062, 0.11)
	sky_mat.ground_bottom_color = Color(0.003, 0.005, 0.01)
	sky_mat.ground_horizon_color = Color(0.028, 0.04, 0.07)
	sky_mat.sun_angle_max = 14.0
	sky_mat.sun_curve = 0.25
	sky_mat.energy_multiplier = 0.4
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky

	# 雾：淡薄的夜雾，透出月光下的场景
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.07, 0.11)
	env.fog_light_energy = 0.6
	env.fog_density = 0.006
	env.fog_height = -1.0
	env.fog_height_density = 0.016

	# 辉光（路灯与窗户的光晕）
	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_strength = 1.0
	env.glow_bloom = 0.12
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 1.0

	# 色调映射（4.7: ACES 在 ToneMapper 枚举下）
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.9

	# 环境光（微弱的月夜蓝光，黑暗中只留下路灯与窗户的暖光）
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.16, 0.2, 0.32)
	env.ambient_light_energy = 0.4

	# 抗锯齿（4.7: MSAA 在 Viewport 上；暗角与颗粒由 UI 着色器实现）
	get_viewport().msaa_3d = Viewport.MSAA_2X

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	environment = env   # 雷暴闪电时临时调曝光，用后恢复


# ---------- 月光 ----------
func _setup_moon() -> void:
	var dir: Vector3 = world.get_meta("moon_dir", Vector3(-0.35, 0.42, -0.84))
	moon_light = DirectionalLight3D.new()
	moon_light.light_color = Color(0.62, 0.68, 0.92)
	moon_light.light_energy = 0.45
	moon_light.light_angular_distance = 1.4  # 柔和的月影
	moon_light.shadow_enabled = true
	moon_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	# 级联阴影边界混合 + 远景渐隐：消除跟随相机的暗带/暗块
	moon_light.directional_shadow_blend_splits = true
	moon_light.directional_shadow_fade_start = 0.6
	moon_light.directional_shadow_max_distance = 60.0
	moon_light.position = dir * 280.0
	moon_light.look_at_from_position(moon_light.position, Vector3.ZERO, Vector3.UP)
	add_child(moon_light)


