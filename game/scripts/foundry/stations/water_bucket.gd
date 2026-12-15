class_name WaterBucket
extends Item
## Galvanised bucket. Scoop it full at the quench trough, carry it to a mold
## and tip it out (use button): a cooling mold is ready at once, but its
## castings may crack (MoldBox.quench). Host simulates, peers mirror `full`.

const MODEL := "res://assets/models/machinery/water_bucket.glb"
const RADIUS := 0.17
const HEIGHT := 0.3
## Carried by the bail at the hip, a little in front.
const CARRY_OFFSET := Vector2(0.5, 0.42)
## How far from a mold's rim the water still reaches it.
const REACH := 1.0

var full := false
var _water: MeshInstance3D
var _water_mat: ShaderMaterial
var _tip := 0.0
var _pivot: Node3D
var _bail: Node3D
var _bail_speed := 0.0
## The water surface sloshes: tilt (x, z) and its speed, driven by how the bucket is carried.
var _slosh := Vector2.ZERO
var _slosh_speed := Vector2.ZERO
var _last_vel := Vector3.ZERO
var _prev_pos := Vector3.ZERO


static func create_bucket(data: Dictionary) -> WaterBucket:
	var b := WaterBucket.new()
	b.kind = &"bucket"
	b.mass = 3.0
	b.position = data.pos
	b.full = data.get("full", false)
	b.axis_lock_angular_x = true
	b.axis_lock_angular_z = true
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = RADIUS
	cyl.height = HEIGHT
	shape.shape = cyl
	shape.position.y = HEIGHT * 0.5
	b.add_child(shape)
	return b


func _ready() -> void:
	add_to_group(&"buckets")
	_prev_pos = global_position
	_pivot = Node3D.new()
	add_child(_pivot)
	if not StationKit.visual():
		return
	# Shapes from tools/blender/buckets.py: the scrap bucket's build, smaller, cleaner, with scale inside.
	var model := StationModel.parts(MODEL)
	# The same galvanised sheet as the scrap bucket (its own steel read as rusty in the hall light).
	var steel := MachineArt.galv_mat()
	StationModel.add(_pivot, model, "bucket_shell", steel)
	StationModel.add(_pivot, model, "bucket_lime", StationKit.clay("bucket_lime", {body_color = Color("#cfc8b6"), glaze = 0.0,
		cracks = 0.2, soot = 0.0, roughness_base = 0.85, drip_amount = 0.0}), false, false)
	_bail = Node3D.new()
	_bail.position = StationModel.pivot(model, "bucket_bail")
	_bail.rotation.x = ScrapBucket.BAIL_REST
	_pivot.add_child(_bail)
	StationModel.add(_bail, model, "bucket_bail", steel, true)
	StationModel.add(_bail, model, "bucket_grip", StationKit.wood("bucket_grip", {base_color = Color("#8c6a48"),
		grain_color = Color("#5c432c"), weathering = 0.3}), true)
	_water = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS - 0.012
	disc.bottom_radius = RADIUS - 0.012
	disc.height = 0.01
	disc.radial_segments = 28
	_water.mesh = disc
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/fx_water.gdshader")
	_water.material_override = _water_mat
	_water.position.y = HEIGHT - 0.07
	_pivot.add_child(_water)
	_update_visual()


func carry_offset(_player: Node) -> Vector2:
	return CARRY_OFFSET


func held_hint(player: Node) -> String:
	if not full:
		return "[F] Wasser schöpfen" if _trough_near(player) else "Leer – am Wassertrog füllen"
	var mold := _mold_ahead(player)
	if mold == null:
		var pit := BellPit.near_worker(get_tree(), player as Node3D, REACH)
		if pit and pit.state == BellPit.State.COOLING:
			return "[F] Glocke abschrecken?!  Sie springt garantiert."
	if mold and mold.state == MoldBox.State.COOLING:
		return "[F] Abschrecken – sofort fertig, aber Rissgefahr (%d %%)" % roundi(mold.quench_risk() * 100)
	if mold and mold.state == MoldBox.State.FILLING:
		return "[F] Wasser aufs flüssige Metall?!  (Dampfexplosion)"
	return "[F] Ausschütten"


func use_start(player: Node) -> void:
	if not Network.is_sim_authority():
		return
	if not full:
		if _trough_near(player):
			_set_full(true)
			_fx_all(&"fill")
		return
	_set_full(false)
	var mold := _mold_ahead(player)
	var pit := BellPit.near_worker(get_tree(), player as Node3D, REACH) if mold == null else null
	_fx_all(&"tip")
	if mold:
		mold.quench()
	elif pit and pit.state == BellPit.State.COOLING:
		pit.quench()
	else:
		var ahead := (player as Node3D).global_position + (player as Node3D).global_transform.basis.z * 0.9
		_splash_at(ahead)


func _splash_at(pos: Vector3) -> void:
	# Hot castings on the floor hiss when they get the water.
	for node in get_tree().get_nodes_in_group(&"castings"):
		var piece := node as CastPiece
		if piece and piece.global_position.distance_to(pos) < 0.9:
			piece.quench_all()
	_fx_all(&"splash", pos)


func _trough_near(player: Node) -> bool:
	for node in get_tree().get_nodes_in_group(&"quench_troughs"):
		if (node as QuenchTrough).distance_to((player as Node3D).global_position) < QuenchTrough.REACH:
			return true
	return false


func _mold_ahead(player: Node) -> MoldBox:
	return MoldBox.near_worker(get_tree(), player as Node3D, REACH)


func _set_full(value: bool) -> void:
	full = value
	_update_visual()
	if Network.is_online() and multiplayer.is_server():
		_sync_full.rpc(value)


@rpc("authority", "call_remote", "reliable")
func _sync_full(value: bool) -> void:
	full = value
	_update_visual()


func _update_visual() -> void:
	if _water:
		_water.visible = full


func _fx_all(kind: StringName, pos := Vector3.INF) -> void:
	var at := global_position + Vector3(0, HEIGHT, 0) if pos == Vector3.INF else pos
	_fx(kind, at)
	if Network.is_online() and multiplayer.is_server():
		_fx_remote.rpc(kind, at)


@rpc("authority", "call_remote", "unreliable")
func _fx_remote(kind: StringName, pos: Vector3) -> void:
	_fx(kind, pos)


func _fx(kind: StringName, pos: Vector3) -> void:
	match kind:
		&"fill":
			Sfx.play(&"bucket_fill", pos, -4.0)
		&"tip":
			_tip = 1.0
			Sfx.play(&"water_splash", pos, -2.0)
			if StationKit.visual():
				# Over the front rim as the bucket tips (it tips about x, rim forward).
				var fwd := global_transform.basis.z
				FoundryFX.water_spill(get_parent(), global_position + Vector3(0, HEIGHT * 0.9, 0) + fwd * RADIUS, fwd + Vector3.UP * 0.2)
		&"splash":
			FoundryFX.steam_puff(get_parent(), pos, 0.4)
			Sfx.play(&"water_splash", pos, -4.0)


func _physics_process(delta: float) -> void:
	# A quick tip forward and back when emptied.
	_tip = move_toward(_tip, 0.0, delta * 2.2)
	if _pivot:
		_pivot.rotation.x = sin(_tip * PI) * 1.1
	_carry_motion(delta)


## Visual only: the bail stands while carried and tips over against the wall when put down; the water
## lags behind when the bucket speeds up, turns or stops, and settles (a damped spring per axis, in the
## bucket's own frame, a few degrees at most).
func _carry_motion(delta: float) -> void:
	if _bail:
		var target := 0.0 if is_held() else ScrapBucket.BAIL_REST
		var dt := minf(delta, 0.05)
		_bail_speed += ((target - _bail.rotation.x) * 60.0 - _bail_speed * 7.0) * dt
		_bail.rotation.x += _bail_speed * dt
		# It comes to rest against the wall: a stop it bounces off, not one it goes through.
		if _bail.rotation.x > ScrapBucket.BAIL_REST:
			_bail.rotation.x = ScrapBucket.BAIL_REST
			_bail_speed = -0.3 * _bail_speed
		elif _bail.rotation.x < -0.3:
			_bail.rotation.x = -0.3
			_bail_speed = -0.3 * _bail_speed
	if _water == null or not full:
		_slosh = Vector2.ZERO
		_slosh_speed = Vector2.ZERO
		# (Keep the motion current, so filling it does not read as a jump.)
		_prev_pos = global_position
		_last_vel = linear_velocity
		return
	var vel := linear_velocity
	if is_held():
		# A carried body is moved by its carrier; read its motion from the position instead.
		vel = (global_position - _prev_pos) / maxf(delta, 1e-4)
	_prev_pos = global_position
	var acc := global_transform.basis.inverse() * ((vel - _last_vel) / maxf(delta, 1e-4))
	_last_vel = vel
	# The surface leans against the acceleration (about atan(a / g), a little less), with some overshoot.
	var push := Vector2(acc.z, -acc.x) / 9.8 * 0.7
	_slosh_speed += ((push - _slosh) * 120.0 - _slosh_speed * 9.0) * minf(delta, 0.05)
	_slosh += _slosh_speed * minf(delta, 0.05)
	_slosh = _slosh.limit_length(0.12)
	_water.rotation = Vector3(_slosh.x, 0.0, _slosh.y)
