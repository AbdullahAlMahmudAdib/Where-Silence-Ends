class_name Storm
extends Node
## 雷暴事件（挂在 Main 下，全巷断电完成后自动启动）：
## blackout_complete → 2 秒风闷前兆 → T=1.0 前兆远雷（先打雷，雨未落）
## → T=2.0 第一道双闪闪电 → T=2.15 倾盆暴雨 → T=2.8~3.5 第一声近雷
## → T=3~6 地面湿润 → 之后每 8~22 秒随机闪电 + 滚雷。
## 雨水粒子跟随玩家（世界中的雨，非屏幕特效）；与现有阵风系统共用阵风信号。
## 所有节点在 _ready 一次性创建；状态机只前进，绝不重复触发；
## 暂停/恢复由默认 pausable 模式自动保持状态一致，场景退出随节点树释放。

const BUS_AMB := "Ambient"
const BUS_FX := "Effects"
const AudioSynthScript := preload("res://scripts/audio_synth.gd")
const RainVisualScript := preload("res://scripts/rain_visual.gd")

enum State { IDLE, PENDING, ACTIVE }

const MOON_BASE_ENERGY := 0.45   # 与 main.gd _setup_moon 的 moonlight 一致
const EXPOSURE_BASE := 0.9       # 与 main.gd 色调映射曝光一致
const FLASH_MULT := 9.0          # 闪电时月光能量放大倍数
const RAIN_AMOUNT := 4000        # 主雨线粒子数（只在玩家周围一小块区域发射）
const SPLASH_AMOUNT := 500       # 近地面飞溅粒子数
# 风从东北来（wind.gd WIND_DIR 水平分量），雨被吹向西南（预归一化）
const RAIN_WIND_H := Vector3(-0.4472, 0.0, -0.8944)

var main: Node
var _world: Node
var _player: Node3D
var _wind: Node
var _moon: DirectionalLight3D
var _env: Environment

var state: int = State.IDLE
var _t := 0.0              # 风暴时间（T=0 = 全巷断电完成）
var _pending_t := 0.0
var _rain_level := 0.0     # 0..1 雨势
var _wetness := 0.0        # 0..1 全局雨水湿润参数 rain_wetness
var _flash := 0.0          # 当前闪电强度
var _next_flash_in := 0.0
var _thunder_delay := -1.0
var _rumble_in := 0.0              # 下一次独立远雷（无闪电）
var _pre_rain_thunder := false     # 断电后的前兆远雷（先打雷再下雨，只响一次）
var _next_thunder_close := false   # 下一次雷声是否近雷（首雷用）
var _reassign_timer := 0.0
var _sway_phase := 0.0
var _rain_material: StandardMaterial3D
var _rain_duck := 0.0        # 敲门期间道路雨击的临时压降（dB，自动恢复）
var _rain_duck_t := 0.0
var stats := {"flashes": 0, "thunders": 0}   # 验证用统计
var first_flash_at := -1.0                   # 验证用：首次闪电的风暴时刻

var _rain_emitter: GPUParticles3D
var _splash_emitter: GPUParticles3D
var _rain_visual: Node3D    # 新雨视觉层 v2（Rain_Mid/Rain_Near/Rain_Splash/Storm_Haze_Controller）
var _rain_bed: AudioStreamPlayer
var _rain_road: AudioStreamPlayer3D
var _canopy_players: Array[AudioStreamPlayer3D] = []
var _eave_players: Array[AudioStreamPlayer3D] = []
var _thunder_players: Array[AudioStreamPlayer3D] = []
var _thunder_streams: Array = []
var _wet_mats: Array = []     # [mat, kind, base_rough, base_albedo]
var _trees: Array = []
var _houses: Array = []
var _lantern: Node3D


func setup(m: Node) -> void:
	main = m
	_world = m.get("world")
	_player = m.get("player") as Node3D
	_wind = m.get("wind")
	_moon = m.get("moon_light")
	_env = m.get("environment")
	if _world != null:
		_wet_mats = _world.get("wet_mats")
		_trees = _world.get("trees")
		_houses = _world.get("houses")
		_lantern = _world.get("special_lantern")


func _ready() -> void:
	if get_meta("staged_build", false):
		_build_staged()   # 加载流程：每条雨/雷音源一帧，帧间让出
		return
	_build_particles()   # 旧雨系统 → RainVisual_Legacy（保持禁用，随时可重新启用）
	_build_rain_v2()     # 新雨视觉层 v2
	_build_audio()


## 分阶段路径：粒子/雨视觉/每条音源各自一帧（雷暴雨音频合成较慢，必须让帧）。
## 注意：合成协程必须用 await 串行等待完成——不等待的协程会跨帧存活，
## 在 world_ready 之后继续占用主线程合成，导致游戏开局持续卡顿且雨/雷声缺失。
## 串行合成每帧只让一块，主线程停顿稳定在块级（不并发，避免多协程挤占
## 同一帧导致帧率塌陷）；全部完成后才置位 staged_build_done。
func _build_staged() -> void:
	_build_particles()
	await get_tree().process_frame
	_build_rain_v2()
	await get_tree().process_frame
	await _audio_rain_bed(_synth_cb())
	await _audio_rain_road(_synth_cb())
	await _audio_canopy(_synth_cb())
	await _audio_eaves(_synth_cb())
	await _audio_thunder(_synth_cb())
	set_meta("staged_build_done", true)   # 主场景等待此标记后才发出 world_ready


## 合成让帧回调：分阶段构建时逐块让帧（不传则同步完成）。
## 注意：用绑定方法而非 lambda——lambda 协程跨帧存活在引擎卸载时会崩溃（4.7 mono）。
func _synth_cb() -> Callable:
	return _frame.bind()


func _frame() -> void:
	await get_tree().process_frame


# ---------- 雷暴雨音效分层 ----------
func _build_audio() -> void:
	_audio_rain_bed()
	_audio_rain_road()
	_audio_canopy()
	_audio_eaves()
	_audio_thunder()


## 注：rain_*/thunder_* 含 await（yield_cb 为空时同步完成），调用方须 await 取返回值
func _audio_rain_bed(yield_cb: Callable = Callable()) -> void:
	# 1. 全局暴雨底噪（2D 环绕雨幕，跟随玩家始终包围）
	_rain_bed = AudioStreamPlayer.new()
	_rain_bed.bus = BUS_AMB
	_rain_bed.stream = await AudioSynthScript.rain_heavy(1501, yield_cb)
	_rain_bed.volume_db = -80.0
	add_child(_rain_bed)
	_rain_bed.play()


func _audio_rain_road(yield_cb: Callable = Callable()) -> void:
	# 2. 道路雨击（3D 在脚底，强调砸在柏油/泥地上）
	_rain_road = AudioStreamPlayer3D.new()
	_rain_road.bus = BUS_FX
	_rain_road.stream = await AudioSynthScript.rain_road(1601, yield_cb)
	_rain_road.volume_db = -80.0
	_rain_road.max_distance = 20.0
	_rain_road.unit_size = 4.0
	add_child(_rain_road)
	_rain_road.play()


func _audio_canopy(yield_cb: Callable = Callable()) -> void:
	# 3. 树冠雨声（复用"最近树"跟随逻辑，3 个 3D 源）
	for i in 3:
		var p := AudioStreamPlayer3D.new()
		p.bus = BUS_AMB
		p.stream = await AudioSynthScript.rain_canopy(1701, yield_cb)
		p.volume_db = -80.0
		p.max_distance = 60.0
		p.unit_size = 8.0
		add_child(p)
		p.play()
		_canopy_players.append(p)


func _audio_eaves(yield_cb: Callable = Callable()) -> void:
	# 4. 屋檐/铁皮雨声（2 个 3D 源，只在靠近右侧人家时局部增强）
	for i in 2:
		var p := AudioStreamPlayer3D.new()
		p.bus = BUS_AMB
		p.stream = await AudioSynthScript.rain_eaves(1801, yield_cb)
		p.volume_db = -80.0
		p.max_distance = 45.0
		p.unit_size = 6.0
		add_child(p)
		p.play()
		_eave_players.append(p)


func _audio_thunder(yield_cb: Callable = Callable()) -> void:
	# 5. 雷声（独立于雨声，2 个播放器轮流，远距离 3D 定位）
	# unit_size=50：50m 内全音量，100m 约 -6dB、150m 约 -10dB，保证在雨声中清晰可闻
	var strike := await AudioSynthScript.thunder_strike(1901, yield_cb)
	var rumble := await AudioSynthScript.thunder_rumble(2001, yield_cb)
	_thunder_streams = [strike, rumble]
	for i in 2:
		var p := AudioStreamPlayer3D.new()
		p.bus = BUS_FX
		p.volume_db = -80.0
		p.max_distance = 500.0
		p.unit_size = 50.0
		add_child(p)
		_thunder_players.append(p)


func state_name() -> String:
	return ["idle", "storm_pending", "storm_active"][state]


## 敲门期间调用：把高频道路雨击临时压降 db 分贝，持续 dur 秒后自动恢复原音量。
## 不触碰暴雨底噪/树冠/屋檐（只压"高频雨声"，敲门结束后雨声恢复，雨不静音）。
func duck_rain_road(db: float, dur: float) -> void:
	_rain_duck = db
	_rain_duck_t = dur


# ---------- 雨水视觉（旧系统，保留为 RainVisual_Legacy，本轮不启用）----------
func _build_particles() -> void:
	var legacy := Node3D.new()
	legacy.name = "RainVisual_Legacy"
	add_child(legacy)
	# 主雨线：斜向落下的细长粒子，只在玩家周围的一块盒形区域发射
	_rain_emitter = GPUParticles3D.new()
	var pp := ParticleProcessMaterial.new()
	pp.direction = Vector3(0, -1, 0)   # 基方向垂直下落，阵风时加水平分量变斜
	pp.spread = 5.0
	pp.initial_velocity_min = 25.0
	pp.initial_velocity_max = 32.0     # 倾盆大雨的落速
	pp.gravity = Vector3(0, -3.0, 0)
	pp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pp.emission_box_extents = Vector3(16.0, 8.0, 24.0)   # 只覆盖玩家周围约 32×48m，不做全场雨
	# 雨线：非均匀缩放 → 细长雨丝（宽 0.045~0.08m，长 2.6~4.4m）
	pp.use_scale_3d = true
	pp.scale_3d_min = Vector3(0.9, 2.6, 0.9)
	pp.scale_3d_max = Vector3(1.6, 4.4, 1.6)
	_rain_emitter.process_material = pp
	_rain_emitter.amount = RAIN_AMOUNT
	_rain_emitter.lifetime = 1.5
	_rain_emitter.preprocess = 1.2
	_rain_emitter.emitting = false
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 1.0)
	_rain_emitter.draw_pass_1 = quad
	_rain_material = StandardMaterial3D.new()
	_rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_material.albedo_color = Color(0.75, 0.8, 0.92, 0.14)   # 低透明度，穿过相机也只是淡线
	_rain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rain_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES  # 细条沿粒子速度方向拉伸
	_rain_emitter.material_override = _rain_material
	# 可见 AABB 要盖住整个下落距离（发射盒 8m + 落 40m+），否则粒子被视锥剔除
	_rain_emitter.visibility_aabb = AABB(Vector3(-26, -50, -34), Vector3(52, 64, 68))
	legacy.add_child(_rain_emitter)

	# 近地面飞溅：脚边弹起的小水珠
	_splash_emitter = GPUParticles3D.new()
	var sp := ParticleProcessMaterial.new()
	sp.direction = Vector3(0, 1, 0)
	sp.spread = 30.0
	sp.initial_velocity_min = 0.6
	sp.initial_velocity_max = 2.2
	sp.gravity = Vector3(0, -9.8, 0)
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp.emission_box_extents = Vector3(6.0, 0.3, 6.0)
	sp.scale_min = 0.5
	sp.scale_max = 1.2
	_splash_emitter.process_material = sp
	_splash_emitter.amount = SPLASH_AMOUNT
	_splash_emitter.lifetime = 0.45
	_splash_emitter.preprocess = 0.2
	_splash_emitter.emitting = false
	var sq := QuadMesh.new()
	sq.size = Vector2(0.09, 0.09)
	_splash_emitter.draw_pass_1 = sq
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.85, 0.88, 0.97, 0.2)
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_splash_emitter.material_override = smat
	_splash_emitter.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 6, 16))
	legacy.add_child(_splash_emitter)


## 新雨视觉层 v2：独立节点，旧系统保持禁用
func _build_rain_v2() -> void:
	_rain_visual = RainVisualScript.new()
	_rain_visual.name = "RainVisual_v2"
	_rain_visual.setup(self)
	add_child(_rain_visual)


# ---------- 状态机 ----------
func _process(delta: float) -> void:
	if state == State.IDLE:
		if _blackout_complete():
			state = State.PENDING
			_t = 0.0
			_pending_t = 0.0
			print("[Storm] blackout_complete -> storm_pending (T=0)")
		return

	_t += delta

	if state == State.PENDING:
		_pending_t += delta
		# T=0~2s：风声略微变闷（前兆），其余一切不动
		if _wind != null:
			_wind.storm_muffle = lerpf(_wind.storm_muffle, 0.4, 1.0 - exp(-delta * 2.0))
		# 先打雷再下雨：T≈1.0 先响一声远雷（无闪电前兆），随后才是闪电→暴雨→近雷
		if not _pre_rain_thunder and _pending_t >= 1.0:
			_pre_rain_thunder = true
			_play_thunder(false, true)
			print("[Storm] 前兆远雷 (T≈1.0)：先打雷，雨未落")
		if _pending_t >= 2.0:
			_start_storm()
		return

	# ---- ACTIVE：风暴进行中 ----
	var g: float = _wind.gust_level() if _wind != null else 0.0

	# 粒子与 3D 音源跟随玩家
	if _player != null:
		var pl: Vector3 = _player.global_position
		# 旧雨系统（RainVisual_Legacy）：保持定位跟随，重新启用后行为与原来一致
		_rain_emitter.global_position = pl + Vector3(0, 14.0, 0)
		_splash_emitter.global_position = pl + Vector3(0, 0.35, 0)
		_rain_road.global_position = pl + Vector3(0, 0.3, 0)
		var hscale := 0.28 + g * 0.6
		var dir := Vector3(RAIN_WIND_H.x * hscale, -1.0, RAIN_WIND_H.z * hscale).normalized()
		(_rain_emitter.process_material as ParticleProcessMaterial).direction = dir
		_rain_material.albedo_color.a = 0.14 * _rain_level
		# 新雨视觉层 v2（阵风与雨势由 v2 内部平滑处理）
		_rain_visual.set_gust(g)
		_rain_visual.set_rain_level(_rain_level)

	# 敲门期间的短暂压降：只降高频道路雨击 1~2dB，约 1.6s 后自动恢复原公式
	if _rain_duck_t > 0.0:
		_rain_duck_t -= delta
		if _rain_duck_t <= 0.0:
			_rain_duck = 0.0
	# 音效音量：暴雨底噪/道路雨击随风与雨势起伏
	_rain_bed.volume_db = -22.0 + 8.0 * _rain_level + 4.0 * g
	_rain_road.volume_db = -26.0 + 12.0 * _rain_level - _rain_duck
	for p in _canopy_players:
		p.volume_db = -30.0 + 12.0 * _rain_level + 8.0 * g
	for p in _eave_players:
		p.volume_db = -34.0 + 12.0 * _rain_level

	# 树冠/屋檐音源每 2s 重新定位到最近的树/屋（复用阵风系统的跟随逻辑）
	_reassign_timer += delta
	if _reassign_timer >= 2.0:
		_reassign_timer = 0.0
		_reassign_spatial()

	# 地面湿润应用
	_apply_wetness()

	# 红灯笼随风摇摆（保持发光）
	if _lantern != null:
		_sway_phase += delta * (2.2 + g * 3.5)
		_lantern.rotation.z = sin(_sway_phase) * 0.05 * (0.4 + g)
		_lantern.rotation.x = sin(_sway_phase * 0.73) * 0.03 * (0.4 + g)

	# 后续随机闪电（8~22 秒间隔）
	if _t >= _next_flash_in:
		_next_flash_in = _t + randf_range(8.0, 22.0)
		if randf() < 0.5:
			_do_double_flash(0.8 + randf() * 0.3, 1.0 + randf() * 0.35)
		else:
			_do_single_flash(0.7 + randf() * 0.6)
		_thunder_delay = randf_range(0.5, 2.5)   # 雷声在闪电后 0.5~2.5s

	# 独立远雷（无闪电，14~26 秒一次）：保持雷声持续在场，且不与任何闪光同时
	if _t >= _rumble_in:
		_rumble_in = _t + randf_range(14.0, 26.0)
		_play_thunder(false, true)

	# 雷声倒计时（闪电之后才响，绝不与闪光同时）
	if _thunder_delay >= 0.0:
		_thunder_delay -= delta
		if _thunder_delay < 0.0:
			_thunder_delay = -1.0
			_play_thunder(_next_thunder_close, false)
			_next_thunder_close = false


## 断电完成后恰好等 2 秒：T=2.0 第一道双闪，T=2.15 暴雨，T=2.8~3.5 首雷，T=3~6 湿润
func _start_storm() -> void:
	state = State.ACTIVE
	print("[Storm] storm_active (T=2.0)：第一道闪电双闪")
	_do_double_flash(1.0, 1.25)
	# 恢复风声低通下限（暴雨中保持透气）并加大叶片摆动
	if _wind != null:
		_wind.storm_muffle = 0.0
		_wind.lp_floor_boost = 1400.0
		_wind.storm_leaf_boost = 0.8

	# T=2.15：雨势在 0.35s 内从 0 直接冲到最大（v2 用 amount_ratio 渐入，不重启粒子系统）
	var rtw := create_tween()
	rtw.tween_property(self, "_rain_level", 1.0, 0.35).set_delay(0.15)

	# T=3.0~6.0：全局雨水湿润 0 -> 1
	create_tween().tween_property(self, "_wetness", 1.0, 3.0).set_delay(1.0)

	# T=2.8~3.5：第一声雷（短促低频冲击 + 长滚雷，近雷），与闪电不同时
	_thunder_delay = 0.8 + randf() * 0.7
	_next_thunder_close = true

	# 后续闪电计划：8~22 秒后
	_next_flash_in = _t + randf_range(8.0, 22.0)
	# 独立远雷计划：14~26 秒后
	_rumble_in = _t + randf_range(14.0, 26.0)


# ---------- 闪电 ----------
## 第一次双闪：0.08s 亮 → 0.10s 暗 → 0.18s 更亮 → 恢复月光
func _do_double_flash(s1: float, s2: float) -> void:
	record_flash()
	var tw := create_tween()
	tw.tween_callback(func(): _set_flash(s1))
	tw.tween_interval(0.08)
	tw.tween_callback(func(): _set_flash(0.0))
	tw.tween_interval(0.10)
	tw.tween_callback(func(): _set_flash(s2))
	tw.tween_interval(0.18)
	tw.tween_callback(func(): _set_flash(0.0))


## 单闪（后续随机闪电的一种）
func _do_single_flash(s: float) -> void:
	record_flash()
	var tw := create_tween()
	tw.tween_callback(func(): _set_flash(s))
	tw.tween_interval(0.12)
	tw.tween_callback(func(): _set_flash(0.0))


func record_flash() -> void:
	stats["flashes"] = int(stats["flashes"]) + 1
	if first_flash_at < 0.0:
		first_flash_at = _t


## 只临时提高月光能量与环境曝光，闪电过后恢复原有参数，不永久改动
func _set_flash(v: float) -> void:
	_flash = v
	if _moon != null:
		_moon.light_energy = MOON_BASE_ENERGY + v * FLASH_MULT
	if _env != null:
		_env.tonemap_exposure = EXPOSURE_BASE + v * 0.22


# ---------- 雷声 ----------
## close=近雷（首雷/闪电后）；rumble_only=独立远雷（只用滚雷音，无闪电）
## 校准依据（总线实测）：雨墙 Ambient 峰值约 -16dB；雷声需峰值 -8~-3dB 才能明显浮出雨声。
## unit_size=50 时 55m 衰减约 -0.8dB、100m 约 -6dB；近雷最小距离 55m 避开 <unit_size 的增益区。
func _play_thunder(close: bool, rumble_only: bool) -> void:
	if _thunder_players.size() == 0 or _thunder_streams.size() == 0:
		return
	var p: AudioStreamPlayer3D = _thunder_players[int(stats["thunders"]) % _thunder_players.size()]
	var pl: Vector3 = _player.global_position if _player != null else Vector3.ZERO
	var a := randf() * TAU
	var dist := randf_range(60.0, 95.0) if close else randf_range(55.0, 100.0)
	p.global_position = pl + Vector3(cos(a) * dist, randf_range(12.0, 45.0), sin(a) * dist)
	p.stream = _thunder_streams[1 if rumble_only else randi() % _thunder_streams.size()]
	p.pitch_scale = randf_range(0.9, 1.1)
	# 电平校准（总线实测）：冲击峰值约 +4.5dB 会削波 → 近雷 0~+1.5dB、距 60m 起；
	# 滚雷段内容 RMS -7.5dB，实测持续段比雨墙高约 +14dB，明显更响
	if rumble_only:
		p.volume_db = randf_range(-1.0, 2.0)
	elif close:
		p.volume_db = randf_range(0.0, 1.5)
	else:
		p.volume_db = randf_range(-2.0, 1.0)
	p.play()
	stats["thunders"] = int(stats["thunders"]) + 1


# ---------- 地面湿润 ----------
## 用全局 rain_wetness 参数只调整已有材质的湿润表现（不改/不删任何原材质）
func _apply_wetness() -> void:
	var w := _wetness
	if w <= 0.0:
		return
	for e in _wet_mats:
		var mat = e[0]
		var base_rough: float = e[2]
		var base_col: Color = e[3]
		match String(e[1]):
			"road":    # 柏油路：粗糙度降低，柔和反光，不镜面
				mat.roughness = lerpf(1.0, 0.38, w)
			"dirt":    # 路肩：略微变暗
				mat.roughness = lerpf(1.0, 0.8, w)
				mat.albedo_color = base_col.lerp(base_col * 0.88, w)
			"mortar":  # 砖缝底
				mat.roughness = lerpf(1.0, 0.55, w)
				mat.albedo_color = base_col.lerp(base_col * 0.9, w)
			"cap":     # 压顶石
				mat.roughness = lerpf(0.9, 0.5, w)
				mat.albedo_color = base_col.lerp(base_col * 0.9, w)
			"slate":   # 门前石板
				mat.roughness = lerpf(base_rough, 0.45, w)
				mat.albedo_color = base_col.lerp(base_col * 0.9, w)
			"fence":   # 木栅栏：适度
				mat.roughness = lerpf(base_rough, 0.55, w)
				mat.albedo_color = base_col.lerp(base_col * 0.92, w)
			"house":   # 房屋表面：只做适度变化
				mat.roughness = lerpf(base_rough, minf(base_rough, 0.62), w)
				mat.albedo_color = base_col.lerp(base_col * 0.93, w)
			"brick":   # 砖墙：着色器按世界高度只湿下部
				mat.set_shader_parameter("rain_wetness", w)
			"iron":    # 旧铁门：克制湿润反光（暗、冷，不镜面）
				mat.roughness = lerpf(base_rough, 0.32, w)
				mat.albedo_color = base_col.lerp(base_col * 0.9, w)


# ---------- 空间音源跟随 ----------
## 树冠雨声放到最近 3 棵树的树冠；屋檐雨声放到最近 2 户人家的房檐
func _reassign_spatial() -> void:
	if _player == null:
		return
	var pl: Vector3 = _player.global_position
	if _trees.size() > 0:
		var dists: Array = []
		for t in _trees:
			dists.append([(t.global_position - pl).length_squared(), t])
		dists.sort_custom(func(a, b): return a[0] < b[0])
		for i in _canopy_players.size():
			if i >= dists.size():
				break
			var t: Node3D = dists[i][1]
			_canopy_players[i].global_position = t.global_position + Vector3(0, 3.0 * t.scale.y, 0)
	if _houses.size() > 0:
		var hd: Array = []
		for h in _houses:
			hd.append([(h.global_position - pl).length_squared(), h])
		hd.sort_custom(func(a, b): return a[0] < b[0])
		for i in _eave_players.size():
			if i >= hd.size():
				break
			var h: Node3D = hd[i][1]
			_eave_players[i].global_position = h.global_position + Vector3(0.0, 6.5, 0.0)


## 全巷路灯是否都已永久熄灭（T=0 判定；闪电永不重新点亮它们）
func _blackout_complete() -> bool:
	if _world == null:
		return false
	var lights: Array = _world.get("lights")
	if lights.size() == 0:
		return false
	for l in lights:
		if l != null and is_instance_valid(l) and not bool(l.get("_off")):
			return false
	return true
