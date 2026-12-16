class_name MetalTheft
extends Node
## Metal theft in the quarter (stage U21): copper cable from the yard in front of the viaduct and
## catalytic converters from the parked cars (TheftTarget). Stealing makes noise. Whoever hears it
## stops and stares; whoever also sees the thief calls the police (heat, and the officer comes to look);
## an officer near enough hears it himself, and one who sees the work being done gives chase at once
## (PolicePatrol). Some cars have an alarm: it howls for a while, and everybody around looks.
## What was taken is back the next morning. Only in the Schrotthalle; the host decides.

const GROUP := &"metal_theft"
## People see a thief this far by day, and by night (m); they look this long (s), and a witness who
## calls looks longer. The call goes out after CALL_DELAY (s), at most once per place per CALL_GAP (s).
const SIGHT_DAY := 24.0
const SIGHT_NIGHT := 11.0
const STARE := 3.0
const STARE_CALL := 7.0
const CALL_DELAY := 2.5
const CALL_GAP := 25.0
## Heat of a witness's call (TownLaw, less with standing on the street).
const CALL_HEAT := 0.12
## A car alarm: how long it howls (s), how far it is heard (m), its heat.
const ALARM_TIME := 22.0
const ALARM_NOISE := 34.0
const ALARM_HEAT := 0.06
## The things come back at this hour of the next day.
const RESTOCK_HOUR := 6.0
## The gate is shut again only with nobody this near the yard (m).
const GATE_CLEAR := 9.0
## The car parked here with a catalyst worth sawing out: every car of the street (ParkedVehicle);
## these (by their order of parking) have an alarm. A red diode blinks behind their windscreen.
const ALARMED := [1, 3, 5, 7]

## Between halls and in the save file: {day, left = {key: pieces left}}.
static var carried := {}
var targets: Array[TheftTarget] = []
var day := 0
var _calls := {}
var _pending: Array = []
var _alarms: Array = []
var _told := false
## The gate waits to be shut until nobody is near it.
var _gate_due := false


static func of(tree: SceneTree) -> MetalTheft:
	return tree.get_first_node_in_group(GROUP) as MetalTheft if tree else null


## Host: `player` was caught: the work they had begun is undone.
static func interrupt(player: Player) -> void:
	if player == null:
		return
	for node in player.get_tree().get_nodes_in_group(TheftTarget.GROUP):
		var t := node as TheftTarget
		if t._by == player and t.progress > 0.0:
			t.interrupt()


## Host: whether `player` is at work at a theft right now (PolicePatrol).
static func acting(player: Player) -> bool:
	if player == null:
		return false
	for node in player.get_tree().get_nodes_in_group(TheftTarget.GROUP):
		if (node as TheftTarget).busy_by(player):
			return true
	return false


func _init() -> void:
	name = "MetalTheft"


func _ready() -> void:
	add_to_group(GROUP)
	Network.peer_ready.connect(_on_peer_ready)
	var clock := TownClock.of(get_tree())
	day = clock.day if clock else 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--theft="):
			_demo.call_deferred(arg.trim_prefix("--theft="))


## Check pictures: `--theft=yard` buys the tools, cuts the gate open and half empties a drum, the bolt
## cutter at work on the second; `--theft=car` saws at an alarmed car, its alarm howling and a passer-by
## staring; `--theft=loot` lays a copper coil and a catalyst before the player.
func _demo(what: String) -> void:
	await get_tree().create_timer(1.5).timeout
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var me := world.local_player() if world else null
	if me == null:
		return
	world.add_money(400)
	world.upgrades.buy(&"bolt_cutter")
	world.upgrades.buy(&"hacksaw")
	match what:
		"yard":
			var gate := find("yard_gate")
			gate.left = 0
			gate._publish(true)
			var drum := find("yard_drum_1")
			drum.left = 1
			drum._publish(true)
		"car":
			for t in targets:
				if t.kind == TheftTarget.Kind.CATALYST and t.alarm:
					t.progress = 0.45
					t._by = me
					t._publish(true)
					alarm(t)
					# Keeps sawing (the saw shows and strokes) for the picture, however slowly it renders.
					t._worked = Time.get_ticks_msec() / 1000.0 + 1.0e6
					break
		"loot":
			var ahead := me.global_position + me.global_transform.basis.z * 1.4
			for i in 2:
				var kind: StringName = [&"hot_copper", &"hot_catalyst"][i]
				var info: Dictionary = FoundryRules.find_info(kind)
				world.spawn_item(kind, info.color, info.size, 0.4, ahead + Vector3(i * 0.6 - 0.3, 0.4, 0))


## The level adds a target (and its look) under the world; `key` must be the same on every peer.
func add_target(target: TheftTarget) -> void:
	targets.append(target)
	var left: Dictionary = carried.get("left", {})
	if left.has(target.key):
		target.left = clampi(int(left[target.key]), 0, target.full)
	if carried.has("day"):
		day = int(carried.day)


func _exit_tree() -> void:
	carried = to_save()


func find(key: String) -> TheftTarget:
	for t in targets:
		if t.key == key:
			return t
	return null


# --- Noise and witnesses (host) --------------------------------------------------------------------

## How far people see a thief now (m).
func sight() -> float:
	return SIGHT_NIGHT if TownClock.is_night(get_tree()) else SIGHT_DAY


## Host: noise at `at` that carries `radius` metres, made by `thief` (null: a car alarm with nobody
## at it) at `target`.
func noise(at: Vector3, radius: float, thief: Player, target: TheftTarget) -> void:
	if not Network.is_sim_authority():
		return
	for node in get_tree().get_nodes_in_group(PolicePatrol.GROUP):
		var cop := node as PolicePatrol
		if cop.on_duty() and cop.state != PolicePatrol.State.CHASE and cop.global_position.distance_to(at) < radius:
			cop.investigate(at)
	var walkers := get_tree().get_first_node_in_group(TownWalkers.ROOT_GROUP) as TownWalkers
	if walkers == null:
		return
	var see := sight()
	for person: Array in walkers.people():
		var where: Vector3 = person[1]
		var d := where.distance_to(at)
		if d > radius:
			continue
		var sees := thief != null and d < see and _clear(where + Vector3(0, 1.6, 0), thief)
		if sees and _may_call(target.key):
			walkers.stare(int(person[0]), at, STARE_CALL, true)
			_calls[target.key] = _now()
			_pending.append({at = at, key = target.key, due = _now() + CALL_DELAY, from = where})
		elif not walkers.staring(int(person[0])):
			walkers.stare(int(person[0]), at, STARE, false)


## Whether the line from `eye` to the thief's middle is free (other people and loose things do not hide).
func _clear(eye: Vector3, thief: Player) -> bool:
	var world := get_tree().get_first_node_in_group(&"world") as Node3D
	if world == null:
		return false
	var space := world.get_world_3d().direct_space_state
	var to := thief.global_position + Vector3(0, 1.0, 0)
	var exclude: Array[RID] = []
	for i in 5:
		var query := PhysicsRayQueryParameters3D.create(eye, to)
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty() or hit.collider == thief:
			return true
		if hit.collider is RigidBody3D or hit.collider is CharacterBody3D:
			exclude.append(hit.rid)
			continue
		return false
	return false


func _may_call(key: String) -> bool:
	return _now() - float(_calls.get(key, -1000.0)) > CALL_GAP


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _physics_process(delta: float) -> void:
	if not Network.is_sim_authority():
		return
	var now := _now()
	for call: Dictionary in _pending.duplicate():
		if now >= float(call.due):
			_pending.erase(call)
			_report(call)
	for a: Dictionary in _alarms.duplicate():
		a.left = float(a.left) - delta
		a.pulse = float(a.pulse) - delta
		var target := a.target as TheftTarget
		if a.pulse <= 0.0 and is_instance_valid(target):
			a.pulse = 1.0
			# The thief, if still at the car, is seen by whoever turns round.
			var thief: Player = target._by if target.busy_by(target._by) else null
			noise(target.interact_point(), ALARM_NOISE, thief, target)
		if a.left <= 0.0:
			_alarms.erase(a)
	_restock()


## A witness's call goes out: heat, and the nearest officer on duty comes to look.
func _report(call: Dictionary) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var law := TownLaw.of(get_tree())
	if law:
		law.add_heat(CALL_HEAT * Reputation.heat_factor(get_tree()))
	var best: PolicePatrol = null
	for node in get_tree().get_nodes_in_group(PolicePatrol.GROUP):
		var cop := node as PolicePatrol
		if cop.on_duty() and cop.state != PolicePatrol.State.CHASE:
			if best == null or cop.global_position.distance_to(call.at) < best.global_position.distance_to(call.at):
				best = cop
	if best:
		best.investigate(call.at)
	if world:
		world.popup_all((call.from as Vector3) + Vector3(0, 2.5, 0), "Ruft die Polizei!", UITheme.BAD)
		world.banner_all("ZEUGE!", UITheme.BAD, "Jemand hat dich gesehen und ruft die Polizei – weg da!")


## Host: the saw has woken a car's alarm.
func alarm(target: TheftTarget) -> void:
	_alarms.append({target = target, left = ALARM_TIME, pulse = 0.0})
	var law := TownLaw.of(get_tree())
	if law:
		law.add_heat(ALARM_HEAT * Reputation.heat_factor(get_tree()))
	if Network.is_online() and multiplayer.is_server():
		_alarm_remote.rpc(target.key, ALARM_TIME)
	else:
		_alarm_remote(target.key, ALARM_TIME)


@rpc("authority", "call_local", "reliable")
func _alarm_remote(key: String, seconds: float) -> void:
	var target := find(key)
	if target == null:
		return
	var car := target.get_node_or_null(^"Car") as CarAlarm
	if car:
		car.howl(seconds)


## Host: a theft is through.
func stolen(target: TheftTarget, thief: Player) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var missions := Missions.of(get_tree())
	if missions:
		missions.open_street()
	match target.kind:
		TheftTarget.Kind.CABLE:
			Missions.report(get_tree(), &"copper_stolen", 1)
		TheftTarget.Kind.CATALYST:
			Missions.report(get_tree(), &"catalyst_stolen", 1)
	if world == null or target.kind == TheftTarget.Kind.GATE:
		return
	var loot: StringName = TheftTarget.LOOT[target.kind]
	world.popup_all(thief.global_position + Vector3(0, 2.0, 0), "%s · Pawn Shop: %d $" % [FoundryRules.find_info(loot).name, FenceCounter.street_price(get_tree(), FoundryRules.black_price(loot))], UITheme.BAD)
	if not _told:
		_told = true
		world.banner_all("METALLDIEBSTAHL", UITheme.BAD, "Kowalski fasst das nicht an · der Pawn Shop zahlt bar – lass dich nicht erwischen")


# --- The next morning (host) -----------------------------------------------------------------------

func _restock() -> void:
	if _gate_due:
		# Shut only with nobody near, so nobody is shut in (or sees it shut by itself).
		var gate := find("yard_gate")
		if gate == null or gate.left >= gate.full:
			_gate_due = false
		elif not _player_near(gate.interact_point(), GATE_CLEAR):
			_gate_due = false
			gate.restock()
	var clock := TownClock.of(get_tree())
	if clock == null or clock.day <= day or clock.hour < RESTOCK_HOUR:
		return
	day = clock.day
	for t in targets:
		if t.left >= t.full:
			continue
		if t.kind == TheftTarget.Kind.GATE:
			_gate_due = true
		else:
			t.restock()


func _player_near(at: Vector3, reach: float) -> bool:
	for node in get_tree().get_nodes_in_group(&"players"):
		if (node as Node3D).global_position.distance_to(at) < reach:
			return true
	return false


# --- Peers and the save file -----------------------------------------------------------------------

func _on_peer_ready(id: int, _level: String) -> void:
	if not is_inside_tree() or not multiplayer.is_server():
		return
	for t in targets:
		t.send_to(id)


func to_save() -> Dictionary:
	var left := {}
	for t in targets:
		if t.left < t.full:
			left[t.key] = t.left
	return {day = day, left = left}


static func save_of(tree: SceneTree) -> Dictionary:
	var theft := of(tree)
	return theft.to_save() if theft else carried


static func load_save(tree: SceneTree, v: Variant) -> void:
	carried = v if typeof(v) == TYPE_DICTIONARY else {}
	var theft := of(tree)
	if theft == null:
		return
	var clock := TownClock.of(tree)
	theft.day = int(carried.get("day", clock.day if clock else theft.day))
	var left: Dictionary = carried.get("left", {})
	for t in theft.targets:
		t.left = clampi(int(left.get(t.key, t.full)), 0, t.full)
		t.progress = 0.0
		t._publish(true)
