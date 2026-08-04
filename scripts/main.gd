extends Node3D
## 主场景：搭建世界环境（夜空、月光、雾、后期）、音频总线，
## 并编排世界生成、玩家、风声与环境事件、UI。
## 注意：跨文件引用一律用 preload，不依赖全局类缓存，冷启动也不会失败。

const WorldGenScript := preload("res://scripts/world_gen.gd")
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


func _ready() -> void:
	_setup_audio()

	# 世界
	world = WorldGenScript.new()
	add_child(world)
	world.build()
	houses = world.houses
	flicker_lights = world.flicker_lights

	_setup_environment()
	_setup_moon()

	# 玩家
	player = PlayerScript.new()
	player.position = Vector3(0, 0.1, 88.0)
	player.input_enabled = false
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
	add_child(subtitle_system)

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
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# ---------- 音频总线 ----------
func _setup_audio() -> void:
	var names := ["Ambient", "Effects", "UI"]
	for n in names:
		if AudioServer.get_bus_index(n) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, n)

	var amb_idx := AudioServer.get_bus_index("Ambient")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 800.0
	AudioServer.add_bus_effect(amb_idx, lp)

	var fx_idx := AudioServer.get_bus_index("Effects")
	var rev := AudioEffectReverb.new()
	rev.room_size = 0.32
	rev.damping = 0.55
	rev.wet = 0.14
	rev.dry = 1.0
	AudioServer.add_bus_effect(fx_idx, rev)

	var ui_idx := AudioServer.get_bus_index("UI")
	AudioServer.set_bus_send(ui_idx, "Master")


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


func _on_start_game() -> void:
	player.input_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_quit() -> void:
	get_tree().quit()
