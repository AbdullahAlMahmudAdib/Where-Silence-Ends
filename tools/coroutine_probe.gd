extends SceneTree
## 探针：Godot 4.7 static 函数是否允许 await（协程），以及无 yield 分支时的行为
## 运行：godot --headless --path <project> --script res://tools/coroutine_probe.gd

static func _static_with_await(n: int, cb: Callable = Callable()) -> int:
	# 静态函数内 await —— 若编译/运行报错则说明 static 不能作协程
	var sum := 0
	for i in n:
		sum += i
		if cb.is_valid() and i % 1000 == 0:
			await cb.call()
	return sum

func _instance_with_await(n: int, cb: Callable = Callable()) -> int:
	var sum := 0
	for i in n:
		sum += i
		if cb.is_valid() and i % 1000 == 0:
			await cb.call()
	return sum

func _initialize() -> void:
	# 1) 静态协程：无 cb → 应同步完成
	var t0 := Time.get_ticks_usec()
	var a: int = await _static_with_await(10)
	print("PROBE static+await 无cb: %d 耗时=%.1fms（应同步 ~0）" % [a, (Time.get_ticks_usec() - t0) / 1000.0])
	# 2) 静态协程：有 cb → 每 1000 次 yield 一次
	var t1 := Time.get_ticks_usec()
	var frames := 0
	var b: int = await _static_with_await(20000, func():
		await create_timer(0.0, true).timeout
		frames += 1)
	print("PROBE static+await 有cb: %d yield=%d次 耗时=%.1fms（应跨 20 帧）" % [b, frames, (Time.get_ticks_usec() - t1) / 1000.0])
	# 3) 实例协程对照
	var t2 := Time.get_ticks_usec()
	var c: int = await _instance_with_await(10)
	print("PROBE instance+await 无cb: %d 耗时=%.1fms" % [c, (Time.get_ticks_usec() - t2) / 1000.0])
	quit(0)
