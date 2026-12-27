extends RefCounted
## Work for the other processor cores. Godot keeps every finished job until it is collected, so whoever hands out jobs collects them each frame
## and waits for the rest before going (an uncollected job crashes the program when it ends). Give it methods, not lambdas, that load no files.
## A browser has no other cores for us: there the jobs wait in line and take `spare` milliseconds of each frame on average.

static var alone := OS.has_feature("nothreads")
static var spare := 6.0
static var _owed := 0.0                         ## milliseconds somebody has taken too much
static var _frame := -1
var ids: Array[int] = []
var line: Array[Callable] = []


func add(job: Callable) -> void:
	if alone:
		line.append(job)
	else:
		ids.append(WorkerThreadPool.add_task(job))


func collect() -> void:
	if alone:
		if _frame != Engine.get_process_frames():
			_frame = Engine.get_process_frames()
			_owed = maxf(_owed - spare, -spare)
		while not line.is_empty() and _owed <= 0.0:
			var t := Time.get_ticks_usec()
			line.pop_front().call()
			_owed += (Time.get_ticks_usec() - t) / 1000.0
		return
	for i in range(ids.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(ids[i]):
			WorkerThreadPool.wait_for_task_completion(ids[i])
			ids.remove_at(i)


func finish() -> void:
	line.clear()
	while not ids.is_empty():
		RenderingServer.force_sync()                            # a job may be waiting for the renderer, and that works on this thread
		OS.delay_msec(1)
		collect()
