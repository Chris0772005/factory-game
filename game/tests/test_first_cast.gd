extends Node
## The first cast in the scrap hall, done only by following the next-step card (CLAUDE.md priority 1:
## a newcomer must get through without help). Right after the foundry corner is bought the bot reads
## NextStepCard.next_step and its marker target and does exactly that at that station: dig, tip the
## bucket into the furnace, pump the bellows, draw at the bench, ram, lift the crucible, pour, smash,
## carry the piece to the crate. Every hint must name a station that is there; the sequence of hints is
## printed for reading; it ends with the casting sold and Onkel Heinz's letter past "sold".

const MAX_STEPS := 400

var _failures := 0
var world: GameWorld
var me: Player


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	world = load("res://scenes/scrap_hall.tscn").instantiate()
	add_child(world)
	await _frames(10)
	me = world.local_player()
	var heap := get_tree().get_first_node_in_group(&"scrap_piles") as ScrapMountain
	var bucket := get_tree().get_first_node_in_group(&"scrap_buckets") as ScrapBucket
	heap.hot_share = 0.0
	# The phone stays quiet while a newcomer is still at the first letters.
	var deals := Deals.of(get_tree())
	deals._next = 0.0
	await _frames(5)
	_check(deals.offers.is_empty(), "no phone message before the first bucket is sold")
	# Where a newcomer stands after the first letters: the foundry corner just bought.
	world.guide.index = world.guide.letters().find(world.guide.letters().filter(func(l: Dictionary) -> bool: return l.id == &"melt")[0])
	await _frames(5)
	_check(not deals.offers.is_empty(), "after it, the first message comes")
	deals._next = 99999.0
	world.add_money(150)
	_check(world.upgrades.buy(&"foundry_corner"), "the foundry corner is bought")
	await _frames(30)
	var said := ""
	var steps := 0
	var start := Time.get_ticks_msec()
	var sold_before := world.money
	var sold := false
	while steps < MAX_STEPS:
		steps += 1
		var text := NextStepCard.next_step(world)
		var target := NextStepCard.target
		if text != said:
			print("  card: %s   [%s]" % [text, _name(target)])
			said = text
		if world.guide.letter().id != &"melt" and world.guide.letter().id != &"sold":
			sold = true
			break
		if Time.get_ticks_msec() - start > 200000:
			_check(false, "the first cast is through within the time budget (stuck at '%s')" % text)
			break
		if text == "":
			_check(false, "the card always says what to do (letter '%s')" % world.guide.letter().id)
			break
		if target == null or not is_instance_valid(target):
			_check(false, "the card's step has a place to go to: '%s'" % text)
			break
		await _act(target, bucket, heap)
	_check(sold, "following the card alone gets the first cast sold (%d steps, letter '%s', +%d $)" % [steps, world.guide.letter().id, world.money - sold_before])
	_finish()


## Does at `target` what the card asks there.
func _act(target: Node3D, bucket: ScrapBucket, heap: ScrapMountain) -> void:
	if target is ScrapPile:
		me._do_teleport(_before(target, 1.2))
		bucket.global_position = me.global_position + Vector3(0.8, 0.1, 0)
		await _frames(2)
		for i in 6:
			(target as ScrapPile)._dig(me, ScrapPile.DIG_TIME + 0.01)
		await _frames(3)
	elif target is Furnace:
		var furnace := target as Furnace
		me._do_teleport(furnace.global_position + Vector3(0, 0.05, 1.6))
		await _frames(3)
		var loose := world.entities.get_children().filter(func(n: Node) -> bool: return n is Item and FoundryRules.SCRAP.has((n as Item).kind))
		if furnace.charge.is_empty() and bucket._metal_count() > 0:
			bucket.global_position = me.global_position + Vector3(0.5, 0.1, 0)
			bucket.use_start(me)
		elif furnace.charge.is_empty() and not loose.is_empty():
			# Picked up and thrown in at the top, one by one.
			for i in loose.size():
				var item := loose[i] as Item
				item.global_position = furnace.global_position + Vector3(0, 1.0 + i * 0.3, 0)
				item.linear_velocity = Vector3.ZERO
			await _frames(60)
		else:
			for i in 20:
				furnace.interact(me)
				await _frames(12)
	elif target is ModelBench:
		# A short bar: a first model, well within what one melt gives.
		var d := Drawing.new()
		d.add_stroke(PackedVector2Array([Vector2(0.3, 0.5), Vector2(0.7, 0.5)]))
		_check((target as ModelBench).submit(d.to_code()), "the bench takes the drawing")
		await _frames(5)
	elif target is MoldBox:
		var mold := target as MoldBox
		var crucible := get_tree().get_first_node_in_group(&"crucibles") as Crucible
		if crucible and crucible.is_held():
			me._do_teleport(_before(mold, 1.6))
			await _frames(3)
			var to := mold.global_position - me.global_position
			me.facing = atan2(to.x, to.z)
			await _frames(5)
			me.using = true
			me._perform(&"use_start")
			var waited := 0
			while mold.state in [MoldBox.State.RAMMED, MoldBox.State.FILLING] and crucible.amount > 0.05 and waited < 60 * 25:
				await _frames(1)
				me.using = true
				waited += 1
			me._perform(&"use_end")
			me.release()
		elif mold.state == MoldBox.State.COOLING:
			await _frames(int(60 * 2.0))
		else:
			me._do_teleport(mold.global_position + Vector3(0, 0.05, 1.4))
			await _frames(2)
			mold.interact(me)
			await _frames(24)
	elif target is Crucible:
		var crucible := target as Crucible
		var furnace := get_tree().get_first_node_in_group(&"furnaces") as Furnace
		if crucible.amount < 1.0 and furnace:
			# Back into the furnace: let go above it.
			if crucible.is_held():
				me.release()
			crucible.global_position = furnace.global_position + Vector3(0, Furnace.HEIGHT + 0.4, 0)
			crucible.linear_velocity = Vector3.ZERO
			await _frames(60)
			return
		me._do_teleport(crucible.global_position + Vector3(0, 0.05, 1.4))
		await _frames(5)
		crucible.global_position = me._hand_target()
		await _frames(5)
		me.grab(crucible)
		await _frames(30)
	elif target is SellCrate:
		# (Kowalski's bin across the street is one too: ScrapShop.)
		_check(target is ScrapShop, "the casting goes to the Scrap Dealer across the street")
		var before := world.money
		var worth := 0
		for node in world.entities.get_children():
			if node is CastPiece:
				worth += (node as CastPiece).value()
				(node as CastPiece).global_position = target.global_position + Vector3(0, 0.4, 0)
				(node as CastPiece).linear_velocity = Vector3.ZERO
		await _frames(20)
		_check(world.money - before >= worth and worth > 0, "Kowalski pays for it (+%d $, worth %d $)" % [world.money - before, worth])
	else:
		_check(false, "the bot knows what to do at %s" % _name(target))
		await _frames(60)


func _before(node: Node3D, dist: float) -> Vector3:
	var at: Vector3 = node.interact_point_for(me) if node.has_method("interact_point_for") else node.global_position
	var out := (me.global_position - at)
	out.y = 0.0
	return at + (out.normalized() if out.length() > 0.1 else Vector3.BACK) * dist + Vector3(0, 0.05, 0)


func _name(n: Node) -> String:
	if n == null or not is_instance_valid(n):
		return "nowhere"
	var s := n.get_script() as Script
	return s.get_global_name() if s and s.get_global_name() != "" else n.get_class()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)


func _finish() -> void:
	print("FIRST CAST TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)
