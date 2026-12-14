class_name TouchScroll
extends Node
## Finger scrolling for a ScrollContainer.
##
## The project turns off "emulate mouse from touch" (the joystick and the
## attack buttons need real multi-touch), and with it off a
## ScrollContainer never sees a drag: on a phone the menu's long pages
## simply would not move. This listens for the touch itself: a finger
## that goes down inside the scroll area and travels past a small dead
## zone drags the page, and lets it glide on a little when it lifts.
##
## A drag must never press what it started on. A Button fires on any
## touch lift once it was pressed (it tracks "inside" from mouse motion
## only), so when a drag begins the button under the finger is reset:
## a disable/enable blink clears its press, and the lift does nothing.
##
##   TouchScroll.attach(scroll_container)          # up and down
##   TouchScroll.attach(tab_strip, true)            # side to side

const DEAD_ZONE := 14.0
const FRICTION := 5.0

var _scroll: ScrollContainer
var _horizontal := false
var _finger := -1
var _start := Vector2.ZERO
var _travel := 0.0
var _dragging := false
var _velocity := 0.0
var _last_ms := 0

static func attach(scroll: ScrollContainer, horizontal := false) -> TouchScroll:
	var ts := TouchScroll.new()
	ts.name = "TouchScroll"
	ts._scroll = scroll
	ts._horizontal = horizontal
	ts.process_mode = Node.PROCESS_MODE_ALWAYS
	scroll.add_child(ts)
	return ts

## True while a finger is dragging the page (taps are not taps then).
func is_dragging() -> bool:
	return _dragging

func _input(event: InputEvent) -> void:
	if _scroll == null or not _scroll.is_visible_in_tree():
		_finger = -1
		_dragging = false
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _finger == -1 and _scroll.get_global_rect().has_point(t.position):
				_finger = t.index
				_start = t.position
				_travel = 0.0
				_dragging = false
				_velocity = 0.0
				_last_ms = Time.get_ticks_msec()
		elif t.index == _finger:
			_finger = -1
			if _dragging:
				_dragging = false
				# A finger that rested before lifting means "stop here".
				if Time.get_ticks_msec() - _last_ms > 120:
					_velocity = 0.0
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index != _finger:
			return
		var step := d.relative.x if _horizontal else d.relative.y
		_travel += absf(step)
		if not _dragging and _travel > DEAD_ZONE:
			_dragging = true
			_cancel_press(_scroll, _start)
		if _dragging:
			_move(-step)
			var now := Time.get_ticks_msec()
			var dt := maxf(float(now - _last_ms), 1.0) / 1000.0
			_last_ms = now
			# Smoothed: one jerky sample should not fling the page.
			_velocity = lerpf(_velocity, -step / dt, 0.4)
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if _finger != -1 or _scroll == null:
		return
	if absf(_velocity) < 20.0:
		_velocity = 0.0
		return
	_move(_velocity * delta)
	_velocity *= exp(-FRICTION * delta)

func _move(by: float) -> void:
	if _horizontal:
		_scroll.scroll_horizontal += int(round(by))
	else:
		_scroll.scroll_vertical += int(round(by))

## Clears the press of any button under the point the drag started at.
func _cancel_press(node: Node, at: Vector2) -> void:
	for child in node.get_children():
		var c := child as Control
		if c == null or not c.is_visible_in_tree() or not c.get_global_rect().has_point(at):
			continue
		if c is BaseButton and not (c as BaseButton).disabled:
			(c as BaseButton).disabled = true
			(c as BaseButton).disabled = false
		_cancel_press(c, at)
