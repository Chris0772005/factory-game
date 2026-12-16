class_name Upgrades
extends Node
## Purchasable upgrades. The host owns the truth; peers get the owned list.
## Effects are read by stations through `level(id)` / `has(id)`.
## Entries marked `store` are hand tools: in the scrap hall they are not on the board but on the bench
## of the hardware store down the street (ToolOffer); the other halls sell them at their boards.

signal changed

const CATALOG := [
	# Scrap hall only: the first steps from bare hands to a foundry of one's own.
	{id = &"bucket_big", name = "Großer Eimer", desc = "Fasst 30 statt 12 Teile.", cost = 60, tier = 0, hall = true, store = true},
	{id = &"workbench", name = "Werkbank im Hinterzimmer", desc = "Aus Altblech, Federn, Schrauben und Rohr werden Waffen für den Pawn Shop.", cost = 120, tier = 0, hall = true},
	# Restoring finds (stage U24): the bench beside the workbench, its tools and the polisher on it.
	{id = &"restore_bench", name = "Restaurierbank", desc = "Funde bürsten, ausbeulen, polieren: ein Pokal bringt am Stand das Vierfache.", cost = 200, tier = 0, hall = true},
	{id = &"excavator", name = "Bagger & Mulde", desc = "Lädt den Berg selbst in die Mulde. Kowalski holt sie für 80 % ab.", cost = 450, tier = 0, hall = true},
	{id = &"truck", name = "Eigener LKW", desc = "Fährt volle Mulden selbst weg. Großhandel: +20 %.", cost = 600, tier = 0, hall = true, needs = &"excavator"},
	{id = &"excavator_fast", name = "Stärkere Hydraulik", desc = "Bagger fast doppelt so schnell.", cost = 800, tier = 0, hall = true, needs = &"excavator"},
	{id = &"foundry_corner", name = "Schmelzofen & Formkästen", desc = "Eigene Gießerei: Metall schmelzen und gießen. Guss bringt ein Vielfaches.", cost = 150, tier = 0, hall = true},
	{id = &"bellows_foot", name = "Fußblasebalg", desc = "Jeder Tritt bringt 50 % mehr Hitze.", cost = 120, tier = 0},
	{id = &"crucible_big", name = "Großer Tiegel", desc = "Fasst 5 statt 3 Liter.", cost = 180, tier = 0},
	{id = &"mold_slot", name = "Dritte Kavität", desc = "Jeder Formkasten nimmt ein Modell mehr.", cost = 220, tier = 0},
	{id = &"gloves", name = "Lederhandschuhe", desc = "25 % mehr Kraft beim Tragen, 30 % schneller im Schrott wühlen.", cost = 90, tier = 0, store = true},
	{id = &"shovel", name = "Schaufel", desc = "Doppelt so schnell durch den Schrottberg.", cost = 150, tier = 0, store = true},
	{id = &"magnet", name = "Magnet am Seil", desc = "Jeder Griff in den Schrott holt zwei Teile heraus.", cost = 240, tier = 0, store = true},
	{id = &"detector", name = "Metalldetektor", desc = "Piept bei Wertvollem: seltene Funde gut doppelt so oft.", cost = 420, tier = 0, store = true},
	# Tools for the metal thieves of the quarter (stage U21), on the hardware store's counter.
	{id = &"bolt_cutter", name = "Bolzenschneider", desc = "Knackt Ketten und Schlösser, kneift dickes Kabel ab.", cost = 120, tier = 0, store = true, hall = true},
	{id = &"hacksaw", name = "Metallsäge", desc = "Sägt einen Auspuff durch – laut, aber es geht.", cost = 180, tier = 0, store = true, hall = true},
	# The crew's own car (stage U23): bought where it stands for sale at the kerb (OwnCar), not at a board.
	{id = &"car", name = "Kiri '86 (gebraucht)", desc = "Eigenes Auto: fahren, Mitfahrer, Kofferraum für 6 Teile.", cost = 900, tier = 0, store = true, hall = true},
	{id = &"conveyor", name = "Förderband", desc = "Band vom Schrottberg zum Ofen: Schrott drauflegen, er fährt von selbst hinein.", cost = 500, tier = 0},
	{id = &"robot_arm", name = "Greifarm", desc = "Ein Roboterarm wühlt im Schrottberg und belädt das Förderband – ganz allein.", cost = 1200, tier = 0},
	{id = &"auto_bellows", name = "Gebläseautomat", desc = "Ein Elektrogebläse hält den Ofen heiß, solange Schrott oder Schmelze da ist – nie mehr treten.", cost = 400, tier = 0},
	{id = &"scrap_premium", name = "Schrott vom Wertstoffhof", desc = "Mehr Kupfer und Messing im Schrott.", cost = 260, tier = 0},
	{id = &"garage", name = "Garage freischalten", desc = "Mehr Platz, Mehrfach-Gießbaum, Abschrecken.", cost = 900, tier = 0, unlock = true},
	# Garage (tier 1).
	{id = &"gate_tree", name = "Gießbaum", desc = "Ein Kanal mehr: jeder Formkasten nimmt noch ein Modell.", cost = 600, tier = 1},
	{id = &"quench_oil", name = "Härteöl", desc = "Abschrecken in Öl statt Wasser: halbes Rissrisiko.", cost = 420, tier = 1},
	{id = &"blower", name = "Elektrogebläse", desc = "Der Ofen hält die Hitze doppelt so lange.", cost = 480, tier = 1},
	{id = &"scrapyard_regular", name = "Stammkunde am Wertstoffhof", desc = "Versiegelte Kisten für 20 statt 30 $.", cost = 350, tier = 1},
	{id = &"auto_rammer", name = "Stampfautomat", desc = "Formkästen formen ihr letztes Modell von selbst neu und stampfen sich fest.", cost = 800, tier = 1},
	{id = &"auto_breaker", name = "Rüttelrost", desc = "Fertige Formen rütteln sich selbst auf – kein Hammer mehr nötig.", cost = 900, tier = 1},
	{id = &"auto_pour", name = "Gieß-Hängebahn", desc = "Eine Pfanne an der Schiene holt Schmelze aus dem Tiegel im Ofen und gießt jede Form selbst.", cost = 1500, tier = 1},
	{id = &"auto_ship", name = "Schleuderversand", desc = "Liegengebliebene Gussstücke fliegen von selbst in die Verkaufskiste.", cost = 1400, tier = 1},
	{id = &"bell_foundry", name = "Glockengießerei pachten", desc = "Eine echte Halle: Glocken zeichnen, drehen, gießen, läuten.", cost = 4000, tier = 1, unlock = true},
	# Glockengießerei (tier 2).
	{id = &"crucible_huge", name = "Gießpfanne", desc = "Der Tiegel fasst 8 Liter – eine kleine Glocke in einem Zug.", cost = 900, tier = 2},
	{id = &"strickle_crank", name = "Kurbel an der Schablone", desc = "Jeder Dreh zählt doppelt.", cost = 650, tier = 2},
	{id = &"bell_tuner", name = "Stimmbank", desc = "Glocken werden nachgestimmt: klingen reiner.", cost = 1200, tier = 2},
	{id = &"iron_hall", name = "Eisenhalle kaufen", desc = "Kupolofen, Hallenkran, Formband – und die Kaiserglocke.", cost = 9000, tier = 2, unlock = true},
	# Eisenhalle (tier 3).
	{id = &"auto_molder", name = "Formautomat", desc = "Das Formband formt selbst – niemand muss pressen.", cost = 2500, tier = 3},
	{id = &"auto_pourer", name = "Gießautomat", desc = "Gießkasten am Formband: einmal aus der Pfanne füllen, er gießt jeden Kasten selbst.", cost = 3500, tier = 3},
	{id = &"auto_charger", name = "Beschickungsband", desc = "Ein Band wirft Eisenschrott von selbst in den Gichtkübel, solange das Formband Eisen braucht.", cost = 2800, tier = 3},
	{id = &"auto_blast", name = "Gebläsesteuerung", desc = "Das Gebläse am Kupolofen läuft von selbst, solange geschmolzen wird.", cost = 2200, tier = 3},
	{id = &"auto_tap", name = "Abstichkanal", desc = "Ein Bodenkanal pumpt Eisen aus dem Ofen direkt in den Gießkasten am Formband (braucht den Gießautomat).", cost = 4500, tier = 3},
	{id = &"hot_blast", name = "Heißwind", desc = "Der Kupolofen hält die Hitze doppelt so lange.", cost = 1600, tier = 3},
	{id = &"big_ladle", name = "Große Pfanne", desc = "Die Gießpfanne fasst 75 statt 50 Liter.", cost = 3000, tier = 3},
]

var owned := {}
var world: GameWorld


## Whether `u` is sold at the hardware store instead of the board in `world`.
static func in_store(u: Dictionary, world: GameWorld) -> bool:
	return bool(u.get("store", false)) and world != null and world.is_scrap_hall()


## Catalogue entries a level offers (its tier and every tier below).
static func catalog_for(tier: int, hall := false) -> Array:
	return CATALOG.filter(func(u: Dictionary) -> bool: return int(u.get("tier", 0)) <= tier and (hall or not u.get("hall", false)))


## In the scrap hall everything for the foundry is only sold once the
## foundry corner stands (ids that work without it are listed here).
const HALL_BASICS := [&"workbench", &"restore_bench", &"excavator", &"truck", &"excavator_fast", &"bucket_big", &"foundry_corner", &"gloves", &"shovel", &"magnet", &"detector", &"scrap_premium", &"bolt_cutter", &"hacksaw", &"car"]


func offered(u: Dictionary) -> bool:
	if world == null or not world.is_scrap_hall():
		return not u.get("hall", false)
	if u.has("needs") and not has(u.needs):
		return false
	return has(&"foundry_corner") or u.id in HALL_BASICS


func has(id: StringName) -> bool:
	return owned.has(id)


func info(id: StringName) -> Dictionary:
	for u in CATALOG:
		if u.id == id:
			return u
	return {}


func can_buy(id: StringName) -> bool:
	var u := info(id)
	return not u.is_empty() and not has(id) and world and world.money >= u.cost and int(u.get("tier", 0)) <= world.upgrade_tier() and offered(u)


## Client entry point; forwards to the host.
func request_buy(id: StringName) -> void:
	if Network.is_sim_authority():
		buy(id)
	else:
		_buy_remote.rpc_id(1, id)


@rpc("any_peer", "call_remote", "reliable")
func _buy_remote(id: StringName) -> void:
	buy(id)


func buy(id: StringName) -> bool:
	if not can_buy(id):
		return false
	var u := info(id)
	world.add_money(-u.cost)
	owned[id] = true
	Missions.report(world.get_tree(), &"upgrade", 1)
	world.popup_all(world.local_player().global_position + Vector3(0, 2.4, 0) if world.local_player() else Vector3.ZERO,
		"%s gekauft!" % u.name, UITheme.ACCENT)
	_broadcast()
	changed.emit()
	if u.get("unlock", false) and world.has_method(&"on_unlock"):
		world.on_unlock(id)
	return true


func _broadcast() -> void:
	if Network.is_online() and multiplayer.is_server():
		_sync.rpc(PackedStringArray(owned.keys()))


func _ready() -> void:
	Network.peer_ready.connect(_on_peer_ready)


## Host: a player who has just joined learns what the crew owns (after that it comes with every purchase).
func _on_peer_ready(id: int, _level: String) -> void:
	if is_inside_tree() and Network.is_online() and multiplayer.is_server() and not owned.is_empty():
		_sync.rpc_id(id, PackedStringArray(owned.keys()))


@rpc("authority", "call_remote", "reliable")
func _sync(ids: PackedStringArray) -> void:
	owned.clear()
	for id in ids:
		owned[StringName(id)] = true
	changed.emit()


func to_save() -> Array:
	return owned.keys().map(func(k): return String(k))


func load_save(ids: Array) -> void:
	owned.clear()
	for id in ids:
		owned[StringName(id)] = true
	changed.emit()
