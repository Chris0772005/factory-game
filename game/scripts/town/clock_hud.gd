class_name ClockHud
extends CanvasLayer
## The time of day at the top of the screen (stage U17): one dark pill with a sun or a moon, "TAG 3 ·
## 21:40" and under it what the hour means for the crew (the shops' hours, the night price). When
## night falls and when the shops open again a banner says so once.
## Comparison pictures: Supermarket Simulator and Thief Simulator 2 (day and time in one small pill).

const NIGHT_COLOR := Color("#8fb4ff")

var _pill: PanelContainer
var _face: Control
var _time: Label
var _note: Label
var _shown := ""
var _night := false


func _ready() -> void:
	layer = 2
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.get_theme()
	add_child(root)
	_pill = PanelContainer.new()
	_pill.theme_type_variation = &"HudPill"
	_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pill.position.y = HUD.SAFE.y
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	_pill.add_child(row)
	_face = Control.new()
	_face.custom_minimum_size = Vector2(30, 30)
	_face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(_draw_face)
	row.add_child(_face)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", -2)
	row.add_child(col)
	_time = Label.new()
	_time.add_theme_font_override(&"font", UITheme.font(700))
	_time.add_theme_font_size_override(&"font_size", 26)
	_time.add_theme_color_override(&"font_color", UITheme.PAPER)
	col.add_child(_time)
	_note = Label.new()
	_note.add_theme_font_size_override(&"font_size", 17)
	col.add_child(_note)
	var clock := get_parent() as TownClock
	if clock:
		clock.night_changed.connect(_on_night)
		clock.struck.connect(_on_struck)
	_show()


func _process(_delta: float) -> void:
	_show()


func _show() -> void:
	var clock := get_parent() as TownClock
	if clock == null:
		return
	var text := clock.label().to_upper()
	if text == _shown:
		return
	_shown = text
	_time.text = text
	var note := note_at(clock.hour)
	_note.text = note[0]
	_note.add_theme_color_override(&"font_color", note[1])
	var night := TownSky.lamps_on(clock.hour)
	if night != _night:
		_night = night
		_face.queue_redraw()


## What the hour `hour` means for the crew: [words, colour].
static func note_at(hour: float) -> Array:
	var shops: Array = TownClock.HOURS[&"shops"]
	if TownClock.between(hour, TownClock.NIGHT_FROM, TownClock.NIGHT_UNTIL):
		return ["Nacht · Pawn Shop zahlt die Hälfte mehr", NIGHT_COLOR]
	if not TownClock.between(hour, float(shops[0]), float(shops[1])):
		return ["Läden zu bis %s" % TownClock.hour_text(float(shops[0])), UITheme.BAD]
	if hour >= float(shops[1]) - 1.0:
		return ["Läden schließen um %s" % TownClock.hour_text(float(shops[1])), UITheme.ACCENT]
	return ["Läden offen bis %s" % TownClock.hour_text(float(shops[1])), Color(UITheme.PAPER, 0.7)]


## A sun by day, a sickle moon once the lamps are on.
func _draw_face() -> void:
	var mid := _face.size * 0.5
	if _night:
		_face.draw_circle(mid, 11.0, NIGHT_COLOR)
		_face.draw_circle(mid + Vector2(5.5, -3.5), 9.5, UITheme.INK)
		return
	_face.draw_circle(mid, 7.5, UITheme.ACCENT)
	for i in 8:
		var dir := Vector2.RIGHT.rotated(TAU * i / 8.0)
		_face.draw_line(mid + dir * 10.5, mid + dir * 14.5, UITheme.ACCENT, 2.5, true)


func _on_night(night: bool) -> void:
	if night:
		HUD.banner("NACHT", NIGHT_COLOR, "Läden zu · Pawn Shop zahlt die Hälfte mehr · mehr Polizei unterwegs")


func _on_struck(hour: int) -> void:
	var clock := get_parent() as TownClock
	var shops: Array = TownClock.HOURS[&"shops"]
	if clock and hour == int(shops[0]):
		HUD.banner("TAG %d" % clock.day, UITheme.ACCENT, "Die Läden sind wieder offen")
