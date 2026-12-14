extends CanvasLayer
## Simple dialogue UI: shows NPC name and dialogue text with a NEXT/CLOSE button.
## The interact action (E / Enter / gamepad A) opens a conversation from the
## TALK prompt, advances lines, and accepts offers / turn-ins.

var _panel: Control
var _name_label: Label
var _text_label: Label
var _next_btn: Button
var _next_indicator: Label
var _talk_btn: Button
var _talk_panel: Control
var _pending_name := ""
var _pending_lines: Array = []
var _pending_offer := ""
var _pending_turnin := ""
var _lines: Array = []
var _offer_id := ""
var _turnin_id := ""
var _accept_btn: Button
var _decline_btn: Button
var _complete_btn: Button
var _idx := 0
var _full_text := ""
var _char_timer := 0.0
var _bounce_time := 0.0
const CHARS_PER_SEC := 45.0

func _ready() -> void:
	add_to_group("dialogue_ui")
	layer = 11
	# Must process while paused, or the NEXT button freezes.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = true

var _card: PanelContainer
var _talk_label: Label

func _build() -> void:
	# A floating card along the bottom: speaker chip, the line, and buttons.
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UIStyle.panel())
	_panel.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_card.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var chip := PanelContainer.new()
	var cs := UIStyle.chip(UIStyle.GOLD)
	chip.add_theme_stylebox_override("panel", cs)
	head.add_child(chip)
	_name_label = UIStyle.label("", 18, UIStyle.GOLD)
	chip.add_child(_name_label)
	_text_label = UIStyle.label("", 22, UIStyle.TEXT)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(0, 62)
	_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_text_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(row)
	# Pulsing dots: there is more to read.
	_next_indicator = UIStyle.label("• • •", 18, UIStyle.GOLD)
	_next_indicator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_indicator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_next_indicator)
	_accept_btn = _quest_button("ACCEPT", UIStyle.GREEN)
	_accept_btn.pressed.connect(_on_quest_accept)
	row.add_child(_accept_btn)
	_decline_btn = Button.new()
	_decline_btn.text = "DECLINE"
	_decline_btn.visible = false
	UIStyle.ghost(_decline_btn, 18, 130, 46)
	_decline_btn.pressed.connect(_on_quest_decline)
	row.add_child(_decline_btn)
	_complete_btn = _quest_button("COMPLETE", UIStyle.AMBER)
	_complete_btn.pressed.connect(_on_quest_complete)
	row.add_child(_complete_btn)
	_next_btn = Button.new()
	_next_btn.text = "NEXT"
	UIStyle.pill(_next_btn, UIStyle.BLUE, 18, 130, 46)
	_next_btn.pressed.connect(_on_next)
	row.add_child(_next_btn)
	add_child(_panel)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_build_talk_button()

## Card width follows the screen: full width less a margin on phones,
## capped on wide screens, always sitting just above the bottom edge.
func _layout() -> void:
	if _card == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var wdt: float = minf(vp.x - 24.0, 860.0)
	# Pinned to the bottom edge and growing upwards, so longer lines
	# never push the buttons off screen.
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 1.0
	_card.anchor_bottom = 1.0
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.offset_left = -wdt * 0.5
	_card.offset_right = wdt * 0.5
	_card.offset_top = -16.0
	_card.offset_bottom = -16.0

func _quest_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.visible = false
	UIStyle.pill(b, color, 18, 130, 46)
	return b

## Small TALK prompt shown on proximity (does NOT pause the game).
## Tapping it opens the full dialogue. It floats above the door prompt.
func _build_talk_button() -> void:
	_talk_panel = Control.new()
	_talk_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_talk_panel.offset_top = -220
	_talk_panel.offset_bottom = -100
	_talk_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk_panel.visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk_panel.add_child(center)
	var card := UIStyle.prompt_card()
	center.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	card.add_child(row)
	_talk_label = UIStyle.label("", 19, UIStyle.TEXT)
	_talk_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_talk_label.custom_minimum_size = Vector2(220, 0)
	_talk_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_talk_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_talk_label)
	_talk_btn = Button.new()
	_talk_btn.text = "TALK" if DisplayServer.is_touchscreen_available() else "TALK  (E)"
	UIStyle.pill(_talk_btn, UIStyle.BLUE, 19, 120, 48)
	_talk_btn.focus_mode = Control.FOCUS_NONE
	_talk_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_talk_btn.pressed.connect(_on_talk_pressed)
	row.add_child(_talk_btn)
	add_child(_talk_panel)

## Whose radius the hero is standing in, or "" when nobody's. Opening a
## conversation hides the prompt but does not mean the hero walked away,
## so this is what decides whether the prompt comes back afterwards.
var _prompt_npc := ""

func show_talk_button(npc_name: String, lines: Array, offer := "", turnin := "") -> void:
	_prompt_npc = npc_name
	_pending_name = npc_name
	_pending_lines = lines
	_pending_offer = offer
	_pending_turnin = turnin
	_talk_label.text = "%s wants to talk" % npc_name
	UIStyle.place_prompt(_talk_panel, 100.0, 120.0)
	_talk_panel.visible = true

## Called when the hero leaves an NPC's radius. Only the NPC that put the
## prompt up may take it down: villagers stand close enough in the square
## that stepping out of one radius while inside another used to clear a
## prompt that was still wanted. An empty name clears it regardless.
func hide_talk_button(npc_name := "") -> void:
	if npc_name != "" and _prompt_npc != "" and npc_name != _prompt_npc:
		return
	_prompt_npc = ""
	_talk_panel.visible = false
	_pending_name = ""
	_pending_lines = []
	_pending_offer = ""
	_pending_turnin = ""

func _on_talk_pressed() -> void:
	_talk_panel.visible = false
	if _pending_name != "":
		show_dialogue(_pending_name, _pending_lines, _pending_offer, _pending_turnin)

func show_dialogue(npc_name: String, lines: Array, offer := "", turnin := "") -> void:
	_name_label.text = npc_name
	_layout()
	_lines = lines
	_offer_id = offer
	_turnin_id = turnin
	_idx = 0
	_update_text()
	_panel.visible = true
	_update_pause()

func hide_dialogue() -> void:
	if not _panel.visible:
		return
	UIFocus.release(_panel)
	_panel.visible = false
	_hide_quest_buttons()
	_update_pause()
	QuestMan.on_dialogue_closed(_name_label.text)
	# The game is paused while talking, so the hero cannot have walked
	# off: if they were standing in someone's radius when it opened, they
	# still are. Put the prompt back, with whatever that NPC now has to
	# say — Old Fen hands out the next quest the moment the last is in.
	_restore_talk_prompt()

## Offer the prompt again for whoever the hero is still standing beside.
func _restore_talk_prompt() -> void:
	if _prompt_npc == "" or _panel.visible:
		return
	for v in get_tree().get_nodes_in_group("villagers"):
		if String(v.get("npc_name")) != _prompt_npc:
			continue
		if not (v as Node3D).visible:
			break
		if v.has_method("refresh_talk_prompt"):
			v.call("refresh_talk_prompt")
			return
		break
	_prompt_npc = ""

func _hide_quest_buttons() -> void:
	_accept_btn.visible = false
	_decline_btn.visible = false
	_complete_btn.visible = false
	_next_btn.visible = true

func _on_quest_accept() -> void:
	if _offer_id != "":
		QuestMan.accept_quest(_offer_id, true)
	_offer_id = ""
	_turnin_id = ""
	hide_dialogue()

func _on_quest_decline() -> void:
	_offer_id = ""
	_turnin_id = ""
	hide_dialogue()

func _on_quest_complete() -> void:
	if _turnin_id != "":
		QuestMan.turn_in_quest(_turnin_id)
	_offer_id = ""
	_turnin_id = ""
	hide_dialogue()

## Returns true if the dialogue panel is currently open.
func is_dialogue_open() -> bool:
	return _panel.visible

## True when the interact action should go to this UI (prompt or dialogue).
func wants_interact() -> bool:
	return _panel.visible or _talk_panel.visible

func _unhandled_input(event: InputEvent) -> void:
	# Esc, Tab, Start or B walks away from the conversation (declining
	# whatever was on offer) instead of opening the menu over it.
	if _panel.visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("menu")):
		_on_quest_decline()
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("interact"):
		return
	# The menu is open on top: E belongs to it, not to what is beneath.
	var menu := get_tree().get_first_node_in_group("char_menu")
	if menu != null and menu.has_method("is_menu_open") and menu.is_menu_open():
		return
	if _panel.visible:
		# Positive choice on the last line; otherwise advance.
		if _accept_btn.visible:
			_on_quest_accept()
		elif _complete_btn.visible:
			_on_quest_complete()
		else:
			_on_next()
		get_viewport().set_input_as_handled()
	elif _talk_panel.visible:
		_on_talk_pressed()
		get_viewport().set_input_as_handled()

## Update the pause state: paused if dialogue, shop, or menu is open.
func _update_pause() -> void:
	var paused := _panel.visible
	var shop := get_tree().get_first_node_in_group("shop_ui")
	if shop != null and shop.has_method("is_shop_open") and shop.is_shop_open():
		paused = true
	var menu := get_tree().get_first_node_in_group("char_menu")
	if menu != null and menu.has_method("is_menu_open") and menu.is_menu_open():
		paused = true
	get_tree().paused = paused

func _update_text() -> void:
	if _idx < _lines.size():
		_full_text = _lines[_idx]
		_text_label.text = ""
		_char_timer = 0.0
		var is_last := _idx == _lines.size() - 1
		_next_btn.text = "CLOSE" if is_last else "NEXT"
		_next_indicator.visible = false
		# Quest buttons replace NEXT/CLOSE on the last line of offers/turn-ins.
		var show_offer := is_last and _offer_id != ""
		var show_turnin := is_last and _turnin_id != ""
		_accept_btn.visible = show_offer
		_decline_btn.visible = show_offer
		_complete_btn.visible = show_turnin
		_next_btn.visible = not show_offer and not show_turnin
		var pick: Control = _accept_btn if show_offer else (_complete_btn if show_turnin else _next_btn)
		UIFocus.focus_first(_panel, pick)

func _process(delta: float) -> void:
	if not _panel.visible:
		return
	# Typewriter: reveal characters over time.
	if _text_label.text.length() < _full_text.length():
		_char_timer += delta
		var count := int(_char_timer * CHARS_PER_SEC)
		_text_label.text = _full_text.left(count)
		if _text_label.text.length() >= _full_text.length():
			_next_indicator.visible = _idx < _lines.size() - 1
	else:
		# Pulse the "more to read" dots.
		_bounce_time += delta
		_next_indicator.modulate.a = 0.55 + 0.45 * sin(_bounce_time * 5.0)

func _on_next() -> void:
	# First tap completes the typewriter; second tap advances.
	if _text_label.text.length() < _full_text.length():
		_text_label.text = _full_text
		_next_indicator.visible = _idx < _lines.size() - 1
		return
	_idx += 1
	if _idx >= _lines.size():
		hide_dialogue()
	else:
		_update_text()
	AudioMan.play("click")
