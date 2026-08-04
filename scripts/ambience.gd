class_name Ambience
extends Node
## 环境事件调度：蟋蟀夜鸣铺底，随机触发远处吱呀声、
## 哨风、路灯乱闪，制造不安感。

const BUS := "Ambient"

const AudioSynthScript := preload("res://scripts/audio_synth.gd")

var _crickets: AudioStreamPlayer
var _creak_far: AudioStreamPlayer3D
var _timer: Timer
var _world: Node
var _cicadas: AudioStreamPlayer        # 远处蝉群底噪（低音量、连绵）
var _cicada_near: Array = []          # 近处 3D 蝉声玩家池（距离/方向/强弱随机）
var _cicada_call: AudioStreamWAV
var _cicada_timer: Timer
var _trigger1_z := 0.0
var _trigger2_z := 0.0
var _trigger1_done := false
var _trigger2_done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE  # 暂停菜单时环境声（蟋蟀/蝉）一并停止

	_crickets = AudioStreamPlayer.new()
	_crickets.bus = BUS
	_crickets.stream = AudioSynthScript.crickets()
	_crickets.volume_db = -27.0
	add_child(_crickets)
	_crickets.play()

	# 远处蝉群底噪：低音量、连绵不断的声墙
	_cicadas = AudioStreamPlayer.new()
	_cicadas.bus = BUS
	_cicadas.stream = AudioSynthScript.cicadas()
	_cicadas.volume_db = -30.0
	add_child(_cicadas)
	_cicadas.play()

	# 近处 3D 蝉声池：随机在玩家周围出现单只鸣叫（距离/方向/强弱不同）
	_cicada_call = AudioSynthScript.cicada_call()
	for i in 3:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = BUS
		p3.stream = _cicada_call
		p3.max_distance = 45.0
		p3.unit_size = 6.0
		p3.volume_db = -80.0
		add_child(p3)
		_cicada_near.append(p3)
	_cicada_timer = Timer.new()
	_cicada_timer.wait_time = 5.0
	_cicada_timer.timeout.connect(_on_cicada_tick)
	add_child(_cicada_timer)
	_cicada_timer.start()

	_creak_far = AudioStreamPlayer3D.new()
	_creak_far.bus = "Effects"
	_creak_far.stream = AudioSynthScript.door_creak_open()
	_creak_far.max_distance = 40.0
	_creak_far.unit_size = 6.0
	add_child(_creak_far)

	_timer = Timer.new()
	_timer.wait_time = 14.0
	_timer.timeout.connect(_on_event_tick)
	add_child(_timer)
	_timer.start()


func setup(world: Node) -> void:
	_world = world
	# 玩家从 z=88 向南走：取行进方向上前两盏灯的位置作为触发点
	var w: Node = world.get("world") as Node
	var lights: Array = w.get("lights") if w != null else []
	var zs: Array = []
	for li in lights:
		zs.append(li.global_position.z)
	zs.sort()
	zs.reverse()
	var ahead: Array = []
	for z in zs:
		if z < 88.0:
			ahead.append(z)
	if ahead.size() >= 2:
		_trigger1_z = ahead[0]
		_trigger2_z = ahead[1]


func _on_event_tick() -> void:
	_timer.wait_time = randf_range(12.0, 30.0)
	_timer.start()
	if _world == null:
		return
	var roll := randf()
	if roll < 0.3:
		# 远处某户人家的门轴吱呀
		var houses := _world.get("houses") as Array
		if houses.size() > 0 and _world.get("player") != null:
			var h: Node3D = houses[randi() % houses.size()]
			var p: Node3D = _world.get("player")
			if h.global_position.distance_to(p.global_position) < 45.0:
				_creak_far.global_position = h.global_position + Vector3(0, 1.5, 0)
				_creak_far.volume_db = -30.0 - randf() * 5.0
				_creak_far.play()
	elif roll < 0.5:
		var w := _world.get("wind") as Node
		if w != null and w.has_method("blow_whistle"):
			w.blow_whistle()
	elif roll < 0.75:
		# 某盏灯突然乱闪一阵
		var flickers := _world.get("flicker_lights") as Array
		if flickers.size() > 0:
			var f = flickers[randi() % flickers.size()]
			if f.has_method("flicker_boost"):
				f.flicker_boost(1.2 + randf() * 1.6)


## 近处蝉声定时触发：随机挑一个空闲的 3D 玩家，放到玩家周围随机位置
func _on_cicada_tick() -> void:
	_cicada_timer.wait_time = randf_range(4.0, 10.0)
	if _world == null:
		return
	var p: Node = _world.get("player")
	if p == null:
		return
	for pl in _cicada_near:
		if not pl.playing:
			var a := randf() * TAU
			var d := 6.0 + randf() * 14.0
			pl.global_position = p.global_position + Vector3(cos(a) * d, randf() * 0.5, sin(a) * d)
			pl.pitch_scale = randf_range(0.92, 1.08)
			pl.volume_db = randf_range(-16.0, -6.0)
			pl.play()
			return


## 蝉声/蟋蟀随玩家行进触发的渐隐与断电序列
func _process(_delta: float) -> void:
	if _world == null:
		return
	var p: Node = _world.get("player")
	if p == null:
		return
	var z: float = p.global_position.z
	if not _trigger1_done and z <= _trigger1_z:
		# 走到第一盏路灯：蝉声立即停止，只剩微风
		_trigger1_done = true
		_stop_insects()
	elif not _trigger2_done and z <= _trigger2_z:
		# 走到第二盏路灯：全巷路灯闪烁后熄灭
		_trigger2_done = true
		_blackout_lights()


## 蝉声与蟋蟀立即停止（0.4 秒极短淡出防爆音，听感为戛然而止）
func _stop_insects() -> void:
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(_cicadas, "volume_db", -80.0, 0.4)
	t.tween_property(_crickets, "volume_db", -80.0, 0.4)
	for pl in _cicada_near:
		t.tween_property(pl, "volume_db", -80.0, 0.4)
	t.chain().tween_callback(func() -> void:
		_cicadas.stop()
		_crickets.stop()
		for pl in _cicada_near:
			pl.stop())
	_cicada_timer.stop()


## 全巷路灯闪烁后熄灭：路灯先进入 2.5s 抽搐熄灭动画；在动画完成的那一刻
## （路灯 _off 全部置位、风暴 T=0 的前后脚）调用 set_village_power(false)，
## 让全村房屋窗户变黑（红灯笼户同样黑暗）——统一入口，调用恰好一次。
func _blackout_lights() -> void:
	var w: Node = _world.get("world") as Node
	var lights: Array = w.get("lights") if w != null else []
	for li in lights:
		if li.has_method("blackout"):
			li.blackout()
	# 等 2.5s 抽搐动画完成（与 LightFlicker._process 的 _off 置位时刻对齐）
	create_tween().tween_callback(_village_blackout).set_delay(2.5)


func _village_blackout() -> void:
	var w: Node = _world.get("world") as Node
	if w != null and w.has_method("set_village_power"):
		w.set_village_power(false)
