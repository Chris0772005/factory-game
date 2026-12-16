class_name MoldBox
extends Node3D
## Open-face sand mold. Patterns from the model bench are pressed into the
## sand, players ram it firm, pour metal in, let it cool and smash it open.
## All gameplay runs on the host; peers mirror state for visuals.

enum State { EMPTY, PATTERNED, RAMMED, FILLING, COOLING, READY }

const BED := Vector3(1.5, 0.45, 1.1)
const CAST_SIZE := 0.5
const CAST_THICKNESS := 0.07
## Gameplay litres of melt per cubic metre of casting.
const LITRES_PER_M3 := 260.0
const RAMS_NEEDED := 6
## Seconds between blows while F is held.
const HOLD_BEAT := 0.42
const COOL_TIME := 4.5
const HITS_TO_BREAK := 3
const HITS_TO_BREAK_BARE_HANDS := 6
const SAFE_POUR_RATE := 0.75

@export var capacity := 2

var state := State.EMPTY
var patterns: Array[String] = []
var fills: Array[float] = []
var needs: Array[float] = []
var ram_quality := 0.0
var defects := {}
var cast_mix := {}
var metal_temperature := 0.0

var _rams := 0
var _hold_beat := 0.0
var _ram_score := 0.0
var _last_ram_time := 0.0
var _last_pour_time := -10.0
var _pour_gap_flagged := false
var _cool_left := 0.0
## Seconds a full mold cools before it can be smashed (levels with bigger
## pour trees set more; a bucket of water skips it: `quench`).
var cool_time := COOL_TIME
## Crack severity 0..1 per cavity, rolled when the mold is quenched hot.
var _cracks: Array[float] = []
var _hits := 0
var _built := {}               ## code -> CastMeshBuilder result
var _outlines := {}            ## code -> MoldArt.outlines result
var _metals: Array[MeshInstance3D] = []
var _cavity_sig := ""
var _art: MoldArt
var _sync_accum := 0.0


static func find_at(tree: SceneTree, point: Vector3) -> MoldBox:
	for node in tree.get_nodes_in_group(&"molds"):
		var m := node as MoldBox
		var local := m.to_local(point)
		if absf(local.x) <= BED.x * 0.5 + 0.05 and absf(local.z) <= BED.z * 0.5 + 0.05 \
				and local.y > BED.y - 0.6 and local.y < BED.y + 0.6:
			return m
	return null


## Horizontal distance from `p` to the flask's footprint (0 inside).
func distance_to(p: Vector3) -> float:
	var local := to_local(p)
	var dx := maxf(absf(local.x) - BED.x * 0.5, 0.0)
	var dz := maxf(absf(local.z) - BED.z * 0.5, 0.0)
	return Vector2(dx, dz).length()


## The mold a worker at `body` is working on: the one in front of them, else
## the closest whose rim is within `reach` (tools held out in front keep the
## worker a little back from the flask).
static func near_worker(tree: SceneTree, body: Node3D, reach := 1.0) -> MoldBox:
	var ahead := find_at(tree, body.global_position + body.global_transform.basis.z * 1.0)
	if ahead:
		return ahead
	var best: MoldBox = null
	var best_d := reach
	for node in tree.get_nodes_in_group(&"molds"):
		var d := (node as MoldBox).distance_to(body.global_position)
		if d < best_d:
			best_d = d
			best = node
	return best


func _ready() -> void:
	# The station never moves but its art is animated per frame (Art Bible 9.1):
	# without interpolation it shows each frame's pose instead of lagging a tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(&"interactable")
	add_to_group(&"molds")
	# The sand bed: one solid box, its top at BED.y.
	StationKit.box_collider(self, BED, Transform3D(Basis(), Vector3(0, BED.y * 0.5, 0)))
	_art = MoldArt.new()
	add_child(_art)
	_art.build(BED, get_tree().get_nodes_in_group(&"molds").size() - 1)


func interact_point() -> Vector3:
	return global_position + Vector3(0, BED.y, 0)


func hint(_player: Node) -> String:
	match state:
		State.EMPTY:
			return "Leerer Formkasten – an der Modellbank ein Modell zeichnen"
		State.PATTERNED:
			return "[F halten] Sand stampfen (%d/%d)" % [_rams, RAMS_NEEDED]
		State.RAMMED:
			return "Bereit zum Gießen – Tiegel holen!"
		State.FILLING:
			return "Gießen… %d %%" % roundi((_total_fill() if needs.size() == fills.size() else fills.max()) * 100)
		State.COOLING:
			return "Kühlt ab · %d s" % ceili(maxf(_cool_left, 0.0))
		State.READY:
			return "[F halten] Form zerschlagen (mit Hammer schneller)"
	return ""


func interact(_player: Node) -> void:
	_hold_beat = 0.0
	match state:
		State.PATTERNED:
			_ram()
		State.READY:
			hit(false)


## F held down: keeps ramming (or hitting) in a steady beat, so nobody has
## to hammer the key.
func interact_tick(_player: Node, delta: float) -> void:
	if state != State.PATTERNED and state != State.READY:
		return
	_hold_beat += delta
	if _hold_beat >= HOLD_BEAT:
		_hold_beat = 0.0
		if state == State.PATTERNED:
			_ram()
		else:
			hit(false)


func cavities() -> int:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var extra := 0
	if world:
		extra += 1 if world.has_upgrade(&"mold_slot") else 0
		extra += 1 if world.has_upgrade(&"gate_tree") else 0
	return mini(capacity + extra, 4)


func has_room() -> bool:
	return state in [State.EMPTY, State.PATTERNED] and patterns.size() < cavities()


## Adds a drawing as a new cavity. Host only.
func add_pattern(code: String) -> bool:
	if not has_room():
		return false
	patterns.append(code)
	state = State.PATTERNED
	_rams = 0
	_ram_score = 0.0
	_broadcast_state()
	return true


func _ram() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var interval := now - _last_ram_time
	_last_ram_time = now
	_ram_score += 1.0 if _rams == 0 or (interval > 0.22 and interval < 0.9) else 0.45
	_rams += 1
	_fx_all(&"dust", interact_point())
	if _rams >= RAMS_NEEDED:
		ram_quality = _ram_score / RAMS_NEEDED
		state = State.RAMMED
		_prepare_fill()
	_broadcast_state()


func _prepare_fill() -> void:
	fills.clear()
	needs.clear()
	defects = {}
	cast_mix = {}
	for code in patterns:
		var built := _build(code)
		fills.append(0.0)
		needs.append(maxf(0.15, built.get("volume", 0.004) * LITRES_PER_M3))


## Melt arriving from a crucible. Host only.
func receive_metal(litres: float, temperature: float, mix: Dictionary, rate: float, delta: float) -> void:
	if state == State.EMPTY or state == State.PATTERNED:
		_fx_all(&"sparks", interact_point())
		if state == State.PATTERNED and not patterns.is_empty():
			# Pouring into loose sand: works, but ruins the surface.
			ram_quality = _ram_score / RAMS_NEEDED * 0.5
			state = State.RAMMED
			_prepare_fill()
		else:
			return
	if state == State.COOLING or state == State.READY:
		defects["flash"] = minf(1.0, defects.get("flash", 0.0) + litres)
		_fx_all(&"sparks", interact_point())
		return
	var now := Time.get_ticks_msec() / 1000.0
	if state == State.FILLING and now - _last_pour_time > 1.2 and not _pour_gap_flagged:
		defects["cold_shut"] = minf(1.0, defects.get("cold_shut", 0.0) + 0.5)
		_pour_gap_flagged = true
	_last_pour_time = now
	state = State.FILLING
	if rate > SAFE_POUR_RATE:
		defects["spatter"] = minf(1.0, defects.get("spatter", 0.0) + (rate - SAFE_POUR_RATE) * delta * 2.5)
		if randf() < delta * 10.0:
			_fx_all(&"sparks", interact_point())
	if temperature < 0.45:
		defects["misrun"] = minf(1.0, defects.get("misrun", 0.0) + delta * 0.6)
	for k in mix:
		cast_mix[k] = cast_mix.get(k, 0.0) + mix[k]
	_catch_bystanders()
	metal_temperature = maxf(metal_temperature, temperature)
	_distribute(litres)
	if _total_fill() >= 0.999:
		state = State.COOLING
		_cool_left = cool_time
		_broadcast_state()


## Anyone standing in the sand while metal pours in becomes a bronze statue.
func _catch_bystanders() -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null:
		return
	for node in get_tree().get_nodes_in_group(&"players"):
		var p := node as Player
		var local := to_local(p.global_position)
		if absf(local.x) > BED.x * 0.5 or absf(local.z) > BED.z * 0.5 or local.y < BED.y - 0.25 or local.y > BED.y + 0.8:
			continue
		var data := {type = "statue", pos = p.global_position, yaw = p.facing, pose = PlayerModel.panic_pose(),
			alloy = FoundryRules.alloy_for(cast_mix), color = p.color}
		world.spawn_entity(data)
		world.popup_all(p.global_position + Vector3(0, 2.4, 0), "BRONZEFREUND!", Color("#ffb347"))
		_fx_all(&"sparks", p.global_position + Vector3(0, 1.0, 0))
		_fx_all(&"gong", p.global_position)
		p.teleport(world.respawn_point(p))


## Gating tree: melt flows to every cavity in proportion to what it still needs.
func _distribute(litres: float) -> void:
	var missing := 0.0
	for i in fills.size():
		missing += (1.0 - fills[i]) * needs[i]
	if missing <= 0.0:
		return
	for i in fills.size():
		var share := litres * (1.0 - fills[i]) * needs[i] / missing
		fills[i] = minf(1.0, fills[i] + share / needs[i])


func _total_fill() -> float:
	var need := 0.0
	var have := 0.0
	for i in fills.size():
		need += needs[i]
		have += fills[i] * needs[i]
	return have / need if need > 0.0 else 0.0


func _physics_process(delta: float) -> void:
	if Network.is_sim_authority():
		_simulate(delta)
	_update_visuals()


func _simulate(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if state == State.FILLING and now - _last_pour_time > 1.2:
		_pour_gap_flagged = false
	if state == State.FILLING or state == State.COOLING:
		metal_temperature = maxf(0.0, metal_temperature - delta * 0.04)
	if state == State.COOLING:
		_cool_left -= delta
		if _cool_left <= 0.0:
			state = State.READY
			_hits = 0
			_broadcast_state()
			_fx_all(&"ready", interact_point())
	if Network.is_online() and (state == State.FILLING or state == State.COOLING):
		_sync_accum += delta
		if _sync_accum > 1.0 / 15.0:
			_sync_accum = 0.0
			_sync_fill.rpc(PackedFloat32Array(fills), metal_temperature, FoundryRules.alloy_for(cast_mix), _cool_left)


## Chance 0..1 that a casting cracks if the mold were quenched now.
func quench_risk() -> float:
	if state == State.FILLING:
		return 1.0
	if state != State.COOLING:
		return 0.0
	return clampf(_cool_left / maxf(cool_time, 0.01), 0.0, 1.0) * 0.85 * _crack_factor()


## Hardening oil (upgrade) halves the crack risk.
func _crack_factor() -> float:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	return 0.5 if world and world.has_upgrade(&"quench_oil") else 1.0


## A bucket of water over the mold. While it cools, the sand flashes to steam
## and the mold is ready at once, but every casting may crack: the risk is the
## share of cooling time still left (hotter = riskier). Water on liquid metal
## (still pouring) is a steam explosion that cracks and spatters everything.
## Returns true when it changed the mold. Host only.
func quench() -> bool:
	if state != State.COOLING and state != State.FILLING:
		_fx_all(&"splash", interact_point())
		return false
	var exploding := state == State.FILLING
	var risk := 1.0 if exploding else clampf(_cool_left / maxf(cool_time, 0.01), 0.0, 1.0)
	_cracks.clear()
	var cracked := 0
	for i in patterns.size():
		var c := 0.0
		if randf() < risk * 0.85 * _crack_factor():  # == quench_risk()
			c = lerpf(0.4, 1.0, risk)
			cracked += 1
		_cracks.append(c)
	if exploding:
		defects["spatter"] = 1.0
	state = State.READY
	_cool_left = 0.0
	_hits = 0
	# The glow dies at once: the visible half of the "zisch".
	metal_temperature = minf(metal_temperature, 0.12)
	_broadcast_state()
	_fx_all(&"explode" if exploding else &"quench", interact_point())
	var above := interact_point() + Vector3(0, 1.1, 0)
	if exploding:
		_popup_all(above, "DAMPFEXPLOSION!", Color("#ff6b5a"))
	elif cracked > 0:
		_popup_all(above, "ZISCH!  Riss?", Color("#ffb347"))
	else:
		_popup_all(above, "ZISCH!", Color("#9fd8ff"))
	return true


## Hammer (or bare hands) hit on a ready mold. Host only.
func hit(with_hammer: bool) -> void:
	if state != State.READY:
		return
	_hits += 1
	_fx_all(&"hit", interact_point())
	if _hits >= (HITS_TO_BREAK if with_hammer else HITS_TO_BREAK_BARE_HANDS):
		_break_open()


func _break_open() -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var alloy := FoundryRules.alloy_for(cast_mix)
	_fx_all(&"sand_burst", interact_point())
	var best := -1.0
	var best_line := ""
	var any_fail := false
	var stamps := []
	for i in patterns.size():
		var fill := fills[i] if i < fills.size() else 0.0
		var slot := to_global(_slot_position(i) + Vector3(0, 0.25, 0))
		if fill < 0.3:
			any_fail = true
			stamps.append([slot + Vector3(0, 0.5, 0), "Fehlguss!", Color("#ff6b5a")])
			continue
		var piece_defects := defects.duplicate()
		if i < _cracks.size() and _cracks[i] > 0.0:
			piece_defects["crack"] = _cracks[i]
		var q := FoundryRules.score(ram_quality, fill, piece_defects)
		var data := {type = "cast", code = patterns[i], alloy = alloy, quality = q, defects = piece_defects,
			temperature = 0.45, pos = slot, size = CAST_SIZE, thickness = CAST_THICKNESS}
		var piece: CastPiece = world.spawn_entity(data) if world else null
		if piece:
			piece.apply_central_impulse(Vector3(randf_range(-0.6, 0.6), 4.2, randf_range(-0.6, 0.6)) * piece.mass)
			piece.apply_torque_impulse(Vector3(randf(), randf(), randf()) * 0.4 * piece.mass)
			var g := FoundryRules.grade(q)
			stamps.append([slot + Vector3(0, 0.5, 0), "%d $" % piece.value(), g.color])
			if q > best:
				best = q
				best_line = "%s · %d $" % [Alloys.display_name(alloy), piece.value()]
	_present_reveal(stamps, best, best_line, any_fail)
	patterns.clear()
	fills.clear()
	needs.clear()
	_cracks.clear()
	cast_mix = {}
	defects = {}
	metal_temperature = 0.0
	state = State.EMPTY
	_broadcast_state()


## Value stamps one after another at each casting, then one banner for the best piece.
func _present_reveal(stamps: Array, best: float, best_line: String, any_fail: bool) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null:
		return
	for s in stamps:
		world.popup_all(s[0], s[1], s[2])
		await get_tree().create_timer(0.35).timeout
	if best >= 0.0:
		var g := FoundryRules.grade(best)
		world.banner_near(interact_point(), "%s!" % g.name.to_upper(), g.color, best_line, best >= 0.35)
	elif any_fail:
		world.banner_near(interact_point(), "FEHLGUSS!", Color("#ff6b5a"), "Zu wenig Metall in der Form", false)


# --- Visuals ------------------------------------------------------------------

func _slot_position(i: int) -> Vector3:
	var top := BED.y
	match cavities():
		1:
			return Vector3(0, top, 0)
		2:
			return Vector3(-0.36 + 0.72 * i, top, 0)
		_:
			return Vector3(-0.36 + 0.72 * (i % 2), top, -0.27 + 0.54 * (i / 2))


func _build(code: String) -> Dictionary:
	if not _built.has(code):
		var drawing := Drawing.from_code(code)
		_built[code] = CastMeshBuilder.build(drawing, CAST_SIZE, CAST_THICKNESS) if drawing else {}
	return _built[code]


## Real recesses in the sand for every pattern, with the casting lying in
## its recess (top flush with the sand when full), so the melt rises from
## the imprint floor. Rebuilt when the patterns or the cavity layout change.
func _rebuild_cavities() -> void:
	for m in _metals:
		m.queue_free()
	_metals.clear()
	var cavities := []
	for i in patterns.size():
		var built := _build(patterns[i])
		if built.is_empty():
			continue
		if not _outlines.has(patterns[i]):
			_outlines[patterns[i]] = MoldArt.outlines(Drawing.from_code(patterns[i]), CAST_SIZE)
		cavities.append([_slot_position(i), _outlines[patterns[i]]])
		var metal := MeshInstance3D.new()
		metal.mesh = built.mesh
		var metal_mat := MetalMaterial.create(&"alu", hash(patterns[i]))
		metal_mat.set_shader_parameter(&"glow_scale", 1.7)
		metal.material_override = metal_mat
		metal.position = _slot_position(i) + Vector3(0, -CAST_THICKNESS * 0.5, 0)
		metal.visible = false
		_art.root.add_child(metal)
		_metals.append(metal)
	_art.set_cavities(_cavity_sig, cavities)


func _process(delta: float) -> void:
	# Only `fills` is replicated (`needs` is host-side), so peers use the fullest cavity.
	var fill := 0.0
	for f in fills:
		fill = maxf(fill, f)
	_art.update(delta, state, _rams, fill, metal_temperature)


func _update_visuals() -> void:
	if not StationKit.visual():
		return
	var sig := ",".join(patterns) + "|%d" % cavities()
	if sig != _cavity_sig:
		_cavity_sig = sig
		_rebuild_cavities()
	var alloy := FoundryRules.alloy_for(cast_mix)
	_art.set_riser_alloy(alloy)
	for i in _metals.size():
		var fill := fills[i] if i < fills.size() else 0.0
		var metal := _metals[i]
		metal.visible = fill > 0.001
		var mat := metal.material_override as ShaderMaterial
		MetalMaterial.set_alloy(mat, alloy)
		MetalMaterial.set_temperature(mat, metal_temperature)
		MetalMaterial.set_fill(mat, lerpf(-CAST_THICKNESS * 0.5, CAST_THICKNESS * 0.5, fill), fill < 0.999)


# --- Networking ---------------------------------------------------------------

func _broadcast_state() -> void:
	if Network.is_online() and multiplayer.is_server():
		_sync_state.rpc(state, PackedStringArray(patterns), PackedFloat32Array(fills), _rams, metal_temperature, FoundryRules.alloy_for(cast_mix))


@rpc("authority", "call_remote", "reliable")
func _sync_state(s: int, p: PackedStringArray, f: PackedFloat32Array, rams: int, temp: float, alloy: StringName) -> void:
	state = s as State
	patterns.assign(Array(p))
	fills.assign(Array(f))
	_rams = rams
	metal_temperature = temp
	cast_mix = {alloy: 1.0}


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_fill(f: PackedFloat32Array, temp: float, alloy: StringName, cool_left: float) -> void:
	_cool_left = cool_left
	fills.assign(Array(f))
	metal_temperature = temp
	cast_mix = {alloy: 1.0}


func _fx_all(kind: StringName, pos: Vector3) -> void:
	_fx(kind, pos)
	if Network.is_online() and multiplayer.is_server():
		_fx_remote.rpc(kind, pos)


@rpc("authority", "call_remote", "unreliable")
func _fx_remote(kind: StringName, pos: Vector3) -> void:
	_fx(kind, pos)


func _fx(kind: StringName, pos: Vector3) -> void:
	match kind:
		&"dust":
			FoundryFX.dust(get_parent(), pos)
			Sfx.play(&"ram_thud", pos)
			_art.bump(false)
			Juice.impact(pos, 0.2)
		&"hit":
			FoundryFX.dust(get_parent(), pos)
			Sfx.play(&"hammer_clank", pos)
			_art.bump(true)
			Juice.impact(pos, 0.35, 0.07)
		&"sparks":
			FoundryFX.sparks(get_parent(), pos, 10)
			Sfx.play(&"sparks", pos, -6.0)
		&"sand_burst":
			FoundryFX.sand_burst(get_parent(), pos, BED.x)
			_art.shatter()
			Sfx.play(&"sand_burst", pos, 2.0)
			Sfx.play(&"reveal_fanfare", pos, -2.0, 0.0)
			Juice.reveal(pos)
		&"ready":
			# Cooled: a hiss of steam, a pop and a hop say "smash me now".
			FoundryFX.steam_puff(get_parent(), pos, 0.6)
			Sfx.play(&"steam_hiss", pos, -6.0)
			Sfx.play(&"pop", pos, -2.0, 0.0)
			_art.bump(false)
		&"gong":
			Sfx.play(&"statue_gong", pos, 0.0, 0.03)
			Juice.shake_at(pos, 0.4)
		&"quench":
			# Water on hot sand: a tower of steam over the whole bed (and a second
			# wave a moment later), a long hiss, the flask jumps.
			metal_temperature = minf(metal_temperature, 0.12)
			_steam_wave(pos, 6, 3.0)
			get_tree().create_timer(0.22).timeout.connect(_steam_wave.bind(pos, 4, 2.4))
			Sfx.play(&"steam_blast", pos, 0.0, 0.05)
			_art.bump(true)
			Juice.impact(pos, 0.45, 0.05)
		&"explode":
			for k in 5:
				FoundryFX.steam_puff(get_parent(), pos + Vector3(randf_range(-0.7, 0.7), 0.1, randf_range(-0.4, 0.4)), 3.5)
			FoundryFX.sparks(get_parent(), pos + Vector3(0, 0.2, 0), 60)
			Sfx.play(&"steam_blast", pos, 4.0, 0.0)
			Sfx.play(&"sand_burst", pos, 0.0)
			_art.shatter()
			Juice.impact(pos, 0.8, 0.09)
		&"splash":
			FoundryFX.steam_puff(get_parent(), pos, 0.3)
			Sfx.play(&"water_splash", pos, -6.0)


func _steam_wave(pos: Vector3, puffs: int, strength: float) -> void:
	if not is_inside_tree():
		return
	for k in puffs:
		var at := pos + Vector3(randf_range(-BED.x * 0.4, BED.x * 0.4), 0.05, randf_range(-BED.z * 0.35, BED.z * 0.35))
		FoundryFX.steam_puff(get_parent(), at, strength * randf_range(0.8, 1.15))


func _popup_all(pos: Vector3, text: String, color: Color) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world:
		world.popup_all(pos, text, color)
