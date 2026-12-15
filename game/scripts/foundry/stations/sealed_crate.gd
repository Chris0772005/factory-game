class_name SealedCrate
extends Item
## A nailed-shut crate from the scrapyard with an unknown mix of metal. Throw
## it into the furnace: it burns open and melts in as one charge. What it
## was shows only in the casting (the alloy), except that gold glints as it
## goes in. The contents id lives on the host only.

const MODEL := "res://assets/models/machinery/sealed_crate.glb"
const SIZE := Vector3(0.42, 0.36, 0.42)

var contents := &"cable"


static func create_crate(data: Dictionary) -> SealedCrate:
	var c := SealedCrate.new()
	c.kind = &"sealed_crate"
	c.mass = 6.0
	c.position = data.pos
	c.contents = StringName(data.get("contents", "cable"))
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = SIZE
	shape.shape = box
	shape.position.y = SIZE.y * 0.5
	c.add_child(shape)
	c.physics_material_override = PhysicsMaterial.new()
	c.physics_material_override.friction = 0.9
	return c


func _ready() -> void:
	if not StationKit.visual():
		return
	# Shapes from tools/blender/sealed_crate.py: rough laths nailed on corner posts, a steel strap with its
	# crimped clip, a lead seal on a wire and a freight tag.
	var model := StationModel.parts(MODEL)
	StationModel.add(self, model, "crate_boards", StationKit.wood("sealed_crate", {scan = "rough_wood", base_color = Color("#a8825a"),
		grain_color = Color("#6d4c32"), weathering = 0.35, variation = 0.18}))
	StationModel.add(self, model, "crate_iron", StationKit.metal("crate_bands", {steel_color = Color("#3b3937"), rust = 0.7,
		metallic_steel = 0.5, roughness_steel = 0.6}))
	StationModel.add(self, model, "crate_seal", StationKit.metal("crate_lead", {steel_color = Color("#7a7d80"), rust = 0.0,
		dents = 0.8, metallic_steel = 0.55, roughness_steel = 0.6}))
	StationModel.add(self, model, "crate_tag", StationKit.paper(), false, false)
	var h := SIZE.y
	var tag_basis := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, 0.12)
	StationKit.label(self, "WERTSTOFFHOF\nFracht Nr. %04d" % (absi(hash(String(name))) % 10000),
		Transform3D(tag_basis, Vector3(SIZE.x * 0.5 + 0.0022, h - 0.07, -SIZE.z * 0.5 + 0.085)), 22, Color(0.12, 0.1, 0.09), 600, 0.0011)
	# Stencilled "?" on two faces.
	for face in 2:
		var basis := Basis(Vector3.UP, face * PI * 0.5)
		StationKit.label(self, "?", Transform3D(basis, basis * Vector3(0, h * 0.5, SIZE.z * 0.5 + 0.004)), 220, Color(0.15, 0.09, 0.05, 0.85), 900, 0.0012)


## Litres of metal per kind for the furnace (one charge).
func melt_mix() -> Dictionary:
	var info: Dictionary = FoundryRules.CRATES.get(contents, FoundryRules.CRATES[&"cable"])
	return (info.mix as Dictionary).duplicate()


## Burning open in the furnace: a puff of smoke, and gold glints.
func on_melted(furnace: Node3D) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null:
		return
	var top := furnace.global_position + Vector3(0, 1.4, 0)
	if melt_mix().has(&"gold"):
		world.popup_all(top, "Da glitzert was… ✨", Color("#ffcf3f"))
	else:
		world.popup_all(top, "Was war da wohl drin?", UITheme.ACCENT)


func held_hint(_player: Node) -> String:
	return "Versiegelte Kiste – in den Ofen werfen   [RMB] Werfen"
