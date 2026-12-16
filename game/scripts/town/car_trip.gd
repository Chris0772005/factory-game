class_name CarTrip
extends RefCounted
## A trip into town with the crew's own car (stage U25). The quarter ends at the boom gates under the
## viaduct; at the eastern one (where the town's cars leave) the boom lifts for the crew's car when
## somebody drives it up to it. The car rolls through and is gone for TIME seconds: in town what lies
## in the boot is sold where it fetches the most, and the car comes back through the gate.
##   Restored finds (FoundryRules.FINE) go to the antiques market in the old town: ANTIQUE times
##   Kowalski's price (more than the stall in the quarter).
##   Plain finds and junk go to a wholesaler: WHOLESALE times Kowalski's price.
##   Hot goods go to a fence down by the harbour: FENCE times the pawnbroker's price, without heat in
##   the quarter; but on the bridge the police check cars now and then (CHECK): then the hot goods are
##   gone and there is a fine.
## Nobody waits in the car for nothing: the trip takes TIME seconds of play, not hours of the clock
## (in co-op the clock is everybody's). OwnCar runs the trip; this holds the rules and the screen.

## Where the trip starts (just in front of the eastern boom, on the side street) and how near the car
## must come, heading north.
const GATE := Vector3(44.5, 0.0, 39.7)
const REACH := 5.5
## Where the car comes back to (facing south, into the quarter), and how long rolling out and in takes.
const BACK := Vector3(44.5, 0.0, 32.5)
const ROLL := 1.6
## How long the car is away (s).
const TIME := 40.0
## Price factors (see above), the chance of a police check with hot goods aboard, and its fine.
const ANTIQUE := 3.2
const WHOLESALE := 1.5
const FENCE := 1.25
const CHECK := 0.2
const FINE := 40


## What the boot's `kinds` fetch in town: {lines: [String], total: int, paid: int, seized: bool,
## counts: {stat: n}}. `check_roll` (0..1) decides the police check at the bridge, which comes first:
## seized hot goods reach nobody. Then `deliver` (Deals.deliver_town bound to a place, stage U26) hands
## what customers ordered to them ({left, lines, paid}; they pay it out themselves, `paid` is only told),
## and the markets take the rest; `total` is what the markets pay minus the fine.
static func sell(kinds: Array, check_roll: float, deliver := Callable()) -> Dictionary:
	var hot := kinds.filter(func(k: StringName) -> bool: return FoundryRules.is_hot(k))
	var seized := not hot.is_empty() and check_roll < CHECK
	var pool := kinds.filter(func(k: StringName) -> bool: return not (seized and FoundryRules.is_hot(k)))
	var lines: Array[String] = []
	var paid := 0
	if deliver.is_valid() and not pool.is_empty():
		var orders: Dictionary = deliver.call(pool)
		pool = orders.left
		lines.append_array(orders.lines)
		paid = int(orders.paid)
	var groups := {&"antique": [0, 0], &"wholesale": [0, 0], &"fence": [0, 0]}
	for k: StringName in pool:
		if FoundryRules.is_fine(k):
			groups[&"antique"][0] += 1
			groups[&"antique"][1] += roundi(FoundryRules.raw_price(k) * ANTIQUE)
		elif FoundryRules.is_hot(k):
			groups[&"fence"][0] += 1
			groups[&"fence"][1] += roundi(FoundryRules.black_price(k) * FENCE)
		else:
			groups[&"wholesale"][0] += 1
			groups[&"wholesale"][1] += roundi(FoundryRules.raw_price(k) * WHOLESALE)
	var total := 0
	var names := {&"antique": "Antikmarkt in der Altstadt", &"wholesale": "Großhändler am Güterbahnhof", &"fence": "Hehler am Hafen"}
	for g: StringName in [&"antique", &"wholesale", &"fence"]:
		var n: int = groups[g][0]
		if n > 0:
			lines.append("%s: %d Stück · +%d $" % [names[g], n, groups[g][1]])
			total += int(groups[g][1])
	if seized:
		lines.append("Polizeikontrolle an der Brücke! Heiße Ware weg, %d $ Strafe" % FINE)
		total -= FINE
	if kinds.is_empty():
		lines.append("Leerer Kofferraum – nur eine Runde gedreht")
	return {lines = lines, total = total, paid = paid, seized = seized,
		counts = {antique = groups[&"antique"][0], wholesale = groups[&"wholesale"][0], fence = groups[&"fence"][0], hot = hot.size()}}


## The signpost at the kerb of the eastern side street, below the boom: a yellow German direction sign
## pointing through the gate (Stadtmitte, Altstadt, Hafen), read by whoever drives up the side street.
static func build_sign(parent: Node3D) -> void:
	if not StationKit.visual():
		return
	var root := Node3D.new()
	root.name = "TripSign"
	root.position = Vector3(GATE.x + ScrapHallSet.ROAD * 0.5 + 0.55, 0.0, 34.6)
	# Faces south, down the side street (a Label3D reads towards its +Z).
	root.rotation.y = PI
	parent.add_child(root)
	var steel := StationKit.metal("trip_sign_post", {steel_color = Color("#8c9095"), rust = 0.15, metallic_steel = 0.8, roughness_steel = 0.4})
	var post := CylinderMesh.new()
	post.top_radius = 0.038
	post.bottom_radius = 0.038
	post.height = 2.9
	StationKit.add(root, post, steel, Transform3D(Basis(), Vector3(0, 1.45, -0.05)))
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#f2c12e")
	paint.roughness = 0.55
	var rim := StandardMaterial3D.new()
	rim.albedo_color = Color("#1a1a1a")
	rim.roughness = 0.6
	var lines := ["Stadtmitte", "Altstadt · Antikmarkt", "Hafen · Güterbahnhof"]
	for i in lines.size():
		var y := 2.55 - i * 0.34
		var board := MeshFactory.rounded_box(Vector3(1.5, 0.28, 0.025), 0.02)
		StationKit.add(root, MeshFactory.rounded_box(Vector3(1.53, 0.31, 0.02), 0.025), rim, Transform3D(Basis(), Vector3(-0.6, y, 0.0)))
		StationKit.add(root, board, paint, Transform3D(Basis(), Vector3(-0.6, y, 0.012)))
		var text := StationKit.label(root, lines[i] + "  ↑", Transform3D(Basis(), Vector3(-0.6, y, 0.027)), 56, Color("#151515"), 700, 0.0022)
		text.outline_size = 0
		text.double_sided = false


## The transform of the car `elapsed` seconds into a trip that started at `from`: it rolls from where
## it was through the gate, is away, and rolls back in. Second value: whether it can be seen.
static func pose(from: Transform3D, elapsed: float) -> Array:
	var north := Basis(Vector3.UP, 0.0)
	var south := Basis(Vector3.UP, PI)
	var beyond := GATE + Vector3(0, from.origin.y, 7.0)
	if elapsed < ROLL:
		var t := elapsed / ROLL
		return [Transform3D(north, from.origin.lerp(beyond, t * t)), true]
	if elapsed > TIME - ROLL:
		var t := clampf((elapsed - (TIME - ROLL)) / ROLL, 0.0, 1.0)
		var e := 1.0 - (1.0 - t) * (1.0 - t)
		return [Transform3D(south, beyond.lerp(BACK + Vector3(0, from.origin.y, 0), e)), true]
	return [Transform3D(south, beyond), false]


## The screen of whoever sits in the car while it is away: where it goes, a bar, then what came of it.
class Screen extends CanvasLayer:
	var _title: Label
	var _bar: ColorRect
	var _track: ColorRect
	var _lines: Label
	var _left := -1.0

	func _ready() -> void:
		layer = 5
		var root := Control.new()
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.theme = UITheme.get_theme()
		add_child(root)
		var shade := ColorRect.new()
		shade.color = Color(0.02, 0.025, 0.03, 0.72)
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(shade)
		var box := VBoxContainer.new()
		box.set_anchors_preset(Control.PRESET_CENTER)
		box.position = Vector2(-360, -120)
		box.custom_minimum_size = Vector2(720, 0)
		box.add_theme_constant_override(&"separation", 18)
		root.add_child(box)
		_title = Label.new()
		_title.text = "UNTERWEGS IN DIE STADT"
		_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_title.add_theme_font_override(&"font", UITheme.display_font())
		_title.add_theme_font_size_override(&"font_size", UITheme.SIZE_H2)
		_title.add_theme_color_override(&"font_color", UITheme.ACCENT)
		box.add_child(_title)
		_track = ColorRect.new()
		_track.color = Color(1, 1, 1, 0.12)
		_track.custom_minimum_size = Vector2(720, 10)
		box.add_child(_track)
		_bar = ColorRect.new()
		_bar.color = UITheme.ACCENT
		_bar.size = Vector2(0, 10)
		_track.add_child(_bar)
		_lines = Label.new()
		_lines.text = "Antikmarkt, Großhändler, Hafen – der Kofferraum wird verkauft"
		_lines.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lines.add_theme_font_size_override(&"font_size", UITheme.SIZE_TEXT)
		_lines.add_theme_color_override(&"font_color", UITheme.PAPER)
		box.add_child(_lines)

	## How far the trip is (0..1).
	func progress(k: float) -> void:
		if _bar:
			_bar.size = Vector2(720.0 * clampf(k, 0.0, 1.0), 10)

	## What came of it; the screen stays a few seconds, then goes.
	func result(lines: PackedStringArray, total: int) -> void:
		_title.text = "ZURÜCK · %s%d $" % ["+" if total >= 0 else "", total]
		_title.add_theme_color_override(&"font_color", UITheme.GOOD if total > 0 else (UITheme.BAD if total < 0 else UITheme.PAPER))
		_lines.text = "\n".join(lines)
		progress(1.0)
		_left = 5.0

	func _process(delta: float) -> void:
		if _left >= 0.0:
			_left -= delta
			if _left < 0.0:
				queue_free()
