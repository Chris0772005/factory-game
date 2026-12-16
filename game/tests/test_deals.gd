extends Node
## Stage U20, headless: the crew's standing on two ladders and the jobs on the phone.
## Reputation: every countable thing earns points on its ladder, ranks are reached and kept, each rank
## pays off at Kowalski's and the pawnbroker's counters and cools the heat of a shady sale, missions
## count, the points survive the save file and a change of hall. Deals: who writes depends on the rank,
## a message names goods, pay, place and time; accepted, the contact waits at the meeting place
## (the walker of that figure leaves its round) and takes the goods from the hands or the bucket; the
## crew is paid and gains standing, shady deals raise the heat (much more in sight of an officer); a
## missed deadline costs standing; night deals are met at night only; the meeting places are free
## ground; messages survive the save file.

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var world: FoundryLevel = load("res://scenes/scrap_hall.tscn").instantiate()
	add_child(world)
	await _frames(10)
	var me := world.local_player()
	var rep := Reputation.of(get_tree())
	var deals := Deals.of(get_tree())
	var clock := TownClock.of(get_tree())
	_check(me != null and rep != null and deals != null and clock != null, "the hall has standing, the phone's deals and a clock")
	if me == null or rep == null or deals == null or clock == null:
		_finish()
		return
	var traffic := get_tree().get_first_node_in_group(TownTraffic.GROUP) as TownTraffic
	if traffic:
		traffic.free()
	for cop in get_tree().get_nodes_in_group(PolicePatrol.GROUP):
		(cop as Node).set_physics_process(false)
	# Missions finished on the way would add their own points: they wait while the test counts.
	var missions := Missions.of(get_tree())
	missions._wait = [99999.0, 99999.0, 99999.0]
	clock.speed = 0.0
	clock.set_time(1, 10.0)
	# No message comes in by itself while the test writes its own.
	deals._next = 99999.0
	await _standing(world, rep)
	missions._wait = [0.0, 0.0, 0.0]
	await _spots(world, me, deals)
	await _deals(world, me, rep, deals, clock)
	await _save(world, rep, deals)
	_finish()


func _standing(world: FoundryLevel, rep: Reputation) -> void:
	_check(rep.rank(Reputation.TRADE) == 0 and rep.rank(Reputation.STREET) == 0, "a new crew is nobody on both ladders")
	_check(is_equal_approx(Reputation.dealer_factor(get_tree()), 1.0) and is_equal_approx(Reputation.fence_factor(get_tree()), 1.0)
		and is_equal_approx(Reputation.heat_factor(get_tree()), 1.0), "at the first rank prices and heat are as they always were")
	var shop := get_tree().get_first_node_in_group(&"scrap_shops") as ScrapShop
	var fence := get_tree().get_first_node_in_group(TownCounter.GROUP) as TownCounter
	for node in get_tree().get_nodes_in_group(TownCounter.GROUP):
		if node is FenceCounter:
			fence = node
	_check(shop != null and fence is FenceCounter and shop.with_rank(100) == ScrapShop.scrap_pay(100) and fence.price(&"hot_pistol") == FoundryRules.black_price(&"hot_pistol"),
		"Kowalski pays scrap price, the pawnbroker his list price")
	# Honest work counts on the trade ladder, shady sales on the street.
	Missions.report(get_tree(), &"scrap_sold", 10)
	Missions.report(get_tree(), &"dig", 4)
	_check(is_equal_approx(rep.points[Reputation.TRADE], 8.0) and rep.points[Reputation.STREET] == 0.0,
		"ten pieces sold and four finds dug: 8 points on the trade ladder, none on the street (%.1f / %.1f)" % [rep.points[0], rep.points[1]])
	Missions.report(get_tree(), &"hot_sold", 2)
	Missions.report(get_tree(), &"escape", 1)
	_check(is_equal_approx(rep.points[Reputation.STREET], 12.0), "two hot sales count, being let go after dropping the goods does not (%.1f)" % rep.points[1])
	rep.escaped()
	rep.escaped()
	_check(is_equal_approx(rep.points[Reputation.STREET], 32.0), "a real escape counts once, a second one right after does not (%.1f)" % rep.points[1])
	# Machines earn no standing.
	Missions.report(get_tree(), &"scrap_sold", 30, false)
	_check(is_equal_approx(rep.points[Reputation.TRADE], 8.0), "what the skip and the truck sell earns no standing")
	var banners := []
	var listen := func(ladder: int, r: int) -> void: banners.append([ladder, r])
	rep.ranked_up.connect(listen)
	Missions.report(get_tree(), &"weapon_sold", 1)
	_check(rep.rank(Reputation.STREET) == 1 and banners == [[Reputation.STREET, 1]], "a weapon sold makes the crew a known face on the street, once (%s)" % [banners])
	_check(is_equal_approx(Reputation.fence_factor(get_tree()), 1.06) and fence.price(&"hot_pistol") == roundi(85 * 1.06),
		"the pawnbroker pays 6 %% more now (%d $ for the pistol)" % fence.price(&"hot_pistol"))
	_check(is_equal_approx(Reputation.heat_factor(get_tree()), 1.0), "the heat stays as it was at the second rank")
	# Points never fall below the rank reached.
	rep.add(Reputation.STREET, -500.0)
	_check(rep.rank(Reputation.STREET) == 1 and is_equal_approx(rep.points[1], 40.0), "a loss keeps the rank reached (%.1f points)" % rep.points[1])
	rep.add(Reputation.STREET, 81.0)
	_check(rep.rank(Reputation.STREET) == 2 and is_equal_approx(Reputation.heat_factor(get_tree()), 0.93)
		and is_equal_approx(fence.heat_per_piece(), TownLaw.SALE_HEAT * 0.93), "from the third rank on a sale makes 7 %% less heat")
	# A mission done counts on its own ladder.
	var trade := rep.points[0]
	rep.mission_done(1)
	rep.mission_done(2)
	_check(is_equal_approx(rep.points[0], trade + Reputation.MISSION_POINTS) and is_equal_approx(rep.points[1], 121.0 + Reputation.MISSION_POINTS),
		"a business mission counts on the trade ladder, one under the hand on the street")
	rep.add(Reputation.TRADE, 60.0 - rep.points[0])
	_check(rep.rank(Reputation.TRADE) == 1 and shop.with_rank(100) == roundi(ScrapShop.scrap_pay(100) * 1.05), "as a collector Kowalski pays 5 %% more (%d $ for 100 $ list)" % shop.with_rank(100))
	var bucket := get_tree().get_first_node_in_group(&"scrap_buckets") as ScrapBucket
	if bucket:
		bucket.contents = [&"scrap_kettle", &"scrap_ring"] as Array[StringName]
		bucket._changed()
		var money := world.money
		shop.buy_bucket(bucket)
		_check(world.money - money == roundi(ScrapShop.scrap_pay(37) * 1.05), "a bucket at the counter pays the higher price (%d $)" % (world.money - money))
	rep.ranked_up.disconnect(listen)
	await _frames(1)


func _spots(world: FoundryLevel, me: Player, deals: Deals) -> void:
	# (Customers in town, stage U26, have no place in the quarter: their goods go by car.)
	var places := Deals.SPOTS.keys().filter(func(k: StringName) -> bool: return not bool(Deals.SPOTS[k].get("town", false)))
	_check(get_tree().get_nodes_in_group(DealSpot.GROUP).size() == places.size(), "every meeting place has its spot in the quarter")
	var space := world.get_world_3d().direct_space_state
	for key: StringName in places:
		var at: Vector3 = Deals.SPOTS[key].at
		var free := not me.test_move(Transform3D(Basis(), at + Vector3(0, 0.08, 0)), Vector3(0, 0.02, 0))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.0, 0), at + Vector3(0, -0.6, 0)))
		_check(free and not hit.is_empty() and absf((hit.position as Vector3).y) < 0.25,
			"%s: free ground to stand on" % Deals.SPOTS[key].name)
		# And a player can walk up from the street side.
		var face: Vector3 = Deals.SPOTS[key].face
		var from := at + face * 2.2 + Vector3(0, 0.08, 0)
		_check(not me.test_move(Transform3D(Basis(), from), -face * 1.4), "%s: reachable from in front" % Deals.SPOTS[key].name)


func _deals(world: FoundryLevel, me: Player, rep: Reputation, deals: Deals, clock: TownClock) -> void:
	# Who writes: the trade ladder is at rank 1, the street at rank 2.
	var who := deals.writers()
	_check(who.has(&"hilde") and who.has(&"jupp") and who.has(&"rocco") and who.has(&"muetze") and not who.has(&"lena"),
		"Hilde, Jupp, Rocco and Mütze write; Lena only from the third trade rank (%s)" % [who])
	_check(not who.has(&"ohlsen") and not who.has(&"brandt") and not who.has(&"hollaender"), "customers in town write only once the crew has a car")
	var heard := []
	deals.message.connect(func(o: Dictionary) -> void: heard.append(o.id))
	var o := deals.write(&"rocco")
	_check(not o.is_empty() and int(o.state) == Deals.State.OFFER and heard == [o.id] and (o.spot == &"passage" or o.spot == &"alley")
		and FoundryRules.is_hot(o.kind) and String(o.text).contains(FoundryRules.find_info(o.kind).name),
		"Rocco writes: hot goods, a hidden place, the goods named in the text (%s)" % o.get("text", ""))
	_check(not deals.writers().has(&"rocco"), "one message at a time per contact")
	o.night = false
	o.kind = &"hot_plates"
	o.count = 2
	o.pay = deals.pay_for(&"rocco", &"hot_plates", 2, false)
	var fence_now := FenceCounter.street_price(get_tree(), 30)
	_check(int(o.pay) == roundi(fence_now * 2 * 1.5 / 5.0) * 5 and fence_now > 30,
		"two plates pay half as much again as the pawnbroker pays this crew (%d $, he pays %d $ each)" % [int(o.pay), fence_now])
	# Declined, then a new one accepted.
	deals.answer(int(o.id), false)
	_check(int(o.state) == Deals.State.DECLINED and deals.writers().has(&"rocco"), "declined, Rocco may write again")
	o = deals.write(&"rocco")
	o.night = false
	o.kind = &"hot_plates"
	o.count = 2
	o.spot = &"passage"
	deals.answer(int(o.id), true)
	_check(int(o.state) == Deals.State.ACTIVE and is_equal_approx(float(o.until), deals.now() + float(Deals.CONTACTS.rocco.hours)),
		"accepted, the deal holds for %.1f game hours" % float(Deals.CONTACTS.rocco.hours))
	var spot := deals.spot_node(&"passage")
	var walkers := get_tree().get_first_node_in_group(TownWalkers.ROOT_GROUP) as TownWalkers
	await _frames(2)
	_check(spot != null and spot.deal().get("id", -1) == o.id and walkers != null and walkers.away.has("Casual"),
		"Rocco waits in the passage, his walk round the quarter paused (%s %s %s)" % [spot.deal() if spot else "-", walkers.away if walkers else "-", o])
	# By hand: one plate from the hands, let go in front of him.
	var info := FoundryRules.find_info(&"hot_plates")
	var plate := world.spawn_item(&"hot_plates", info.color, info.size, 0.3, spot.global_position + Vector3(0, 1.0, -1.5))
	await _frames(2)
	me._do_teleport(spot.global_position + Vector3(0, 0.06, -0.6))
	await _frames(4)
	me.facing = 0.0
	me.rotation.y = 0.0
	plate.global_position = me.global_position + Vector3(0, 1.0, 0.5)
	plate.linear_velocity = Vector3.ZERO
	await _frames(2)
	me.grab(plate)
	await _frames(3)
	_check(me.toss_target(plate) == spot and spot.toss_hint(plate).contains("Rocco"), "with a plate in hand Rocco is where it goes (%s)" % spot.toss_hint(plate))
	var other := world.spawn_item(&"hot_pistol", Color.BLACK, Vector3(0.2, 0.1, 0.05), 0.3, Vector3(0, 0.5, 4))
	_check(not spot.toss_accepts(other), "he does not take what he did not ask for")
	other.queue_free()
	var money := world.money
	var heat0 := TownLaw.of(get_tree()).heat
	var street := rep.points[1]
	me.release()
	await _frames(3)
	_check(not is_instance_valid(plate) and int(o.done) == 1 and int(o.state) == Deals.State.ACTIVE and world.money == money,
		"one of two handed over: nothing paid yet")
	# The second from the bucket.
	var bucket := get_tree().get_first_node_in_group(&"scrap_buckets") as ScrapBucket
	bucket.contents = [&"hot_plates", &"junk_bolt"] as Array[StringName]
	bucket._changed()
	bucket.global_position = me.global_position + Vector3(0, 1.0, 0.5)
	await _frames(2)
	me.grab(bucket)
	await _frames(3)
	_check(bucket.held_hint(me).contains("Rocco übergeben"), "with the bucket in hand [F] hands over (%s)" % bucket.held_hint(me))
	var jobs := Missions.of(get_tree())
	jobs.done[2] = 4
	jobs.progress[2] = 0
	jobs._wait = [0.0, 0.0, 0.0]
	_check(jobs.current(2).get("stat", &"") == &"deal_done", "the missions ask for a deal (%s)" % jobs.current(2).get("text", ""))
	bucket.use_start(me)
	await _frames(3)
	var pay := int(o.pay)
	_check(int(o.state) == Deals.State.DONE and bucket.contents == ([&"junk_bolt"] as Array[StringName]),
		"the second plate comes out of the bucket and the deal is done")
	_check(world.money - money >= pay and rep.points[1] > street + Deals.DONE_POINTS, "the crew is paid (%d $) and gains standing on the street" % (world.money - money))
	var law := TownLaw.of(get_tree())
	_check(law.heat > heat0 and law.heat - heat0 < 0.06, "a handover out of sight makes a little heat (%.3f)" % (law.heat - heat0))
	_check(jobs.done[2] == 5, "and counts for the mission")
	me.release()
	await _frames(3)
	_check(spot.deal().is_empty() and not walkers.away.has("Casual"), "Rocco goes back to his round")
	# In sight of an officer much more heat.
	var cop := get_tree().get_first_node_in_group(PolicePatrol.GROUP) as Node3D
	var o2 := deals.write(&"rocco")
	o2.night = false
	o2.kind = &"hot_plates"
	o2.count = 1
	o2.spot = &"passage"
	deals.answer(int(o2.id), true)
	await _frames(2)
	if cop:
		cop.global_position = spot.global_position + Vector3(0, 0, -2.0)
	var h1 := law.heat
	var plate2 := world.spawn_item(&"hot_plates", info.color, info.size, 0.3, spot.global_position + Vector3(0, 1.0, -0.5))
	await _frames(1)
	_check(spot.toss_place(plate2), "handed over next to the officer")
	_check(cop == null or law.heat - h1 > 0.2, "an officer close by sees it: the heat jumps (%.2f)" % (law.heat - h1))
	# An honest job from the bucket: three pipes for Jupp.
	var j := deals.write(&"jupp")
	j.kind = &"scrap_pipe"
	j.count = 3
	j.pay = deals.pay_for(&"jupp", &"scrap_pipe", 3, false)
	deals.answer(int(j.id), true)
	await _frames(2)
	var shop_spot := deals.spot_node(&"hardware")
	_check(shop_spot.deal().get("id", -1) == j.id and walkers.away.has("Mechanic"), "Jupp waits in front of the hardware store")
	bucket.contents = [&"scrap_pipe", &"scrap_pipe", &"scrap_pipe", &"scrap_can"] as Array[StringName]
	bucket._changed()
	money = world.money
	var trade := rep.points[0]
	jobs.done[1] = 7
	jobs.progress[1] = 0
	jobs._wait = [0.0, 0.0, 0.0]
	var h2 := law.heat
	_check(shop_spot.take_from(bucket) == 3 and int(j.state) == Deals.State.DONE and bucket.contents == ([&"scrap_can"] as Array[StringName]),
		"three pipes out of the bucket, the job is done")
	_check(world.money - money >= int(j.pay) and int(j.pay) == 60 and rep.points[0] > trade, "Jupp pays four times Kowalski's price (%d $) and the crew gains standing as traders" % int(j.pay))
	_check(is_equal_approx(law.heat, h2) and jobs.progress[1] == 1, "an honest job makes no heat and counts for the business mission")
	# A deadline missed.
	var late := deals.write(&"hilde")
	deals.answer(int(late.id), true)
	trade = rep.points[0]
	late.until = deals.now() - 0.1
	await _frames(2)
	_check(int(late.state) == Deals.State.FAILED and rep.points[0] < trade, "Hilde gave up waiting: the deal fell through and cost standing")
	# A message nobody answered runs out without a loss.
	var stale := deals.write(&"hilde")
	stale.until = deals.now() - 0.1
	trade = rep.points[0]
	await _frames(2)
	_check(int(stale.state) == Deals.State.EXPIRED and is_equal_approx(rep.points[0], trade), "an unanswered message runs out at no cost")
	# A night deal: by day nobody is at the place, at night he is.
	var night := deals.write(&"muetze")
	night.night = true
	night.spot = &"viaduct_w"
	deals.answer(int(night.id), true)
	_check(fposmod(float(night.until), 24.0) == TownClock.NIGHT_UNTIL and float(night.until) > deals.now(), "a night deal holds until five in the morning")
	await _frames(2)
	var arch := deals.spot_node(&"viaduct_w")
	_check(not deals.present(night) and arch.hint(me).contains("nachts"), "by day the place stays empty (%s)" % arch.hint(me))
	clock.set_time(clock.day, 22.0)
	await _frames(2)
	_check(deals.present(night) and walkers.away.has("Worker"), "at night Mütze waits under the viaduct")
	# Two deals never meet at one place: with both of Rocco's places taken, he does not write.
	for key: StringName in [&"passage", &"alley"]:
		deals.offers.append({id = 900 + deals.offers.size(), who = &"jupp", kind = &"scrap_pipe", count = 1, done = 0, spot = key,
			night = false, pay = 10, text = "", state = Deals.State.OFFER, until = deals.now() + 5.0})
	_check(deals.write(&"rocco").is_empty(), "both of Rocco's places are taken: no message from him")
	deals.offers = deals.offers.filter(func(x: Dictionary) -> bool: return int(x.id) < 900)
	# Offers from the generator respect the limit.
	deals._next = 0.0
	await _frames(3)
	_check(deals.open_count() <= Deals.MAX_OPEN, "never more than %d open messages (%d)" % [Deals.MAX_OPEN, deals.open_count()])
	deals._next = 99999.0
	clock.set_time(clock.day, 10.0)


func _save(world: FoundryLevel, rep: Reputation, deals: Deals) -> void:
	var r := rep.to_save()
	var d := deals.to_save()
	# Through JSON, as the save file does.
	var r2: Variant = JSON.parse_string(JSON.stringify(r))
	var d2: Variant = JSON.parse_string(JSON.stringify(d))
	var points := rep.points.duplicate()
	var open := deals.open_count()
	rep.points[0] = 0.0
	rep.points[1] = 0.0
	deals.offers.clear()
	rep.load_save(r2)
	Deals.load_save(get_tree(), d2)
	_check(absf(rep.points[0] - points[0]) < 0.11 and absf(rep.points[1] - points[1]) < 0.11, "the standing comes back from the save file")
	_check(deals.open_count() == open and open > 0 and deals.offers.all(func(o: Dictionary) -> bool: return o.who is StringName and o.kind is StringName),
		"open messages and running deals come back from the save file (%d)" % open)
	# Between halls: the points go with the crew.
	rep._exit_tree()
	_check(Reputation.carried.size() == 2 and absf(float(Reputation.carried[0]) - rep.points[0]) < 0.01, "a hall left behind hands its standing on")
	Reputation.carried = []
	Deals.carried = {}
	await _frames(1)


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
	print("DEALS TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)
