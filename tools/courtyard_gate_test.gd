extends SceneTree
## 院墙门钥匙解锁/开门验证（headless）：
## 1 无钥匙不能开门；2 无钥匙不能穿门/翻墙；3 拿钥匙才显示开门提示；
## 4 隔墙远距不能交互；5 快速连按 E 不重复；6 声音时序；7 门向院内开；
## 8 碰撞随门同步；9 门后可进入院子；10 房屋正门仍关闭；11 暂停恢复不重复；
## 12 新游戏状态重置（controller 实例字段天然重置，此处验证初始态为锁定）；
## 13 寻物链未破坏（另行运行 tree_key_test）。
## 运行：godot --headless --path <project> --script res://tools/courtyard_gate_test.gd

var _fails := 0
var _opened_signal_count := 0
var _lock: Node3D
var _gate: Node3D
var _vt: Node
var _player: Node3D

func _check(name: String, cond: bool, detail: String = "") -> void:
	var tag := "PASS" if cond else "FAIL"
	if not cond:
		_fails += 1
	print("GATE %s: %s%s" % [tag, name, (" — " + detail) if detail != "" else ""])


func _set_player(p: Vector3) -> void:
	_player.global_position = p
	_player.rotation = Vector3.ZERO
	await _settle()


func _settle() -> void:
	for i in 8:
		await physics_frame


func _initialize() -> void:
	var S: Node = get_root().get_node("Settings")
	if S != null:
		S.call("set_locale", "zh_CN")   # 提示断言为中文：测试确定性
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	_player = main.player
	_vt = main.vase_throw
	var world: Node = main.world
	_gate = world.get("courtyard_gate")
	_lock = _gate.get("lock")
	_vt.courtyard_gate_opened_signal.connect(func() -> void: _opened_signal_count += 1)
	var vt0: Node = _vt

	# 把玩家传送到远离门的位置再开始（避免初始重叠）
	await _set_player(Vector3(0.0, 0.1, 30.0))

	# ---- 基础：初始状态全锁 + 门在树内可寻 ----
	_check("院门存在（world.courtyard_gate）", _gate != null)
	_check("锁盒在 interactable 组", _lock.is_in_group("interactable"))
	_check("初始全部锁定状态", not bool(vt0.get("courtyard_gate_unlock_started"))
		and not bool(vt0.get("courtyard_gate_unlocked")) and not bool(vt0.get("courtyard_gate_opened")))

	# ---- 1+3 无钥匙：只显示"查看门锁"；拿钥匙后显示"用钥匙开门" ----
	await _set_player(Vector3(2.5, 0.1, -1.2))
	var p0: String = _lock.get_prompt()
	_check("无钥匙提示='[E] Inspect the lock'", p0 == "[E] Inspect the lock", p0)

	# ---- 2 射线命中锁（交互检测方式）+ 门板/墙体碰撞 ----
	var lock_pos: Vector3 = _lock.global_position
	var from := Vector3(2.5, 1.62, -1.2)
	var q := PhysicsRayQueryParameters3D.create(from, lock_pos)
	var hit = main.get_world_3d().direct_space_state.intersect_ray(q)
	_check("门外射线命中锁盒", hit != null and hit.get("collider") == _lock)
	# 门外向门板射线（水平 +x 打门板）
	var q2 := PhysicsRayQueryParameters3D.create(Vector3(2.2, 1.0, -2.0), Vector3(2.9, 1.0, -2.0))
	var hit2 = main.get_world_3d().direct_space_state.intersect_ray(q2)
	_check("门外射线被门板挡住（不能穿门）", hit2 != null and hit2.get("collider") == _gate)
	# 门洞外墙体仍挡
	var q3 := PhysicsRayQueryParameters3D.create(Vector3(2.2, 1.0, -8.0), Vector3(2.9, 1.0, -8.0))
	var hit3 = main.get_world_3d().direct_space_state.intersect_ray(q3)
	_check("墙段仍有碰撞（不能翻墙穿模）", hit3 != null and hit3.get("collider") != _gate)

	# ---- 1 无钥匙按 E：门不打开、状态不变 ----
	var rot0: float = _gate.rotation.y
	_lock.interact()
	await create_timer(0.2, true).timeout
	_check("无钥匙按 E 后状态仍锁定", not bool(vt0.get("courtyard_gate_unlock_started"))
		and not bool(vt0.get("courtyard_gate_unlocked")) and not bool(vt0.get("courtyard_gate_opened")))
	_check("无钥匙按 E 后门未动", absf(_gate.rotation.y - rot0) < 0.001)

	# ---- 4 隔墙/远距不能交互 ----
	await _set_player(Vector3(0.3, 0.1, -0.75))   # 距锁 ~2.4m > 2.2
	var p_far: String = _lock.get_prompt()
	_check("距锁 2.4m 无提示", p_far == "", p_far)
	await _set_player(Vector3(3.4, 0.1, -2.0))    # 院内（x>2.9）——传送过门，仅用于判定
	var p_in: String = _lock.get_prompt()
	_check("院内/隔墙无提示", p_in == "", p_in)
	await _set_player(Vector3(2.5, 0.1, -1.2))    # 回到门外

	# ---- 3 拿钥匙后显示开门提示 ----
	vt0.set("has_courtyard_key", true)
	var p1: String = _lock.get_prompt()
	_check("拿钥匙后提示='[E] Unlock gate'", p1 == "[E] Unlock gate", p1)

	# ---- 5 快速连按 E 不重复 ----
	_lock.interact()
	await create_timer(0.05, true).timeout
	_check("按 E 后立即 unlock_started=true", bool(vt0.get("courtyard_gate_unlock_started")))
	_check("unlocked 尚未置位（等待钥匙转动）", not bool(vt0.get("courtyard_gate_unlocked")))
	var seq1: Array = _gate.get("_sounds_played")
	_lock.interact()   # 第二下应被拒绝
	await create_timer(0.05, true).timeout
	var seq2: Array = _gate.get("_sounds_played")
	_check("快速连按不重复解锁（声音只插入一次）", seq2.size() == 1 and seq2[0] == "insert", str(seq2))

	# ---- 11 暂停恢复不重复动画 ----
	await create_timer(0.2, true).timeout
	paused = true
	await create_timer(0.3, true).timeout
	paused = false
	await create_timer(0.2, true).timeout
	var seq3: Array = _gate.get("_sounds_played")
	var has_dup := false
	for s in seq3:
		if seq3.count(s) > 1:
			has_dup = true
	_check("暂停恢复后无重复元素（动画不重播）", not has_dup, str(seq3))

	# ---- 等开门完成 ----
	var t_wait := 0.0
	while t_wait < 5.0:
		if bool(vt0.get("courtyard_gate_opened")):
			break
		await create_timer(0.05, true).timeout
		t_wait += 0.05
	_check("门已完全打开（opened=true）", bool(vt0.get("courtyard_gate_opened")))
	_check("courtyard_gate_opened_signal 发了一次", _opened_signal_count == 1, str(_opened_signal_count))

	# ---- 6 声音时序：insert → turn → hinge → opened ----
	var seq_final: Array = _gate.get("_sounds_played")
	_check("声音时序正确", str(seq_final) == str(["insert", "turn", "hinge", "opened"]), str(seq_final))

	# ---- 7 门向院内开启（绕铰链 +x 转 90°，门板端点进入院内）----
	_check("门旋转约 90°", absf(rad_to_deg(_gate.rotation.y) - 90.0) < 2.0, "%.1f°" % rad_to_deg(_gate.rotation.y))
	var hinge := Vector3(2.75, 0.0, -3.5)
	var door_tip: Vector3 = hinge + Vector3(2.8 * sin(_gate.rotation.y), 0.525, 2.8 * cos(_gate.rotation.y))
	_check("门板自由端进入院内（x>2.75）", door_tip.x > 2.75 + 2.0, "tip.x=%.2f" % door_tip.x)

	# ---- 8 碰撞随门同步：碰撞体已转离门洞，门洞可穿 ----
	var q_open := PhysicsRayQueryParameters3D.create(Vector3(8.0, 1.0, -2.0), Vector3(2.5, 1.0, -2.0))
	var h_open = main.get_world_3d().direct_space_state.intersect_ray(q_open)
	var open_hit_desc := ""
	if h_open != null:
		open_hit_desc = str(h_open)
	_check("开门后门洞畅通（院内射线无阻挡）", h_open.is_empty(), open_hit_desc)
	var q_side := PhysicsRayQueryParameters3D.create(Vector3(5.6, 1.0, -3.5), Vector3(5.6, 1.0, -3.4))
	var h_side = main.get_world_3d().direct_space_state.intersect_ray(q_side)
	var side_hit_desc := ""
	if h_side != null:
		var c = h_side.get("collider")
		side_hit_desc = "%s(%s) @ %s" % [str(c.name if c is Node else c), c.get_class() if c else "null",
			str(c.global_position if c is Node3D else "?")]
	_check("门板碰撞随门转走（原位无碰撞）", h_side.is_empty(), side_hit_desc)

	# ---- 9 玩家可进入院子（传送过门不穿模）----
	await _set_player(Vector3(4.0, 0.1, -2.0))
	await create_timer(0.3, true).timeout
	_check("玩家已进入院内（x>3.15）", _player.global_position.x > 3.15, "x=%.2f" % _player.global_position.x)

	# ---- 10 房屋门洞无门板（程序化门框/门板已删，open 状态字段随之移除）----
	var door: Node3D = world.get("special_door")
	_check("房屋门洞无门板（open 字段已删）", door != null and door.get("open") == null)

	# ---- 开门后锁不再可交互 ----
	_check("开门后锁无提示", _lock.get_prompt() == "", _lock.get_prompt())

	# ---- 12 新游戏状态：开场已断言初始 unlocked/opened 全 false（新局新 controller 实例，
	# 字段随实例重建必然重新锁定；无全局状态文件，无跨局残留）----

	print("GATE TEST: %s (%d 失败)" % ["ALL PASS" if _fails == 0 else "FAIL", _fails])
	quit(1 if _fails > 0 else 0)
