extends Node
## Stage U24, headless: the restoration bench. Bought on the board, it stands beside the workbench.
## A trophy laid on the turntable is brushed clean where the worker looks (the turntable brings every
## side round), its dents tapped out, and polished at the cloth wheel; then it is a fine trophy, worth
## far more at the stall. A coin is only cleaned. Junk is not taken. A piece taken off halfway loses
## the bench's look and gets it back, with the work done on it, when it is laid on again.

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var world: FoundryLevel = load("res://scenes/scrap_hall.tscn").instantiate()
	add_child(world)
	await _frames(10)
	var me := world.local_player()
	_check(me != null, "the hall has a worker")
	if me == null:
		_finish()
		return
	var traffic := get_tree().get_first_node_in_group(TownTraffic.GROUP) as TownTraffic
	if traffic:
		traffic.free()
	for cop in get_tree().get_nodes_in_group(PolicePatrol.GROUP):
		(cop as Node).set_physics_process(false)
	var missions := Missions.of(get_tree())
	missions._wait = [99999.0, 99999.0, 99999.0]
	var deals := Deals.of(get_tree())
	if deals:
		deals._next = 99999.0
	_check(get_tree().get_first_node_in_group(RestoreBench.GROUP) == null, "no bench before it is bought")
	world.add_money(500)
	_check(world.upgrades.buy(RestoreBench.UPGRADE), "the bench is bought")
	await _frames(5)
	var bench := get_tree().get_first_node_in_group(RestoreBench.GROUP) as RestoreBench
	_check(bench != null, "the bench stands in the hall")
	if bench == null:
		_finish()
		return
	_check(bench.global_position.distance_to(ScrapHallSet.RESTORE_POS) < 0.01, "beside the workbench")
	me._do_teleport(bench.to_global(Vector3(RestoreBench.TURN.x, 0.05, 0.85)))
	await _frames(5)
	await _trophy(world, me, bench)
	await _coin(world, me, bench)
	await _junk_and_off(world, me, bench)
	_check(YardStall.find_price(&"fine_trophy") > 4 * YardStall.find_price(&"scrap_trophy"),
		"the stall pays far more for the fine trophy (%d $ against %d $)" % [YardStall.find_price(&"fine_trophy"), YardStall.find_price(&"scrap_trophy")])
	_finish()


func _trophy(world: FoundryLevel, me: Player, bench: RestoreBench) -> void:
	var trophy := await _lay(world, me, bench, &"scrap_trophy")
	_check(bench.piece == trophy and bench.step == 0 and bench.current_step() == &"clean", "the trophy lies on the turntable, to be cleaned")
	_check(trophy != null and trophy.global_position.distance_to(bench.to_global(RestoreBench.TURN)) < 0.25, "on the plate")
	_check(bench.dents.size() == 3, "it has three dents")
	_check(bench.hint(me).contains("bürsten"), "the hint says to brush")
	var mi := trophy.find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D
	_check(not StationKit.visual() or mi.material_override is ShaderMaterial, "it wears the bench's look (grime that comes off)")
	var yaw0 := trophy.global_rotation.y
	me._request(&"use_start")
	var t := 0.0
	var seen_turn := false
	var half := false
	while bench.current_step() == &"clean" and t < 70.0:
		_look_at(me, trophy.global_position + Vector3.UP * sin(t * 1.7) * 0.11)
		await get_tree().physics_frame
		t += 1.0 / 60.0
		seen_turn = seen_turn or absf(angle_difference(trophy.global_rotation.y, yaw0)) > 0.5
		if not half and bench.progress() > 0.5:
			half = true
			print("    half clean after %.1f s" % t)
	_check(seen_turn, "the turntable turns it while it is worked")
	_check(bench.current_step() == &"dents", "cleaned (%.1f s), the dents are next" % t)
	_check(bench._coverage(0) >= RestoreBench.DONE_AT, "the mask is clean (%.2f)" % bench._coverage(0))
	t = 0.0
	while bench.current_step() == &"dents" and t < 30.0:
		if not bench.dents.is_empty():
			_look_at(me, bench._dent_point(bench.dents[0]))
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_check(bench.current_step() == &"polish", "the dents are tapped out (%.1f s), polishing is next" % t)
	await _frames(2)
	_check(trophy.global_position.distance_to(bench.to_global(RestoreBench.WHEEL)) < 0.3, "the trophy is held to the cloth wheel")
	_check(bench.hint(me).contains("Polierscheibe"), "the hint names the wheel")
	var rep := Reputation.of(get_tree())
	var points: float = rep.points[0] if rep else 0.0
	t = 0.0
	while bench.piece != null and t < 70.0:
		if is_instance_valid(trophy):
			_look_at(me, trophy.global_position + Vector3.UP * sin(t * 1.7) * 0.11)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	me._request(&"use_end")
	_check(bench.piece == null, "polished (%.1f s): the work is done" % t)
	await _frames(3)
	var fine := _near(world, bench, &"fine_trophy")
	_check(fine != null, "a fine trophy lies on the turntable")
	_check(_near(world, bench, &"scrap_trophy") == null, "the old one is gone")
	if fine:
		var fmi := fine.find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D
		_check(fmi.material_override is StandardMaterial3D and (fmi.material_override as StandardMaterial3D).roughness < 0.2, "it shines")
	_check(rep == null or rep.points[0] > points, "the quarter's craft standing rose")
	_check(Missions.of(get_tree()) != null, "missions still run")
	if fine:
		fine.queue_free()
	await _frames(3)


func _coin(world: FoundryLevel, me: Player, bench: RestoreBench) -> void:
	var coin := await _lay(world, me, bench, &"scrap_coin")
	_check(bench.piece == coin and (FoundryRules.RESTORE[&"scrap_coin"].steps as Array).size() == 1, "a coin is only cleaned")
	me._request(&"use_start")
	var t := 0.0
	var spots := []
	for k in 8:
		spots.append(Vector3(sin(k * TAU / 8.0), 0, cos(k * TAU / 8.0)) * 0.024)
	spots.append(Vector3.ZERO)
	while bench.piece != null and t < 40.0:
		if is_instance_valid(coin):
			_look_at(me, coin.to_global(spots[int(t * 2.0) % spots.size()]))
		await get_tree().physics_frame
		t += 1.0 / 60.0
	me._request(&"use_end")
	await _frames(3)
	var fine := _near(world, bench, &"fine_coin")
	_check(fine != null, "the coin is cleaned (%.1f s): a fine coin" % t)
	if fine:
		var fmi := fine.find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D
		_check((fmi.material_override as StandardMaterial3D).roughness > 0.25, "with a satin sheen, not polished")
		fine.queue_free()
	await _frames(3)


func _junk_and_off(world: FoundryLevel, me: Player, bench: RestoreBench) -> void:
	var gear := world.spawn_item(&"junk_gear", Color.GRAY, Vector3(0.18, 0.06, 0.18), 0.4, me.global_position + Vector3(0, 1.0, 0.3))
	_check(not bench.toss_accepts(gear), "junk is not taken")
	gear.queue_free()
	var candle := await _lay(world, me, bench, &"scrap_candle")
	me._request(&"use_start")
	for i in 120:
		_look_at(me, candle.global_position)
		await get_tree().physics_frame
	me._request(&"use_end")
	_check(bench.progress() > 0.05 and bench.progress() < 0.9, "half cleaned (%.2f)" % bench.progress())
	await _frames(3)
	me.grab(candle)
	await _frames(3)
	_check(bench.piece == null, "taken off: the bench lets it go")
	var mi := candle.find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D
	_check(not (mi.material_override is ShaderMaterial), "and it looks as it did")
	me.release()
	await _frames(3)
	_check(bench.piece == candle, "laid back on the turntable")
	_check(bench._coverage(0) > 0.05, "it keeps the work done on it (%.2f)" % bench._coverage(0))


## Spawns a `kind` find in the worker's hands and lays it on the turntable with [F].
func _lay(world: FoundryLevel, me: Player, bench: RestoreBench, kind: StringName) -> Item:
	var info := FoundryRules.find_info(kind)
	var item := world.spawn_item(kind, info.color, info.size, 0.4, me.global_position + Vector3(0, 1.1, 0.0))
	await _frames(2)
	me.grab(item)
	await _frames(3)
	_look_at(me, bench.to_global(RestoreBench.TURN))
	await _frames(2)
	me._request(&"use_start")
	me._request(&"use_end")
	await _frames(4)
	return item


## Turns the worker's view to `point` (first person: the camera rig steers the body).
func _look_at(me: Player, point: Vector3) -> void:
	var d := (point - me.eye_position()).normalized()
	var yaw := atan2(d.x, d.z)
	var pitch := asin(clampf(d.y, -1.0, 1.0))
	if me._camera_rig:
		me._camera_rig.yaw = yaw - PI
		me._camera_rig.pitch = pitch
	me.facing = yaw
	me.look_pitch = pitch


func _near(world: FoundryLevel, bench: RestoreBench, kind: StringName) -> Item:
	for node in world.entities.get_children():
		var item := node as Item
		if item and item.kind == kind and not item.is_queued_for_deletion() and item.global_position.distance_to(bench.to_global(RestoreBench.TURN)) < 0.6:
			return item
	return null


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)


func _finish() -> void:
	print("RESTORE TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)
