class_name Bell
extends Item
## A cast bell: the lathe shell of its BellProfile in the cast alloy, with a
## crown loop. It rings with its own synthesised tone (BellTone) when struck
## with the hammer or when it lands hard, swaying a little. Heavy: carry it
## together or with the chain hoist. Sold at the sell crate like any casting.

## A bell pays by its metal like a plain casting (FoundryRules.price_per_litre), times this for the
## extra work (profile, strickle, clay mould), times its tone: a muddy bell pays less than plain
## castings of the same metal, a pure one far more.
const PREMIUM := 1.0
const COOL_TIME := 12.0
## Bells this big (the Kaiserglocke) do not fit a sell crate: F at the bell
## hands it over to the cathedral's low loader instead.
const GREAT_RADIUS := 0.75

var code := ""
var alloy := &"bronze"
var mouth_radius := 0.35
var quality := 0.7
## A bell quenched hot (or dug out too early) is cracked: it buzzes.
var cracked := false
var temperature := 0.0
var profile: BellProfile
var _material: ShaderMaterial
var _player: AudioStreamPlayer3D
var _sway := 0.0
var _pivot: Node3D
var _last_ring := -10.0
## Metal in the bell (litres), worked out on the first value() call.
var _litres := -1.0


static func from_data(data: Dictionary) -> Bell:
	var b := Bell.new()
	b.kind = &"bell"
	b.code = data.code
	b.alloy = StringName(data.get("alloy", "bronze"))
	b.mouth_radius = data.get("radius", 0.35)
	b.quality = data.get("quality", 0.7)
	b.cracked = data.get("cracked", false)
	b.temperature = data.get("temperature", 0.0)
	b.position = data.pos
	# A bell stands on its mouth: it may slide and sway, but never roll away.
	b.axis_lock_angular_x = true
	b.axis_lock_angular_z = true
	b.profile = BellProfile.from_drawing(Drawing.from_code(b.code))
	if b.profile == null:
		b.profile = BellProfile.from_drawing(DrawingSamples.bell())
	var h := b.profile.height(b.mouth_radius)
	b.mass = clampf(b.profile.volume(b.mouth_radius) * 8.6 * 1000.0 * 0.04, 6.0, 30.0)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = b.mouth_radius * 0.92
	cyl.height = h
	shape.shape = cyl
	shape.position.y = h * 0.5
	b.add_child(shape)
	b.physics_material_override = PhysicsMaterial.new()
	b.physics_material_override.friction = 0.8
	b.contact_monitor = true
	b.max_contacts_reported = 2
	return b


func _ready() -> void:
	add_to_group(&"bells")
	if is_great():
		add_to_group(&"interactable")
	body_entered.connect(_on_body_entered)
	_pivot = Node3D.new()
	add_child(_pivot)
	_player = AudioStreamPlayer3D.new()
	_player.unit_size = 10.0
	_player.max_distance = 60.0
	add_child(_player)
	if not StationKit.visual():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = profile.mesh(mouth_radius)
	_material = MetalMaterial.create(alloy, profile.seed)
	_material.set_shader_parameter(&"crust", 0.3)
	MetalMaterial.set_temperature(_material, temperature)
	MetalMaterial.set_defects(_material, 0.6 if cracked else FoundryRules.defect_amount({}) )
	mi.material_override = _material
	_pivot.add_child(mi)
	# Crown loop to hang it by.
	var loop := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = mouth_radius * 0.09
	tor.outer_radius = mouth_radius * 0.15
	loop.mesh = tor
	loop.material_override = _material
	loop.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, profile.height(mouth_radius) + mouth_radius * 0.1, 0))
	_pivot.add_child(loop)


## Strike note frequency (Hz).
func frequency() -> float:
	return BellTone.prime(profile, mouth_radius, alloy)


func note() -> String:
	return BellTone.note_name(frequency())


## "rein", "leicht schief", "schief" or "gesprungen".
func verdict() -> String:
	if cracked:
		return "gesprungen"
	var p := purity()
	return "rein" if p >= 0.85 else ("leicht schief" if p >= 0.6 else "schief")


func purity() -> float:
	if cracked:
		return 0.15
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld if is_inside_tree() else null
	var tuned := 0.15 if world and world.has_upgrade(&"bell_tuner") else 0.0
	return minf(1.0, BellTone.purity(profile) + tuned)


func value() -> int:
	if _litres < 0.0:
		_litres = profile.litres(mouth_radius) if profile else 0.0
	var alloy_mult: float = Alloys.TABLE.get(alloy, {}).get("value_mult", 1.0)
	var tone := lerpf(0.4, 1.6, purity())
	return maxi(10, roundi(_litres * FoundryRules.price_per_litre() * PREMIUM * alloy_mult * tone * FoundryRules.grade(quality).mult))


func is_great() -> bool:
	return mouth_radius >= GREAT_RADIUS


func interact_point() -> Vector3:
	return global_position + Vector3(0, minf(profile.height(mouth_radius) + 0.3, 1.3), 0)


func hint(_player_node: Node) -> String:
	if temperature > 0.15:
		return "Kaiserglocke in %s · %s – noch heiß, gleich ausliefern" % [note(), verdict()]
	if cracked:
		return "[F] Gesprungene Riesenglocke zum Einschmelzen abholen lassen · %d $" % value()
	return "[F] Glocke in %s an den Dom ausliefern · %s · %d $ + Auftrag" % [note(), verdict(), value()]


## The cathedral's low loader collects it. Host only.
func interact(_player_node: Node) -> void:
	if not Network.is_sim_authority() or not is_great() or temperature > 0.15 or is_queued_for_deletion() or freeze:
		return
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if world == null:
		return
	var bonus := OrderBoard.fulfil(world, self)
	var total := value() + bonus
	world.add_money(total)
	world.popup_all(interact_point() + Vector3(0, 0.8, 0), "+%d $" % total, UITheme.ACCENT)
	if world.has_method(&"on_great_bell_delivered"):
		world.on_great_bell_delivered(self, bonus > 0)
	_farewell()


## Three last strokes, then the low loader takes it.
func _farewell() -> void:
	remove_from_group(&"interactable")
	freeze = true
	for i in 3:
		ring_all(1.0 - i * 0.15)
		await get_tree().create_timer(1.3).timeout
		if not is_instance_valid(self):
			return
	queue_free()


func held_hint(_player_node: Node) -> String:
	return "Glocke in %s · %s · %d $   – schwer: zu zweit tragen oder Kettenzug" % [note(), verdict(), value()]


## Host: ring on every peer (hammer, reveal, hard landing).
func ring_all(strength := 1.0) -> void:
	_ring(strength)
	if Network.is_online() and multiplayer.is_server():
		_ring_remote.rpc(strength)


@rpc("authority", "call_remote", "unreliable")
func _ring_remote(strength: float) -> void:
	_ring(strength)


func _ring(strength: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_ring < 0.15:
		return
	_last_ring = now
	_sway = clampf(_sway + strength, 0.0, 1.5)
	if _player.stream == null:
		_player.stream = BellTone.stream(profile, mouth_radius, alloy)
	_player.volume_db = linear_to_db(clampf(strength, 0.05, 1.0)) + (-4.0 if cracked else 0.0)
	# A cracked bell buzzes: played a touch flat with a rattle on top.
	_player.pitch_scale = 0.97 if cracked else 1.0
	_player.play()
	if cracked:
		Sfx.play(&"scrap_clatter", global_position + Vector3(0, 0.3, 0), -8.0)


func _on_body_entered(_other: Node) -> void:
	if not Network.is_sim_authority():
		return
	var speed := linear_velocity.length()
	if speed > 1.5:
		ring_all(clampf((speed - 1.0) / 5.0, 0.1, 0.8))


func _physics_process(delta: float) -> void:
	if temperature > 0.0 and _material:
		temperature = maxf(0.0, temperature - delta / COOL_TIME)
		MetalMaterial.set_temperature(_material, temperature)
	if _pivot:
		_sway = move_toward(_sway, 0.0, delta * 0.8)
		_pivot.rotation.z = sin(Time.get_ticks_msec() / 1000.0 * 9.0) * _sway * 0.05
