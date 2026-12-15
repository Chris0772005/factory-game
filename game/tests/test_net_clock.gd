extends Node
## Two-process test of the clock (stage U17). Host: `-- --host --role=host --no-save`, client:
## `-- --join=127.0.0.1 --role=client --no-save`. The host has set the clock to an evening of the
## second day before the mate arrives: he finds it night at once (the time, the pawnbroker's night
## price, the second officer in the street). Then the host sets the morning of the third day: on
## the client the shops are open again and the night patrol walks back into the station.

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
	var tree := get_tree()
	var clock := TownClock.of(tree)
	var night_cop := world.get_node_or_null(^"NightPatrol") as PolicePatrol
	var fence: FenceCounter = null
	for node in tree.get_nodes_in_group(TownCounter.GROUP):
		if node is FenceCounter:
			fence = node
	if clock == null or night_cop == null or fence == null:
		_check(false, "the quarter has a clock, a night patrol and a pawn shop")
		_done()
		return
	# Nothing drives through this test.
	var traffic := tree.get_first_node_in_group(TownTraffic.GROUP) as TownTraffic
	if traffic:
		traffic.free()
	if role == "host":
		clock.set_time(2, 21.5)
		_check(await _until(func() -> bool: return world.entities.get_children().filter(func(n: Node) -> bool: return n is Player).size() > 1, 30.0),
			"host: client's worker in the hall")
		_check(clock.day == 2 and TownClock.is_night(tree) and night_cop.on_duty(), "host: it is night, the second officer is out (%s)" % clock.label())
		await _frames(480)
		clock.set_time(3, 7.5)
		_check(await _until(func() -> bool: return not night_cop.on_duty(), 90.0), "host: in the morning the night patrol goes back in")
		await _frames(300)
	else:
		_check(await _until(func() -> bool: return world.local_player() != null, 40.0), "client: got its worker")
		var me := world.local_player()
		_check(await _until(func() -> bool: return clock.day == 2 and clock.hour > 21.4, 10.0) and clock.hour < 23.5 and TownClock.is_night(tree),
			"client: arrives into the host's evening (%s)" % clock.label())
		_check(fence.price(&"hot_pistol") == roundi(FoundryRules.black_price(&"hot_pistol") * FenceCounter.NIGHT_BONUS) and fence.hint(me).contains("Nachtpreis:"),
			"client: the pawnbroker shows the night price (%s)" % fence.hint(me))
		_check(await _until(func() -> bool: return night_cop.on_duty() and night_cop.is_in_group(PolicePatrol.GROUP), 10.0) and not TownClock.is_open(tree, &"shops"),
			"client: the second officer is in the street, the shops are shut")
		_check(await _until(func() -> bool: return clock.day == 3 and clock.hour >= 7.5, 40.0) and clock.hour < 9.5 and not TownClock.is_night(tree)
			and TownClock.is_open(tree, &"shops"), "client: the host's morning of the third day, the shops are open (%s)" % clock.label())
		_check(await _until(func() -> bool: return not night_cop.on_duty(), 90.0) and not night_cop.is_in_group(PolicePatrol.GROUP),
			"client: the night patrol is gone")
	_done()


func _done() -> void:
	print("[%s] NET CLOCK %s (%d failures)" % [role, "PASSED" if _failures == 0 else "FAILED", _failures])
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
