class_name OwnCar
extends VehicleBody3D
## The crew's own car (stage U23): a used Kiri '86 that stands for sale at the kerb of the main
## street with a card in its windscreen. Bought ([F] at a door, 900 $), anyone of the crew gets in
## at the left door to drive or at the right one to ride along; [F] again gets out. W/S give gas and
## brake (and reverse from standstill), A/D steer, the space bar pulls the hand brake. The boot
## takes up to six things (thrown or put in with [F]); what lies in it no officer sees, and [F] at
## the back takes the last one out again. After dark the lamps are on.
## Comparison pictures: My Summer Car (old small saloon, view from the driver's seat, night drive
## with the beam on the road), Schedule I (cars in the town, police).
##
## Driving is simulated by the peer of the one at the wheel, as each worker moves himself: the
## others see the car follow that peer's state. With nobody at the wheel the car rolls out on the
## last driver's machine and then stands still everywhere (frozen). The host decides who sits
## where and keeps the boot.

const GROUP := &"own_cars"
const UPGRADE := &"car"
const MODEL := ParkedVehicle.CAR_SMALL
## Body of the model (length, height, width without mirrors); in this node the nose points to +Z.
const BODY := Vector3(4.3, 1.32, 1.76)
## The hubs in the car's frame (x right... see `_hub`): from the model (tools/blender/cars.py).
const HUB_FRONT := 1.323
const HUB_REAR := -1.136
const HUB_SIDE := 0.711
const WHEEL_R := 0.286
## Mass (kg), engine pull at the wheels at low speed (N), top speed forwards and backwards (m/s),
## brake (per wheel), the pull of the engine when off the gas, the hand brake on the rear wheels.
const MASS_KG := 950.0
const ENGINE := 3400.0
const TOP := 15.0
const REVERSE_TOP := 4.5
const BRAKE := 14.0
const ROLL_BRAKE := 0.6
const HAND_BRAKE := 30.0
## Steering lock (rad) at a walk and at top speed, and how fast the wheel turns (rad/s).
const STEER_LOW := 0.62
const STEER_HIGH := 0.2
const STEER_RATE := 2.4
## Seats in the car's frame (hip point on the cushion), the wheel for the driver's hands, and where
## one stands to get in at either door and at the boot.
const SEATS: Array[Vector3] = [Vector3(0.38, 0.55, 0.05), Vector3(-0.38, 0.55, 0.05)]
const WHEEL_AT := Vector3(0.38, 0.86, 0.38)
const WHEEL_HAND := 0.17
const FOOTWELL := Vector2(0.4, 0.7)
const DOORS: Array[Vector3] = [Vector3(1.35, 0.0, 0.1), Vector3(-1.35, 0.0, 0.1)]
const BOOT := Vector3(0.0, 0.0, -2.75)
const USE_RANGE := 1.6
const BOOT_SPACE := 6
## Where it stands for sale (the far kerb of the main street, between the trees, nose east).
const SALE_AT := Vector3(-3.6, 0.0, 15.87)
const SALE_YAW := 90.0
const PAINT := Color("#c7b48a")
## State to the others (s), and how fast they follow it.
const SEND_EVERY := 0.05
const FOLLOW := 16.0
## With nobody at the wheel: so slow for so long means it stands.
const REST_SPEED := 0.15
const REST_TIME := 0.8

## Peer ids at the wheel and beside it (0: free).
var seats := PackedInt32Array([0, 0])
## The peer whose machine moves the car now: the driver, or the last one while it rolls out (0: none).
var sim_peer := 0
## Kinds of the things in the boot.
var boot: Array[StringName] = []
## Driver's input this frame (-1..1; set where the car is simulated).
var gas := 0.0
var steer_in := 0.0
var hand := false
## Lamps on (after dark).
var lit := false

var _steer := 0.0
var _send := 0.0
var _rest := 0.0
var _goal := Transform3D()
var _goal_v := Vector3.ZERO
var _art: Node3D
var _sign: Node3D
var _wheels: Array[VehicleWheel3D] = []
var _engine: AudioStreamPlayer3D
var _road: AudioStreamPlayer3D
var _lamps: Array = []
var _beam: SpotLight3D
var _was_running := false
## A trip into town (CarTrip, stage U25): seconds into it (negative: at home), where it started, the
## collision it had, and the screen of a worker in it on this peer.
var trip := -1.0
var _trip_from := Transform3D()
var _trip_layers := Vector2i.ZERO
var _trip_screen: CarTrip.Screen


static func of(tree: SceneTree) -> OwnCar:
	return tree.get_first_node_in_group(GROUP) as OwnCar


func _init() -> void:
	name = "OwnCar"


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(&"interactable")
	add_to_group(&"toss_targets")
	mass = MASS_KG
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.32, 0.05)
	can_sleep = false
	# Before the workers in it, who sit where the car is this frame.
	process_physics_priority = -10
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_shapes()
	_build_wheels()
	if EnvMesh.visual():
		_build_art()
	apply_save(carried)
	Network.peer_ready.connect(_on_peer_ready)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--car="):
			_demo.call_deferred(arg.trim_prefix("--car="))


## Art checks: `--car=drive` buys the car and puts the player at the wheel (the view through the
## windscreen), `--car=look` a stand-in worker at the wheel and a stolen cable in the open boot for
## a look from outside (with `--at=x,z --yaw=`), `--car=lane` either on the open lane of the street.
## `_gate` puts it in front of the boom to town (stage U25), `drive_gate_trip` also sets off on the trip.
func _demo(what: String) -> void:
	await get_tree().create_timer(1.0).timeout
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null or world.upgrades == null:
		return
	world.add_money(1000)
	world.upgrades.buy(UPGRADE)
	var on_lane := what.contains("lane")
	if on_lane:
		global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(SALE_YAW)), Vector3(-6.0, 0.0, ScrapHallSet.TRAFFIC_LANE_Z))
		_goal = global_transform
		reset_physics_interpolation()
	if what.contains("gate"):
		global_transform = Transform3D(Basis.IDENTITY, CarTrip.GATE + Vector3(0, 0.0, -8.0))
		_goal = global_transform
		reset_physics_interpolation()
	if what.begins_with("drive"):
		var me := world.local_player()
		for i in 300:
			if me:
				break
			await get_tree().physics_frame
			me = world.local_player()
		if me:
			# (After the hall has put the crew at its start.)
			await get_tree().create_timer(1.5).timeout
			me._do_teleport(door_point(0) + Vector3(0, 0.1, 0))
			for i in 5:
				await get_tree().physics_frame
			interact(me)
			if what.contains("trip"):
				# Something to sell in town: two restored finds and copper pipe.
				for k in [&"fine_trophy", &"fine_kettle", &"scrap_pipe", &"scrap_pipe"]:
					boot.append(k)
				await get_tree().create_timer(1.0).timeout
				if Network.is_sim_authority():
					_send_trip_start()
	elif what.begins_with("look"):
		_dummy = PlayerModel.new()
		_dummy.hat = false
		add_child(_dummy)
		var hips := _dummy.hips_height()
		var pose := seat_pose(0, hips)
		_dummy.seat_feet = pose[0]
		_dummy.seat_hands.assign(pose[1])
		_dummy.seated = true
		_dummy.position = (global_transform.affine_inverse() * seat_transform(0, hips)).origin


var _dummy: PlayerModel


func _on_peer_ready(id: int, _level: String) -> void:
	if is_inside_tree() and Network.is_online() and multiplayer.is_server() and id != 1:
		send_to(id)


func _shapes() -> void:
	# The lower body from bumper to bumper, and the cabin on it.
	for box: Array in [[Vector3(BODY.z, 0.7, BODY.x), Vector3(0.0, 0.52, 0.0)], [Vector3(1.38, 0.42, 2.45), Vector3(0.0, 1.08, -0.3)]]:
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = box[0]
		shape.shape = b
		shape.position = box[1]
		add_child(shape)


func _build_wheels() -> void:
	for i in 4:
		var wheel := VehicleWheel3D.new()
		wheel.name = ["WheelFL", "WheelFR", "WheelRL", "WheelRR"][i]
		var front := i < 2
		var left := i % 2 == 0
		wheel.position = Vector3(HUB_SIDE if left else -HUB_SIDE, WHEEL_R + 0.1, HUB_FRONT if front else HUB_REAR)
		wheel.wheel_radius = WHEEL_R
		wheel.wheel_rest_length = 0.16
		wheel.suspension_travel = 0.18
		wheel.suspension_stiffness = 38.0
		wheel.suspension_max_force = 9000.0
		wheel.damping_compression = 2.2
		wheel.damping_relaxation = 2.8
		wheel.wheel_friction_slip = 2.6 if front else 2.4
		wheel.wheel_roll_influence = 0.12
		wheel.use_as_steering = front
		wheel.use_as_traction = front
		add_child(wheel)
		_wheels.append(wheel)


func _build_art() -> void:
	var packed := load(MODEL) as PackedScene
	if packed == null:
		return
	_art = packed.instantiate() as Node3D
	# The model's nose points along its +X; here the car drives along +Z.
	_art.rotation.y = -PI * 0.5
	add_child(_art)
	ParkedVehicle.dress(_art, MODEL, PAINT, {mud = 0.5, mud_height = 0.34, dust = 0.45})
	# The wheels turn and steer with the wheels of the physics (their origin lies in the hub).
	for i in 4:
		var mesh := _art.get_node_or_null(["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"][i]) as Node3D
		if mesh == null:
			continue
		_art.remove_child(mesh)
		_wheels[i].add_child(mesh)
		mesh.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)
	_lamps = TownTraffic.lamp_glows(_art)
	_beam = VehicleFinish.beam(self, Vector3(0.0, 0.62, BODY.x * 0.5 - 0.15), Vector3(0.0, -0.1, 1.0), 5.5, 26.0, 40.0)
	_beam.visible = false
	_engine = Sfx.make_loop(self, &"car_engine")
	_engine.position = Vector3(0.0, 0.5, 1.4)
	_engine.unit_size = 6.0
	_road = Sfx.make_loop(self, &"car_loop")
	_road.position = Vector3(0.0, 0.4, 0.0)
	_road.volume_db = -40.0
	_road.play()
	_build_sign()


## The card in the windscreen while it is for sale.
func _build_sign() -> void:
	_sign = Node3D.new()
	add_child(_sign)
	var card := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.42, 0.3, 0.004)
	card.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#e9e2cf")
	mat.roughness = 0.9
	card.material_override = mat
	card.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-34.0)), Vector3(-0.25, 1.02, 0.84))
	_sign.add_child(card)
	var text := Label3D.new()
	text.text = "ZU VERKAUFEN\nfährt gut\n900 $"
	text.font_size = 40
	text.pixel_size = 0.0016
	text.modulate = Color("#b0241c")
	text.outline_size = 0
	text.position = Vector3(0, 0, 0.004)
	text.double_sided = false
	# (Read from in front of the car, its +Z.)
	card.add_child(text)


# --- Who owns it, who sits where ----------------------------------------------------

func owned() -> bool:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	return world != null and world.has_upgrade(UPGRADE)


func seat_of(id: int) -> int:
	return seats.find(id)


static func _me(node: Node) -> int:
	return node.multiplayer.get_unique_id() if Network.is_online() else 1


func driver() -> Player:
	return _player(seats[0])


func _player(id: int) -> Player:
	if id == 0:
		return null
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	return world.entities.get_node_or_null(str(id)) as Player if world else null


## Where a seated worker's origin goes, turned the way the car looks (PlayerModel stands on it).
func seat_transform(seat: int, hips_height: float) -> Transform3D:
	var hip := SEATS[seat]
	var local := Vector3(hip.x, hip.y - (hips_height - PlayerModel.SEAT_DROP), hip.z)
	var at := global_transform * Transform3D(Basis(), local)
	if not freeze:
		# The physics moves the car after this frame's scripts: the seat goes with it.
		at.origin += linear_velocity * get_physics_process_delta_time()
	return at


## The seat's model-space targets for the model: feet forward and up onto the footwell floor, the
## driver's hands on the wheel.
func seat_pose(seat: int, hips_height: float) -> Array:
	var hip := SEATS[seat]
	var origin_y := hip.y - (hips_height - PlayerModel.SEAT_DROP)
	var feet := Vector3(0.0, FOOTWELL.x - origin_y - 0.08, FOOTWELL.y)
	var hands: Array[Vector3] = []
	if seat == 0:
		var wheel := WHEEL_AT - Vector3(hip.x, origin_y, hip.z)
		# The model looks along its +Z like the car; its left is its +X, the car's left is +X too.
		hands = [wheel + Vector3(WHEEL_HAND, -0.02, -0.05), wheel + Vector3(-WHEEL_HAND, -0.02, -0.05)]
	return [feet, hands]


func door_point(seat: int) -> Vector3:
	return global_transform * DOORS[seat]


func boot_point() -> Vector3:
	return global_transform * BOOT


## Where one gets out of `seat`: beside its door, a little away from the car.
func exit_point(seat: int) -> Vector3:
	var at := global_transform * (DOORS[seat] * Vector3(1.12, 0.0, 1.0))
	at.y = global_position.y + 0.1
	return at


# --- Interaction ---------------------------------------------------------------------

## The nearest of the two doors and the boot (where one stands to use it).
func interact_point_for(player: Node3D) -> Vector3:
	var best := door_point(0)
	for at in [door_point(1), boot_point()]:
		if player.global_position.distance_to(at) < player.global_position.distance_to(best):
			best = at
	return best + Vector3(0, 0.9, 0)


func _spot(player: Node3D) -> int:
	## 0 / 1: a door, 2: the boot, -1: too far.
	var spots := [door_point(0), door_point(1), boot_point()]
	var best := -1
	var best_d := USE_RANGE
	for i in spots.size():
		var d := Vector2(player.global_position.x - (spots[i] as Vector3).x, player.global_position.z - (spots[i] as Vector3).z).length()
		if d < best_d:
			best_d = d
			best = i
	return best


func hint(player: Node) -> String:
	var p := player as Player
	if p == null:
		return ""
	if p.vehicle == self:
		if trip >= 0.0:
			return "Unterwegs in die Stadt"
		if p.seat == 0 and global_position.distance_to(CarTrip.GATE) < 22.0:
			return "Zur Schranke fahren: Fahrt in die Stadt – der Kofferraum wird dort verkauft"
		if p.seat == 0:
			return "[F] Aussteigen · W/S Gas und Bremse · A/D lenken · Leertaste Handbremse"
		return "[F] Aussteigen"
	var spot := _spot(p)
	if spot < 0:
		return ""
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if not owned():
		var price := int(world.upgrades.info(UPGRADE).get("cost", 900)) if world and world.upgrades else 900
		if world and world.money < price:
			return "Kiri '86, gebraucht · %d $ – es fehlen noch %d $" % [price, price - world.money]
		return "[F] Kiri '86 kaufen · %d $ – gebraucht, fährt, Kofferraum für 6 Teile" % price
	if spot == 2:
		if boot.is_empty():
			return "Kofferraum leer · Teile hineinwerfen oder mit [F] hineinlegen (versteckt vor der Polizei)"
		return "[F] %s herausnehmen · Kofferraum %d/%d" % [FoundryRules.find_info(boot[-1]).get("name", "Teil"), boot.size(), BOOT_SPACE]
	if seats[spot] != 0:
		return "Da sitzt schon jemand"
	if p.holding:
		return "Erst die Hände frei – in den Kofferraum damit"
	return "[F] Einsteigen (Fahrer)" if spot == 0 else "[F] Einsteigen (Beifahrer)"


## Host: [F] at the car.
func interact(player: Node) -> void:
	var p := player as Player
	if not Network.is_sim_authority() or p == null:
		return
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null:
		return
	if p.vehicle == self:
		leave(p)
		return
	if trip >= 0.0:
		return
	var spot := _spot(p)
	if spot < 0:
		return
	if not owned():
		if world.upgrades and world.upgrades.buy(UPGRADE):
			_bought()
		else:
			world.popup_all(door_point(spot) + Vector3(0, 1.4, 0), "Zu wenig Geld", UITheme.BAD)
		return
	if spot == 2:
		_take_out(p)
		return
	if seats[spot] != 0 or p.holding or p.seat_of_any() >= 0:
		return
	var s := seats.duplicate()
	s[spot] = p.peer_id
	var sim := sim_peer
	if spot == 0:
		sim = s[0]
	_send_seats(s, sim)
	_fx_all(&"door")
	if spot == 0:
		_fx_all(&"start")


## Host: `p` gets out of the car.
func leave(p: Player) -> void:
	if not Network.is_sim_authority() or trip >= 0.0:
		return
	var seat := seat_of(p.peer_id)
	if seat < 0:
		return
	var s := seats.duplicate()
	s[seat] = 0
	# The one who drove lets it roll out on his machine; then it stands for everyone.
	_send_seats(s, sim_peer)
	_fx_all(&"door")


func _bought() -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world:
		world.banner_all("EIGENES AUTO", UITheme.GOOD, "Kiri '86 · Fahrer links einsteigen, Kofferraum hinten")
	_fx_all(&"bought")
	Missions.report(get_tree(), &"car_bought", 1)


# --- The boot ------------------------------------------------------------------------

func toss_accepts(body: Node3D) -> bool:
	var item := body as Item
	# Only what the scrap knows can be laid out again (FoundryRules: finds, junk, hot goods).
	return item != null and owned() and boot.size() < BOOT_SPACE and not (body is ScrapBucket) \
		and not FoundryRules.find_info(item.kind).is_empty() and trip < 0.0


func toss_point() -> Vector3:
	return boot_point() + Vector3(0, 0.9, 0) + global_transform.basis.z * 0.6


func toss_hint(_body: Node3D) -> String:
	return "[F] In den Kofferraum (%d/%d)" % [boot.size(), BOOT_SPACE]


## Host: a thing goes into the boot (it is gone from the world until taken out).
func toss_place(body: Node3D) -> bool:
	if not Network.is_sim_authority() or not toss_accepts(body):
		return false
	var item := body as Item
	boot.append(item.kind)
	item.queue_free()
	_send_seats(seats, sim_peer)
	_fx_all(&"boot")
	_save_now()
	return true


func _take_out(p: Player) -> void:
	if boot.is_empty():
		return
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var kind: StringName = boot.pop_back()
	var info := FoundryRules.find_info(kind)
	var at := boot_point() + Vector3(0, 1.0, 0) + (p.global_position - boot_point()).normalized() * 0.3
	var item := world.spawn_item(kind, info.get("color", Color.GRAY), info.get("size", Vector3.ONE * 0.3), 0.4, at)
	if item:
		p.grab(item)
	_send_seats(seats, sim_peer)
	_fx_all(&"boot")
	_save_now()


## What lies in the boot is gone from the street: it must not be lost by quitting now.
func _save_now() -> void:
	var level := get_tree().get_first_node_in_group(&"world")
	if level and level.has_method("_autosave"):
		level._autosave()


# --- Seats and state over the network --------------------------------------------------

func _send_seats(s: PackedInt32Array, sim: int, at := Transform3D()) -> void:
	var kinds := PackedStringArray()
	for k in boot:
		kinds.append(String(k))
	var where := at if at != Transform3D() else global_transform
	if Network.is_online():
		_seats_sync.rpc(s, sim, kinds, where)
	else:
		_seats_sync(s, sim, kinds, where)


## Every peer: who sits where, who moves the car, what is in the boot (and where it stands, for
## the one who takes it over).
@rpc("authority", "call_local", "reliable")
func _seats_sync(s: PackedInt32Array, sim: int, kinds: PackedStringArray, at: Transform3D) -> void:
	var before := seats
	seats = s
	boot.clear()
	for k in kinds:
		boot.append(StringName(k))
	var taking_over := sim != sim_peer and sim == _me(self)
	sim_peer = sim
	if sim != _me(self) or (taking_over and freeze):
		# Where it stands (a late joiner, a car that came to rest) or where the new driver takes it over.
		if sim == 0 or taking_over or freeze:
			global_transform = at
			_goal = at
			reset_physics_interpolation()
	_asked_rest = false
	_apply_sim()
	for i in 2:
		if before[i] != seats[i]:
			var gone := _player(before[i])
			if gone and gone.vehicle == self and seat_of(before[i]) < 0:
				gone.leave_car(exit_point(i))
	for i in 2:
		var p := _player(seats[i])
		if p and (p.vehicle != self or p.seat != i):
			p.enter_car(self, i)


## A peer who comes into the level later learns seats, boot and where the car stands.
func send_to(id: int) -> void:
	var kinds := PackedStringArray()
	for k in boot:
		kinds.append(String(k))
	_seats_sync.rpc_id(id, seats, sim_peer, kinds, global_transform)
	if trip >= 0.0:
		# Away in town right now: the newcomer sees it gone too.
		_trip_start.rpc_id(id, _trip_from, trip)


func _apply_sim() -> void:
	var mine := sim_peer != 0 and sim_peer == _me(self)
	if mine and freeze:
		freeze = false
		_rest = 0.0
	elif not mine and not freeze:
		freeze = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
	if not mine:
		_goal = global_transform


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _state(at: Transform3D, v: Vector3, steer: float, revs: float) -> void:
	var from := multiplayer.get_remote_sender_id()
	if from != sim_peer:
		return
	_goal = at
	_goal_v = v
	_steer = steer
	gas = revs


## The one who moved it says it stands now; the host checks that nobody took the wheel meanwhile and
## tells everyone (with where it stands). Until then the car keeps braking on his machine.
@rpc("any_peer", "call_remote", "reliable")
func _rested(at: Transform3D) -> void:
	var from := multiplayer.get_remote_sender_id() if Network.is_online() else 1
	if from == 0:
		from = _me(self)
	if not Network.is_sim_authority() or from != sim_peer or seats[0] != 0:
		return
	_send_seats(seats, 0, at)


var _asked_rest := false


# --- Every frame ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if trip >= 0.0:
		_trip_tick(delta)
		return
	if Network.is_sim_authority():
		_check_seats()
		_check_trip()
	_keep_seated()
	var mine := sim_peer != 0 and sim_peer == _me(self)
	if mine:
		_drive(delta)
		_check_upright(delta)
		_send -= delta
		if Network.is_online() and _send <= 0.0:
			_send = SEND_EVERY
			_state.rpc(global_transform, linear_velocity, _steer, gas)
		if seats[0] == 0:
			# Nobody at the wheel: it rolls out and then stands.
			_rest = _rest + delta if linear_velocity.length() < REST_SPEED else 0.0
			if _rest > REST_TIME and not _asked_rest:
				_asked_rest = true
				if Network.is_sim_authority():
					_rested(global_transform)
				else:
					_rested.rpc_id(1, global_transform)
	elif sim_peer != 0:
		# Follows the state of the peer who moves it.
		var k := 1.0 - exp(-FOLLOW * delta)
		var at := global_transform
		var ahead := _goal
		ahead.origin += _goal_v * 0.05
		at.origin = at.origin.lerp(ahead.origin, k)
		at.basis = Basis(at.basis.get_rotation_quaternion().slerp(ahead.basis.get_rotation_quaternion(), k))
		global_transform = at
		for i in 2:
			_wheels[i].steering = _steer
	_update_art(delta)


# --- A trip into town (CarTrip) -------------------------------------------------------

## Host: somebody drove up to the eastern boom: off into town.
func _check_trip() -> void:
	if not owned() or seats[0] == 0:
		return
	var to := global_position - CarTrip.GATE
	to.y = 0.0
	# Rolling towards the gate, not just standing there with someone getting in.
	var v := linear_velocity if not freeze else _goal_v
	if to.length() < CarTrip.REACH and global_basis.z.dot(Vector3.BACK) > 0.5 and v.dot(global_basis.z) > 1.0:
		_send_trip_start()


## Host: off it goes, on every peer.
func _send_trip_start() -> void:
	if Network.is_online():
		_trip_start.rpc(global_transform, 0.0)
	else:
		_trip_start(global_transform, 0.0)


## Every peer: the trip begins (the car rolls through the gate on its own; nobody steers it).
@rpc("authority", "call_local", "reliable")
func _trip_start(from: Transform3D, elapsed: float) -> void:
	trip = elapsed
	_trip_from = from
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	if _trip_layers == Vector2i.ZERO:
		_trip_layers = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	var me := _player(_me(self))
	if me != null and me.vehicle == self and _trip_screen == null and StationKit.visual():
		_trip_screen = CarTrip.Screen.new()
		add_child(_trip_screen)


func _trip_tick(delta: float) -> void:
	trip += delta
	var pose := CarTrip.pose(_trip_from, trip)
	global_transform = pose[0]
	_goal = global_transform
	_goal_v = Vector3.ZERO
	var seen: bool = pose[1]
	# The whole car (wheels and headlight beam hang outside the body art); the screen is a
	# CanvasLayer and stays.
	visible = seen
	for i in 2:
		var p := _player(seats[i])
		if p:
			p.visible = seen
	_keep_seated()
	if _trip_screen:
		_trip_screen.progress(trip / CarTrip.TIME)
	_update_art(delta)
	if trip >= CarTrip.TIME and Network.is_sim_authority():
		_trip_home()


## Host: back from town: what lay in the boot is sold (CarTrip.sell), the money paid, the boot empty.
func _trip_home() -> void:
	_check_seats()
	var deals := Deals.of(get_tree())
	var sale := CarTrip.sell(boot, randf(), deals.deliver_town.bind(CarTrip.BACK) if deals else Callable())
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world:
		var total: int = sale.total
		world.add_money(total if total >= 0 else -mini(-total, world.money))
		var counts: Dictionary = sale.counts
		if not boot.is_empty():
			# (An empty trip earns nothing: no reputation for driving round in circles.)
			Missions.report(get_tree(), &"trip", 1)
		if int(counts.antique) > 0:
			Missions.report(get_tree(), &"antique_sold", int(counts.antique))
		if int(counts.wholesale) > 0:
			Missions.report(get_tree(), &"scrap_sold", int(counts.wholesale))
		if int(counts.fence) > 0:
			Missions.report(get_tree(), &"hot_sold", int(counts.fence))
	var at := Transform3D(Basis(Vector3.UP, PI), CarTrip.BACK + Vector3(0, _trip_from.origin.y, 0))
	var lines := PackedStringArray(sale.lines)
	# (What the customers paid is in the money already; the screen shows the whole trip.)
	var shown := int(sale.total) + int(sale.paid)
	if Network.is_online():
		_trip_end.rpc(lines, shown, at)
	else:
		_trip_end(lines, shown, at)
	boot.clear()
	_send_seats(seats, sim_peer, at)
	_save_now()


## Every peer: the car is back inside the gate, facing into the quarter, standing; the driver drives on.
@rpc("authority", "call_local", "reliable")
func _trip_end(lines: PackedStringArray, total: int, at: Transform3D) -> void:
	trip = -1.0
	global_transform = at
	_goal = at
	reset_physics_interpolation()
	if _trip_layers != Vector2i.ZERO:
		collision_layer = _trip_layers.x
		collision_mask = _trip_layers.y
	visible = true
	for i in 2:
		var p := _player(seats[i])
		if p:
			p.visible = true
	_apply_sim()
	if _trip_screen:
		_trip_screen.result(lines, total)
		_trip_screen = null
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world and Network.is_sim_authority():
		world.popup_all(at.origin + Vector3(0, 1.8, 0), "Zurück aus der Stadt · %s%d $" % ["+" if total >= 0 else "", total],
			UITheme.GOOD if total > 0 else UITheme.BAD)


## Every peer: who holds a seat sits in it (also one whose worker arrived after the seats did), who
## holds none does not.
func _keep_seated() -> void:
	for i in 2:
		var p := _player(seats[i])
		if p and (p.vehicle != self or p.seat != i):
			p.enter_car(self, i)
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null:
		return
	for node in world.entities.get_children():
		var p := node as Player
		if p and p.vehicle == self and seat_of(p.peer_id) < 0:
			p.leave_car(exit_point(maxi(p.seat, 0)))


var _tipped := 0.0
var _good := Transform3D()


## On the machine that moves it: on its roof or side, or fallen out of the world, for a few seconds,
## and it stands upright again where it last stood well (as the town's tow truck would bring it).
func _check_upright(delta: float) -> void:
	var up := global_transform.basis.y.dot(Vector3.UP)
	var lost := global_position.y < -4.0
	if up > 0.9 and not lost and absf(global_position.y) < 1.0:
		_good = global_transform
	_tipped = _tipped + delta if up < 0.35 or lost else 0.0
	if _tipped < 3.0:
		return
	_tipped = 0.0
	var at := _good if _good != Transform3D() else Transform3D(Basis(Vector3.UP, deg_to_rad(SALE_YAW)), SALE_AT)
	var yaw := atan2(at.basis.z.x, at.basis.z.z)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), at.origin + Vector3(0, 0.15, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()


## Host: seats of peers who are gone are free again; a car nobody moves any more is the host's.
func _check_seats() -> void:
	var changed := false
	var s := seats.duplicate()
	for i in 2:
		if s[i] != 0 and _player(s[i]) == null:
			s[i] = 0
			changed = true
	var sim := sim_peer
	if sim != 0 and sim != 1 and _player(sim) == null:
		sim = 1 if s[0] == 0 else s[0]
		changed = true
	if changed:
		_send_seats(s, sim)


## On the machine that moves it: the driver's input becomes engine, brakes and steering.
func _drive(delta: float) -> void:
	var p := driver()
	var forward := linear_velocity.dot(global_transform.basis.z)
	var want_gas := gas if p else 0.0
	var want_steer := steer_in if p else 0.0
	var pull := 0.0
	var stop := 0.0
	if want_gas > 0.05:
		if forward < -0.6:
			stop = BRAKE * want_gas
		else:
			pull = ENGINE * want_gas * clampf((TOP - forward) / 3.0, 0.0, 1.0)
	elif want_gas < -0.05:
		if forward > 0.6:
			stop = BRAKE * -want_gas
		else:
			pull = -ENGINE * 0.7 * -want_gas * clampf((REVERSE_TOP + forward) / 1.5, 0.0, 1.0)
	else:
		# (Left standing, the hand brake is on.)
		stop = ROLL_BRAKE if p else BRAKE * 1.5
	var lock := lerpf(STEER_LOW, STEER_HIGH, clampf(absf(forward) / TOP, 0.0, 1.0))
	_steer = move_toward(_steer, want_steer * lock, STEER_RATE * delta)
	for i in 4:
		var w := _wheels[i]
		w.engine_force = pull if i < 2 else 0.0
		w.brake = stop + (HAND_BRAKE if hand and p and i >= 2 else 0.0)
		if i < 2:
			w.steering = _steer


func _update_art(delta: float) -> void:
	if _dummy:
		_dummy.animate(delta, Vector3.ZERO, true, false, _dummy.global_position)
	var running := (seats[0] != 0 or _dummy != null) and visible
	if _engine:
		if running and not _was_running:
			_engine.play()
		elif not running and _was_running:
			_engine.stop()
		var speed := linear_velocity.length() if not freeze else _goal_v.length()
		var revs := clampf(speed / TOP, 0.0, 1.0)
		var load := absf(gas)
		_engine.pitch_scale = 0.75 + 0.9 * revs + 0.15 * load
		_engine.volume_db = lerpf(-16.0, -6.0, maxf(revs, load * 0.6))
		_road.volume_db = lerpf(-40.0, -10.0, clampf(speed / TOP, 0.0, 1.0))
		_road.pitch_scale = 0.7 + 0.5 * revs
	_was_running = running
	if _sign:
		_sign.visible = not owned()
	var dark := TownSky.lamps_on(TownClock.hour_of(get_tree())) and running
	if dark != lit:
		lit = dark
		if _beam:
			_beam.visible = dark
		for lamp: Array in _lamps:
			(lamp[0] as MeshInstance3D).set_surface_override_material(int(lamp[1]), lamp[2] if dark else null)
	if freeze and sim_peer != 0:
		# Wheels of a car someone else drives turn with its speed.
		var roll := _goal_v.dot(global_transform.basis.z) * delta / WHEEL_R
		for w in _wheels:
			for child in w.get_children():
				(child as Node3D).rotate_object_local(Vector3.RIGHT, roll)


func _fx_all(what: StringName) -> void:
	if Network.is_online():
		_fx.rpc(what)
	else:
		_fx(what)


@rpc("authority", "call_local", "reliable")
func _fx(what: StringName) -> void:
	match what:
		&"door":
			Sfx.play(&"car_door", global_position + Vector3(0, 0.8, 0), 0.0, 0.06)
		&"start":
			Sfx.play(&"car_start", global_transform * Vector3(0, 0.6, 1.4), 0.0, 0.03)
		&"boot":
			Sfx.play(&"car_door", boot_point() + Vector3(0, 0.9, 0), -3.0, 0.1)
		&"bought":
			Sfx.play(&"coin", global_position + Vector3(0, 1.0, 0), 0.0, 0.03)


# --- Spielstand ---------------------------------------------------------------------------

func to_save() -> Dictionary:
	var t := global_transform
	if trip >= 0.0:
		# Saved while in town: it is back at the gate.
		t = Transform3D(Basis(Vector3.UP, PI), CarTrip.BACK)
	return {at = [t.origin.x, t.origin.y, t.origin.z], yaw = atan2(t.basis.z.x, t.basis.z.z), boot = boot.map(func(k: StringName) -> String: return String(k))}


## Where it stood and what lay in the boot, kept while the crew is in another hall.
static var carried := {}


static func save_of(tree: SceneTree) -> Dictionary:
	var car := of(tree)
	return car.to_save() if car else carried


## Host, on loading (an empty `v`: a new game, the car stands for sale again).
static func load_save(tree: SceneTree, v: Variant) -> void:
	carried = v if typeof(v) == TYPE_DICTIONARY else {}
	var car := of(tree)
	if car:
		car.apply_save(carried)


func apply_save(data: Dictionary) -> void:
	if data.has("at"):
		var a: Array = data.at
		# (Upright: a car saved on its side would otherwise stay so.)
		global_transform = Transform3D(Basis(Vector3.UP, float(data.get("yaw", 0.0))), Vector3(float(a[0]), clampf(float(a[1]), -0.2, 1.0), float(a[2])))
	else:
		global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(SALE_YAW)), SALE_AT)
	_goal = global_transform
	reset_physics_interpolation()
	boot.clear()
	for k in data.get("boot", []):
		boot.append(StringName(str(k)))


func _exit_tree() -> void:
	carried = to_save()
