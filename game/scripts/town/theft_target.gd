class_name TheftTarget
extends Node3D
## Something in the quarter that can be stolen with a tool (stage U21, MetalTheft): the chain on the
## gate of the cable yard (bolt cutter), a drum of copper cable behind it (bolt cutter) and the
## catalytic converter under a parked car (hacksaw). Whoever owns the tool holds [F] at it; the work
## takes WORK seconds and makes noise all the while (MetalTheft.noise: people stop and stare, a witness
## calls the police, an officer near enough comes to look). When it is through, the loot drops at the
## thief's feet (a gate swings open instead) and the place is empty until the next morning.
## Host decides; peers get progress and what is left for the hint and the look.

const GROUP := &"theft_targets"
enum Kind { GATE, CABLE, CATALYST }
## Per kind: seconds of work, how far the noise carries (m), the tool, the loot, what the hint says
## the work is, and how long it lasts in the hint (verb, noun).
const WORK := {Kind.GATE: 2.6, Kind.CABLE: 6.0, Kind.CATALYST: 9.0}
const NOISE := {Kind.GATE: 10.0, Kind.CABLE: 7.0, Kind.CATALYST: 16.0}
const TOOL := {Kind.GATE: &"bolt_cutter", Kind.CABLE: &"bolt_cutter", Kind.CATALYST: &"hacksaw"}
const LOOT := {Kind.GATE: &"", Kind.CABLE: &"hot_copper", Kind.CATALYST: &"hot_catalyst"}
const DOING := {Kind.GATE: "Kette knacken", Kind.CABLE: "Kupferkabel abkneifen", Kind.CATALYST: "Katalysator absägen"}
const WHAT := {Kind.GATE: "Kette am Tor", Kind.CABLE: "Kabeltrommel", Kind.CATALYST: "Katalysator"}
## As far as a player is offered the work (from the point to their middle).
const USE_RANGE := 2.2
## The noise goes out this often while somebody works (s), and a sound with every stroke or cut.
const NOISE_EVERY := 0.6
const STROKE_EVERY := {Kind.GATE: 0.9, Kind.CABLE: 1.1, Kind.CATALYST: 0.36}

## Emitted on every peer when what is left or the progress changes (the look follows it).
signal changed

var kind := Kind.CABLE
## Its name in MetalTheft's state (and the save file).
var key := ""
## Where the work is done, in the node's own space.
var point := Vector3(0, 0.8, 0)
## Pieces in it when full, and what is left today.
var full := 1
var left := 1
var progress := 0.0
## Only once this one is through (the gate in front of the drums).
var behind: TheftTarget
## The car has an alarm (a catalyst): it goes off soon after the saw starts.
var alarm := false
var _by: Player
var _last_tick := -1000.0
var _noise := 0.0
var _stroke := 0.0
var _sent := 0.0
var _alarmed := false
## When the work last went on (s, this machine's clock): the tool shows only while it goes on.
var _worked := -1000.0
var _left_sent := -1


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(&"interactable")


func interact_point() -> Vector3:
	return to_global(point)


func in_reach(player: Node3D) -> bool:
	return interact_point().distance_to(player.global_position + Vector3(0, 0.9, 0)) < USE_RANGE


func tool() -> StringName:
	return TOOL[kind]


## Whether the way to it is open (the gate in front is through).
func open() -> bool:
	return behind == null or behind.left <= 0


func has_tool() -> bool:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	return world != null and world.has_upgrade(tool())


## Whether `player` worked at it within the last moment (host; PolicePatrol sees a thief at work).
func busy_by(player: Player) -> bool:
	return _by == player and Time.get_ticks_msec() / 1000.0 - _last_tick < 0.35


## Whether somebody is at work at it now (every machine; the tool shows meanwhile).
func busy() -> bool:
	return left > 0 and progress > 0.0 and Time.get_ticks_msec() / 1000.0 - _worked < 0.5


## Host: the work stops (the thief was caught): what was begun is undone.
func interrupt() -> void:
	progress = 0.0
	_last_tick = -1000.0
	_publish(true)


func hint(_player: Node) -> String:
	if left <= 0:
		return "%s – leer, morgen gibt es wieder was" % WHAT[kind] if kind != Kind.GATE else "Tor offen"
	if not open():
		return "%s – erst das Tor aufkriegen" % WHAT[kind]
	if not has_tool():
		var u := _tool_info()
		return "%s – dafür brauchst du %s (Hardware Store, %d $)" % [WHAT[kind], u.get("name", "Werkzeug"), int(u.get("cost", 0))]
	if progress > 0.02:
		return "[F halten] %s … %d %% · LAUT" % [DOING[kind], roundi(progress * 100.0)]
	var more := " · noch %d" % left if full > 1 else ""
	return "[F halten] %s (%s)%s · macht Lärm" % [DOING[kind], _tool_info().get("name", ""), more]


func _tool_info() -> Dictionary:
	for u: Dictionary in Upgrades.CATALOG:
		if u.id == tool():
			return u
	return {}


## Host: [F] goes down at it.
func interact(player: Node) -> void:
	interact_tick(player, 0.0)


## Host: [F] is held at it.
func interact_tick(player: Node, delta: float) -> void:
	if not Network.is_sim_authority() or not (player is Player) or left <= 0 or not open() or not has_tool():
		return
	var p := player as Player
	if not in_reach(p):
		return
	_by = p
	_last_tick = Time.get_ticks_msec() / 1000.0
	_worked = _last_tick
	var theft := MetalTheft.of(get_tree())
	progress += delta / float(WORK[kind])
	_noise -= delta
	if _noise <= 0.0:
		_noise = NOISE_EVERY
		if theft:
			theft.noise(interact_point(), float(NOISE[kind]), p, self)
	_stroke -= delta
	if _stroke <= 0.0:
		_stroke = float(STROKE_EVERY[kind]) * randf_range(0.85, 1.15)
		_fx_all(&"stroke")
	if kind == Kind.CATALYST and alarm and not _alarmed and progress > 0.12:
		_alarmed = true
		if theft:
			theft.alarm(self)
	if progress >= 1.0:
		progress = 0.0
		left -= 1
		_through(p)
	_publish(progress <= 0.0)


## The work is through: the loot drops by the thief, or the gate opens.
func _through(p: Player) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var loot: StringName = LOOT[kind]
	if world and loot != &"":
		var info: Dictionary = FoundryRules.find_info(loot)
		var at := interact_point().lerp(p.global_position + Vector3(0, 0.6, 0), 0.6)
		var item := world.spawn_item(loot, info.color, info.size, 0.4, at)
		if item:
			var out := p.global_position - interact_point()
			out.y = 0.0
			item.apply_central_impulse((out.normalized() * 0.8 + Vector3(0, 1.4, 0)) * item.mass)
	_fx_all(&"through")
	var theft := MetalTheft.of(get_tree())
	if theft:
		theft.stolen(self, p)


## Host: back to full (the next morning).
func restock() -> void:
	left = full
	progress = 0.0
	_alarmed = false
	_publish(true)


func _publish(now: bool) -> void:
	changed.emit()
	if not Network.is_online() or not multiplayer.is_server():
		return
	# What is left (and with it the gate's collider) must arrive; the progress may come and go.
	if left != _left_sent:
		_left_sent = left
		_sent = 0.2
		_sync_reliable.rpc(left, progress)
		return
	_sent -= get_physics_process_delta_time()
	if now or _sent <= 0.0:
		_sent = 0.2
		_sync.rpc(left, progress)


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync(l: int, p: float) -> void:
	if p != progress and p > 0.0:
		_worked = Time.get_ticks_msec() / 1000.0
	left = l
	progress = p
	changed.emit()


## Host: the state for a peer who joins.
func send_to(id: int) -> void:
	_sync_reliable.rpc_id(id, left, progress)


@rpc("authority", "call_remote", "reliable")
func _sync_reliable(l: int, p: float) -> void:
	_sync(l, p)


func _fx_all(what: StringName) -> void:
	if Network.is_online() and multiplayer.is_server():
		_fx.rpc(what)
	else:
		_fx(what)


@rpc("authority", "call_local", "unreliable")
func _fx(what: StringName) -> void:
	var at := interact_point()
	match [kind, what]:
		[Kind.GATE, &"stroke"], [Kind.CABLE, &"stroke"]:
			Sfx.play(&"bolt_snip", at, -4.0, 0.08)
		[Kind.CATALYST, &"stroke"]:
			Sfx.play(&"saw_stroke", at, -2.0, 0.06)
		[Kind.GATE, &"through"]:
			Sfx.play(&"chain_drop", at, -2.0, 0.05)
		[_, &"through"]:
			Sfx.play(&"scrap_clatter", at, -4.0, 0.1)
