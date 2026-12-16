class_name CarAlarm
extends Node3D
## The look and sound of a parked car as a theft target (stage U21, TheftTarget, Kind.CATALYST): with
## an alarm, a red diode blinks behind the windscreen; when the saw wakes it, the four indicators
## flash and the siren howls for a while. While somebody saws under the car, the hacksaw shows there
## and jerks to and fro. The node stands where the car stands, its +X along the car's nose.

## The car's body (length, height, width), from ParkedVehicle.BODY.
var body := Vector3(4.3, 1.32, 1.76)
var alarmed := false
var target: TheftTarget
var _diode: MeshInstance3D
var _lamps: Array[OmniLight3D] = []
var _glows: Array[MeshInstance3D] = []
var _siren: AudioStreamPlayer3D
var _howl := 0.0
var _t := 0.0
var _saw: Node3D
var _saw_z := 0.0


func _init() -> void:
	name = "Car"


func _ready() -> void:
	if not StationKit.visual():
		return
	if alarmed:
		_diode = _glow_dot(Color("#ff2418"), 0.006)
		# On the dashboard on the driver's side, just behind the foot of the windscreen.
		_diode.position = Vector3(body.x * 0.2, body.y * 0.72, -body.z * 0.22)
		var amber := Color("#ffa21f")
		for corner: Vector3 in [Vector3(0.5, 0.0, 0.42), Vector3(0.5, 0.0, -0.42), Vector3(-0.5, 0.0, 0.42), Vector3(-0.5, 0.0, -0.42)]:
			var at := Vector3(corner.x * body.x * 0.98, body.y * 0.48, corner.z * body.z)
			var light := OmniLight3D.new()
			light.light_color = amber
			light.light_energy = 0.0
			light.omni_range = 2.6
			light.shadow_enabled = false
			light.position = at + Vector3(signf(corner.x) * 0.15, 0, 0)
			add_child(light)
			_lamps.append(light)
			var glow := _glow_dot(amber, 0.05)
			glow.position = at
			glow.visible = false
			_glows.append(glow)
		_siren = Sfx.make_loop(self, &"car_alarm")
		_siren.position = Vector3(body.x * 0.4, 0.5, 0)
		_siren.unit_size = 9.0
		_siren.max_distance = 70.0
	# The hacksaw under the sill while somebody saws (TheftTarget.progress).
	_saw = Node3D.new()
	_saw.visible = false
	add_child(_saw)
	PhotoProp.stand(_saw, "rusted_hacksaw", Vector3.ZERO, 0.0)
	if target:
		target.changed.connect(_on_changed)


func _glow_dot(color: Color, radius: float) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dot := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	dot.mesh = mesh
	dot.material_override = mat
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dot)
	return dot


## The alarm goes off for `seconds` (every peer).
func howl(seconds: float) -> void:
	_howl = seconds
	if _siren:
		_siren.play()


func _on_changed() -> void:
	if _saw == null or target == null:
		return
	_saw.visible = target.busy()
	if _saw.visible:
		# Under the car, on the side the thief is on (the near sill), the blade in at the pipe.
		var side := 1.0
		var world := get_tree().get_first_node_in_group(&"world") as GameWorld
		var me := world.local_player() if world else null
		if target._by:
			me = target._by
		if me:
			side = signf(to_local(me.global_position).z) if absf(to_local(me.global_position).z) > 0.05 else 1.0
		# The grip sticks out past the sill, so one sees from the pavement who is at it.
		_saw_z = side * (body.z * 0.5 - 0.05)
		_saw.position = Vector3(body.x * 0.12, 0.12, _saw_z)
		# The scan lies along its x with the frame upright: turned across the car, half under the sill.
		_saw.rotation = Vector3(0, PI * 0.5, 0)


func _process(delta: float) -> void:
	_t += delta
	if _saw and target and _saw.visible != target.busy():
		_saw.visible = target.busy()
		_on_changed()
	if _saw and _saw.visible:
		# To and fro with the strokes.
		_saw.position.z = _saw_z + sin(_t * PI / float(TheftTarget.STROKE_EVERY[TheftTarget.Kind.CATALYST])) * 0.07
	if _diode:
		var on := fmod(_t, 1.6) < 0.12 and _howl <= 0.0
		(_diode.material_override as StandardMaterial3D).emission_energy_multiplier = 6.0 if on else 0.0
	if _howl > 0.0:
		_howl -= delta
		var flash := fmod(_t, 0.8) < 0.4
		for light in _lamps:
			light.light_energy = 2.2 if flash else 0.0
		for glow in _glows:
			glow.visible = flash
			(glow.material_override as StandardMaterial3D).emission_energy_multiplier = 5.0
		if _howl <= 0.0:
			for light in _lamps:
				light.light_energy = 0.0
			for glow in _glows:
				glow.visible = false
			if _siren:
				_siren.stop()
