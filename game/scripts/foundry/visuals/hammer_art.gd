class_name HammerArt
extends Node3D
## Look of the sledgehammer (shapes from tools/blender/sledge_hammer.py): a hickory handle under worn
## yellow lacquer that swells towards the head and ends in a knob, two wraps of tape at the grip, a
## forged octagonal head with chamfers, polished, slightly mushroomed striking faces and the steel
## wedge across the handle end in the eye.
## Stands on the handle end, head up (its collider is an upright box).
## `swing()` plays a two-handed overhead blow in the carrier's frame (Art
## Bible 9.3: 0.15 s heave up, 0.06 s strike, 0.25 s rebound): the hands lift
## the hammer over the shoulder, bring it down onto the mold in front and
## settle back. Visual only; the physics body stays where the carrier holds it.
## `grip_points()` gives the two hand positions on the handle for hand IK.

const MODEL := "res://assets/models/machinery/sledge_hammer.glb"
const HEAD_Y := 0.755
const HEAD_LEN := 0.26
const HEAD_R := 0.062
## Where the hands hold the handle (local, up from the handle end): left hand
## low, right hand higher; the carrier holds the body at Hammer.GRIP between them.
const GRIP_LOW := 0.08
const GRIP_HIGH := 0.23
const SWING_TIME := 0.46
## When the head lands (the third swing key).
const STRIKE_AT := 0.21
## Swing keys: [time, pitch (rad, + = head forward), hand lift (m), hand reach (m)].
const SWING_KEYS := [
	[0.0, 0.0, 0.0, 0.0],
	[0.15, -1.2, 0.38, -0.2],
	[0.21, 1.7, 0.06, 0.12],
	[0.3, 1.45, 0.03, 0.08],
	[0.46, 0.0, 0.0, 0.0],
]

var _t := 10.0


func build() -> void:
	if not StationKit.visual():
		return
	var model := StationModel.parts(MODEL)
	# Hickory under a yellow lacquer that the hands have worn through (Junkyard Simulator's sledge).
	var hickory := StationKit.wood("hammer_handle", {base_color = Color("#b98a5c"), grain_color = Color("#80593a"), weathering = 0.05,
		grain_strength = 0.7, paint_color = Color("#d9a521"), paint = 0.72})
	StationModel.add(self, model, "hammer_handle", hickory)
	var tape := StationKit.metal("hammer_tape", {steel_color = Color("#1d1d1f"), rust = 0.0, dents = 0.0, metallic_steel = 0.0,
		roughness_steel = 0.82})
	StationModel.add(self, model, "hammer_tape", tape)
	var steel := StationKit.metal("sledge", {steel_color = Color("#30343a"), rust = 0.25, dents = 0.6, metallic_steel = 0.75,
		roughness_steel = 0.4, polish_x = HEAD_LEN * 0.5 - 0.008})
	StationModel.add(self, model, "hammer_head", steel)


func swing() -> void:
	_t = 0.0


## Global positions of the two hands on the handle (low = left, high = right).
func grip_points() -> Array[Vector3]:
	return [global_transform * Vector3(0, GRIP_LOW, 0), global_transform * Vector3(0, GRIP_HIGH, 0)]


## Physics step, not frame: the hammer is a carried physics body, so its art is
## interpolated between ticks; posing it per frame would stutter above 60 Hz.
func _physics_process(delta: float) -> void:
	if _t > SWING_TIME:
		return
	_t += delta
	var body := get_parent() as Node3D
	if _t > SWING_TIME or body == null:
		transform = Transform3D.IDENTITY
		return
	# The blow follows whoever carries the hammer (the body's own yaw drifts),
	# and the hands turn the head in line with it on the way up (it is built
	# across local x), so a striking face comes down on the mold.
	var yaw := body.global_rotation.y
	var twist := 0.0
	var carrier := _carrier()
	if carrier:
		var k_in := clampf(_t / 0.12, 0.0, 1.0)
		yaw = lerp_angle(yaw, carrier.global_rotation.y, k_in)
		var settle := clampf((SWING_TIME - _t) / 0.1, 0.0, 1.0)
		twist = -PI * 0.5 * minf(k_in, settle)
	var k := swing_pose(_t)
	var facing := Basis(Vector3.UP, yaw)
	var hands := body.global_transform * Hammer.GRIP + Vector3(0, k.y, 0) + facing * Vector3(0, 0, k.z)
	var b := facing * Basis(Vector3.RIGHT, k.x + recoil(_t)) * Basis(Vector3.UP, twist)
	global_transform = Transform3D(b, hands - b * Hammer.GRIP)


## After the blow the handle springs back: a short, quickly dying shake of the head about the hands
## (radians, added to the pitch), zero before the strike lands.
static func recoil(t: float) -> float:
	var since := t - STRIKE_AT
	if since <= 0.0:
		return 0.0
	return -0.07 * exp(-since * 16.0) * sin(since * 75.0)


## Swing pose `t` seconds in: x = pitch, y = hand lift, z = hand reach.
## Heave eases out, the strike eases in (accelerates into the mold).
static func swing_pose(t: float) -> Vector3:
	for i in SWING_KEYS.size() - 1:
		var a: Array = SWING_KEYS[i]
		var b: Array = SWING_KEYS[i + 1]
		if t <= b[0]:
			var k := clampf((t - a[0]) / (b[0] - a[0]), 0.0, 1.0)
			match i:
				0:
					k = 1.0 - (1.0 - k) * (1.0 - k)
				1:
					k = k * k
				_:
					k = k * k * (3.0 - 2.0 * k)
			return Vector3(lerpf(a[1], b[1], k), lerpf(a[2], b[2], k), lerpf(a[3], b[3], k))
	return Vector3.ZERO


func _carrier() -> Node3D:
	for p in get_tree().get_nodes_in_group(&"players"):
		if p.holding and p.held_item() == get_parent():
			return p
	return null
