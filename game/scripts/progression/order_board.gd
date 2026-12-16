class_name OrderBoard
extends Node3D
## Cork board with three order cards (garage and later halls). An order asks
## for a casting of an alloy and grade, or for a bronze buddy; selling a
## matching piece in the sell crate pays the order's bonus on top
## (SellCrate -> `fulfil`). The host owns the orders, peers mirror them.
## The first card is always the garage's first Bronzefreund order.

signal changed

const SLOTS := 3
const MODEL := "res://assets/models/machinery/order_board.glb"
## Seconds until an empty slot gets a new order.
const REFILL_DELAY := 12.0
## Order templates. kind: &"statue" (a BronzeStatue) or &"cast" (a CastPiece of
## `alloy`, &"" = any, with quality >= `min`).
const TEMPLATES := [
	{id = &"bronze_buddy", kind = &"statue", title = "Bronzefreund für den Vorgarten", need = "Eine Bronzestatue in Sturzpose", reward = 350, weight = 2},
	# Glockengießerei (tier 2). kind &"bell": optional note (letter), alloy,
	# purity (min), cracked (required), max_freq (Hz).
	{id = &"church_bell", kind = &"bell", tier = 2, note = "G", purity = 0.6, title = "Kirchenglocke in G", need = "Glocke in G (jede Oktave) · mind. leicht schief", reward = 1500, weight = 3},
	{id = &"cow_bell", kind = &"bell", tier = 2, purity = 0.85, title = "Kuhglocke für die Alm", need = "Eine reine Glocke", reward = 625, weight = 4},
	{id = &"ship_bell", kind = &"bell", tier = 2, alloy = &"brass", title = "Schiffsglocke aus Messing", need = "Glocke aus Messing", reward = 1125, weight = 3},
	{id = &"deep_bell", kind = &"bell", tier = 2, max_freq = 400.0, title = "Tiefe Turmglocke", need = "Glocke in G4 oder tiefer (große Grube)", reward = 1750, weight = 2},
	{id = &"museum_bell", kind = &"bell", tier = 2, cracked = true, title = "Gesprungene Glocke fürs Museum", need = "Eine gesprungene Glocke (!)", reward = 750, weight = 1},
	# Eisenhalle (tier 3). kind &"series": `count` mold-line castings of `alloy`
	# (&"" = any) with quality >= `min`; the bonus comes with the last piece.
	{id = &"kaiser_bell", kind = &"bell", tier = 3, min_radius = 0.75, alloy = &"bronze", purity = 0.45, title = "Die Kaiserglocke für den Dom", need = "Riesenglocke aus der Kaisergrube · Bronze · nicht gesprungen", reward = 20000, weight = 0},
	{id = &"manhole_series", kind = &"series", tier = 3, count = 8, alloy = &"iron", min = 0.35, title = "Kanaldeckel-Serie für die Stadt", need = "8 Teile vom Formband · Eisen · mind. Gut", reward = 1125, weight = 4},
	{id = &"stove_series", kind = &"series", tier = 3, count = 5, alloy = &"iron", min = 0.6, title = "Ofenplatten für die Bäckerei", need = "5 Teile vom Formband · Eisen · mind. Fein", reward = 1000, weight = 3},
	{id = &"gear_series", kind = &"series", tier = 3, count = 6, alloy = &"", min = 0.6, title = "Zahnräder für die Wassermühle", need = "6 Teile vom Formband · mind. Fein", reward = 1250, weight = 3},
	{id = &"crest_series", kind = &"series", tier = 3, count = 12, alloy = &"", min = 0.35, title = "Wappenschilder für den Schützenverein", need = "12 Teile vom Formband · mind. Gut", reward = 1875, weight = 2},
	# Motif orders: a casting drawn as the asked-for thing (DrawingTemplates;
	# drawn by hand or taken from the pad's templates). tier 0: also in the scrap hall.
	{id = &"motif_house", kind = &"motif", tier = 0, motif = &"house", title = "Ein Haus aus Metall für den Makler", need = "Guss in Hausform · am Zeichentisch: Vorlage „Haus“", reward = 150, weight = 5},
	{id = &"motif_star", kind = &"motif", tier = 0, motif = &"star", title = "Stern für die Weihnachtspyramide", need = "Guss in Sternform", reward = 125, weight = 5},
	{id = &"motif_heart", kind = &"motif", tier = 0, motif = &"heart", title = "Herz zum Hochzeitstag", need = "Guss in Herzform", reward = 140, weight = 5},
	{id = &"motif_key", kind = &"motif", tier = 0, motif = &"key", title = "Stadtschlüssel für den Bürgermeister", need = "Guss in Schlüsselform", reward = 175, weight = 4},
	{id = &"motif_fish", kind = &"motif", tier = 0, motif = &"fish", title = "Fisch fürs Anglerheim", need = "Guss in Fischform", reward = 160, weight = 4},
	{id = &"motif_crown", kind = &"motif", tier = 0, motif = &"crown", title = "Krone für den Schützenkönig", need = "Guss in Kronenform", reward = 200, weight = 3},
	{id = &"motif_gear", kind = &"motif", tier = 0, motif = &"gear", title = "Zahnrad fürs Uhrenmuseum", need = "Guss in Zahnradform", reward = 190, weight = 3},
	{id = &"motif_anchor", kind = &"motif", tier = 0, motif = &"anchor", title = "Anker für die Hafenkneipe", need = "Guss in Ankerform", reward = 210, weight = 3},
	# Dark orders: only on the pawnbroker's board (`dark`). The casting is a
	# weapon: handed over at his counter, never to be seen with by the police.
	{id = &"dark_knuckles", kind = &"motif", tier = 0, dark = true, motif = &"knuckles", title = "Schlagring für einen „Bekannten“", need = "Guss in Schlagringform · hier an der Theke abgeben", reward = 400, weight = 5},
	{id = &"dark_dagger", kind = &"motif", tier = 0, dark = true, motif = &"dagger", title = "Dolch – keine Fragen", need = "Guss in Dolchform · hier an der Theke abgeben", reward = 475, weight = 4},
	{id = &"dark_pistol", kind = &"motif", tier = 0, dark = true, motif = &"pistol", title = "Pistole für den Hafen", need = "Guss in Pistolenform · hier an der Theke abgeben", reward = 650, weight = 3},
	{id = &"knocker", kind = &"cast", alloy = &"brass", min = 0.35, title = "Türklopfer aus Messing", need = "Messing · mind. Gut", reward = 225, weight = 5},
	{id = &"trophy", kind = &"cast", alloy = &"", min = 0.6, title = "Pokal für den Kegelverein", need = "Beliebiges Metall · mind. Fein", reward = 275, weight = 5},
	{id = &"plaque", kind = &"cast", alloy = &"verdigris", min = 0.35, title = "Grünspan-Plakette fürs Rathaus", need = "Grünspan · mind. Gut", reward = 400, weight = 3},
	{id = &"statuette", kind = &"cast", alloy = &"bronze", min = 0.6, title = "Bronze-Statuette", need = "Bronze · mind. Fein", reward = 325, weight = 4},
	{id = &"ring", kind = &"cast", alloy = &"rotgold", min = 0.35, title = "Rotgold-Anhänger für Tante Erna", need = "Rotgold · mind. Gut", reward = 550, weight = 2},
	{id = &"mirror", kind = &"cast", alloy = &"", min = 0.95, title = "Spiegelguss für die Galerie", need = "Beliebig · Spiegelguss", reward = 750, weight = 1},
]

## Order on the first card when the board is built (the hall's signature job).
var first_order := &"bronze_buddy"
## The pawnbroker's board: weapons only, delivered at his counter.
var dark := false
## Active orders: template ids, &"" for an empty slot.
var slots: Array[StringName] = []
var _refill := [0.0, 0.0, 0.0]
## Pieces delivered per slot (series orders).
var _progress := [0, 0, 0]
var _cards: Array[Label3D] = []
var _hangers: Array[Node3D] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(&"interactable")
	add_to_group(&"order_boards")
	slots.resize(SLOTS)
	slots.fill(&"")
	if Network.is_sim_authority():
		slots[0] = first_order
		for i in range(1, SLOTS):
			slots[i] = _roll()
	Network.peer_ready.connect(_on_peer_ready)
	_build_art()
	_refresh()


## The motif the first open motif order asks for (&"" if none): the drawing
## bench offers it as the sheet's guide.
static func wanted_motif(tree: SceneTree) -> Dictionary:
	for node in tree.get_nodes_in_group(&"order_boards"):
		if (node as OrderBoard).dark:
			continue
		for id in (node as OrderBoard).slots:
			var t := template(id)
			if t.get("kind", &"") == &"motif":
				return t
	return {}


static func template(id: StringName) -> Dictionary:
	for t in TEMPLATES:
		if t.id == id:
			return t
	return {}


## Host: pays the bonus of the first order `piece` fulfils (0 if none).
## `dark_orders`: the pawnbroker's counter asks his own board only.
static func fulfil(world: GameWorld, piece: Node, dark_orders := false) -> int:
	for node in world.get_tree().get_nodes_in_group(&"order_boards"):
		var board := node as OrderBoard
		if board.dark != dark_orders:
			continue
		var bonus := board._take(piece)
		if bonus > 0:
			return bonus
	return 0


static func matches(t: Dictionary, piece: Node) -> bool:
	if t.is_empty():
		return false
	if t.kind == &"statue":
		return piece is BronzeStatue
	if t.kind == &"bell":
		if not piece is Bell:
			return false
		var bell := piece as Bell
		if t.get("cracked", false):
			return bell.cracked
		if bell.cracked:
			return false
		if t.has("note") and bell.note().rstrip("0123456789") != t.note:
			return false
		if t.has("alloy") and bell.alloy != t.alloy:
			return false
		if bell.mouth_radius < float(t.get("min_radius", 0.0)):
			return false
		if bell.purity() < float(t.get("purity", 0.0)):
			return false
		return bell.frequency() <= float(t.get("max_freq", INF))
	if not piece is CastPiece:
		return false
	var cast := piece as CastPiece
	if t.kind == &"motif":
		return not cast.series and DrawingTemplates.score(Drawing.from_code(cast.drawing_code), t.motif) >= DrawingTemplates.MATCH
	if t.kind == &"series" and not cast.series:
		return false
	return (t.alloy == &"" or cast.alloy == t.alloy) and cast.quality >= float(t.min)


func _take(piece: Node) -> int:
	for i in slots.size():
		var t := template(slots[i])
		if matches(t, piece):
			if t.kind == &"series":
				_progress[i] += 1
				if _progress[i] < int(t.count):
					_broadcast()
					return 0
			_progress[i] = 0
			slots[i] = &""
			_refill[i] = REFILL_DELAY
			_broadcast()
			var world := get_tree().get_first_node_in_group(&"world") as GameWorld
			if world:
				world.banner_all("AUFTRAG ERLEDIGT!", Color("#7fd3a8"), "%s · +%d $ Bonus" % [t.title, t.reward])
			return int(t.reward)
	return 0


func _roll() -> StringName:
	# Orders of this hall's tier (tier-1 cast orders stay in the mix later on).
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld if is_inside_tree() else null
	var tier := maxi(world.upgrade_tier() if world else 1, 1)
	if world and world.is_scrap_hall():
		# The first hall only knows motif orders: no alloys to mix there yet.
		tier = 0
	var pool := TEMPLATES.filter(func(t: Dictionary) -> bool:
		return not slots.has(t.id) and bool(t.get("dark", false)) == dark and (dark or _offered(t, tier)))
	var total := 0
	for t in pool:
		total += int(t.weight)
	var r := randi() % maxi(total, 1)
	for t in pool:
		r -= int(t.weight)
		if r < 0:
			return t.id
	return &"dark_knuckles" if dark else &"trophy"


## Orders a hall of `tier` rolls. The Eisenhalle has no small molds or
## crates, so it offers its own series (and the bronze buddy) only.
static func _offered(t: Dictionary, tier: int) -> bool:
	var t_tier := int(t.get("tier", 1))
	if tier >= 3:
		return t_tier >= 3 or t.id == &"bronze_buddy"
	return t_tier <= tier


func _physics_process(delta: float) -> void:
	if not Network.is_sim_authority():
		return
	for i in slots.size():
		if slots[i] == &"" and _refill[i] > 0.0:
			_refill[i] -= delta
			if _refill[i] <= 0.0:
				slots[i] = _roll()
				_broadcast()


func _broadcast() -> void:
	_refresh()
	if Network.is_online() and multiplayer.is_server():
		_sync.rpc(PackedStringArray(slots.map(func(s: StringName) -> String: return String(s))), PackedInt32Array(_progress))


func _on_peer_ready(id: int, level: String) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if is_inside_tree() and multiplayer.is_server() and world and level == world.level_path():
		_sync.rpc_id(id, PackedStringArray(slots.map(func(s: StringName) -> String: return String(s))), PackedInt32Array(_progress))


@rpc("authority", "call_remote", "reliable")
func _sync(ids: PackedStringArray, progress: PackedInt32Array) -> void:
	for i in mini(ids.size(), slots.size()):
		slots[i] = StringName(ids[i])
		_progress[i] = progress[i] if i < progress.size() else 0
	_refresh()


func _refresh() -> void:
	for i in _cards.size():
		var t := template(slots[i]) if i < slots.size() else {}
		if t.is_empty():
			_cards[i].text = "Neuer Auftrag\nkommt gleich…"
		elif t.kind == &"series":
			_cards[i].text = "%s\n%s\n%d/%d · +%d $" % [t.title, t.need, _progress[i], t.count, t.reward]
		else:
			_cards[i].text = "%s\n%s\n+%d $" % [t.title, t.need, t.reward]
	changed.emit()


func interact_point() -> Vector3:
	return global_position + Vector3(0, 1.1, 0) + global_transform.basis.z * 0.3


func hint(_player: Node) -> String:
	if dark:
		return "Dunkle Aufträge · Guss an der Theke abgeben"
	return "Aufträge – passendes Gussteil (oder Bronzefreund) in die Verkaufskiste = Bonus"


func interact(_player: Node) -> void:
	pass


# --- Art -------------------------------------------------------------------------

## Wall-mounted cork board (faces +Z): frame, cord and hook, the header pinned across the top of the cork,
## three pinned paper cards with text. The shapes
## are a model made in Blender (tools/blender/order_board.py); each card hangs from its pin and stirs a little.
func _build_art() -> void:
	if not StationKit.visual():
		return
	var model := StationModel.parts(MODEL)
	var frame := StationKit.wood("order_frame", {base_color = Color("#6d4c32"), weathering = 0.2})
	var cork := EnvMesh.surface("order_cork", {base_color = Color("#b98a5a"), stain_color = Color("#8a6040"), stains = 0.4,
		roughness_base = 0.95, macro = 0.15, grain = 0.2, noise_scale = 8.0})
	var iron := StationKit.metal("order_hook", {steel_color = Color("#3d3b39"), rust = 0.5, dents = 0.0, metallic_steel = 0.6})
	StationModel.add(self, model, "board_cork", cork)
	StationModel.add(self, model, "board_frame", frame)
	StationModel.add(self, model, "board_hook", iron, false, false)
	var size := Vector2(1.5, 0.95)
	var y := 1.55
	StationKit.label(self, "OFF THE BOOKS" if dark else "ORDERS", Transform3D(Basis(), Vector3(0, y + size.y * 0.5 - 0.1, 0.033)), 96, Color("#6a231c") if dark else Color("#f0e2c4"), 800, 0.0016)
	var paper := StationKit.paper()
	var pin := StandardMaterial3D.new()
	pin.albedo_color = Color("#c0392b")
	pin.roughness = 0.35
	StationModel.add(self, model, "pins", pin, false, false)
	for i in SLOTS:
		var x := -size.x * 0.5 + size.x * (i + 0.5) / SLOTS
		var tilt: float = [-0.05, 0.03, -0.02][i]
		var hang := Node3D.new()
		hang.position = StationModel.pivot(model, "card_%d" % i)
		add_child(hang)
		_hangers.append(hang)
		StationModel.add(hang, model, "card_%d" % i, paper, true, false)
		var l := StationKit.label(hang, "", Transform3D(Basis(Vector3.BACK, tilt), Vector3(x, y - 0.03, 0.0345) - hang.position), 30, Color("#2a2522"), 700, 0.0011)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = 340
		_cards.append(l)


## The cards stir in the draught of the hall, each a little out of step.
func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	for i in _hangers.size():
		var h: Node3D = _hangers[i]
		# Negative x swings the lower edge away from the cork, never into it.
		h.rotation = Vector3(-0.012 + sin(t * 0.9 + i * 2.1) * 0.01, 0.0, sin(t * 0.7 + i * 1.3) * 0.008)
