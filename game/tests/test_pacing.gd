extends Node
## The first half hour of a new game, played by a bot the way a newcomer would (priority 1 of
## CLAUDE.md: the first 30 minutes): dig at the scrap mountain into the bucket, carry it to Kowalski,
## sell; buy what the guide's letters and the next-step card point to as soon as the money is there
## and the shop is open (bucket, foundry corner, gloves, shovel, magnet). Walking takes the time a
## worker needs for the way. The clock, letters, missions and messages run as in the game (time is stepped, not waited for).
## Prints a timeline and checks that the early goals come within reach: no dead end, money keeps
## coming, the foundry corner within the first minutes.

const MINUTES := 30.0
## Seconds of digging per call (the heap counts grabs by time held).
const STEP := 0.25
## A newcomer's detours: the way takes this much longer than the straight line at walking speed.
const DETOUR := 1.4
## What the bot buys, in this order, once the money is there (the store items only while open).
const PLAN := [&"bucket_big", &"foundry_corner", &"gloves", &"shovel", &"magnet"]

var _failures := 0
var _t := 0.0
var world: GameWorld
var me: Player
var _log: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	# (The finds are random: a fixed seed keeps the printed timeline the same from run to run.)
	seed(12345)
	world = load("res://scenes/scrap_hall.tscn").instantiate()
	add_child(world)
	await _frames(10)
	me = world.local_player()
	var heap := get_tree().get_first_node_in_group(&"scrap_piles") as ScrapMountain
	var bucket := get_tree().get_first_node_in_group(&"scrap_buckets") as ScrapBucket
	var shop := get_tree().get_first_node_in_group(&"scrap_shops") as ScrapShop
	_check(heap != null and bucket != null and shop != null and me != null, "the hall has the mountain, a bucket and the dealer")
	if heap == null or bucket == null or shop == null or me == null:
		_finish()
		return
	var spot := heap.interact_point_for(me)
	var dig_at := Vector3(spot.x, 0.05, spot.z) + (me.global_position - heap._heap_centre()).normalized() * Vector3(1, 0, 1) * 0.8
	var to_shop := _dist(dig_at, shop.global_position)
	var to_store := _dist(dig_at, ScrapHallSet.HARDWARE)
	_note("start: %d $, letter '%s', heap→Kowalski %.0f m, heap→Hardware %.0f m" % [world.money, world.guide.letter().id, to_shop, to_store])
	var letter: StringName = world.guide.letter().id
	var buckets := 0
	var earned := 0
	var hot := 0
	var bought := {}
	var stuck := 0.0
	var corner_at := -1.0
	while _t < MINUTES * 60.0:
		# Dig until the bucket is full.
		me._do_teleport(dig_at)
		bucket.global_position = me.global_position + Vector3(0.8, 0.1, 0)
		await _frames(2)
		var dug := 0.0
		while not bucket.is_full() and heap.stock > 0 and dug < 180.0:
			heap._dig(me, STEP)
			dug += STEP
		await _pass(dug)
		if heap.stock <= 0 and not bucket.is_full():
			# The next load rolls in after a few seconds (ScrapMountain.RELOAD_TIME).
			_note("the scrap mountain is empty, waiting for the next load")
			var waited := 0.0
			while heap.stock <= 0 and waited < 30.0:
				# (The reload counts real frames.)
				_t += 1.0
				await _frames(60)
				waited += 1.0
			_check(heap.stock > 0, "a new load arrives (%.0f s)" % waited)
			if heap.stock > 0:
				continue
		if not bucket.is_full():
			stuck += dug
			_check(false, "the bucket fills within three minutes of digging (%d/%d after %.0f s)" % [bucket.count, bucket.capacity(), dug])
			break
		# Carry it over the street and sell.
		await _walk(to_shop)
		var before := world.money
		shop.buy_bucket(bucket)
		buckets += 1
		earned += world.money - before
		if bucket.hot > 0:
			hot += bucket.hot
			_note("%d hot piece(s) left in the bucket: Kowalski does not take them" % bucket.hot)
			bucket.contents.clear()
			bucket._changed()
		await _walk(to_shop)
		# Buy what is due.
		for id: StringName in PLAN:
			if bought.has(id) or world.upgrades.has(id):
				continue
			# In order: what cannot be paid yet is saved up for (nothing cheaper is bought before it).
			if not world.upgrades.can_buy(id):
				break
			var u: Dictionary = world.upgrades.info(id)
			if u.get("store", false):
				if not TownClock.is_open(get_tree(), &"shops"):
					continue
				await _walk(to_store)
				if not TownClock.is_open(get_tree(), &"shops"):
					await _walk(to_store)
					continue
				world.upgrades.buy(id)
				await _walk(to_store)
			else:
				world.upgrades.buy(id)
			bought[id] = _t
			_note("bought %s for %d $" % [u.name, int(u.cost)])
			if id == &"foundry_corner":
				corner_at = _t
		var now: StringName = world.guide.letter().id
		if now != letter:
			_note("letter '%s' (from '%s')" % [now, letter])
			letter = now
	_note("end: %d buckets, %d $ earned at Kowalski, %d $ in hand, %d hot pieces, letter '%s', clock %s" % [
		buckets, earned, world.money, hot, world.guide.letter().id, TownClock.of(get_tree()).label() if TownClock.of(get_tree()) else "-"])
	for line in _log:
		print(line)
	_check(corner_at >= 0.0 and corner_at < 12.0 * 60.0, "the foundry corner is bought within 12 minutes (%.1f min)" % (corner_at / 60.0))
	_check(bought.has(&"gloves") and bought.has(&"shovel"), "gloves and shovel within the half hour")
	_check(stuck == 0.0, "no dead end at the heap")
	# Digging is the start, the foundry the way up: digging alone must not pay for the whole early tree.
	_check(earned < 3500, "digging alone stays a start: under 3500 $ at Kowalski in 30 minutes (%d $)" % earned)
	# One crucible of cans, cast at grade "Gut", against the same cans at Kowalski.
	var litres := Crucible.CAPACITY
	var cans := ceili(litres / float(FoundryRules.SCRAP[&"scrap_can"].amount))
	var as_scrap := ScrapShop.scrap_pay(cans * FoundryRules.raw_price(&"scrap_can"))
	var as_cast := FoundryRules.price(litres / MoldBox.LITRES_PER_M3 / MoldBox.CAST_THICKNESS, &"alu", 0.5)
	_check(as_cast >= 10 * as_scrap, "a plain aluminium cast pays far more than its cans at Kowalski (%d $ against %d $)" % [as_cast, as_scrap])
	_finish()


## The bot walks `metres` (with a newcomer's detours) and the world runs on meanwhile.
func _walk(metres: float) -> void:
	await _pass(metres * DETOUR / Player.WALK_SPEED)


## `secs` of play go by: the clock runs on by them, and the letters and missions get a few frames to
## look at the world.
func _pass(secs: float) -> void:
	_t += secs
	var clock := TownClock.of(get_tree())
	if clock:
		var left := secs
		while left > 0.0:
			var step := minf(left, 10.0)
			clock._run(step * clock.speed / TownClock.hour_length(clock.hour))
			left -= step
	# The missions' pause between one mission and the next runs by real frames: step it too.
	var missions := Missions.of(get_tree())
	if missions:
		missions._physics_process(secs)
	await _frames(4)


func _dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _note(text: String) -> void:
	_log.append("  %5.1f min  %s" % [_t / 60.0, text])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)


func _finish() -> void:
	print("PACING TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)
