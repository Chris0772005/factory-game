class_name ModelBench
extends Node3D
## Workbench where a player draws a pattern. The finished drawing becomes a
## cavity in the nearest mold box that has room.

const PROMPTS := [
	"einen Gartenzwerg", "deinen Lieblingsfisch", "ein Herz", "deinen Mitspieler",
	"ein Pferd (viel Glück)", "eine Katze", "dein Haus", "einen Pokal", "einen Stern",
	"ein Monster", "deinen Namen", "eine Krone", "ein Auto", "einen Kaktus", "eine Ente",
]

const BELL_PROMPTS := [
	"eine Kirchenglocke", "eine Kuhglocke", "eine Schiffsglocke", "eine Glocke für den Turm",
	"die schiefste Glocke der Welt", "eine Glocke mit Taille", "eine Weihnachtsglocke",
]

const LINE_PROMPTS := [
	"einen Kanaldeckel mit Stadtwappen", "eine Ofenplatte", "ein Wappentier", "euer Firmenlogo",
	"einen Gullydeckel mit Gesicht", "ein Straßenschild", "ein Zahnrad",
]

## Pattern bench (Eisenhalle): the drawing becomes the mold line's series pattern.
@export var line_mode := false

## Profile bench (Glockengießerei): the pad draws bell silhouettes and the
## drawing goes to the nearest free bell pit instead of a mold.
@export var bell_mode := false

var _pad_layer: CanvasLayer
var _art: BenchArt


func _ready() -> void:
	add_to_group(&"interactable")
	# The bench top is solid (things can be set on it); the rest is look.
	StationKit.box_collider(self, Vector3(1.4, 0.08, 0.8), Transform3D(Basis(), Vector3(0, 0.9, 0)))
	_art = BenchArt.new()
	add_child(_art)
	_art.build()


func interact_point() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)


func hint(_player: Node) -> String:
	if line_mode:
		return "[F] Serienmuster fürs Formband zeichnen"
	return "[F] Glocke zeichnen (Profil)" if bell_mode else "[F] Modell zeichnen"


func interact(player: Node) -> void:
	_art.turn_vise()
	var p := player as Player
	var prompts: Array = BELL_PROMPTS if bell_mode else (LINE_PROMPTS if line_mode else PROMPTS)
	var prompt: String = "Zeichne: " + prompts[randi() % prompts.size()]
	# An open motif order sets the task: its template lies under the sheet.
	var motif := &""
	if not bell_mode and not line_mode:
		var order := OrderBoard.wanted_motif(get_tree())
		if not order.is_empty():
			motif = order.motif
			prompt = "Auftrag: Zeichne %s  (+%d $)" % [DrawingTemplates.MOTIFS[motif].name, order.reward]
	if not Network.is_online() or p.peer_id == multiplayer.get_unique_id():
		_open_pad(prompt, motif)
	else:
		_open_pad_remote.rpc_id(p.peer_id, prompt, motif)


@rpc("authority", "call_remote", "reliable")
func _open_pad_remote(prompt: String, motif: StringName) -> void:
	_open_pad(prompt, motif)


func _open_pad(prompt: String, motif := &"") -> void:
	if _pad_layer:
		return
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var me := world.local_player() if world else null
	if me:
		me.ui_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pad_layer = CanvasLayer.new()
	_pad_layer.layer = 10
	add_child(_pad_layer)
	var pad := DrawPad.new()
	pad.bell_mode = bell_mode
	pad.templates = not bell_mode
	pad.guide_motif = motif
	var pit := _nearest_pit(false)
	if pit:
		pad.bell_radius = pit.mouth_radius
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad_layer.add_child(pad)
	pad.finished.connect(func(drawing: Drawing): _close_pad(drawing.to_code() if drawing and not drawing.is_empty() else ""))
	pad.cancelled.connect(func(): _close_pad(""))
	pad.open(prompt)


func _close_pad(code: String) -> void:
	if _pad_layer:
		_pad_layer.queue_free()
		_pad_layer = null
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	var me := world.local_player() if world else null
	if me:
		me.ui_locked = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if code.is_empty():
		return
	if Network.is_sim_authority():
		submit(code)
	else:
		_submit_remote.rpc_id(1, code)


@rpc("any_peer", "call_remote", "reliable")
func _submit_remote(code: String) -> void:
	submit(code)


func _nearest_pit(free_only: bool) -> BellPit:
	var best: BellPit = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group(&"bell_pits"):
		var pit := node as BellPit
		var d := pit.global_position.distance_to(global_position)
		if d < best_d and (not free_only or pit.state == BellPit.State.EMPTY):
			best_d = d
			best = pit
	return best


## Places a drawing into the closest mold box with room (or, in bell mode,
## the closest free bell pit). Host only.
func submit(code: String) -> bool:
	if Drawing.from_code(code) == null:
		return false
	if line_mode:
		var world_l := get_tree().get_first_node_in_group(&"world") as GameWorld
		var line := get_tree().get_first_node_in_group(&"mold_lines") as MoldLine
		if line == null or not line.set_pattern(code):
			return false
		if world_l:
			world_l.popup_all(line.interact_point() + Vector3(0, 0.8, 0), "Neues Serienmuster!", Color("#fff8ec"))
		return true
	if bell_mode:
		var world_b := get_tree().get_first_node_in_group(&"world") as GameWorld
		var pit := _nearest_pit(true)
		if pit == null:
			if world_b:
				world_b.popup_all(interact_point() + Vector3(0, 0.6, 0), "Keine freie Gießgrube!", Color("#ff6b5a"))
			return false
		if not pit.add_profile(code):
			if world_b:
				world_b.popup_all(interact_point() + Vector3(0, 0.6, 0), "Das ist keine Glocke – Silhouette zeichnen!", Color("#ff6b5a"))
			return false
		if world_b:
			world_b.popup_all(pit.interact_point() + Vector3(0, 0.6, 0), "Schablone eingesetzt!", Color("#fff8ec"))
		return true
	var best: MoldBox = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group(&"molds"):
		var m := node as MoldBox
		var d := m.global_position.distance_to(global_position)
		if m.has_room() and d < best_d:
			best_d = d
			best = m
	var world := get_tree().get_first_node_in_group(&"world") as GameWorld
	if best == null:
		if world:
			world.popup_all(interact_point() + Vector3(0, 0.6, 0), "Kein freier Formkasten!", Color("#ff6b5a"))
		return false
	best.add_pattern(code)
	if world:
		world.popup_all(best.interact_point() + Vector3(0, 0.6, 0), "Modell eingesetzt!", Color("#fff8ec"))
	return true
