class_name RestoreBench
extends Node3D
## The restoration bench in the back of the scrap hall (stage U24): a find out of the heap is worked up
## here into a piece people pay well for at the stall (FoundryRules.RESTORE and FINE). It is laid on the
## turntable (thrown on, or [F] with it in the hands). Holding [F] at the bench works the next step on
## the side that faces the worker, at the height the worker looks at, while the turntable brings every
## side round:
##   clean   the wire brush takes grime and rust off where it goes (a ragged edge, pits last);
##   dents   the planishing hammer taps out the dark hollows (look at one; three taps each);
##   polish  the piece is held to the cloth wheel of the bench polisher and goes from dull to a mirror.
## What is worked is painted into a mask around the piece (RestorePiece shader). When a step is done
## the next begins; after the last the find becomes its fine kind, in its place. A piece can be taken
## off (grab it) and laid on again: it keeps the work done on it (host, in the item's meta), not in a
## save file. On the bench it floats without gravity, held in place, so it can be grabbed at any time.
## The host owns the work; every peer paints the same strokes (sent in batches) and the piece's
## transform comes with the other bodies (PhysicsSync).

const GROUP := &"restore_benches"
const UPGRADE := &"restore_bench"
const SIZE := Vector3(1.9, 0.9, 0.8)
const MODEL := "res://assets/models/machinery/restore_bench.glb"
const SHADER := "res://scripts/foundry/visuals/shaders/restore_piece.gdshader"
## The turntable's plate, its top in the middle (restore_bench.py: TURN), and the right cloth wheel's
## axis (POLISH + the spindle and the wheel) with its radius.
const TURN := Vector3(0.05, 1.005, 0.06)
const WHEEL := Vector3(-0.42, 1.06, -0.12)
const WHEEL_R := 0.075
const USE_RANGE := 2.2
## The turntable's speed while somebody works (rad/s).
const SPIN := 0.9
## The mask around the piece (u: angle, v: height), and how much one second of work puts in at the
## middle of the tool (falls off to its edge).
const MASK_W := 64
const MASK_H := 32
const RATE := {&"clean": 2.6, &"polish": 3.2}
## The tool's footprint on the mask: half width in u (a fraction of the way round) and in v.
const FOOT := {&"clean": Vector2(0.075, 0.24), &"polish": Vector2(0.09, 0.3)}
## A flat find (key, coin) is mapped from above (u, v = x, z) with a round footprint this big.
const FLAT_FOOT := 0.42
## A step is done when this much of the mask is worked.
const DONE_AT := 0.9
## Dents: taps to flatten one, time between taps (s), how near (in u) the tool must be.
const TAPS := 3
const TAP_EVERY := 0.32
const DENT_REACH := 0.11
## Strokes go to the other peers this often (s).
const SEND_EVERY := 0.1
const STEP_NAMES := {&"clean": "Reinigen", &"dents": "Ausbeulen", &"polish": "Polieren"}

## The find on the turntable (an Item in the world's entities) and which of its steps is under way.
var piece: Item = null
var step := 0
## R: cleaned, G: polished.
var mask := Image.create(MASK_W, MASK_H, false, Image.FORMAT_RG8)
## The same in full precision (the image keeps 1/255 steps; small additions would be lost).
var _work := PackedFloat32Array()
var _cov := [-1.0, -1.0]
## (u, v, depth 0..1, radius in u) of each dent still in it.
var dents: Array[Vector4] = []
## Whether somebody works here right now, and how long ago (s) the last work came in.
var working := false
var _idle := 9.0
var _tap_wait := 0.0
var _out := PackedFloat32Array()
var _send_in := 0.0
var _angle := 0.0
var _rng := RandomNumberGenerator.new()
var _tex: ImageTexture
var _mat: ShaderMaterial
var _plate: Node3D
var _wheels: Array[Node3D] = []
var _brush: Node3D
var _hammer: Node3D
var _rag: Node3D
var _tag: Label3D
var _scrub: AudioStreamPlayer3D
var _buff: AudioStreamPlayer3D
var _contact := Vector3.ZERO
var _mat_for_piece: ShaderMaterial


func _init() -> void:
	name = "RestoreBench"
	_rng.randomize()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(GROUP)
	add_to_group(&"interactable")
	add_to_group(&"toss_targets")
	StationKit.box_collider(self, Vector3(SIZE.x, 0.05, SIZE.z), Transform3D(Basis(), Vector3(0, SIZE.y - 0.025, 0)))
	StationKit.box_collider(self, Vector3(SIZE.x - 0.1, SIZE.y - 0.05, SIZE.z - 0.1), Transform3D(Basis(), Vector3(0, (SIZE.y - 0.05) * 0.5, 0)))
	mask.fill(Color(0, 0, 0))
	_work.resize(MASK_W * MASK_H * 2)
	_tex = ImageTexture.create_from_image(mask)
	# The turntable's plate carries what is laid on it (and what is finished on it).
	StationKit.box_collider(self, Vector3(0.36, 0.1, 0.36), Transform3D(Basis(), TURN - Vector3(0, 0.05, 0)))
	_build_art()
	Network.peer_ready.connect(_on_peer_ready)


# --- What the players see and do ----------------------------------------------------------

## In front of the turntable, a little above the top: the hint floats there, under the worker's eyes
## (higher up it ran into the clock at the top of the screen).
func interact_point() -> Vector3:
	return to_global(Vector3(TURN.x, SIZE.y + 0.02, TURN.z + 0.3))


func in_reach(player: Node3D) -> bool:
	return interact_point().distance_to(player.global_position + Vector3(0, 0.9, 0)) < USE_RANGE


func current_step() -> StringName:
	if piece == null or not is_instance_valid(piece):
		return &""
	var steps: Array = FoundryRules.RESTORE[piece.kind].steps
	return steps[step] if step < steps.size() else &""


func hint(_player: Node) -> String:
	if piece == null or not is_instance_valid(piece):
		return "Restaurierbank · Pokal, Kessel, Leuchter, Klingel, Schlüssel oder Münze auflegen"
	var s := current_step()
	var steps: Array = FoundryRules.RESTORE[piece.kind].steps
	var head := "%s %d/%d · " % [FoundryRules.find_info(piece.kind).get("name", ""), step + 1, steps.size()]
	match s:
		&"clean":
			return head + "[F] halten: bürsten · hoch und runter schauen"
		&"dents":
			return head + "[F] halten: auf eine Beule schauen, ausklopfen"
		&"polish":
			if _flat(piece):
				return head + "[F] halten: mit Lappen polieren"
			return head + "[F] halten: an die Polierscheibe"
	return head


func interact(_player: Node) -> void:
	pass


## Holding [F] here: the step under way goes on where `player` looks (host).
func interact_tick(player: Node, delta: float) -> void:
	if not Network.is_sim_authority() or piece == null or not is_instance_valid(piece):
		return
	var p := player as Player
	if p == null:
		return
	_idle = 0.0
	var s := current_step()
	var aim := _aim_uv(p.eye_position(), p.look_direction(), s)
	if s == &"dents":
		_work_dents(aim, delta)
	elif RATE.has(s):
		_paint(s, aim.x, aim.y, RATE[s] * delta, true)
		if progress() >= DONE_AT:
			_next_step()


## How far the step under way is (0..1).
func progress() -> float:
	var s := current_step()
	if s == &"dents":
		var total := int(FoundryRules.RESTORE[piece.kind].dents)
		return 1.0 - float(dents.size()) / maxf(1.0, total)
	if not RATE.has(s):
		return 0.0
	return _coverage(0 if s == &"clean" else 1)


## How much of the mask's channel is worked (0..1). On a flat piece only the oval inside the mask
## counts: a coin is round, and a key's corners are air.
func _coverage(channel: int) -> float:
	if _cov[channel] >= 0.0:
		return _cov[channel]
	var sum := 0.0
	var count := 0
	var flat := piece != null and is_instance_valid(piece) and _flat(piece)
	var data := mask.get_data()
	for y in MASK_H:
		for x in MASK_W:
			if flat and Vector2((x + 0.5) / MASK_W - 0.5, (y + 0.5) / MASK_H - 0.5).length() > 0.47:
				continue
			sum += data[(y * MASK_W + x) * 2 + channel]
			count += 1
	_cov[channel] = sum / (255.0 * maxi(1, count))
	return _cov[channel]


# --- Laying a find on the turntable --------------------------------------------------------

func toss_accepts(body: Node3D) -> bool:
	var item := body as Item
	return item != null and piece == null and FoundryRules.RESTORE.has(item.kind)


func toss_point() -> Vector3:
	return to_global(TURN + Vector3(0, 0.3, 0))


func toss_hint(body: Node3D) -> String:
	if piece != null:
		return "Auf dem Drehteller liegt schon etwas"
	if not toss_accepts(body):
		return "Das lässt sich nicht restaurieren"
	var info: Dictionary = FoundryRules.FINE[FoundryRules.RESTORE[(body as Item).kind].makes]
	return "Auf den Drehteller legen · restauriert %d $ wert (am Stand mehr)" % int(info.price)


func toss_place(body: Node3D) -> bool:
	if not Network.is_sim_authority() or not toss_accepts(body):
		return false
	_take(body as Item)
	return true


## Host: `item` is now the piece on the turntable, fresh from the heap.
func _take(item: Item) -> void:
	item.gravity_scale = 0.0
	if item.has_meta(&"restore"):
		# Laid on again: it goes on where it stopped.
		var kept: Dictionary = item.get_meta(&"restore")
		var kept_dents: Array[Vector4] = []
		kept_dents.assign(kept.dents)
		_angle = 0.0
		_set_state(item.name, int(kept.step), kept_dents, kept.mask)
		_place_piece()
		return
	var recipe: Dictionary = FoundryRules.RESTORE[item.kind]
	var spots: Array[Vector4] = []
	for i in int(recipe.dents):
		# Spread round the piece, not on its very top or foot.
		spots.append(Vector4(fposmod(float(i) / recipe.dents + _rng.randf_range(-0.08, 0.08), 1.0), _rng.randf_range(0.3, 0.72), 1.0,
			_rng.randf_range(0.06, 0.08)))
	_angle = 0.0
	_set_state(item.name, 0, spots, PackedByteArray())
	_place_piece()


## Host: sends the whole state to everyone (a new piece, a new step, a dent gone).
func _set_state(piece_name: String, at_step: int, spots: Array[Vector4], data: PackedByteArray) -> void:
	var flat := PackedFloat32Array()
	for d in spots:
		flat.append_array([d.x, d.y, d.z, d.w])
	if Network.is_online():
		_state.rpc(piece_name, at_step, flat, data)
	else:
		_state(piece_name, at_step, flat, data)


func _on_peer_ready(id: int, level: String) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld if is_inside_tree() else null
	if world != null and Network.is_online() and multiplayer.is_server() and id != 1 and level == world.level_path():
		# Strokes not sent yet are in the mask already: send them to the others first, not twice to him.
		_flush()
		var flat := PackedFloat32Array()
		for d in dents:
			flat.append_array([d.x, d.y, d.z, d.w])
		_state.rpc_id(id, piece.name if piece != null else "", step, flat, mask.get_data() if piece != null else PackedByteArray())


@rpc("authority", "call_local", "reliable")
func _state(piece_name: String, at_step: int, flat: PackedFloat32Array, data: PackedByteArray) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var item: Item = null
	if world != null and not piece_name.is_empty():
		item = world.entities.get_node_or_null(piece_name) as Item
	if piece != null and is_instance_valid(piece) and piece != item:
		_dress(piece, false)
	var fresh := item != piece
	if fresh:
		# Strokes for the piece that went must not land on the next one.
		_out = PackedFloat32Array()
	piece = item
	step = at_step
	dents.clear()
	for i in range(0, flat.size() - 3, 4):
		dents.append(Vector4(flat[i], flat[i + 1], flat[i + 2], flat[i + 3]))
	if data.size() == MASK_W * MASK_H * 2:
		if data != mask.get_data():
			mask.set_data(MASK_W, MASK_H, false, Image.FORMAT_RG8, data)
			for i in data.size():
				_work[i] = data[i] / 255.0
	elif fresh:
		mask.fill(Color(0, 0, 0))
		_work.fill(0.0)
	_cov = [-1.0, -1.0]
	_tex.update(mask)
	if piece != null:
		_dress(piece, true)
	_update_dents()


## Puts the bench's look on `item` (or gives it back its own).
func _dress(item: Item, on: bool) -> void:
	if not is_instance_valid(item):
		return
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", false, false):
		if on and _mat != null:
			var info := FoundryRules.find_info(item.kind)
			var mat := _mat.duplicate() as ShaderMaterial
			_mat_for_piece = mat
			mat.set_shader_parameter(&"metal_color", info.get("color", Color.WHITE))
			mat.set_shader_parameter(&"half_height", _size(item).y * 0.5)
			mat.set_shader_parameter(&"flat_piece", 1.0 if _flat(item) else 0.0)
			mat.set_shader_parameter(&"flat_size", Vector2(_size(item).x, _size(item).z))
			mat.set_shader_parameter(&"verdigris", 0.5 if FoundryRules.SCRAP.get(item.kind, {}).get("metal", &"") in [&"copper", &"zinc_brass"] else 0.1)
			mat.set_shader_parameter(&"satin", 1.0 if item.kind == &"scrap_coin" else 0.0)
			mat.set_shader_parameter(&"mask", _tex)
			mi.material_override = mat
		else:
			mi.material_override = ScrapModels.material(FoundryRules.find_info(item.kind).get("color", Color.WHITE), item.kind)
	if not on:
		_mat_for_piece = null


func _update_dents() -> void:
	if _mat_for_piece == null:
		return
	var arr: Array[Vector4] = []
	for i in 4:
		arr.append(dents[i] if i < dents.size() else Vector4(0, 0, 0, 0))
	_mat_for_piece.set_shader_parameter(&"dents", arr)
	_mat_for_piece.set_shader_parameter(&"mask", _tex)


static func _size(item: Item) -> Vector3:
	for c in item.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			return ((c as CollisionShape3D).shape as BoxShape3D).size
	return Vector3.ONE * 0.2


## A key or a coin: lies flat, is worked from above.
static func _flat(item: Item) -> bool:
	var s := _size(item)
	return s.y < 0.45 * minf(s.x, s.z)


# --- The work ---------------------------------------------------------------------------

## Where on the mask the tool of step `s` goes for a worker looking from `eye` along `look`.
func _aim_uv(eye: Vector3, look: Vector3, s: StringName) -> Vector2:
	var to_piece := piece.global_transform.affine_inverse()
	var e := to_piece * eye
	var l := (to_piece.basis * look).normalized()
	var size := _size(piece)
	if _flat(piece):
		# From above: where the line of sight meets the top, clamped to the piece.
		var t := (size.y * 0.5 - e.y) / l.y if absf(l.y) > 1e-3 else 0.0
		var hit := e + l * maxf(t, 0.0)
		return Vector2(clampf(hit.x / size.x + 0.5, 0.0, 1.0), clampf(hit.z / size.z + 0.5, 0.0, 1.0))
	# The side that faces the tool: the worker's side, or for polishing the wheel's.
	var from := e
	if s == &"polish":
		from = to_piece * to_global(WHEEL)
	var u := atan2(from.x, from.z) / TAU + 0.5
	# The height: where the line of sight passes the piece's axis.
	var flat_l := Vector2(l.x, l.z)
	var t2 := 0.0
	if flat_l.length_squared() > 1e-6:
		t2 = -Vector2(e.x, e.z).dot(flat_l) / flat_l.length_squared()
	var y := e.y + l.y * maxf(t2, 0.0)
	return Vector2(u, clampf(y / size.y + 0.5, 0.0, 1.0))


## Paints `amount` into channel of step `s` around (u, v) (every peer the same). `send`: host, pass it on.
func _paint(s: StringName, u: float, v: float, amount: float, send: bool) -> void:
	var channel := 0 if s == &"clean" else 1
	var flat := piece != null and _flat(piece)
	var foot: Vector2 = Vector2(FLAT_FOOT, FLAT_FOOT) * 0.5 if flat else FOOT[s]
	var x0 := floori((u - foot.x) * MASK_W)
	var x1 := ceili((u + foot.x) * MASK_W)
	var y0 := maxi(0, floori((v - foot.y) * MASK_H))
	var y1 := mini(MASK_H - 1, ceili((v + foot.y) * MASK_H))
	for x in range(x0, x1 + 1):
		var px := posmod(x, MASK_W) if not flat else clampi(x, 0, MASK_W - 1)
		if flat and (x < 0 or x >= MASK_W):
			continue
		for y in range(y0, y1 + 1):
			var du := ((x + 0.5) / MASK_W - u) / foot.x
			var dv := ((y + 0.5) / MASK_H - v) / foot.y
			var r2 := du * du + dv * dv
			if r2 > 1.0:
				continue
			var i := (y * MASK_W + px) * 2 + channel
			_work[i] = minf(1.0, _work[i] + amount * (1.0 - r2))
			var c := mask.get_pixel(px, y)
			if channel == 0:
				c.r = _work[i]
			else:
				c.g = _work[i]
			mask.set_pixel(px, y, c)
	_cov[channel] = -1.0
	if send:
		_tex.update(mask)
	if send and Network.is_online():
		_out.append_array([float(channel), u, v, amount])


@rpc("authority", "call_remote", "reliable")
func _strokes(flat: PackedFloat32Array) -> void:
	if piece == null:
		return
	for i in range(0, flat.size() - 3, 4):
		_paint(&"clean" if flat[i] < 0.5 else &"polish", flat[i + 1], flat[i + 2], flat[i + 3], false)
	_tex.update(mask)


func _work_dents(aim: Vector2, delta: float) -> void:
	_tap_wait -= delta
	var best := -1
	var best_d := DENT_REACH
	for i in dents.size():
		var du := aim.x - dents[i].x
		du -= roundf(du)
		var d := Vector2(du, (aim.y - dents[i].y) * 0.5).length()
		if d < best_d:
			best_d = d
			best = i
	if best < 0 or _tap_wait > 0.0:
		return
	_tap_wait = TAP_EVERY
	var d := dents[best]
	d.z -= 1.0 / TAPS
	var spots := dents.duplicate()
	if d.z <= 0.05:
		spots.remove_at(best)
	else:
		spots[best] = d
	if Network.is_online():
		_tap_fx.rpc(_dent_point(dents[best]))
	else:
		_tap_fx(_dent_point(dents[best]))
	if spots.is_empty():
		dents.clear()
		_next_step()
	else:
		_set_state(piece.name, step, spots, mask.get_data())


func _dent_point(d: Vector4) -> Vector3:
	var size := _size(piece)
	var a := (d.x - 0.5) * TAU
	var r := maxf(size.x, size.z) * 0.45
	return piece.to_global(Vector3(sin(a) * r, (d.y - 0.5) * size.y, cos(a) * r))


@rpc("authority", "call_local", "unreliable")
func _tap_fx(at: Vector3) -> void:
	Sfx.play(&"planish_tap", at, -3.0, 0.12)
	if _hammer != null:
		_hammer.set_meta(&"tap", 0.12)


## Host: the step under way is done: the next one, or the fine piece.
func _next_step() -> void:
	_flush()
	var recipe: Dictionary = FoundryRules.RESTORE[piece.kind]
	var name_of: String = STEP_NAMES.get(current_step(), "")
	if step + 1 < (recipe.steps as Array).size():
		var world := get_tree().get_first_node_in_group(&"world") as GameWorld
		if world:
			world.popup_all(piece.global_position + Vector3(0, 0.35, 0), "%s fertig!" % name_of, UITheme.ACCENT)
		_set_state(piece.name, step + 1, dents, mask.get_data())
		_place_piece()
		return
	_finish()


## Host: the last step is done: the find becomes its fine kind, in its place.
func _finish() -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null:
		return
	var makes: StringName = FoundryRules.RESTORE[piece.kind].makes
	var info: Dictionary = FoundryRules.FINE[makes]
	var at := to_global(TURN + Vector3(0, float(info.size.y) * 0.5 + 0.01, 0))
	var old := piece
	_set_state("", 0, [] as Array[Vector4], PackedByteArray())
	old.queue_free()
	var fine := world.spawn_item(makes, info.color, info.size, 0.4, at)
	if fine:
		fine.global_transform = Transform3D(global_transform.basis, at)
	world.popup_all(at + Vector3(0, 0.4, 0), "RESTAURIERT! %s · %d $" % [info.name, int(info.price)], UITheme.ACCENT)
	Missions.report(get_tree(), &"restored", 1)
	if Network.is_online():
		_done_fx.rpc(at)
	else:
		_done_fx(at)


@rpc("authority", "call_local", "reliable")
func _done_fx(at: Vector3) -> void:
	Sfx.play(&"grade_good", at, -2.0, 0.0)


func _flush() -> void:
	if not _out.is_empty() and Network.is_online():
		_strokes.rpc(_out)
	_out = PackedFloat32Array()
	_send_in = SEND_EVERY


# --- Every frame ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_idle += delta
	working = _idle < 0.25
	if Network.is_sim_authority():
		if piece != null and (not is_instance_valid(piece) or piece.is_queued_for_deletion() or piece.is_held() or _carried(piece)):
			_let_go()
		if piece != null and working:
			if not (current_step() == &"dents" and _near_dent()):
				_angle = fposmod(_angle + SPIN * delta, TAU)
			_place_piece()
		_send_in -= delta
		if _send_in <= 0.0:
			_flush()
	_update_art(delta)


## Host: the piece was taken off: it falls again and keeps its work for when it is laid on again.
func _let_go() -> void:
	_flush()
	if is_instance_valid(piece) and not piece.is_queued_for_deletion():
		piece.gravity_scale = 1.0
		piece.set_meta(&"restore", {step = step, mask = mask.get_data(), dents = dents.duplicate()})
	_set_state("", 0, [] as Array[Vector4], PackedByteArray())


## Host: holds the piece where the step wants it: on the turntable, or at the cloth wheel.
func _place_piece() -> void:
	if piece == null or not is_instance_valid(piece):
		return
	var size := _size(piece)
	var turn := Basis(Vector3.UP, _angle)
	var at: Vector3
	if current_step() == &"polish" and not _flat(piece):
		at = WHEEL + Vector3(0.0, 0.0, WHEEL_R + maxf(size.x, size.z) * 0.5 + 0.005)
	else:
		at = TURN + Vector3(0, size.y * 0.5 + 0.004, 0)
	piece.global_transform = Transform3D(global_transform.basis * turn, to_global(at))
	piece.linear_velocity = Vector3.ZERO
	piece.angular_velocity = Vector3.ZERO
	piece.sleeping = false


func _near_dent() -> bool:
	for player in get_tree().get_nodes_in_group(&"players"):
		var p := player as Player
		if p.using and p.nearest_interactable() == self:
			var aim := _aim_uv(p.eye_position(), p.look_direction(), &"dents")
			for d in dents:
				var du := aim.x - d.x
				du -= roundf(du)
				if Vector2(du, (aim.y - d.y) * 0.5).length() < DENT_REACH:
					return true
	return false


func _carried(item: Item) -> bool:
	for player in get_tree().get_nodes_in_group(&"players"):
		if (player as Player).held_item() == item:
			return true
	return false


# --- Looks -----------------------------------------------------------------------------

## Faces +Z (shapes from tools/blender/restore_bench.py): a steel-framed bench with a laminated beech
## top, the turntable in the middle, the bench polisher at the left, the tools at the right, tins on a
## low shelf at the back and a lamp over the turntable.
func _build_art() -> void:
	if not StationKit.visual():
		return
	var model := StationModel.parts(MODEL)
	StationModel.add(self, model, "rb_top", StationKit.wood("restore_top", {scan = "white_oak_veneer", base_color = Color("#b98a5c"),
		grain_color = Color("#8a6240"), weathering = 0.2, grain_strength = 0.25}))
	StationModel.add(self, model, "rb_shelf", StationKit.wood("restore_ply", {scan = "white_oak_veneer", base_color = Color("#a88a62"),
		grain_color = Color("#7d6446"), weathering = 0.3, grain_strength = 0.2}))
	StationModel.add(self, model, "rb_frame", StationKit.metal("restore_frame", {steel_color = Color("#3c4044"), paint = 0.9,
		paint_color = Color("#2d3f52"), rust = 0.2, dents = 0.3, metallic_steel = 0.6, roughness_steel = 0.5}))
	StationModel.add(self, model, "rb_turn_base", StationKit.metal("restore_cast", {steel_color = Color("#2f3235"), paint = 0.85,
		paint_color = Color("#3d4a3f"), rust = 0.2, dents = 0.2, metallic_steel = 0.6, roughness_steel = 0.5}))
	var steel := StationKit.metal("restore_steel", {steel_color = Color("#6a6f74"), rust = 0.12, metallic_steel = 0.85, roughness_steel = 0.32})
	StationModel.add(self, model, "rb_steel", steel)
	StationModel.add(self, model, "rb_steel_polisher", steel)
	StationModel.add(self, model, "rb_motor", StationKit.metal("restore_motor", {steel_color = Color("#3a3d40"), paint = 0.95,
		paint_color = Color("#5d6f62"), rust = 0.12, dents = 0.25, metallic_steel = 0.6, roughness_steel = 0.45}))
	StationModel.add(self, model, "rb_handles", StationKit.wood("restore_handles", {scan = "white_oak_veneer", base_color = Color("#a87b4f"),
		grain_color = Color("#6e4c2e"), weathering = 0.05}))
	var wire := StandardMaterial3D.new()
	wire.albedo_color = Color("#8d8f91")
	wire.metallic = 0.9
	wire.roughness = 0.55
	StationModel.add(self, model, "rb_bristles", wire)
	var tins := StationKit.metal("restore_tins", {steel_color = Color("#8a8d90"), paint = 0.7, paint_color = Color("#8f2f24"), rust = 0.15,
		dents = 0.3, metallic_steel = 0.8, roughness_steel = 0.4})
	StationModel.add(self, model, "rb_tins", tins)
	StationModel.add(self, model, "rb_lamp", StationKit.metal("restore_lamp", {steel_color = Color("#3a3d40"), paint = 0.9,
		paint_color = Color("#1f2224"), rust = 0.1, metallic_steel = 0.6, roughness_steel = 0.4}))
	var bulb := StandardMaterial3D.new()
	bulb.albedo_color = Color("#fff1d6")
	bulb.emission_enabled = true
	bulb.emission = Color("#ffd9a0")
	bulb.emission_energy_multiplier = 3.0
	StationModel.add(self, model, "rb_bulb", bulb, false, false)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color("#e7dcc4")
	cloth.roughness = 1.0
	cloth.normal_enabled = true
	cloth.normal_texture = load(EnvMesh.SCAN_DIR + "quatrefoil_jacquard_fabric_n.jpg")
	cloth.normal_scale = 0.6
	cloth.uv1_triplanar = true
	cloth.uv1_scale = Vector3.ONE * 18.0
	var rags := cloth.duplicate() as StandardMaterial3D
	rags.albedo_color = Color("#9b8b74")
	StationModel.add(self, model, "rb_rags", rags)
	var compound := cloth.duplicate() as StandardMaterial3D
	compound.albedo_color = Color("#6b4a2c")
	# The polisher's wheels turn about the spindle: each under a node on the axis.
	for part: Array in [["rb_buff", cloth], ["rb_compound", compound]]:
		var hub := Node3D.new()
		hub.position = WHEEL - Vector3(0.18, 0, 0)
		add_child(hub)
		var mi := StationModel.add(hub, model, part[0], part[1])
		if mi:
			mi.position -= hub.position
		_wheels.append(hub)
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color("#1c1b1a")
	rubber.roughness = 0.95
	_plate = Node3D.new()
	_plate.position = TURN
	add_child(_plate)
	StationModel.add(_plate, model, "rb_turntable", StationKit.metal("restore_plate", {steel_color = Color("#585c60"), rust = 0.15,
		metallic_steel = 0.8, roughness_steel = 0.4}), true)
	StationModel.add(_plate, model, "rb_mat", rubber, true)
	_mat = ShaderMaterial.new()
	_mat.shader = load(SHADER)
	_mat.set_shader_parameter(&"grime_map", load(EnvMesh.SCAN_DIR + StationKit.METAL_RUST + "_d.jpg"))
	_mat.set_shader_parameter(&"mask", _tex)
	_brush = _tool_brush()
	_rag = Node3D.new()
	_rag.visible = false
	add_child(_rag)
	StationKit.add(_rag, MeshFactory.rounded_box(Vector3(0.07, 0.015, 0.06), 0.006), rags)
	_hammer = _tool_hammer()
	_tag = StationKit.label(self, "", Transform3D(Basis(), Vector3(TURN.x, SIZE.y + 0.5, TURN.z - 0.1)), 40, Color("#f3e6c8"), 700, 0.0009)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.outline_size = 10
	_tag.outline_modulate = Color(0, 0, 0, 0.7)
	_scrub = Sfx.make_loop(self, &"wire_brush")
	_buff = Sfx.make_loop(self, &"buff_loop")
	var lamp := SpotLight3D.new()
	lamp.light_color = Color("#ffd9a0")
	lamp.light_energy = 2.2
	lamp.spot_range = 1.6
	lamp.spot_angle = 38.0
	lamp.shadow_enabled = true
	lamp.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 + 0.35), Vector3(TURN.x + 0.12, SIZE.y + 0.53, TURN.z - 0.03))
	add_child(lamp)


## A wire brush held in a hand: handle, back plate and a block of wires (scrubs at the contact).
func _tool_brush() -> Node3D:
	var root := Node3D.new()
	root.visible = false
	add_child(root)
	var wood := StationKit.wood("restore_handles", {})
	StationKit.add(root, MeshFactory.rounded_box(Vector3(0.2, 0.035, 0.02), 0.008), wood, Transform3D(Basis(), Vector3(0.12, 0.0, 0.03)))
	var wire := StandardMaterial3D.new()
	wire.albedo_color = Color("#8d8f91")
	wire.metallic = 0.9
	wire.roughness = 0.5
	StationKit.add(root, MeshFactory.rounded_box(Vector3(0.1, 0.032, 0.018), 0.004), wire, Transform3D(Basis(), Vector3(0, 0, 0.009)))
	return root


## The planishing hammer: it taps where the dent is.
func _tool_hammer() -> Node3D:
	var root := Node3D.new()
	root.visible = false
	add_child(root)
	var steel := StationKit.metal("restore_steel", {})
	StationKit.add(root, CylinderMesh.new(), steel, Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(0.032, 0.1, 0.032)), Vector3(0, 0, 0)))
	var handle := MeshFactory.rounded_box(Vector3(0.024, 0.28, 0.02), 0.008)
	StationKit.add(root, handle, StationKit.wood("restore_handles", {}), Transform3D(Basis(), Vector3(0, 0.15, -0.03)))
	return root


func _update_art(delta: float) -> void:
	if _plate == null:
		return
	if piece != null and is_instance_valid(piece) and (current_step() != &"polish" or _flat(piece)):
		_plate.rotation.y = wrapf((global_basis.inverse() * piece.global_basis).get_euler().y, -PI, PI)
	var s := current_step()
	# The work goes on where some worker holding [F] here looks.
	var worker := _worker()
	var on := worker != null and piece != null and is_instance_valid(piece)
	var aim := Vector2(-1, -1)
	if on:
		aim = _aim_uv(worker.eye_position(), worker.look_direction(), s)
	var flat := on and _flat(piece)
	_brush.visible = on and s == &"clean"
	_rag.visible = on and s == &"polish" and flat
	_hammer.visible = on and s == &"dents"
	if on and aim.x >= 0.0:
		_contact = _surface_point(aim)
		var out := (_contact - piece.global_position)
		out.y = 0.0
		var side := piece.global_basis.z.normalized()
		out = out.normalized() if out.length() > 1e-3 else side
		if flat:
			# A key or a coin is worked from above: the tool lies on it.
			out = piece.global_basis.y.normalized()
		if _brush.visible:
			var jig := sin(Time.get_ticks_msec() * 0.025) * 0.025
			var up := side if flat else Vector3.UP
			var sway := (piece.global_basis.x.normalized() if flat else Vector3.UP) * jig
			_brush.global_transform = Transform3D(Basis.looking_at(-out, up), _contact + out * 0.005 + sway)
		if _rag.visible:
			var circle := Vector3(cos(Time.get_ticks_msec() * 0.012), 0, sin(Time.get_ticks_msec() * 0.012)) * 0.012
			_rag.global_transform = Transform3D(piece.global_basis.orthonormalized(), _contact + out * 0.008 + piece.global_basis * circle)
		if _hammer.visible:
			var lift := float(_hammer.get_meta(&"tap", 0.0))
			_hammer.set_meta(&"tap", maxf(0.0, lift - delta))
			_hammer.global_transform = Transform3D(Basis.looking_at(-out, Vector3.UP).rotated(Vector3.UP, 0.0), _contact + out * (0.02 + lift * 0.5))
	var polishing := on and s == &"polish"
	for w in _wheels:
		if polishing and not flat:
			w.rotate_x(delta * 40.0)
	_loop(_scrub, on and s == &"clean", -4.0)
	_loop(_buff, polishing and not flat, -6.0)
	if piece != null and is_instance_valid(piece) and FoundryRules.RESTORE.has(piece.kind):
		var steps: Array = FoundryRules.RESTORE[piece.kind].steps
		var pct := roundi(progress() * 100.0) if s != &"dents" else 0
		_tag.text = "%s  %d/%d  %s" % [STEP_NAMES.get(s, ""), step + 1, steps.size(), ("%d %%" % pct) if s != &"dents" else ("%d Beulen" % dents.size())]
	else:
		_tag.text = ""


## Keeps a loop playing (without restarting it every frame) or stops it.
static func _loop(player: AudioStreamPlayer3D, on: bool, volume: float) -> void:
	if on:
		player.volume_db = volume
		if not player.playing:
			player.play()
	elif player.playing:
		player.stop()


## A worker holding [F] at this bench right now (as far as this peer knows).
func _worker() -> Player:
	for player in get_tree().get_nodes_in_group(&"players"):
		var p := player as Player
		if p.working and p.nearest_interactable() == self:
			return p
	return null


## The point on the piece's surface at mask spot `aim` (for the tools).
func _surface_point(aim: Vector2) -> Vector3:
	var size := _size(piece)
	if _flat(piece):
		return piece.to_global(Vector3((aim.x - 0.5) * size.x, size.y * 0.5, (aim.y - 0.5) * size.z))
	var a := (aim.x - 0.5) * TAU
	var r := maxf(size.x, size.z) * 0.45
	return piece.to_global(Vector3(sin(a) * r, (aim.y - 0.5) * size.y, cos(a) * r))
