class_name TownClock
extends Node
## The time of day in the quarter (stage U17). A day of the game lasts 18 minutes: from 7 in the
## morning until 7 in the evening an hour takes a minute, the evening and the night pass twice as
## fast. The shops are open from 7 until 20 o'clock (the scrap dealer, the pawn shop, the police and
## the diner have their own hours, see HOURS); from 21 until 5 o'clock it is night for the rules of
## the game: the fence pays more for hot goods, a second patrol walks the street, fewer people and
## cars are about and nobody comes to the crew's stall.
## The host keeps the time and tells the others every few seconds and when they arrive; every peer
## lets it run on in between. The day and the hour go into the save file. A level without a clock
## (the later halls) has broad daylight: every question below is then answered as at noon.
## What the eye sees of the time (sky, sun, lamps, windows) is TownSky's and TownLights' business.
## Comparison pictures: Schedule I (lamps on at dusk, a readable night), Supermarket Simulator and
## Thief Simulator 2 (the clock in the HUD).

const GROUP := &"town_clocks"
## From DAY_FROM until DAY_UNTIL an hour of the game takes DAY_HOUR seconds, otherwise NIGHT_HOUR.
const DAY_FROM := 7.0
const DAY_UNTIL := 19.0
const DAY_HOUR := 60.0
const NIGHT_HOUR := 30.0
## Night for the rules of the game.
const NIGHT_FROM := 21.0
const NIGHT_UNTIL := 5.0
## When the places of the quarter are open: [from, until) on the 24-hour clock (until < from: over
## midnight). Who is not named here is always open.
const HOURS := {
	&"shops": [7.0, 20.0],
	&"diner": [6.0, 23.0],
	&"stall": [7.0, 20.0],
}
## A new game begins at this hour of the first day.
const START_HOUR := 8.0
## What every question is answered with in a level without a clock.
const NOON := 12.0
const SYNC_EVERY := 4.0

## A full hour has begun.
signal struck(hour: int)
## Night has fallen (true) or the day has begun (false), for the rules of the game.
signal night_changed(night: bool)
## The clock was set (a save was loaded, the host told the time): whoever follows it catches up.
signal jumped

## Day and hour when the crew was last in the quarter. A hall without a clock keeps them for the
## save file, and the clock starts from them when the crew comes back.
static var last := {}

var day := 1
var hour := START_HOUR
## How fast the time runs (1 = as described above; 0 = it stands still, for check pictures).
var speed := 1.0
## False for a clock that is only scenery (behind the main menu): its time is not saved.
var keeps := true
var _sync_in := 0.0
var _night := false


static func of(tree: SceneTree) -> TownClock:
	return tree.get_first_node_in_group(GROUP) as TownClock if tree else null


## The hour of the day, 0 up to 24 (noon in a level without a clock).
static func hour_of(tree: SceneTree) -> float:
	var clock := of(tree)
	return clock.hour if clock else NOON


## Whether it is night for the rules of the game.
static func is_night(tree: SceneTree) -> bool:
	return between(hour_of(tree), NIGHT_FROM, NIGHT_UNTIL)


## Whether the place `what` (a key of HOURS) is open now. A place without hours always is.
static func is_open(tree: SceneTree, what: StringName) -> bool:
	if not HOURS.has(what):
		return true
	var span: Array = HOURS[what]
	return between(hour_of(tree), float(span[0]), float(span[1]))


## "geschlossen – öffnet um 7 Uhr" for the place `what`, for a hint.
static func closed_text(what: StringName) -> String:
	var span: Array = HOURS.get(what, [0.0, 24.0])
	return "geschlossen – öffnet um %s" % hour_text(float(span[0]))


## Host: whether the place `what` is shut now. If so, "Geschlossen" pops up at `at` for everybody
## (for a counter's `interact`: `if TownClock.shut(...): return`).
static func shut(tree: SceneTree, what: StringName, at: Vector3) -> bool:
	if is_open(tree, what):
		return false
	var world := tree.get_first_node_in_group(&"world") as GameWorld
	if world:
		var span: Array = HOURS[what]
		world.popup_all(at, "Geschlossen bis %s" % hour_text(float(span[0])), UITheme.BAD)
	return true


## Whether `at` lies in [from, until) on the 24-hour clock (until < from: over midnight).
static func between(at: float, from: float, until: float) -> bool:
	if from <= until:
		return at >= from and at < until
	return at >= from or at < until


## "7 Uhr", "20:30 Uhr".
static func hour_text(at: float) -> String:
	var minutes := roundi(at * 60.0) % (24 * 60)
	if minutes % 60 == 0:
		return "%d Uhr" % (minutes / 60)
	return "%d:%02d Uhr" % [minutes / 60, minutes % 60]


## "21:40" (in steps of ten minutes: a clock that runs a minute a second would flicker).
static func clock_text(at: float) -> String:
	var minutes := (int(at * 60.0) / 10 * 10) % (24 * 60)
	return "%02d:%02d" % [minutes / 60, minutes % 60]


## For the save file: the day and the hour. (In a hall without a clock: those of the last visit.)
static func to_save(tree: SceneTree) -> Dictionary:
	var clock := of(tree)
	if clock and clock.keeps:
		# (Rounded down: 23.999 must not become hour 24 of the same day.)
		last = {"day": clock.day, "hour": floorf(clock.hour * 100.0) / 100.0}
	return last.duplicate()


## Host: the clock goes on from where the save file left it.
static func load_save(tree: SceneTree, v: Variant) -> void:
	if typeof(v) != TYPE_DICTIONARY or not Network.is_sim_authority():
		return
	var saved: Dictionary = v
	if not saved.has("hour"):
		return
	last = {"day": maxi(1, int(saved.get("day", 1))), "hour": fposmod(float(saved.get("hour", START_HOUR)), 24.0)}
	var clock := of(tree)
	if clock:
		clock.set_time(int(last.day), float(last.hour))


func _init() -> void:
	name = "TownClock"


func _ready() -> void:
	add_to_group(GROUP)
	if keeps and not last.is_empty() and Network.is_sim_authority():
		day = int(last.day)
		hour = float(last.hour)
	_night = between(hour, NIGHT_FROM, NIGHT_UNTIL)
	Network.peer_ready.connect(_on_peer_ready)
	# The time shows at the top of the screen (not behind the main menu).
	if keeps and DisplayServer.get_name() != "headless":
		add_child(ClockHud.new())


## Host: sets the clock (a loaded save, a check picture, a test).
func set_time(to_day: int, to_hour: float) -> void:
	if not Network.is_sim_authority():
		return
	_put(to_day, to_hour)
	_publish()


func _put(to_day: int, to_hour: float) -> void:
	day = maxi(1, to_day)
	hour = fposmod(to_hour, 24.0)
	var night := between(hour, NIGHT_FROM, NIGHT_UNTIL)
	if night != _night:
		_night = night
		night_changed.emit(night)
	jumped.emit()


## Seconds an hour of the game takes at the hour `at`.
static func hour_length(at: float) -> float:
	return DAY_HOUR if at >= DAY_FROM and at < DAY_UNTIL else NIGHT_HOUR


## "Tag 3 · 21:40".
func label() -> String:
	return "Tag %d · %s" % [day, clock_text(hour)]


func _physics_process(delta: float) -> void:
	if speed > 0.0:
		_run(delta * speed / hour_length(hour))
	if Network.is_online() and multiplayer.is_server():
		_sync_in -= delta
		if _sync_in <= 0.0:
			_publish()


## The clock runs on by `hours` (a part of an hour).
func _run(hours: float) -> void:
	var before := int(hour)
	hour += hours
	if hour >= 24.0:
		hour -= 24.0
		day += 1
	if int(hour) != before:
		struck.emit(int(hour))
	var night := between(hour, NIGHT_FROM, NIGHT_UNTIL)
	if night != _night:
		_night = night
		night_changed.emit(night)


func _publish() -> void:
	_sync_in = SYNC_EVERY
	if Network.is_online() and multiplayer.is_server():
		_sync.rpc(day, hour, speed)


## A player has arrived in the level: the time goes to that one at once.
func _on_peer_ready(id: int, _level: String) -> void:
	if Network.is_online() and multiplayer.is_server():
		_sync.rpc_id(id, day, hour, speed)


@rpc("authority", "call_remote", "reliable")
func _sync(to_day: int, to_hour: float, at_speed: float) -> void:
	speed = at_speed
	# How far this clock is behind the host's (hours). Only a real difference is a jump: between two
	# messages the clocks of two machines drift by a few game seconds, and a clock that is a little
	# behind simply runs on to the host's time (one that is a little ahead is left alone).
	var behind := float(to_day - day) * 24.0 + (to_hour - hour)
	if absf(behind) > 0.05:
		_put(to_day, to_hour)
	elif behind > 0.0:
		_run(behind)
