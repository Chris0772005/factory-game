class_name CrateDelivery
extends Node3D
## Pallet of sealed scrapyard crates. Using it buys one (FoundryRules.CRATE_PRICE)
## and hands it to the worker; the contents are rolled on the host.

const PALLET := "res://assets/models/machinery/pallet.glb"
## The crate on top of the stack, which jumps a little when one is bought.
const JUMP_TIME := 0.45

var _art: Node3D
var _top: Node3D
var _top_rest := Transform3D.IDENTITY
var _jump := 10.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(&"interactable")
	StationKit.box_collider(self, Vector3(1.2, 0.9, 1.2), Transform3D(Basis(), Vector3(0, 0.45, 0)))
	if not StationKit.visual():
		return
	# Pallet from tools/blender/sealed_crate.py (pallet.glb), the layout StationKit.pallet has, warped
	# boards and nail heads.
	var model := StationModel.parts(PALLET)
	StationModel.add(self, model, "pallet_wood", StationKit.wood("pallet_model", {scan = "rough_wood", base_color = Color("#b3966e"),
		grain_color = Color("#75593a"), weathering = 0.4, variation = 0.18}))
	StationModel.add(self, model, "pallet_nails", StationKit.metal("pallet_nails", {steel_color = Color("#4a4744"), rust = 0.6,
		metallic_steel = 0.5, roughness_steel = 0.6}))
	# Display stack: three crates on the pallet, one more on top, slightly askew.
	# (On the deck, 0.144 high; the crate's origin is its floor. They used to hover 16 cm above it.)
	var deck := 0.144
	var spots := [Vector3(-0.27, deck, -0.25), Vector3(0.25, deck, -0.22), Vector3(-0.22, deck, 0.27),
		Vector3(-0.05, deck + SealedCrate.SIZE.y, -0.05)]
	for i in spots.size():
		var crate := SealedCrate.new()
		crate.freeze = true
		crate.position = spots[i]
		crate.rotation.y = [0.08, -0.12, 0.2, -0.35][i]
		add_child(crate)
		crate.collision_layer = 0
		crate.collision_mask = 0
		if i == spots.size() - 1:
			_top = crate
			_top_rest = crate.transform
	# Painted on the front deck board, flat (it stood in the air in front of the pallet).
	StationKit.label(self, "WERTSTOFFHOF-KISTEN",
		Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.12, deck + 0.004, 0.53)), 40, Color("#f0e2c4"), 800, 0.0012)


func interact_point() -> Vector3:
	return global_position + Vector3(0, 0.7, 0)


func hint(_player: Node) -> String:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	return "[F] Versiegelte Kiste kaufen · %d $ (Inhalt: Überraschung)" % FoundryRules.crate_price(world)


func interact(player: Node) -> void:
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null or not Network.is_sim_authority():
		return
	var p := player as Player
	var price := FoundryRules.crate_price(world)
	if world.money < price:
		world.popup_all(interact_point() + Vector3(0, 0.8, 0), "Zu wenig Geld", Color("#ff6b5a"))
		return
	world.add_money(-price)
	var crate: Node = world.spawn_entity({type = "sealed_crate", pos = p._hand_target(), contents = String(FoundryRules.roll_crate())})
	if crate is Item:
		p.grab(crate)
	Sfx.play(&"pickup", interact_point(), -4.0)
	_jump_all()


func _jump_all() -> void:
	_jump = 0.0
	if Network.is_online() and multiplayer.is_server():
		_jump_remote.rpc()


@rpc("authority", "call_remote", "unreliable")
func _jump_remote() -> void:
	_jump = 0.0


## Visual only: the top crate hops up a hand's breadth, tilts and lands with a small bounce.
func _process(delta: float) -> void:
	if _top == null or _jump > JUMP_TIME:
		return
	_jump += delta
	var t := clampf(_jump / JUMP_TIME, 0.0, 1.0)
	var lift := 0.09 * sin(t * PI) * (1.0 - t) + 0.012 * absf(sin(t * PI * 3.0)) * t * (1.0 - t) * 4.0
	var tilt := 0.12 * sin(t * PI * 2.0) * (1.0 - t)
	_top.transform = _top_rest * Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0, lift, 0))
	if t >= 1.0:
		_top.transform = _top_rest
