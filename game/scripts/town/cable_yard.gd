class_name CableYard
extends Node3D
## The cable yard of a track-works firm in front of two bricked-up arches of the viaduct (stage U21):
## a chain-link fence (Poly Haven scan, CC0) with a gate held by a chain and a padlock, and inside two
## drums of copper power cable, a third drum stripped bare, chocks and a warning sign. The chain is
## cut with the bolt cutter (TheftTarget, Kind.GATE); then each drum gives DRUM_PIECES lengths of
## cable (Kind.CABLE), and the drum is seen to get thinner. Next morning a new chain is on the gate
## and the drums are full again (MetalTheft).
## The node stands at the west end of the front fence; +X runs along the street, +Z to the viaduct.

const SCAN := "modular_chainlink_fence"
## The yard: length along the street, depth to the viaduct (m); the gate's module begins at GATE_X.
const LENGTH := 8.0
const DEPTH := 2.0
const GATE_X := 2.0
## The gate leaf turns about this point (x along the front) and opens this far (degrees, inwards).
const HINGE_X := GATE_X + 0.525
const LEAF_W := 0.95
const OPEN_DEG := -100.0
## The drums: where they stand (x, z of the axis), radius of the flanges, width, the core's radius, the
## cable's radius, and the lengths of cable in a full drum.
const DRUMS := [Vector2(1.0, 1.02), Vector2(5.55, 1.02)]
const DRUM_R := 0.6
const DRUM_W := 0.78
const CORE_R := 0.24
const CABLE_R := 0.016
const DRUM_PIECES := 3

var gate: TheftTarget
var drums: Array[TheftTarget] = []
var _leaf: Node3D
var _gate_body: StaticBody3D
var _chain: Node3D
var _cutter: Node3D
var _wound: Array[Node3D] = []
var _open := 0.0
var _t := 0.0


## Builds the yard into `world` at `at` and adds its targets to `theft`.
static func build(world: Node3D, at: Vector3, theft: MetalTheft) -> CableYard:
	var yard := CableYard.new()
	yard.name = "CableYard"
	yard.position = at
	world.add_child(yard)
	yard._make(theft)
	return yard


func _make(theft: MetalTheft) -> void:
	_fence_colliders()
	gate = TheftTarget.new()
	gate.name = "YardGate"
	gate.kind = TheftTarget.Kind.GATE
	gate.key = "yard_gate"
	# The chain is on the outside of the gate's free edge, at hand height.
	gate.point = Vector3(HINGE_X + LEAF_W - 0.02, 1.05, -0.08)
	add_child(gate)
	theft.add_target(gate)
	for i in DRUMS.size():
		var drum := TheftTarget.new()
		drum.name = "CableDrum%d" % (i + 1)
		drum.kind = TheftTarget.Kind.CABLE
		drum.key = "yard_drum_%d" % (i + 1)
		drum.full = DRUM_PIECES
		drum.left = DRUM_PIECES
		drum.behind = gate
		# Where the cable comes off the top of the drum, on the side towards the gate.
		var c: Vector2 = DRUMS[i]
		drum.point = Vector3(c.x, 1.0, c.y - 0.25)
		add_child(drum)
		theft.add_target(drum)
		drums.append(drum)
	if StationKit.visual():
		_build_look()
	gate.changed.connect(_show)
	for drum in drums:
		drum.changed.connect(_show)
	_show()


# --- Solid ------------------------------------------------------------------------------------------

func _fence_colliders() -> void:
	var h := 2.5
	# Front left of the gate, front right of it, the two ends; the back is the viaduct's wall.
	StationKit.box_collider(self, Vector3(GATE_X + 0.5, h, 0.12), Transform3D(Basis(), Vector3((GATE_X + 0.5) * 0.5, h * 0.5, 0)))
	var right := HINGE_X + LEAF_W
	StationKit.box_collider(self, Vector3(LENGTH - right, h, 0.12), Transform3D(Basis(), Vector3((LENGTH + right) * 0.5, h * 0.5, 0)))
	for x: float in [0.0, LENGTH]:
		StationKit.box_collider(self, Vector3(0.12, h, DEPTH), Transform3D(Basis(), Vector3(x, h * 0.5, DEPTH * 0.5)))
	# The gate's leaf: gone while the gate stands open.
	_gate_body = StationKit.box_collider(self, Vector3(LEAF_W, h, 0.1), Transform3D(Basis(), Vector3(HINGE_X + LEAF_W * 0.5, h * 0.5, 0)))
	# The drums stand in the way.
	for c: Vector2 in DRUMS:
		StationKit.box_collider(self, Vector3(DRUM_W + 0.08, DRUM_R * 2.0, DRUM_R * 1.7), Transform3D(Basis(), Vector3(c.x, DRUM_R, c.y)))


# --- Look -------------------------------------------------------------------------------------------

func _build_look() -> void:
	var scan := PhotoProp._scene(SCAN).instantiate()
	# Posts on every joint of the front and at the back corners.
	for x: float in [0.0, 2.0, 4.0, 6.0, 8.0]:
		_part(scan, "modular_chainlink_fence_post", Transform3D(Basis(), Vector3(x, 0, 0)))
	for x: float in [0.0, LENGTH]:
		_part(scan, "modular_chainlink_fence_post", Transform3D(Basis(), Vector3(x, 0, DEPTH)))
	# Two-metre fields along the front (the gate's module in the second), and down each end.
	for x: float in [2.0, 6.0, 8.0]:
		_part(scan, "modular_chainlink_fence_double", Transform3D(Basis(), Vector3(x, 0, 0)))
	_part(scan, "modular_chainlink_fence_door_frame", Transform3D(Basis(), Vector3(GATE_X, 0, 0)))
	for x: float in [0.0, LENGTH]:
		_part(scan, "modular_chainlink_fence_double", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, 0, 0)))
	# The leaf on its hinge, the latch on it.
	_leaf = Node3D.new()
	_leaf.position = Vector3(HINGE_X, 0, 0)
	add_child(_leaf)
	_part(scan, "modular_chainlink_fence_door_gate", Transform3D(Basis(), Vector3(GATE_X + 0.549275 - HINGE_X, 1.075, 0)), _leaf)
	_part(scan, "modular_chainlink_fence_door_latch", Transform3D(Basis(), Vector3(GATE_X + 1.280511 - HINGE_X, 1.14, 0)), _leaf)
	scan.free()
	_chain = Node3D.new()
	_chain.position = Vector3(HINGE_X + LEAF_W - 0.02, 1.02, 0)
	add_child(_chain)
	_chain_and_lock(_chain)
	# The bolt cutter at the chain while somebody cuts it.
	_cutter = Node3D.new()
	_cutter.visible = false
	add_child(_cutter)
	var cut := PhotoProp.stand(_cutter, "bolt_cutters_01", Vector3.ZERO, 0.0)
	if cut:
		cut.rotation_degrees = Vector3(0, 0, 90)
	for i in DRUMS.size():
		_drum(DRUMS[i], true, i)
	# A third drum, stripped to the core, on its side by the east end; chocks; the sign on the fence.
	_drum(Vector2(7.2, 1.0), false, 2)
	_sign()


## A copy of the scan's part `part_name` under `parent` (this yard by default), at `xform`.
func _part(scan: Node, part_name: String, xform: Transform3D, parent: Node3D = null) -> void:
	var source := scan.find_child(part_name, true, false) as MeshInstance3D
	if source == null:
		push_warning("CableYard: no part %s in the scan" % part_name)
		return
	var mi := MeshInstance3D.new()
	mi.mesh = source.mesh
	for s in source.get_surface_override_material_count():
		mi.set_surface_override_material(s, _cut_out(source.get_surface_override_material(s)))
	if source.get_surface_override_material_count() == 0:
		for s in source.mesh.get_surface_count():
			var own := _cut_out(source.mesh.surface_get_material(s))
			if own != source.mesh.surface_get_material(s):
				mi.set_surface_override_material(s, own)
	mi.transform = xform
	(parent if parent else self).add_child(mi)


## The wire mesh comes with see-through gaps (alpha in the PNG); drawn blended it neither casts a
## shadow nor sorts right. Cut out instead, with soft edges where the card supports it.
static var _cut: Dictionary = {}

static func _cut_out(mat: Material) -> Material:
	var base := mat as BaseMaterial3D
	if base == null or base.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
		return mat
	if not _cut.has(base):
		var cut := base.duplicate() as BaseMaterial3D
		cut.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		cut.alpha_scissor_threshold = 0.5
		cut.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
		cut.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cut[base] = cut
	return _cut[base]


## Three links of galvanised chain round the leaf's edge and the post, and a brass padlock hanging
## from the last of them.
func _chain_and_lock(parent: Node3D) -> void:
	var steel := StationKit.metal("yard_chain", {scan = StationKit.METAL_SHEET, steel_color = Color("#b9bcbc"), rust = 0.12, metallic_steel = 0.85, roughness_steel = 0.42})
	var brass := StationKit.metal("yard_lock", {steel_color = Color("#b8913f"), rust = 0.04, metallic_steel = 0.9, roughness_steel = 0.35})
	var links := []
	var path := [Vector3(-0.03, 0.06, -0.05), Vector3(0.05, 0.06, -0.05), Vector3(0.1, 0.03, 0.0), Vector3(0.05, 0.0, 0.05), Vector3(-0.03, 0.0, 0.05),
		Vector3(-0.08, -0.03, 0.0), Vector3(-0.04, -0.09, -0.04), Vector3(-0.03, -0.15, -0.07)]
	for i in path.size():
		var at: Vector3 = path[i]
		var next: Vector3 = path[mini(i + 1, path.size() - 1)]
		var dir := (next - at).normalized() if i < path.size() - 1 else Vector3.DOWN
		var u := dir
		var v := (Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).cross(dir).normalized()
		if i % 2 == 1:
			v = v.rotated(dir, PI * 0.5)
		var ring := PackedVector3Array()
		for k in 17:
			var a := TAU * k / 16.0
			ring.append(at + u * cos(a) * 0.024 + v * sin(a) * 0.013)
		links.append(EnvMesh.piece(StationKit.tube(ring, 0.0042, 6, false), Transform3D()))
	StationKit.add_merged(parent, links, steel)
	# The padlock: body, shackle through the last link.
	var lock := Transform3D(Basis(Vector3.UP, 0.4), (path[path.size() - 1] as Vector3) + Vector3(0, -0.06, 0))
	StationKit.add(parent, EnvMesh.box(Vector3(0.05, 0.045, 0.022), 0.006), brass, lock)
	StationKit.add(parent, StationKit.tube(StationKit.arc_points(Vector3(0, 0.022, 0), Vector3.RIGHT, Vector3.UP, 0.016, 0.0, PI, 10), 0.0035, 6), steel, lock)


## A cable drum standing on its flanges, axis along x. With `cable` it carries copper cable (its
## outer turns rebuilt by `_show` as the drum is emptied); `index` turns each drum a little differently.
func _drum(c: Vector2, cable: bool, index: int) -> void:
	var drum := Node3D.new()
	drum.position = Vector3(c.x, DRUM_R, c.y)
	drum.rotation.x = 0.4 + index * 1.3
	add_child(drum)
	var ply := StationKit.wood("yard_drum", {base_color = Color("#9c7a52"), grain_color = Color("#5d4128"), weathering = 0.5, roughness_base = 0.75})
	var steel := StationKit.metal("yard_drum_bolt", {steel_color = Color("#6d6a66"), rust = 0.45})
	var boards := []
	var board_w := 0.15
	for side: float in [-1.0, 1.0]:
		var face := side * (DRUM_W * 0.5)
		# Two layers of boards, crosswise, sawn round together.
		for layer in 2:
			var count := int(ceil(DRUM_R * 2.0 / board_w))
			for b in count:
				var y0 := -DRUM_R + b * board_w + 0.003
				var y1 := minf(DRUM_R, y0 + board_w - 0.006)
				var outline := _board(y0, y1)
				if outline.size() < 3:
					continue
				var depth := 0.022
				var x := face + side * (0.0 if layer == 0 else depth)
				# The board in the y-z plane: built in x-y, turned so its depth runs along x.
				var turn := Basis(Vector3.UP, -PI * 0.5 * side)
				if layer == 1:
					turn = turn * Basis(Vector3.BACK, PI * 0.5)
				boards.append(EnvMesh.piece(ChurchKit.prism(outline, depth, true), Transform3D(turn, Vector3(x, 0, 0)), float(b + layer * 11 + index * 31), Vector3.RIGHT))
	StationKit.add_merged(drum, boards, ply)
	# The core between the flanges (slats seen where no cable is left), tie rods through both flanges.
	var core := []
	for k in 12:
		var a := TAU * k / 12.0
		core.append(EnvMesh.piece(EnvMesh.box(Vector3(DRUM_W, 0.02, 2.0 * PI * CORE_R / 12.0 - 0.006), 0.003), Transform3D(Basis(Vector3.RIGHT, a), Vector3(0, cos(a), sin(a)) * (CORE_R - 0.01)), float(k), Vector3.RIGHT))
	StationKit.add_merged(drum, core, ply)
	var rods := []
	for k in 6:
		var a := TAU * k / 6.0 + 0.3
		var at := Vector3(0, cos(a), sin(a)) * (CORE_R + 0.06)
		rods.append(MachineArt.turned(MachineArt.drum(0.008, DRUM_W + 0.1, 0.001), Vector3.RIGHT, at - Vector3((DRUM_W + 0.1) * 0.5, 0, 0), 8))
		for side: float in [-1.0, 1.0]:
			rods.append(MachineArt.turned(MachineArt.drum(0.018, 0.012, 0.003), Vector3.RIGHT, at + Vector3(side * (DRUM_W * 0.5 + 0.045) - 0.006, 0, 0), 6))
	# The steel plates round the arbour hole.
	for side: float in [-1.0, 1.0]:
		rods.append(MachineArt.turned(MachineArt.drum(0.1, 0.006, 0.002), Vector3.RIGHT, Vector3(side * (DRUM_W * 0.5 + 0.044) - 0.003, 0, 0), 16))
	StationKit.add_merged(drum, rods, steel)
	# Chocks against rolling.
	for side: float in [-1.0, 1.0]:
		var chock := Transform3D(Basis(), Vector3(c.x, 0.06, c.y + side * (DRUM_R * 0.78)))
		StationKit.add(self, ChurchKit.prism(PackedVector2Array([Vector2(-0.07, -0.06), Vector2(0.07, -0.06), Vector2(-0.07, 0.06)]), 0.3), ply,
			chock * Transform3D(Basis(Vector3.UP, PI * 0.5 * (1.0 if side > 0 else -1.0)), Vector3(-0.15 * side, 0, 0)))
	if cable:
		var wound := Node3D.new()
		drum.add_child(wound)
		_wound.append(wound)


## One board of a flange: the strip from y0 to y1 cut to the flange's circle (x across it).
func _board(y0: float, y1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var steps := 6
	for k in steps + 1:
		var y := lerpf(y0, y1, float(k) / steps)
		out.append(Vector2(sqrt(maxf(0.0, DRUM_R * DRUM_R - y * y)), y))
	for k in steps + 1:
		var y := lerpf(y1, y0, float(k) / steps)
		out.append(Vector2(-sqrt(maxf(0.0, DRUM_R * DRUM_R - y * y)), y))
	return out


## The copper cable on a drum: a black filled roll up to the outermost layer, that layer as real turns
## side by side, and the loose end over the top down to the ground, its cut end showing the copper.
func _cable(holder: Node3D, share: float) -> void:
	for child in holder.get_children():
		child.queue_free()
	if share <= 0.0:
		return
	var pvc := StandardMaterial3D.new()
	pvc.albedo_color = Color("#1a1b1d")
	pvc.roughness = 0.42
	pvc.normal_enabled = true
	pvc.normal_texture = load("res://assets/textures/pbr/metal_n.jpg")
	pvc.normal_scale = 0.15
	pvc.uv1_triplanar = true
	pvc.uv1_scale = Vector3.ONE * 6.0
	var copper := StationKit.metal("yard_copper", {steel_color = Color("#c27a48"), rust = 0.0, metallic_steel = 1.0, roughness_steel = 0.3})
	var outer := CORE_R + (DRUM_R - 0.07 - CORE_R) * share
	var inside := DRUM_W - 0.02
	var roll: Array = MachineArt.turned(MachineArt.drum(outer - CABLE_R, inside, 0.004), Vector3.RIGHT, Vector3(-inside * 0.5, 0, 0), 32)
	StationKit.add(holder, roll[0], pvc, roll[1])
	var turns := int(inside / (CABLE_R * 2.0)) - 1
	var helix := PackedVector3Array()
	var per := 30
	for i in turns * per + 1:
		var k := float(i) / per
		var a := k * TAU
		helix.append(Vector3(-inside * 0.5 + CABLE_R + k * CABLE_R * 2.0, cos(a) * outer, sin(a) * outer))
	StationKit.add(holder, StationKit.tube(helix, CABLE_R, 8, true), pvc)
	# The end, off the top towards the front and down to the pavement. Worked out in the yard's frame
	# (the drum stands turned) and brought into the drum's.
	var drum := holder.get_parent() as Node3D
	var x := drum.position.x + inside * 0.5 - CABLE_R * 3.0
	var z := drum.position.z
	var to_drum := drum.transform.affine_inverse()
	var way := PackedVector3Array()
	for p: Vector3 in [Vector3(x, DRUM_R + outer, z), Vector3(x, DRUM_R + outer + 0.02, z - 0.16), Vector3(x + 0.01, DRUM_R + outer * 0.6, z - outer - 0.05),
			Vector3(x + 0.04, 0.3, z - DRUM_R - 0.06), Vector3(x + 0.12, CABLE_R, z - DRUM_R - 0.14), Vector3(x + 0.45, CABLE_R, z - DRUM_R - 0.18)]:
		way.append(to_drum * p)
	var end := MachineArt.smooth(way, 0.03)
	StationKit.add(holder, StationKit.tube(end, CABLE_R, 8, true), pvc)
	var tip := end[end.size() - 1]
	var along := (end[end.size() - 1] - end[end.size() - 2]).normalized()
	var cap := PackedVector3Array([tip, tip + along * 0.012])
	StationKit.add(holder, StationKit.tube(cap, CABLE_R * 0.8, 8, true), copper)


func _sign() -> void:
	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color("#e9e6dc")
	plate.roughness = 0.5
	var at := Transform3D(Basis(), Vector3(5.0, 1.55, -0.05))
	StationKit.add(self, EnvMesh.box(Vector3(0.9, 0.42, 0.012), 0.004), plate, at)
	StationKit.label(self, "GLEISBAU", at * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.09, -0.008)), 110, Color("#1f3d7a"), 800, 0.0011)
	StationKit.label(self, "BETRETEN VERBOTEN", at * Transform3D(Basis(Vector3.UP, PI), Vector3(0, -0.03, -0.008)), 70, Color("#b3261e"), 800, 0.0011)
	StationKit.label(self, "Eltern haften für ihre Kinder", at * Transform3D(Basis(Vector3.UP, PI), Vector3(0, -0.12, -0.008)), 44, Color("#333333"), 600, 0.0011)


# --- State ------------------------------------------------------------------------------------------

func _show() -> void:
	var opened := gate.left <= 0
	if _gate_body:
		_gate_body.process_mode = Node.PROCESS_MODE_DISABLED if opened else Node.PROCESS_MODE_INHERIT
		(_gate_body.get_child(0) as CollisionShape3D).disabled = opened
	if _chain:
		_chain.visible = not opened
	if _cutter:
		_cutter.visible = gate.busy()
		_cutter.position = Vector3(HINGE_X + LEAF_W - 0.02, 1.0, -0.22)
	for i in drums.size():
		if i < _wound.size():
			var share := float(drums[i].left) / float(drums[i].full)
			if not _wound[i].has_meta(&"share") or float(_wound[i].get_meta(&"share")) != share:
				_wound[i].set_meta(&"share", share)
				_cable(_wound[i], share)


func _process(delta: float) -> void:
	_t += delta
	if _leaf:
		var want := OPEN_DEG if gate and gate.left <= 0 else 0.0
		_open = move_toward(_open, want, delta * 140.0)
		_leaf.rotation.y = deg_to_rad(_open)
	if _cutter and gate and _cutter.visible != gate.busy():
		_cutter.visible = gate.busy()
	if _cutter and _cutter.visible:
		# The handles squeeze with every cut.
		_cutter.rotation.z = sin(_t * 5.0) * 0.06
