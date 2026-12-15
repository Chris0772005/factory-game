class_name DealSpot
extends Node3D
## A meeting place of the phone's deals (Deals.SPOTS). While a deal is running here and its contact is
## present, the contact stands here (the walker of that figure is taken out of its round meanwhile,
## TownWalkers.away) and takes the goods: dropped or thrown at them from the hands, or with [F] from
## the bucket. A marker over the place names the contact and the distance, for everybody, as long as
## the deal runs (also by day for a night deal: then it says from when).

const GROUP := &"deal_spots"
## As far as a player is offered the handover.
const USE_RANGE := 3.0
## The marker floats this high over the place.
const MARK_H := 2.45

var key: StringName
var deals: Deals
var _npc: TownNpc
var _npc_model := ""
var _mark: Label3D
var _gem: MeshInstance3D
var _t := 0.0


func _ready() -> void:
	add_to_group(GROUP)
	if DisplayServer.get_name() == "headless":
		return
	_mark = Label3D.new()
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.fixed_size = true
	_mark.pixel_size = 0.0011
	_mark.font = UITheme.font(700)
	_mark.font_size = 30
	_mark.outline_size = 10
	_mark.outline_modulate = Color(0, 0, 0, 0.75)
	_mark.position.y = MARK_H
	_mark.render_priority = 10
	_mark.visible = false
	add_child(_mark)
	_gem = MeshInstance3D.new()
	var gem := PrismMesh.new()
	gem.size = Vector3(0.22, 0.26, 0.05)
	_gem.mesh = gem
	_gem.rotation.z = PI
	_gem.position.y = MARK_H - 0.32
	_gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gem.visible = false
	add_child(_gem)


## The deal running at this place ({} if none).
func deal() -> Dictionary:
	if deals == null:
		return {}
	for o: Dictionary in deals.active():
		if o.spot == key:
			return o
	return {}


func contact() -> Dictionary:
	var o := deal()
	return Deals.CONTACTS.get(o.who, {}) if not o.is_empty() else {}


func _physics_process(_delta: float) -> void:
	var o := deal()
	var here := not o.is_empty() and deals.present(o)
	_show_contact(String(Deals.CONTACTS[o.who].model) if here else "")
	# Only a place where a deal runs is something to use or to throw at: an empty one must not take
	# the [F] of a station nearby.
	var live := not o.is_empty()
	if live != is_in_group(&"interactable"):
		if live:
			add_to_group(&"interactable")
			add_to_group(&"toss_targets")
		else:
			remove_from_group(&"interactable")
			remove_from_group(&"toss_targets")


func _process(delta: float) -> void:
	_t += delta
	var o := deal()
	var here := not o.is_empty() and deals.present(o)
	if _mark == null:
		return
	_mark.visible = not o.is_empty()
	_gem.visible = _mark.visible
	if o.is_empty():
		return
	var c: Dictionary = Deals.CONTACTS[o.who]
	var color: Color = Reputation.LADDERS[int(c.ladder)].color
	var cam := get_viewport().get_camera_3d()
	var away := cam.global_position.distance_to(global_position) if cam else 0.0
	var line := "%s · %d m" % [String(c.name).to_upper(), roundi(away)]
	if not here:
		line += "\nab %d Uhr" % int(TownClock.NIGHT_FROM)
	_mark.text = line
	_mark.modulate = color
	# Close by, the marker steps back: the person is there to be seen.
	_mark.modulate.a = clampf((away - 3.0) / 6.0, 0.25, 1.0)
	var mat := _gem.material_override as StandardMaterial3D
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		mat.render_priority = 10
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_gem.material_override = mat
	mat.albedo_color = Color(color, _mark.modulate.a)
	_gem.position.y = MARK_H - 0.32 + sin(_t * 3.0) * 0.05


## Shows the figure of `model` here ("" takes it away) and takes its walker out of the round.
func _show_contact(model: String) -> void:
	if model == _npc_model:
		return
	var walkers := get_tree().get_first_node_in_group(TownWalkers.ROOT_GROUP) as TownWalkers
	if _npc_model != "" and walkers:
		walkers.away.erase(_npc_model)
	if _npc:
		_npc.queue_free()
		_npc = null
	_npc_model = model
	if model == "":
		return
	if walkers:
		walkers.away[model] = true
	_npc = TownNpc.make(model)
	add_child(_npc)
	var face: Vector3 = Deals.SPOTS[key].face
	_npc.rotation.y = atan2(face.x, face.z)


func _exit_tree() -> void:
	_show_contact("")


# --- Handing over --------------------------------------------------------------------------

func interact_point() -> Vector3:
	return global_position + Vector3(0, 1.1, 0)


func in_reach(player: Node3D) -> bool:
	return not deal().is_empty() and interact_point().distance_to(player.global_position + Vector3(0, 0.9, 0)) < USE_RANGE


func interact(_player: Node) -> void:
	if _npc:
		_npc.wave()


func hint(_player: Node) -> String:
	var o := deal()
	if o.is_empty():
		return ""
	var c: Dictionary = Deals.CONTACTS[o.who]
	if not deals.present(o):
		return "%s kommt erst nachts (ab %d Uhr)" % [c.name, int(TownClock.NIGHT_FROM)]
	return "%s wartet auf %s · %d/%d · %d $" % [c.name, Deals.goods_text(o.kind, int(o.count)), int(o.done), int(o.count), int(o.pay)]


## Search hunts hide nothing at a meeting place.
func hunt_spot_ok(at: Vector3) -> bool:
	return at.distance_to(global_position) > 1.5


func toss_accepts(body: Node3D) -> bool:
	var o := deal()
	if o.is_empty() or not deals.present(o) or Deals.missing(o) <= 0:
		return false
	if body is ScrapBucket:
		return false
	var item := body as Item
	return item != null and item.kind == o.kind


func toss_point() -> Vector3:
	return global_position + Vector3(0, 1.1, 0)


func toss_hint(_body: Node3D) -> String:
	var o := deal()
	if o.is_empty():
		return ""
	if Deals.missing(o) > 1:
		return "%s übergeben · %d/%d · %d $ beim letzten" % [Deals.CONTACTS[o.who].name, int(o.done) + 1, int(o.count), int(o.pay)]
	return "%s übergeben · %d $" % [Deals.CONTACTS[o.who].name, int(o.pay)]


## The goods change hands, they do not fly.
func toss_place(body: Node3D) -> bool:
	if not Network.is_sim_authority():
		return false
	var item := body as Item
	var o := deal()
	if item == null or o.is_empty() or not deals.hand_over(int(o.id), item.kind, global_position):
		return false
	item.queue_free()
	_thanks()
	return true


## Whether [F] with `bucket` means this place: the contact is here and (as far as this machine knows
## what is in the bucket) it holds something they want. Otherwise the bucket's [F] stays with the
## stations around.
func wants_from(bucket: ScrapBucket) -> bool:
	var o := deal()
	if o.is_empty() or not deals.present(o):
		return false
	if Network.is_sim_authority():
		return bucket.contents.has(o.kind)
	# (Peers only see the hot goods in a bucket; for honest goods the host decides.)
	return bucket.hot_kinds().has(o.kind) if FoundryRules.is_hot(o.kind) else bucket.count > bucket.hot


## Host: hands over from `bucket` whatever the deal here still takes. Returns the pieces handed over.
func take_from(bucket: ScrapBucket) -> int:
	if not Network.is_sim_authority():
		return 0
	var o := deal()
	if o.is_empty() or not deals.present(o):
		return 0
	var n := 0
	while Deals.missing(o) > 0 and bucket.take_out(o.kind):
		if not deals.hand_over(int(o.id), o.kind, global_position):
			bucket.add(o.kind)
			break
		n += 1
		o = deals.find(int(o.id))
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if n > 0:
		_thanks()
	elif world:
		world.popup_all(interact_point() + Vector3(0, 0.6, 0), "Nichts davon im Eimer", UITheme.BAD)
	return n


func bucket_hint(bucket: ScrapBucket) -> String:
	var o := deal()
	if o.is_empty():
		return ""
	var c: Dictionary = Deals.CONTACTS[o.who]
	if not deals.present(o):
		return "%s kommt erst nachts (ab %d Uhr)" % [c.name, int(TownClock.NIGHT_FROM)]
	# (Peers only see the hot goods in a bucket; honest goods are offered as such.)
	if FoundryRules.is_hot(o.kind) and not Network.is_sim_authority() and not bucket.hot_kinds().has(o.kind):
		return "%s will %s · nicht im Eimer" % [c.name, Deals.goods_text(o.kind, Deals.missing(o))]
	return "[F] %s übergeben · %s · %d $" % [c.name, Deals.goods_text(o.kind, Deals.missing(o)), int(o.pay)]


func _thanks() -> void:
	if Network.is_online():
		_thanks_fx.rpc()
	else:
		_thanks_fx()


@rpc("authority", "call_local", "reliable")
func _thanks_fx() -> void:
	Sfx.play(&"coin", interact_point(), 0.0, 0.03)
	if _npc:
		_npc.wave()
