extends Node
## Two-process test of the crew's car (stage U23). Host: `-- --host --role=host --no-save`, client:
## `-- --join=127.0.0.1 --role=client --no-save`. The host buys the car; the mate gets in at the
## wheel and drives off on his machine: the host sees it move. The host gets in beside him and sits
## in the passenger seat on both sides. The mate brakes and gets out; the car stands still for both.
## Something the host puts into the boot is in the mate's boot too.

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
	var car := OwnCar.of(tree)
	if car == null:
		_check(false, "the hall has the car")
		_done()
		return
	var traffic := tree.get_first_node_in_group(TownTraffic.GROUP) as TownTraffic
	if traffic:
		traffic.free()
	for cop in tree.get_nodes_in_group(PolicePatrol.GROUP):
		(cop as Node).set_physics_process(false)
	var deals := Deals.of(tree)
	if deals:
		deals._next = 99999.0
	if role == "host":
		await _host(car)
	else:
		await _client(car)
	_done()


const PARKED := Vector3(-11.0, 0.0, 15.87)


func _host(car: OwnCar) -> void:
	var me := world.local_player()
	# Parked away from where it was for sale before the mate comes: he must find it there.
	car.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), PARKED)
	# Under load the mate may already be connected (and told where it stood): tell everyone again.
	if Network.is_online():
		car._send_seats(car.seats, car.sim_peer)
	_check(await _until(func() -> bool: return world.entities.get_children().filter(func(n: Node) -> bool: return n is Player).size() > 1, 30.0),
		"host: client's worker in the hall")
	world.add_money(1000)
	_check(world.upgrades.buy(OwnCar.UPGRADE) and car.owned(), "host: buys the car")
	_check(await _until(func() -> bool: return car.seats[0] > 1, 30.0), "host: the mate sits at the wheel")
	_check(await _until(func() -> bool: return car.global_position.distance_to(PARKED) > 4.0, 20.0),
		"host: sees the car drive off (%.1f m)" % car.global_position.distance_to(PARKED))
	# The mate gets out and straight back in while it still rolls, and drives on: the host must see that.
	_check(await _until(func() -> bool: return car.global_position.distance_to(PARKED) > 10.0, 30.0),
		"host: sees it drive on after the mate got out and in again (%.1f m)" % car.global_position.distance_to(PARKED))
	_check(await _until(func() -> bool: return car.seats[0] > 1 and _stopped(car), 20.0), "host: and stop again")
	me._do_teleport(car.door_point(1) + Vector3(0, 0.1, 0))
	await _frames(3)
	car.interact(me)
	await _frames(3)
	_check(me.vehicle == car and me.seat == 1 and car.seats[1] == 1, "host: gets in beside the mate")
	_check(await _until(func() -> bool: return car.seats[0] == 0, 30.0), "host: the mate got out")
	_check(await _until(func() -> bool: return car.sim_peer == 0 and car.freeze, 15.0), "host: the car stands")
	car.leave(me)
	await _frames(3)
	_check(me.vehicle == null and car.seats[1] == 0, "host: gets out")
	var info := FoundryRules.find_info(&"hot_copper")
	var cable := world.spawn_item(&"hot_copper", info.color, info.size, 0.4, car.boot_point() + Vector3(0, 1.2, 0))
	await _frames(3)
	_check(car.toss_place(cable) and car.boot.size() == 1, "host: puts stolen cable into the boot")
	await _frames(240)


var _still := 0.0
var _last := Vector3.ZERO


## The car has not moved for a while (the host only sees the state, not the velocity).
func _stopped(car: OwnCar) -> bool:
	var moved := car.global_position.distance_to(_last)
	_last = car.global_position
	_still = _still + 1.0 / 60.0 if moved < 0.004 else 0.0
	return _still > 0.5


func _client(car: OwnCar) -> void:
	_check(await _until(func() -> bool: return world.local_player() != null, 40.0), "client: got its worker")
	var me := world.local_player()
	if me == null:
		return
	_check(await _until(func() -> bool: return car.owned(), 20.0), "client: the crew owns the car")
	await _until(func() -> bool: return car.global_position.distance_to(PARKED) < 0.3, 5.0)
	_check(car.global_position.distance_to(PARKED) < 0.3, "client: finds the car where the host parked it (%.2f m off)" % car.global_position.distance_to(PARKED))
	me._do_teleport(car.door_point(0) + Vector3(0, 0.1, 0))
	await _frames(40)
	me._request(&"use_start")
	me._request(&"use_end")
	_check(await _until(func() -> bool: return me.vehicle == car and me.seat == 0, 10.0), "client: sits at the wheel")
	_check(await _until(func() -> bool: return not car.freeze, 5.0), "client: drives the car on his machine")
	var start := car.global_position
	Input.action_press(&"move_forward")
	await _frames(90)
	Input.action_release(&"move_forward")
	_check(car.global_position.distance_to(start) > 4.0, "client: it drives (%.1f m)" % car.global_position.distance_to(start))
	me._request(&"use_start")
	me._request(&"use_end")
	_check(await _until(func() -> bool: return me.vehicle == null, 5.0), "client: gets out while it rolls")
	await _frames(12)
	# Under load the car rolls further between frames: step back to its door, as a player would.
	me._do_teleport(car.door_point(0) + Vector3(0, 0.1, 0))
	await _frames(3)
	me._request(&"use_start")
	me._request(&"use_end")
	_check(await _until(func() -> bool: return me.vehicle == car and me.seat == 0 and not car.freeze, 5.0), "client: and straight back in at the wheel")
	start = car.global_position
	Input.action_press(&"move_forward")
	await _frames(70)
	Input.action_release(&"move_forward")
	_check(car.global_position.distance_to(start) > 2.0, "client: drives on (%.1f m)" % car.global_position.distance_to(start))
	Input.action_press(&"move_back")
	_check(await _until(func() -> bool: return car.linear_velocity.dot(car.global_transform.basis.z) < 0.2, 5.0), "client: and brakes")
	Input.action_release(&"move_back")
	_check(await _until(func() -> bool: return car.seats[1] == 1, 30.0), "client: the host sits beside him")
	var host := world.entities.get_node_or_null("1") as Player
	await _frames(10)
	_check(host != null and host.global_position.distance_to(car.global_transform * OwnCar.SEATS[1]) < 1.2, "client: in the passenger seat")
	me._request(&"use_start")
	me._request(&"use_end")
	_check(await _until(func() -> bool: return me.vehicle == null and car.seats[0] == 0, 10.0), "client: gets out")
	_check(await _until(func() -> bool: return car.freeze and car.sim_peer == 0, 15.0), "client: the car stands")
	_check(await _until(func() -> bool: return car.boot.size() == 1 and car.boot[0] == &"hot_copper", 20.0), "client: the cable is in the boot")


func _done() -> void:
	print("[%s] NET CAR %s (%d failures)" % [role, "PASSED" if _failures == 0 else "FAILED", _failures])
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
