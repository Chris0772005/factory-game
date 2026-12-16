class_name PhoneUI
extends CanvasLayer
## The crew's phone (stage U20), [Tab] or the gamepad's Back button. Two apps: messages from the
## people of the quarter (Deals: what they want, what they pay, where and until when; answered with
## "Mach ich" or "Keine Zeit") and the crew's standing (Reputation: both ladders, rank, points to the
## next rank, what each rank brings, who writes from which rank). While it is open the worker stands
## still and the mouse is free; the world goes on (nobody waits for a player reading his phone).
## A new message shows a notice in the bottom right corner; unread ones stay counted there.
## Comparison picture (Modul W): Schedule I's phone (a big messenger screen with two answer buttons,
## the price picked out in green). Ours is a rugged works phone in the dark style of the HUD.

const W := 452.0
const H := 780.0
const BEZEL := Color("#1c1e21")
const SCREEN := Color("#0e1012")
const BUBBLE := Color("#22262a")
const MONEY := Color("#7ed67a")
const STATE_TEXT := {0: "NEU", 1: "LÄUFT", 2: "ERLEDIGT", 3: "GEPLATZT", 4: "ABGELEHNT", 5: "VERFALLEN"}

var is_open := false
var tab := 0
var _root: Control
var _phone: PanelContainer
var _clock: Label
var _day: Label
var _tabs: Array[Button] = []
var _list: VBoxContainer
var _scroll: ScrollContainer
var _notice: PanelContainer
var _notice_title: Label
var _notice_text: Label
var _notice_left := 0.0
var _unread := 0
var _locked: Player
var _tick := 0.0
var _slide: Tween
## The WANN line of each running card (offer id -> label), brought up to date every second without
## rebuilding the cards (a rebuilt button would lose the gamepad's focus and a click in progress).
var _when_labels := {}
var _rep_hooked := false


func _ready() -> void:
	layer = 30
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UITheme.get_theme()
	add_child(_root)
	_build_phone()
	_build_notice()
	var deals := get_parent() as Deals
	if deals:
		deals.changed.connect(_refresh)
		deals.message.connect(_on_message)
	_debug.call_deferred()


## Check pictures: `-- --phone` opens the messages, `--phone=rep` the standing.
func _debug() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--phone" or arg.begins_with("--phone="):
			await get_tree().create_timer(1.5).timeout
			tab = 1 if arg == "--phone=rep" else 0
			open()


# --- Building ---------------------------------------------------------------------------

func _label(size: int, color: Color, weight := 600) -> Label:
	var l := Label.new()
	l.add_theme_font_override(&"font", UITheme.font(weight))
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_constant_override(&"outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func _box(bg: Color, radius: int, margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.anti_aliasing_size = 0.8
	return sb


func _build_phone() -> void:
	_phone = PanelContainer.new()
	var bezel := _box(BEZEL, 40, 14)
	bezel.content_margin_top = 26
	bezel.content_margin_bottom = 44
	bezel.border_color = Color("#3b3f45")
	bezel.set_border_width_all(2)
	_phone.add_theme_stylebox_override(&"panel", bezel)
	_phone.custom_minimum_size = Vector2(W, H)
	_phone.size = Vector2(W, H)
	_phone.visible = false
	_root.add_child(_phone)
	var screen := PanelContainer.new()
	screen.add_theme_stylebox_override(&"panel", _box(SCREEN, 22, 0))
	_phone.add_child(screen)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 0)
	screen.add_child(col)
	# Status bar.
	var status := MarginContainer.new()
	for side in ["left", "right"]:
		status.add_theme_constant_override("margin_" + side, 22)
	status.add_theme_constant_override(&"margin_top", 12)
	status.add_theme_constant_override(&"margin_bottom", 6)
	col.add_child(status)
	var srow := HBoxContainer.new()
	status.add_child(srow)
	_clock = _label(17, UITheme.PAPER, 700)
	_clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srow.add_child(_clock)
	_day = _label(17, UITheme.MUTED, 600)
	srow.add_child(_day)
	# The two apps.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override(&"separation", 0)
	col.add_child(tabs)
	for i in 2:
		var b := Button.new()
		b.text = ["NACHRICHTEN", "RUF"][i]
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 52)
		b.add_theme_font_override(&"font", UITheme.font(700))
		b.add_theme_font_size_override(&"font_size", 20)
		b.pressed.connect(func() -> void:
			tab = i
			Sfx.play_ui(&"tick", -10.0)
			_refresh())
		tabs.add_child(b)
		_tabs.append(b)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.08)
	line.custom_minimum_size = Vector2(0, 1)
	col.add_child(line)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 16)
	_scroll.add_child(pad)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 14)
	pad.add_child(_list)
	var foot := _label(16, UITheme.MUTED, 600)
	foot.text = "[TAB] Handy weglegen"
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.custom_minimum_size = Vector2(0, 40)
	foot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	col.add_child(foot)


func _build_notice() -> void:
	_notice = PanelContainer.new()
	_notice.theme_type_variation = &"HudPill"
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.visible = false
	_root.add_child(_notice)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 2)
	_notice.add_child(col)
	_notice_title = _label(17, UITheme.ACCENT, 700)
	col.add_child(_notice_title)
	_notice_text = _label(21, UITheme.PAPER, 600)
	_notice_text.custom_minimum_size = Vector2(360, 0)
	_notice_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_notice_text)
	var key := _label(17, UITheme.MUTED, 700)
	key.text = "[TAB] Handy"
	col.add_child(key)


# --- Open, close, notices ------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"phone") and not event.is_echo():
		var was := is_open
		if is_open:
			close()
		else:
			open()
		# (Only a key that did something is used up: else Tab goes on to whatever else wants it.)
		if was != is_open:
			get_viewport().set_input_as_handled()
	elif is_open and (event.is_action_pressed(&"ui_cancel") or (event is InputEventKey and event.pressed
			and (event as InputEventKey).physical_keycode == KEY_ESCAPE)):
		close()
		get_viewport().set_input_as_handled()


func _world() -> GameWorld:
	return get_tree().get_first_node_in_group(&"world") as GameWorld


func open() -> void:
	if is_open or Transition.busy():
		return
	var world := _world()
	var me := world.local_player() if world else null
	if me and me.ui_locked:
		return
	is_open = true
	_unread = 0
	_locked = me
	if me:
		# A held [F] (digging, the bellows, pouring) ends here: with the phone up the release is not seen.
		if me.using:
			me._request(&"use_end")
		me.ui_locked = true
	# (Like the pause menu: the camera does not lean in on the station in front.)
	Juice.menu_open = true
	var rep := Reputation.of(get_tree())
	if rep and not _rep_hooked:
		_rep_hooked = true
		rep.changed.connect(_on_rep_changed)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	_phone.visible = true
	_notice.visible = false
	# (Below the task card in the top right corner.)
	var rest := Vector2(_root.size.x - HUD.SAFE.x - W - 120.0, maxf((_root.size.y - H) * 0.5, 176.0))
	_phone.position = rest + Vector2(0, 120)
	_phone.modulate.a = 0.0
	if _slide:
		_slide.kill()
	_slide = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.tween_property(_phone, ^"position", rest, 0.22)
	_slide.tween_property(_phone, ^"modulate:a", 1.0, 0.16)
	Sfx.play_ui(&"pop", -8.0)
	if Juice.using_gamepad and not _tabs.is_empty():
		_tabs[tab].grab_focus.call_deferred()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_phone.visible = false
	Juice.menu_open = false
	if is_instance_valid(_locked):
		_locked.ui_locked = false
	_locked = null
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.play_ui(&"tick", -10.0)


func _exit_tree() -> void:
	if is_open:
		Juice.menu_open = false
		if is_instance_valid(_locked):
			_locked.ui_locked = false


func _on_rep_changed() -> void:
	# (Standing changes often while digging: only the standing app shows it.)
	if is_open and tab == 1:
		_refresh()


func _on_message(o: Dictionary) -> void:
	var c: Dictionary = Deals.CONTACTS.get(o.who, {})
	if c.is_empty():
		return
	if not is_open:
		_unread += 1
	_notice_title.text = "NEUE NACHRICHT · %s" % String(c.name).to_upper()
	_notice_title.add_theme_color_override(&"font_color", Reputation.LADDERS[int(c.ladder)].color)
	var text := String(o.text)
	_notice_text.text = (text.substr(0, 70) + "…") if text.length() > 72 else text
	_notice_left = 7.0
	Sfx.play_ui(&"pop", -6.0)
	if not is_open:
		_notice.visible = true
		UITheme.pop_in(_notice, 0.0, Vector2(30, 0))
	_refresh()


func _process(delta: float) -> void:
	# The notice: the new message for a while, then only how many are unread.
	if not is_open:
		if _notice_left > 0.0:
			_notice_left -= delta
			if _notice_left <= 0.0:
				_notice_title.text = "HANDY · %d NEU" % _unread if _unread > 0 else ""
				_notice_text.text = "Nachrichten lesen"
				_notice.visible = _unread > 0
		_notice.position = Vector2(_root.size.x - HUD.SAFE.x - _notice.size.x, _root.size.y - HUD.SAFE.y - _notice.size.y - 150.0)
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		_update_status()
		var deals := get_parent() as Deals
		if deals:
			for id: int in _when_labels:
				var o := deals.find(id)
				var l := _when_labels[id] as Label
				if not o.is_empty() and is_instance_valid(l):
					l.text = _when(deals, o)


func _update_status() -> void:
	var clock := TownClock.of(get_tree())
	_clock.text = TownClock.clock_text(clock.hour) if clock else "--:--"
	_day.text = "TAG %d" % clock.day if clock else ""


# --- Content --------------------------------------------------------------------------------

func _refresh() -> void:
	if not is_open:
		return
	_update_status()
	for i in _tabs.size():
		var on := i == tab
		_tabs[i].add_theme_color_override(&"font_color", UITheme.ACCENT if on else UITheme.MUTED)
		_tabs[i].add_theme_color_override(&"font_hover_color", UITheme.ACCENT if on else UITheme.PAPER)
		_tabs[i].add_theme_stylebox_override(&"normal", _tab_box(on))
		_tabs[i].add_theme_stylebox_override(&"hover", _tab_box(on))
		_tabs[i].add_theme_stylebox_override(&"pressed", _tab_box(on))
	var scroll := _scroll.scroll_vertical
	# Where the focus was (a gamepad on an answer button): found again after the rebuild.
	var focus := get_viewport().gui_get_focus_owner()
	var focus_meta: Variant = focus.get_meta(&"answer") if focus and focus.has_meta(&"answer") else null
	_when_labels.clear()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if tab == 0:
		_messages()
	else:
		_standing()
	_scroll.set_deferred(&"scroll_vertical", scroll)
	if focus_meta != null:
		for b in _list.find_children("*", "Button", true, false):
			if b.get_meta(&"answer", null) == focus_meta:
				(b as Button).grab_focus.call_deferred()
				break
	elif Juice.using_gamepad:
		_tabs[tab].grab_focus.call_deferred()


static func _tab_box(on: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = UITheme.ACCENT
	sb.border_width_bottom = 3 if on else 0
	return sb


func _messages() -> void:
	var deals := get_parent() as Deals
	if deals == null or deals.offers.is_empty():
		var empty := _label(20, UITheme.MUTED, 600)
		empty.text = "Noch keine Nachrichten.\n\nWer im Viertel etwas braucht, schreibt dir hier. Mit mehr Ruf schreiben dir mehr Leute."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(empty)
		return
	# Running deals first, then new messages, then what is finished; newest first within each.
	var shown := deals.offers.duplicate()
	shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka := _order(int(a.state))
		var kb := _order(int(b.state))
		return ka < kb if ka != kb else int(a.id) > int(b.id))
	for o: Dictionary in shown:
		_list.add_child(_message_card(deals, o))


static func _order(state: int) -> int:
	return 0 if state == Deals.State.ACTIVE else (1 if state == Deals.State.OFFER else 2)


func _message_card(deals: Deals, o: Dictionary) -> Control:
	var c: Dictionary = Deals.CONTACTS.get(o.who, {})
	var color: Color = Reputation.LADDERS[int(c.get("ladder", 0))].color
	var state := int(o.state)
	var live := state <= Deals.State.ACTIVE
	var card := VBoxContainer.new()
	card.add_theme_constant_override(&"separation", 8)
	card.modulate.a = 1.0 if live else 0.55
	# Who, and how it stands.
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 10)
	card.add_child(head)
	var avatar := PanelContainer.new()
	avatar.add_theme_stylebox_override(&"panel", _box(color.darkened(0.35), 18, 0))
	avatar.custom_minimum_size = Vector2(36, 36)
	var initial := _label(19, UITheme.PAPER, 800)
	initial.text = String(c.get("name", "?")).replace("Oma ", "").left(1)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(initial)
	head.add_child(avatar)
	var who := _label(22, UITheme.PAPER, 700)
	who.text = String(c.get("name", "?"))
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(who)
	var chip := _label(15, color if state <= Deals.State.ACTIVE else (UITheme.GOOD if state == Deals.State.DONE else UITheme.MUTED), 700)
	chip.text = STATE_TEXT.get(state, "")
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(chip)
	# What they wrote.
	var bubble := PanelContainer.new()
	var bb := _box(BUBBLE, 14, 14)
	bb.corner_radius_top_left = 3
	bubble.add_theme_stylebox_override(&"panel", bb)
	card.add_child(bubble)
	var text := _label(20, UITheme.PAPER, 500)
	text.text = String(o.text)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.add_child(text)
	# The facts.
	var facts := GridContainer.new()
	facts.columns = 2
	facts.add_theme_constant_override(&"h_separation", 12)
	facts.add_theme_constant_override(&"v_separation", 3)
	card.add_child(facts)
	_fact(facts, "WILL", "%s%s" % [Deals.goods_text(o.kind, int(o.count)),
		(" · %d/%d da" % [int(o.done), int(o.count)]) if state == Deals.State.ACTIVE and int(o.done) > 0 else ""], UITheme.PAPER)
	_fact(facts, "ZAHLT", "%d $" % int(o.pay), MONEY)
	_fact(facts, "WO", String(Deals.SPOTS.get(o.spot, {}).get("name", "?")), UITheme.PAPER)
	if live:
		_when_labels[int(o.id)] = _fact(facts, "WANN", _when(deals, o), UITheme.ACCENT if state == Deals.State.ACTIVE else UITheme.PAPER)
	var town := bool(Deals.SPOTS.get(o.spot, {}).get("town", false))
	if town and live:
		_fact(facts, "WIE", "In den Kofferraum legen, durch die Schranke fahren", UITheme.PAPER)
	if int(c.get("ladder", 0)) == Reputation.STREET and live:
		_fact(facts, "RISIKO", "Kontrolle an der Brücke (1 von 5)" if town else "Streife darf es nicht sehen", UITheme.BAD)
	if state == Deals.State.OFFER:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		card.add_child(row)
		row.add_child(_answer_button("Mach ich", true, int(o.id), deals))
		row.add_child(_answer_button("Keine Zeit", false, int(o.id), deals))
	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.06)
	sep.custom_minimum_size = Vector2(0, 1)
	card.add_child(sep)
	return card


func _fact(grid: GridContainer, key: String, value: String, color: Color) -> Label:
	var k := _label(15, UITheme.MUTED, 700)
	k.text = key
	k.custom_minimum_size = Vector2(64, 0)
	grid.add_child(k)
	var v := _label(18, color, 600)
	v.text = value
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.custom_minimum_size = Vector2(300, 0)
	grid.add_child(v)
	return v


## "bis 22:00 · noch 1:20 h", "nachts 21–5 Uhr · bis 5:00".
func _when(deals: Deals, o: Dictionary) -> String:
	var until := float(o.until)
	var left := maxf(0.0, until - deals.now())
	var at := fposmod(until, 24.0)
	var rest := "noch %d:%02d h" % [int(left), int(fposmod(left, 1.0) * 60.0) / 10 * 10]
	if int(o.state) == Deals.State.OFFER:
		return "%sAntwort bis %s · %s" % ["nachts · " if bool(o.night) else "", TownClock.clock_text(at), rest]
	if bool(o.night):
		return "nachts %d–%d Uhr · bis %s · %s" % [int(TownClock.NIGHT_FROM), int(TownClock.NIGHT_UNTIL), TownClock.clock_text(at), rest]
	return "bis %s · %s" % [TownClock.clock_text(at), rest]


func _answer_button(text: String, yes: bool, id: int, deals: Deals) -> Button:
	var b := Button.new()
	b.text = text
	b.set_meta(&"answer", [id, yes])
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_override(&"font", UITheme.font(700))
	b.add_theme_font_size_override(&"font_size", 19)
	var fill := _box(UITheme.ACCENT if yes else Color(1, 1, 1, 0.08), 4, 8)
	var hover := _box(UITheme.ACCENT.lightened(0.15) if yes else Color(1, 1, 1, 0.16), 4, 8)
	b.add_theme_stylebox_override(&"normal", fill)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", hover)
	b.add_theme_stylebox_override(&"focus", UITheme._focus_ring())
	b.add_theme_color_override(&"font_color", UITheme.INK if yes else UITheme.PAPER)
	b.add_theme_color_override(&"font_hover_color", UITheme.INK if yes else UITheme.PAPER)
	b.add_theme_color_override(&"font_pressed_color", UITheme.INK if yes else UITheme.PAPER)
	b.pressed.connect(func() -> void:
		Sfx.play_ui(&"pop" if yes else &"tick", -8.0)
		deals.answer(id, yes))
	return b


func _standing() -> void:
	var rep := Reputation.of(get_tree())
	if rep == null:
		return
	for ladder in 2:
		_list.add_child(_ladder_card(rep, ladder))
	var title := _label(15, UITheme.MUTED, 700)
	title.text = "KONTAKTE"
	_list.add_child(title)
	for id: StringName in Deals.CONTACTS:
		var c: Dictionary = Deals.CONTACTS[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		var dot := ColorRect.new()
		dot.color = Reputation.LADDERS[int(c.ladder)].color
		dot.custom_minimum_size = Vector2(4, 0)
		row.add_child(dot)
		var name_l := _label(19, UITheme.PAPER, 600)
		name_l.text = String(c.name)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_l)
		var open := rep.rank(int(c.ladder)) >= int(c.rank)
		# Customers in town (stage U26) write only once the crew has a car.
		var car := OwnCar.of(get_tree())
		var carless := bool(c.get("car", false)) and (car == null or not car.owned())
		var state := _label(17, UITheme.GOOD if open and not carless else UITheme.MUTED, 600)
		if open and carless:
			state.text = "schreibt, sobald ihr ein Auto habt"
		else:
			state.text = "schreibt dir" if open else "ab Rang %d %s" % [int(c.rank) + 1, Reputation.LADDERS[int(c.ladder)].name]
		row.add_child(state)
		_list.add_child(row)


func _ladder_card(rep: Reputation, ladder: int) -> Control:
	var info: Dictionary = Reputation.LADDERS[ladder]
	var ranks: Array = info.ranks
	var r := rep.rank(ladder)
	var card := PanelContainer.new()
	var box := _box(BUBBLE, 6, 16)
	box.border_color = info.color
	box.border_width_left = 3
	card.add_theme_stylebox_override(&"panel", box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 6)
	card.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var name_l := _label(16, info.color, 700)
	name_l.text = String(info.name).to_upper()
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_l)
	var of_l := _label(16, UITheme.MUTED, 600)
	of_l.text = "RANG %d VON %d" % [r + 1, ranks.size()]
	top.add_child(of_l)
	var rank_l := _label(30, UITheme.PAPER, 700)
	rank_l.text = String(ranks[r].name)
	col.add_child(rank_l)
	var prog := rep.progress(ladder)
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.1)
	track.custom_minimum_size = Vector2(0, 8)
	col.add_child(track)
	var bar := ColorRect.new()
	bar.color = info.color
	var k := 1.0 if float(prog[1]) < 0.0 else clampf(float(prog[0]) / float(prog[1]), 0.0, 1.0)
	bar.anchor_right = k
	bar.anchor_bottom = 1.0
	track.add_child(bar)
	var pts := _label(16, UITheme.MUTED, 600)
	pts.text = "Höchster Rang · %d Ruf" % roundi(rep.points[ladder]) if float(prog[1]) < 0.0 \
		else "%d / %d Ruf bis zum nächsten Rang" % [floori(float(prog[0])), roundi(float(prog[1]))]
	col.add_child(pts)
	var now_l := _label(17, UITheme.PAPER, 600)
	now_l.text = "Jetzt: %s" % ranks[r].perk
	now_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(now_l)
	if r + 1 < ranks.size():
		var next_l := _label(17, UITheme.MUTED, 600)
		next_l.text = "Danach: %s · %s" % [ranks[r + 1].name, ranks[r + 1].perk]
		next_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(next_l)
	var how := _label(15, UITheme.MUTED, 500)
	how.text = "Ruf gibt es für Wühlen, Verkaufen beim Scrap Dealer, Gussstücke, Post, Missionen und Nebenjobs." if ladder == Reputation.TRADE \
		else "Ruf gibt es für heiße Ware beim Pawn Shop, Waffen, Entkommen, Missionen unter der Hand und Deals."
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(how)
	return card
