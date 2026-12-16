extends Node
## Two-process test of the restoration bench (stage U24). Host: `-- --host --role=host --no-save`,
## client: `-- --join=127.0.0.1 --role=client --no-save`. The host buys the bench and lays a trophy on
## the turntable; the mate brushes it on his machine (the host does the work where the mate looks):
## both see the same part of it cleaned. The host takes it off: it is gone from the mate's bench too;
## laid on again, it comes back to both with the work done on it.

var role := ""
var world: FoundryLevel
var _failures := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
	world = load("res://scenes/scrap_hall.tscn").instantiate()
	add_child(world)
	_run.call_deferred()


func _run() -> void:
	await _frames(5)
	var traffic := get_tree().get_first_node_in_group(TownTraffic.GROUP) as TownTraffic
	if traffic:
		traffic.free()
	for cop in get_tree().get_nodes_in_group(PolicePatrol.GROUP):
		(cop as Node).set_physics_process(false)
	var deals := Deals.of(get_tree())
	if deals:
		deals._next = 99999.0
	if role == "host":
		await _host()
	else:
		await _client()
	_done()


func _host() -> void:
	_check(await _until(func() -> bool: return world.entities.get_children().filter(func(n: Node) -> bool: return n is Player).size() > 1, 30.0),
		"host: the mate's worker is in the hall")
	world.add_money(500)
	_check(world.upgrades.buy(RestoreBench.UPGRADE), "host: buys the bench")
	await _frames(3)
	var bench := get_tree().get_first_node_in_group(RestoreBench.GROUP) as RestoreBench
	var info := FoundryRules.find_info(&"scrap_trophy")
	var trophy := world.spawn_item(&"scrap_trophy", info.color, info.size, 0.4, bench.to_global(RestoreBench.TURN + Vector3(0, 0.3, 0)))
	await _frames(3)
	bench._take(trophy)
	_check(bench.piece == trophy, "host: a trophy on the turntable")
	_check(await _until(func() -> bool: return bench.progress() > 0.3, 40.0), "host: the mate brushes it (%.2f)" % bench.progress())
	_check(await _until(func() -> bool: return not bench.working, 20.0), "host: he stops")
	await _frames(30)
	print("[host] coverage %.3f" % bench._coverage(0))
	var me := world.local_player()
	me._do_teleport(bench.to_global(Vector3(RestoreBench.TURN.x, 0.05, 0.8)))
	await _frames(20)
	me.grab(trophy)
	await _frames(5)
	_check(bench.piece == null, "host: takes it off")
	await _frames(60)
	me.release()
	await _frames(5)
	if bench.piece == null:
		bench.toss_place(trophy)
	_check(bench.piece == trophy and bench._coverage(0) > 0.3, "host: laid on again, with its work (%.2f)" % bench._coverage(0))
	await _frames(180)


func _client() -> void:
	_check(await _until(func() -> bool: return world.local_player() != null, 40.0), "client: got its worker")
	var me := world.local_player()
	if me == null:
		return
	_check(await _until(func() -> bool:
		var b := get_tree().get_first_node_in_group(RestoreBench.GROUP) as RestoreBench
		return b != null and b.piece != null, 30.0), "client: sees the bench with the trophy on it")
	var bench := get_tree().get_first_node_in_group(RestoreBench.GROUP) as RestoreBench
	if bench == null or bench.piece == null:
		return
	me._do_teleport(bench.to_global(Vector3(RestoreBench.TURN.x, 0.05, 0.85)))
	await _frames(20)
	var trophy := bench.piece
	me._request(&"use_start")
	var t := 0.0
	while t < 14.0 and bench.progress() < 0.55:
		_look_at(me, trophy.global_position + Vector3.UP * sin(t * 1.7) * 0.11)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	me._request(&"use_end")
	_check(bench.progress() > 0.3, "client: his own bench shows the brushing (%.2f after %.1f s)" % [bench.progress(), t])
	await _frames(30)
	print("[client] coverage %.3f" % bench._coverage(0))
	_check(await _until(func() -> bool: return bench.piece == null, 20.0), "client: the host took it off")
	_check(await _until(func() -> bool: return bench.piece != null and bench._coverage(0) > 0.3, 20.0),
		"client: laid on again, with its work (%.2f)" % bench._coverage(0))


func _look_at(me: Player, point: Vector3) -> void:
	var d := (point - me.eye_position()).normalized()
	if me._camera_rig:
		me._camera_rig.yaw = atan2(d.x, d.z) - PI
		me._camera_rig.pitch = asin(clampf(d.y, -1.0, 1.0))
	me.facing = atan2(d.x, d.z)
	me.look_pitch = asin(clampf(d.y, -1.0, 1.0))


func _done() -> void:
	print("[%s] NET RESTORE %s (%d failures)" % [role, "PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures else 0)


func _until(cond: Callable, timeout_s: float) -> bool:
	for i in int(timeout_s * 60):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> void:
	print("[%s] %s %s" % [role, "ok  " if ok else "FAIL", label])
	if not ok:
		_failures += 1
