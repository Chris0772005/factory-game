class_name SaveGame
## Host-side save file: money, upgrades, the level to resume in, the gallery
## of best castings, the loan at the bank, the hands the crew has hired and the
## day and hour in the quarter.
##
## Only real play sessions touch the file. Tests (scenes under `res://tests/`),
## showcase/screenshot runs (`--shot=`), attract-mode menu backgrounds and runs
## started with `-- --no-save` neither read nor write it, so they always start
## from a fresh install's state (0 $, no upgrades) and never leak into the
## player's progress. Showcase scenes can also set `disabled` themselves.

const PATH := "user://molten_mates_save.json"
const VERSION := 2

## Set by scenes that stage the world (showcases, tools) before building a level.
static var disabled := false
## {time, rate} of the last save, filled by load_into (OfflineIncome reads it).
static var last_away := {}


## True when this run may read and write the save file.
static func is_active() -> bool:
	if disabled:
		return false
	for arg in OS.get_cmdline_user_args():
		if arg == "--no-save" or arg.begins_with("--shot="):
			return false
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.current_scene and tree.current_scene.scene_file_path.begins_with("res://tests/"):
		return false
	return true


## `level`: scene to resume in (defaults to the world's own level).
static func save(world: GameWorld, level := "") -> void:
	if not is_active():
		return
	var data := {
		version = VERSION,
		money = world.money,
		upgrades = world.upgrades.to_save() if world.upgrades else [],
		level = level if level != "" else world.level_path(),
		guide = (world.get("guide") as Guide).to_save() if world.get("guide") else "",
		missions = Missions.of(world.get_tree()).to_save() if Missions.of(world.get_tree()) else {},
		finds = (world.get("find_book") as FindBook).to_save() if world.get("find_book") else [],
		bank = world.bank.to_save() if world.bank else {},
		hands = HiredHand.to_save(world.get_tree()),
		clock = TownClock.to_save(world.get_tree()),
		reputation = Reputation.save_of(world.get_tree()),
		deals = Deals.save_of(world.get_tree()),
		theft = MetalTheft.save_of(world.get_tree()),
		car = OwnCar.save_of(world.get_tree()),
		time = Time.get_unix_time_from_system(),
		rate = _rate(world),
	}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


static func load_into(world: GameWorld) -> bool:
	if not is_active() or not FileAccess.file_exists(PATH):
		if is_active():
			# A new game: no standing or deals from an earlier session in this process.
			Reputation.carried = []
			Deals.carried = {}
			# (The yard and the cars read the old state when the hall was built: full again.)
			MetalTheft.load_save(world.get_tree(), {})
			OwnCar.load_save(world.get_tree(), {})
		return false
	var f := FileAccess.open(PATH, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text()) if f else null
	if typeof(data) != TYPE_DICTIONARY or data.get("version", 0) != VERSION:
		return false
	world.money = int(data.get("money", 0))
	# What was in the till is not earned again: no mission counts it.
	var missions := Missions.of(world.get_tree())
	if missions:
		missions.unearned(func() -> void: world.money_changed.emit(world.money))
	else:
		world.money_changed.emit(world.money)
	if world.upgrades:
		world.upgrades.load_save(data.get("upgrades", []))
	if world.get("guide"):
		(world.get("guide") as Guide).load_save(data.get("guide", 0))
	if Missions.of(world.get_tree()):
		Missions.of(world.get_tree()).load_save(data.get("missions", {}))
	if world.get("find_book"):
		(world.get("find_book") as FindBook).load_save(data.get("finds", []))
	if world.bank:
		world.bank.load_save(data.get("bank", {}))
	HiredHand.load_save(world.get_tree(), data.get("hands", []))
	TownClock.load_save(world.get_tree(), data.get("clock", {}))
	Reputation.carried = []
	var rep_data: Dictionary = data.get("reputation", {}) if typeof(data.get("reputation", {})) == TYPE_DICTIONARY else {}
	if Reputation.of(world.get_tree()):
		Reputation.of(world.get_tree()).load_save(rep_data)
	elif not rep_data.is_empty():
		Reputation.carried = [float(rep_data.get("trade", 0.0)), float(rep_data.get("street", 0.0))]
	Deals.load_save(world.get_tree(), data.get("deals", {}))
	MetalTheft.load_save(world.get_tree(), data.get("theft", {}))
	OwnCar.load_save(world.get_tree(), data.get("car", {}))
	last_away = {time = float(data.get("time", 0.0)), rate = float(data.get("rate", 0.0))}
	return true


## Income to remember: the live rate, or the last saved one while none is measured yet.
static func _rate(world: GameWorld) -> float:
	var idle := world.get("offline") as OfflineIncome
	if idle == null or not OfflineIncome.full_auto(world):
		return 0.0
	var now := idle.rate()
	return now if now > 0.0 else float(last_away.get("rate", 0.0))


## Level the saved game continues in (the backyard on a fresh install).
static func saved_level(fallback: String) -> String:
	if not is_active() or not FileAccess.file_exists(PATH):
		return fallback
	var f := FileAccess.open(PATH, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text()) if f else null
	if typeof(data) != TYPE_DICTIONARY or data.get("version", 0) != VERSION:
		return fallback
	var level := str(data.get("level", ""))
	return level if level != "" and ResourceLoader.exists(level) else fallback


static func reset() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	HiredHand.pay_roll = []
	TownClock.last = {}
	Reputation.carried = []
	Deals.carried = {}
	MetalTheft.carried = {}
	OwnCar.carried = {}
