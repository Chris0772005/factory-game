class_name FurnaceArt
extends Node3D
## Look of the backyard bucket furnace, the hero prop of the yard (Art Bible
## 10.4): a scorched, re-used oil drum with rolled hoops and a welded seam; a
## cracked refractory lining that glows from the hearth up; a charcoal bed;
## two courses of bricks; a stovepipe flue with rain cap and smoke; the lid
## open on its hinge; and a pleated-leather foot bellows feeding the tuyere. Purely visual: Furnace keeps its collision ring and gameplay.
## `update()` drives glow, smoke and the bellows from the furnace state.
## The shapes are a model made in Blender (tools/blender/drum_furnace.py, MODEL): drum with sheet
## thickness, hoops, chimes and a welded seam; troweled lining; two courses of bricks; crimped stovepipe
## with a gored elbow and a rain cap; the lid open on its hinge; tuyere; the bellows' boards. The game
## puts its scans on them; coals, smoke, the leather and the small parts (MachineDetail) are made here.

## Drum radius of the model (tools/blender/drum_furnace.py); the collar bolts follow its curve.
const DRUM_R := 0.5
const HEARTH := 0.12
const STACK_TOP := 2.3
## Flue stack position (local x, z): it leaves the drum at the back (-z).
const STACK_XZ := Vector2(0.0, -0.84)
## Bellows (local to the bellows node): hinge line (x, y), resting open angle,
## top board size and leather width.
const HINGE := Vector2(-0.27, 0.085)
const OPEN_ANGLE := 0.36
const BOARD := Vector3(0.58, 0.03, 0.34)
const MODEL := "res://assets/models/machinery/drum_furnace.glb"
## Pleats of the leather (crests), and the rings it is built from (two per pleat, plus the boards).
const PLEATS := 6

var _lining: ShaderMaterial
var _coals: ShaderMaterial
var _leather: ShaderMaterial
var _top_board: Node3D
var _lid: Node3D
var _model := {}
var _smoke: GPUParticles3D
var _glow := 0.0
var _press_t := 10.0
var _last_squash := 0.0


## Builds the furnace look under this node and the bellows under `bellows`.
func build(bellows: Node3D) -> void:
	if not StationKit.visual():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	_model = StationModel.parts(MODEL)
	_drum()
	_lining_and_coals(rng)
	_skirt()
	_flue()
	_lid_art()
	_bellows_art(bellows)
	_details(bellows)


## Called every frame by the furnace with its heat (0..1) and bellows squash
## (1 right after a pump, decaying to 0).
func update(delta: float, heat: float, squash: float) -> void:
	if _lining == null:
		return
	_glow = lerpf(_glow, heat, 1.0 - exp(-delta * 3.0))
	_lining.set_shader_parameter(&"heat", _glow)
	_coals.set_shader_parameter(&"heat", clampf(0.15 + _glow * 1.1, 0.0, 1.0) if _glow > 0.02 else 0.0)
	_smoke.emitting = _glow > 0.08
	_smoke.amount_ratio = clampf(0.25 + _glow, 0.0, 1.0)
	if squash > _last_squash + 0.05:
		_press_t = 0.0
	_last_squash = squash
	_press_t += delta
	var angle := OPEN_ANGLE * _press_curve(_press_t)
	_top_board.rotation.z = angle
	_leather.set_shader_parameter(&"open_angle", angle)


## Bellows board: slammed shut in 70 ms, then springs back with a little
## overshoot (ease-out-back, Art Bible 9.3). 1 = resting open.
static func _press_curve(t: float) -> float:
	if t < 0.07:
		var k := t / 0.07
		return 1.0 - 0.88 * k * k
	var u := clampf((t - 0.07) / 0.42, 0.0, 1.0) - 1.0
	var back := 1.0 + 2.70158 * u * u * u + 1.70158 * u * u
	return 0.12 + 0.88 * back


func _drum() -> void:
	var paint := StationKit.metal("drum", {paint_color = Color("#3e5862"), paint = 0.74, rust = 0.45, soot = 0.9,
		soot_bottom = 0.46, soot_top = 0.8, temper = 0.75, temper_bottom = 0.36, temper_top = 0.66, dents = 0.5,
		roughness_paint = 0.72})
	StationModel.add(self, _model, "drum_shell", paint)
	# Bails, their lugs, the tuyere with flange and blast gate, the lid's hinge knuckles.
	StationModel.add(self, _model, "drum_iron", _iron())


func _iron() -> ShaderMaterial:
	return StationKit.metal("iron", {steel_color = Color("#3a3838"), rust = 0.55, dents = 0.2, metallic_steel = 0.55,
		roughness_steel = 0.55})


func _lining_and_coals(rng: RandomNumberGenerator) -> void:
	_lining = StationKit.unique("station_clay", {body_color = Color("#b3a089"), glaze = 0.0, cracks = 0.9, soot = 1.0,
		soot_from = 0.775, soot_to = 0.7, roughness_base = 0.92, glow_from = HEARTH, glow_to = 0.66, glow_radius = 0.43,
		glow_scale = 1.0})
	StationModel.add(self, _model, "lining", _lining)
	# The furnace mouth is the yard's second-hottest spot after the melt itself.
	_coals = StationKit.unique("station_ember", {glow_scale = 1.6})
	var pieces := []
	for i in 46:
		var r := sqrt(rng.randf()) * 0.37
		var a := rng.randf() * TAU
		var size := rng.randf_range(0.03, 0.055)
		var y := HEARTH + size * 0.45 + rng.randf() * 0.04 + (0.02 if r > 0.24 else 0.0)
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		pieces.append(EnvMesh.piece(StationKit.chunk(size, i % 7, 0.7, 0.35), Transform3D(b, Vector3(sin(a) * r, y, cos(a) * r)), rng.randf()))
	StationKit.add_merged(self, pieces, _coals, false)


## Two dry-laid courses of bricks round the foot of the drum, and a spare stack by the flue.
func _skirt() -> void:
	var brick := StationKit.clay("brick", {body_color = Color("#86594d"), glaze = 0.0, cracks = 0.25, soot = 0.55,
		soot_from = 0.02, soot_to = 0.16, roughness_base = 0.9, noise_scale = 2.0})
	StationModel.add(self, _model, "bricks", brick)


## Stovepipe flue at the back: collar, gored elbow, crimped stack with clamp bands,
## damper and rain cap, with smoke puffs from the top.
func _flue() -> void:
	var pipe := StationKit.metal("flue", {paint_color = Color("#2c2a2c"), paint = 0.55, steel_color = Color("#4a4846"),
		rust = 0.6, soot = 0.5, soot_bottom = 1.2, soot_top = 2.3, temper = 0.8, temper_bottom = 0.55, temper_top = 1.1,
		dents = 0.25, roughness_paint = 0.75})
	StationModel.add(self, _model, "flue", pipe)
	_smoke = _make_smoke()
	_smoke.position = Vector3(STACK_XZ.x, STACK_TOP + 0.08, STACK_XZ.y)
	add_child(_smoke)


func _make_smoke() -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.05
	m.direction = Vector3(0.15, 1.0, 0.05)
	m.spread = 12.0
	m.initial_velocity_min = 0.45
	m.initial_velocity_max = 0.7
	m.gravity = Vector3(0.12, 0.08, 0.04)
	m.damping_min = 0.05
	m.damping_max = 0.1
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.angular_velocity_min = -25.0
	m.angular_velocity_max = 25.0
	m.scale_min = 0.7
	m.scale_max = 1.6
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.25))
	sc.add_point(Vector2(0.4, 0.8))
	sc.add_point(Vector2(1.0, 1.6))
	var sct := CurveTexture.new()
	sct.curve = sc
	m.scale_curve = sct
	var ramp := Gradient.new()
	# Two-tone puffs (light core, violet-grey tail) so smoke reads against the house wall.
	ramp.set_color(0, Color("#e9e1d6", 0.0))
	ramp.set_color(1, Color("#9c8f9a", 0.0))
	ramp.add_point(0.12, Color("#e9e1d6", 0.8))
	ramp.add_point(0.55, Color("#9c8f9a", 0.45))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	m.color_ramp = rt
	m.lifetime_randomness = 0.3
	var p := GPUParticles3D.new()
	p.amount = 21
	p.lifetime = 4.0
	p.preprocess = 4.0
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	p.draw_pass_1 = quad
	p.material_override = FoundryFX.soft_material()
	p.layers = FoundryFX.FX_LAYER
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-2, -0.5, -2), Vector3(4, 5, 4))
	p.emitting = false
	return p


## The lid stands open on its hinge at the -x side of the rim, its cracked clay
## underside towards the mouth. `_lid` sits on the hinge pin (rotation.z 0 = open); nothing turns it yet.
func _lid_art() -> void:
	var lid_paint := StationKit.metal("lid", {paint_color = Color("#3e5862"), paint = 0.6, rust = 0.35, soot = 0.75,
		soot_bottom = -0.02, soot_top = 0.06, dents = 0.5})
	var lid_clay := StationKit.clay("lid_lining", {body_color = Color("#b4a088"), glaze = 0.0, cracks = 1.0, soot = 0.7,
		soot_from = 0.0, soot_to = -0.05, roughness_base = 0.93, noise_scale = 1.5})
	_lid = Node3D.new()
	_lid.position = StationModel.pivot(_model, "lid_steel")
	add_child(_lid)
	StationModel.add(_lid, _model, "lid_steel", lid_paint, true)
	StationModel.add(_lid, _model, "lid_clay", lid_clay, true)


## Foot bellows: base board on battens, hinged top board with a rubber foot
## pad, pleated leather between them, nozzle towards the furnace.
func _bellows_art(bellows: Node3D) -> void:
	var wood := StationKit.wood("bellows", {base_color = Color("#8c5d40"), grain_color = Color("#5c3a28"), weathering = 0.2})
	StationModel.add(bellows, _model, "bellows_base", wood)
	# Nozzle into the tuyere, hinge pin and leaves.
	StationModel.add(bellows, _model, "bellows_iron", _iron())
	_leather = StationKit.unique("station_leather", {hinge = HINGE, open_angle = OPEN_ANGLE, pleats = float(PLEATS)})
	var bag := StationKit.add(bellows, _leather_mesh(), _leather)
	# Built flat; the shader opens it, so give culling the opened extent.
	bag.custom_aabb = AABB(Vector3(-0.35, 0.0, -0.25), Vector3(0.75, 0.4, 0.5))
	_top_board = Node3D.new()
	_top_board.position = Vector3(HINGE.x, HINGE.y, 0)
	_top_board.rotation.z = OPEN_ANGLE
	bellows.add_child(_top_board)
	StationModel.add(_top_board, _model, "bellows_top", wood, true)
	var rubber := StationKit.surface("rubber_pad", {base_color = Color("#2d2a2b"), roughness_base = 0.88, macro = 0.06, grain = 0.1})
	StationModel.add(_top_board, _model, "bellows_pad", rubber, true)
	StationKit.label(_top_board, "MM", Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.2, BOARD.y + 0.001, 0)),
		64, Color(0.22, 0.13, 0.08, 0.75), 700, 0.0012)


## The small parts that show the furnace was put together by hand (MachineDetail, TECH_SPEC Modul Y,
## Stufe U12): bolts through the flue's collar and clamp bands, a weld where the tuyere enters the
## drum, rivets in the bail brackets, the maker's plate on the front, and brass tacks that hold the
## leather to the bellows boards.
func _details(bellows: Node3D) -> void:
	var d := MachineDetail.Parts.new()
	var x := STACK_XZ.x
	var z := STACK_XZ.y
	# The collar sits on the back of the drum, bent to its curve; the bolts follow the bend.
	for i in 6:
		var a := TAU * i / 6.0
		var bx := cos(a) * 0.0785
		var bend := DRUM_R - sqrt(DRUM_R * DRUM_R - bx * bx)
		MachineDetail.bolt(d, Vector3(x + bx, 0.6 + sin(a) * 0.0785, -0.511 + bend), Vector3.FORWARD, 0.014, true)
	# Each joint band of the stack is a clamp: two ears at the front, a bolt through them.
	for y: float in [1.15, 1.75, STACK_TOP - 0.02]:
		d.dark.append(EnvMesh.piece(EnvMesh.box(Vector3(0.036, 0.026, 0.03), 0.004), Transform3D(Basis(), Vector3(x, y, z + 0.086)), 0.4))
		MachineDetail.bolt(d, Vector3(x + 0.018, y, z + 0.088), Vector3.RIGHT, 0.014, true)
		MachineDetail.bolt(d, Vector3(x - 0.018, y, z + 0.088), Vector3.LEFT, 0.014, true)
	MachineDetail.weld_ring(d, Vector3(0.508, 0.195, 0), Vector3.RIGHT, 0.039, 0.009)
	for s: float in [-1.0, 1.0]:
		for bz: float in [-0.085, 0.085]:
			for by: float in [0.572, 0.598]:
				MachineDetail.rivet(d, Vector3(s * 0.514, by, bz), Vector3(s, 0, 0), 0.012, true)
	MachineDetail.commit(self, d)
	# The plate faces the side one works from (+z), a little toward the lid, between the two hoops.
	var a := deg_to_rad(-22.0)
	var dir := Vector3(sin(a), 0, cos(a))
	MachineDetail.type_plate(self, Transform3D(Basis(Vector3.UP.cross(dir), Vector3.UP, dir), dir * 0.5 + Vector3(0, 0.375, 0)),
		"MM IRONWORKS", ["DRUM FURNACE   B-1", "No. 0417"], Vector2(0.15, 0.085))
	# Bellows: the leather is tacked to the edges of both boards. The top board moves.
	var low := MachineDetail.Parts.new()
	for s: float in [-1.0, 1.0]:
		MachineDetail.tack_row(low, Vector3(-0.2, 0.072, s * 0.186), Vector3(0.3, 0.072, s * 0.186), 9, Vector3(0, 0, s))
	MachineDetail.commit(bellows, low)
	var high := MachineDetail.Parts.new()
	for s: float in [-1.0, 1.0]:
		MachineDetail.tack_row(high, Vector3(0.07, BOARD.y * 0.5, s * (BOARD.z * 0.5 + 0.001)), Vector3(BOARD.x - 0.04, BOARD.y * 0.5, s * (BOARD.z * 0.5 + 0.001)), 9, Vector3(0, 0, s))
	MachineDetail.tack_row(high, Vector3(BOARD.x + 0.006, BOARD.y * 0.5, -BOARD.z * 0.5 + 0.04), Vector3(BOARD.x + 0.006, BOARD.y * 0.5, BOARD.z * 0.5 - 0.04), 5, Vector3.RIGHT)
	MachineDetail.commit(_top_board, high)


## Leather wedge, built closed (flat, rings stacked at the hinge height); the
## leather shader fans ring k open by `open_angle` * k / (rings - 1).
func _leather_mesh() -> ArrayMesh:
	var rings := PLEATS * 2 + 1
	var x0 := HINGE.x + 0.012
	var x1 := HINGE.x + BOARD.x - 0.03
	var half := BOARD.z * 0.5 - 0.02
	var outline: Array = []  # [x, z, normal x, normal z]
	for i in 13:
		outline.append([lerpf(x0, x1, i / 12.0), -half, 0.0, -1.0])
	for i in 9:
		var a := -PI * 0.5 + PI * i / 8.0
		outline.append([x1 + cos(a) * 0.02, sin(a) * half, cos(a), sin(a) * 0.4])
	for i in 13:
		outline.append([lerpf(x1, x0, i / 12.0), half, 0.0, 1.0])
	var grid: Array = []
	var perim := float(outline.size() - 1)
	for k in rings:
		var f := float(k) / (rings - 1)
		var push := 0.0
		if k == 0 or k == rings - 1:
			push = -0.008
		elif k % 2 == 1:
			push = 0.03
		else:
			push = -0.006
		var row := []
		for j in outline.size():
			var o: Array = outline[j]
			var nrm := Vector3(o[2], 0.0, o[3]).normalized()
			# Pleats taper to nothing at the hinge; soft leather does not fold evenly (a slow wave along each fold).
			var taper := clampf((float(o[0]) - x0) / 0.14, 0.12, 1.0)
			var wave := 0.0
			if k > 0 and k < rings - 1:
				wave = sin(float(j) * 0.9 + k * 2.3) * 0.003 + sin(float(j) * 2.1 + k * 0.7) * 0.0015
			var pos := Vector3(o[0], HINGE.y, o[1]) + nrm * (push + wave) * taper
			row.append([pos, nrm, Vector2(j / perim, f)])
		grid.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in rings - 1:
		for j in outline.size() - 1:
			var a: Array = grid[k][j]
			var b: Array = grid[k][j + 1]
			var c: Array = grid[k + 1][j + 1]
			var d: Array = grid[k + 1][j]
			# Rings coincide in the closed pose, so wind by index, not geometry.
			for v in [a, b, c, a, c, d]:
				st.set_normal(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])
	return st.commit()
