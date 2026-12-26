extends RefCounted
## Work for the other processor cores. Godot keeps every finished job until it is collected, so whoever hands out jobs collects them each frame
## and waits for the rest before going (an uncollected job crashes the program when it ends). Give it methods, not lambdas, that load no files.

var ids: Array[int] = []


func add(job: Callable) -> void:
	ids.append(WorkerThreadPool.add_task(job))


func collect() -> void:
	for i in range(ids.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(ids[i]):
			WorkerThreadPool.wait_for_task_completion(ids[i])
			ids.remove_at(i)


func finish() -> void:
	while not ids.is_empty():
		RenderingServer.force_sync()                            # a job may be waiting for the renderer, and that works on this thread
		OS.delay_msec(1)
		collect()
