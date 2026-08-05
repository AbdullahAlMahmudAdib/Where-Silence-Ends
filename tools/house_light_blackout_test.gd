extends SceneTree
## 全村停电/单户复明联动验证（headless）：
## A 开局全部房屋窗户齐亮（呼吸/闪烁，含红灯笼户 4 窗）/
## B 全巷断电（ambience._blackout_lights 等价玩家走到第二盏路灯）→ 全村窗户真黑
##   （lit=false + emission 归零 + albedo 压成不透明纯黑——只断 steady 不算黑窗，
##   UNSHADED 材质 emission 归零后 albedo 仍可见）/ 红灯笼/门口闪灯全灭 /
## C 院门打开 → 红灯笼户保持黑暗（敲门前不提前复明）/
## D 敲门 → 仅红灯笼户亮起（窗户 lit=true 锁定 1.7 + 门口闪灯稳定 + 红灯笼复明），
##   其他房屋窗户保持黑窗 /
## E 路灯保持熄灭（永不复活，红灯笼户复明不影响路灯）。
## 运行：godot --headless --path <project> --script res://tools/house_light_blackout_test.gd

const LightFlickerScript := preload("res://scripts/light_flicker.gd")
const WindowGlowScript := preload("res://scripts/window_glow.gd")

var main: Node
var world: Node
var house: Node3D
var area: Node3D
var flicker: Node = null

func _make_probe(dur: float = 0.8) -> AudioStreamWAV:
	var n := int(22050 * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := int(2000.0 * sin(TAU * 90.0 * i / 22050.0))
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.stereo = false
	w.data = data
	return w

## 指定房屋所有窗户 glow 的真实状态列表：[lit, steady_level, emission_mult, albedo]
func _glow_states(h: Node3D) -> Array:
	var out := []
	for c in h.get_children():
		if c.get_script() == WindowGlowScript:
			var m: StandardMaterial3D = c.get("mat")
			out.append([bool(c.get("lit")), float(c.get("steady_level")),
				m.emission_energy_multiplier, m.albedo_color])
	return out

## 全部房屋窗户是否都满足"黑窗"（lit=false + emission≈0 + albedo 纯黑不透明）
func _all_windows_black() -> bool:
	for h in world.houses:
		for s in _glow_states(h as Node3D):
			if s[0] or s[2] > 0.01 or s[3].r > 0.01 or s[3].g > 0.01 or s[3].b > 0.01 or s[3].a < 0.99:
				return false
	return true

## 全部房屋窗户是否都满足"亮窗"（lit=true + albedo 暖黄）
func _all_windows_lit() -> bool:
	for h in world.houses:
		for s in _glow_states(h as Node3D):
			if not s[0] or s[3].r < 0.9:
				return false
	return true

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	world = main.world
	house = world.special_house as Node3D
	area = world.special_door_interact_area as Node3D
	for c in house.get_children():
		if c.get_script() == LightFlickerScript:
			flicker = c
	main.storm.set("state", 2)   # 跳过雷暴自动启动，专注灯光链路
	var lm: StandardMaterial3D = world.special_lantern_mat
	var ll: OmniLight3D = world.special_lantern_light

	# ---- 测试 A：开局全村窗户齐亮（lit=true + 暖黄 albedo，呼吸/闪烁）----
	var ws := _glow_states(house)
	var all_lit := true
	for s in ws:
		if not s[0] or s[3].r < 0.9:
			all_lit = false
	print("HOUSE A: 开局 红灯笼户窗户=%d 全亮=%s 全村全亮=%s 红灯笼emission=%.1f light=%.2f 闪灯off=%s" % [
		ws.size(), str(all_lit), str(_all_windows_lit()), lm.emission_energy_multiplier, ll.light_energy, str(flicker.get("_off"))])
	if ws.size() != 4 or not all_lit or not _all_windows_lit() or lm.emission_energy_multiplier < 1.5 or ll.light_energy < 0.5 or bool(flicker.get("_off")):
		print("HOUSE FAIL A: 开局灯光状态异常")
		quit(1)
		return

	# ---- 测试 B：全巷断电 → 全村窗户真黑（等 2.5s 路灯动画 + 断电联动完成）----
	main.ambience._blackout_lights()
	await create_timer(4.0, true).timeout
	var all_black := _all_windows_black()
	print("HOUSE B: 断电后 红灯笼户全黑=%s 全村窗户真黑=%s 红灯笼emission=%.1f light=%.2f 闪灯off=%s" % [
		str(all_black), str(all_black), lm.emission_energy_multiplier, ll.light_energy, str(flicker.get("_off"))])
	if not all_black or lm.emission_energy_multiplier > 0.01 or ll.light_energy > 0.01 or not bool(flicker.get("_off")):
		print("HOUSE FAIL B: 断电后全村窗户/红灯笼户灯光未真黑（贴图仍发黄）")
		quit(1)
		return

	# ---- 测试 C：院门打开 → 红灯笼户保持黑暗（敲门前不提前复明）----
	main.vase_throw.set("courtyard_gate_opened", true)
	main.vase_throw.courtyard_gate_opened_signal.emit()
	await create_timer(0.5, true).timeout
	var special_still_black := true
	for s in _glow_states(house):
		if s[0] or s[2] > 0.01 or s[3].r > 0.01:
			special_still_black = false
	print("HOUSE C: 开门后 红灯笼户仍全黑=%s 红灯笼emission=%.1f light=%.2f（应保持黑暗）" % [
		str(special_still_black), lm.emission_energy_multiplier, ll.light_energy])
	if not special_still_black or lm.emission_energy_multiplier > 0.01 or ll.light_energy > 0.01:
		print("HOUSE FAIL C: 院门打开后红灯笼户被提前复明")
		quit(1)
		return

	# ---- 测试 D：敲门 → 仅红灯笼户亮起（其他房屋保持黑窗）----
	main.girl_reveal.dialogue_line1_stream = _make_probe(0.8)
	main.girl_reveal.dialogue_line2_stream = _make_probe(0.8)
	main.girl_reveal.dialogue_line3_stream = _make_probe(0.8)
	area.interact()   # 敲门
	# 灯光在敲门声结束后约 0.8~1.2s 亮起：等待 house_lit（最长 3s）再断言
	var t2 := 0.0
	while t2 < 3.0 and not bool(main.girl_reveal.get("house_lit")):
		await create_timer(0.05, true).timeout
		t2 += 0.05
	var special_locked := true
	var special_lit := true
	for s in _glow_states(house):
		if s[1] != 1.7 or not s[0] or s[3].r < 0.9:
			special_locked = false
		if not s[0]:
			special_lit = false
	var others_dark := true
	for h in world.houses:
		if h == house:
			continue
		for s in _glow_states(h as Node3D):
			if s[0] or s[2] > 0.01 or s[3].r > 0.01:
				others_dark = false
	print("HOUSE D: 敲门后 红灯笼户窗户锁定1.7且亮=%s 闪灯broken=%s off=%s energy=%.2f 红灯笼emission=%.1f light=%.2f 其他房屋保持黑窗=%s" % [
		str(special_locked), str(flicker.get("broken")), str(flicker.get("_off")), (flicker as OmniLight3D).light_energy, lm.emission_energy_multiplier, ll.light_energy, str(others_dark)])
	if not special_locked or not special_lit or bool(flicker.get("broken")) or bool(flicker.get("_off")) or (flicker as OmniLight3D).light_energy <= 0.01 \
			or lm.emission_energy_multiplier < 1.5 or ll.light_energy < 0.5 or not others_dark:
		print("HOUSE FAIL D: 敲门后灯光未按'仅红灯笼户'亮起")
		quit(1)
		return

	# ---- 测试 E：路灯保持熄灭（红灯笼户复明不影响路灯）----
	var lamp_still_off := 0
	var lamp_total := 0
	for li in world.lights:
		if li.has_meta("lamp_index"):
			lamp_total += 1
			if bool(li.get("_off")):
				lamp_still_off += 1
	print("HOUSE E: 路灯熄灭数=%d/%d（应全灭，不复活）" % [lamp_still_off, lamp_total])
	if lamp_total < 5 or lamp_still_off != lamp_total:
		print("HOUSE FAIL E: 路灯被意外复活")
		quit(1)
		return

	print("HOUSE LIGHT TEST: ALL PASS")
	quit(0)
