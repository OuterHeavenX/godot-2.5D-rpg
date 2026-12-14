class_name UIStyle
## One look for every panel, card and button: dark glassy cards with soft
## rounded corners, a thin gold edge, pill buttons coloured by what they
## do, and a clear outline on whatever keyboard or gamepad focus is on.

const BG := Color(0.065, 0.075, 0.105, 0.97)
const SURFACE := Color(0.115, 0.13, 0.175, 1.0)
const SURFACE_HI := Color(0.15, 0.17, 0.225, 1.0)
const EDGE := Color(0.96, 0.78, 0.38, 0.32)
const GOLD := Color(0.98, 0.80, 0.40)
const TEXT := Color(0.95, 0.96, 0.99)
const MUTED := Color(0.62, 0.66, 0.76)
const GREEN := Color(0.27, 0.74, 0.50)
const AMBER := Color(0.93, 0.60, 0.24)
const BLUE := Color(0.36, 0.58, 0.96)
const RED := Color(0.90, 0.36, 0.36)
const GREY := Color(0.30, 0.32, 0.38)

static func box(bg: Color, radius := 16, border := Color(0, 0, 0, 0), border_w := 0,
		pad := 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.corner_detail = 6
	if border_w > 0:
		s.set_border_width_all(border_w)
		s.border_color = border
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	s.anti_aliasing = true
	return s

## The big card a menu sits on.
static func panel() -> StyleBoxFlat:
	var s := box(BG, 20, EDGE, 1, 22)
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 28
	s.shadow_offset = Vector2(0, 8)
	return s

## A row or tile inside a panel.
static func card(hi := false) -> StyleBoxFlat:
	return box(SURFACE_HI if hi else SURFACE, 14, Color(1, 1, 1, 0.05), 1, 12)

## A small rounded tag (prices, counts).
static func chip(col: Color) -> StyleBoxFlat:
	var s := box(Color(col.r, col.g, col.b, 0.16), 12, Color(col.r, col.g, col.b, 0.45), 1, 0)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s

## Dress a button as a coloured pill.
static func pill(b: Button, col: Color, font_size := 18, min_w := 110.0, min_h := 44.0) -> Button:
	b.add_theme_font_size_override("font_size", font_size)
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.focus_mode = Control.FOCUS_ALL
	var normal := box(col, 22, col.lightened(0.15), 1, 10)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = col.lightened(0.12)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = col.darkened(0.18)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(GREY.r, GREY.g, GREY.b, 0.35)
	disabled.border_color = Color(1, 1, 1, 0.06)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", focus_ring(22))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 0.85))
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.38))
	return b

## A quiet button: outline only (BACK, CLOSE, secondary choices).
static func ghost(b: Button, font_size := 18, min_w := 110.0, min_h := 44.0) -> Button:
	pill(b, SURFACE, font_size, min_w, min_h)
	# Solid (not see-through) so it reads the same over any backdrop.
	var normal := box(Color(0.16, 0.175, 0.225, 0.92), 22, Color(1, 1, 1, 0.16), 1, 10)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.21, 0.23, 0.29, 0.95)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_color_override("font_color", TEXT)
	return b

## The round X in a panel's corner.
static func close_button() -> Button:
	var b := Button.new()
	ghost(b, 22, 48.0, 48.0)
	# Drawn, not typed: the web build's font has no multiplication sign.
	var x := Control.new()
	x.set_anchors_preset(Control.PRESET_FULL_RECT)
	x.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x.draw.connect(func() -> void:
		var c := x.size * 0.5
		var r := 8.0
		x.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), TEXT, 2.5, true)
		x.draw_line(c + Vector2(-r, r), c + Vector2(r, -r), TEXT, 2.5, true))
	b.add_child(x)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var s := b.get_theme_stylebox(state) as StyleBoxFlat
		if s != null:
			s = s.duplicate() as StyleBoxFlat
			s.set_corner_radius_all(23)
			s.content_margin_left = 0
			s.content_margin_right = 0
			b.add_theme_stylebox_override(state, s)
	b.add_theme_stylebox_override("focus", focus_ring(23))
	b.tooltip_text = "Close"
	return b

static func focus_ring(radius: int) -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.set_border_width_all(3)
	f.border_color = Color(1.0, 0.92, 0.6)
	f.set_corner_radius_all(radius + 3)
	f.expand_margin_left = 3
	f.expand_margin_right = 3
	f.expand_margin_top = 3
	f.expand_margin_bottom = 3
	return f

static func label(text: String, size := 18, col := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## A rounded letter badge standing in for an item icon.
static func badge(letter: String, col: Color, size := 46.0) -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(Color(col.r, col.g, col.b, 0.22), int(size * 0.3), Color(col.r, col.g, col.b, 0.6), 1, 0)
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(letter, int(size * 0.45), col.lightened(0.35))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p

## The bottom-of-screen prompt bar used by doors, sellers and talkers:
## a floating rounded card rather than a full-width black strip.
static func prompt_card() -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(Color(BG.r, BG.g, BG.b, 0.92), 18, EDGE, 1, 14)
	s.content_margin_left = 22
	s.content_margin_right = 14
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 16
	p.add_theme_stylebox_override("panel", s)
	return p

## Bottom prompts sit just above the bottom edge in landscape; in portrait
## the touch controls fill the lower third, so they float above those.
static func place_prompt(c: Control, bottom := 16.0, height := 80.0) -> void:
	var vp := c.get_viewport().get_visible_rect().size if c.is_inside_tree() else Vector2(1280, 720)
	var lift := 340.0 if vp.y > vp.x else 0.0
	c.offset_bottom = -(bottom + lift)
	c.offset_top = c.offset_bottom - height
