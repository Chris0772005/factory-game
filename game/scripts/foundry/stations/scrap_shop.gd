class_name ScrapShop
extends SellCrate
## Schrott-Ankauf across the street: the dealer's counter. Castings thrown
## into the bin are sold as at any sales crate; raw finds and junk are bought
## too, for little money. A full scrap bucket is sold with F (ScrapBucket) or
## by putting it down at the counter.

func _ready() -> void:
	super()
	add_to_group(&"scrap_shops")


func hint(_player: Node) -> String:
	return "Scrap Dealer · Eimer herbringen und [F] drücken"


func toss_accepts(body: Node3D) -> bool:
	if body is ScrapBucket:
		return (body as ScrapBucket).count > (body as ScrapBucket).hot
	var item := body as Item
	return item != null and (item.has_method("value") or FoundryRules.raw_price(item.kind) > 0)


func toss_hint(body: Node3D) -> String:
	if body is ScrapBucket:
		return "Eimer verkaufen · %d $" % with_rank((body as ScrapBucket).worth)
	return "Verkaufen"


## A bucket is not thrown into the bin: its load is bought on the spot.
func toss_place(body: Node3D) -> bool:
	var bucket := body as ScrapBucket
	if bucket == null:
		return false
	buy_bucket(bucket)
	return true


## Host: pays for everything in `bucket` and empties it.
func buy_bucket(bucket: ScrapBucket) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null or bucket.count - bucket.hot <= 0:
		return
	var pay := with_rank(bucket.worth)
	# Hot goods stay in the bucket: Kowalski does not touch them.
	var pieces := bucket.sell_scrap()
	Missions.report(get_tree(), &"scrap_sold", pieces)
	_pay(world, pay, "+%d $ · %d Teile" % [pay, pieces], interact_point())


## Host: somebody hands loose `kinds` over the counter (the runner the crew hires, HiredHand): the
## dealer pays his price for every piece he buys. `from` names who brought them. Returns what he paid.
func buy_kinds(kinds: Array, from := "") -> int:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var pay := 0
	var pieces := 0
	for kind: StringName in kinds:
		var price := FoundryRules.raw_price(kind)
		if price > 0:
			pay += price
			pieces += 1
	if world == null or pieces == 0:
		return 0
	pay = with_rank(pay)
	Missions.report(get_tree(), &"scrap_sold", pieces)
	_pay(world, pay, "+%d $ · %d Teile%s" % [pay, pieces, " · %s" % from if from != "" else ""], interact_point())
	return pay


## Kowalski pays scrap price: this share of the list value (FoundryRules.raw_price) of raw finds.
## Collectors, the post, the markets in town and the deals pay the full list value, and a casting
## pays far more: digging alone must not beat the foundry (tests/test_pacing).
const SCRAP_SHARE := 0.4


## What Kowalski pays for raw finds of list value `list`, before the crew's standing (at least 1 $
## for anything worth something: a single bolt in the bin is still bought).
static func scrap_pay(list: int) -> int:
	return maxi(1, roundi(list * SCRAP_SHARE)) if list > 0 else 0


## What Kowalski pays for raw finds of list value `pay`: scrap price, more with the crew's standing
## as honest traders (Reputation, Handwerk).
func with_rank(pay: int) -> int:
	return roundi(scrap_pay(pay) * Reputation.dealer_factor(get_tree())) if is_inside_tree() else scrap_pay(pay)


func _pay(world: GameWorld, amount: int, text: String, at: Vector3) -> void:
	world.add_money(amount)
	world.popup_all(at + Vector3(0, 0.6, 0), text, UITheme.ACCENT)
	if Network.is_online():
		_cha_ching.rpc()
	else:
		_cha_ching()
	sold.emit(amount)
	var guide := get_tree().get_first_node_in_group(&"guides") as Guide
	if guide:
		guide.note(&"scrap_sold")


func _physics_process(delta: float) -> void:
	super(delta)
	if not Network.is_sim_authority():
		return
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null:
		return
	# Loose raw finds that land in the bin.
	for node in world.entities.get_children():
		var piece := node as Item
		if piece == null or piece.is_held() or piece.is_queued_for_deletion() or piece.has_method("value"):
			continue
		var price := with_rank(FoundryRules.raw_price(piece.kind))
		if price <= 0:
			continue
		var local := to_local(piece.global_position)
		if absf(local.x) < SIZE.x * 0.5 and absf(local.z) < SIZE.z * 0.5 and local.y < SIZE.y + 0.12 and local.y > -0.1:
			_pay(world, price, "+%d $" % price, piece.global_position)
			Missions.report(get_tree(), &"scrap_sold", 1)
			piece.queue_free()
