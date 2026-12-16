extends Node
## Day and night in the quarter (stage U17), headless: the clock runs (an hour a minute by day, twice
## as fast at night), says the hour in words and goes into the save file. After 20 o'clock the
## hardware store, the bank, the post office and the labour exchange serve nobody; the diner closes
## at 23; the scrap dealer and the pawn shop never do. At night the pawnbroker pays half as much
## again, which counts for a mission of its own, a second officer comes out of the station and goes
## back in at 5, and fewer cars come. The light: by day no lamp is on, at night all of them are, and
## the three skies always add up to one.
## From the review: an hour just before midnight is saved as that day's; the stall says when nobody
## buys and its keeper earns nothing then; the next-step card sends nobody to a shut shop; the hint
## for hot goods in the hands quotes the night price; two officers after one player make one arrest
## and no escape; a save from before the night mission keeps its mission; and who is in a player's
## view does not go home.

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	TownClock.last = {}
	var world: GameWorld = load("res://scenes/scrap_hall.tscn").instantiate()
	add_child(world)
	await _frames(10)
	var tree := get_tree()
	var me := world.local_player()
	var clock := TownClock.of(tree)
	var missions := Missions.of(tree)
	var night_cop := world.get_node_or_null(^"NightPatrol") as PolicePatrol
	var day_cop := world.get_node_or_null(^"Patrol") as PolicePatrol
	var fence: FenceCounter = null
	for node in tree.get_nodes_in_group(TownCounter.GROUP):
		if node is FenceCounter:
			fence = node
	var gloves: ToolOffer = null
	for node in tree.get_nodes_in_group(ToolOffer.GROUP):
		if (node as ToolOffer).upgrade == &"gloves":
			gloves = node
	var loans := tree.get_first_node_in_group(BankCounter.GROUP) as BankCounter
	var post := tree.get_first_node_in_group(PostOffice.GROUP) as PostOffice
	var coffee: DinerCounter = null
	for node in tree.get_nodes_in_group(DinerCounter.GROUP):
		if (node as DinerCounter).kind == &"coffee":
			coffee = node
	var digger := HiredHand.of(tree, &"digger")
	var bucket := tree.get_first_node_in_group(&"scrap_buckets") as ScrapBucket
	_check(me != null and clock != null and missions != null and night_cop != null and day_cop != null and fence != null and gloves != null
		and loans != null and post != null and coffee != null and digger != null and bucket != null,
		"the quarter has a clock, two officers and its shops")
	if me == null or clock == null or missions == null or night_cop == null or day_cop == null or fence == null or gloves == null \
			or loans == null or post == null or coffee == null or digger == null or bucket == null:
		_finish()
		return
	var traffic := tree.get_first_node_in_group(TownTraffic.GROUP) as TownTraffic
	day_cop.set_physics_process(false)
	_check(night_cop.state == PolicePatrol.State.OFF and not night_cop.on_duty() and not night_cop.is_in_group(PolicePatrol.GROUP)
		and not night_cop.visible and night_cop.collision_layer == 0 and day_cop.on_duty() and day_cop.is_in_group(PolicePatrol.GROUP),
		"by day one officer walks the beat; the second is in the station")

	# --- The clock -------------------------------------------------------------------------------
	_check(clock.day == 1 and is_equal_approx(snappedf(clock.hour, 0.1), TownClock.START_HOUR) and not TownClock.is_night(tree),
		"a new game begins at 8 in the morning of the first day (%s)" % clock.label())
	var before := clock.hour
	await _frames(120)
	_check(absf((clock.hour - before) - 2.0 / TownClock.DAY_HOUR) < 0.004, "by day an hour takes a minute (%.4f h in 2 s)" % (clock.hour - before))
	clock.set_time(1, 22.0)
	before = clock.hour
	await _frames(120)
	_check(absf((clock.hour - before) - 2.0 / TownClock.NIGHT_HOUR) < 0.008, "at night it takes half a minute (%.4f h in 2 s)" % (clock.hour - before))
	clock.speed = 0.0
	_check(TownClock.between(23.0, 21.0, 5.0) and TownClock.between(4.9, 21.0, 5.0) and not TownClock.between(5.0, 21.0, 5.0)
		and not TownClock.between(20.9, 21.0, 5.0) and TownClock.between(7.0, 7.0, 20.0) and not TownClock.between(20.0, 7.0, 20.0),
		"a span of hours may run over midnight; it ends just before its last hour")
	_check(TownClock.hour_text(7.0) == "7 Uhr" and TownClock.hour_text(20.5) == "20:30 Uhr" and TownClock.clock_text(21.69) == "21:40"
		and TownClock.clock_text(0.0) == "00:00", "the hour in words (%s, %s, %s)" % [TownClock.hour_text(7.0), TownClock.hour_text(20.5), TownClock.clock_text(21.69)])
	clock.set_time(3, 21.7)
	_check(clock.label() == "Tag 3 · 21:40", "the clock's label (%s)" % clock.label())
	# Midnight: the next day begins, and every full hour is struck.
	var struck: Array[int] = []
	var nights: Array[bool] = []
	clock.struck.connect(func(h: int) -> void: struck.append(h))
	clock.night_changed.connect(func(n: bool) -> void: nights.append(n))
	clock.set_time(3, 23.9)
	clock._run(0.2)
	_check(clock.day == 4 and clock.hour < 0.2 and struck == [0], "over midnight the next day begins (day %d, %.2f h, struck %s)" % [clock.day, clock.hour, struck])
	clock.set_time(4, 4.95)
	clock._run(0.1)
	_check(nights == [false] and not TownClock.is_night(tree), "at 5 the night is over for the rules (%s)" % [nights])
	clock.set_time(4, 20.95)
	clock._run(0.1)
	_check(nights == [false, true] and TownClock.is_night(tree), "at 21 it begins (%s)" % [nights])
	# The save file.
	clock.set_time(5, 13.25)
	var saved := TownClock.to_save(tree)
	_check(int(saved.get("day", 0)) == 5 and is_equal_approx(float(saved.get("hour", 0.0)), 13.25), "day and hour go into the save file (%s)" % [saved])
	clock.set_time(5, 23.999)
	saved = TownClock.to_save(tree)
	_check(int(saved.get("day", 0)) == 5 and float(saved.get("hour", 99.0)) < 24.0 and float(saved.get("hour", 0.0)) > 23.9,
		"a moment before midnight is still that day's hour in the save file (%s)" % [saved])
	_check(clock.struck.get_connections().size() >= 1, "the level saves at every full hour")
	clock.set_time(1, 8.0)
	TownClock.load_save(tree, {"day": 7, "hour": 22.5})
	_check(clock.day == 7 and is_equal_approx(clock.hour, 22.5), "and come back out of it (%s)" % clock.label())
	TownClock.load_save(tree, {"nothing": 1})
	TownClock.load_save(tree, "rubbish")
	_check(clock.day == 7 and is_equal_approx(clock.hour, 22.5), "a save file without a clock leaves the time alone")
	_check(ClockHud.note_at(12.0)[0] == "Läden offen bis 20 Uhr" and ClockHud.note_at(19.5)[0] == "Läden schließen um 20 Uhr"
		and ClockHud.note_at(20.5)[0] == "Läden zu bis 7 Uhr" and String(ClockHud.note_at(23.0)[0]).begins_with("Nacht")
		and ClockHud.note_at(5.5)[0] == "Läden zu bis 7 Uhr", "the HUD says what the hour means (%s | %s)" % [ClockHud.note_at(19.5)[0], ClockHud.note_at(23.0)[0]])

	# --- The light -------------------------------------------------------------------------------
	var sums_ok := true
	var hour := 0.0
	while hour < 24.0:
		var now := TownSky.look(hour)
		sums_ok = sums_ok and is_equal_approx(float(now.day) + float(now.dusk) + float(now.night), 1.0) and float(now.sun_energy) >= 0.0
		hour += 0.125
	_check(sums_ok, "at every hour the three skies add up to one")
	_check(is_zero_approx(TownSky.dark(12.0)) and is_equal_approx(TownSky.dark(23.0), 1.0) and is_equal_approx(TownSky.dark(2.0), 1.0)
		and not TownSky.lamps_on(12.0) and not TownSky.lamps_on(17.9) and TownSky.lamps_on(20.0) and TownSky.lamps_on(3.0) and not TownSky.lamps_on(8.0),
		"no lamp burns by day, all of them at night")
	var noon := TownSky.look(12.0)
	var midnight := TownSky.look(0.0)
	_check(is_equal_approx(float(noon.day), 1.0) and not bool(noon.moon) and is_equal_approx(float(noon.sun_energy), TownSky.SUN_ENERGY)
		and is_equal_approx(float(midnight.night), 1.0) and bool(midnight.moon) and float(midnight.sun_energy) < 0.5,
		"the sun at noon, a faint moon at midnight")
	# Sun, glow and moon stand in the sky where their light comes from. (Measured in the pictures:
	# the day's sun stands at 0.592 of the panorama's width.)
	var day_sun := _sky_place(GarageLighting.DAY_SUN.x, GarageLighting.DAY_SUN.y)
	var late := TownSky.look(18.0)
	var late_sun := fposmod(_sky_place(float(late.sun_pitch), float(late.sun_yaw)) + float(late.day_turn), 1.0)
	_check(_turn_apart(day_sun, 0.592) < 0.01 and is_zero_approx(float(noon.day_turn)) and _turn_apart(late_sun, 0.592) < 0.01,
		"the day's sky has its sun where the sunlight comes from, and it sinks with it (%.3f, at six %.3f)" % [day_sun, late_sun])
	var evening := TownSky.look(19.4)
	var morning := TownSky.look(6.1)
	var glow_west := fposmod(_sky_place(float(evening.sun_pitch), float(evening.sun_yaw)) + float(evening.dusk_turn), 1.0)
	var glow_east := fposmod(_sky_place(float(morning.sun_pitch), float(morning.sun_yaw)) + float(morning.dusk_turn), 1.0)
	_check(not bool(evening.moon) and not bool(morning.moon) and float(evening.sun_yaw) < -70.0 and float(morning.sun_yaw) > 60.0
		and _turn_apart(glow_west, TownSky.DUSK_GLOW_U) < 0.02 and _turn_apart(glow_east, TownSky.DUSK_GLOW_U) < 0.02,
		"the glow stands where the sun goes down, and in the morning where it comes up (%.3f, %.3f of %.3f)" % [glow_west, glow_east, TownSky.DUSK_GLOW_U])
	var moon_at := fposmod(_sky_place(float(midnight.sun_pitch), float(midnight.sun_yaw)) + float(midnight.night_turn), 1.0)
	_check(_turn_apart(moon_at, TownSky.MOON_U) < 0.005 and is_equal_approx(-float(midnight.sun_pitch), TownSky.MOON_UP),
		"the moon of the night sky stands where the moonlight comes from (%.3f of %.3f)" % [moon_at, TownSky.MOON_U])
	_check(TownLights.panes_lit(0, 23.0) and TownLights.panes_lit(1, 23.0) and not TownLights.panes_lit(1, 2.0) and not TownLights.panes_lit(2, 0.0)
		and not TownLights.panes_lit(0, 12.0), "the windows go dark one after the other, and none is lit by day")

	# --- Opening hours ---------------------------------------------------------------------------
	world.add_money(500 - world.money)
	clock.set_time(1, 20.5)
	_check(not TownClock.is_open(tree, &"shops") and TownClock.is_open(tree, &"diner") and not TownClock.is_open(tree, &"stall")
		and TownClock.is_open(tree, &"dealer"), "at half past eight the shops are shut, the diner is not, and who has no hours never is")
	var stall := tree.get_first_node_in_group(YardStall.GROUP) as YardStall
	var keeper := HiredHand.of(tree, &"keeper")
	var money := world.money
	_check(stall != null and keeper != null and stall.hint(me).contains("Feierabend") and stall.hint(me).contains("ab 7 Uhr"),
		"the stall says that nobody buys in the evening (%s)" % (stall.hint(me) if stall else "no stall"))
	if stall and keeper:
		keeper._wage_left = 0.5
		keeper._wage(1.0)
		keeper.note = HiredHand.Note.SERVING
		_check(world.money == money and is_equal_approx(keeper._wage_left, 0.5) and keeper._note_text().contains("Feierabend"),
			"its keeper has the evening off and earns nothing (%s)" % keeper._note_text())
	# The next-step card: the shovel can be paid, but the hardware store is shut.
	var uncle := tree.get_first_node_in_group(&"guides") as Guide
	var shovel_letter := -1
	for i in uncle.letters().size():
		if (uncle.letters()[i] as Dictionary).id == &"shovel":
			shovel_letter = i
	uncle.load_index(shovel_letter)
	var tip := NextStepCard.next_step(world)
	_check(shovel_letter >= 0 and tip.contains("öffnet erst um 7 Uhr") and not (NextStepCard.target is ToolOffer),
		"the next step does not send the crew to a shut shop (%s)" % tip)
	me._do_teleport(Vector3(gloves.global_position.x, 0.06, gloves.global_position.z - 1.15))
	await _frames(5)
	gloves.interact(me)
	_check(not world.has_upgrade(&"gloves") and world.money == money and gloves.hint(me).contains("geschlossen – öffnet um 7 Uhr"),
		"the hardware store sells nothing after hours (%s)" % gloves.hint(me))
	me._do_teleport(loans.global_position + Vector3(0, 0.06, -0.55))
	await _frames(5)
	loans.interact(me)
	loans.interact(me)
	_check(world.bank.debt == 0 and world.money == money and loans.hint(me).contains("geschlossen"), "the bank lends nothing (%s)" % loans.hint(me))
	post.set_orders([&"scrap_kettle", &"scrap_can", &"scrap_ring"])
	var info: Dictionary = FoundryRules.find_info(&"scrap_kettle")
	var kettle := world.spawn_item(&"scrap_kettle", info.color, info.size, 0.4, post.toss_point())
	bucket.contents = [&"scrap_can", &"junk_bolt"] as Array[StringName]
	bucket._changed()
	_check(stall != null and stall.toss_hint(kettle).contains("erst wieder ab 7 Uhr"), "who carries a find to the stall at night reads when it sells again (%s)" % (stall.toss_hint(kettle) if stall else "no stall"))
	_check(not post.toss_accepts(kettle) and not post.toss_place(kettle) and is_instance_valid(kettle) and post.take_from(bucket) == 0
		and bucket.count == 2 and world.money == money and post.hint(me).contains("geschlossen") and post.bucket_hint(bucket).contains("geschlossen"),
		"the post office takes nothing in, by hand or from the bucket (%s)" % post.hint(me))
	digger.interact(me)
	_check(digger.state == HiredHand.State.WAITING and world.money == money and digger.hint(me).contains("geschlossen"),
		"nobody is hired at the labour exchange (%s)" % digger.hint(me))
	me._do_teleport(coffee.global_position + Vector3(0, 0.06, -0.75))
	await _frames(5)
	coffee.interact(me)
	_check(world.money == money - 4, "Molly still pours coffee at half past eight")
	clock.set_time(1, 23.5)
	CrewBoost.of(tree).left.clear()
	money = world.money
	coffee.interact(me)
	_check(world.money == money and coffee.hint(me).contains("geschlossen – öffnet um 6 Uhr"), "at half past eleven she has closed (%s)" % coffee.hint(me))
	# In the morning everything is open again.
	clock.set_time(2, 7.0)
	tip = NextStepCard.next_step(world)
	_check(tip.contains("HARDWARE Store kaufen") and NextStepCard.target is ToolOffer, "in the morning it does (%s)" % tip)
	if stall and keeper:
		money = world.money
		keeper._wage_left = 0.5
		keeper._wage(1.0)
		_check(world.money == money - int(keeper.info().wage) and not stall.hint(me).contains("Feierabend"),
			"and the stall keeper's wage runs again (%d $)" % (money - world.money))
	_check(stall != null and not stall.toss_hint(kettle).contains("erst wieder") and stall.toss_hint(kettle).contains("Kunden zahlen"), "by day the stall names the price alone (%s)" % (stall.toss_hint(kettle) if stall else "no stall"))
	_check(post.toss_accepts(kettle) and post.take_from(bucket) == 1 and bucket.count == 1, "at 7 the post office takes the can out of the bucket")
	_check(post.toss_place(kettle), "and the kettle over the counter")
	me._do_teleport(Vector3(gloves.global_position.x, 0.06, gloves.global_position.z - 1.15))
	await _frames(5)
	gloves.interact(me)
	_check(world.has_upgrade(&"gloves"), "and the hardware store sells the gloves")
	money = world.money
	digger.interact(me)
	_check(digger.state == HiredHand.State.COMING and world.money == money - 60, "and Hugo is hired")
	digger.dismiss()

	# --- The night price ---------------------------------------------------------------------------
	clock.set_time(2, 12.0)
	var by_day := fence.price(&"hot_pistol")
	_check(by_day == FoundryRules.black_price(&"hot_pistol") and not fence.hint(me).contains("Nachtpreis:") and fence.hint(me).contains("nachts"),
		"by day the pawnbroker pays his usual price and says when he pays more (%s)" % fence.hint(me))
	clock.set_time(2, 23.0)
	_check(fence.price(&"hot_pistol") == roundi(by_day * FenceCounter.NIGHT_BONUS) and fence.price(&"hot_pistol") > by_day and fence.hint(me).contains("Nachtpreis"),
		"at night he pays half as much again (%d $ instead of %d $)" % [fence.price(&"hot_pistol"), by_day])
	missions.done[2] = 3
	missions.progress[2] = 0
	_check(missions.current(2).stat == &"hot_sold_night", "a mission asks for sales at night (%s)" % missions.current(2).text)
	# A save from before this mission: the same mission in the same round (0 hot goods, 1 weapons
	# or - without the workbench - the escape, 2 the escape, 3 the cast weapon, 4 hot goods again).
	# Since U20 the phone's deal mission stands behind the night sales, since U21 the two thefts behind
	# it: later places are three on.
	_check(Missions._moved(2, 0, 5) == 0 and Missions._moved(2, 1, 5) == 1 and Missions._moved(2, 2, 5) == 2 and Missions._moved(2, 3, 5) == 7
		and Missions._moved(2, 4, 5) == 8 and Missions._moved(2, 7, 5) == 11 and Missions._moved(2, 8, 6) == 11,
		"a save from before keeps its mission (%d %d %d %d %d, %d)" % [Missions._moved(2, 0, 5), Missions._moved(2, 1, 5), Missions._moved(2, 2, 5),
			Missions._moved(2, 3, 5), Missions._moved(2, 4, 5), Missions._moved(2, 7, 5)])
	var old_list: Array = (Missions.TRACKS[2].list as Array).filter(func(m: Dictionary) -> bool: return not m.stat in [&"hot_sold_night", &"deal_done", &"copper_stolen", &"catalyst_stolen"])
	var kept := true
	for at in old_list.size():
		kept = kept and (Missions.TRACKS[2].list as Array)[Missions._moved(2, at, old_list.size())] == old_list[at]
	# (Nobody lands on the new one by a skipped mission either: the one before it needs nothing.)
	_check(kept and not ((Missions.TRACKS[2].list as Array)[2] as Dictionary).has("needs"), "place by place, and none is handed the new mission instead")
	bucket.contents = [&"junk_gear", &"hot_pistol", &"hot_plates"] as Array[StringName]
	bucket._changed()
	money = world.money
	var done := missions.total
	var night_pay := fence.price(&"hot_pistol") + fence.price(&"hot_plates")
	fence.take_bucket(bucket)
	await _frames(5)
	_check(world.money - money >= night_pay and bucket.hot == 0 and bucket.count == 1 and missions.total == done + 1,
		"two pieces at night: %d $ over the counter, the mission is done (+%d $ in all)" % [night_pay, world.money - money])
	clock.set_time(2, 12.0)
	missions.done[2] = 3
	missions.progress[2] = 0
	missions._wait[2] = 0.0
	_check(missions.current(2).get("stat", &"") == &"hot_sold_night", "(the same mission is asked again)")
	bucket.contents = [&"hot_pistol"] as Array[StringName]
	bucket._changed()
	fence.take_bucket(bucket)
	_check(missions.progress[2] == 0, "a sale by day does not count for it")

	# --- The night patrol --------------------------------------------------------------------------
	# (He was out during the nights above: by day he walks back in first.)
	_check(await _until(func() -> bool: return not night_cop.on_duty(), 90.0) and not night_cop.visible and night_cop.collision_layer == 0,
		"by day the second officer is back in the station")
	clock.set_time(2, 21.5)
	await _frames(10)
	_check(night_cop.on_duty() and night_cop.is_in_group(PolicePatrol.GROUP) and night_cop.visible and night_cop.collision_layer != 0
		and night_cop.global_position.distance_to(night_cop.post) < 1.5, "at night he comes out of the station's door (%s)" % night_cop.global_position)
	_check(await _until(func() -> bool: return night_cop.state == PolicePatrol.State.PATROL or night_cop.state == PolicePatrol.State.LOOK, 20.0)
		and absf(night_cop.global_position.z - (ScrapHallSet.BEAT_Z + 1.0)) < 0.6, "and walks to his beat (%s)" % night_cop.global_position)
	# Two officers after the same player: one arrest, and no escape on top of it.
	var law := TownLaw.of(tree)
	var spot := Vector3(0.0, 0.05, ScrapHallSet.BEAT_Z)
	day_cop.global_position = spot
	day_cop.rotation.y = PI * 0.5
	night_cop.global_position = spot + Vector3(0, 0, 1.0)
	var pistol := world.spawn_item(&"hot_pistol", Color.WHITE, Vector3(0.2, 0.13, 0.04), 0.4, spot + Vector3(3.0, 1.0, 0.5))
	me._do_teleport(spot + Vector3(3.0, 0, 0.5))
	await _frames(3)
	me.grab(pistol)
	await _frames(3)
	_check(not TownLaw.carried_hot(me).is_empty() and world.held_hint(me).contains("(Nachtpreis)")
		and world.held_hint(me).contains("%d $" % fence.price(&"hot_pistol")), "hot goods in the hands: the hint quotes the night price (%s)" % world.held_hint(me))
	world.add_money(300)
	missions.done[2] = 2
	missions.progress[2] = 0
	missions._wait[2] = 0.0
	law.heat = 0.0
	var missions_done := missions.total
	day_cop._start_chase(me)
	night_cop._start_chase(me)
	_check(missions.current(2).get("stat", &"") == &"escape" and day_cop._partners() == ([night_cop] as Array[PolicePatrol])
		and night_cop._partners() == ([day_cop] as Array[PolicePatrol]), "both officers are after the same one")
	day_cop.set_physics_process(true)
	var arrested := await _until(func() -> bool: return TownLaw.carried_hot(me).is_empty(), 10.0)
	# (Longer than an officer needs to let somebody empty-handed go.)
	await _frames(int((PolicePatrol.EMPTY_HANDS_TIME + 1.5) * 60.0))
	_check(arrested and day_cop.state != PolicePatrol.State.CHASE and night_cop.state != PolicePatrol.State.CHASE
		and missions.total == missions_done and missions.progress[2] == 0 and law.heat < TownLaw.CAUGHT_HEAT + TownLaw.ESCAPE_HEAT * 0.5,
		"one arrests, the other turns back: no escape is counted (missions %d, heat %.3f)" % [missions.total - missions_done, law.heat])
	# Empty-handed with both after them: let go once, not twice.
	day_cop._blind = 0.0
	night_cop._blind = 0.0
	law.heat = 0.0
	day_cop._start_chase(me)
	night_cop._start_chase(me)
	await _frames(int((PolicePatrol.EMPTY_HANDS_TIME + 1.5) * 60.0))
	_check(missions.total == missions_done + 1 and law.heat > 0.0 and law.heat < TownLaw.ESCAPE_HEAT * 1.5
		and day_cop.state != PolicePatrol.State.CHASE and night_cop.state != PolicePatrol.State.CHASE,
		"let go by both: one escape (missions %d, heat %.3f)" % [missions.total - missions_done, law.heat])
	day_cop.set_physics_process(false)
	# Who is in a player's view stays out; behind their back, or far off, a walker may go home.
	var crowd := world.get_node_or_null(^"TownWalkers") as TownWalkers
	if crowd:
		me._do_teleport(Vector3(0.0, 0.05, 15.0))
		await _frames(3)
		var ahead := me.global_transform.basis.z
		var here := me.global_position
		_check(crowd._in_view(here + ahead * 12.0) and not crowd._in_view(here - ahead * 12.0) and crowd._in_view(here - ahead * 2.0)
			and not crowd._in_view(here + ahead * (TownWalkers.FAR + 5.0)), "a walker ahead of a player stays; behind them or far off he may go home")
	else:
		_check(false, "the quarter has walkers")
	clock.set_time(3, 5.5)
	_check(await _until(func() -> bool: return not night_cop.on_duty(), 90.0) and not night_cop.visible and not night_cop.is_in_group(PolicePatrol.GROUP),
		"at 5 he walks back and is gone (%s)" % night_cop.global_position)

	# --- Fewer cars at night -------------------------------------------------------------------------
	if traffic:
		clock.set_time(3, 23.0)
		for car in traffic._cars.duplicate():
			traffic._remove_car(car)
		for i in 8:
			traffic._spawn_in = 0.0
			await _frames(150)
		_check(traffic.count() >= 1 and traffic.count() <= TownTraffic.NIGHT_CARS, "at night at most two cars are on their way (%d)" % traffic.count())
	_finish()


func _until(cond: Callable, timeout_s: float) -> bool:
	for i in int(timeout_s * 60):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Where the engine reads a sky panorama (share of its width) for the direction from which a light
## turned by `pitch` and `yaw` (degrees, as DirectionalLight3D.rotation_degrees) shines: it shines
## along its -z, and the sky is read at atan2(x, -z) of the direction looked in.
static func _sky_place(pitch: float, yaw: float) -> float:
	var from := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0)).z
	return fposmod(atan2(from.x, -from.z) / TAU, 1.0)


## How far two places on a panorama are apart, the short way round (share of its width).
static func _turn_apart(a: float, b: float) -> float:
	return absf(fposmod(a - b + 0.5, 1.0) - 0.5)


func _check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)


func _finish() -> void:
	TownClock.last = {}
	print("DAYNIGHT TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)
