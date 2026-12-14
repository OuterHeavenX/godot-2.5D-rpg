class_name Voyage
extends CanvasLayer
## The crossing between the two lands: the screen fades to a night sea, a
## small ship rides the waves across it while a line or two of the voyage
## is told, and the hero steps off at the far end. The jump itself (and
## building Saltmere the first time) happens behind the dark.
##
## A tap, a click or the interact key hurries it along.

signal arrived

const FADE := 0.6
const HOLD := 3.6

var _root: Control
var _scene: Control
var _title: Label
var _body: Label
var _hint: Label
var _t := 0.0
var _phase := ""  # "in", "hold", "out" or ""
var _phase_t := 0.0
var _land: Callable
var _was_paused := false

func _ready() -> void:
	add_to_group("voyage")
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	_scene = Control.new()
	_scene.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene.draw.connect(_draw_sea)
	_root.add_child(_scene)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER_TOP)
	col.anchor_left = 0.0
	col.anchor_right = 1.0
	col.offset_top = 70.0
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)
	_title = UIStyle.label("", 34, UIStyle.GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	_body = UIStyle.label("", 19, UIStyle.TEXT)
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(300, 0)
	col.add_child(_body)
	_hint = UIStyle.label("Tap to hurry the tide", 14, UIStyle.MUTED)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.offset_top = -44.0
	_hint.offset_bottom = -20.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_hint)
	_root.gui_input.connect(_on_input)

func is_sailing() -> bool:
	return _phase != ""

## Sail: fade out, call `land` (which moves the hero) in the dark, hold on
## the sea with the title and lines, then fade back in on the far shore.
func sail(title: String, body: String, land: Callable) -> void:
	if _phase != "":
		return
	_land = land
	_title.text = title
	_body.text = body
	_root.modulate.a = 0.0
	_root.visible = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	_phase = "in"
	_phase_t = 0.0
	get_node("/root/AudioMan").play("click", 0.7, -6.0)

func _process(delta: float) -> void:
	if _phase == "":
		return
	# Building Saltmere behind the dark can stall a frame for a while: don't
	# let that one long frame eat the whole crossing.
	delta = minf(delta, 0.05)
	_t += delta
	_phase_t += delta
	_scene.queue_redraw()
	match _phase:
		"in":
			_root.modulate.a = clampf(_phase_t / FADE, 0.0, 1.0)
			if _phase_t >= FADE:
				_phase = "hold"
				_phase_t = 0.0
				if _land.is_valid():
					_land.call()
		"hold":
			if _phase_t >= HOLD:
				_begin_out()
		"out":
			_root.modulate.a = 1.0 - clampf(_phase_t / FADE, 0.0, 1.0)
			if _phase_t >= FADE:
				_phase = ""
				_root.visible = false
				get_tree().paused = _was_paused
				arrived.emit()

func _begin_out() -> void:
	_phase = "out"
	_phase_t = 0.0

func _on_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)
	if tap and _phase == "hold" and _phase_t > 0.6:
		_begin_out()

func _unhandled_input(event: InputEvent) -> void:
	if _phase == "":
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		if _phase == "hold" and _phase_t > 0.6:
			_begin_out()
	# Nothing beneath the crossing should hear the keys while it plays.
	get_viewport().set_input_as_handled()

## The picture: a night sky, a moon, rolling waves and the Gull crossing.
func _draw_sea() -> void:
	var s := _scene.size
	if s.x <= 0.0:
		return
	var horizon := s.y * 0.62
	# Sky: a vertical gradient in a few bands.
	var bands := 24
	for i in bands:
		var t0 := float(i) / bands
		var col := Color(0.03, 0.05, 0.10).lerp(Color(0.12, 0.17, 0.28), t0)
		_scene.draw_rect(Rect2(0, horizon * t0, s.x, horizon / bands + 1.0), col)
	# Stars.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 70:
		var p := Vector2(rng.randf() * s.x, rng.randf() * horizon * 0.8)
		var tw := 0.5 + 0.5 * sin(_t * rng.randf_range(1.0, 3.0) + i)
		_scene.draw_circle(p, rng.randf_range(0.8, 1.8), Color(1, 1, 1, 0.25 + 0.5 * tw))
	# The moon and its path on the water.
	var moon := Vector2(s.x * 0.76, horizon * 0.34)
	_scene.draw_circle(moon, 30.0, Color(0.95, 0.92, 0.80))
	_scene.draw_circle(moon + Vector2(9, -5), 26.0, Color(0.88, 0.85, 0.74, 0.5))
	# Sea.
	_scene.draw_rect(Rect2(0, horizon, s.x, s.y - horizon), Color(0.04, 0.08, 0.14))
	for k in 16:
		var y := horizon + 6.0 + k * k * 1.6
		var w := 30.0 + k * 3.0
		var a := 0.25 - k * 0.012
		var path := PackedVector2Array()
		var x := -20.0
		while x < s.x + 20.0:
			path.append(Vector2(x, y + sin(x / w + _t * (1.2 + k * 0.05) + k) * (1.5 + k * 0.4)))
			x += 12.0
		_scene.draw_polyline(path, Color(0.45, 0.60, 0.75, maxf(a, 0.05)), 1.5 + k * 0.08)
	for k in 10:
		var y := horizon + 8.0 + k * 9.0
		var half := 26.0 - k * 1.5
		_scene.draw_line(Vector2(moon.x - half, y), Vector2(moon.x + half, y), Color(0.95, 0.9, 0.7, 0.35 - k * 0.03), 2.0)
	# The ship: crosses from left to right over the voyage.
	var prog := clampf((_phase_t if _phase == "hold" else (HOLD if _phase == "out" else 0.0)) / HOLD, 0.0, 1.0)
	var sx := lerpf(s.x * 0.22, s.x * 0.62, prog)
	var sy := horizon + 18.0 + sin(_t * 1.6) * 3.0
	var tilt := sin(_t * 1.3) * 0.05
	var xf := Transform2D(tilt, Vector2(sx, sy))
	var hull := PackedVector2Array([Vector2(-70, -6), Vector2(78, -6), Vector2(54, 16), Vector2(-58, 16)])
	_scene.draw_set_transform_matrix(xf)
	_scene.draw_colored_polygon(hull, Color(0.10, 0.07, 0.06))
	_scene.draw_rect(Rect2(-68, -10, 22, 5), Color(0.10, 0.07, 0.06))
	for m in [[-8.0, 84.0, 1.0], [32.0, 66.0, 0.8]]:
		var mx: float = m[0]
		var mh: float = m[1]
		var w: float = m[2]
		_scene.draw_line(Vector2(mx, -6), Vector2(mx, -6 - mh), Color(0.10, 0.07, 0.06), 3.0)
		for sail in [[0.18, 0.42], [0.52, 0.80]]:
			var y0: float = -6 - mh * float(sail[1])
			var y1: float = -6 - mh * float(sail[0])
			var half_w: float = 26.0 * w * (1.15 - float(sail[0]) * 0.5)
			var bil := sin(_t * 0.9) * 2.0
			_scene.draw_colored_polygon(PackedVector2Array([
				Vector2(mx - half_w, y0), Vector2(mx + half_w, y0),
				Vector2(mx + half_w + 5 + bil, y1), Vector2(mx - half_w + 5 + bil, y1)]),
				Color(0.86, 0.82, 0.72))
	_scene.draw_line(Vector2(78, -6), Vector2(112, -20), Color(0.10, 0.07, 0.06), 2.0)
	_scene.draw_circle(Vector2(-64, -14), 3.5, Color(1.0, 0.78, 0.4))
	_scene.draw_set_transform_matrix(Transform2D())
	# A wake behind her.
	for k in 6:
		var wx := sx - 80.0 - k * 26.0
		_scene.draw_line(Vector2(wx, sy + 14 + k), Vector2(wx + 18, sy + 14 + k), Color(0.7, 0.8, 0.9, 0.35 - k * 0.05), 2.0)
