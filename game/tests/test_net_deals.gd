extends Node
## Two-process test of the phone (stage U20). Host: `-- --host --role=host --no-save`, client:
## `-- --join=127.0.0.1 --role=client --no-save`. The host's crew already has standing and a message
## from Rocco waiting when the mate arrives: he finds both on his phone. He accepts the deal on his
## phone; the host sees it running and Rocco waiting in the passage on both sides. The host hands the
## goods over: on the client the deal is done, the money and the standing went up.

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
	await _frames(5)
	var rep := Reputation.of(tree)
	var deals := Deals.of(tree)
	var clock := TownClock.of(tree)
	if rep == null or deals == null or clock == null:
		_check(false, "the hall has standing, the phone and a clock")
		_done()
		return
	var traffic := tree.get_first_node_in_group(TownTraffic.GROUP) as TownTraffic
	if traffic:
		traffic.free()
	for cop in tree.get_nodes_in_group(PolicePatrol.GROUP):
		(cop as Node).set_physics_process(false)
	deals._next = 99999.0
	if role == "host":
		clock.set_time(1, 10.0)
		rep.add(Reputation.STREET, 50.0)
		rep.add(Reputation.TRADE, 70.0)
		var o := deals.write(&"rocco")
		o.night = false
		o.kind = &"hot_plates"
		o.count = 1
		o.spot = &"passage"
		deals._publish()
		_check(await _until(func() -> bool: return world.entities.get_children().filter(func(n: Node) -> bool: return n is Player).size() > 1, 30.0),
			"host: client's worker in the hall")
		_check(await _until(func() -> bool: return int(o.state) == Deals.State.ACTIVE, 30.0), "host: the mate accepted Rocco's deal on his phone")
		var spot := deals.spot_node(&"passage")
		await _frames(10)
		var info := FoundryRules.find_info(&"hot_plates")
		var plate := world.spawn_item(&"hot_plates", info.color, info.size, 0.3, spot.global_position + Vector3(0, 1.0, -0.6))
		await _frames(3)
		var money := world.money
		_check(spot.toss_place(plate), "host: hands the plates over")
		_check(int(o.state) == Deals.State.DONE and world.money > money, "host: done and paid")
		await _frames(300)
	else:
		_check(await _until(func() -> bool: return world.local_player() != null, 40.0), "client: got its worker")
		_check(await _until(func() -> bool: return rep.rank(Reputation.STREET) == 1 and rep.rank(Reputation.TRADE) == 1, 10.0),
			"client: knows the crew's standing (%.0f / %.0f)" % [rep.points[0], rep.points[1]])
		_check(await _until(func() -> bool: return deals.offers.size() == 1 and int(deals.offers[0].state) == Deals.State.OFFER, 10.0),
			"client: Rocco's message is on his phone")
		if deals.offers.is_empty():
			_done()
			return
		var id := int(deals.offers[0].id)
		deals.answer(id, true)
		_check(await _until(func() -> bool: return int(deals.find(id).get("state", -1)) == Deals.State.ACTIVE, 10.0), "client: the deal runs")
		var walkers := tree.get_first_node_in_group(TownWalkers.ROOT_GROUP) as TownWalkers
		_check(await _until(func() -> bool: return walkers.away.has("Casual"), 5.0), "client: Rocco waits in the passage")
		var money := world.money
		var street := rep.points[1]
		_check(await _until(func() -> bool: return int(deals.find(id).get("state", -1)) == Deals.State.DONE, 30.0), "client: the deal is done")
		_check(await _until(func() -> bool: return world.money > money and rep.points[1] > street, 10.0), "client: money and standing went up")
		_check(await _until(func() -> bool: return not walkers.away.has("Casual"), 5.0), "client: Rocco goes back to his round")
	_done()


func _done() -> void:
	print("[%s] NET DEALS %s (%d failures)" % [role, "PASSED" if _failures == 0 else "FAILED", _failures])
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
