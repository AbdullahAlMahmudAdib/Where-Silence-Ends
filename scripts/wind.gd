class_name Wind
extends Node
## 风声系统：三层 3D 噪声叠加（低频轰鸣 30m 外 / 中频呼啸 15m / 高频嘶响 7m）
## + 3D 树叶沙沙（5m 贴耳）+ 3D 哨声（阵风时随机方位 18-43m）。
## 各层跟随玩家固定方向偏移 → 转身时风声在立体声场中移动，有空间深度。
## 慢速正弦组合模拟阵风起落，同时动画化 Ambient 总线低通滤波截止频率。

const BUS := "Ambient"

const AudioSynthScript := preload("res://scripts/audio_synth.gd")

var _players: Array[AudioStreamPlayer3D] = []
var _rustle: AudioStreamPlayer3D
var _whistle: AudioStreamPlayer3D
var _leaf_mats: Array = []
var _tree_rustles: Array[AudioStreamPlayer3D] = []
var _tree_rustle_timer := 0.0
var _t := 0.0
var _gust := 0.4
var _gust_smooth := 0.4
var _lp: AudioEffectLowPassFilter
var storm_muffle := 0.0     # 雷暴前兆：压低 Ambient 低通截止（风声变闷），0=正常
var lp_floor_boost := 0.0   # 雷暴中提高低通下限（暴雨期间风声仍保留高频透气感）
var storm_leaf_boost := 0.0 # 雷暴中叶片摆动增幅（乘数，0=正常）
const WIND_DIR := Vector3(6.0, 4.0, 12.0)   # 风从东北方向来（使用时归一化）


## 当前阵风强度（0..1，平滑后），供雷暴系统联动雨线倾斜/雨声
func gust_level() -> float:
	return _gust_smooth


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE  # 暂停菜单时风声一并停止（避免低频轰鸣单独暴露成"直升机声"）
	if get_meta("staged_build", false):
		_build_staged()   # 加载流程：每构建一个音源让出一帧
		return
	_build_all()


## 同步路径：与旧版完全一致（一条龙创建全部风声音源）
func _build_all() -> void:
	_build_layers()
	_build_rustle()
	_build_whistle()
	_build_lp()
	_build_world_refs()
	_build_tree_rustles()


## 分阶段路径：每条声音一帧，帧间让出（加载界面保持响应）。
## 注意：合成协程必须用 await 串行等待完成——不等待的协程会跨帧存活，
## 在 world_ready 之后继续占用主线程合成，导致游戏开局持续卡顿且风声缺失。
## 串行合成每帧只让一块，主线程停顿稳定在块级（不并发，避免多协程挤占
## 同一帧导致帧率塌陷）；全部完成后才置位 staged_build_done。
func _build_staged() -> void:
	await _build_layers(_synth_cb())
	await _build_rustle(_synth_cb())
	await _build_whistle(_synth_cb())
	_build_lp()
	_build_world_refs()
	await _build_tree_rustles(_synth_cb())
	set_meta("staged_build_done", true)   # 主场景等待此标记后才发出 world_ready


## 合成让帧回调：分阶段构建时逐块让帧（不传则同步完成）。
## 注意：用绑定方法而非 lambda——lambda 协程跨帧存活在引擎卸载时会崩溃（4.7 mono）。
func _synth_cb() -> Callable:
	return _frame.bind()


func _frame() -> void:
	await get_tree().process_frame


func _build_layers(yield_cb: Callable = Callable()) -> void:
	# 三层风：距离越远越低沉（空间深度）
	# 注：合成函数含 await（yield_cb 为空时同步完成），调用方须 await 取返回值
	var layers: Array = []
	layers.append([await AudioSynthScript.wind_low(101, yield_cb), -15.0, 30.0])
	layers.append([await AudioSynthScript.wind_mid(202, yield_cb), -18.0, 15.0])
	layers.append([await AudioSynthScript.wind_hiss(303, yield_cb), -27.0, 7.0])
	for l in layers:
		var p := AudioStreamPlayer3D.new()
		p.bus = BUS
		p.stream = l[0]
		p.volume_db = -80.0
		p.max_distance = 60.0
		p.unit_size = l[2]   # 参考距离 = 层距离，跟随玩家保持恒定响度
		add_child(p)
		p.play()
		_players.append(p)
		p.finished.connect(_loop_restart.bind(p))


func _build_rustle(yield_cb: Callable = Callable()) -> void:
	# 树叶沙沙（近处）
	_rustle = AudioStreamPlayer3D.new()
	_rustle.bus = BUS
	_rustle.stream = await AudioSynthScript.rustle(404, yield_cb)
	_rustle.volume_db = -80.0
	_rustle.max_distance = 40.0
	_rustle.unit_size = 5.0
	add_child(_rustle)
	_rustle.play()
	_rustle.finished.connect(_loop_restart.bind(_rustle))


func _build_whistle(yield_cb: Callable = Callable()) -> void:
	# 哨声（阵风时触发，随机方位）
	_whistle = AudioStreamPlayer3D.new()
	_whistle.bus = BUS
	_whistle.stream = await AudioSynthScript.whistle_gust(505, yield_cb)
	_whistle.volume_db = -34.0
	_whistle.max_distance = 80.0
	_whistle.unit_size = 10.0
	add_child(_whistle)


func _build_lp() -> void:
	var bus_idx := AudioServer.get_bus_index(BUS)
	if bus_idx >= 0:
		for i in AudioServer.get_bus_effect_count(bus_idx):
			var e := AudioServer.get_bus_effect(bus_idx, i)
			if e is AudioEffectLowPassFilter:
				_lp = e
				break
	if _lp == null:
		_lp = AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(bus_idx, _lp)
	_lp.cutoff_hz = 700.0


func _build_world_refs() -> void:
	# 收集叶片风动画材质（world_gen 生成的）
	var world: Node = get_parent().get("world")
	if world != null:
		_leaf_mats = world.get("leaf_wind_mats")


func _build_tree_rustles(yield_cb: Callable = Callable()) -> void:
	# 3D 树叶摩擦声池：循环沙沙，放到玩家最近的树上（树冠位置）
	for i in 4:
		var r := AudioStreamPlayer3D.new()
		r.bus = BUS
		r.stream = await AudioSynthScript.rustle(404, yield_cb)
		r.volume_db = -80.0
		r.max_distance = 55.0
		r.unit_size = 8.0
		add_child(r)
		r.play()
		_tree_rustles.append(r)


## 把 4 个树叶摩擦声源放到玩家最近的树上（树冠位置）
func _reassign_tree_rustles() -> void:
	var world: Node = get_parent().get("world")
	if world == null:
		return
	var trees: Array = world.get("trees")
	var p: Node3D = get_parent().get("player") as Node3D
	if p == null or trees.size() == 0:
		return
	var dists: Array = []
	for t in trees:
		dists.append([(t.global_position - p.global_position).length_squared(), t])
	dists.sort_custom(func(a, b): return a[0] < b[0])
	for i in _tree_rustles.size():
		if i >= dists.size():
			break
		var t: Node3D = dists[i][1]
		var s: float = t.scale.y
		_tree_rustles[i].global_position = t.global_position + Vector3(0, 3.0 * s, 0)


## 触发一声远处哨音（阵风来的信号，随机方位 18-43m）
func blow_whistle() -> void:
	if _whistle != null and _whistle.is_inside_tree() and not _whistle.playing:
		var p: Node3D = get_parent().get("player") as Node3D
		if p != null:
			var a := randf() * TAU
			var d := 18.0 + randf() * 25.0
			_whistle.global_position = p.global_position + Vector3(cos(a) * d, 3.0 + randf() * 4.0, sin(a) * d)
		_whistle.play()
		_whistle.volume_db = -30.0 - randf() * 6.0


func _loop_restart(p: AudioStreamPlayer3D) -> void:
	p.play()


func _process(delta: float) -> void:
	_t += delta

	# 阵风信号：两个慢正弦相乘，产生一阵一阵的起落
	var g1 := 0.5 + 0.5 * sin(TAU * 0.043 * _t)
	var g2 := 0.5 + 0.5 * sin(TAU * 0.011 * _t + 2.1)
	var target := 0.18 + 0.82 * g1 * g2
	_gust = lerpf(_gust, target, 1.0 - exp(-delta * 2.5))
	_gust_smooth = lerpf(_gust_smooth, _gust, 1.0 - exp(-delta * 1.2))

	# 各层跟随玩家，保持固定方向偏移（转身时风声在声场中移动）
	# _players/_rustle 守卫：分阶段构建期间（前几帧）音源尚未全部创建，跳过跟随
	var p: Node3D = get_parent().get("player") as Node3D
	if p != null and _players.size() >= 3:
		var base: Vector3 = p.global_position
		var dir := WIND_DIR.normalized()
		_players[0].global_position = base + dir * 30.0
		_players[1].global_position = base + dir * 15.0
		_players[2].global_position = base + dir * 7.0
		if _rustle != null and _rustle.is_inside_tree():
			_rustle.global_position = base + dir * 5.0   # 合成期间 _rustle 已赋值但未入树，须查树内

	# 各层音量随风起伏（高处风更大）
	var lv := [-15.0 + 13.0 * _gust, -18.0 + 11.0 * _gust, -27.0 + 10.0 * pow(_gust, 1.4)]
	for i in _players.size():
		_players[i].volume_db = lv[i]
		# 细微的音高漂移，让风声更"活"
		_players[i].pitch_scale = [1.0, 0.9 + 0.1 * sin(_t * 0.31 + i), 1.04 + 0.12 * sin(_t * 0.17 + i)][i]

	# 树叶沙沙：风越大越响（分阶段构建期间 _rustle 可能尚未创建）
	if _rustle != null:
		_rustle.volume_db = -22.0 + 9.0 * _gust

	# 叶片随风抖动（顶点着色器风力参数；雷暴期间整体增幅）
	for m in _leaf_mats:
		m.set_shader_parameter("wind_strength", _gust_smooth * (1.0 + storm_leaf_boost))

	# 树冠 3D 树叶摩擦声：每 1.5s 重选最近的树，音量随风起伏
	_tree_rustle_timer += delta
	if _tree_rustle_timer >= 1.5:
		_tree_rustle_timer = 0.0
		_reassign_tree_rustles()
	for r in _tree_rustles:
		r.volume_db = -24.0 + 9.0 * _gust_smooth

	# 低通滤波随阵风打开（雷暴：风暴系统可压低截止变闷 / 抬高下限保透气）
	if _lp != null:
		var lp_target := (500.0 + 2600.0 * _gust_smooth) * (1.0 - storm_muffle) + lp_floor_boost
		_lp.cutoff_hz = lerpf(_lp.cutoff_hz, lp_target, 1.0 - exp(-delta * 1.5))
