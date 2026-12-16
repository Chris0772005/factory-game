extends Node
## Two-process test of a trip into town (stage U25). Host: `-- --host --role=host --no-save`, client:
## `-- --join=127.0.0.1 --role=client --no-save`. The host buys the car, parks it on the side street
## below the eastern boom and puts a restored trophy into the boot. The mate gets in at the wheel and
## drives up to the boom: on both machines the car rolls through and is away, comes back inside the
## gate, and the mate drives on; the crew is paid and the boot is empty for both.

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
	# No mission or guide reward in between: the money check is exact.
	var missions := Missions.of(get_tree())
	if missions:
		missions._wait = [99999.0, 99999.0, 99999.0]
	var car := OwnCar.of(get_tree())
	if role == "host":
		await _host(car)
	else:
		await _client(car)
	_done()


const PARK := Vector3(44.5, 0.3, 28.0)


func _host(car: OwnCar) -> void:
	_check(await _until(func() -> bool: return world.entities.get_children().filter(func(n: Node) -> bool: return n is Player).size() > 1, 30.0),
		"host: the mate's worker is in the hall")
	world.add_money(1000)
	_check(world.upgrades.buy(OwnCar.UPGRADE), "host: buys the car")
	car.boot.assign([&"fine_trophy"])
	car._send_seats(car.seats, 0, Transform3D(Basis(), PARK))
	var money := world.money
	_check(await _until(func() -> bool: return car.trip >= 0.0, 40.0), "host: the mate drives it up to the boom: off into town")
	_check(await _until(func() -> bool: return car.trip < 0.0, CarTrip.TIME + 8.0), "host: it comes back")
	await _frames(10)
	_check(world.money - money == roundi(FoundryRules.raw_price(&"fine_trophy") * CarTrip.ANTIQUE), "host: the antiques market paid (+%d $)" % (world.money - money))
	_check(car.boot.is_empty() and car.global_position.distance_to(CarTrip.BACK) < 1.5, "host: boot empty, the car inside the gate")
	_check(await _until(func() -> bool: return car.global_position.distance_to(CarTrip.BACK) > 2.0, 15.0), "host: sees the mate drive on")
	await _frames(420)


func _client(car: OwnCar) -> void:
	_check(await _until(func() -> bool: return world.local_player() != null, 40.0), "client: got its worker")
	var me := world.local_player()
	if me == null:
		return
	_check(await _until(func() -> bool: return car.owned() and car.global_position.distance_to(PARK) < 0.5 and car.boot.size() == 1, 30.0),
		"client: the car stands on the side street, a trophy in the boot")
	me._do_teleport(car.door_point(0) + Vector3(0, 0.1, 0))
	await _frames(30)
	me._request(&"use_start")
	me._request(&"use_end")
	_check(await _until(func() -> bool: return me.vehicle == car and me.seat == 0 and not car.freeze, 8.0), "client: at the wheel")
	Input.action_press(&"move_forward")
	var off := await _until(func() -> bool: return car.trip >= 0.0, 20.0)
	Input.action_release(&"move_forward")
	_check(off, "client: up to the boom, off into town")
	if not off:
		print("[client] car at %s, speed %.2f, facing %s, seats %s, sim %d" % [car.global_position, car.linear_velocity.length(), car.global_basis.z, car.seats, car.sim_peer])
	await _frames(int((CarTrip.ROLL + 1.0) * 60.0))
	_check(not me.visible and me.vehicle == car, "client: gone through the gate, in the car")
	_check(await _until(func() -> bool: return car.trip < 0.0, CarTrip.TIME + 8.0), "client: back")
	await _frames(10)
	_check(car.boot.is_empty() and car.global_position.distance_to(CarTrip.BACK) < 1.5 and me.visible, "client: inside the gate, boot empty")
	_check(me.vehicle == car and not car.freeze, "client: drives it again")
	Input.action_press(&"move_forward")
	await _frames(90)
	Input.action_release(&"move_forward")
	_check(car.global_position.distance_to(CarTrip.BACK) > 2.0, "client: and drives on (%.1f m)" % car.global_position.distance_to(CarTrip.BACK))
	Input.action_press(&"move_back")
	await _frames(90)
	Input.action_release(&"move_back")
	await _frames(60)


func _look_at(me: Player, point: Vector3) -> void:
	var d := (point - me.eye_position()).normalized()
	if me._camera_rig:
		me._camera_rig.yaw = atan2(d.x, d.z) - PI
		me._camera_rig.pitch = asin(clampf(d.y, -1.0, 1.0))
	me.facing = atan2(d.x, d.z)
	me.look_pitch = asin(clampf(d.y, -1.0, 1.0))


func _done() -> void:
	print("[%s] NET TRIP %s (%d failures)" % [role, "PASSED" if _failures == 0 else "FAILED", _failures])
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
