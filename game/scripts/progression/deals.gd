class_name Deals
extends Node
## Jobs on the phone (stage U20). People of the quarter write to the crew: honest side jobs (Oma Hilde
## wants an old candlestick, Jupp the mechanic needs copper pipe) and shady deals (Rocco takes stolen
## number plates in the passage, Mütze a pistol under the viaduct, at night). A message names the
## goods, the pay, the meeting place and how long it holds. Accepted on the phone (PhoneUI), the
## contact waits at the place (DealSpot) until the deadline; whoever brings the goods there hands them
## over (from the hands or with [F] from the bucket) and the crew is paid, with standing on the
## ladder of the job (Reputation). A deal pays more than the shop for the same goods, honest jobs
## more than the post office; shady deals carry the risk of the street: the meeting places are
## where the patrol does not look, but a handover in sight of an officer raises the heat a lot.
## A missed deadline costs a little standing.
##
## Who writes depends on the rank (CONTACTS.rank). The contacts are the people walking the quarter
## (TownWalkers): while one waits at a meeting place, their round is paused (`TownWalkers.away`).
## Host decides; offers go to every peer (reliable, on change and to whoever joins).

const GROUP := &"deals"
enum State { OFFER, ACTIVE, DONE, FAILED, DECLINED, EXPIRED }

## Meeting places: where a contact waits (on the ground) and how the message names it.
const SPOTS := {
	&"diner": {name = "vor Mollys Diner", at = Vector3(-16.3, 0, 20.75), face = Vector3(0, 0, -1)},
	&"hardware": {name = "vor dem Werkzeugladen", at = Vector3(-32.4, 0, 20.75), face = Vector3(0, 0, -1)},
	&"bank": {name = "vor der Bank", at = Vector3(32.4, 0, 20.75), face = Vector3(0, 0, -1)},
	&"passage": {name = "im Durchgang beim Scrap Dealer", at = Vector3(-3.0, 0, 25.8), face = Vector3(0, 0, -1)},
	&"alley": {name = "in der Gasse neben der Bank", at = Vector3(27.8, 0, 25.6), face = Vector3(0, 0, -1)},
	&"viaduct_w": {name = "unter dem Viadukt, West", at = Vector3(-15.2, 0, 38.9), face = Vector3(0, 0, -1)},
	&"viaduct_e": {name = "unter dem Viadukt, Ost", at = Vector3(21.0, 0, 38.9), face = Vector3(0, 0, -1)},
	# Customers in town (stage U26): nobody waits in the quarter; the goods go in the boot of the
	# crew's car and are delivered on the next trip through the eastern boom (CarTrip, OwnCar).
	&"town": {name = "in der Stadt (mit dem Auto)", at = Vector3(44.5, 0, 39.7), face = Vector3(0, 0, 1), town = true},
}

## The people who write. ladder: Reputation.TRADE (honest) or STREET; rank: from which rank on they
## write; model: their figure (the walker of that model steps out of its round while they wait);
## spots: where they meet; wants: what they ask for; count: [min, max] pieces; factor: pay per piece
## against the list price (FoundryRules.raw_price for honest goods, the pawnbroker for hot goods); hours: how
## long an accepted job holds (game hours); night: chance that the deal is for the night only
## (21 to 5 o'clock, pays NIGHT_PAY more); lines: what they write (%s = the goods); car: writes only
## once the crew owns a car (customers in town, stage U26: bigger orders, delivered by car trip).
const CONTACTS := {
	&"hilde": {name = "Oma Hilde", ladder = 0, rank = 0, model = "Granny", spots = [&"diner"],
		wants = [&"scrap_candle", &"scrap_trophy", &"scrap_kettle", &"scrap_bikebell"], count = [1, 2], factor = 4.0, hours = 4.0,
		lines = ["Mein Enkel hat Geburtstag. Hast du %s für mich? Ich zahle gut.",
			"Für meine Vitrine suche ich %s. Ich warte bei Molly.",
			"Kannst du mir %s besorgen? Bring es mir vorbei, ich hab Kuchen."]},
	&"jupp": {name = "Jupp", ladder = 0, rank = 0, model = "Mechanic", spots = [&"hardware"],
		wants = [&"scrap_pipe", &"junk_gear", &"junk_spring", &"scrap_key"], count = [3, 5], factor = 4.0, hours = 3.0,
		lines = ["Mir fehlen %s für eine Reparatur. Bring sie zum Werkzeugladen.",
			"Hab einen Kunden mit kaputter Heizung. Ich brauch %s, schnell.",
			"Kannst du %s aus dem Schrott fischen? Zahl besser als Kowalski."]},
	&"lena": {name = "Lena", ladder = 0, rank = 2, model = "Casual_Woman", spots = [&"bank"],
		wants = [&"scrap_ring", &"scrap_coin", &"scrap_tooth"], count = [1, 1], factor = 4.5, hours = 4.0,
		lines = ["Ich restauriere alten Schmuck. Hast du %s? Treffen vor der Bank.",
			"Ein Kunde sucht %s. Wenn du so etwas findest, zahle ich das Vierfache."]},
	&"rocco": {name = "Rocco", ladder = 1, rank = 0, model = "Casual", spots = [&"passage", &"alley"],
		wants = [&"hot_plates", &"hot_shiv", &"hot_gearknuckle", &"hot_baton", &"hot_cashbox", &"hot_copper"], count = [1, 2], factor = 1.5, hours = 2.5,
		night = 0.25,
		lines = ["Yo. Brauch %s. Keine Fragen. Komm allein.",
			"Hab einen Käufer für %s. Du lieferst, ich zahl bar.",
			"Ein Kumpel sucht %s. Bring's vorbei, aber pass auf die Bullen auf."]},
	&"muetze": {name = "Mütze", ladder = 1, rank = 1, model = "Worker", spots = [&"viaduct_w", &"viaduct_e", &"alley"],
		wants = [&"hot_pistol", &"hot_zipgun", &"hot_jewels", &"hot_cashbox", &"hot_catalyst"], count = [1, 1], factor = 1.6, hours = 3.0,
		night = 0.5,
		lines = ["Man sagt, du kommst an %s. Ich zahl mehr als der Pfandleiher.",
			"Ich brauch %s. Wo, steht unten. Und lass dich nicht verfolgen.",
			"%s. Heute noch. Du weißt, wo."]},
	&"brandt": {name = "Antiquar Brandt", ladder = 0, rank = 1, spots = [&"town"], car = true,
		wants = [&"fine_trophy", &"fine_kettle", &"fine_candle", &"fine_coin"], count = [1, 2], factor = 4.5, hours = 8.0,
		lines = ["Brandt, Antiquitäten in der Altstadt. Ein Sammler fragt nach %s. Bringen Sie es mit dem Wagen vorbei?",
			"Für mein Schaufenster suche ich %s, sauber aufgearbeitet. Ich zahle über Marktpreis."]},
	&"ohlsen": {name = "Werft Ohlsen", ladder = 0, rank = 0, spots = [&"town"], car = true,
		wants = [&"scrap_pipe", &"scrap_kettle", &"junk_gear", &"junk_spring"], count = [4, 6], factor = 3.5, hours = 8.0,
		lines = ["Ohlsen, Werft am Hafen. Wir brauchen %s für einen Kutter. Liefern Sie mit dem Auto?",
			"Der Großhandel ist leer. Ich nehme %s, wenn Sie bis zum Hafen fahren."]},
	&"hollaender": {name = "Der Holländer", ladder = 1, rank = 1, spots = [&"town"], car = true,
		wants = [&"hot_copper", &"hot_catalyst", &"hot_plates", &"hot_cashbox"], count = [2, 3], factor = 1.8, hours = 6.0,
		lines = ["Ich bin der, der am Hafen kauft. %s, im Kofferraum, keine Fragen.",
			"Ein Container geht morgen raus. Mir fehlen %s. An der Brücke wird manchmal kontrolliert."]},
}

## Seconds until the first message (counted from the first bucket sold), and between messages.
const FIRST_AFTER := 40.0
const NEXT_MIN := 80.0
const NEXT_MAX := 140.0
## At most this many messages waiting or running at once.
const MAX_OPEN := 3
## An unanswered message holds this many game hours.
const OFFER_HOURS := 3.0
## A night deal pays this much more.
const NIGHT_PAY := 1.4
## Standing lost when an accepted deal runs out.
const FAIL_POINTS := 6.0
## Standing gained per deal, on its ladder: base plus a share of the pay.
const DONE_POINTS := 8.0
const DONE_SHARE := 0.12
## Heat of a shady handover (less than the pawn shop's counter: nobody sees it), and with an officer in
## sight (within WATCHED m).
const HANDOVER_HEAT := 0.05
const SEEN_HEAT := 0.3
const WATCHED := 14.0
## The phone keeps this many finished messages.
const HISTORY := 6

signal changed
## A new message came in (for the phone's notice).
signal message(offer: Dictionary)

## Every message: {id, who, kind, count, done, pay, spot, night, text, state, until}. until = game hour
## (day * 24 + hour) at which the message or the accepted deal runs out.
var offers: Array[Dictionary] = []
## Between halls and in the save file.
static var carried := {}
var _next := FIRST_AFTER
var _ids := 0
var _spots := {}
var _heard := false


static func of(tree: SceneTree) -> Deals:
	return tree.get_first_node_in_group(GROUP) as Deals if tree else null


func _init() -> void:
	name = "Deals"


func _ready() -> void:
	add_to_group(GROUP)
	Network.peer_ready.connect(_on_peer_ready)
	if not carried.is_empty():
		_restore(carried)
	_place_spots.call_deferred()
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	# No phone behind the main menu, where the level only stands as a backdrop.
	if DisplayServer.get_name() != "headless" and not (world and world.attract_mode):
		add_child(PhoneUI.new())
	if OS.get_cmdline_user_args().has("--deals") or OS.get_cmdline_user_args().has("--deals=town"):
		_demo.call_deferred()


## Check pictures: `-- --deals` gives the crew some standing, Rocco waiting in the passage and two
## messages on the phone (with `--phone` it opens); `--deals=town` adds an order of the shipyard in town.
func _demo() -> void:
	await get_tree().create_timer(1.0).timeout
	var rep := Reputation.of(get_tree())
	if rep:
		rep.add(Reputation.TRADE, 96.0)
		rep.add(Reputation.STREET, 58.0)
	var o := write(&"rocco")
	o.kind = &"hot_plates"
	o.count = 2
	o.night = false
	o.spot = &"passage"
	o.pay = pay_for(&"rocco", &"hot_plates", 2, false)
	o.text = "Yo. Brauch %s. Keine Fragen. Komm allein." % goods_text(&"hot_plates", 2)
	_answer(int(o.id), true)
	o.done = 1
	var h := write(&"hilde")
	h.kind = &"scrap_candle"
	h.count = 1
	h.pay = pay_for(&"hilde", &"scrap_candle", 1, false)
	h.text = "Für meine Vitrine suche ich %s. Ich warte bei Molly." % goods_text(&"scrap_candle", 1)
	var m := write(&"muetze")
	m.kind = &"hot_pistol"
	m.night = true
	m.spot = &"viaduct_w"
	m.pay = pay_for(&"muetze", &"hot_pistol", 1, true)
	m.text = "Ich brauch %s. Unter dem Viadukt. Und lass dich nicht verfolgen." % goods_text(&"hot_pistol", 1)
	if OS.get_cmdline_user_args().has("--deals=town"):
		# A customer in town on top (stage U26): newest message, accepted, half delivered.
		var w := write(&"ohlsen")
		w.kind = &"scrap_pipe"
		w.count = 6
		w.pay = pay_for(&"ohlsen", &"scrap_pipe", 6, false)
		w.text = "Ohlsen, Werft am Hafen. Wir brauchen %s für einen Kutter. Liefern Sie mit dem Auto?" % goods_text(&"scrap_pipe", 6)
		_answer(int(w.id), true)
		w.done = 3
	_publish()


func _exit_tree() -> void:
	carried = to_save()


## Game hours since the start (day * 24 + hour); 0 without a clock.
func now() -> float:
	var clock := TownClock.of(get_tree())
	return clock.day * 24.0 + clock.hour if clock else 0.0


func find(id: int) -> Dictionary:
	for o in offers:
		if int(o.id) == id:
			return o
	return {}


func open_count() -> int:
	return offers.filter(func(o: Dictionary) -> bool: return int(o.state) <= State.ACTIVE).size()


## The deals running now (accepted, not yet done).
func active() -> Array:
	return offers.filter(func(o: Dictionary) -> bool: return int(o.state) == State.ACTIVE)


## Whether the contact of `o` is at the meeting place now (night deals only at night).
func present(o: Dictionary) -> bool:
	return int(o.state) == State.ACTIVE and (not bool(o.night) or TownClock.is_night(get_tree()))


# --- Writing messages (host) -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not Network.is_sim_authority():
		return
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null or world.attract_mode:
		return
	var t := now()
	var touched := false
	for o in offers:
		var s := int(o.state)
		if s <= State.ACTIVE and t >= float(o.until):
			_run_out(o)
			touched = true
	# The very first message waits until a newcomer has sold the first bucket: before that the
	# letter, the card and the missions are enough to read (the first minutes, CLAUDE.md priority 1).
	if open_count() < MAX_OPEN and not (_ids == 0 and _newcomer_busy()):
		_next -= delta
		if _next <= 0.0:
			_next = randf_range(NEXT_MIN, NEXT_MAX)
			if not write().is_empty():
				touched = true
	if touched:
		_publish()


## Whether Onkel Heinz's letters are still at digging or the first sale.
func _newcomer_busy() -> bool:
	var guide := get_tree().get_first_node_in_group(&"guides") as Guide
	return guide != null and guide.letter().get("id", &"") in [&"dig", &"scrap_sold"]


## Who may write now: contacts whose rank the crew has and who have no open message.
func writers() -> Array[StringName]:
	var out: Array[StringName] = []
	var busy := {}
	for o in offers:
		if int(o.state) <= State.ACTIVE:
			busy[o.who] = true
	for id: StringName in CONTACTS:
		var c: Dictionary = CONTACTS[id]
		if busy.has(id) or Reputation.rank_in(get_tree(), int(c.ladder)) < int(c.rank):
			continue
		if bool(c.get("car", false)):
			var car := OwnCar.of(get_tree())
			if car == null or not car.owned():
				continue
		out.append(id)
	return out


## Host: a new message from one of the writers (or from `who`). Returns it ({} if nobody may write).
func write(who: StringName = &"") -> Dictionary:
	var can := writers()
	if who == &"":
		if can.is_empty():
			return {}
		who = can[randi() % can.size()]
		# The very first message is an honest little job close by: Oma Hilde at Molly's.
		if _ids == 0 and can.has(&"hilde"):
			who = &"hilde"
	elif not CONTACTS.has(who):
		return {}
	var c: Dictionary = CONTACTS[who]
	var kind: StringName = (c.wants as Array)[randi() % (c.wants as Array).size()]
	var count := randi_range(int(c.count[0]), int(c.count[1]))
	var night := randf() < float(c.get("night", 0.0))
	# A meeting place that is free: two deals at one place would leave one of them undeliverable.
	var taken := {}
	for other in offers:
		# (The town is no single place: any number of customers there.)
		if int(other.state) <= State.ACTIVE and not bool(SPOTS.get(other.spot, {}).get("town", false)):
			taken[other.spot] = true
	var free := (c.spots as Array).filter(func(s: StringName) -> bool: return not taken.has(s))
	if free.is_empty():
		return {}
	var spot: StringName = free[randi() % free.size()]
	var line: String = (c.lines as Array)[randi() % (c.lines as Array).size()]
	_ids += 1
	var o := {id = _ids, who = who, kind = kind, count = count, done = 0, spot = spot, night = night,
		pay = pay_for(who, kind, count, night), text = line % goods_text(kind, count),
		state = State.OFFER, until = now() + OFFER_HOURS}
	offers.append(o)
	_trim()
	_publish()
	_tell(o)
	return o


## What the deal pays: the list price of the goods times the contact's factor (night deals more,
## honest jobs more with the crew's standing), in steps of 5 $.
func pay_for(who: StringName, kind: StringName, count: int, night: bool) -> int:
	var c: Dictionary = CONTACTS[who]
	# (Against what the counters pay this crew now: a deal must beat the pawnbroker's own rank bonus.)
	var unit := FenceCounter.street_price(get_tree(), FoundryRules.black_price(kind)) if FoundryRules.is_hot(kind) \
		else FoundryRules.raw_price(kind)
	var pay := unit * count * float(c.factor) * (NIGHT_PAY if night else 1.0)
	if int(c.ladder) == Reputation.TRADE:
		pay *= Reputation.job_factor(get_tree())
	return maxi(10, roundi(pay / 5.0) * 5)


## "zwei Kupferrohre" style: the goods as a message names them.
static func goods_text(kind: StringName, count: int) -> String:
	var info := FoundryRules.find_info(kind)
	var thing: String = info.get("name", String(kind))
	if count == 1:
		return "1× %s" % thing
	return "%d× %s" % [count, thing]


# --- Answering (any peer asks, the host decides) --------------------------------------------

## Accept (true) or decline (false) message `id`. Called on the phone of any player.
func answer(id: int, yes: bool) -> void:
	if Network.is_sim_authority():
		_answer(id, yes)
	else:
		_answer_remote.rpc_id(1, id, yes)


@rpc("any_peer", "call_remote", "reliable")
func _answer_remote(id: int, yes: bool) -> void:
	if multiplayer.is_server():
		_answer(id, yes)


func _answer(id: int, yes: bool) -> void:
	var o := find(id)
	if o.is_empty() or int(o.state) != State.OFFER:
		return
	if yes:
		o.state = State.ACTIVE
		var c: Dictionary = CONTACTS[o.who]
		o.until = _deadline(float(c.hours), bool(o.night))
	else:
		o.state = State.DECLINED
	_publish()


## When an accepted deal runs out: `hours` from now; a night deal until the end of the next night.
func _deadline(hours: float, night: bool) -> float:
	var t := now()
	if not night:
		return t + hours
	var day := floorf(t / 24.0) * 24.0
	var h := t - day
	# The night runs from 21 to 5 o'clock: the end of this night or the next.
	if h < TownClock.NIGHT_UNTIL:
		return day + TownClock.NIGHT_UNTIL
	return day + 24.0 + TownClock.NIGHT_UNTIL


func _run_out(o: Dictionary) -> void:
	var was := int(o.state)
	o.state = State.FAILED if was == State.ACTIVE else State.EXPIRED
	if was != State.ACTIVE:
		return
	var rep := Reputation.of(get_tree())
	if rep:
		rep.add(int(CONTACTS[o.who].ladder), -FAIL_POINTS)
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world and not world.attract_mode:
		world.banner_all("DEAL GEPLATZT", UITheme.BAD, "%s hat nicht länger gewartet · Ruf -%d" % [CONTACTS[o.who].name, int(FAIL_POINTS)])


# --- Handing over (host) -------------------------------------------------------------------

## How many more pieces of `kind` the deal `o` takes.
static func missing(o: Dictionary) -> int:
	return int(o.count) - int(o.done)


## Host: one piece of `kind` handed to the contact of deal `id` at its place. Returns true if taken.
func hand_over(id: int, kind: StringName, at: Vector3) -> bool:
	var o := find(id)
	if o.is_empty() or not present(o) or o.kind != kind or missing(o) <= 0:
		return false
	o.done = int(o.done) + 1
	if missing(o) <= 0:
		_complete(o, at)
	_publish()
	return true


func _complete(o: Dictionary, at: Vector3) -> void:
	o.state = State.DONE
	var c: Dictionary = CONTACTS[o.who]
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var pay := int(o.pay)
	if world:
		world.add_money(pay)
		world.popup_all(at + Vector3(0, 2.1, 0), "+%d $ · %s" % [pay, c.name], UITheme.ACCENT)
	var ladder := int(c.ladder)
	var rep := Reputation.of(get_tree())
	if rep:
		rep.add(ladder, DONE_POINTS + pay * DONE_SHARE)
	Missions.report(get_tree(), &"job_done" if ladder == Reputation.TRADE else &"deal_done", 1)
	if ladder == Reputation.STREET:
		var law := TownLaw.of(get_tree())
		# (Customers in town take it far from the quarter: no heat here, like the fence at the harbour.)
		if law and not bool(SPOTS.get(o.spot, {}).get("town", false)):
			var seen := _officer_sees(at)
			law.add_heat((SEEN_HEAT if seen else HANDOVER_HEAT) * Reputation.heat_factor(get_tree()))
			if seen and world:
				world.banner_all("DIE STREIFE HAT ES GESEHEN", UITheme.BAD, "Fahndung steigt · nächstes Mal weiter weg vom Polizisten")
	if world and not world.attract_mode:
		world.banner_all("DEAL ERLEDIGT" if ladder == Reputation.STREET else "AUFTRAG ERLEDIGT", Reputation.LADDERS[ladder].color,
			"%s · +%d $" % [c.name, pay])


## Host, at the end of a car trip: what lay in the boot (`kinds`) goes first to the customers in town
## whose orders run. Returns {left: what nobody ordered (for the markets), lines: one per customer,
## paid: what the finished orders paid (already paid out by _complete)}. A partly filled order keeps
## running; the rest can come on the next trip.
func deliver_town(kinds: Array, at: Vector3) -> Dictionary:
	var left := kinds.duplicate()
	var lines: Array[String] = []
	var paid := 0
	for o in active():
		if not bool(SPOTS.get(o.spot, {}).get("town", false)) or not present(o):
			continue
		var given := 0
		while missing(o) > 0 and left.has(o.kind):
			left.erase(o.kind)
			o.done = int(o.done) + 1
			given += 1
		if given == 0:
			continue
		var who: String = CONTACTS[o.who].name
		if missing(o) <= 0:
			_complete(o, at)
			paid += int(o.pay)
			lines.append("%s: Auftrag erledigt (%s) · +%d $" % [who, goods_text(o.kind, int(o.count)), int(o.pay)])
		else:
			lines.append("%s: %d von %d geliefert, Rest bis %s Uhr" % [who, int(o.done), int(o.count), TownClock.clock_text(fposmod(float(o.until), 24.0))])
	if not lines.is_empty():
		_publish()
	return {left = left, lines = lines, paid = paid}


## Whether an officer on duty sees the place `at`: within 3 m whichever way he looks, within WATCHED m
## in front of him, and never through a wall (the patrol's own line of sight).
func _officer_sees(at: Vector3) -> bool:
	for node in get_tree().get_nodes_in_group(PolicePatrol.GROUP):
		var cop := node as PolicePatrol
		if cop == null or not cop.visible:
			continue
		var to := at - cop.global_position
		to.y = 0.0
		var near := to.length() < 3.0
		if not near and not (to.length() < WATCHED and cop.global_transform.basis.z.dot(to.normalized()) > 0.2):
			continue
		if cop._clear_line(cop.global_position + PolicePatrol.EYE, at + Vector3(0, 1.0, 0), null):
			return true
	return false


# --- Places, sync, save ------------------------------------------------------------------

## One DealSpot per meeting place (all peers): it shows whoever waits there.
func _place_spots() -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null or world.attract_mode:
		return
	for key: StringName in SPOTS:
		if bool(SPOTS[key].get("town", false)):
			continue
		var spot := DealSpot.new()
		spot.key = key
		spot.name = "DealSpot_%s" % key
		spot.deals = self
		world.add_child(spot)
		spot.global_position = SPOTS[key].at
		_spots[key] = spot


func spot_node(key: StringName) -> DealSpot:
	return _spots.get(key) as DealSpot


func _trim() -> void:
	var finished := offers.filter(func(o: Dictionary) -> bool: return int(o.state) > State.ACTIVE)
	while finished.size() > HISTORY:
		offers.erase(finished.pop_front())


func _tell(o: Dictionary) -> void:
	message.emit(o)


func _publish() -> void:
	_trim()
	changed.emit()
	if Network.is_online() and multiplayer.is_server():
		_sync.rpc(_packed())


func _packed() -> Array:
	return offers.map(func(o: Dictionary) -> Dictionary: return o.duplicate())


func _on_peer_ready(id: int, _level: String) -> void:
	if is_inside_tree() and multiplayer.is_server():
		_sync.rpc_id(id, _packed())


@rpc("authority", "call_remote", "reliable")
func _sync(packed: Array) -> void:
	var known := {}
	for o in offers:
		known[int(o.id)] = true
	offers.clear()
	for o: Dictionary in packed:
		offers.append(o)
		if not known.has(int(o.id)) and int(o.state) == State.OFFER and _heard:
			_tell(o)
	_heard = true
	changed.emit()


func to_save() -> Dictionary:
	return {ids = _ids, offers = offers.filter(func(o: Dictionary) -> bool: return int(o.state) <= State.ACTIVE)}


func _restore(v: Dictionary) -> void:
	_ids = int(v.get("ids", 0))
	offers.clear()
	for o in v.get("offers", []):
		if typeof(o) != TYPE_DICTIONARY or not CONTACTS.has(StringName(str(o.get("who", "")))):
			continue
		var d: Dictionary = o
		offers.append({id = int(d.get("id", 0)), who = StringName(str(d.who)), kind = StringName(str(d.get("kind", ""))),
			count = int(d.get("count", 1)), done = int(d.get("done", 0)), spot = StringName(str(d.get("spot", ""))),
			night = bool(d.get("night", false)), pay = int(d.get("pay", 10)), text = str(d.get("text", "")),
			state = int(d.get("state", 0)), until = float(d.get("until", 0.0))})
	changed.emit()


static func save_of(tree: SceneTree) -> Dictionary:
	var deals := of(tree)
	return deals.to_save() if deals else carried


static func load_save(tree: SceneTree, v: Variant) -> void:
	carried = v if typeof(v) == TYPE_DICTIONARY else {}
	var deals := of(tree)
	if deals:
		deals._restore(carried)
		deals._publish()
