extends CanvasLayer
## Main menu: title screen with New Game / Continue and How to Play.
## The game is paused until Play is pressed. Built entirely in code
## for a cohesive stylized look. Also drives the story intro and the
## ending scene once the final quest is turned in.

var _menu_root: Control
## The title's own buttons: they step out of the focus order while a
## panel (slots, how to play) is up, so the d-pad stays in the panel.
var _title_btns: Array[Button] = []
var _how_panel: PanelContainer
var _slot_panel: PanelContainer
var _slot_mode := "load"   # "load" or "new"
var _slot_armed := 0       # slot awaiting a second tap to overwrite
var _intro: CanvasLayer
var _showing_story := false  # interlude or ending on screen (not the intro)
var _showing_ending := false
var _story_quest := ""       # the turn-in that opened the interlude

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("main_menu")
	_build()
	_intro = load("res://src/ui/story_intro.gd").new()
	_intro.name = "StoryIntro"
	add_child(_intro)
	_intro.intro_finished.connect(_on_story_finished)
	# The quest autoload outlives scene reloads (quit to title): rebind it
	# to the fresh scene and forget the old run until the player picks one.
	QuestMan.reset()
	QuestMan.rebind()
	PartyMan.reset()
	QuestMan.quest_turned_in.connect(_on_quest_turned_in)
	get_tree().paused = true
	UIFocus.focus_first(_menu_root)

## Esc / B backs out of a panel on the title screen.
func _unhandled_input(event: InputEvent) -> void:
	if not _menu_root.visible or not event.is_action_pressed("ui_cancel"):
		return
	if _slot_panel.visible:
		_close_panel(_slot_panel)
		get_viewport().set_input_as_handled()
	elif _how_panel.visible:
		_close_panel(_how_panel)
		get_viewport().set_input_as_handled()

func _close_panel(panel: Control) -> void:
	AudioMan.play("click")
	panel.visible = false
	_set_title_focusable(true)
	UIFocus.focus_first(_menu_root)

func _set_title_focusable(on: bool) -> void:
	for b in _title_btns:
		b.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE

func is_open() -> bool:
	return _menu_root.visible

## True while the intro or the ending is on screen.
func is_story_showing() -> bool:
	return _intro != null and _intro.is_showing()

func _build() -> void:
	_menu_root = Control.new()
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_menu_root)

	# Dim the world behind.
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(dim)

	# Centered column.
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	# Title.
	var title := Label.new()
	title.text = "ROGUE'S TALE"
	title.add_theme_font_size_override("font_size", 84)
	title.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88))
	title.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	title.add_theme_constant_override("outline_size", 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	# Subtitle.
	var sub := Label.new()
	sub.text = "A  2.5D  ADVENTURE"
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", UIStyle.GOLD)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub)

	# Spacer.
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(1, 30)
	vbox.add_child(spacer)

	# Continue first when any slot holds a save, then New Game.
	var has_save := SaveGame.any_save()
	if has_save:
		var cont := _make_menu_button("Continue", 30, Color(0.80, 0.62, 0.26), Color(0, 0, 0, 0))
		cont.pressed.connect(_open_slots.bind("load"))
		vbox.add_child(cont)
		_title_btns.append(cont)
	var play := _make_menu_button("New game" if has_save else "Play", 30 if not has_save else 26,
		Color(0.80, 0.62, 0.26) if not has_save else UIStyle.BLUE, Color(0, 0, 0, 0))
	play.pressed.connect(_on_play_pressed)
	vbox.add_child(play)
	_title_btns.append(play)

	# How to play button.
	var how := _make_menu_button("How to play", 24, Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	how.pressed.connect(_on_how)
	vbox.add_child(how)
	_title_btns.append(how)

	# Footer hint.
	var hint := Label.new()
	hint.text = "KayKit assets · CC0"
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(hint)

	_build_how_panel()
	_build_slot_panel()

## Three save slots with a one-line summary each.
func _build_slot_panel() -> void:
	_slot_panel = PanelContainer.new()
	_slot_panel.set_anchors_preset(Control.PRESET_CENTER)
	# Grow both ways from the centre, or the panel hangs off to the right.
	_slot_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_slot_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_slot_panel.visible = false
	var style := UIStyle.panel()
	style.content_margin_left = 30
	style.content_margin_right = 30
	_slot_panel.add_theme_stylebox_override("panel", style)
	add_child(_slot_panel)

func _open_slots(mode: String) -> void:
	AudioMan.play("click")
	_slot_mode = mode
	_slot_armed = 0
	for c in _slot_panel.get_children():
		_slot_panel.remove_child(c)
		c.queue_free()
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_slot_panel.add_child(vbox)
	var title := Label.new()
	title.text = "Load game" if mode == "load" else "New game: choose a slot"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", UIStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	for i in range(1, SaveGame.SLOTS + 1):
		var used := SaveGame.has_save(i)
		var text := "Slot %d    %s" % [i, SaveGame.slot_summary(i)]
		var b := _make_menu_button(text, 20, Color(0, 0, 0, 0), Color(0, 0, 0, 0))
		b.custom_minimum_size = Vector2(560, 60)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if mode == "load" and not used:
			b.disabled = true
		b.pressed.connect(_on_slot_pressed.bind(i))
		vbox.add_child(b)
	var back := _make_menu_button("Back", 20, Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	back.pressed.connect(_close_panel.bind(_slot_panel))
	vbox.add_child(back)
	_slot_panel.visible = true
	_set_title_focusable(false)
	UIFocus.focus_first(_slot_panel)

func _on_slot_pressed(slot: int) -> void:
	if _slot_mode == "load":
		_slot_panel.visible = false
		_set_title_focusable(true)
		_on_continue(slot)
		return
	# New game into an occupied slot: ask for a second tap.
	if SaveGame.has_save(slot) and _slot_armed != slot:
		_slot_armed = slot
		AudioMan.play("click", 0.8, -4.0)
		var vbox := _slot_panel.get_child(0)
		var b := vbox.get_child(slot) as Button
		b.text = "Slot %d    tap again to overwrite" % slot
		UIStyle.pill(b, UIStyle.RED, 20, 560, 60)
		return
	_slot_panel.visible = false
	_set_title_focusable(true)
	_on_play(slot)

func _on_play_pressed() -> void:
	if SaveGame.any_save():
		_open_slots("new")
	else:
		_on_play(1)

## Title-screen buttons share the in-game pills: a colour for the main
## actions, an outline for the quiet ones (pass a clear colour for that).
func _make_menu_button(text: String, font_size: int, bg: Color, _border: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	var h := font_size * 2.0 + 8.0
	if bg.a > 0.0:
		UIStyle.pill(btn, bg, font_size, 340, h)
	else:
		UIStyle.ghost(btn, font_size, 340, h)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := btn.get_theme_stylebox(st) as StyleBoxFlat
		if sb != null:
			sb = sb.duplicate() as StyleBoxFlat
			sb.set_corner_radius_all(int(h * 0.5) - 1)
			sb.content_margin_left = 28
			sb.content_margin_right = 28
			btn.add_theme_stylebox_override(st, sb)
	btn.add_theme_stylebox_override("focus", UIStyle.focus_ring(int(h * 0.5) - 1))
	return btn

func _build_how_panel() -> void:
	_how_panel = PanelContainer.new()
	_how_panel.set_anchors_preset(Control.PRESET_CENTER)
	_how_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_how_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_how_panel.visible = false
	var style := UIStyle.panel()
	style.content_margin_left = 30
	style.content_margin_right = 30
	_how_panel.add_theme_stylebox_override("panel", style)
	add_child(_how_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_how_panel.add_child(vbox)

	var title := Label.new()
	title.text = "How to play"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", UIStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var is_touch := DisplayServer.is_touchscreen_available()
	var lines := [
		["Move", "Left stick" if is_touch else "WASD / Arrows  (gamepad: left stick)"],
		["Attack", "Sword button (3-hit combo)" if is_touch else "SPACE  /  X   (chain three for a combo)"],
		["Heavy", "Crossed blades (2 pips)" if is_touch else "R  /  RT   (2 pips; breaks guards)"],
		["Dodge", "Roll button" if is_touch else "SHIFT  /  B"],
		["Lock on", "Crosshair button" if is_touch else "T  /  R3"],
		["Cast", "Spark button" if is_touch else "C  /  Y"],
		["Sprint · Potion", "Fast / Flask buttons" if is_touch else "F / Q   (LB / RB)"],
		["Talk / Enter", "Tap the prompt" if is_touch else "E or ENTER  /  A"],
		["Camera", "Drag empty screen to turn it" if is_touch else "Drag the mouse / right stick to turn; Z or wheel to zoom"],
		["Menu", "Top-right button" if is_touch else "ESC or TAB  /  Start"],
		["", ""],
		["", "Attacks and dodges spend stamina pips. Red ground marks show"],
		["", "where a blow will land — dodge as it lands for a PERFECT dodge."],
		["", "Wear a foe's poise down to BREAK it, then heavy it for a FINISHER."],
		["XP", "Slain skeletons grant XP. Level up for more HP, MP and"],
		["", "harder hits. Dying costs a tenth of your gold."],
	]
	# Controls as a two-column sheet, the notes as one paragraph below.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(grid)
	var notes: Array[String] = []
	for line in lines:
		if line[0] == "" or line[0] == "XP":
			if line[1] != "":
				notes.append(String(line[1]))
			continue
		var k := UIStyle.label(String(line[0]), 17, UIStyle.GOLD)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(k)
		var v := UIStyle.label(String(line[1]), 17, UIStyle.TEXT)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		grid.add_child(v)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(gap)
	var para := UIStyle.label(" ".join(notes), 16, UIStyle.MUTED)
	para.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	para.custom_minimum_size = Vector2(620, 0)
	vbox.add_child(para)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(gap2)

	var close := _make_menu_button("Close", 20, Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	close.pressed.connect(_on_close_how)
	vbox.add_child(close)

func _on_close_how() -> void:
	_close_panel(_how_panel)

func _on_play(slot := 1) -> void:
	AudioMan.play("click")
	SaveGame.current_slot = slot
	_menu_root.visible = false
	QuestMan.reset()
	PartyMan.reset()
	# New game: tell the tale of Emberfell first. The game stays paused
	# until the intro finishes.
	_showing_story = false
	_showing_ending = false
	_intro.show_intro()

func _on_story_finished() -> void:
	get_tree().paused = false
	if _showing_story:
		_showing_story = false
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("announce"):
			var banner: String = "THE VAULT IS EMPTY" if _showing_ending \
				else StoryIntro.interlude_banner(_story_quest)
			if banner != "":
				hud.announce(banner)
		_showing_ending = false
		# The turn-in happened under the story scene; record it now.
		get_tree().call_group("autosave", "save_now", "Progress saved")
		return
	# The opening scene hands the hero their first main quest.
	if QuestMan.get_state("emberfell_arrives") == QuestDB.State.AVAILABLE:
		QuestMan.accept_quest("emberfell_arrives")

func _on_quest_turned_in(quest_id: String) -> void:
	# The turn-in happens inside a dialogue that unpauses on close; wait a
	# frame so the story scene's pause is the last word.
	if quest_id == "the_hollow_crown":
		call_deferred("_show_story", quest_id, true)
	elif StoryIntro.interlude_banner(quest_id) != "":
		call_deferred("_show_story", quest_id, false)

func _show_story(quest_id: String, is_ending: bool) -> void:
	_showing_story = true
	_showing_ending = is_ending
	_story_quest = quest_id
	get_tree().paused = true
	if is_ending:
		_intro.show_ending()
	else:
		_intro.show_interlude(quest_id)

func _on_continue(slot := 1) -> void:
	AudioMan.play("click")
	SaveGame.current_slot = slot
	var d := SaveGame.load_progress(slot)
	var player := get_tree().get_first_node_in_group("player")
	var mgr := get_tree().get_first_node_in_group("skeleton_manager")
	if player != null:
		SaveGame.apply_progress(d, player, mgr)
	get_tree().paused = false
	_menu_root.visible = false

func _on_how() -> void:
	AudioMan.play("click")
	_how_panel.visible = true
	_set_title_focusable(false)
	UIFocus.focus_first(_how_panel)
