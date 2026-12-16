class_name Reputation
extends Node
## What the quarter thinks of the crew, on two ladders (stage U20). "Handwerk" grows with honest
## work: digging, selling to Kowalski, casting, parcels, the stall, honest jobs from the phone.
## "Straße" grows with the side business: hot goods under the counter, weapons from the workbench,
## escapes from the police, deals at the meeting places. Each ladder has six ranks; a rank once
## reached is kept (points never fall below it). Every rank pays off at once (better prices, less
## heat) and the next contacts write to the crew's phone (Deals).
##
## Stations report as before with `Missions.report`; that also hands the stat to `note` here, so
## every countable thing in the game earns standing without a second call. Host counts, peers
## mirror the points for the phone and the HUD. The points live in the save file and, between
## halls, in `carried` (only the Schrotthalle has the quarter, but castings sold elsewhere count).

const GROUP := &"reputation"
enum { TRADE, STREET }

## The two ladders: name, colour, and the ranks with the points from which they hold and what they
## bring (`perk`, one line on the phone and in the banner).
const LADDERS := [
	{name = "Handwerk", color = Color("#5bb8e8"), ranks = [
		{name = "Schrottwühler", at = 0, perk = "Aufträge von Oma Hilde und Jupp"},
		{name = "Sammler", at = 60, perk = "Kowalski zahlt 5 % mehr"},
		{name = "Altmetallhändler", at = 180, perk = "Kowalski zahlt 10 % mehr · Lena schreibt dir"},
		{name = "Handwerker", at = 420, perk = "Kowalski zahlt 15 % mehr · Nebenjobs zahlen 15 % mehr"},
		{name = "Gießmeister", at = 900, perk = "Kowalski zahlt 20 % mehr · Nebenjobs zahlen 30 % mehr"},
		{name = "Fabrikant", at = 1800, perk = "Kowalski zahlt 25 % mehr · Nebenjobs zahlen 45 % mehr"},
	]},
	{name = "Straße", color = Color("#e5533d"), ranks = [
		{name = "Unbekannt", at = 0, perk = "Rocco schreibt dir"},
		{name = "Bekanntes Gesicht", at = 40, perk = "Pawn Shop zahlt 6 % mehr · Mütze schreibt dir"},
		{name = "Kleiner Fisch", at = 120, perk = "Pawn Shop zahlt 12 % mehr · 7 % weniger Fahndung"},
		{name = "Lieferant", at = 300, perk = "Pawn Shop zahlt 18 % mehr · 14 % weniger Fahndung"},
		{name = "Mittelsmann", at = 650, perk = "Pawn Shop zahlt 24 % mehr · 21 % weniger Fahndung"},
		{name = "Strippenzieher", at = 1300, perk = "Pawn Shop zahlt 30 % mehr · 28 % weniger Fahndung"},
	]},
]

## Points per counted thing (Missions.report): [Handwerk, Straße]. What is not here earns nothing.
const POINTS := {
	&"dig": [0.5, 0.0],
	&"scrap_sold": [0.6, 0.0],
	&"cast_sold": [6.0, 0.0],
	&"stall_sold": [3.0, 0.0],
	&"restored": [8.0, 0.0],
	&"trip": [3.0, 0.0],
	&"antique_sold": [5.0, 0.0],
	&"parcel": [8.0, 0.0],
	&"lot_won": [10.0, 0.0],
	&"handed_in": [5.0, 0.0],
	&"heap": [30.0, 0.0],
	&"upgrade": [10.0, 0.0],
	&"wage": [1.0, 0.0],
	&"diner": [1.0, 0.0],
	&"hot_sold": [0.0, 6.0],
	&"hot_sold_night": [0.0, 3.0],
	&"craft": [0.0, 4.0],
	&"weapon_sold": [0.0, 15.0],
	&"copper_stolen": [0.0, 4.0],
	&"catalyst_stolen": [0.0, 9.0],
}
## A real escape (the officer lost the player who still had the goods on him, PolicePatrol): this much
## on the street, at most once per ESCAPE_GAP seconds. (Dropping the goods to be let go earns nothing:
## that could be done again and again.)
const ESCAPE_POINTS := 20.0
const ESCAPE_GAP := 120.0
## A finished mission: this much on the ladder of its track (tracks 0 and 1 honest, 2 under the hand).
const MISSION_POINTS := 15.0
## Price bonus per rank: Kowalski (Handwerk), the pawnbroker (Straße); honest jobs from rank 3 on.
const DEALER_BONUS := 0.05
const FENCE_BONUS := 0.06
const JOB_BONUS := 0.15
## Heat from shady sales is this much smaller per rank from rank 2 on.
const HEAT_CUT := 0.07
## Points are sent to the peers at most this often (s); rank changes go at once.
const SYNC_EVERY := 0.5

signal changed
signal ranked_up(ladder: int, rank: int)

## Points on each ladder.
var points: Array[float] = [0.0, 0.0]
## Between halls: the points of the last hall (the next one starts from them).
static var carried: Array = []
var _dirty := false
var _since := 0.0
var _last_escape := -INF


static func of(tree: SceneTree) -> Reputation:
	return tree.get_first_node_in_group(GROUP) as Reputation if tree else null


## Rank (0..5) on `ladder` for `pts` points.
static func rank_for(ladder: int, pts: float) -> int:
	var ranks: Array = LADDERS[ladder].ranks
	var r := 0
	for i in ranks.size():
		if pts + 0.0001 >= float(ranks[i].at):
			r = i
	return r


## Rank on `ladder` now, 0 where there is no reputation (tests, halls being built).
static func rank_in(tree: SceneTree, ladder: int) -> int:
	var rep := of(tree)
	return rep.rank(ladder) if rep else 0


## What Kowalski pays more (a factor, 1.0 at the first rank).
static func dealer_factor(tree: SceneTree) -> float:
	return 1.0 + DEALER_BONUS * rank_in(tree, TRADE)


## What the pawnbroker pays more.
static func fence_factor(tree: SceneTree) -> float:
	return 1.0 + FENCE_BONUS * rank_in(tree, STREET)


## What honest jobs from the phone pay more.
static func job_factor(tree: SceneTree) -> float:
	return 1.0 + JOB_BONUS * maxi(0, rank_in(tree, TRADE) - 2)


## What is left of the heat of a shady sale.
static func heat_factor(tree: SceneTree) -> float:
	return 1.0 - HEAT_CUT * maxi(0, rank_in(tree, STREET) - 1)


func _init() -> void:
	name = "Reputation"


func _ready() -> void:
	add_to_group(GROUP)
	Network.peer_ready.connect(_on_peer_ready)
	if carried.size() == 2:
		points[0] = float(carried[0])
		points[1] = float(carried[1])


func _exit_tree() -> void:
	carried = points.duplicate()


func rank(ladder: int) -> int:
	return rank_for(ladder, points[ladder])


## [points into the current rank, points the rank spans] (-1 span at the top).
func progress(ladder: int) -> Array:
	var ranks: Array = LADDERS[ladder].ranks
	var r := rank(ladder)
	var from := float(ranks[r].at)
	if r + 1 >= ranks.size():
		return [points[ladder] - from, -1.0]
	return [points[ladder] - from, float(ranks[r + 1].at) - from]


## Host: something countable happened (see POINTS).
func note(stat: StringName, amount := 1) -> void:
	var p: Array = POINTS.get(stat, [])
	if p.is_empty():
		return
	add(TRADE, float(p[0]) * amount)
	add(STREET, float(p[1]) * amount)


## Host: the police lost a player who still carried the goods.
func escaped() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_escape < ESCAPE_GAP:
		return
	_last_escape = now
	add(STREET, ESCAPE_POINTS)


## Host: a mission of track `t` is done.
func mission_done(t: int) -> void:
	add(STREET if t == 2 else TRADE, MISSION_POINTS)


## Host: `amount` points on `ladder` (negative takes some away, never below the rank reached).
func add(ladder: int, amount: float) -> void:
	if amount == 0.0 or not Network.is_sim_authority():
		return
	# Behind the main menu the hall only stands as a backdrop: nothing counts there.
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld if is_inside_tree() else null
	if world and world.attract_mode:
		return
	var before := rank(ladder)
	var floor_at := float(LADDERS[ladder].ranks[before].at)
	points[ladder] = maxf(floor_at, points[ladder] + amount)
	var after := rank(ladder)
	_dirty = true
	if after > before:
		_publish()
		for r in range(before + 1, after + 1):
			_announce(ladder, r)
	changed.emit()


func _announce(ladder: int, r: int) -> void:
	ranked_up.emit(ladder, r)
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null or world.attract_mode:
		return
	var ladder_info: Dictionary = LADDERS[ladder]
	var rank_info: Dictionary = (ladder_info.ranks as Array)[r]
	world.banner_all("AUFGESTIEGEN · %s" % String(rank_info.name).to_upper(), ladder_info.color,
		"%s Rang %d · %s" % [ladder_info.name, r + 1, rank_info.perk])


func _physics_process(delta: float) -> void:
	if not _dirty or not Network.is_sim_authority():
		return
	_since += delta
	if _since >= SYNC_EVERY:
		_publish()


func _publish() -> void:
	_dirty = false
	_since = 0.0
	if Network.is_online() and multiplayer.is_server():
		_sync.rpc(points[0], points[1])


func _on_peer_ready(id: int, _level: String) -> void:
	if is_inside_tree() and multiplayer.is_server():
		_sync.rpc_id(id, points[0], points[1])


@rpc("authority", "call_remote", "reliable")
func _sync(trade: float, street: float) -> void:
	var before := [rank(TRADE), rank(STREET)]
	points[0] = trade
	points[1] = street
	for ladder in 2:
		if rank(ladder) > int(before[ladder]):
			ranked_up.emit(ladder, rank(ladder))
	changed.emit()


func to_save() -> Dictionary:
	return {trade = snappedf(points[0], 0.1), street = snappedf(points[1], 0.1)}


func load_save(v: Variant) -> void:
	if typeof(v) != TYPE_DICTIONARY:
		return
	points[0] = maxf(0.0, float(v.get("trade", 0.0)))
	points[1] = maxf(0.0, float(v.get("street", 0.0)))
	_dirty = true
	changed.emit()


## The save data whether or not a hall with a reputation is loaded (between halls: `carried`).
static func save_of(tree: SceneTree) -> Dictionary:
	var rep := of(tree)
	if rep:
		return rep.to_save()
	if carried.size() == 2:
		return {trade = float(carried[0]), street = float(carried[1])}
	return {}
