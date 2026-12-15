extends CanvasLayer
## Game menu: one floating card with tabs for STATUS / ITEMS / EQUIP / ARMS /
## SKILLS / MAGIC / QUESTS / PARTY / SAVE / CONFIG, styled with UIStyle.
## Toggle with ESC / Tab (gamepad Start) or the floating menu button.
## Pauses the game while open.

const GOLD := Color(0.95, 0.78, 0.38)
const PORTRAIT := preload("res://src/ui/portrait.gd")
const TABS := ["STATUS", "ITEMS", "EQUIP", "ARMS", "SKILLS", "MAGIC", "QUESTS", "PARTY", "SAVE", "CONFIG"]

var _menu_root: Control
var _card: PanelContainer
var _gold_label: Label
var _wide := true  # card wide enough for side-by-side detail panels
var _menu_btn: ActionButton
var _open := false
var _tab_index := 0
var _tab_btns: Array[Button] = []
var _pages: Array[Control] = []
var _page_scroll: ScrollContainer
# Sidebar refs.
var _side_level: Label
var _side_hp_fill: Control
var _side_hp_label: Label
var _side_xp_fill: Control
var _side_xp_label: Label
# Page refs.
var _stat_values := {}
var _party_list: VBoxContainer
var _magic_list: VBoxContainer
var _items_list: VBoxContainer
var _selected_item := ""
var _arms_list: VBoxContainer
var _selected_weapon := 0
var _scrap_armed := 0
var _camera_btn: Button
var _skills_list: VBoxContainer
var _quest_list: VBoxContainer
var _save_status: Label
var _music_btn: Button
var _sfx_btn: Button
var _erase_btn: Button
var _erase_armed := false
var _slot_btns: Array[Button] = []
var _slot_note: Label
var _slot_cards: Array[PanelContainer] = []
var _save_slot_value: Label
# The slot a second tap would write over, or 0 when nothing is armed.
var _slot_armed := 0
var _quit_btn: Button
var _quit_armed := false

func _ready() -> void:
	add_to_group("char_menu")
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_menu()
	_build_button() # last: stays above the menu so it can close it

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu") or (_open and event.is_action_pressed("ui_cancel")):
		toggle()
		get_viewport().set_input_as_handled()
	elif _open and (event.is_action_pressed("ui_page_up") or _shoulder(event, JOY_BUTTON_LEFT_SHOULDER)):
		_step_tab(-1)
		get_viewport().set_input_as_handled()
	elif _open and (event.is_action_pressed("ui_page_down") or _shoulder(event, JOY_BUTTON_RIGHT_SHOULDER)):
		_step_tab(1)
		get_viewport().set_input_as_handled()

static func _shoulder(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == button

## LB / RB (or Page Up / Down) flip through the tabs.
func _step_tab(dir: int) -> void:
	_select_tab(wrapi(_tab_index + dir, 0, _tab_btns.size()))
	AudioMan.play("click")
	UIFocus.focus_first(_menu_root, _tab_btns[_tab_index])

## A page that rebuilds its list frees the button that held focus; hand
## it back to the tab so the d-pad never goes dead.
func _process(_delta: float) -> void:
	if _open and not UIFocus.has_focus_inside(_menu_root) and _tab_index < _tab_btns.size():
		_tab_btns[_tab_index].grab_focus()

## A conversation or the shop owns the screen; the menu waits its turn.
func _blocked_by_panel() -> bool:
	var dialogue := get_tree().get_first_node_in_group("dialogue_ui")
	if dialogue != null and dialogue.has_method("is_dialogue_open") and dialogue.is_dialogue_open():
		return true
	var shop := get_tree().get_first_node_in_group("shop_ui")
	return shop != null and shop.has_method("is_shop_open") and shop.is_shop_open()

func toggle() -> void:
	if not _open:
		# Never open over the title screen or a story scene.
		var mm := get_tree().get_first_node_in_group("main_menu")
		if mm != null and mm.has_method("is_open") and mm.is_open():
			return
		if mm != null and mm.has_method("is_story_showing") and mm.is_story_showing():
			return
		if _blocked_by_panel():
			return
	_open = not _open
	AudioMan.play("click")
	if _open:
		_refresh()
		_select_tab(0)
		_menu_root.visible = true
		# The card has its own close button; the corner one steps aside.
		_menu_btn.visible = false
		_layout_card()
		_update_pause()
		_menu_root.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_menu_root, "modulate:a", 1.0, 0.2)
		UIFocus.focus_first(_menu_root, _tab_btns[0])
	else:
		UIFocus.release(_menu_root)
		_menu_root.visible = false
		_menu_btn.visible = true
		_update_pause()

## Returns true if the menu is currently open.
func is_menu_open() -> bool:
	return _open

## Update the pause state: paused if menu, dialogue, or shop is open.
func _update_pause() -> void:
	var paused := _open
	var dialogue := get_tree().get_first_node_in_group("dialogue_ui")
	if dialogue != null and dialogue.has_method("is_dialogue_open") and dialogue.is_dialogue_open():
		paused = true
	var shop := get_tree().get_first_node_in_group("shop_ui")
	if shop != null and shop.has_method("is_shop_open") and shop.is_shop_open():
		paused = true
	get_tree().paused = paused

# ---------------------------------------------------------------- build

func _build_button() -> void:
	_menu_btn = ActionButton.new()
	_menu_btn.icon = "menu"
	_menu_btn.ring_color = GOLD
	_menu_btn.anchor_left = 1.0
	_menu_btn.anchor_top = 0.0
	_menu_btn.anchor_right = 1.0
	_menu_btn.anchor_bottom = 0.0
	_menu_btn.offset_left = -68
	_menu_btn.offset_top = 12
	_menu_btn.offset_right = -12
	_menu_btn.offset_bottom = 68
	_menu_btn.triggered.connect(toggle)
	add_child(_menu_btn)

func _build_menu() -> void:
	_menu_root = Control.new()
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.visible = false
	add_child(_menu_root)

	# The world stays faintly visible behind a deep dim.
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.035, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(bg)

	# One floating card holds everything; it follows the screen size.
	_card = PanelContainer.new()
	var cs := UIStyle.panel()
	cs.content_margin_left = 22
	cs.content_margin_right = 22
	cs.content_margin_top = 18
	cs.content_margin_bottom = 14
	_card.add_theme_stylebox_override("panel", cs)
	_menu_root.add_child(_card)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_card.add_child(vbox)

	# ---- header: portrait, name and level, HP / XP, gold, close
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 16)
	vbox.add_child(hh)
	var portrait := PORTRAIT.new()
	portrait.portrait_size = 72.0
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(portrait)
	var hinfo := VBoxContainer.new()
	hinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hinfo.alignment = BoxContainer.ALIGNMENT_CENTER
	hinfo.add_theme_constant_override("separation", 8)
	hh.add_child(hinfo)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	hinfo.add_child(title_row)
	var nm := UIStyle.label("Shadow Ninja", 22, UIStyle.TEXT)
	title_row.add_child(nm)
	var lv_chip := PanelContainer.new()
	lv_chip.add_theme_stylebox_override("panel", UIStyle.chip(UIStyle.GOLD))
	lv_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(lv_chip)
	_side_level = UIStyle.label("Lv 1", 15, UIStyle.GOLD)
	lv_chip.add_child(_side_level)
	var bars := HBoxContainer.new()
	bars.add_theme_constant_override("separation", 18)
	hinfo.add_child(bars)
	var hp_col := _meter(bars, "HP", Color(0.36, 0.84, 0.48))
	_side_hp_label = hp_col[0]
	_side_hp_fill = hp_col[1]
	var xp_col := _meter(bars, "XP", Color(0.62, 0.45, 1.0))
	_side_xp_label = xp_col[0]
	_side_xp_fill = xp_col[1]
	var gold_chip := PanelContainer.new()
	gold_chip.add_theme_stylebox_override("panel", UIStyle.chip(UIStyle.GOLD))
	gold_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(gold_chip)
	_gold_label = UIStyle.label("0 G", 17, UIStyle.GOLD)
	gold_chip.add_child(_gold_label)
	var close_btn := UIStyle.close_button()
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(toggle)
	hh.add_child(close_btn)

	# ---- tabs: a pill track that scrolls sideways when it runs out of room
	var track := PanelContainer.new()
	var ts := UIStyle.box(Color(1, 1, 1, 0.035), 26, Color(1, 1, 1, 0.06), 1, 5)
	track.add_theme_stylebox_override("panel", ts)
	vbox.add_child(track)
	var tab_scroll := ScrollContainer.new()
	tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	tab_scroll.follow_focus = true
	track.add_child(tab_scroll)
	TouchScroll.attach(tab_scroll, true)
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 4)
	tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_scroll.add_child(tab_bar)
	for i in TABS.size():
		var b := _make_tab(TABS[i])
		b.pressed.connect(_select_tab.bind(i))
		tab_bar.add_child(b)
		_tab_btns.append(b)
	tab_scroll.resized.connect(func() -> void:
		tab_bar.custom_minimum_size.x = tab_scroll.size.x)

	# ---- content: scrolls inside the card; focus drags the scroll along.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	_page_scroll = scroll
	# No mouse is emulated from touch, so fingers need their own scrolling.
	TouchScroll.attach(scroll)
	var content := MarginContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("margin_left", 2)
	content.add_theme_constant_override("margin_right", 12)
	content.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(content)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(pages)
	_pages = [
		_build_status_page(),
		_build_items_page(),
		_build_equip_page(),
		_build_arms_page(),
		_build_skills_page(),
		_build_magic_page(),
		_build_quest_page(),
		_build_party_page(),
		_build_save_page(),
		_build_config_page(),
	]
	for p in _pages:
		pages.add_child(p)
	get_viewport().size_changed.connect(_layout_card)
	_layout_card()

## The card fills a phone and stays a comfortable size on a big screen.
func _layout_card() -> void:
	if _card == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var m := 12.0 if vp.x < 900.0 else 24.0
	var max_h := 860.0 if vp.x >= vp.y else 4000.0
	var sz := Vector2(minf(vp.x - m * 2.0, 1180.0), minf(vp.y - m * 2.0, max_h))
	_card.position = (vp - sz) * 0.5
	_card.size = sz
	_wide = sz.x >= 860.0

# ---------------------------------------------------------------- widgets

func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## A labelled meter for the header: name and numbers above a rounded bar.
## Returns [value label, fill].
func _meter(parent: Control, title: String, color: Color) -> Array:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	parent.add_child(col)
	var row := HBoxContainer.new()
	col.add_child(row)
	var t := UIStyle.label(title, 15, UIStyle.MUTED)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	var v := UIStyle.label("", 15, UIStyle.TEXT)
	row.add_child(v)
	return [v, _bar(col, color)]

## Rounded bar; returns the fill. Caller sets fill.anchor_right 0..1.
func _bar(parent: Control, color: Color) -> Control:
	var wrap := Panel.new()
	wrap.custom_minimum_size = Vector2(0, 8)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_theme_stylebox_override("panel", UIStyle.box(Color(1, 1, 1, 0.08), 4, Color(), 0, 0))
	parent.add_child(wrap)
	var fill := Panel.new()
	fill.add_theme_stylebox_override("panel", UIStyle.box(color, 4, Color(), 0, 0))
	fill.anchor_right = 0.0
	fill.anchor_bottom = 1.0
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(fill)
	return fill

func _make_tab(text: String) -> Button:
	var b := Button.new()
	b.text = text.capitalize()
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_ALL
	_style_tab(b, false)
	return b

## Segmented-control tabs: the open tab is a filled gold pill, the rest
## are quiet text that light up on hover; focus gets the shared ring.
func _style_tab(b: Button, selected: bool) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var bg := UIStyle.GOLD if selected \
			else Color(1, 1, 1, 0.07) if state == "hover" or state == "hover_pressed" \
			else Color(0, 0, 0, 0)
		var sb := UIStyle.box(bg, 22, Color(0, 0, 0, 0), 0, 10)
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", UIStyle.focus_ring(22))
	var fg := Color(0.08, 0.08, 0.10) if selected else UIStyle.MUTED
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_focus_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_hover_color", fg if selected else UIStyle.TEXT)

func _page() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.visible = false
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v

## Page title with a muted line under it.
func _header(text: String, sub := "") -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := UIStyle.label(text.capitalize(), 26, UIStyle.TEXT)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(h)
	if sub != "":
		var s := _body(sub, 15, UIStyle.MUTED)
		v.add_child(s)
	return v

## A rounded surface card; add content to the returned container's child.
func _card_box(hi := false, pad := 16) -> PanelContainer:
	var c := PanelContainer.new()
	var st := UIStyle.box(UIStyle.SURFACE_HI if hi else UIStyle.SURFACE, 16,
		Color(1, 1, 1, 0.07), 1, pad)
	c.add_theme_stylebox_override("panel", st)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## Small section label above a group of cards.
func _eyebrow(text: String, color := UIStyle.GOLD) -> Label:
	var l := UIStyle.label(text.to_upper(), 13, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l

## A tinted chip with short text (DONE, ACTIVE, KO ...).
func _chip(text: String, color: Color) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", UIStyle.chip(color))
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.add_child(UIStyle.label(text, 14, color))
	return c

func _body(text: String, size := 18, color := UIStyle.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

## A card row: muted key on the left, value on the right. The value label
## is kept in the "value_label" meta; extra widgets go in "box".
func _row(key: String, value: String) -> PanelContainer:
	var card := _card_box(false, 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var k := UIStyle.label(key, 15, UIStyle.MUTED)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	k.custom_minimum_size = Vector2(130, 0)
	k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(k)
	var v := _body(value, 18, UIStyle.TEXT)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(v)
	card.set_meta("value_label", v)
	card.set_meta("box", row)
	return card

## The card every tab is built from, in the Status tab's look: a small
## coloured dot and caps label, a big value, an optional muted line under
## it and an optional control on the right. "value_label", "sub_label"
## and "col" (the text column, for extra rows) are kept as metas.
func _stat_card(label: String, value: String, accent: Color, sub := "",
		side: Control = null, value_size := 26, hi := false) -> PanelContainer:
	var card := _card_box(hi, 16)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_stylebox_override("panel", UIStyle.box(accent, 4, Color(0, 0, 0, 0), 0, 0))
	head.add_child(dot)
	var lab := UIStyle.label(label.to_upper(), 15, UIStyle.MUTED)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(lab)
	card.set_meta("head", head)
	var val := _body(value, value_size, UIStyle.TEXT)
	col.add_child(val)
	var sub_l := _body(sub, 15, UIStyle.MUTED)
	sub_l.visible = sub != ""
	col.add_child(sub_l)
	if side != null:
		side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(side)
	card.set_meta("value_label", val)
	card.set_meta("sub_label", sub_l)
	card.set_meta("col", col)
	card.set_meta("row", row)
	return card

## The Status tab's grid: cards side by side, as many as fit, each at
## least `min_w` wide and all stretched to fill the row.
func _card_grid(parent: Control) -> HFlowContainer:
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(grid)
	return grid

func _grid_add(grid: Container, card: Control, min_w := 280.0) -> Control:
	card.custom_minimum_size.x = min_w
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(card)
	return card

## A coloured change: green when the change helps, red when it hurts,
## muted when nothing moves. `fmt` formats the size of the change.
func _delta_chip(diff: float, fmt := "%d", good_up := true) -> PanelContainer:
	if roundf(absf(diff)) < 1.0:
		return _chip("same", UIStyle.MUTED)
	var better := (diff > 0.0) == good_up
	var col := UIStyle.GREEN.lightened(0.15) if better else UIStyle.RED.lightened(0.2)
	return _chip(("+" if diff > 0.0 else "−") + (fmt % absf(diff)), col)

## Before-and-after for a swap, as one card in the Status look: a row
## per stat it would change (dot, caps label, now -> after, a green or
## red change). now / then come from player.stats_with(). Rows that do
## not move are left out, but attack is always shown.
func _compare_cards(parent: Control, now: Dictionary, then: Dictionary,
		title := "If you equip this") -> void:
	var card := _card_box(false, 14)
	parent.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	v.add_child(_eyebrow(title, UIStyle.GOLD))
	var rows := [
		["atk", "Attack", UIStyle.AMBER, ""],
		["hp", "Max HP", Color(0.36, 0.84, 0.48), ""],
		["crit", "Crit", UIStyle.RED, "%"],
		["crit_dmg", "Crit dmg", UIStyle.RED.lightened(0.2), "%"],
		["xp", "XP bonus", UIStyle.BLUE, "%"],
	]
	for r in rows:
		var key := String(r[0])
		var a := float(now.get(key, 0.0))
		var b := float(then.get(key, 0.0))
		if key != "atk" and absf(b - a) < 0.5:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.add_theme_stylebox_override("panel", UIStyle.box(r[2], 4, Color(0, 0, 0, 0), 0, 0))
		row.add_child(dot)
		var lab := UIStyle.label(String(r[1]).to_upper(), 14, UIStyle.MUTED)
		lab.custom_minimum_size = Vector2(76, 0)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(lab)
		var val := UIStyle.label("%d%s  »  %d%s" % [roundf(a), r[3], roundf(b), r[3]], 18, UIStyle.TEXT)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(val)
		row.add_child(_delta_chip(b - a))

## Pill buttons: colour says what they do. Gold is the main action.
func _big_button(text: String, color := Color(0.80, 0.62, 0.26)) -> Button:
	var b := Button.new()
	b.text = text
	UIStyle.pill(b, color, 17, 200, 48)
	return b

func _ghost_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	UIStyle.ghost(b, 17, 140, 48)
	return b

## A settings toggle pill: green when on, quiet grey when off.
func _set_toggle(b: Button, on: bool, text := "") -> void:
	b.text = text if text != "" else ("ON" if on else "OFF")
	UIStyle.pill(b, UIStyle.GREEN if on else UIStyle.GREY, 16, 120, 44)

## A settings line: label and hint on the left, control on the right.
func _setting_row(title: String, hint: String, ctrl: Control) -> PanelContainer:
	var card := _card_box(false, 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var t := VBoxContainer.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_constant_override("separation", 2)
	row.add_child(t)
	t.add_child(_body(title, 18, UIStyle.TEXT))
	if hint != "":
		t.add_child(_body(hint, 15, UIStyle.MUTED))
	ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ctrl)
	return card

# ---------------------------------------------------------------- pages

func _build_status_page() -> Control:
	var v := _page()
	v.add_child(_header("STATUS", "Your hero at a glance."))
	var grid := _card_grid(v)
	var accents := {"HEALTH": Color(0.36, 0.84, 0.48), "MANA": UIStyle.BLUE, "ATTACK": UIStyle.AMBER,
		"KILLS": UIStyle.RED, "DEATHS": UIStyle.GREY.lightened(0.4), "TIME PLAYED": UIStyle.GOLD}
	for key in ["HEALTH", "MANA", "ATTACK", "KILLS", "DEATHS", "TIME PLAYED"]:
		var tile := _stat_card(key, "—", accents[key], "", null, 28)
		_grid_add(grid, tile, 280)
		_stat_values[key] = tile.get_meta("value_label")
	return v

func _build_items_page() -> Control:
	var v := _page()
	v.add_child(_header("ITEMS", "Your pack. Charms show what wearing them would change."))
	_items_list = VBoxContainer.new()
	_items_list.add_theme_constant_override("separation", 12)
	_items_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_items_list)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_signal("items_changed"):
		player.items_changed.connect(_on_items_changed)
	return v

## Grid beside the detail card on a wide screen, above it on a phone.
func _split(parent: Control) -> Array:
	var box: BoxContainer = HBoxContainer.new() if _wide else VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(flow)
	var detail := _card_box(true, 18)
	if _wide:
		detail.custom_minimum_size = Vector2(360, 0)
		detail.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.add_child(detail)
	return [flow, detail]

## The detail card's top: big badge, name and a subtitle.
func _detail_head(parent: Control, letter: String, col: Color, title: String, sub: String,
		title_col := UIStyle.TEXT) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	parent.add_child(head)
	head.add_child(UIStyle.badge(letter, col, 60.0))
	var t := VBoxContainer.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_theme_constant_override("separation", 2)
	head.add_child(t)
	t.add_child(_body(title, 21, title_col))
	if sub != "":
		t.add_child(_body(sub, 15, UIStyle.MUTED))

func _on_items_changed() -> void:
	if _open and TABS[_tab_index] == "ITEMS":
		_refresh_items()

## Every owned item in display order: potion first, then by kind.
func _owned_items() -> Array:
	var player := get_tree().get_first_node_in_group("player")
	var out := []
	if player == null:
		return out
	if int(player.get("potions")) > 0:
		out.append("potion")
	var rest := []
	var items: Dictionary = player.get("items")
	for id in items:
		if int(items[id]) > 0:
			rest.append(String(id))
	rest.sort_custom(func(x, y): return ItemDB.item_name(x) < ItemDB.item_name(y))
	var order := [ItemDB.KIND_CONSUMABLE, ItemDB.KIND_ACCESSORY, ItemDB.KIND_MATERIAL]
	for kind in order:
		for id in rest:
			if ItemDB.is_kind(id, kind):
				out.append(id)
	return out

func _refresh_items() -> void:
	for c in _items_list.get_children():
		c.queue_free()
	var player := get_tree().get_first_node_in_group("player")
	var owned := _owned_items()
	var grid := _card_grid(_items_list)
	if owned.is_empty():
		_grid_add(grid, _stat_card("Pack", "Your pack is empty.", UIStyle.GOLD,
			"Potions, reagents and charms you find on your travels will appear here.", null, 22), 380)
		return
	var worn_id := String(player.get("accessory"))
	var held: Dictionary = player.equipped_weapon()
	for id in owned:
		var info := ItemDB.get_item(id)
		var col: Color = info.get("color", Color(1, 1, 1))
		var kind := String(info.get("kind", ""))
		var kind_name: String = {ItemDB.KIND_MATERIAL: "Reagent", ItemDB.KIND_CONSUMABLE: "Consumable",
			ItemDB.KIND_ACCESSORY: "Charm"}.get(kind, "Item")
		var worn: bool = id == worn_id
		var hint := ""
		var btn: Button = null
		match kind:
			ItemDB.KIND_MATERIAL:
				hint = "For the blacksmith's forge. Sells for %d G." % int(info.get("sell", 0))
			ItemDB.KIND_CONSUMABLE:
				hint = "Sells for %d G." % int(info.get("sell", 0))
				if id == "potion" and not DisplayServer.is_touchscreen_available():
					hint = "Press Q in the field to drink one. " + hint
				btn = _big_button("Use", UIStyle.GREEN)
				btn.pressed.connect(_on_use_item.bind(id))
			ItemDB.KIND_ACCESSORY:
				hint = "One worn at a time. Sells for %d G." % int(info.get("sell", 0))
				btn = _ghost_button("Remove") if worn else _big_button("Wear", UIStyle.BLUE)
				btn.pressed.connect(_on_equip_accessory.bind("" if worn else id))
		var side := HBoxContainer.new()
		side.add_theme_constant_override("separation", 8)
		side.mouse_filter = Control.MOUSE_FILTER_IGNORE
		side.add_child(_chip(("Worn  ·  " if worn else "") + "x%d" % player.item_count(id),
			UIStyle.GREEN if worn else UIStyle.MUTED))
		if btn != null:
			btn.custom_minimum_size = Vector2(110, 44)
			btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			side.add_child(btn)
		var card := _stat_card(kind_name, ItemDB.item_name(id), col,
			"%s\n%s" % [String(info.get("desc", "")), hint], side, 22, worn)
		(card.get_meta("value_label") as Label).add_theme_color_override("font_color", col.lightened(0.35))
		if kind == ItemDB.KIND_ACCESSORY:
			# What wearing it (or taking it off) would do to the numbers.
			var now: Dictionary = player.stats_with(held, worn_id)
			var then: Dictionary = player.stats_with(held, "" if worn else id)
			(card.get_meta("col") as Control).add_child(
				_delta_row(now, then, "If removed" if worn else "If worn"))
		_grid_add(grid, card, 400)

## A line of chips for a charm swap: each stat that would move, with
## its change in green or red.
func _delta_row(now: Dictionary, then: Dictionary, title: String) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lab := UIStyle.label(title.to_upper(), 13, UIStyle.GOLD)
	lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flow.add_child(lab)
	for r in [["atk", "ATK", ""], ["hp", "HP", ""], ["crit", "CRIT", "%"], ["crit_dmg", "CRIT DMG", "%"],
			["xp", "XP", "%"]]:
		var diff := float(then.get(r[0], 0.0)) - float(now.get(r[0], 0.0))
		if roundf(absf(diff)) < 1.0:
			continue
		var good := diff > 0.0
		flow.add_child(_chip("%s %s%d%s" % [r[1], "+" if good else "−", roundf(absf(diff)), r[2]],
			UIStyle.GREEN.lightened(0.15) if good else UIStyle.RED.lightened(0.2)))
	if flow.get_child_count() == 1:
		flow.add_child(_chip("no change", UIStyle.MUTED))
	return flow

## A rounded tile: tinted glyph with the count in a little chip.
func _item_cell(id: String, count: int, selected: bool, worn: bool) -> Control:
	var info := ItemDB.get_item(id)
	var col: Color = info.get("color", Color(1, 1, 1))
	var b := _tile(String(info.get("glyph", "?")), col, selected, 26)
	b.pressed.connect(_on_item_cell_pressed.bind(id))
	b.tooltip_text = ItemDB.item_name(id)
	_tile_tag(b, ("* " if worn else "") + str(count))
	return b

## Shared look for item and weapon tiles.
func _tile(glyph: String, col: Color, selected: bool, font := 26) -> Button:
	var b := Button.new()
	b.text = glyph
	b.custom_minimum_size = Vector2(76, 76)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_color_override("font_color", col.lightened(0.4))
	b.add_theme_color_override("font_hover_color", col.lightened(0.6))
	b.add_theme_color_override("font_pressed_color", col.lightened(0.6))
	b.add_theme_color_override("font_focus_color", col.lightened(0.4))
	var base := UIStyle.SURFACE.lerp(col, 0.16)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var bg := base if state == "normal" else UIStyle.SURFACE.lerp(col, 0.26)
		var sb := UIStyle.box(bg, 18, UIStyle.GOLD if selected else Color(col.r, col.g, col.b, 0.35),
			2 if selected else 1, 8)
		if selected:
			sb.shadow_color = Color(UIStyle.GOLD.r, UIStyle.GOLD.g, UIStyle.GOLD.b, 0.25)
			sb.shadow_size = 8
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", UIStyle.focus_ring(18))
	return b

## Small count / level chip in a tile's corner.
func _tile_tag(b: Button, text: String) -> void:
	var tag := PanelContainer.new()
	var ts := UIStyle.box(Color(0, 0, 0, 0.55), 8, Color(), 0, 0)
	ts.content_margin_left = 6
	ts.content_margin_right = 6
	ts.content_margin_top = 1
	ts.content_margin_bottom = 1
	tag.add_theme_stylebox_override("panel", ts)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tag.offset_right = -5
	tag.offset_bottom = -5
	tag.offset_left = -5
	tag.offset_top = -5
	tag.add_child(UIStyle.label(text, 12, UIStyle.TEXT))
	b.add_child(tag)

func _on_item_cell_pressed(id: String) -> void:
	_selected_item = id
	AudioMan.play("click", 1.1, -6.0)
	_refresh_items()

func _on_use_item(id: String) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("use_item"):
		if player.use_item(id):
			_refresh()
		else:
			AudioMan.play("click", 0.8, -4.0)

func _on_equip_accessory(id: String) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("equip_accessory"):
		player.equip_accessory(id)
		AudioMan.play("click")
		_refresh()

func _build_equip_page() -> Control:
	var v := _page()
	v.add_child(_header("EQUIPMENT", "What you are wearing and wielding."))
	var grid := _card_grid(v)
	var wicon := TextureRect.new()
	wicon.name = "WeaponIcon"
	wicon.custom_minimum_size = Vector2(44, 44)
	wicon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wicon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wicon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for slot in [["WeaponRow", "Weapon", UIStyle.AMBER, wicon], ["CapeRow", "Cape", Color(0.36, 0.84, 0.48), null],
			["HoodRow", "Hood", UIStyle.RED, null], ["AccessoryRow", "Accessory", UIStyle.BLUE, null],
			["BodyRow", "Body", UIStyle.GREY.lightened(0.4), null]]:
		var card := _stat_card(String(slot[1]), "—", slot[2], "", slot[3], 22)
		card.name = String(slot[0])
		if slot[3] != null:
			card.set_meta("icon", slot[3])
		_grid_add(grid, card, 340)
	v.add_child(_spacer(4))
	v.add_child(_body("Change weapons on the Arms tab and charms on the Items tab: both show what a swap does to your stats before you make it. Foes drop weapons; elites and guardians drop the rare ones. The blacksmith sells plain blades, reforges good ones and forges charms. Capes and hoods at the market.", 15, UIStyle.MUTED))
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_signal("equipment_changed"):
		player.equipment_changed.connect(_refresh_equip_page)
	return v

## [name, the line under it] for each equipment slot.
func _equip_lines() -> Dictionary:
	var player := get_tree().get_first_node_in_group("player")
	var out := {"WeaponRow": ["—", ""], "CapeRow": ["Worn Cape", "No bonus"], "HoodRow": ["Worn Hood", "No bonus"],
		"AccessoryRow": ["None", "Wear a charm from the Items tab."], "BodyRow": ["Traveler's Garb", "No bonus"]}
	if player == null:
		return out
	var w: Dictionary = player.equipped_weapon()
	if not w.is_empty():
		out["WeaponRow"] = [String(w.get("name", "")), "%s %s  ·  +%d ATK" % [
			String(WeaponDB.rarity_info(int(w.get("rarity", 0)))["name"]),
			String(WeaponDB.type_info(String(w.get("type", "daggers")))["name"]),
			int(round(WeaponDB.weapon_atk(w)))]]
	var cl: int = player.get("cape_level")
	if cl > 0:
		out["CapeRow"] = [Equipment.cape_name(cl), "+%d max HP" % int(Equipment.cape_hp_bonus(cl))]
	var hl: int = player.get("hood_level")
	if hl > 0:
		out["HoodRow"] = [Equipment.hood_name(hl), "+%.1f ATK" % Equipment.hood_attack_bonus(hl)]
	var acc := String(player.get("accessory"))
	if acc != "":
		out["AccessoryRow"] = [ItemDB.item_name(acc), String(ItemDB.get_item(acc).get("desc", ""))]
	return out

func _weapon_icon_texture() -> Texture2D:
	var player := get_tree().get_first_node_in_group("player")
	var tier := 0
	if player != null:
		tier = mini(int(player.equipped_weapon().get("rarity", 0)) + 1, 5)
	return load("res://assets/icons/weapon_tier%d.png" % tier) as Texture2D

func _refresh_equip_page() -> void:
	var lines := _equip_lines()
	for key in lines:
		var card := find_child(String(key), true, false)
		if card == null or not card.has_meta("value_label"):
			continue
		(card.get_meta("value_label") as Label).text = String(lines[key][0])
		var sub: Label = card.get_meta("sub_label")
		sub.text = String(lines[key][1])
		sub.visible = sub.text != ""
		if card.has_meta("icon"):
			(card.get_meta("icon") as TextureRect).texture = _weapon_icon_texture()

# ---------------------------------------------------------------- arms

const TYPE_GLYPH := {"daggers": "D", "sword": "S", "greatsword": "G", "greataxe": "A", "bow": "B"}

func _build_arms_page() -> Control:
	var v := _page()
	v.add_child(_header("ARMS", "Your weapon bag: what each would change if you took it up."))
	_arms_list = VBoxContainer.new()
	_arms_list.add_theme_constant_override("separation", 12)
	_arms_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_arms_list)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_signal("weapons_changed"):
		player.weapons_changed.connect(func():
			if _open and TABS[_tab_index] == "ARMS":
				_refresh_arms())
	return v

func _refresh_arms() -> void:
	for c in _arms_list.get_children():
		c.queue_free()
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var bag: Array = player.get("weapons")
	var held: Dictionary = player.equipped_weapon()
	var held_uid := int(held.get("uid", -1))
	var acc := String(player.get("accessory"))
	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 8)
	_arms_list.add_child(info_row)
	info_row.add_child(_chip("%d / %d in the bag" % [bag.size(), int(player.WEAPON_BAG)], UIStyle.MUTED))
	# In hand first, then best: rarity, then attack.
	var sorted := bag.duplicate()
	sorted.sort_custom(func(a, b):
		var ha := int(a["uid"]) == held_uid
		var hb := int(b["uid"]) == held_uid
		if ha != hb:
			return ha
		if int(a["rarity"]) != int(b["rarity"]):
			return int(a["rarity"]) > int(b["rarity"])
		return WeaponDB.weapon_atk(a) > WeaponDB.weapon_atk(b))
	var now: Dictionary = player.stats_with(held, acc)
	var grid := _card_grid(_arms_list)
	for w in sorted:
		grid.add_child(_weapon_card(player, w, held, now, acc))
		(grid.get_child(grid.get_child_count() - 1) as Control).custom_minimum_size.x = 420

## One weapon, in the Status card look: its rarity and type, its name in
## the rarity's colour, what it does, and for anything not in hand what
## equipping it would change, with Equip and Scrap on the card.
func _weapon_card(player: Node, w: Dictionary, held: Dictionary, now: Dictionary, acc: String) -> PanelContainer:
	var rinfo := WeaponDB.rarity_info(int(w["rarity"]))
	var rcol: Color = rinfo["color"]
	var is_held := int(w["uid"]) == int(held.get("uid", -1))
	var lines := WeaponDB.describe(w)
	var effects: Array[String] = []
	for i in range(1, lines.size() - 1):
		effects.append(String(lines[i]))
	var sub := "Lv %d  ·  +%d ATK" % [int(w["ilvl"]), int(round(WeaponDB.weapon_atk(w)))]
	# A weapon in hand lists its effects here; any other lists them below,
	# against the one in hand (kept, gained in green, given up in red).
	if is_held and not effects.is_empty():
		sub += "\n" + "\n".join(effects)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_held:
		side.add_child(_chip("In hand", UIStyle.GREEN))
	else:
		var eq := _big_button("Equip", UIStyle.GREEN)
		eq.custom_minimum_size = Vector2(120, 44)
		eq.pressed.connect(_on_equip_weapon.bind(int(w["uid"])))
		side.add_child(eq)
		var armed := _scrap_armed == int(w["uid"])
		var sc: Button = _big_button("Sure? +%d G" % WeaponDB.scrap_value(w), UIStyle.RED) if armed \
			else _ghost_button("Scrap +%d G" % WeaponDB.scrap_value(w))
		sc.custom_minimum_size = Vector2(120, 40)
		sc.add_theme_font_size_override("font_size", 14)
		sc.pressed.connect(_on_scrap_weapon.bind(int(w["uid"])))
		side.add_child(sc)
	var label := "%s %s" % [String(rinfo["name"]), String(WeaponDB.type_info(String(w["type"]))["name"])]
	var card := _stat_card(label, String(w["name"]), rcol, sub, side, 22, is_held)
	(card.get_meta("value_label") as Label).add_theme_color_override("font_color", rcol.lightened(0.3))
	var col: VBoxContainer = card.get_meta("col")
	if is_held:
		var g := HFlowContainer.new()
		g.add_theme_constant_override("h_separation", 6)
		g.add_child(_chip("Attack %d" % roundf(float(now["atk"])), UIStyle.AMBER))
		g.add_child(_chip("Crit %d%%" % roundf(float(now["crit"])), UIStyle.RED.lightened(0.2)))
		col.add_child(g)
	else:
		col.add_child(_delta_row(now, player.stats_with(w, acc), "If equipped"))
		var fx := VBoxContainer.new()
		fx.add_theme_constant_override("separation", 2)
		_effect_changes(fx, held, w)
		col.add_child(fx)
	return card

func _weapon_cell(w: Dictionary, selected: bool, held: bool, vs := 0.0) -> Control:
	var col := WeaponDB.rarity_color(int(w["rarity"]))
	var b := _tile(String(TYPE_GLYPH.get(String(w["type"]), "?")), col, selected, 24)
	# Better or worse than what is in hand, at a glance.
	if not held and absf(vs) >= 1.0:
		var arrow := UIStyle.label("+" if vs > 0.0 else "−", 15,
			UIStyle.GREEN.lightened(0.2) if vs > 0.0 else UIStyle.RED.lightened(0.2))
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.position = Vector2(8, 5)
		b.add_child(arrow)
	b.tooltip_text = String(w["name"])
	b.pressed.connect(func():
		_selected_weapon = int(w["uid"])
		_scrap_armed = 0
		AudioMan.play("click", 1.1, -6.0)
		_refresh_arms())
	_tile_tag(b, ("* " if held else "") + "Lv" + str(int(w["ilvl"])))
	return b

## Effects a swap gains (green) and gives up (red): the modifiers and
## powers that are not plain numbers on the cards above.
func _effect_changes(parent: Control, held: Dictionary, sel: Dictionary) -> void:
	var gained: Array[String] = []
	var lost: Array[String] = []
	var kept: Array[String] = []
	for m in sel.get("mods", []):
		var id0 := String(m[0])
		if id0 in ["atk", "crit", "crit_dmg"]:
			continue
		if WeaponDB.mod_value(held, id0) >= float(m[1]):
			kept.append(String(WeaponDB.MODS[id0][0]) % int(m[1]))
	var skip := ["atk", "crit", "crit_dmg"]
	for pair in [[sel, held, gained], [held, sel, lost]]:
		var a: Dictionary = pair[0]
		var b: Dictionary = pair[1]
		for m in a.get("mods", []):
			var id := String(m[0])
			if id in skip or WeaponDB.mod_value(b, id) >= float(m[1]):
				continue
			(pair[2] as Array).append(String(WeaponDB.MODS[id][0]) % int(m[1]))
		var pw := String(a.get("power", ""))
		if pw != "" and pw != String(b.get("power", "")):
			(pair[2] as Array).append(String(WeaponDB.POWERS[pw]["name"]))
	if String(held.get("type", "")) != String(sel.get("type", "")):
		gained.append("%s moves and heavy attack" % String(WeaponDB.type_info(String(sel["type"]))["name"]))
	if gained.is_empty() and lost.is_empty() and kept.is_empty():
		return
	for line in kept:
		parent.add_child(_body("•  " + line, 15, UIStyle.MUTED))
	for line in gained:
		parent.add_child(_body("+  " + line, 15, UIStyle.GREEN.lightened(0.2)))
	for line in lost:
		parent.add_child(_body("−  " + line, 15, UIStyle.RED.lightened(0.25)))

func _on_equip_weapon(uid: int) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.equip_weapon_uid(uid):
		AudioMan.play("swing", 1.2, -4.0)
		_refresh()
		_refresh_arms()

func _on_scrap_weapon(uid: int) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	if _scrap_armed != uid:
		_scrap_armed = uid
		_refresh_arms()
		return
	_scrap_armed = 0
	var gold: int = player.scrap_weapon(uid)
	if gold > 0:
		AudioMan.play("potion", 0.8, -2.0)
		_selected_weapon = 0
	_refresh()
	_refresh_arms()

func _on_camera_toggle() -> void:
	var rig := get_tree().get_first_node_in_group("camera_rig")
	if rig != null and rig.has_method("cycle_zoom"):
		rig.cycle_zoom()
		AudioMan.play("click")
		_camera_btn.text = String(rig.zoom_name()).capitalize()


func _build_skills_page() -> Control:
	var v := _page()
	v.add_child(_header("SKILLS", "One point every level-up."))
	_skills_list = VBoxContainer.new()
	_skills_list.add_theme_constant_override("separation", 10)
	_skills_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_skills_list)
	return v

## Rank dots: filled for learned ranks.
func _pips(rank: int, maxr: int, col: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in maxr:
		var d := Panel.new()
		d.custom_minimum_size = Vector2(10, 10)
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var on := i < rank
		d.add_theme_stylebox_override("panel", UIStyle.box(col if on else Color(1, 1, 1, 0.0), 5,
			col if on else Color(1, 1, 1, 0.3), 0 if on else 1, 0))
		h.add_child(d)
	return h

func _refresh_skills_page() -> void:
	if _skills_list == null:
		return
	for c in _skills_list.get_children():
		c.queue_free()
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var points := int(player.get("skill_points"))
	var top := HBoxContainer.new()
	top.add_child(_chip("%d point%s to spend" % [points, "" if points == 1 else "s"],
		UIStyle.GOLD if points > 0 else UIStyle.MUTED))
	_skills_list.add_child(top)
	var grid := _card_grid(_skills_list)
	for id in Skills.ids():
		var info := Skills.get_skill(id)
		var rank: int = player.skill_rank(id)
		var maxr := Skills.max_rank(id)
		var btn: Button
		if rank >= maxr:
			btn = _big_button("Maxed", UIStyle.GREY)
			btn.disabled = true
		else:
			btn = _big_button("Learn", UIStyle.BLUE)
			btn.disabled = points <= 0
			btn.pressed.connect(_on_learn_skill.bind(id))
		btn.custom_minimum_size = Vector2(110, 44)
		var card := _stat_card(String(info["name"]), "Rank %d / %d" % [rank, maxr],
			UIStyle.GOLD if rank > 0 else UIStyle.GREY.lightened(0.4), String(info["desc"]), btn, 22)
		var head: HBoxContainer = card.get_meta("head")
		head.add_child(_pips(rank, maxr, UIStyle.GOLD))
		_grid_add(grid, card, 380)

func _on_learn_skill(id: String) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.learn_skill(id):
		AudioMan.play("levelup", 1.5, -8.0)
	else:
		AudioMan.play("click", 0.8, -4.0)
	_refresh_skills_page()
	# Keen Edge moves the ATTACK line on the status page.
	_refresh()

func _build_magic_page() -> Control:
	var v := _page()
	v.add_child(_header("MAGIC", "Pick the spell your spark button casts."))
	_magic_list = VBoxContainer.new()
	_magic_list.add_theme_constant_override("separation", 10)
	v.add_child(_magic_list)
	return v

func _refresh_magic_page() -> void:
	if _magic_list == null:
		return
	for child in _magic_list.get_children():
		child.queue_free()
	var player := get_tree().get_first_node_in_group("player")
	var plevel := int(player.get("level")) if player != null else 1
	var selected := String(player.get("selected_spell")) if player != null else ""
	var grid := _card_grid(_magic_list)
	for spell_id in Spells.all():
		var info := Spells.get_info(spell_id)
		var unlock := int(info["unlock_level"])
		var unlocked := bool(player.call("is_spell_unlocked", spell_id)) if player != null else plevel >= unlock
		var side: Control
		var sub := ""
		if not unlocked:
			sub = String(info.get("unlock_hint", ""))
			if sub == "":
				sub = "Unlocks at Lv %d" % unlock
			side = _chip("Locked", UIStyle.MUTED)
		else:
			sub = String(info["desc"])
			if selected == spell_id:
				side = _chip("Active", UIStyle.GREEN)
			else:
				var btn := _big_button("Select", UIStyle.BLUE)
				btn.custom_minimum_size = Vector2(110, 44)
				btn.pressed.connect(_on_select_spell.bind(spell_id))
				side = btn
		var card := _stat_card(String(info["name"]), "%d MP" % int(info["mp"]),
			UIStyle.BLUE if unlocked else UIStyle.GREY, sub, side, 22, selected == spell_id)
		if not unlocked:
			(card.get_meta("value_label") as Label).add_theme_color_override("font_color", UIStyle.MUTED)
		_grid_add(grid, card, 380)
	_magic_list.add_child(_body("Select a spell, then use the spark button (or C key) to cast.", 15, UIStyle.MUTED))

func _on_select_spell(spell_id: String) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("select_spell"):
		player.select_spell(spell_id)
		AudioMan.play("click")
	_refresh_magic_page()

func _build_quest_page() -> Control:
	var v := _page()
	v.add_child(_header("QUESTS", "Where your story stands."))
	_quest_list = VBoxContainer.new()
	_quest_list.add_theme_constant_override("separation", 10)
	_quest_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_quest_list)
	return v

func _refresh_quest_page() -> void:
	if _quest_list == null:
		return
	for child in _quest_list.get_children():
		child.queue_free()
	var grid := _card_grid(_quest_list)
	# Active quests first (the main story, then side quests), then the
	# ones waiting to be picked up, then the finished ones.
	for qid in _quests_in_order():
		var q := QuestDB.get_quest(qid)
		var st := QuestMan.get_state(qid)
		var label := ""
		var col := UIStyle.GOLD
		var sub := ""
		var side: Control = null
		var hi := false
		match st:
			QuestDB.State.ACTIVE:
				var main := bool(q.get("main", false))
				label = "Main quest" if main else "Side quest"
				col = UIStyle.GOLD if main else UIStyle.BLUE
				sub = "%s\nReward: %d G, %d XP  ·  return to %s" % [QuestMan.objective_text(qid),
					int(q["reward_gold"]), int(q["reward_xp"]), String(q["giver"])]
				hi = main
			QuestDB.State.AVAILABLE:
				label = "Available"
				col = UIStyle.AMBER
				side = _chip("Talk to %s" % String(q["giver"]), UIStyle.AMBER)
			QuestDB.State.COMPLETE:
				label = "Complete"
				col = UIStyle.GOLD
				side = _chip("Return to %s" % String(q["giver"]), UIStyle.GOLD)
			_:
				label = "Done"
				col = UIStyle.GREEN
				side = _chip("Done", UIStyle.GREEN)
		var card := _stat_card(label, String(q["title"]), col, sub, side, 20, hi)
		if st == QuestDB.State.TURNED_IN:
			(card.get_meta("value_label") as Label).add_theme_color_override("font_color", UIStyle.MUTED)
		_grid_add(grid, card, 380)
	if grid.get_child_count() == 0:
		_grid_add(grid, _stat_card("Quests", "No quests yet.", UIStyle.GOLD,
			"Talk to villagers. Look for the golden !", null, 20), 380)

## Quest ids by how much they matter now.
func _quests_in_order() -> Array:
	var buckets := [[], [], [], [], []]
	for qid in QuestDB.quest_ids():
		var st := QuestMan.get_state(qid)
		var q := QuestDB.get_quest(qid)
		match st:
			QuestDB.State.ACTIVE:
				buckets[0 if bool(q.get("main", false)) else 1].append(qid)
			QuestDB.State.COMPLETE:
				buckets[2].append(qid)
			QuestDB.State.AVAILABLE:
				buckets[3].append(qid)
			QuestDB.State.TURNED_IN:
				buckets[4].append(qid)
	var out := []
	for bk in buckets:
		out.append_array(bk)
	return out

func _build_party_page() -> Control:
	var v := _page()
	v.add_child(_header("PARTY", "Companions travelling with you."))
	_party_list = VBoxContainer.new()
	_party_list.add_theme_constant_override("separation", 10)
	v.add_child(_party_list)
	return v

func _build_save_page() -> Control:
	var v := _page()
	v.add_child(_header("SAVE", "The game also saves itself after quests and level-ups."))
	var grid := _card_grid(v)
	var b := _big_button("Save game", UIStyle.GREEN)
	b.custom_minimum_size = Vector2(150, 48)
	b.pressed.connect(_on_save_pressed)
	var main := _stat_card("Playing on", "Slot 1", UIStyle.GREEN, "", b, 26, true)
	_save_status = main.get_meta("sub_label")
	_save_status.visible = true
	_save_slot_value = main.get_meta("value_label")
	_grid_add(grid, main, 600)
	_slot_btns.clear()
	_slot_cards.clear()
	for i in range(1, SaveGame.SLOTS + 1):
		var sb := _ghost_button("Save here")
		sb.pressed.connect(_on_save_slot_pressed.bind(i))
		_slot_btns.append(sb)
		var card := _stat_card("Slot %d" % i, "Empty", UIStyle.BLUE, "", sb, 22)
		_slot_cards.append(card)
		_grid_add(grid, card, 300)
	_slot_note = null
	_quit_btn = _ghost_button("Quit to title")
	_quit_btn.pressed.connect(_on_quit_pressed)
	_grid_add(grid, _stat_card("Leave", "Quit to title", UIStyle.RED,
		"Unsaved progress is lost when you quit.", _quit_btn, 22), 600)
	return v

func _build_config_page() -> Control:
	var v := _page()
	v.add_child(_header("SETTINGS", "Sound, camera and your save."))
	var grid := _card_grid(v)
	_music_btn = Button.new()
	_music_btn.pressed.connect(_on_music_toggle)
	_grid_add(grid, _stat_card("Sound", "Music", UIStyle.GOLD, "Background music for each region.",
		_music_btn, 22), 380)
	_sfx_btn = Button.new()
	_sfx_btn.pressed.connect(_on_sfx_toggle)
	_grid_add(grid, _stat_card("Sound", "Sound effects", UIStyle.GOLD, "Swings, steps, spells and menus.",
		_sfx_btn, 22), 380)
	_camera_btn = _ghost_button("Normal")
	_camera_btn.custom_minimum_size = Vector2(120, 44)
	_camera_btn.pressed.connect(_on_camera_toggle)
	_grid_add(grid, _stat_card("Camera", "Distance", UIStyle.BLUE,
		"Z, the mouse wheel or D-pad down change it in the field too.", _camera_btn, 22), 380)
	_set_toggle(_music_btn, true)
	_set_toggle(_sfx_btn, true)
	_erase_btn = _ghost_button("Erase")
	_erase_btn.add_theme_color_override("font_color", UIStyle.RED.lightened(0.2))
	_erase_btn.pressed.connect(_on_erase_pressed)
	_grid_add(grid, _stat_card("Save data", "Erase current slot", UIStyle.RED,
		"Deletes this save and returns to the title.", _erase_btn, 22), 380)
	return v

# ---------------------------------------------------------------- behavior

func _select_tab(i: int) -> void:
	_tab_index = i
	for j in _tab_btns.size():
		_style_tab(_tab_btns[j], j == i)
		_pages[j].visible = j == i
	if _page_scroll != null:
		_page_scroll.scroll_vertical = 0
	if TABS[i] == "MAGIC":
		_refresh_magic_page()
	if TABS[i] == "SKILLS":
		_refresh_skills_page()
	if TABS[i] == "QUESTS":
		_refresh_quest_page()
	if TABS[i] == "ARMS":
		_refresh_arms()
	if TABS[i] == "ITEMS":
		_refresh_items()
	if TABS[i] == "EQUIP":
		_refresh_equip_page()
	# Focus follows the chosen tab, so its ring never sits on another one.
	if _open and _tab_btns[i].is_visible_in_tree():
		_tab_btns[i].grab_focus()
	# A quick fade so switching pages feels smooth.
	var page := _pages[i]
	page.modulate.a = 0.0
	create_tween().tween_property(page, "modulate:a", 1.0, 0.14)

func _refresh() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var lvl: int = player.get("level")
	var xp: int = player.get("xp")
	var xp_next: int = player.xp_for_next()
	var hp: float = player.get("hp")
	var max_hp: float = player.get("max_hp")
	var mp: float = player.get("mp")
	var max_mp: float = player.get("max_mp")
	# What a swing actually lands for: the accessory's bonus and Keen
	# Edge's are both in the real number, so both belong on the line.
	var atk: float = player.total_attack() * player.attack_multiplier()
	var deaths: int = player.get("deaths")
	var play_time: float = player.get("play_time")
	# Every region keeps its own tally; the southern one alone froze the
	# menu's count the moment the hero fought anywhere else.
	var kills := _total_kills()

	_side_level.text = "Lv %d" % lvl
	_side_hp_label.text = "%d / %d" % [int(hp), int(max_hp)]
	_side_hp_fill.anchor_right = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_side_xp_label.text = "%d / %d" % [xp, xp_next]
	_side_xp_fill.anchor_right = clampf(float(xp) / float(maxi(xp_next, 1)), 0.0, 1.0)
	_gold_label.text = "%d G" % int(player.get("gold"))

	_stat_values["HEALTH"].text = "%d / %d" % [int(hp), int(max_hp)]
	_stat_values["MANA"].text = "%d / %d" % [int(mp), int(max_mp)]
	_stat_values["ATTACK"].text = "%d" % int(atk)
	_stat_values["KILLS"].text = "%d" % kills
	_stat_values["DEATHS"].text = "%d" % deaths
	_stat_values["TIME PLAYED"].text = _fmt_time(play_time)

	_refresh_party(lvl, hp, max_hp)

	var last := SaveGame.last_saved()
	_save_slot_value.text = "Slot %d" % SaveGame.current_slot
	_save_status.text = ("Last saved %s" % last.replace("T", " ")) if last != "" else "No save yet"
	_set_toggle(_music_btn, AudioMan.music_enabled)
	_set_toggle(_sfx_btn, AudioMan.sfx_enabled)
	var cam_rig := get_tree().get_first_node_in_group("camera_rig")
	if cam_rig != null and cam_rig.has_method("zoom_name"):
		_camera_btn.text = String(cam_rig.zoom_name()).capitalize()
	_erase_armed = false
	_erase_btn.text = "Erase"
	_quit_armed = false
	_quit_btn.text = "Quit to title"
	_slot_armed = 0
	_refresh_slot_buttons()
	_refresh_items()
	_refresh_equip_page()

## One card per party member: badge, name, health and their orders.
func _refresh_party(lvl: int, hp: float, max_hp: float) -> void:
	for c in _party_list.get_children():
		c.queue_free()
	var pgrid := _card_grid(_party_list)
	_grid_add(pgrid, _member_card("S", UIStyle.GOLD, "Shadow Ninja", "Lv %d" % lvl,
		_chip("HP %d/%d" % [int(hp), int(max_hp)], Color(0.45, 0.88, 0.55))), 380)
	for cid in PartyMan.recruited:
		var cinfo := PartyMan.get_info(cid)
		var cname := String(cinfo.get("name", cid))
		# Companions are always the hero's level.
		var sub := "Lv %d  ·  %s" % [lvl, String(cinfo.get("title", ""))]
		if cinfo.has("skill_name"):
			sub += "  ·  " + String(cinfo["skill_name"])
		var gear_lv := PartyMan.gear_level(cid)
		if gear_lv > 0:
			sub += ("  ·  " if sub != "" else "") + "gear +%d" % gear_lv
		var node: Node = null
		for n in get_tree().get_nodes_in_group("companions"):
			if String(n.get("companion_id")) == cid:
				node = n
				break
		var status: Control
		if node != null:
			if bool(node.get("knocked_out")):
				status = _chip("KO", UIStyle.RED)
			else:
				status = _chip("HP %d/%d" % [int(node.get("hp")), int(node.get("max_hp"))], Color(0.45, 0.88, 0.55))
		else:
			status = _chip("Away" if not PartyMan.is_active(cid) else "—", UIStyle.MUTED)
		var card := _member_card(cname.left(1), UIStyle.BLUE, cname, sub, status)
		var cv: VBoxContainer = card.get_meta("col")
		var cmds := HFlowContainer.new()
		cmds.add_theme_constant_override("h_separation", 8)
		cmds.add_theme_constant_override("v_separation", 8)
		cv.add_child(cmds)
		if PartyMan.is_active(cid):
			var cur := PartyMan.get_stance(cid)
			for st in PartyMan.STANCES:
				var b: Button = _big_button(String(st).capitalize(), UIStyle.BLUE) if st == cur \
					else _ghost_button(String(st).capitalize())
				b.custom_minimum_size = Vector2(110, 42)
				b.pressed.connect(_on_set_stance.bind(cid, String(st)))
				cmds.add_child(b)
			var dis := _ghost_button("Dismiss")
			dis.custom_minimum_size = Vector2(110, 42)
			dis.add_theme_color_override("font_color", UIStyle.RED.lightened(0.2))
			dis.pressed.connect(_on_dismiss_companion.bind(cid))
			cmds.add_child(dis)
		else:
			# Waiting companions can be called back up, so long as there is
			# room: dismissing someone is never the end of them.
			var call_btn := _big_button("Call", UIStyle.GREEN)
			call_btn.custom_minimum_size = Vector2(110, 42)
			call_btn.disabled = not PartyMan.can_recruit()
			call_btn.pressed.connect(_on_call_companion.bind(cid))
			cmds.add_child(call_btn)
			if not PartyMan.can_recruit():
				cmds.add_child(_body("Party full. Dismiss someone first.", 15, UIStyle.MUTED))
		_grid_add(pgrid, card, 380)
	if not PartyMan.recruited.is_empty():
		var hint := "Press V (gamepad: D-pad up) to cycle Follow / Stay / Attack in the field. The blacksmith forges better gear for companions." if not DisplayServer.is_touchscreen_available() else "The blacksmith forges better gear for companions."
		_party_list.add_child(_body(hint, 15, UIStyle.MUTED))
	else:
		_grid_add(pgrid, _stat_card("Companion", "No companions yet.", UIStyle.BLUE,
			"Some villagers may join you as your legend grows...", null, 22), 380)

func _member_card(letter: String, col: Color, title: String, sub: String, status: Control) -> PanelContainer:
	return _stat_card("Leader" if col == UIStyle.GOLD else "Companion", title, col, sub, status, 22)

func _on_save_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	SaveGame.save_progress(player, _total_kills())
	AudioMan.play("levelup", 1.3, -6.0)
	_save_slot_value.text = "Slot %d" % SaveGame.current_slot
	_save_status.text = "Saved just now."

func _on_set_stance(cid: String, stance: String) -> void:
	PartyMan.set_stance(cid, stance)
	AudioMan.play("click", 1.0, -2.0)
	_refresh()

## Switch the running game to a slot and save there (autosave follows).
## Writing over someone else's run is not something to do on one tap, so
## a slot that already holds a save asks again before it is overwritten.
func _on_save_slot_pressed(slot: int) -> void:
	if slot != SaveGame.current_slot and SaveGame.has_save(slot) and _slot_armed != slot:
		_slot_armed = slot
		_refresh_slot_buttons()
		AudioMan.play("click", 0.8, -4.0)
		return
	_slot_armed = 0
	SaveGame.current_slot = slot
	_on_save_pressed()
	_refresh_slot_buttons()

func _refresh_slot_buttons() -> void:
	for i in _slot_btns.size():
		var slot := i + 1
		var btn := _slot_btns[i]
		if slot == _slot_armed:
			btn.text = "Overwrite?"
			UIStyle.pill(btn, UIStyle.RED, 17, 150, 46)
		elif slot == SaveGame.current_slot:
			btn.text = "Save here"
			UIStyle.pill(btn, Color(0.80, 0.62, 0.26), 17, 150, 46)
		else:
			btn.text = "Save here"
			UIStyle.ghost(btn, 17, 150, 46)
		if i < _slot_cards.size():
			# "Lv 19 · 11680 G · 0:30 · Emberfell": level up top, the rest under it.
			var parts := SaveGame.slot_summary(slot).split("  ·  ")
			var card := _slot_cards[i]
			(card.get_meta("value_label") as Label).text = "Empty" if parts[0] == "empty" else parts[0]
			var sub: Label = card.get_meta("sub_label")
			sub.text = ("Playing now  ·  " if slot == SaveGame.current_slot else "") + "  ·  ".join(parts.slice(1))
			sub.visible = sub.text != ""

func _on_dismiss_companion(cid: String) -> void:
	PartyMan.dismiss(cid)
	AudioMan.play("click", 1.0, -2.0)
	_refresh()

func _on_call_companion(cid: String) -> void:
	if PartyMan.activate(cid):
		AudioMan.play("levelup", 1.0, -6.0)
	else:
		AudioMan.play("click", 1.0, -2.0)
	_refresh()

func _on_quit_pressed() -> void:
	if not _quit_armed:
		_quit_armed = true
		_quit_btn.text = "Tap again"
		return
	_quit_armed = false
	AudioMan.play("click")
	# Back to the title: reload the main scene. Autoloads survive the
	# reload, so quest state is reset explicitly by the title screen.
	_open = false
	get_tree().paused = false
	get_tree().reload_current_scene()

func _on_music_toggle() -> void:
	AudioMan.set_music_enabled(not AudioMan.music_enabled)
	_set_toggle(_music_btn, AudioMan.music_enabled)
	SaveGame.save_settings()
	AudioMan.play("click")

func _on_sfx_toggle() -> void:
	AudioMan.set_sfx_enabled(not AudioMan.sfx_enabled)
	_set_toggle(_sfx_btn, AudioMan.sfx_enabled)
	SaveGame.save_settings()
	AudioMan.play("click")

func _on_erase_pressed() -> void:
	if not _erase_armed:
		_erase_armed = true
		_erase_btn.text = "Tap again"
		return
	_erase_armed = false
	_erase_btn.text = "Erase"
	SaveGame.delete_save()
	AudioMan.play("click")
	# Deleting the file alone did nothing lasting: the running game is
	# still bound to this slot, and the next autosave — a quest turn-in,
	# a level-up, the two-minute tick — wrote it straight back. Erasing
	# the slot you are playing ends the run, so go back to the title.
	_open = false
	get_tree().paused = false
	get_tree().reload_current_scene()

func _fmt_time(s: float) -> String:
	var total := int(s)
	var h := total / 3600
	var m := (total % 3600) / 60
	var sec := total % 60
	if h > 0:
		return "%d:%02d:%02d" % [h, m, sec]
	return "%d:%02d" % [m, sec]

## Kills across the whole world, matching the HUD and the quest log.
func _total_kills() -> int:
	var total := 0
	for mgr in get_tree().get_nodes_in_group("foe_spawner"):
		total += int(mgr.get("kills"))
	return total
