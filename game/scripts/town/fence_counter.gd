class_name FenceCounter
extends TownCounter
## The pawnbroker's counter. Officially he lends money on watches; under the
## counter he buys whatever turned up in the scrap and asks no questions. At night (TownClock: 21
## until 5 o'clock) he pays half as much again: nobody sees who comes and goes. A second patrol
## walks the street then (PolicePatrol.shift).

## What he pays more at night (a share of the price).
const NIGHT_BONUS := 1.5


func _init() -> void:
	name = "FenceCounter"


## Whether the night price holds now.
func night() -> bool:
	return is_inside_tree() and TownClock.is_night(get_tree())


func price(kind: StringName) -> int:
	return night_price(street_price(get_tree(), FoundryRules.black_price(kind)), night())


## `list` dollars as the pawnbroker pays them to a crew of the standing it has on the street
## (Reputation, Straße).
static func street_price(tree: SceneTree, list: int) -> int:
	return roundi(list * Reputation.fence_factor(tree))


## `by_day` dollars at his counter by day are this much at night.
static func night_price(by_day: int, at_night: bool) -> int:
	return roundi(by_day * NIGHT_BONUS) if at_night else by_day


func mission_stat() -> StringName:
	return &"hot_sold"


func heat_per_piece() -> float:
	return TownLaw.SALE_HEAT * Reputation.heat_factor(get_tree())


func pay_text(pay: int, pieces: int) -> String:
	return "+%d $ · %d Teil%s unter der Theke%s" % [pay, pieces, "" if pieces == 1 else "e", " · Nachtpreis" if night() else ""]


func bucket_hint(pay: int) -> String:
	return "[F] Heiße Ware unter der Theke verkaufen · %d $%s" % [pay, " (Nachtpreis)" if night() else ""]


## Host: what goes over the counter at night also counts for the night's own mission.
func _take(kinds: Array) -> void:
	super(kinds)
	if night() and not kinds.is_empty():
		Missions.report(get_tree(), &"hot_sold_night", kinds.size())


func _verb() -> String:
	return "Unter der Theke verkaufen"


# --- Cast weapons (the dark orders on his board) -----------------------------------

func toss_accepts(body: Node3D) -> bool:
	return TownLaw.weapon_of(body) != &"" or super(body)


func toss_hint(body: Node3D) -> String:
	if TownLaw.weapon_of(body) != &"":
		return "Waffe unter der Theke verkaufen · %d $%s" % [night_price(street_price(get_tree(), TownLaw.weapon_price(body)), night()), " (Nachtpreis)" if night() else ""]
	return super(body)


func toss_place(body: Node3D) -> bool:
	if TownLaw.weapon_of(body) == &"":
		return super(body)
	if not Network.is_sim_authority():
		return false
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null:
		return false
	var pay := night_price(street_price(get_tree(), TownLaw.weapon_price(body)), night()) + OrderBoard.fulfil(world, body, true)
	_pay_out(world, pay, 1, TownLaw.WEAPON_HEAT * Reputation.heat_factor(get_tree()))
	Missions.report(get_tree(), &"weapon_sold", 1)
	body.queue_free()
	return true


func hint(_player: Node) -> String:
	if night():
		return "Pawn Shop · kauft heiße Ware, keine Fragen · Nachtpreis: die Hälfte mehr"
	return "Pawn Shop · kauft heiße Ware, keine Fragen · nachts (%d bis %d Uhr) zahlt er die Hälfte mehr" % [int(TownClock.NIGHT_FROM), int(TownClock.NIGHT_UNTIL)]
