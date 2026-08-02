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
var _cicadas: AudioStreamPlayer
var _trigger1_z := 0.0
var _trigger2_z := 0.0
var _trigger1_done := false
var _trigger2_done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_crickets = AudioStreamPlayer.new()
	_crickets.bus = BUS
	_crickets.stream = AudioSynthScript.crickets()
	_crickets.volume_db = -27.0
	add_child(_crickets)
	_crickets.play()

	# 持续的蝉声铺底（走到第一盏路灯后渐隐）
	_cicadas = AudioStreamPlayer.new()
	_cicadas.bus = BUS
	_cicadas.stream = AudioSynthScript.cicadas()
	_cicadas.volume_db = -20.0
	add_child(_cicadas)
	_cicadas.play()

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
	t.chain().tween_callback(func() -> void:
		_cicadas.stop()
		_crickets.stop())


## 全巷路灯闪烁后熄灭
func _blackout_lights() -> void:
	var w: Node = _world.get("world") as Node
	var lights: Array = w.get("lights") if w != null else []
	for li in lights:
		if li.has_method("blackout"):
			li.blackout()
