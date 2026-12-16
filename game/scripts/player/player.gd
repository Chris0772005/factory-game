class_name Player
extends CharacterBody3D
## Co-op worker. Movement is owned by the controlling peer; grabbing forces
## are applied by whoever simulates physics (the host).

const WALK_SPEED := 4.2
const SPRINT_SPEED := 6.6
const ACCEL := 14.0
const AIR_ACCEL := 4.0
## A short, weighty hop: strong pull on the way up, stronger on the way down,
## cut short when the key is let go. About 0.75 m high, half a second long.
const JUMP_VELOCITY := 4.7
const RISE_GRAVITY := 1.25
const FALL_GRAVITY := 1.7
const CUT_GRAVITY := 2.4
## Grace after walking off an edge, and how early a jump press is remembered.
const APEX_GRAVITY := 0.8
const COYOTE_TIME := 0.1
const JUMP_BUFFER := 0.12
const GRAB_RANGE := 1.9
const HOLD_DISTANCE := 1.05
const HOLD_HEIGHT := 1.05
## Default maximum force the player's arms can exert on a held object (N).
const STRENGTH := 160.0
const THROW_IMPULSE := 7.0
## Up to this mass a single carrier holds things firmly in the hands.
const TIGHT_HOLD_MASS := 15.0
## Letting go or throwing this close to a furnace or sales bin drops the thing in.
const TOSS_RANGE := 2.8
const INTERACT_RANGE := 2.2
## Footstep volume per ground (the dirt samples are louder), pitch spread.
const STEP_DB_DIRT := -22.0
const STEP_DB_GRASS := -17.0
const STEP_PITCH := 0.08

@export var color := Color("#3e7bd6")
@export var peer_id := 1

## Set on the simulating peer (host) only.
var held: RigidBody3D = null
## Replicated flag so every peer can animate reaching arms.
var holding := false
## Replicated node name of the held object (for hints on every peer).
var held_name := ""
## Arm strength in newtons; upgrades raise it.
var strength := STRENGTH
var held_local_point := Vector3.ZERO
## Host-side: the use button is held down (pouring, pumping).
var using := false
## At something with the bare hands: holding the interact key at a station (digging in the heap,
## turning a wheel). Set by the owning peer and replicated, so every peer shows the worker at it.
var working := false
## Host-side: the station F went down at, for stations that take a held F.
var _station: Node3D = null
## First person: this worker aims with the eyes (set by the owning peer and
## replicated), so reach, grab and hold follow the view instead of the body.
var aims := false
var look_pitch := 0.0
## Local-only: a UI (like the draw pad) has the input.
var ui_locked := false
## Name shown over the head for the other players (sent by the owning peer).
var display_name := ""
var _name_tag: Label3D
var _name_accum := 3.0
var input_dir := Vector2.ZERO
var wants_sprint := false
var facing := 0.0

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _net_target := Vector3.ZERO
var _net_accum := 0.0
const NET_RATE := 30.0
## Remote workers are drawn this far in the past, interpolated between the
## buffered `_state` snapshots (Art Bible 9.1.3), so packet jitter never shows
## as stutter. The host keeps them fresher: it simulates what they carry.
const INTERP_DELAY := 0.1
const HOST_INTERP_DELAY := 0.05
## When snapshots run out, keep moving along the last velocity this long (s).
const MAX_EXTRAPOLATION := 0.15
const SNAPSHOT_CAP := 16
## Remote only: [local time (s), position, yaw, velocity], oldest first.
var _snapshots: Array = []
var _model: PlayerModel
var _camera_rig: CameraRig
## Holding as last seen (every peer), for grab and drop sounds.
var _was_holding := false
## Seconds since a throw animation started (throws whoosh instead of thud).
var _since_throw := 10.0
## Seconds left before an unexplained release plays the drop thud.
var _drop_pending := -1.0
var _yard: YardSet
var _since_floor := 0.0
var _jump_wish := 1.0
var _fp_legs: FirstPersonLegs
var _carry_exception: PhysicsBody3D
## The crew's car this worker sits in (stage U22), and which seat (0: at the wheel, 1: beside).
var vehicle: OwnCar = null
var seat := -1
var _layer_before := 0


func _ready() -> void:
	set_multiplayer_authority(peer_id)
	_net_target = position
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.6
	shape.shape = capsule
	shape.position.y = 0.8
	add_child(shape)
	_model = PlayerModel.new()
	_model.suit_color = color
	add_child(_model)
	_model.footstep.connect(_on_footstep)
	floor_snap_length = 0.3
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world and world.has_upgrade(&"gloves"):
		strength = STRENGTH * 1.25
	var slot := GameWorld.PLAYER_COLORS.find(color)
	display_name = "Gießer " + ["Blau", "Türkis", "Lila", "Rosa"][maxi(slot, 0) % 4]
	if is_local():
		if not GameSettings.player_name.is_empty():
			display_name = GameSettings.player_name
	elif DisplayServer.get_name() != "headless":
		_name_tag = Label3D.new()
		_name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_name_tag.font = UITheme.font(700)
		_name_tag.font_size = 44
		_name_tag.pixel_size = 0.004
		_name_tag.outline_size = 12
		_name_tag.outline_modulate = Color(0.1, 0.08, 0.12, 0.9)
		_name_tag.modulate = color.lightened(0.55)
		# Well clear of the figure's hard hat.
		_name_tag.position = Vector3(0, PlayerModel.height_of(color) + 0.3, 0)
		_name_tag.text = display_name
		add_child(_name_tag)
	if is_local():
		_camera_rig = CameraRig.new()
		_camera_rig.target = self
		add_child(_camera_rig)
		_camera_rig.top_level = true
		if _camera_rig.first_person:
			_hide_own_body()
			if StationKit.visual():
				_fp_legs = FirstPersonLegs.new()
				_fp_legs.player = self
				add_child(_fp_legs)
		if DisplayServer.get_name() != "headless":
			var highlight := TargetHighlight.new()
			highlight.name = &"TargetHighlight"
			highlight.player = self
			add_child(highlight)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--hold="):
				_debug_hold(arg.trim_prefix("--hold="))
			if arg.begins_with("--at="):
				_debug_at(arg.trim_prefix("--at="))


## Art checks: `--at=x,z` stands the player there.
func _debug_at(spot: String) -> void:
	var parts := spot.split(",")
	if parts.size() < 2:
		return
	await get_tree().create_timer(0.6).timeout
	_do_teleport(Vector3(parts[0].to_float(), 0.1, parts[1].to_float()))


## Art checks: `--hold=<kind>` puts the first thing of that kind into the hands.
func _debug_hold(kind: String) -> void:
	await get_tree().create_timer(1.0).timeout
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null or world.entities == null:
		return
	for node in world.entities.get_children():
		var item := node as Item
		if item and String(item.kind) == kind:
			item.global_position = _hand_target()
			grab(item)
			return


@rpc("authority", "call_remote", "unreliable")
func _name_sync(n: String) -> void:
	display_name = n.strip_edges().substr(0, 16)
	if _name_tag:
		_name_tag.text = display_name


## First person: the local worker's meshes move to a layer the own lens
## skips. Gear is added later, so this repeats now and then.
func _hide_own_body() -> void:
	while is_inside_tree() and _camera_rig and _camera_rig.first_person:
		for mi in _model.find_children("*", "GeometryInstance3D", true, false):
			(mi as GeometryInstance3D).layers = CameraRig.SELF_LAYER
		await get_tree().create_timer(1.0).timeout


func is_local() -> bool:
	return not Network.is_online() or is_multiplayer_authority()


func _physics_process(delta: float) -> void:
	if vehicle != null:
		_ride(delta)
		return
	if is_local():
		_read_input()
		_move(delta)
		_broadcast_state(delta)
		# The name goes out now and then, so late joiners get it too.
		_name_accum += delta
		if _name_accum > 4.0 and Network.is_online():
			_name_accum = 0.0
			_name_sync.rpc(display_name)
	else:
		_follow_network(delta)
	if held:
		_hold(delta)
		if using and Network.is_sim_authority() and held.has_method("use_tick"):
			held.use_tick(self, delta)
	elif using and Network.is_sim_authority() and is_instance_valid(_station) and _station.has_method("interact_tick"):
		# Holding F at a station that wants it held (ladle handwheel).
		if nearest_interactable() == _station:
			_station.interact_tick(self, delta)
	_update_carry_exception()
	_update_grips()
	_model.working = working
	_model.animate(delta, velocity, is_on_floor(), holding, _hand_target())
	_update_hold_sounds(delta)


## In the car: the worker sits in the seat on every peer (the car is where it is everywhere),
## the one at home drives it or gets out.
func _ride(delta: float) -> void:
	if not is_instance_valid(vehicle):
		vehicle = null
		leave_car(global_position + Vector3(0, 0.3, 0))
		return
	global_transform = vehicle.seat_transform(seat, _model.hips_height())
	facing = global_rotation.y
	velocity = vehicle.linear_velocity if not vehicle.freeze else vehicle._goal_v
	if is_local():
		_drive_input(delta)
		_broadcast_state(delta)
	working = false
	_model.working = false
	_model.animate(delta, Vector3.ZERO, true, false, global_position)


func _drive_input(delta: float) -> void:
	var at_wheel := seat == 0 and vehicle.sim_peer == (multiplayer.get_unique_id() if Network.is_online() else 1)
	if ui_locked:
		if at_wheel:
			vehicle.gas = 0.0
			vehicle.steer_in = 0.0
			vehicle.hand = true
		return
	if at_wheel:
		vehicle.gas = Input.get_axis(&"move_back", &"move_forward")
		vehicle.steer_in = Input.get_axis(&"move_right", &"move_left")
		vehicle.hand = Input.is_action_pressed(&"jump")
		# Seen from behind, the view swings round behind the car once it gets going.
		if _camera_rig and not _camera_rig.first_person and vehicle.linear_velocity.length() > 2.5:
			var nose := vehicle.global_transform.basis.z
			var behind := atan2(nose.x, nose.z) - PI
			_camera_rig.yaw = lerp_angle(_camera_rig.yaw, behind, 1.0 - exp(-1.2 * delta))
	if Input.is_action_just_pressed(&"interact"):
		_request(&"use_start")


## Every peer: the worker takes seat `index` of `car` (OwnCar decides on the host).
func enter_car(car: OwnCar, index: int) -> void:
	release()
	if vehicle and vehicle != car:
		leave_car(global_position)
	vehicle = car
	seat = index
	# (The [F] that got him in is never let go of in here.)
	using = false
	_station = null
	_snapshots.clear()
	if _layer_before == 0:
		_layer_before = collision_layer
	collision_layer = 0
	add_collision_exception_with(car)
	car.add_collision_exception_with(self)
	velocity = Vector3.ZERO
	var pose := car.seat_pose(index, _model.hips_height())
	_model.seat_feet = pose[0]
	_model.seat_hands.assign(pose[1])
	_model.seated = true
	global_transform = car.seat_transform(index, _model.hips_height())
	reset_physics_interpolation()


## Every peer: out of the car, standing at `at`.
func leave_car(at: Vector3) -> void:
	var car := vehicle
	vehicle = null
	seat = -1
	using = false
	_station = null
	_snapshots.clear()
	_model.seated = false
	rotation = Vector3(0, facing, 0)
	_do_teleport(at)
	# The physics would take the jump from the seat to the door for a shove at that speed: the
	# worker becomes solid again only once he stands outside.
	await get_tree().create_timer(0.25, false, true).timeout
	if not is_instance_valid(self) or not is_inside_tree() or vehicle != null:
		return
	if _layer_before != 0:
		collision_layer = _layer_before
		_layer_before = 0
	if is_instance_valid(car):
		remove_collision_exception_with(car)
		car.remove_collision_exception_with(self)


func seat_of_any() -> int:
	return seat if vehicle else -1


## The carried thing sits close to the body: the two must not shove each
## other about. Checked on every peer (each simulates its own worker).
func _update_carry_exception() -> void:
	var item := (held_item() if holding else null) as PhysicsBody3D
	if item == _carry_exception:
		return
	if is_instance_valid(_carry_exception):
		remove_collision_exception_with(_carry_exception)
		_carry_exception.remove_collision_exception_with(self)
	_carry_exception = item
	if item:
		add_collision_exception_with(item)
		item.add_collision_exception_with(self)


## Hands go onto the handles of things that have them (crucible), on every peer.
func _update_grips() -> void:
	var grips: Array[Vector3] = []
	var item := held_item() if holding else null
	if item and item.has_method("grip_points"):
		grips = item.grip_points()
	_model.grips = grips
	_model.grips_on_handle = item is Hammer


func _read_input() -> void:
	if ui_locked:
		input_dir = Vector2.ZERO
		wants_sprint = false
		working = false
		return
	input_dir = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	wants_sprint = Input.is_action_pressed(&"sprint")
	if Input.is_action_just_pressed(&"jump"):
		_jump_wish = 0.0
	if _jump_wish < JUMP_BUFFER and _since_floor < COYOTE_TIME and velocity.y <= 0.01:
		velocity.y = JUMP_VELOCITY * _load_factor()
		_jump_wish = 1.0
		_since_floor = 1.0
		_model.squash(0.75)
	if Input.is_action_just_pressed(&"grab"):
		_request(&"release" if holding else &"grab")
	if Input.is_action_just_pressed(&"throw") and holding:
		_request(&"throw")
	if Input.is_action_just_pressed(&"interact"):
		_request(&"use_start")
	if Input.is_action_just_released(&"interact"):
		_request(&"use_end")
	working = not holding and Input.is_action_pressed(&"interact") and nearest_interactable() != null


func _move(delta: float) -> void:
	_jump_wish += delta
	if is_on_floor():
		_since_floor = 0.0
	else:
		_since_floor += delta
		var pull := FALL_GRAVITY
		if velocity.y > 0.0:
			pull = RISE_GRAVITY if Input.is_action_pressed(&"jump") or ui_locked else CUT_GRAVITY
		# A short float at the top of the arc reads as a jump, not a hop.
		if absf(velocity.y) < 0.9:
			pull = minf(pull, APEX_GRAVITY)
		velocity.y -= _gravity * pull * delta
	var yaw := _camera_rig.yaw if _camera_rig else 0.0
	var dir := Vector3(input_dir.x, 0, input_dir.y).rotated(Vector3.UP, yaw)
	var speed := (SPRINT_SPEED if wants_sprint and not holding else WALK_SPEED) * _load_factor() * CrewBoost.walk(get_tree())
	var target := dir * speed
	var accel := ACCEL if is_on_floor() else AIR_ACCEL
	var horizontal := Vector3(velocity.x, 0, velocity.z).move_toward(target, accel * speed * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if _camera_rig and _camera_rig.first_person:
		# The body looks where the eyes look: hands, held things and the
		# station in front all follow the view.
		facing = _camera_rig.yaw + PI
		aims = true
		look_pitch = _camera_rig.pitch
	elif dir.length_squared() > 0.01:
		facing = lerp_angle(facing, atan2(dir.x, dir.z), 1.0 - exp(-12.0 * delta))
	rotation.y = facing
	var was_airborne := not is_on_floor()
	move_and_slide()
	if was_airborne and is_on_floor():
		_model.squash(1.25)
	_push_bodies()


## Heavier loads slow the worker down.
func _load_factor() -> float:
	if not held:
		return 0.8 if holding else 1.0
	var share := held.mass * _gravity / strength
	return clampf(1.0 - share * 0.35, 0.45, 1.0)


## CharacterBody3D does not push rigid bodies on its own; nudge what we walk into.
func _push_bodies() -> void:
	if not Network.is_sim_authority():
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var body := c.get_collider() as RigidBody3D
		if body and body != held:
			var push := -c.get_normal()
			push.y = 0
			body.apply_impulse(push * 0.6 * minf(velocity.length(), 4.0) * 0.1, c.get_position() - body.global_position)


## Eye position and view direction of an aiming (first-person) worker.
func eye_position() -> Vector3:
	return global_position + Vector3(0, CameraRig.EYE_HEIGHT, 0)


func look_direction() -> Vector3:
	return (global_transform.basis.z * cos(look_pitch) + Vector3.UP * sin(look_pitch)).normalized()


## Where the held object's grab point is pulled to. Items may set their own carry
## pose with `carry_offset(player) -> Vector2(distance, height)` (the crucible is
## held low at the hips); everything else floats at HOLD_DISTANCE / HOLD_HEIGHT.
func _hand_target() -> Vector3:
	var carry := Vector2(HOLD_DISTANCE, HOLD_HEIGHT)
	var item := held_item()
	if item and item.has_method("carry_offset"):
		carry = item.carry_offset(self)
	elif aims:
		# Held in front of the eyes, a little below the line of sight.
		# Never closer than arm's length or below the knees, so the load
		# cannot get under the carrier's own feet.
		var p := clampf(look_pitch, -0.95, 0.6)
		var height := clampf(CameraRig.EYE_HEIGHT - 0.36 + sin(p) * 0.8, 0.55, 2.0)
		var reach := maxf(cos(p) * 0.8, 0.72)
		return global_position + Vector3(0, height, 0) + global_transform.basis.z * reach
	return global_position + Vector3(0, carry.y, 0) + global_transform.basis.z * carry.x


## The object this worker carries, on every peer: the host knows `held`, other
## peers look it up by its replicated name.
func held_item() -> Node3D:
	if held:
		return held
	if not holding or held_name.is_empty():
		return null
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null or world.entities == null:
		return null
	return world.entities.get_node_or_null(held_name) as Node3D


func try_grab() -> void:
	var best := grab_candidate()
	if best == null:
		# A conveyor item under the hands (taking it off the belt spawns its body).
		var world := get_tree().get_first_node_in_group(&"world") as GameWorld
		if world and world.factory:
			best = world.factory.pick_item(_hand_target())
	if best:
		grab(best)


## The loose body a grab would take right now: the one nearest the hands in a
## sphere in front of the worker. No side effects, works on every peer (the
## local TargetHighlight outlines it); clients keep replicated bodies frozen,
## so only the simulating peer skips frozen ones.
func grab_candidate() -> RigidBody3D:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = GRAB_RANGE * 0.6
	query.shape = sphere
	var centre := global_position + Vector3(0, 0.9, 0) + global_transform.basis.z * 0.9
	if aims:
		centre = eye_position() + look_direction() * 1.15
		sphere.radius = GRAB_RANGE * 0.7
	query.transform = Transform3D(Basis(), centre)
	query.exclude = [get_rid()]
	var sim := Network.is_sim_authority()
	var best: RigidBody3D = null
	var best_dist := INF
	var eye := eye_position()
	var look := look_direction()
	for hit in space.intersect_shape(query, 32):
		var body := hit.collider as RigidBody3D
		if body == null or (body.freeze and sim):
			continue
		var d := body.global_position.distance_to(_hand_target())
		if aims:
			# The thing closest to the line of sight wins, not the one nearest a point.
			var to := _aim_point(body) - eye
			d = look.angle_to(to) + to.length() * 0.06
		if d < best_dist:
			best_dist = d
			best = body
	return best


func grab(body: RigidBody3D) -> void:
	held = body
	if body.has_method("hold_point"):
		# Tools are held by their grip.
		held_local_point = body.hold_point()
	else:
		# Grab at the point on the body closest to our hand so big objects can be held by an edge.
		var closest := _closest_point_on_body(body, _hand_target())
		held_local_point = body.to_local(closest)
	body.sleeping = false
	_set_holding(true, body.name)
	if body.has_method("on_grabbed"):
		body.on_grabbed(self)


func release() -> void:
	var body := held
	if held and held.has_method("on_released"):
		held.on_released(self)
	held = null
	_set_holding(false, "")
	if is_instance_valid(body):
		_toss_into_target(body)


## A furnace, sales bin or the like in front of the worker that takes `body`.
func toss_target(body: Node3D) -> Node3D:
	if body == null:
		return null
	var best: Node3D = null
	var best_d := TOSS_RANGE
	for node in get_tree().get_nodes_in_group(&"toss_targets"):
		var t := node as Node3D
		if not t.toss_accepts(body):
			continue
		var to: Vector3 = t.toss_point() - global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and (d < 0.9 or global_transform.basis.z.dot(to.normalized()) > 0.35):
			best_d = d
			best = t
	return best


## Sends a just released `body` on an arc into the target in front, if any:
## nobody should have to aim a lump of scrap through a furnace mouth.
func _toss_into_target(body: RigidBody3D) -> bool:
	var target := toss_target(body)
	if target == null:
		return false
	if target.has_method("toss_place") and target.toss_place(body):
		return true
	var to: Vector3 = target.toss_point() - body.global_position
	var t := clampf(Vector2(to.x, to.z).length() / 4.5, 0.32, 0.6)
	body.linear_velocity = to / t + Vector3.UP * 0.5 * _gravity * t
	body.angular_velocity = Vector3.ZERO
	return true


func throw() -> void:
	var body := held
	if body == null:
		return
	var aimed := toss_target(body) != null
	release()
	if aimed:
		return
	var dir := look_direction() + Vector3(0, 0.35, 0) if aims else global_transform.basis.z + Vector3(0, 0.45, 0)
	body.linear_velocity = velocity
	body.apply_central_impulse(dir.normalized() * THROW_IMPULSE * minf(body.mass, 3.0))


## Spring-damper pull from the grab point towards the hand, capped by arm strength.
## Several players holding one object simply add their forces.
func _hold(delta: float) -> void:
	if not is_instance_valid(held):
		held = null
		return
	var point := held.to_global(held_local_point)
	var to_target := _hand_target() - point
	if to_target.length() > 2.6:
		release()
		return
	var offset := point - held.global_position
	if held.mass <= TIGHT_HOLD_MASS and _holders(held) <= 1.0:
		# One worker, one handy thing: it sits in the hands instead of dangling
		# on a spring. Still a body, so it stops at walls and tables.
		held.linear_velocity = velocity + (to_target * 18.0).limit_length(9.0)
		held.angular_velocity *= 1.0 - minf(1.0, 12.0 * delta)
		return
	var point_vel := held.linear_velocity + held.angular_velocity.cross(offset)
	var rel_vel := point_vel - velocity
	var force := to_target * 420.0 * held.mass - rel_vel * 38.0 * held.mass
	force += Vector3.UP * held.mass * _gravity / maxf(1.0, _holders(held))
	# Lifting and steering draw on separate budgets so sideways tugging
	# between two carriers does not eat the strength needed to hold the load up.
	var lift := clampf(force.y, -strength, strength)
	var steer := Vector3(force.x, 0, force.z).limit_length(strength * 0.7)
	held.apply_force(steer + Vector3.UP * lift, offset)
	held.angular_velocity *= 1.0 - minf(1.0, 6.0 * delta)


func _holders(body: RigidBody3D) -> float:
	var n := 0
	for p in get_tree().get_nodes_in_group(&"players"):
		if p.held == body:
			n += 1
	return float(n)


func _closest_point_on_body(body: RigidBody3D, world_point: Vector3) -> Vector3:
	for child in body.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			var half: Vector3 = child.shape.size * 0.5
			var local := (child as CollisionShape3D).global_transform.affine_inverse() * world_point
			return child.global_transform * local.clamp(-half, half)
	return body.global_position


func _enter_tree() -> void:
	add_to_group(&"players")


## Closest station in reach that accepts `interact(player)`. Works on every peer
## so the local HUD can show a hint.
func nearest_interactable() -> Node3D:
	var best: Node3D = null
	var best_d := INTERACT_RANGE
	var probe := global_position + Vector3(0, 0.9, 0) + global_transform.basis.z * 0.6
	if aims:
		probe = eye_position() + look_direction() * 1.2
	var eye := eye_position()
	var look := look_direction()
	for node in get_tree().get_nodes_in_group(&"interactable"):
		var n := node as Node3D
		var point: Vector3 = n.interact_point() if n.has_method("interact_point") else n.global_position
		if n.has_method("interact_point_for"):
			# Big things (the scrap mountain) are worked wherever one stands at them.
			point = n.interact_point_for(self)
		var d := probe.distance_to(point)
		if aims:
			# In reach as before, or looked at from a bit further away; among
			# several, the one nearest the line of sight.
			var to := point - eye
			var angle := look.angle_to(to)
			if d >= INTERACT_RANGE and not (to.length() < INTERACT_RANGE + 0.7 and angle < 0.4):
				continue
			d = minf(angle * 1.6 + to.length() * 0.05, INTERACT_RANGE - 0.001)
		if d < best_d:
			best_d = d
			best = n
	return best


## Where to look to mean `body`: its middle (the origin of many things is their base).
func _aim_point(body: RigidBody3D) -> Vector3:
	for child in body.get_children():
		if child is CollisionShape3D:
			return (child as CollisionShape3D).global_position
	return body.global_position


## Moves the worker (e.g. respawn). Movement is owned by the controlling
## peer, so the host forwards the request there.
func teleport(pos: Vector3) -> void:
	release()
	if is_local():
		_do_teleport(pos)
	else:
		_teleport_remote.rpc_id(peer_id, pos)


@rpc("any_peer", "call_remote", "reliable")
func _teleport_remote(pos: Vector3) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		_do_teleport(pos)


func _do_teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_net_target = pos
	reset_physics_interpolation()
	_model.squash(1.4)


## Hint text for the local HUD, e.g. "[F] Gießen".
func current_hint() -> String:
	if vehicle:
		return vehicle.hint(self)
	if holding:
		var world := get_tree().get_first_node_in_group(&"world") as GameWorld
		return world.held_hint(self) if world else ""
	var target := nearest_interactable()
	if target and target.has_method("hint"):
		return target.hint(self)
	return ""


# --- Networking -------------------------------------------------------------

## Grab/release/throw run on the simulating peer; clients ask the host.
## The body animation starts right away on the acting peer and is mirrored to the others.
func _request(action: StringName) -> void:
	_show_action(_action_anim(action))
	if Network.is_sim_authority():
		_perform(action)
	else:
		_srv_request.rpc_id(1, action)


## One-shot body animation for a request (PlayerModel.ACTIONS), or "" for none.
## Evaluated before the request runs, while `holding` still says what is in hand.
func _action_anim(action: StringName) -> StringName:
	if vehicle:
		return &""
	match action:
		&"grab":
			return &"pickup"
		&"throw":
			return &"throw" if holding else &""
		&"use_start":
			var item := held_item() if holding else null
			if item:
				return &"hammer" if item is Hammer else &""
			var target := nearest_interactable()
			if target is Furnace:
				return &"kick"
			if target is MoldBox and (target as MoldBox).state == MoldBox.State.PATTERNED:
				return &"ram"
			if target:
				return &"interact"
	return &""


func _show_action(anim: StringName) -> void:
	if anim.is_empty():
		return
	_play_action(anim)
	if Network.is_online():
		_action_remote.rpc(anim)


@rpc("authority", "call_remote", "unreliable")
func _action_remote(anim: StringName) -> void:
	_play_action(anim)


func _play_action(anim: StringName) -> void:
	_model.play_action(anim)
	if anim == &"throw":
		_since_throw = 0.0
		Sfx.play(&"throw_whoosh", _hand_target(), -6.0, 0.1)


## Grab, drop and throw sounds on every peer, from the replicated `holding`
## flag: a grab thumps, a release thuds unless it was a throw (whoosh, played
## with the throw animation), which may arrive a moment after the release.
func _update_hold_sounds(delta: float) -> void:
	_since_throw += delta
	if holding != _was_holding:
		_was_holding = holding
		if holding:
			Sfx.play(&"pickup", _hand_target(), -8.0)
			_drop_pending = -1.0
		elif _since_throw > 0.3:
			_drop_pending = 0.15
	if _drop_pending >= 0.0:
		_drop_pending -= delta
		if _since_throw < 0.45:
			_drop_pending = -1.0
		elif _drop_pending < 0.0:
			Sfx.play(&"drop_thud", _hand_target(), -14.0)


## A boot hits the ground: crunchy grass on the lawn, a duller thump on the
## worn dirt and sand of the work area (read from the yard's ground mask).
func _on_footstep(_foot: int) -> void:
	if _yard == null:
		var world := get_tree().get_first_node_in_group(&"world")
		_yard = world.get_node_or_null(^"YardSet") as YardSet if world else null
	var dirt := 1.0
	if _yard and _yard.layout:
		var zones := _yard.layout.zones_at(Vector2(global_position.x, global_position.z))
		dirt = maxf(zones.r, zones.a)
	if _yard == null:
		# Halls: boots on concrete.
		Sfx.play(&"step_concrete", global_position, STEP_DB_DIRT + 6.0, STEP_PITCH)
	elif dirt > 0.5:
		Sfx.play(&"step_dirt", global_position, STEP_DB_DIRT, STEP_PITCH)
	else:
		Sfx.play(&"step_grass", global_position, STEP_DB_GRASS, STEP_PITCH)


@rpc("any_peer", "call_remote", "reliable")
func _srv_request(action: StringName) -> void:
	if multiplayer.get_remote_sender_id() != peer_id:
		return
	_perform(action)


func _perform(action: StringName) -> void:
	match action:
		&"grab":
			if not held:
				try_grab()
		&"release":
			release()
		&"throw":
			throw()
		&"use_start":
			if vehicle:
				vehicle.leave(self)
				return
			using = true
			if held and held.has_method("use_start"):
				held.use_start(self)
			elif held and toss_target(held):
				release()
			elif not held:
				var target := nearest_interactable()
				_station = target
				if target:
					target.interact(self)
		&"use_end":
			using = false
			_station = null
			if held and held.has_method("use_end"):
				held.use_end(self)


func _set_holding(value: bool, item_name: String) -> void:
	holding = value
	held_name = item_name
	if Network.is_online() and multiplayer.is_server() and peer_id in multiplayer.get_peers():
		_set_holding_remote.rpc_id(peer_id, value, item_name)


## Sent by the host; the node's authority is the owning client, so allow any peer
## and check the sender instead.
@rpc("any_peer", "call_remote", "reliable")
func _set_holding_remote(value: bool, item_name: String) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		holding = value
		held_name = item_name


func _broadcast_state(delta: float) -> void:
	if not Network.is_online():
		return
	_net_accum += delta
	if _net_accum < 1.0 / NET_RATE:
		return
	_net_accum = 0.0
	_state.rpc(global_position, facing, velocity, holding, held_name, aims, look_pitch, working)


@rpc("authority", "call_remote", "unreliable_ordered")
func _state(pos: Vector3, yaw: float, vel: Vector3, is_holding: bool, item_name: String, aiming: bool, pitch: float, at_work: bool) -> void:
	_net_target = pos
	aims = aiming
	look_pitch = pitch
	working = at_work
	if not _snapshots.is_empty() and (_snapshots[-1][1] as Vector3).distance_to(pos) > 3.0:
		# Teleport or respawn: jump there instead of flying across the yard.
		_snapshots.clear()
	_snapshots.append([_snapshot_time(), pos, yaw, vel])
	if _snapshots.size() > SNAPSHOT_CAP:
		_snapshots.pop_front()
	if multiplayer.get_unique_id() != 1:
		holding = is_holding
		held_name = item_name


## Local timestamp for a snapshot arriving now. The sender ticks at a steady
## NET_RATE, so arrival jitter is filtered out: each snapshot is placed one
## (or, after a lost packet, several) send intervals after the previous one,
## drifting only slowly towards the real arrival time.
func _snapshot_time() -> float:
	var now := Time.get_ticks_usec() / 1000000.0
	if _snapshots.is_empty():
		return now
	var last: float = _snapshots[-1][0]
	var interval := 1.0 / NET_RATE
	var steps := maxf(1.0, roundf((now - last) / interval))
	var expected := last + steps * interval
	if absf(now - expected) > 0.25:
		# A stall or a clock jump: start over from real time.
		return now
	return maxf(expected + (now - expected) * 0.1, last + 0.001)


## Interpolated [position, yaw, velocity] of the remote worker at the delayed
## render time, extrapolated briefly past the newest snapshot; empty if none.
func _sample_snapshots() -> Array:
	if _snapshots.is_empty():
		return []
	var delay := HOST_INTERP_DELAY if multiplayer.is_server() else INTERP_DELAY
	var t := Time.get_ticks_usec() / 1000000.0 - delay
	var newest: Array = _snapshots[-1]
	if t >= newest[0]:
		var ahead := minf(t - float(newest[0]), MAX_EXTRAPOLATION)
		return [newest[1] + newest[3] * ahead, newest[2], newest[3]]
	# Drop snapshots that are no longer needed (keep the pair around t).
	while _snapshots.size() > 2 and float(_snapshots[1][0]) <= t:
		_snapshots.pop_front()
	var a: Array = _snapshots[0]
	if t <= a[0] or _snapshots.size() < 2:
		return [a[1], a[2], a[3]]
	var b: Array = _snapshots[1]
	var k := clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
	return [(a[1] as Vector3).lerp(b[1], k), lerp_angle(a[2], b[2], k), (a[3] as Vector3).lerp(b[3], k)]


## Remote workers follow their interpolated snapshot path with move_and_slide
## so they still collide with (and on the host, push) physics objects.
func _follow_network(delta: float) -> void:
	var sample := _sample_snapshots()
	if sample.is_empty():
		return
	var target: Vector3 = sample[0]
	facing = sample[1]
	var to_target := target - global_position
	if to_target.length() > 3.0:
		global_position = target
		rotation.y = facing
		reset_physics_interpolation()
		return
	velocity = to_target / maxf(delta, 0.001)
	move_and_slide()
	_push_bodies()
	# Animation reads the sender's velocity, not the catch-up step.
	velocity = sample[2]
	rotation.y = facing
