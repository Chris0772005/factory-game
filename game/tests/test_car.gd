extends Node
## Stage U23, headless: the crew's own car. It stands for sale at the kerb; without the money it
## stays there, with it [F] buys it. [F] at the left door puts the worker at the wheel; the gas
## drives it forwards, A/D steer, the brake stops it, from standstill it goes backwards. [F] again
## and the worker stands beside the door, the car rolls out and stands. What goes into the boot is
## gone from the street (no officer sees it) and comes out again with [F] at the back. Where it
## stands and what lies in the boot survive the save file. Driven up to the eastern boom it goes on
## a trip into town and comes back with the boot sold (stage U25).

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var world: FoundryLevel = load("res://scenes/scrap_hall.tscn").instantiate()
	add_child(world)
	await _frames(10)
	var me := world.local_player()
	var car := OwnCar.of(get_tree())
	_check(me != null and car != null, "the hall has the car for sale")
	if me == null or car == null:
		_finish()
		return
	var traffic := get_tree().get_first_node_in_group(TownTraffic.GROUP) as TownTraffic
	if traffic:
		traffic.free()
	for cop in get_tree().get_nodes_in_group(PolicePatrol.GROUP):
		(cop as Node).set_physics_process(false)
	var walkers := get_tree().get_first_node_in_group(TownWalkers.ROOT_GROUP) as Node
	if walkers:
		walkers.set_physics_process(false)
	var missions := Missions.of(get_tree())
	missions._wait = [99999.0, 99999.0, 99999.0]
	var deals := Deals.of(get_tree())
	if deals:
		deals._next = 99999.0
	await _buy(world, me, car)
	await _drive(world, me, car)
	await _boot(world, me, car)
	_save(car)
	await _trip(world, me, car)
	_orders(world)
	_finish()


func _buy(world: FoundryLevel, me: Player, car: OwnCar) -> void:
	_check(car.global_position.distance_to(OwnCar.SALE_AT) < 0.2 and not car.owned(), "it stands for sale at the kerb of the main street")
	me._do_teleport(car.door_point(0) + Vector3(0, 0.1, 0))
	await _frames(3)
	world.money = 100
	_check(car.hint(me).contains("fehlen"), "the hint says how much is missing (%s)" % car.hint(me))
	car.interact(me)
	_check(not car.owned() and world.money == 100, "without the money it is not sold")
	world.money = 1000
	_check(car.hint(me).contains("kaufen"), "with the money [F] buys it")
	car.interact(me)
	_check(car.owned() and world.money == 100, "bought for 900 $")
	_check(car.hint(me).contains("Einsteigen (Fahrer)"), "at the left door one gets in at the wheel")


func _drive(world: FoundryLevel, me: Player, car: OwnCar) -> void:
	me._perform(&"use_start")
	me._perform(&"use_end")
	await _frames(2)
	_check(me.vehicle == car and me.seat == 0 and car.seats[0] == 1, "[F] puts the worker at the wheel")
	_check(not car.freeze, "the car is driven here (not frozen)")
	_check(me.global_position.distance_to(car.global_transform * OwnCar.SEATS[0]) < 1.0, "the worker sits in the driver's seat")
	await _frames(60)
	var rest_y := car.global_position.y
	# Out on the open lane of the main street for the drive (nothing parked ahead).
	car.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(-24.0, rest_y, ScrapHallSet.TRAFFIC_LANE_Z))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await _frames(20)
	_check(absf(rest_y) < 0.12, "it stands on its wheels at the height of the street (%.3f m)" % rest_y)
	var start := car.global_position
	var nose := car.global_transform.basis.z
	Input.action_press(&"move_forward")
	await _frames(130)
	var speed := car.linear_velocity.dot(car.global_transform.basis.z)
	var gone := (car.global_position - start).dot(nose)
	_check(speed > 6.0 and gone > 6.0, "the gas drives it forwards (%.1f m/s after 2 s, %.1f m)" % [speed, gone])
	_check(me.global_position.distance_to(car.global_transform * OwnCar.SEATS[0]) < 1.0, "the worker rides along in the seat")
	var heading := atan2(car.global_transform.basis.z.x, car.global_transform.basis.z.z)
	Input.action_press(&"move_left")
	await _frames(30)
	Input.action_release(&"move_left")
	var turned := angle_difference(heading, atan2(car.global_transform.basis.z.x, car.global_transform.basis.z.z))
	_check(turned > 0.15, "A steers it round to the left (%.0f°)" % rad_to_deg(turned))
	_check(car.global_transform.basis.y.dot(Vector3.UP) > 0.9, "and it stays on its wheels")
	Input.action_release(&"move_forward")
	Input.action_press(&"move_back")
	var t := 0
	while car.linear_velocity.dot(car.global_transform.basis.z) > 0.3 and t < 300:
		await _frames(1)
		t += 1
	_check(t < 200, "S brakes it to a stop (%.1f s)" % (t / 60.0))
	await _frames(120)
	var back := car.linear_velocity.dot(car.global_transform.basis.z)
	_check(back < -1.0 and back > -OwnCar.REVERSE_TOP - 0.5, "held at a stop, S backs it up slowly (%.1f m/s)" % back)
	Input.action_release(&"move_back")
	await _frames(90)
	me._perform(&"use_start")
	me._perform(&"use_end")
	await _frames(2)
	_check(me.vehicle == null and me.seat == -1 and car.seats[0] == 0, "[F] again gets the worker out")
	_check(me.global_position.distance_to(car.door_point(0)) < 1.2, "beside the driver's door")
	var waited := 0
	while not car.freeze and waited < 300:
		await _frames(1)
		waited += 1
	_check(car.freeze and car.sim_peer == 0, "with nobody at the wheel it rolls out and stands (%.1f s)" % (waited / 60.0))
	_check(absf(car.global_rotation.z) < 0.2 and absf(car.global_rotation.x) < 0.2, "on its wheels")


func _boot(world: FoundryLevel, me: Player, car: OwnCar) -> void:
	var info := FoundryRules.find_info(&"hot_copper")
	var item := world.spawn_item(&"hot_copper", info.color, info.size, 0.4, car.boot_point() + Vector3(0, 1.0, 0))
	await _frames(2)
	me._do_teleport(car.boot_point() + Vector3(0, 0.1, 0))
	await _frames(2)
	_check(car.toss_accepts(item), "the boot takes stolen copper")
	_check(car.toss_place(item), "in it goes")
	await _frames(2)
	_check(car.boot.size() == 1 and _items(world, &"hot_copper") == 0, "it is gone from the street: no officer can see it")
	_check(car.hint(me).contains("herausnehmen"), "at the back [F] takes it out (%s)" % car.hint(me))
	car.interact(me)
	await _frames(2)
	_check(car.boot.is_empty() and me.holding and _items(world, &"hot_copper") == 1, "out it comes, into the worker's hands")
	me.release()
	await _frames(2)
	for i in OwnCar.BOOT_SPACE:
		var more := world.spawn_item(&"junk_gear", Color.GRAY, Vector3.ONE * 0.2, 0.4, car.boot_point() + Vector3(0, 1.5 + i * 0.3, 0))
		await _frames(1)
		car.toss_place(more)
	var extra := world.spawn_item(&"junk_gear", Color.GRAY, Vector3.ONE * 0.2, 0.4, car.boot_point() + Vector3(0, 3.5, 0))
	await _frames(1)
	_check(car.boot.size() == OwnCar.BOOT_SPACE and not car.toss_accepts(extra), "six things fit, then it is full")
	me._do_teleport(car.door_point(0) + Vector3(0, 0.1, 0))
	await _frames(2)
	var hot := world.spawn_item(&"hot_copper", info.color, info.size, 0.4, me.global_position + Vector3(0, 1.0, 0))
	await _frames(1)
	me.grab(hot)
	await _frames(2)
	_check(car.hint(me).contains("Hände frei"), "with something in the hands one does not get in")
	car.interact(me)
	_check(me.vehicle == null, "and nobody gets in")
	me.release()


func _save(car: OwnCar) -> void:
	var data := OwnCar.save_of(get_tree())
	var json: Dictionary = JSON.parse_string(JSON.stringify(data))
	var at := car.global_position
	car.global_position += Vector3(5, 0, 0)
	car.boot.clear()
	OwnCar.load_save(get_tree(), json)
	_check(car.global_position.distance_to(at) < 0.1 and car.boot.size() == OwnCar.BOOT_SPACE, "where it stands and the boot survive the save file")
	OwnCar.load_save(get_tree(), {})
	_check(car.global_position.distance_to(OwnCar.SALE_AT) < 0.2 and car.boot.is_empty(), "a new game puts it back for sale, the boot empty")


## Stage U25: a trip into town. Driven up to the eastern boom, the car rolls through and is gone; in
## town the boot is sold (restored finds at the antiques market, scrap at the wholesaler); it comes
## back through the gate with the driver at the wheel and the money paid.
func _trip(world: FoundryLevel, me: Player, car: OwnCar) -> void:
	var sale := CarTrip.sell([&"hot_plates", &"scrap_pipe"], 0.9)
	_check(not sale.seized and int(sale.total) == roundi(FoundryRules.black_price(&"hot_plates") * CarTrip.FENCE) + roundi(FoundryRules.raw_price(&"scrap_pipe") * CarTrip.WHOLESALE),
		"in town: the fence at the harbour and the wholesaler pay (%d $)" % sale.total)
	var caught := CarTrip.sell([&"hot_plates", &"scrap_pipe"], 0.05)
	_check(caught.seized and int(caught.total) == roundi(FoundryRules.raw_price(&"scrap_pipe") * CarTrip.WHOLESALE) - CarTrip.FINE,
		"a police check on the bridge: the hot goods are gone, a fine (%d $)" % caught.total)
	_check(roundi(FoundryRules.raw_price(&"fine_trophy") * CarTrip.ANTIQUE) > YardStall.find_price(&"fine_trophy"),
		"the antiques market pays more for a restored trophy than the stall")
	car.boot.assign([&"fine_trophy", &"scrap_pipe", &"junk_gear"])
	var expect: int = CarTrip.sell(car.boot, 0.9).total
	car.global_transform = Transform3D(Basis(), CarTrip.GATE + Vector3(0, 0.3, -9.0))
	car._goal = car.global_transform
	await _frames(20)
	me._do_teleport(car.door_point(0) + Vector3(0, 0.1, 0))
	await _frames(3)
	car.interact(me)
	await _frames(3)
	_check(me.vehicle == car and me.seat == 0, "at the wheel on the side street")
	var money := world.money
	Input.action_press(&"move_forward")
	var ok := await _until(func() -> bool: return car.trip >= 0.0, 12.0)
	Input.action_release(&"move_forward")
	_check(ok, "driven up to the boom: off into town")
	await _frames(int((CarTrip.ROLL + 1.0) * 60.0))
	_check(not me.visible and me.vehicle == car, "the car is gone through the gate, the driver in it")
	car.leave(me)
	await _frames(2)
	_check(me.vehicle == car, "nobody gets out in town")
	_check(await _until(func() -> bool: return car.trip < 0.0, CarTrip.TIME + 5.0), "it comes back")
	await _frames(5)
	_check(world.money - money == expect, "the boot is sold: +%d $ (expected %d $)" % [world.money - money, expect])
	_check(car.boot.is_empty(), "the boot is empty")
	_check(car.global_position.distance_to(CarTrip.BACK) < 1.0 and car.global_basis.z.dot(Vector3.FORWARD) > 0.9, "back inside the gate, facing into the quarter")
	_check(me.vehicle == car and me.seat == 0 and me.visible and not car.freeze, "the driver drives on")
	await _frames(30)
	_check(car.trip < 0.0, "and it does not set off again at once")


## Customers in town (stage U26): orders on the phone that the car trip delivers.
func _orders(world: FoundryLevel) -> void:
	var deals := Deals.of(get_tree())
	_check(deals.writers().has(&"ohlsen"), "with a car, the shipyard in town writes")
	var deliver := deals.deliver_town.bind(CarTrip.BACK)
	var o := deals.write(&"ohlsen")
	o.kind = &"scrap_pipe"
	o.count = 4
	o.pay = deals.pay_for(&"ohlsen", &"scrap_pipe", 4, false)
	deals._answer(int(o.id), true)
	_check(int(o.pay) > roundi(FoundryRules.raw_price(&"scrap_pipe") * CarTrip.WHOLESALE) * 4, "the shipyard pays more than the wholesaler (%d $)" % int(o.pay))
	var money := world.money
	var part := CarTrip.sell([&"scrap_pipe", &"scrap_pipe", &"fine_trophy"], 0.9, deliver)
	_check(int(o.done) == 2 and int(o.state) == Deals.State.ACTIVE and int(part.paid) == 0 and world.money == money,
		"two pipes of four: the order waits for the rest")
	_check(int(part.counts.wholesale) == 0 and int(part.counts.antique) == 1, "nothing ordered goes to the wholesaler, the trophy to the antiques market")
	var full := CarTrip.sell([&"scrap_pipe", &"scrap_pipe", &"scrap_pipe"], 0.9, deliver)
	_check(int(o.state) == Deals.State.DONE and int(full.paid) == int(o.pay) and world.money - money == int(o.pay),
		"the rest on the next trip: done and paid (+%d $)" % (world.money - money))
	_check(int(full.counts.wholesale) == 1, "the extra pipe goes to the wholesaler")
	var h := deals.write(&"hollaender")
	var b := deals.write(&"brandt")
	_check(not h.is_empty() and not b.is_empty(), "several customers in town at once")
	h.kind = &"hot_copper"
	h.count = 2
	h.pay = deals.pay_for(&"hollaender", &"hot_copper", 2, false)
	_check(int(h.pay) > roundi(FoundryRules.black_price(&"hot_copper") * CarTrip.FENCE) * 2, "the buyer at the harbour pays more than the fence (%d $)" % int(h.pay))
	deals._answer(int(h.id), true)
	var caught := CarTrip.sell([&"hot_copper", &"hot_copper"], 0.05, deliver)
	_check(caught.seized and int(h.done) == 0 and int(h.state) == Deals.State.ACTIVE, "a check at the bridge: the buyer at the harbour gets nothing")
	var got := CarTrip.sell([&"hot_copper", &"hot_copper"], 0.9, deliver)
	_check(int(h.state) == Deals.State.DONE and int(got.counts.fence) == 0, "without a check the order is delivered")
	_check(deals.spot_node(&"town") == null, "no meeting place stands in the quarter for the town")
	# The whole way at the car's return: the order paid once, the markets the rest, the sum on the screen.
	b.kind = &"fine_kettle"
	b.count = 1
	b.pay = deals.pay_for(&"brandt", &"fine_kettle", 1, false)
	deals._answer(int(b.id), true)
	var car := OwnCar.of(get_tree())
	car.boot.assign([&"fine_kettle", &"junk_gear"])
	money = world.money
	var market := roundi(FoundryRules.raw_price(&"junk_gear") * CarTrip.WHOLESALE)
	car._trip_from = car.global_transform
	car._trip_home()
	_check(int(b.state) == Deals.State.DONE and world.money - money == int(b.pay) + market,
		"back from town: the antiquarian's order and the wholesaler, paid once (+%d $, expected %d $)" % [world.money - money, int(b.pay) + market])
	_check(car.boot.is_empty(), "and the boot is empty")


func _until(cond: Callable, timeout_s: float) -> bool:
	for i in int(timeout_s * 60):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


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
	print("CAR TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)
