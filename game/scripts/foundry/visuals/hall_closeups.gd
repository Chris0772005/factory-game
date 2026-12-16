extends Node
## The foundry corner of the scrap hall in its daylight, for judging station art where it stands in
## the game: the corner is bought, the furnace hot, the crucible in the drum, a pattern in the first
## mould box. Several shots in one run (one shader warm-up):
## `-- --shots=furnace,bellows,flue,crucible,mold,mold_top,break --out=/abs/dir` -> hall_<shot>.png.
## `break` strikes the mould open first and shoots its sand in flight. Run with `--fixed-fps 30`, so the
## clods fly by game time and not by the software renderer's slow frames.
## `--level=garage` stages the garage instead (its furnace, moulds and workshop stations); the workshop
## shots `bench,vise,lamp,trough,crate,board` frame the pattern bench, quench trough, sell crate and order
## board of whichever level is loaded.

var world: GameWorld
var _shots: PackedStringArray = ["furnace"]
var _out := "."
var _extra: Array = []
## `--burst=N`: N more frames of each shot, 3 frames apart (hall_<shot>_<k>.png), to see motion.
var _burst := 0
var _level := "scrap_hall"


func _ready() -> void:
	SaveGame.disabled = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=").split(",")
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--burst="):
			_burst = int(arg.trim_prefix("--burst="))
		elif arg.begins_with("--upgrades="):
			_extra = Array(arg.trim_prefix("--upgrades=").split(","))
		elif arg.begins_with("--level="):
			_level = arg.trim_prefix("--level=")
	world = load("res://scenes/%s.tscn" % _level).instantiate()
	add_child(world)
	_stage.call_deferred()


func _stage() -> void:
	await get_tree().physics_frame
	if _level == "scrap_hall":
		world.upgrades.load_save(["foundry_corner", "workbench"] + _extra)
	elif not _extra.is_empty():
		world.upgrades.load_save(_extra)
	await _frames(4)
	# Halls without a hand furnace or moulds (the iron hall) still get their machine shots.
	var furnaces := world.find_children("*", "Furnace", true, false)
	var furnace: Furnace = furnaces[0] if not furnaces.is_empty() else null
	var f := Vector3.ZERO
	if furnace:
		furnace.heat = 0.9
		f = furnace.global_position
	var molds := get_tree().get_nodes_in_group(&"molds")
	var mold: MoldBox = molds[0] if not molds.is_empty() else null
	if mold:
		mold.add_pattern(DrawingSamples.star().to_code())
	var me := world.local_player()
	me.global_position = f + Vector3(4.0, 0.1, 4.0)
	var cam := Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.add_child(OutlinePass.create())
	cam.make_current()
	# A second, cold crucible on the floor in front of the furnace, to be seen whole.
	if furnace:
		world.spawn_entity({type = "crucible", pos = f + Vector3(0.9, 0.05, 1.3)})
	await _frames(2)
	var crucible: Crucible = null
	for c: Crucible in get_tree().get_nodes_in_group(&"crucibles"):
		if c.global_position.distance_to(f + Vector3(0.9, 0.05, 1.3)) < 0.5:
			crucible = c
	if crucible == null:
		crucible = get_tree().get_first_node_in_group(&"crucibles")
	var m := mold.global_position if mold else f
	var views := {
		"furnace": [f + Vector3(1.9, 1.6, 2.2), f + Vector3(0.25, 0.55, 0)],
		"front": [f + Vector3(-0.2, 1.3, 2.1), f + Vector3(0.0, 0.5, 0)],
		"rim": [f + Vector3(0.55, 1.35, 0.85), f + Vector3(-0.1, 0.65, -0.1)],
		"bellows": [f + Vector3(1.9, 0.95, 1.1), f + Vector3(1.0, 0.15, 0)],
		"flue": [f + Vector3(-1.4, 1.7, -1.6), f + Vector3(0, 1.2, -0.6)],
		"mold": [m + Vector3(1.4, 1.5, 1.8), m + Vector3(0, 0.35, 0)],
		"mold_top": [m + Vector3(0.3, 2.0, 1.0), m + Vector3(0, 0.35, 0)],
		"break": [m + Vector3(1.6, 1.4, 2.4), m + Vector3(0, 0.6, 0)],
	}
	if crucible:
		views["crucible"] = [crucible.global_position + Vector3(0.55, 0.55, 0.75), crucible.global_position + Vector3(0, 0.22, 0)]
	for iron: Node3D in world.find_children("*", "AutoIron", true, false):
		var belt: Node3D = iron._belt
		if belt:
			var bx := belt.global_basis.x
			var bz := belt.global_basis.z
			views["iron_belt"] = [belt.global_position + bx * 1.2 + bz * 1.6 + Vector3(0, 0.9, 0), belt.global_position + bx * 1.0]
			views["iron_drive"] = [belt.global_position - bz * 1.1 + bx * 0.9 + Vector3(0, 0.4, 0), belt.global_position + bx * 0.2 - bz * 0.3]
	# Workshop stations, framed from their working side (local +z) wherever they stand.
	for spec: Array in [["bench", "ModelBench", Vector3(0.9, 1.7, 1.6), Vector3(0, 0.8, 0)],
			["vise", "ModelBench", Vector3(-0.25, 1.2, 0.85), Vector3(-0.5, 1.0, 0.38)],
			["lamp", "ModelBench", Vector3(0.75, 1.5, 0.55), Vector3(0.3, 1.2, -0.15)],
			["trough", "QuenchTrough", Vector3(-1.2, 1.5, 1.6), Vector3(0, 0.35, 0)],
			["crate", "SellCrate", Vector3(1.4, 1.5, 1.9), Vector3(0, 0.55, -0.2)],
			["board", "OrderBoard", Vector3(0.6, 1.6, 2.2), Vector3(0, 1.55, 0)],
			["workbench", "Workbench", Vector3(0.3, 1.8, 2.7), Vector3(0.1, 1.15, 0)],
			["pegboard", "Workbench", Vector3(0.1, 1.6, 1.3), Vector3(0.1, 1.5, -0.35)],
			["anvil", "Workbench", Vector3(2.2, 1.2, 0.9), Vector3(1.53, 0.6, 0.12)],
			["bucket", "ScrapBucket", Vector3(0.7, 1.1, 0.9), Vector3(0, 0.25, 0)],
			["water", "WaterBucket", Vector3(0.6, 0.9, 0.8), Vector3(0, 0.2, 0)],
			["hammer", "Hammer", Vector3(0.7, 1.0, 0.9), Vector3(0, 0.35, 0)],
			["delivery", "CrateDelivery", Vector3(1.2, 1.4, 1.6), Vector3(0, 0.4, 0)],
			["cupola", "CupolaFurnace", Vector3(3.2, 2.6, 4.2), Vector3(0, 1.8, 0)],
			["skip_mid", "CupolaFurnace", Vector3(3.6, 1.6, 2.6), Vector3(1.6, 1.4, -0.1)],
			["skip_top", "CupolaFurnace", Vector3(3.2, 3.6, 2.4), Vector3(1.1, 3.6, -0.1)],
			["tap", "CupolaFurnace", Vector3(1.3, 2.4, 2.6), Vector3(0, 2.1, 1.0)],
			["ladle", "Ladle", Vector3(1.4, 0.6, 1.8), Vector3(0, -0.1, 0)],
			["ladle_gear", "Ladle", Vector3(1.9, 1.1, -1.6), Vector3(0.45, 0.7, -0.4)],
			["ladle_yoke", "Ladle", Vector3(0.9, 1.7, 1.1), Vector3(0, 1.15, 0)],
			["crane", "HallCrane", Vector3(4.0, 1.0, 5.0), Vector3(0, 3.5, 0)],
			["moldline", "MoldLine", Vector3(3.0, 2.4, 4.0), Vector3(0, 0.6, 0)]]:
		var found := world.find_children("*", spec[1], true, false)
		if found.is_empty():
			continue
		var node := found[0] as Node3D
		views[spec[0]] = [node.global_transform * (spec[2] as Vector3), node.global_transform * (spec[3] as Vector3)]
	# Automation (stage with --upgrades=conveyor,robot_arm,auto_bellows).
	for line: ScrapLine in get_tree().get_nodes_in_group(&"scrap_lines"):
		var mid := line._start + (line.furnace.global_position - line._start) * 0.5
		views["line"] = [mid + line._dir.cross(Vector3.UP) * -2.6 + Vector3(0, 1.6, 0), mid]
		views["hopper"] = [line._start + Vector3(-line._dir.x, 0, -line._dir.z) * 1.4 + Vector3(0.4, 1.1, 0.9), line._start]
		var head := line._start + line._belt.global_basis.x * line.length
		var side := line._belt.global_basis.z
		views["head"] = [head + side * 1.1 - line._belt.global_basis.x * 0.6 + Vector3(0, 0.35, 0), head + Vector3(0, -0.05, 0)]
		views["tail"] = [line._start - side * 1.1 + line._belt.global_basis.x * 0.9 + Vector3(0, 0.3, 0), line._start + line._belt.global_basis.x * 0.2 - side * 0.3 + Vector3(0, -0.1, 0)]
		views["arm"] = [line._arm_base + Vector3(1.6, 1.8, 1.9), line._arm_base + Vector3(0, 0.9, 0)]
	for auto: Node3D in world.find_children("*", "AutoFoundry", true, false):
		if auto._blower != null:
			views["blower"] = [auto._blower.global_transform * Vector3(-1.0, 0.75, 0.55), auto._blower.global_transform * Vector3(0, 0.38, 0)]
	await _frames(110)
	for name in _shots:
		var v: Array = views.get(name, views["furnace"])
		cam.look_at_from_position(v[0], v[1])
		if name == "break" and mold:
			mold._art.shatter()
			await _frames(9)
		elif name.begins_with("skip_"):
			# The skip on its way up (mid) or tipping at the top; the animation runs down 0.32 in 12 frames.
			var cupola := world.find_children("*", "CupolaFurnace", true, false)
			if not cupola.is_empty():
				cupola[0]._skip_anim = 0.42 if name == "skip_mid" else 0.82
			await _frames(12)
		else:
			await _frames(12)
		# Only the hall: no HUD, letters or menus over the picture.
		for layer: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
			layer.visible = false
		await _frames(1)
		get_viewport().get_texture().get_image().save_png(_out.path_join("hall_%s.png" % name))
		print("Saved shot ", name)
		for k in _burst:
			await _frames(3)
			get_viewport().get_texture().get_image().save_png(_out.path_join("hall_%s_%d.png" % [name, k]))
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
