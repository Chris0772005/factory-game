class_name QuenchTrough
extends Node3D
## Galvanised water tub on brick feet. Scoop the bucket here (WaterBucket);
## a hot casting thrown in hisses, steams and is cold at once. Visual cooling
## runs on every peer (each sees the piece land), so it needs no RPC.

const SIZE := Vector3(1.5, 0.62, 0.72)
const WATER_Y := 0.5
const MODEL := "res://assets/models/machinery/quench_trough.glb"
## Bucket reach from the tub's rim (horizontal, m): the carried bucket hangs
## ~0.7 m in front of the worker, so they stand about that far off the rim.
const REACH := 1.4

var _water_mat: ShaderMaterial
var _stir := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(&"interactable")
	add_to_group(&"quench_troughs")
	_build_collision()
	var area := Area3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(SIZE.x - 0.1, 0.4, SIZE.z - 0.1)
	shape.shape = box
	area.add_child(shape)
	area.position.y = WATER_Y - 0.1
	add_child(area)
	area.body_entered.connect(_on_body_entered)
	if StationKit.visual():
		_build_art()


func _build_collision() -> void:
	var t := 0.05
	var h := SIZE.y
	StationKit.box_collider(self, Vector3(SIZE.x, 0.1, SIZE.z), Transform3D(Basis(), Vector3(0, 0.12, 0)))
	for s: float in [-1.0, 1.0]:
		StationKit.box_collider(self, Vector3(SIZE.x, h, t), Transform3D(Basis(), Vector3(0, h * 0.5, s * (SIZE.z - t) * 0.5)))
		StationKit.box_collider(self, Vector3(t, h, SIZE.z), Transform3D(Basis(), Vector3(s * (SIZE.x - t) * 0.5, h * 0.5, 0)))


## Tub, lime band, brick piers and the water's outline are a model made in Blender
## (tools/blender/quench_trough.py); the game puts its scans and the water shader on them.
func _build_art() -> void:
	var model := StationModel.parts(MODEL)
	# (A galvanised tub: sheet steel with the yellowish rust of zinc gone thin.)
	var steel := StationKit.metal("trough_steel", {scan = StationKit.METAL_SHEET, steel_color = Color("#9fa6a9"), rust = 0.3, dents = 0.15,
		metallic_steel = 0.5, roughness_steel = 0.45})
	StationModel.add(self, model, "trough_tub", steel)
	var lime := StationKit.clay("trough_lime", {body_color = Color("#bdb6a4"), glaze = 0.0, cracks = 0.3, soot = 0.45,
		soot_from = 0.0, soot_to = 0.6, roughness_base = 0.8, drip_amount = 0.0})
	StationModel.add(self, model, "trough_scale", lime, false, false)
	var brick := StationKit.clay("trough_brick", {body_color = Color("#86594d"), glaze = 0.0, cracks = 0.25, soot = 0.2,
		soot_from = 0.0, soot_to = 0.3})
	StationModel.add(self, model, "trough_bricks", brick)
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/fx_water.gdshader")
	var water := StationModel.add(self, model, "trough_water", _water_mat, false, false)
	if water != null:
		water.position.y = WATER_Y
	# Stencilled on the front wall, which leans out a little toward the rim.
	StationKit.label(self, "WASSER", Transform3D(Basis(Vector3.RIGHT, 0.06), Vector3(0, 0.36, SIZE.z * 0.5 + 0.0035)), 72, Color("#e9e3d6"), 800, 0.0012)
	_build_details()


## The small parts of the tub (MachineDetail, TECH_SPEC Modul Y, Stufe U12): a grab handle high on either
## end, a drain cock on a short pipe at the foot of one end. Seams and rivets are in the model.
func _build_details() -> void:
	var hx := SIZE.x * 0.5
	var lean := 0.06
	var d := MachineDetail.Parts.new()
	for s: float in [-1.0, 1.0]:
		var skin := 0.0135
		# The short walls lean out toward the top: the handles follow that lean.
		var end_tilt := Basis(Vector3.BACK, -s * lean)
		var end_out := end_tilt * Vector3(s, 0, 0)
		var end_mid := Vector3(s * (hx - 0.0125), 0.12 + (SIZE.y - 0.12) * 0.5, 0)
		MachineDetail.handle(d, end_mid + end_tilt * Vector3(s * skin, 0.12, -0.09), end_mid + end_tilt * Vector3(s * skin, 0.12, 0.09), end_out, 0.05, 0.008)
	# Drain: a pipe stub with a flange and a small hand wheel, low on the right end. The flange lies on the
	# end wall, which leans out toward the top (its outside at y 0.2 is 0.17 * tan(lean) in from x 0.75).
	var wall_x := hx + (0.2 - (0.12 + (SIZE.y - 0.12) * 0.5)) * tan(lean)
	var wall_out := Vector3(cos(lean), -sin(lean), 0)
	var drain := Vector3(wall_x, 0.2, 0.14)
	d.steel.append(EnvMesh.piece(EnvMesh.cylinder(0.024, 0.024, 0.1, 10), Transform3D(Basis(Vector3.BACK, -PI * 0.5), drain + Vector3(0.05, 0, 0)), 0.5))
	MachineDetail.flange(d, drain + wall_out * 0.005, wall_out, 0.05, 0.01, 4, 0.012)
	d.steel.append(EnvMesh.piece(EnvMesh.cylinder(0.008, 0.008, 0.06, 6), Transform3D(Basis(), drain + Vector3(0.07, 0.04, 0)), 0.5))
	MachineDetail.handwheel(d, drain + Vector3(0.07, 0.075, 0), Vector3.UP, 0.04)
	MachineDetail.commit(self, d)


## Horizontal distance from `p` to the tub's footprint (0 inside).
func distance_to(p: Vector3) -> float:
	var local := to_local(p)
	var dx := maxf(absf(local.x) - SIZE.x * 0.5, 0.0)
	var dz := maxf(absf(local.z) - SIZE.z * 0.5, 0.0)
	return Vector2(dx, dz).length()


func interact_point() -> Vector3:
	return global_position + Vector3(0, WATER_Y, 0)


func hint(_player: Node) -> String:
	return "Wassertrog – Eimer hier füllen · heiße Gussteile zischen hier ab"


func interact(_player: Node) -> void:
	# Bare hands in the water: a little splash, nothing else.
	_splash(interact_point(), 0.3)


func _on_body_entered(body: Node) -> void:
	if body is CastPiece:
		var piece := body as CastPiece
		if piece.temperature > 0.05:
			piece.quench_local()
			_splash(piece.global_position, 1.6)
		else:
			_splash(piece.global_position, 0.4)


func _splash(pos: Vector3, strength: float) -> void:
	_stir = 1.0
	if _water_mat:
		var local := to_local(pos)
		_water_mat.set_shader_parameter(&"stir_center", Vector2(global_position.x + local.x, global_position.z + local.z))
	Sfx.play(&"water_splash", pos, -6.0 + strength * 2.0)
	if strength > 1.0:
		FoundryFX.steam_puff(get_parent(), Vector3(pos.x, global_position.y + WATER_Y, pos.z), strength)
		Sfx.play(&"steam_hiss", pos, 0.0)


func _process(delta: float) -> void:
	if _stir > 0.0:
		_stir = maxf(0.0, _stir - delta * 0.8)
		if _water_mat:
			_water_mat.set_shader_parameter(&"stir", _stir)
