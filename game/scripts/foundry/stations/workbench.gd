class_name Workbench
extends Node3D
## The workbench in the back of the hall: the side business. Scrap from the
## bucket becomes crude weapons (FoundryRules.RECIPES), which go back into
## the bucket as hot goods for the pawnbroker. [F] with the bucket at the
## bench builds everything the load allows.

const GROUP := &"workbenches"
const SIZE := Vector3(2.4, 0.95, 0.8)
const MODEL := "res://assets/models/machinery/weapon_bench.glb"
## Where the stump of the anvil stands, right of the bench (weapon_bench.py: STUMP).
const STUMP := Vector3(1.53, 0.0, 0.12)
const USE_RANGE := 3.0


func _init() -> void:
	name = "Workbench"


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(GROUP)
	add_to_group(&"interactable")
	StationKit.box_collider(self, SIZE, Transform3D(Basis(), Vector3(0, SIZE.y * 0.5, 0)))
	StationKit.box_collider(self, Vector3(0.36, 0.72, 0.36), Transform3D(Basis(), STUMP + Vector3(0, 0.36, 0)))
	_build_art()


func interact_point() -> Vector3:
	return global_position + Vector3(0, SIZE.y, 0)


func in_reach(player: Node3D) -> bool:
	return interact_point().distance_to(player.global_position + Vector3(0, 0.9, 0)) < USE_RANGE


func hint(_player: Node) -> String:
	return "Werkbank · Eimer herbringen und [F]: Waffen aus Schrott basteln"


func interact(_player: Node) -> void:
	pass


## What `contents` allows to build, greedily in recipe order: {made = [kinds], rest = [kinds]}.
static func plan(contents: Array) -> Dictionary:
	var rest := contents.duplicate()
	var made := []
	for recipe: Dictionary in FoundryRules.RECIPES:
		while true:
			var probe := rest.duplicate()
			var ok := true
			for need: StringName in recipe.needs:
				var at := probe.find(need)
				if at < 0:
					ok = false
					break
				probe.remove_at(at)
			if not ok:
				break
			rest = probe
			made.append(recipe.makes)
	return {made = made, rest = rest}


## What F with `bucket` would do, for the hint.
func bucket_hint(bucket: ScrapBucket) -> String:
	var made: Array = plan(bucket.contents).made if Network.is_sim_authority() else []
	if made.is_empty():
		return "Werkbank: dafür fehlen Teile (z. B. 2× Altblech = Blechklinge)" if Network.is_sim_authority() else "[F] Basteln"
	var names := {}
	for k: StringName in made:
		var n: String = FoundryRules.HOT[k].name
		names[n] = int(names.get(n, 0)) + 1
	var parts := PackedStringArray()
	for n: String in names:
		parts.append("%d× %s" % [names[n], n])
	return "[F] Basteln: %s" % ", ".join(parts)


## Host: builds everything the bucket's load allows; the weapons go back in.
func craft(bucket: ScrapBucket) -> int:
	var result := plan(bucket.contents)
	var made: Array = result.made
	if made.is_empty():
		return 0
	var missions := Missions.of(get_tree())
	if missions:
		missions.open_street()
	var out: Array[StringName] = []
	for k: StringName in result.rest:
		out.append(k)
	for k: StringName in made:
		out.append(k)
	bucket.contents = out
	bucket._changed()
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world:
		world.popup_all(interact_point() + Vector3(0, 0.5, 0), "%d Waffe%s gebastelt" % [made.size(), "" if made.size() == 1 else "n"], UITheme.BAD)
	Missions.report(get_tree(), &"craft", made.size())
	if Network.is_online():
		_fx.rpc()
	else:
		_fx()
	return made.size()


@rpc("authority", "call_local", "reliable")
func _fx() -> void:
	Sfx.play(&"hammer_clank", interact_point(), -2.0, 0.1)
	FoundryFX.sparks(get_parent(), interact_point() + Vector3(0, 0.1, 0), 10)


## Faces +Z (shapes from tools/blender/weapon_bench.py): a heavy bench of thick planks with wedged through
## tenons, a pegboard with the tools on hooks and their outlines painted on, a cast vise at the left and a
## small anvil on a stump to the right.
func _build_art() -> void:
	if not StationKit.visual():
		return
	var model := StationModel.parts(MODEL)
	# (An old, cracked beam scan: no board joints drawn across the thick planks.)
	StationModel.add(self, model, "wb_timber", StationKit.wood("workbench", {scan = "rough_wood", base_color = Color("#6b5038"),
		grain_color = Color("#3f2c1c"), weathering = 0.45}))
	StationModel.add(self, model, "wb_board", StationKit.wood("pegboard", {scan = "white_oak_veneer", base_color = Color("#7d5f43"),
		grain_color = Color("#5d4530"), weathering = 0.1, grain_strength = 0.15}))
	var hole := StandardMaterial3D.new()
	hole.albedo_color = Color("#17120e")
	hole.roughness = 1.0
	hole.cull_mode = BaseMaterial3D.CULL_DISABLED
	StationModel.add(self, model, "wb_holes", hole, false, false)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#e6dcc0")
	paint.roughness = 0.85
	StationModel.add(self, model, "wb_paint", paint, false, false)
	var steel := StationKit.metal("workbench_steel", {steel_color = Color("#4a4f54"), rust = 0.3, metallic_steel = 0.7, roughness_steel = 0.45})
	StationModel.add(self, model, "wb_steel", steel)
	StationModel.add(self, model, "wb_vise_steel", steel)
	StationModel.add(self, model, "wb_handles", StationKit.wood("tool_handles", {scan = "white_oak_veneer", base_color = Color("#a87b4f"),
		grain_color = Color("#6e4c2e"), weathering = 0.05}))
	StationModel.add(self, model, "wb_vise", StationKit.metal("workbench_vise", {steel_color = Color("#3a3d40"), paint = 0.92,
		paint_color = Color("#2f5d62"), rust = 0.25, dents = 0.4, metallic_steel = 0.6, roughness_steel = 0.5}))
	StationModel.add(self, model, "wb_anvil", StationKit.metal("workbench_anvil", {steel_color = Color("#2b2d30"), rust = 0.3,
		dents = 0.5, metallic_steel = 0.75, roughness_steel = 0.42}))
	StationModel.add(self, model, "wb_stump", StationKit.wood("anvil_stump", {scan = "rough_wood", base_color = Color("#7a5a3c"),
		grain_color = Color("#4a3522"), weathering = 0.35}))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#ffd9a0")
	lamp.light_energy = 1.4
	lamp.omni_range = 4.0
	lamp.position = Vector3(0, SIZE.y + 1.3, 0.3)
	add_child(lamp)
