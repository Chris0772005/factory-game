class_name TownWalkers
extends Node3D
## People on the far pavement: each walks a fixed round between the shops, goes in, stands at a
## counter or a shop front for a while and comes out again. Looks only: they cannot be spoken to
## and step aside for players and for the officer on the beat instead of bumping into them.
## Every round runs against one clock, so all players see the walkers in the same place; the host
## sends its clock round every few seconds.
## At night (TownClock) every second one has gone home. They go and come back where no player is
## looking, so nobody vanishes or appears in plain sight. That is worked out from the players' places
## and headings, which every machine knows: all of them agree on who is out (cars stop for those).

## The walkers' figures are in this group.
const GROUP := &"town_walkers"
const SPEED := 1.3
const SYNC_EVERY := 4.0
## Within this distance of a player a walker gives way (m), and by how much at most.
const GIVE_WAY := 1.1
const SIDE_STEP := 0.7
## Further off than this (m) a walker may go home or come back even in a player's view.
const FAR := 55.0
## Nearer than this (m) a player notices a walker whichever way they look.
const NEAR := 4.0
## What a player has in view: within this of their heading (as a cosine; wider than any screen, so
## nobody is cut off at its edge).
const VIEW := 0.1

## The walkers' node itself is in this group (DealSpot finds it there).
const ROOT_GROUP := &"town_walkers_root"

var clock := 0.0
## Figures (by model) who are elsewhere for now: a contact of the phone's deals waits at a meeting
## place (DealSpot). Their round goes on by the clock, unseen, like a walker at home at night.
var away := {}
var _rounds: Array = []


func _ready() -> void:
	add_to_group(ROOT_GROUP)
var _sync := 0.0


## A walker of `model` (TownFigure: Casual, Casual_Woman, Worker, Suit ...) in `colors`, who starts
## `offset` seconds into the round and walks at `pace` m/s (below about 1 m/s the people stroll).
## `stops` are [position, seconds to stand there] in walking order, with a third entry where the
## walker should look meanwhile (a point); after the last stop the walker returns to the first.
## Returns the number of the round (for `standing`).
func add_round(model: String, colors: Dictionary, stops: Array, offset := 0.0, pace := SPEED) -> int:
	var legs: Array = []
	var total := 0.0
	for i in stops.size():
		var from: Vector3 = stops[i][0]
		var to: Vector3 = stops[(i + 1) % stops.size()][0]
		var wait: float = stops[i][1]
		var walk := from.distance_to(to) / pace
		var look: Vector3 = stops[i][2] if (stops[i] as Array).size() > 2 else to
		legs.append([total, wait, walk, from, to, look])
		total += wait + walk
	var entry := {legs = legs, total = total, offset = offset, pace = pace, figure = null, side = 0.0, facing = 0.0, home = false, model = model}
	if DisplayServer.get_name() != "headless":
		var figure := TownFigure.make(model, colors)
		add_child(figure)
		# Cars stop for them (TownTraffic).
		figure.add_to_group(GROUP)
		entry.figure = figure
	_rounds.append(entry)
	return _rounds.size() - 1


## Where the walker of round `index` is: [the stop it stands at (-1 while it walks), the seconds it has
## stood there, how many rounds it has finished]. The same on every peer (the rounds run by one clock).
func standing(index: int) -> Array:
	var entry: Dictionary = _rounds[index]
	_where(entry)
	var run := (float(entry.stare_from) if entry.has("stare_until") else clock) + float(entry.offset)
	var t := fposmod(run, float(entry.total))
	var lap := int(floor(run / float(entry.total)))
	var legs: Array = entry.legs
	for i in legs.size():
		var leg: Array = legs[i]
		if t <= float(leg[0]) + float(leg[1]) + float(leg[2]):
			var since := t - float(leg[0])
			return [i if since <= float(leg[1]) else -1, since, lap]
	return [-1, 0.0, lap]


## How far into its round (s) the walker of round `index` reaches stop `stop`.
func time_at(index: int, stop: int) -> float:
	var entry: Dictionary = _rounds[index]
	return float(((entry.legs as Array)[stop] as Array)[0]) - float(entry.offset)


## The figure of round `index` (null on a machine without a screen).
func figure_of(index: int) -> TownFigure:
	return (_rounds[index] as Dictionary).figure as TownFigure


func _physics_process(delta: float) -> void:
	clock += delta
	if Network.is_online() and multiplayer.is_server():
		_sync -= delta
		if _sync <= 0.0:
			_sync = SYNC_EVERY
			_set_clock.rpc(clock, _offsets())
	# Whom the walkers give way to: the players, the officer on the beat and the crew's hired hands.
	var players := get_tree().get_nodes_in_group(&"players") + get_tree().get_nodes_in_group(PolicePatrol.GROUP) \
		+ get_tree().get_nodes_in_group(HiredHand.GROUP)
	var night := TownClock.is_night(get_tree())
	for index in _rounds.size():
		var entry: Dictionary = _rounds[index]
		var figure := entry.figure as TownFigure
		if figure == null:
			continue
		var where := _where(entry)
		var at: Vector3 = where[0]
		var heading: Vector3 = where[1]
		var moving: bool = where[2]
		# Every second one stays at home at night.
		var home := night and index % 2 == 1
		var elsewhere := away.has(entry.model)
		var back := false
		# (Gone to a meeting place: at once, the contact is already standing there.)
		if (home or elsewhere) != bool(entry.home) and (elsewhere or not _in_view(at)):
			home = home or elsewhere
			entry.home = home
			figure.visible = not home
			if home:
				figure.remove_from_group(GROUP)
			else:
				figure.add_to_group(GROUP)
				back = true
		if bool(entry.home):
			continue
		heading.y = 0.0
		var forward := heading.normalized() if heading.length() > 0.01 else Vector3.BACK
		# A player in the way: step to the side that is nearer, and back once past.
		var want := 0.0
		for node in players:
			var rel := (node as Node3D).global_position - at
			rel.y = 0.0
			if rel.length() < GIVE_WAY:
				var across := forward.cross(Vector3.UP).dot(rel)
				want = -signf(across if absf(across) > 0.01 else 1.0) * SIDE_STEP * (1.0 - rel.length() / GIVE_WAY)
		entry.side = move_toward(float(entry.side), want, delta * 1.6)
		figure.global_position = at + forward.cross(Vector3.UP) * float(entry.side)
		entry.facing = lerp_angle(float(entry.facing), atan2(forward.x, forward.z), minf(delta * 7.0, 1.0))
		figure.rotation.y = entry.facing
		figure.animate(delta, forward * float(entry.pace) if moving else Vector3.ZERO)
		_show_stare(entry, figure)
		if back:
			# (Back from home in another place: no gliding across the street in between.)
			figure.reset_physics_interpolation()


## Where the walker of `entry` is now: [place, heading, walking]. A walker who stares at something
## (`stare`) stands where it stopped and looks there.
func _where(entry: Dictionary) -> Array:
	var run := clock
	if entry.has("stare_until"):
		if clock < float(entry.stare_until):
			run = float(entry.stare_from)
		else:
			# The fuss is over: the round goes on from where it stopped.
			entry.offset = float(entry.offset) - (float(entry.stare_until) - float(entry.stare_from))
			entry.erase("stare_until")
			entry.erase("stare_from")
			entry.erase("stare_at")
			entry.erase("calls")
	var t := fposmod(run + float(entry.offset), float(entry.total))
	for leg: Array in entry.legs:
		var start: float = leg[0]
		var wait: float = leg[1]
		var walk: float = leg[2]
		if t > start + wait + walk:
			continue
		var from: Vector3 = leg[3]
		var to: Vector3 = leg[4]
		var k := clampf((t - start - wait) / maxf(walk, 0.01), 0.0, 1.0)
		var moving := t > start + wait and walk > 0.05 and not entry.has("stare_at")
		# Standing: towards what there is to look at. Walking: where the way goes. Staring: at that.
		var heading := (to - from) if moving else ((leg[5] as Vector3) - from)
		if entry.has("stare_at"):
			heading = (entry.stare_at as Vector3) - from.lerp(to, k)
		return [from.lerp(to, k), heading, moving]
	return [Vector3.ZERO, Vector3.BACK, false]


## The people out on the pavement now (not at home, not away at a meeting place): [round, place,
## heading] each. The same on every machine, with or without figures (MetalTheft looks for
## witnesses with it on the host).
func people() -> Array:
	var out: Array = []
	var night := TownClock.is_night(get_tree())
	for index in _rounds.size():
		var entry: Dictionary = _rounds[index]
		if away.has(entry.model) or (night and index % 2 == 1) or (entry.figure != null and bool(entry.home)):
			continue
		var where := _where(entry)
		out.append([index, where[0], where[1]])
	return out


## Whether the walker of round `index` stares at something now.
func staring(index: int) -> bool:
	var entry: Dictionary = _rounds[index]
	return entry.has("stare_until") and clock < float(entry.stare_until)


## Host: the walker of round `index` stops for `seconds` and stares at `at` (a noise, a thief);
## `calls`: and takes out a phone (MetalTheft: a witness who calls the police). Every machine.
func stare(index: int, at: Vector3, seconds: float, calls := false) -> void:
	if index < 0 or index >= _rounds.size():
		return
	var entry: Dictionary = _rounds[index]
	_where(entry)
	# Worked out on the host's clock and sent as it is, so every machine pauses the round alike.
	var from := float(entry.stare_from) if entry.has("stare_until") else clock
	var until := maxf(float(entry.get("stare_until", 0.0)), clock + seconds)
	var call := calls or bool(entry.get("calls", false))
	if Network.is_online() and multiplayer.is_server():
		_stare.rpc(index, at, from, until, call)
	else:
		_stare(index, at, from, until, call)


@rpc("authority", "call_local", "reliable")
func _stare(index: int, at: Vector3, from: float, until: float, calls: bool) -> void:
	if index < 0 or index >= _rounds.size():
		return
	var entry: Dictionary = _rounds[index]
	_where(entry)
	entry.stare_from = from
	entry.stare_until = until
	entry.stare_at = at
	entry.calls = calls


## The sign over a staring walker's head: "!" (yellow), "!!" (red) while calling the police.
func _show_stare(entry: Dictionary, figure: TownFigure) -> void:
	var sign := figure.get_node_or_null(^"Stare") as Label3D
	var on := entry.has("stare_until") and clock < float(entry.stare_until)
	if not on:
		if sign:
			sign.visible = false
		return
	if sign == null:
		sign = Label3D.new()
		sign.name = "Stare"
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.no_depth_test = true
		sign.fixed_size = false
		sign.pixel_size = 0.004
		sign.font_size = 96
		sign.outline_size = 18
		sign.outline_modulate = Color(0, 0, 0, 0.85)
		sign.position = Vector3(0, 2.15, 0)
		figure.add_child(sign)
	sign.visible = true
	var calls := bool(entry.get("calls", false))
	sign.text = "!!" if calls else "!"
	sign.modulate = UITheme.BAD if calls else Color("#ffcf3f")


## Whether a player could see a figure standing at `at`.
func _in_view(at: Vector3) -> bool:
	for node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Node3D
		var rel := at - player.global_position
		rel.y = 0.0
		var away := rel.length()
		if away > FAR:
			continue
		# (A player's figure looks along its +Z.)
		if away < NEAR or player.global_transform.basis.z.dot(rel / away) > VIEW:
			return true
	return false


@rpc("authority", "call_remote", "unreliable")
func _set_clock(host_clock: float, offsets := PackedFloat32Array()) -> void:
	if absf(host_clock - clock) > 0.3:
		clock = host_clock
	# Where each round stands after the stares so far (a peer who joined late missed them).
	if offsets.size() == _rounds.size():
		for i in _rounds.size():
			var entry: Dictionary = _rounds[i]
			if not entry.has("stare_until"):
				entry.offset = offsets[i]


## Every round's offset as the host has it (for `_set_clock`; a staring walker counts as through).
func _offsets() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for entry: Dictionary in _rounds:
		var off := float(entry.offset)
		if entry.has("stare_until"):
			off -= float(entry.stare_until) - float(entry.stare_from)
		out.append(off)
	return out
