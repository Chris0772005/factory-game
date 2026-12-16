extends Node
## Stage U21, headless: metal theft in the quarter. The tools are sold on the hardware store's
## counter; without them nothing can be stolen. The chain on the cable yard's gate is cut with the bolt
## cutter, then each drum gives three lengths of copper cable; a car's catalytic converter is sawn out
## with the hacksaw. The work makes noise: people near stop and stare, one who sees the thief calls the
## police (heat, and the officer comes to look), by night they see less far; an officer who sees the
## work gives chase at once and fines a thief caught at it; some cars have an alarm. Missions and
## standing count; the next morning everything is back; the state survives the save file.

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var world: FoundryLevel = load("res://scenes/scrap_hall.tscn").instantiate()
	add_child(world)
	await _frames(10)
	var me := world.local_player()
	var theft := MetalTheft.of(get_tree())
	var clock := TownClock.of(get_tree())
	var law := TownLaw.of(get_tree())
	_check(me != null and theft != null and clock != null and law != null, "the hall has metal theft, a clock and the law")
	if me == null or theft == null or clock == null or law == null:
		_finish()
		return
	var traffic := get_tree().get_first_node_in_group(TownTraffic.GROUP) as TownTraffic
	if traffic:
		traffic.free()
	for cop in get_tree().get_nodes_in_group(PolicePatrol.GROUP):
		(cop as Node).set_physics_process(false)
	var missions := Missions.of(get_tree())
	missions._wait = [99999.0, 99999.0, 99999.0]
	clock.speed = 0.0
	clock.set_time(1, 12.0)
	var deals := Deals.of(get_tree())
	if deals:
		deals._next = 99999.0
	await _targets(world, theft)
	await _yard(world, me, theft)
	await _witnesses(world, me, theft, law, clock)
	await _cars(world, me, theft, law)
	await _caught(world, me, theft, law)
	await _morning(world, me, theft, clock)
	await _save(theft)
	_finish()


func _targets(world: FoundryLevel, theft: MetalTheft) -> void:
	var gate := theft.find("yard_gate")
	var drums := theft.targets.filter(func(t: TheftTarget) -> bool: return t.kind == TheftTarget.Kind.CABLE)
	var cars := theft.targets.filter(func(t: TheftTarget) -> bool: return t.kind == TheftTarget.Kind.CATALYST)
	var set := world.get_node(^"ScrapHallSet") as Node3D
	var parked: Array = set.get_meta(&"parked", [])
	_check(gate != null and drums.size() == 2 and drums.all(func(t: TheftTarget) -> bool: return t.behind == gate and t.left == 3),
		"the cable yard has a chained gate and two full drums behind it")
	_check(cars.size() == parked.size() and parked.size() >= 8, "every parked car has a catalyst to saw out (%d of %d)" % [cars.size(), parked.size()])
	_check(cars.filter(func(t: TheftTarget) -> bool: return t.alarm).size() == MetalTheft.ALARMED.size(), "some of the cars have an alarm")
	var offers := get_tree().get_nodes_in_group(ToolOffer.GROUP).filter(func(o: ToolOffer) -> bool: return o.upgrade in [&"bolt_cutter", &"hacksaw"])
	_check(offers.size() == 2, "bolt cutter and hacksaw lie on the hardware store's counter")
	for id: StringName in [&"bolt_cutter", &"hacksaw"]:
		var u: Dictionary = world.upgrades.info(id)
		_check(not u.is_empty() and Upgrades.in_store(u, world) and world.upgrades.offered(u), "%s is sold in the store from the start" % id)
	await _frames(1)


func _yard(world: FoundryLevel, me: Player, theft: MetalTheft) -> void:
	var gate := theft.find("yard_gate")
	var drum := theft.find("yard_drum_1")
	me._do_teleport(gate.interact_point() + Vector3(0, -1.05, -0.7))
	await _frames(2)
	_check(gate.in_reach(me), "the chain is in reach from the pavement")
	_work(gate, me, 1.0)
	_check(gate.left == 1 and gate.progress == 0.0, "without the bolt cutter the chain holds")
	_check(gate.hint(me).contains("Hardware Store"), "the hint says where the tool is sold (%s)" % gate.hint(me))
	world.add_money(1000)
	world.upgrades.buy(&"bolt_cutter")
	world.upgrades.buy(&"hacksaw")
	_check(world.has_upgrade(&"bolt_cutter") and world.has_upgrade(&"hacksaw"), "the crew buys both tools")
	_work(drum, me, 1.0)
	_check(drum.left == 3 and drum.progress == 0.0, "the drums cannot be reached through the closed gate")
	_work(gate, me, 1.2)
	_check(gate.progress > 0.3 and gate.left == 1, "the chain gives way bit by bit (%.2f)" % gate.progress)
	_check(MetalTheft.acting(me), "somebody cutting the chain is at work at a theft")
	_work(gate, me, 2.0)
	_check(gate.left == 0, "after a few seconds the chain is cut and the gate is open")
	var yard := world.get_node(^"CableYard") as CableYard
	var shape := yard._gate_body.get_child(0) as CollisionShape3D
	_check(shape.disabled, "the open gate no longer stands in the way")
	me._do_teleport(Vector3(-28.0, 0, 38.4) + Vector3(1.75, 0.1, 0.55))
	await _frames(2)
	_check(drum.in_reach(me), "the drum is in reach from inside the yard")
	var before := _items(world, &"hot_copper")
	var points: float = Reputation.of(get_tree()).points[Reputation.STREET]
	_work(drum, me, 6.2)
	await _frames(2)
	_check(drum.left == 2 and _items(world, &"hot_copper") == before + 1, "a length of copper cable comes off the drum (%d left)" % drum.left)
	_check(Missions.of(get_tree()).progress[2] >= 0 and Reputation.of(get_tree()).points[Reputation.STREET] > points, "stealing cable earns standing on the street")
	var copper := FenceCounter.street_price(get_tree(), FoundryRules.black_price(&"hot_copper"))
	_check(copper >= FoundryRules.black_price(&"hot_copper"), "the pawn shop pays for stolen copper (%d $)" % copper)
	_work(drum, me, 6.2)
	_work(drum, me, 6.2)
	_check(drum.left == 0 and drum.hint(me).contains("morgen"), "a drum gives three lengths, then it is empty till tomorrow")
	_work(drum, me, 6.2)
	_check(drum.left == 0 and _items(world, &"hot_copper") == before + 3, "an empty drum gives nothing more")


func _witnesses(world: FoundryLevel, me: Player, theft: MetalTheft, law: TownLaw, clock: TownClock) -> void:
	var walkers := get_tree().get_first_node_in_group(TownWalkers.ROOT_GROUP) as TownWalkers
	var people := walkers.people()
	_check(people.size() > 0, "people are out on the pavement at noon (%d)" % people.size())
	if people.is_empty():
		return
	var target := theft.find("car_0")
	# Next to somebody on the pavement, in plain view.
	var person: Array = people[0]
	var at: Vector3 = person[1]
	me._do_teleport(at + Vector3(4.0, 0.1, 0.0))
	await _frames(2)
	var heat := law.heat
	theft._calls.clear()
	# The track worker on the back street saw the gate cut open earlier; that call is not this one.
	theft._pending.clear()
	theft.noise(me.global_position, 16.0, me, target)
	_check(walkers.staring(int(person[0])), "the noise stops a passer-by, who stares")
	_check(theft._pending.size() == 1, "one who sees the thief takes out the phone")
	theft.noise(me.global_position, 16.0, me, target)
	_check(theft._pending.size() == 1, "one theft is reported once, not with every stroke")
	var cop := get_tree().get_first_node_in_group(PolicePatrol.GROUP) as PolicePatrol
	await get_tree().create_timer(MetalTheft.CALL_DELAY + 0.3).timeout
	_check(law.heat > heat and theft._pending.is_empty(), "the call raises the heat (%.2f → %.2f)" % [heat, law.heat])
	var called := get_tree().get_nodes_in_group(PolicePatrol.GROUP).filter(func(c: PolicePatrol) -> bool: return c.state == PolicePatrol.State.CALLED)
	_check(called.size() >= 1 and (called[0] as PolicePatrol)._called_at.distance_to(me.global_position) < 1.0, "an officer is sent to the place")
	for c in get_tree().get_nodes_in_group(PolicePatrol.GROUP):
		(c as PolicePatrol).state = PolicePatrol.State.PATROL
	# By night people see less far: a passer-by 15 m off makes out the thief by day, not by night.
	theft._calls.clear()
	theft._pending.clear()
	people = walkers.people().filter(func(p: Array) -> bool: return int(p[0]) % 2 == 0)
	var day_call := false
	var night_call := true
	for p: Array in people:
		var index := int(p[0])
		var here: Vector3 = p[1]
		# A spot 15 m from them with nothing in between.
		var spot := Vector3.INF
		for k in 16:
			var off := Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0)) * 15.0
			me._do_teleport(here + off + Vector3(0, 0.1, 0))
			await _frames(1)
			if theft._clear(here + Vector3(0, 1.6, 0), me) and me.global_position.distance_to(here + off) < 0.3:
				spot = here + off
				break
		if spot == Vector3.INF:
			continue
		var probe := TheftTarget.new()
		probe.key = "probe_%d" % index
		theft.noise(spot, 18.0, me, probe)
		if theft._pending.is_empty():
			probe.free()
			continue
		day_call = true
		theft._pending.clear()
		theft._calls.clear()
		clock.set_time(1, 23.0)
		await _frames(1)
		theft.noise(spot, 18.0, me, probe)
		night_call = not theft._pending.is_empty()
		probe.free()
		clock.set_time(1, 12.0)
		await _frames(2)
		break
	_check(day_call and not night_call, "a passer-by 15 m away makes out the thief by day, but not at night")
	theft._pending.clear()
	# An officer within earshot comes by himself.
	if cop:
		cop.state = PolicePatrol.State.PATROL
		cop.global_position = me.global_position + Vector3(8.0, 0, 0)
		theft.noise(me.global_position, 10.0, me, target)
		_check(cop.state == PolicePatrol.State.CALLED, "an officer who hears it comes to look")
		cop.state = PolicePatrol.State.PATROL
	law.heat = 0.0


func _cars(world: FoundryLevel, me: Player, theft: MetalTheft, law: TownLaw) -> void:
	var quiet: TheftTarget = null
	var loud: TheftTarget = null
	for t in theft.targets:
		if t.kind == TheftTarget.Kind.CATALYST:
			if t.alarm and loud == null:
				loud = t
			elif not t.alarm and quiet == null:
				quiet = t
	me._do_teleport(_beside(quiet))
	await _frames(2)
	_check(quiet.in_reach(me), "the catalyst is in reach from beside the car")
	var before := _items(world, &"hot_catalyst")
	_work(quiet, me, 9.2)
	await _frames(2)
	_check(quiet.left == 0 and _items(world, &"hot_catalyst") == before + 1, "nine seconds of sawing and the catalyst is out")
	_check(theft._alarms.is_empty(), "a car without an alarm stays quiet")
	_check(FenceCounter.street_price(get_tree(), FoundryRules.black_price(&"hot_catalyst")) >= 150, "a catalyst fetches good money at the pawn shop")
	me._do_teleport(_beside(loud))
	await _frames(2)
	var heat := law.heat
	_work(loud, me, 2.0)
	_check(theft._alarms.size() == 1 and law.heat > heat, "the saw wakes the alarm of an alarmed car (heat %.2f → %.2f)" % [heat, law.heat])
	theft._alarms.clear()
	loud.progress = 0.0


func _caught(world: FoundryLevel, me: Player, theft: MetalTheft, law: TownLaw) -> void:
	var cop := get_tree().get_first_node_in_group(PolicePatrol.GROUP) as PolicePatrol
	var target: TheftTarget = null
	for t in theft.targets:
		if t.kind == TheftTarget.Kind.CATALYST and t.left > 0 and not t.alarm:
			target = t
	if cop == null or target == null:
		_check(false, "an officer and a car to be caught at")
		return
	me._do_teleport(_beside(target))
	await _frames(2)
	cop.set_physics_process(true)
	cop.state = PolicePatrol.State.PATROL
	cop._blind = 0.0
	# Five metres off, with nothing between him and the thief, looking at them.
	for k in 16:
		cop.global_position = me.global_position + Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0)) * 5.0
		cop.look_at(Vector3(me.global_position.x, cop.global_position.y, me.global_position.z), Vector3.UP, true)
		if cop.sees(me, 11.0, PolicePatrol.FOV_OPEN):
			break
	var money := world.money
	for i in 40:
		target.interact_tick(me, 1.0 / 60.0)
		await get_tree().physics_frame
		if cop.state == PolicePatrol.State.CHASE:
			break
	_check(cop.state == PolicePatrol.State.CHASE and cop._for_act, "an officer who sees the saw at work gives chase at once")
	for i in 240:
		await get_tree().physics_frame
		if cop.state != PolicePatrol.State.CHASE:
			break
	_check(world.money == money - TownLaw.ACT_FINE, "caught at it with nothing on them: a fine all the same (%d → %d)" % [money, world.money])
	cop.set_physics_process(false)
	target.progress = 0.0
	law.heat = 0.0


func _morning(world: FoundryLevel, me: Player, theft: MetalTheft, clock: TownClock) -> void:
	me._do_teleport(Vector3(0, 0.1, 15.0))
	await _frames(2)
	clock.set_time(2, 5.0)
	await _frames(3)
	_check(theft.find("yard_gate").left == 0, "before six the yard still stands open")
	clock.set_time(2, 7.0)
	await _frames(3)
	var full := theft.targets.all(func(t: TheftTarget) -> bool: return t.left == t.full)
	_check(full and theft.day == 2, "the next morning a new chain is on the gate, the drums are full and the cars whole again")


func _save(theft: MetalTheft) -> void:
	var drum := theft.find("yard_drum_2")
	drum.left = 1
	theft.find("car_2").left = 0
	var saved: Variant = JSON.parse_string(JSON.stringify(theft.to_save()))
	drum.left = 3
	theft.find("car_2").left = 1
	MetalTheft.load_save(get_tree(), saved)
	_check(drum.left == 1 and theft.find("car_2").left == 0 and theft.find("yard_drum_1").left == 3, "what was taken stays taken through the save file")
	theft._exit_tree()
	_check(not MetalTheft.carried.is_empty(), "a hall left behind hands its state on")
	MetalTheft.carried = {}
	await _frames(1)


## Holds [F] at `target` for `seconds` (as the host does every physics frame).
func _work(target: TheftTarget, me: Player, seconds: float) -> void:
	var step := 1.0 / 60.0
	var t := 0.0
	while t < seconds:
		target.interact_tick(me, step)
		t += step


## A place beside `car` (a catalyst's target) on its pavement side, in reach of the saw.
func _beside(car: TheftTarget) -> Vector3:
	var p := car.interact_point()
	var side := car.global_transform.basis.z.normalized()
	var a := p + side * 1.25
	var b := p - side * 1.25
	# The side further from the middle of the road (z of the traffic lane) is the pavement.
	var lane := ScrapHallSet.TRAFFIC_LANE_Z
	var pick := a if absf(a.z - lane) > absf(b.z - lane) else b
	return Vector3(pick.x, 0.1, pick.z)


func _items(world: FoundryLevel, kind: StringName) -> int:
	var n := 0
	for node in world.entities.get_children():
		if node is Item and (node as Item).kind == kind and not node.is_queued_for_deletion():
			n += 1
	return n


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
	print("THEFT TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)
