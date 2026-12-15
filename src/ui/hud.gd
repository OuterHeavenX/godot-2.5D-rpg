extends CanvasLayer
## Combat HUD: health bar (top-left), kill counter (top-right),
## and a red damage flash. Always visible.

var _hp_fill: ColorRect
var _hp_bg: ColorRect
var _atb_fill: ColorRect
var _atb_bg: ColorRect
var _xp_fill: ColorRect
var _xp_bg: ColorRect
var _mp_fill: ColorRect
var _mp_bg: ColorRect
var _level_label: Label
var _kills_label: Label
var _gold_label: Label
var _flash: ColorRect
var _flash_alpha := 0.0
var _boss_bar: Control
var _boss_fill: ColorRect
var _boss_label: Label
var _last_hp := -1.0
var _pulse := 0.0
var _banner: Label
var _banner_alpha := 0.0
var _potion_label: Label
var _quest_tracker: Label
var _toast: Label
var _toast_alpha := 0.0
var _minimap: Control
# Stamina pips (replace the old ATB bar).
var _pips: Array = []
var _pip_max := 3
var _stamina := 3.0
# Boss / lock-on target bar extras.
var _boss_ghost: ColorRect
var _boss_poise_bg: ColorRect
var _boss_poise: ColorRect
var _boss_sub: Label
var _boss_ticks: Control
var _boss_ref: WeakRef
var _ghost_frac := 1.0
var _introduced := {}
var _intro: Control
var _intro_title: Label
var _intro_sub: Label
var _intro_t := 0.0
var _loot: Label
var _loot_alpha := 0.0

## The UI is laid out for a 1280x720 landscape screen. Held upright, a
## phone squeezed all of that into its narrow width and every word came
## out tiny: in portrait lay out for a 720-wide screen instead.
const LANDSCAPE_BASE := Vector2i(1280, 720)
const PORTRAIT_BASE := Vector2i(720, 1280)

func _fit_orientation() -> void:
	var root := get_tree().root
	var s := root.size
	var want := PORTRAIT_BASE if s.y > s.x else LANDSCAPE_BASE
	if root.content_scale_size != want:
		root.content_scale_size = want

func _ready() -> void:
	add_to_group("hud")
	layer = 5
	_build()
	get_tree().root.size_changed.connect(_fit_orientation)
	_fit_orientation()
	# Hook up to the player and skeleton manager once they're ready.
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		if player.has_signal("hp_changed"):
			player.hp_changed.connect(_on_hp_changed)
		if player.has_signal("mp_changed"):
			player.mp_changed.connect(_on_mp_changed)
		if player.has_signal("stamina_changed"):
			player.stamina_changed.connect(_on_stamina_changed)
		if player.has_method("get"):
			_on_hp_changed(player.get("hp"), player.get("max_hp"))
			_on_mp_changed(player.get("mp"), player.get("max_mp"))
			_on_stamina_changed(float(player.get("stamina")), int(player.get("max_stamina")))
			_on_xp_changed(player.get("xp"), player.xp_for_next(), player.get("level"))
		if player.has_signal("xp_changed"):
			player.xp_changed.connect(_on_xp_changed)
		if player.has_signal("leveled_up"):
			player.leveled_up.connect(_on_leveled_up)
		if player.has_signal("gold_changed"):
			player.gold_changed.connect(_on_gold_changed)
		if player.has_signal("potions_changed"):
			player.potions_changed.connect(_on_potions_changed)
			_on_potions_changed(int(player.get("potions")))
	# Every region reports its own kills; the counter shows the total.
	for mgr in get_tree().get_nodes_in_group("foe_spawner"):
		if mgr.has_signal("kills_changed"):
			mgr.kills_changed.connect(_on_kills_changed)
	if QuestMan.has_signal("quests_changed"):
		QuestMan.quests_changed.connect(_on_quests_changed)
		_on_quests_changed()

func _build() -> void:
	# Health bar background.
	_hp_bg = ColorRect.new()
	_hp_bg.color = Color(0.15, 0.05, 0.05, 0.85)
	_hp_bg.anchor_left = 0.0
	_hp_bg.anchor_top = 0.0
	_hp_bg.offset_left = 16
	_hp_bg.offset_top = 16
	_hp_bg.offset_right = 216
	_hp_bg.offset_bottom = 40
	add_child(_hp_bg)
	# Health fill.
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.25, 0.8, 0.3)
	_hp_fill.anchor_left = 0.0
	_hp_fill.anchor_top = 0.0
	_hp_fill.offset_left = 19
	_hp_fill.offset_top = 19
	_hp_fill.offset_right = 213
	_hp_fill.offset_bottom = 37
	add_child(_hp_fill)
	# Stamina pips (below the health bar): built by _build_pips().
	_atb_bg = ColorRect.new()
	_atb_bg.color = Color(0.05, 0.08, 0.15, 0.0)
	_atb_bg.anchor_left = 0.0
	_atb_bg.anchor_top = 0.0
	_atb_bg.offset_left = 16
	_atb_bg.offset_top = 44
	_atb_bg.offset_right = 216
	_atb_bg.offset_bottom = 58
	add_child(_atb_bg)
	_atb_fill = ColorRect.new()
	_atb_fill.visible = false
	_atb_fill.color = Color(0.2, 0.8, 1.0)
	_atb_fill.anchor_left = 0.0
	_atb_fill.anchor_top = 0.0
	_atb_fill.offset_left = 19
	_atb_fill.offset_top = 47
	_atb_fill.offset_right = 213
	_atb_fill.offset_bottom = 55
	add_child(_atb_fill)
	_build_pips(3)
	# Kill counter (top-right). Plain text — web fonts lack the skull emoji.
	_kills_label = Label.new()
	_kills_label.text = "KILLS 0"
	_kills_label.add_theme_font_size_override("font_size", 24)
	_kills_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	_kills_label.anchor_left = 1.0
	_kills_label.anchor_right = 1.0
	_kills_label.offset_left = -224
	_kills_label.offset_top = 12
	_kills_label.offset_right = -76
	_kills_label.offset_bottom = 48
	_kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_kills_label)
	# Gold counter (below kills, top-right).
	_gold_label = Label.new()
	_gold_label.text = "GOLD 0"
	_gold_label.add_theme_font_size_override("font_size", 24)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_gold_label.anchor_left = 1.0
	_gold_label.anchor_right = 1.0
	_gold_label.offset_left = -224
	_gold_label.offset_top = 44
	_gold_label.offset_right = -76
	_gold_label.offset_bottom = 80
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_gold_label)
	# XP bar background (thin, below ATB).
	_xp_bg = ColorRect.new()
	_xp_bg.color = Color(0.10, 0.06, 0.18, 0.85)
	_xp_bg.anchor_left = 0.0
	_xp_bg.anchor_top = 0.0
	_xp_bg.offset_left = 16
	_xp_bg.offset_top = 62
	_xp_bg.offset_right = 216
	_xp_bg.offset_bottom = 70
	add_child(_xp_bg)
	# XP fill (violet).
	_xp_fill = ColorRect.new()
	_xp_fill.color = Color(0.65, 0.4, 1.0)
	_xp_fill.anchor_left = 0.0
	_xp_fill.anchor_top = 0.0
	_xp_fill.offset_left = 19
	_xp_fill.offset_top = 64
	_xp_fill.offset_right = 19
	_xp_fill.offset_bottom = 68
	add_child(_xp_fill)
	# Level label (left of the health bar).
	_level_label = Label.new()
	_level_label.text = "Lv 1"
	_mp_bg = ColorRect.new()
	_mp_bg.color = Color(0.05, 0.08, 0.20, 0.85)
	_mp_bg.anchor_left = 0.0
	_mp_bg.anchor_top = 0.0
	_mp_bg.offset_left = 16
	_mp_bg.offset_top = 74
	_mp_bg.offset_right = 216
	_mp_bg.offset_bottom = 82
	add_child(_mp_bg)
	# MP fill (blue).
	_mp_fill = ColorRect.new()
	_mp_fill.color = Color(0.25, 0.5, 1.0)
	_mp_fill.anchor_left = 0.0
	_mp_fill.anchor_top = 0.0
	_mp_fill.offset_left = 19
	_mp_fill.offset_top = 76
	_mp_fill.offset_right = 213
	_mp_fill.offset_bottom = 80
	add_child(_mp_fill)
	_level_label.add_theme_font_size_override("font_size", 24)
	_level_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_level_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_level_label.add_theme_constant_override("outline_size", 4)
	_level_label.anchor_left = 0.0
	_level_label.anchor_top = 0.0
	_level_label.offset_left = 224
	_level_label.offset_top = 14
	_level_label.offset_right = 300
	_level_label.offset_bottom = 44
	add_child(_level_label)
	# Level-up banner (center screen, fades).
	_banner = Label.new()
	_banner.text = ""
	_banner.add_theme_font_size_override("font_size", 64)
	_banner.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35, 0.0))
	_banner.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.0, 0.0))
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_banner)
	# Damage flash (full screen, fades out).
	_flash = ColorRect.new()
	_flash.color = Color(0.8, 0.05, 0.05, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	# Potion counter (below the MP bar, top-left).
	var potion_icon := TextureRect.new()
	potion_icon.texture = preload("res://assets/icons/potion.png")
	potion_icon.anchor_left = 0.0
	potion_icon.anchor_top = 0.0
	potion_icon.offset_left = 16
	potion_icon.offset_top = 88
	potion_icon.offset_right = 44
	potion_icon.offset_bottom = 116
	potion_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	potion_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	potion_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(potion_icon)
	_potion_label = Label.new()
	_potion_label.text = "x 0" if DisplayServer.is_touchscreen_available() else "x 0   (Q)"
	_potion_label.add_theme_font_size_override("font_size", 22)
	_potion_label.add_theme_color_override("font_color", Color(1.0, 0.65, 0.65))
	_potion_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_potion_label.add_theme_constant_override("outline_size", 4)
	_potion_label.anchor_left = 0.0
	_potion_label.anchor_top = 0.0
	_potion_label.offset_left = 48
	_potion_label.offset_top = 88
	_potion_label.offset_right = 130
	_potion_label.offset_bottom = 116
	_potion_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_potion_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_potion_label)
	# Quest tracker (below the potion counter, top-left).
	_quest_tracker = Label.new()
	_quest_tracker.text = ""
	_quest_tracker.add_theme_font_size_override("font_size", 20)
	_quest_tracker.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	_quest_tracker.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_quest_tracker.add_theme_constant_override("outline_size", 4)
	_quest_tracker.anchor_left = 0.0
	_quest_tracker.anchor_top = 0.0
	_quest_tracker.offset_left = 16
	_quest_tracker.offset_top = 120
	_quest_tracker.offset_right = 500
	_quest_tracker.offset_bottom = 148
	_quest_tracker.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_quest_tracker)
	# Small toast (bottom-right corner): autosave notices and the like.
	_toast = Label.new()
	_toast.text = ""
	_toast.add_theme_font_size_override("font_size", 18)
	_toast.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95, 0.0))
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.0))
	_toast.add_theme_constant_override("outline_size", 4)
	_toast.anchor_left = 1.0
	_toast.anchor_right = 1.0
	_toast.anchor_top = 0.0
	_toast.anchor_bottom = 0.0
	_toast.offset_left = -560
	_toast.offset_right = -76
	_toast.offset_top = 80
	_toast.offset_bottom = 104
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# One line, always: a long message is trimmed rather than spilling
	# down over the minimap.
	_toast.clip_text = true
	_toast.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)
	# Minimap (top-right, under the counters).
	_minimap = Minimap.new()
	_minimap.anchor_left = 1.0
	_minimap.anchor_right = 1.0
	_minimap.anchor_top = 0.0
	_minimap.anchor_bottom = 0.0
	_minimap.offset_left = -206
	_minimap.offset_right = -16
	_minimap.offset_top = 112
	_minimap.offset_bottom = 302
	add_child(_minimap)
	# Boss bar (top-center, shown near the Drowned King).
	_boss_bar = Control.new()
	_boss_bar.anchor_left = 0.5
	_boss_bar.anchor_right = 0.5
	_boss_bar.offset_left = -260
	_boss_bar.offset_right = 260
	_boss_bar.offset_top = 14
	_boss_bar.offset_bottom = 70
	_boss_bar.visible = false
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_boss_bar)
	_boss_label = Label.new()
	_boss_label.text = "VORGATH, THE DROWNED KING"
	_boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_label.add_theme_font_size_override("font_size", 22)
	_boss_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	_boss_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_boss_label.add_theme_constant_override("outline_size", 6)
	_boss_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_boss_label.offset_bottom = 30
	_boss_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.add_child(_boss_label)
	var boss_bg := ColorRect.new()
	boss_bg.color = Color(0.1, 0.02, 0.02, 0.85)
	boss_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	boss_bg.offset_top = 32
	boss_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.add_child(boss_bg)
	_boss_fill = ColorRect.new()
	_boss_fill.color = Color(0.75, 0.12, 0.15)
	_boss_fill.anchor_left = 0.0
	_boss_fill.anchor_top = 0.0
	_boss_fill.anchor_right = 0.0
	_boss_fill.anchor_bottom = 1.0
	_boss_fill.offset_left = 3
	_boss_fill.offset_top = 35
	_boss_fill.offset_right = 517
	_boss_fill.offset_bottom = -3
	_boss_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Damage trail: a pale bar that drains after the red one.
	_boss_ghost = ColorRect.new()
	_boss_ghost.color = Color(1.0, 0.85, 0.7, 0.75)
	_boss_ghost.anchor_bottom = 1.0
	_boss_ghost.offset_left = 3
	_boss_ghost.offset_top = 35
	_boss_ghost.offset_right = 517
	_boss_ghost.offset_bottom = -3
	_boss_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.add_child(_boss_ghost)
	_boss_bar.add_child(_boss_fill)
	_boss_ticks = Control.new()
	_boss_ticks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_ticks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.add_child(_boss_ticks)
	# Poise: a thin gold bar under the health that empties as blows land;
	# when it is gone the boss is BROKEN.
	_boss_poise_bg = ColorRect.new()
	_boss_poise_bg.color = Color(0.1, 0.08, 0.02, 0.85)
	_boss_poise_bg.anchor_top = 1.0
	_boss_poise_bg.anchor_right = 1.0
	_boss_poise_bg.anchor_bottom = 1.0
	_boss_poise_bg.offset_top = 3
	_boss_poise_bg.offset_bottom = 9
	_boss_poise_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.add_child(_boss_poise_bg)
	_boss_poise = ColorRect.new()
	_boss_poise.color = Color(1.0, 0.8, 0.3)
	_boss_poise.anchor_top = 1.0
	_boss_poise.anchor_bottom = 1.0
	_boss_poise.offset_left = 0
	_boss_poise.offset_top = 4
	_boss_poise.offset_right = 520
	_boss_poise.offset_bottom = 8
	_boss_poise.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.add_child(_boss_poise)
	_boss_sub = Label.new()
	_boss_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_sub.add_theme_font_size_override("font_size", 15)
	_boss_sub.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5, 0.85))
	_boss_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_boss_sub.add_theme_constant_override("outline_size", 4)
	_boss_sub.anchor_top = 1.0
	_boss_sub.anchor_right = 1.0
	_boss_sub.anchor_bottom = 1.0
	_boss_sub.offset_top = 10
	_boss_sub.offset_bottom = 30
	_boss_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.add_child(_boss_sub)
	_build_intro()
	_build_loot()

func _process(delta: float) -> void:
	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 1.5)
		_flash.color.a = _flash_alpha
	_pulse += delta * 6.0
	_update_pips()
	_update_intro(delta)
	if _loot_alpha > 0.0:
		_loot_alpha = maxf(0.0, _loot_alpha - delta * 0.45)
		_loot.modulate.a = minf(1.0, _loot_alpha)
	# Fade the level-up banner.
	if _banner_alpha > 0.0:
		_banner_alpha = maxf(0.0, _banner_alpha - delta * 0.5)
		_banner.add_theme_color_override("font_color",
			Color(1.0, 0.85, 0.35, _banner_alpha))
		_banner.add_theme_color_override("font_outline_color",
			Color(0.1, 0.05, 0.0, _banner_alpha))
	if _toast_alpha > 0.0:
		_toast_alpha = maxf(0.0, _toast_alpha - delta * 0.6)
		_toast.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95, minf(1.0, _toast_alpha)))
		_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, minf(1.0, _toast_alpha)))
	_update_boss_bar()

## Quiet corner notice (e.g. "Game saved"). Stays ~2s, then fades.
func toast(text: String) -> void:
	_toast.text = text
	_toast_alpha = 2.2

func _update_boss_bar() -> void:
	# The nearest living boss within 30 units; failing that, the foe the
	# hero is locked on to.
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		_boss_bar.visible = false
		return
	var pp: Vector3 = player.global_position
	var best: Node = null
	var best_dist := 30.0
	for b in get_tree().get_nodes_in_group("boss") + get_tree().get_nodes_in_group("miniboss"):
		if b == null or bool(b.get("dead")):
			continue
		var bp: Vector3 = b.global_position
		var dist := Vector2(bp.x - pp.x, bp.z - pp.z).length()
		if dist < best_dist:
			best = b
			best_dist = dist
	var is_boss := best != null
	if best == null:
		var lock: Variant = player.get("lock_target")
		if lock is Node and is_instance_valid(lock) and not bool((lock as Node).get("dead")):
			best = lock
	if best == null:
		_boss_bar.visible = false
		_boss_ref = null
		return
	var changed: bool = _boss_ref == null or _boss_ref.get_ref() != best
	if changed:
		_boss_ref = weakref(best)
		_ghost_frac = clampf(float(best.get("hp")) / float(maxi(1, best.get("max_hp"))), 0.0, 1.0)
		_build_ticks(best)
	_boss_bar.visible = true
	var title := ""
	var epithet := ""
	if is_boss:
		var bname: Variant = best.get("boss_name")
		var full := String(bname) if bname != null else "BOSS"
		var parts := full.split(", ", false, 1)
		title = parts[0]
		epithet = parts[1] if parts.size() > 1 else ""
		# The first time each guardian turns on you: a title card.
		var st: Variant = best.get("_state")
		if st != null and not (String(st) in ["wander", "lurk"]) and not _introduced.has(full):
			_introduced[full] = true
			boss_intro(title, epithet)
	else:
		var core: Variant = best.get("core")
		var affix := String(core.get("affix")) if core != null else ""
		var dn: Variant = best.get("display_name")
		title = (String(dn) if dn != null else "Foe").to_upper()
		if affix != "":
			title = "%s %s" % [String(FoeCore.AFFIXES[affix]["name"]).to_upper(), title]
		epithet = "ELITE" if affix != "" else ""
	_boss_label.text = title
	_boss_label.add_theme_font_size_override("font_size", 22 if is_boss else 18)
	_boss_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if is_boss else Color(0.95, 0.85, 0.75))
	var frac := clampf(float(best.get("hp")) / float(maxi(1, best.get("max_hp"))), 0.0, 1.0)
	_boss_fill.offset_right = 3.0 + 514.0 * frac
	# The ghost holds for a beat, then drains to meet the bar.
	if frac > _ghost_frac:
		_ghost_frac = frac
	else:
		_ghost_frac = move_toward(_ghost_frac, frac, get_process_delta_time() * 0.35)
	_boss_ghost.offset_right = 3.0 + 514.0 * _ghost_frac
	var core2: Variant = best.get("core")
	if core2 != null:
		var broken := bool(core2.call("is_broken"))
		var pf := float(core2.call("poise_frac"))
		_boss_poise_bg.visible = true
		_boss_poise.visible = true
		_boss_poise.offset_right = 520.0 * (1.0 if broken else pf)
		_boss_poise.color = Color(1.0, 0.95, 0.5, 0.6 + 0.4 * sin(_pulse * 2.0)) if broken else Color(1.0, 0.75, 0.25)
		_boss_sub.text = "BROKEN — strike hard (heavy = FINISHER)" if broken else epithet
	else:
		_boss_poise_bg.visible = false
		_boss_poise.visible = false
		_boss_sub.text = epithet

## Tick marks where the boss's fight changes (phase_marks on the boss).
func _build_ticks(foe: Node) -> void:
	for c in _boss_ticks.get_children():
		c.queue_free()
	var marks: Variant = foe.get("phase_marks")
	if not (marks is Array):
		return
	for m in marks:
		var tick := ColorRect.new()
		tick.color = Color(1.0, 0.9, 0.6, 0.9)
		tick.offset_left = 3.0 + 514.0 * float(m) - 1.0
		tick.offset_right = tick.offset_left + 3.0
		tick.offset_top = 31
		tick.offset_bottom = 58
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boss_ticks.add_child(tick)

# ---------------------------------------------------------------- stamina

func _build_pips(count: int) -> void:
	for p in _pips:
		(p[0] as Node).queue_free()
	_pips.clear()
	_pip_max = count
	var gap := 6.0
	var w := (200.0 - gap * float(count - 1)) / float(count)
	for i in count:
		var bg := ColorRect.new()
		bg.color = Color(0.05, 0.08, 0.15, 0.85)
		bg.offset_left = 16 + i * (w + gap)
		bg.offset_right = bg.offset_left + w
		bg.offset_top = 44
		bg.offset_bottom = 58
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)
		var fill := ColorRect.new()
		fill.color = Color(0.2, 0.8, 1.0)
		fill.offset_left = 2
		fill.offset_top = 2
		fill.offset_bottom = 12
		fill.offset_right = w - 2
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_child(fill)
		_pips.append([bg, fill, w])

func _on_stamina_changed(stamina: float, max_stamina: int) -> void:
	if max_stamina != _pip_max:
		_build_pips(max_stamina)
	_stamina = stamina

func _update_pips() -> void:
	var player := get_tree().get_first_node_in_group("player")
	var counter := player != null and float(player.get("_counter_timer")) > 0.0
	for i in _pips.size():
		var entry: Array = _pips[i]
		var f := clampf(_stamina - float(i), 0.0, 1.0)
		var fill := entry[1] as ColorRect
		fill.offset_right = 2.0 + (float(entry[2]) - 4.0) * f
		if counter:
			fill.color = Color(1.0, 0.8 + 0.15 * sin(_pulse * 2.0), 0.3)
		elif f >= 1.0:
			fill.color = Color(0.3 + 0.15 * sin(_pulse), 0.88, 1.0)
		else:
			fill.color = Color(0.15, 0.45, 0.6)

# ---------------------------------------------------------------- boss intro

func _build_intro() -> void:
	_intro = Control.new()
	_intro.set_anchors_preset(Control.PRESET_FULL_RECT)
	_intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro.modulate.a = 0.0
	add_child(_intro)
	var band := ColorRect.new()
	band.color = Color(0, 0, 0, 0.55)
	band.anchor_left = 0.0
	band.anchor_right = 1.0
	band.anchor_top = 0.62
	band.anchor_bottom = 0.62
	band.offset_top = -10
	band.offset_bottom = 104
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro.add_child(band)
	_intro_title = Label.new()
	_intro_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_title.add_theme_font_size_override("font_size", 54)
	_intro_title.add_theme_color_override("font_color", Color(1.0, 0.5, 0.38))
	_intro_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_intro_title.add_theme_constant_override("outline_size", 10)
	_intro_title.anchor_right = 1.0
	_intro_title.anchor_top = 0.62
	_intro_title.anchor_bottom = 0.62
	_intro_title.offset_top = -4
	_intro_title.offset_bottom = 60
	_intro_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro.add_child(_intro_title)
	_intro_sub = Label.new()
	_intro_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_sub.add_theme_font_size_override("font_size", 24)
	_intro_sub.add_theme_color_override("font_color", Color(0.95, 0.85, 0.7))
	_intro_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_intro_sub.add_theme_constant_override("outline_size", 6)
	_intro_sub.anchor_right = 1.0
	_intro_sub.anchor_top = 0.62
	_intro_sub.anchor_bottom = 0.62
	_intro_sub.offset_top = 58
	_intro_sub.offset_bottom = 96
	_intro_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro.add_child(_intro_sub)

## A guardian's title card, the first time it turns on the hero.
func boss_intro(title: String, epithet: String) -> void:
	_intro_title.text = title
	_intro_sub.text = epithet.to_upper()
	_intro_t = 3.2
	AudioMan.play("bone_die", 0.5, -4.0)

func _update_intro(delta: float) -> void:
	if _intro_t <= 0.0:
		return
	_intro_t -= delta
	var a := 1.0
	if _intro_t > 2.8:
		a = (3.2 - _intro_t) / 0.4
	elif _intro_t < 0.6:
		a = _intro_t / 0.6
	_intro.modulate.a = clampf(a, 0.0, 1.0)
	_intro_title.add_theme_constant_override("outline_size", 10)
	if _intro_t <= 0.0:
		_intro.modulate.a = 0.0

# ---------------------------------------------------------------- loot

func _build_loot() -> void:
	_loot = Label.new()
	_loot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loot.add_theme_font_size_override("font_size", 26)
	_loot.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_loot.add_theme_constant_override("outline_size", 6)
	_loot.anchor_left = 0.0
	_loot.anchor_right = 1.0
	_loot.anchor_top = 0.78
	_loot.anchor_bottom = 0.78
	_loot.offset_bottom = 40
	_loot.modulate.a = 0.0
	_loot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_loot)

## "RARE — Keen Greatsword" in the rarity's colour.
func loot_toast(weapon: Dictionary) -> void:
	var r := int(weapon.get("rarity", 0))
	var info := WeaponDB.rarity_info(r)
	_loot.text = "%s  —  %s   (+%d ATK)" % [String(info["name"]).to_upper(), String(weapon.get("name", "")),
		int(round(WeaponDB.weapon_atk(weapon)))]
	_loot.add_theme_color_override("font_color", info["color"])
	_loot_alpha = 2.6
	toast("New weapon: equip it from the ARMS tab")

func _on_hp_changed(hp: float, max_hp: float) -> void:
	var frac := clampf(hp / max_hp, 0.0, 1.0)
	_hp_fill.offset_right = 19 + 194 * frac
	# Green -> yellow -> red as health drops.
	_hp_fill.color = Color(0.9 - 0.65 * frac, 0.25 + 0.55 * frac, 0.25)
	if _last_hp >= 0.0 and hp < _last_hp:
		_flash_alpha = 0.35
	_last_hp = hp

func _on_mp_changed(mp: float, max_mp: float) -> void:
	var frac := clampf(mp / max_mp, 0.0, 1.0)
	_mp_fill.offset_right = 19 + 194 * frac

func _on_kills_changed(_count: int) -> void:
	var total := 0
	for mgr in get_tree().get_nodes_in_group("foe_spawner"):
		total += int(mgr.get("kills"))
	_kills_label.text = "KILLS %d" % total
	# The tracker line carries the objective's count, so it has to move
	# with the kill: quests_changed only fires when a quest changes state,
	# which left "Defeat 8 foes (0/8)" on screen until the eighth died.
	_on_quests_changed()

func _on_gold_changed(amount: int) -> void:
	_gold_label.text = "GOLD %d" % amount

func _on_potions_changed(count: int) -> void:
	if DisplayServer.is_touchscreen_available():
		_potion_label.text = "x %d" % count
	else:
		_potion_label.text = "x %d   (Q)" % count
	# Collect objectives count potions, so the tracker moves with them.
	_on_quests_changed()

func _on_quests_changed() -> void:
	_quest_tracker.text = QuestMan.tracker_text()

## Center-screen announcement banner (quests, etc.).
func announce(text: String) -> void:
	_banner.text = text
	_banner_alpha = 1.0

func _on_atb_changed(atb: float) -> void:
	_stamina = atb * float(_pip_max)

func _on_xp_changed(xp: int, xp_next: int, level: int) -> void:
	var frac := clampf(float(xp) / float(maxi(xp_next, 1)), 0.0, 1.0)
	_xp_fill.offset_right = 19 + 194 * frac
	_level_label.text = "Lv %d" % level

func _on_leveled_up(new_level: int) -> void:
	_banner.text = "LEVEL UP!"
	_banner_alpha = 1.0
	_level_label.text = "Lv %d" % new_level
	toast("Skill point earned (SKILLS tab)")
