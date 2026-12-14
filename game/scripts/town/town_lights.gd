class_name TownLights
extends Node
## The lamps of the quarter round the clock (stage U17). By day everything is as the sets built it.
## When the light goes (TownSky.dark) the street lanterns come on one after the other (a pool of
## warm light under each, the glass glowing), then the lamps over the doors and a share of the
## windows in the houses of the town; in the hall the daylight from the back window goes out. A
## place that keeps hours (TownClock.HOURS) is dark while it is shut: the lamps of its room are off,
## its keeper has gone home and the sign in its door says CLOSED in red instead of OPEN in green.
## Looks only: nothing here changes the rules, and headless there is nothing to light.
## Lanterns, door lamps and strip lights are found by the scans they are made of, wherever a set has
## put them; a house that keeps hours says so with `room` and `open_sign` (TownBlock.house), and the
## windows of the town's houses use `pane`.
## Comparison pictures: Schedule I (amber lanterns with halos at dusk and at night, pools on the
## pavement, a few lit windows), Police Simulator: Patrol Officers (warm-white posts, pools of 3 to
## 5 m, dark between them), Gas Station Simulator (lit OPEN and CLOSED signs).

const GROUP := &"town_lights"
const ROOMS := &"town_rooms"
const SIGNS := &"town_open_signs"
## The scans (Poly Haven) that are lamps: the street lantern, the lamp on a wall over a door, the
## strip light under a ceiling.
const POST_SCAN := "/street_lamp_01_1k.gltf"
const DOOR_LAMP_SCAN := "/industrial_wall_lamp_1k.gltf"
const STRIP_SCAN := "/mounted_fluorescent_lights_1k.gltf"

## A street lantern: its light, how far up the post the lantern sits (a share of the post's height)
## and the render layer the posts are on, so that no lantern throws its own post's shadow.
const LANTERN := Color("#ffb45e")
const LANTERN_ENERGY := 11.0
const LANTERN_REACH := 10.5
const LANTERN_ANGLE := 66.0
const LANTERN_AT := 0.842
const POST_LAYER := 1 << 11
## The lamp over a door.
const DOOR_LAMP := Color("#ffc98a")
const DOOR_LAMP_ENERGY := 1.3
const DOOR_LAMP_REACH := 4.6
## The windows of the town's houses that are lit at night come in this many shares, each with its
## own hours (see `panes_lit`), and glow in these colours.
const PANES := 3
const PANE_COLORS: Array[Color] = [Color("#ffd27a"), Color("#ffe3ad"), Color("#ffc169")]
const PANE_ENERGY := 1.7
## A drawn curtain by day (as TownBlock's).
const PANE_DAY := Color("#8d8a80")
## The sign in a shop's door.
const SIGN_OPEN := Color("#58f08c")
const SIGN_CLOSED := Color("#ff4b3a")
## The hall: what its reflection probe adds as bounce by day and at night, and the daylight that
## falls in through the back window.
const HALL_BOUNCE := Vector2(0.55, 0.1)
const HALL_WINDOW := 3.0
const HALL_GLASS := "res://shaders/env_window.gdshader"

static var _panes: Array[StandardMaterial3D] = []


class Lamp:
	var light: Light3D
	## The glass that glows while the lamp is on: [MeshInstance3D, surface] each, and what it glows with.
	var glass: Array = []
	var glow: Material
	## How dark it has to be for this lamp to come on (TownSky.dark).
	var at := 0.0
	var on := false


class Room:
	var hours := &""
	var lights: Array[Light3D] = []
	var tubes: Array[StandardMaterial3D] = []
	var keepers: Array[Node3D] = []
	var open := true


var _lamps: Array[Lamp] = []
var _rooms: Array[Room] = []
var _signs: Array[Node3D] = []
var _probe: ReflectionProbe
var _probe_dark := 0.0
var _window_light: Light3D
var _window_glass: ShaderMaterial
var _glass_energy := 0.9
var _shown := -1.0
var _panes_on: Array[bool] = []


# --- What the sets tell -----------------------------------------------------------------------

## The room of a house that keeps the hours `hours` (a key of TownClock.HOURS): `base` is the middle
## of its front at the ground in `set`, the front looks along -z, `size` is its width, height and
## depth. Every lamp and every keeper (TownNpc) inside belongs to it.
static func room(set: Node3D, base: Vector3, size: Vector3, hours: StringName) -> void:
	if not EnvMesh.visual():
		return
	var mark := Node3D.new()
	mark.name = "Room_%s_%d" % [hours, set.get_child_count()]
	mark.position = base
	mark.set_meta(&"hours", hours)
	mark.set_meta(&"size", size)
	mark.add_to_group(ROOMS)
	set.add_child(mark)


## The lit sign in the door of a shop that keeps `hours`: OPEN in green, CLOSED in red. `at` is the
## middle of the sign in `set`; it reads from -z (the street).
static func open_sign(set: Node3D, at: Vector3, hours: StringName) -> void:
	if not EnvMesh.visual():
		return
	var sign := Node3D.new()
	sign.name = "OpenSign_%s_%d" % [hours, set.get_child_count()]
	sign.position = at
	sign.set_meta(&"hours", hours)
	sign.add_to_group(SIGNS)
	set.add_child(sign)
	var housing := StandardMaterial3D.new()
	housing.albedo_color = Color("#141516")
	housing.roughness = 0.6
	EnvMesh.add(sign, EnvMesh.box(Vector3(0.78, 0.25, 0.05), 0.012), housing, Transform3D(), false)
	var label := Label3D.new()
	label.name = "Text"
	label.font = UITheme.font(800)
	label.font_size = 72
	label.pixel_size = 0.0027
	label.outline_size = 0
	# The letters are lit: they read at night as by day.
	label.shaded = false
	label.double_sided = false
	label.text = "OPEN"
	label.modulate = SIGN_OPEN
	label.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, -0.012, -0.027))
	sign.add_child(label)
	var glow := OmniLight3D.new()
	glow.name = "Glow"
	glow.light_color = SIGN_OPEN
	glow.light_energy = 0.55
	glow.omni_range = 2.4
	glow.omni_attenuation = 1.4
	glow.shadow_enabled = false
	glow.position = Vector3(0, -0.1, -0.35)
	glow.visible = false
	sign.add_child(glow)


## The material of the windows of share `slot` (0 .. PANES - 1) that are lit at night: by day a drawn
## curtain. One material for all houses, so they come on together.
static func pane(slot: int) -> StandardMaterial3D:
	while _panes.size() < PANES:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = PANE_DAY
		mat.roughness = 0.9
		mat.emission = PANE_COLORS[_panes.size()]
		mat.emission_energy_multiplier = PANE_ENERGY
		mat.emission_enabled = false
		_panes.append(mat)
	return _panes[clampi(slot, 0, PANES - 1)]


## Whether the windows of share `slot` are lit at `hour`: all three in the evening and again before
## the day begins, the second share until half past midnight, the third until eleven, the first
## all night.
static func panes_lit(slot: int, hour: float) -> bool:
	if TownSky.dark(hour) < TownSky.LIT + 0.08 * slot:
		return false
	match slot:
		1:
			return not TownClock.between(hour, 0.5, 5.5)
		2:
			return not TownClock.between(hour, 23.0, 6.0)
	return true


# --- The node ---------------------------------------------------------------------------------

func _init() -> void:
	name = "TownLights"


func _ready() -> void:
	add_to_group(GROUP)
	_panes_on.resize(PANES)
	_panes_on.fill(false)
	if not StationKit.visual():
		set_process(false)
		return
	# (A frame later: by then everything of the level stands.)
	set_process(false)
	_collect.call_deferred()


func _exit_tree() -> void:
	# The window materials are everybody's: the next level begins by day.
	for mat in _panes:
		mat.emission_enabled = false


func _collect() -> void:
	var level := get_parent() as Node3D
	if level == null:
		return
	# One walk through the level: what is a lamp, what is a room, who keeps a shop.
	var posts: Array[Node3D] = []
	var fittings: Array[Node3D] = []
	var strips: Array[Node3D] = []
	var lights: Array[Light3D] = []
	var keepers: Array[Node3D] = []
	var marks: Array[Node3D] = []
	var stack: Array[Node] = [level]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == self:
			continue
		stack.append_array(node.get_children())
		var body := node as Node3D
		if body == null:
			continue
		if body.scene_file_path.ends_with(POST_SCAN):
			posts.append(body)
		elif body.scene_file_path.ends_with(DOOR_LAMP_SCAN):
			fittings.append(body)
		elif body.scene_file_path.ends_with(STRIP_SCAN):
			strips.append(body)
		elif body is OmniLight3D or body is SpotLight3D:
			lights.append(body as Light3D)
		elif body is TownNpc:
			keepers.append(body)
		elif body.is_in_group(ROOMS):
			marks.append(body)
		elif body.is_in_group(SIGNS):
			_signs.append(body)
	var shadows := not EnvQuality.is_low() and not EnvQuality.disabled("shadows")
	var lantern_glass := _lantern_glass()
	var order := 0
	for lamp_post in posts:
		var box := _bounds(lamp_post)
		if box.size.y < 0.5:
			continue
		var lamp := Lamp.new()
		var spot := SpotLight3D.new()
		spot.light_color = LANTERN
		spot.light_energy = LANTERN_ENERGY
		spot.spot_range = LANTERN_REACH
		spot.spot_angle = LANTERN_ANGLE
		spot.spot_attenuation = 1.0
		spot.spot_angle_attenuation = 0.75
		spot.shadow_enabled = shadows
		spot.shadow_blur = 1.5
		# (Its own post and lantern throw no shadow in its light.)
		spot.shadow_caster_mask = 0xFFFFF & ~POST_LAYER
		spot.distance_fade_enabled = true
		spot.distance_fade_begin = 55.0
		spot.distance_fade_length = 15.0
		spot.distance_fade_shadow = 26.0
		spot.visible = false
		add_child(spot)
		var head := Vector3(box.get_center().x, box.position.y + box.size.y * LANTERN_AT, box.get_center().z)
		spot.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), head)
		lamp.light = spot
		lamp.glow = lantern_glass
		for part in _meshes(lamp_post):
			part.layers = POST_LAYER
			for s in part.mesh.get_surface_count():
				var mat := part.mesh.surface_get_material(s)
				var label := mat.resource_name.to_lower() if mat else ""
				if label.contains("glass") or label.contains("bulb"):
					lamp.glass.append([part, s])
		# (One after the other, in no order that the eye can follow.)
		lamp.at = TownSky.LIT + fposmod(order * 0.37, 1.0) * 0.14
		order += 1
		_lamps.append(lamp)
	for fitting in fittings:
		var at := _bounds(fitting).get_center()
		# (Where a set has hung a light of its own beside the lamp, that one is its light. The glow
		# of the OPEN sign in the door below is not one.)
		var lit := false
		for light in lights:
			if light.get_parent().is_in_group(SIGNS):
				continue
			if light.global_position.distance_to(at) < 1.2:
				lit = true
		if lit:
			continue
		var lamp := Lamp.new()
		var omni := OmniLight3D.new()
		omni.light_color = DOOR_LAMP
		omni.light_energy = DOOR_LAMP_ENERGY
		omni.omni_range = DOOR_LAMP_REACH
		omni.omni_attenuation = 1.3
		omni.shadow_enabled = false
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 45.0
		omni.distance_fade_length = 12.0
		omni.visible = false
		add_child(omni)
		# (A hand's breadth off the wall, on the side the lamp looks to: PhotoProp.mount turns its +z there.)
		omni.global_position = at + fitting.global_basis.z.normalized() * 0.32 - Vector3(0, 0.12, 0)
		lamp.light = omni
		lamp.at = TownSky.LIT + 0.1 + fposmod(order * 0.37, 1.0) * 0.12
		order += 1
		_lamps.append(lamp)
	# The rooms that keep hours, with the lamps, the lit tubes and the keepers that stand in each.
	for mark in marks:
		var entry := Room.new()
		entry.hours = mark.get_meta(&"hours", &"")
		for light in lights:
			if _inside(mark, light.global_position):
				entry.lights.append(light)
		for keeper in keepers:
			if _inside(mark, keeper.global_position):
				entry.keepers.append(keeper)
		for strip in strips:
			if not _inside(mark, strip.global_position):
				continue
			for part in _meshes(strip):
				for s in part.mesh.get_surface_count():
					var tube := part.get_surface_override_material(s) as StandardMaterial3D
					if tube and tube.emission_enabled and not entry.tubes.has(tube):
						entry.tubes.append(tube)
		_rooms.append(entry)
	_collect_hall(level)
	set_process(true)
	_apply(TownClock.hour_of(get_tree()))


## Whether the point `at` (in the world) lies in the room that `mark` stands for (see `room`).
static func _inside(mark: Node3D, at: Vector3) -> bool:
	var size: Vector3 = mark.get_meta(&"size", Vector3.ZERO)
	var local := mark.to_local(at)
	return absf(local.x) <= size.x * 0.5 and local.z >= 0.0 and local.z <= size.z and local.y >= -0.2 and local.y <= size.y


## The hall's own share of the day: the bounce its reflection probe adds, and the daylight that
## falls in through the back window (the light, and the glow of the panes).
func _collect_hall(level: Node3D) -> void:
	_probe = level.find_child("GarageReflections", true, false) as ReflectionProbe
	_window_light = level.find_child("WindowLight", true, false) as Light3D
	var hall_set := _probe.get_parent() as Node3D if _probe else null
	if hall_set == null:
		return
	for part in hall_set.find_children("*", "MeshInstance3D", false, false):
		var mi := part as MeshInstance3D
		var glass := mi.material_override as ShaderMaterial
		if glass == null or glass.shader == null or glass.shader.resource_path != HALL_GLASS:
			continue
		# (The material is every hall's: this hall's window gets a copy of its own.)
		if _window_glass == null:
			_window_glass = glass.duplicate() as ShaderMaterial
			_glass_energy = float(glass.get_shader_parameter(&"energy"))
		mi.material_override = _window_glass


func _process(_delta: float) -> void:
	var hour := TownClock.hour_of(get_tree())
	# (Half a minute of the game: finer steps nobody sees.)
	if absf(hour - _shown) > 1.0 / 120.0:
		_apply(hour)


func _apply(hour: float) -> void:
	_shown = hour
	var dark := TownSky.dark(hour)
	for lamp in _lamps:
		var on := dark >= lamp.at
		if on == lamp.on:
			continue
		lamp.on = on
		lamp.light.visible = on
		for entry: Array in lamp.glass:
			(entry[0] as MeshInstance3D).set_surface_override_material(int(entry[1]), lamp.glow if on else null)
	for slot in _panes.size():
		var lit := panes_lit(slot, hour)
		if lit != _panes_on[slot]:
			_panes_on[slot] = lit
			_panes[slot].emission_enabled = lit
	var tree := get_tree()
	for entry in _rooms:
		var open := TownClock.is_open(tree, entry.hours)
		if open == entry.open:
			continue
		entry.open = open
		for light in entry.lights:
			light.visible = open
		for mat in entry.tubes:
			mat.emission_enabled = open
		for keeper in entry.keepers:
			keeper.visible = open
	var lit_signs := TownSky.lamps_on(hour)
	for sign in _signs:
		var open := TownClock.is_open(tree, sign.get_meta(&"hours", &""))
		var label := sign.get_node(^"Text") as Label3D
		var glow := sign.get_node(^"Glow") as OmniLight3D
		var colour := SIGN_OPEN if open else SIGN_CLOSED
		if label.modulate != colour:
			label.text = "OPEN" if open else "CLOSED"
			label.modulate = colour
			glow.light_color = colour
		glow.visible = lit_signs
	if _window_light:
		_window_light.light_energy = HALL_WINDOW * (1.0 - dark)
		_window_light.visible = dark < 0.98
	if _window_glass:
		_window_glass.set_shader_parameter(&"energy", lerpf(_glass_energy, 0.03, dark))
	if _probe:
		_probe.ambient_color_energy = lerpf(HALL_BOUNCE.x, HALL_BOUNCE.y, dark)
		# (The probe takes its picture once. Moved a hair it takes a new one: at each step of the dusk.)
		if absf(dark - _probe_dark) > 0.12 or (dark != _probe_dark and (dark <= 0.0 or dark >= 1.0)):
			_probe.position.y += 0.002 if _probe_dark <= dark else -0.002
			_probe_dark = dark


# --- Helpers -----------------------------------------------------------------------------------

## The glowing glass of a lantern.
static func _lantern_glass() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#ffe2b0")
	mat.roughness = 0.4
	mat.emission_enabled = true
	mat.emission = LANTERN
	mat.emission_energy_multiplier = 4.0
	return mat


## Every mesh under `node` (and `node` itself) that shows.
static func _meshes(node: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var first := node as MeshInstance3D
	if first and first.mesh:
		out.append(first)
	for part in node.find_children("*", "MeshInstance3D", true, false):
		var mi := part as MeshInstance3D
		if mi.mesh and mi.visible:
			out.append(mi)
	return out


## The box round everything that shows of `node`, in the world.
static func _bounds(node: Node3D) -> AABB:
	var box := AABB(node.global_position, Vector3.ZERO)
	var first := true
	for part in _meshes(node):
		var one := part.global_transform * part.get_aabb()
		box = one if first else box.merge(one)
		first = false
	return box
