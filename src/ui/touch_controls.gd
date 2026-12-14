extends CanvasLayer
## On-screen touch controls layer.
## Visible when a touchscreen is available (mobile browsers), or appears
## automatically on the first touch event. Hidden on desktop.
## Uses stylized vector-drawn ActionButtons (no emoji — web fonts lack them).

var _attack_btn: ActionButton
## A touchscreen has been seen (or reported): the controls belong on screen.
var _touch_on := false
const _PauseWatch := preload("res://src/ui/touch_pause_watch.gd")
var _heavy_btn: ActionButton
var _lock_btn: ActionButton
var _sprint_btn: ActionButton

func _ready() -> void:
	layer = 10
	_touch_on = DisplayServer.is_touchscreen_available()
	visible = _touch_on
	_build_buttons()
	# While a menu, the shop or a conversation pauses the game, the
	# sticks and buttons step aside instead of covering it. The watcher
	# keeps running through the pause; the controls themselves do not.
	var watcher := Node.new()
	watcher.process_mode = Node.PROCESS_MODE_ALWAYS
	watcher.set_script(_PauseWatch)
	add_child(watcher)
	# Track stamina, lock-on and sprint state.
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		if player.has_signal("stamina_changed"):
			player.stamina_changed.connect(_on_stamina_changed)
		if player.has_signal("lock_changed"):
			player.lock_changed.connect(func(t): _lock_btn.set_active_glow(t != null))
		if player.has_signal("sprint_changed"):
			player.sprint_changed.connect(_on_sprint_changed)

func _make_button(icon: String, ring: Color, rect: Rect2) -> ActionButton:
	var btn := ActionButton.new()
	btn.icon = icon
	btn.ring_color = ring
	btn.anchor_left = 1.0
	btn.anchor_top = 1.0
	btn.anchor_right = 1.0
	btn.anchor_bottom = 1.0
	btn.offset_left = rect.position.x
	btn.offset_top = rect.position.y
	btn.offset_right = rect.end.x
	btn.offset_bottom = rect.end.y
	add_child(btn)
	return btn

func _build_buttons() -> void:
	# Attack: big, bottom-right. Orange-red ring.
	_attack_btn = _make_button("sword", Color(1.0, 0.45, 0.2),
		Rect2(-156, -156, 108, 108))
	_attack_btn.triggered.connect(_on_attack_pressed)
	# Dodge: left of attack. Violet ring.
	var dodge_btn := _make_button("roll", Color(0.7, 0.5, 1.0),
		Rect2(-256, -136, 88, 88))
	dodge_btn.triggered.connect(_on_dodge_pressed)
	# Sprint: above dodge. Cyan ring, glows when active.
	_sprint_btn = _make_button("fast", Color(0.35, 0.9, 1.0),
		Rect2(-256, -236, 88, 88))
	_sprint_btn.triggered.connect(_on_sprint_pressed)
	# Cast: above attack. Violet-blue ring.
	var cast_btn := _make_button("spark", Color(0.55, 0.45, 1.0),
		Rect2(-146, -256, 88, 88))
	cast_btn.triggered.connect(_on_cast_pressed)
	# Heavy: left of cast, above dodge's row. Gold ring.
	_heavy_btn = _make_button("heavy", Color(1.0, 0.78, 0.3),
		Rect2(-246, -336, 88, 88))
	_heavy_btn.triggered.connect(_on_heavy_pressed)
	# Lock on: top of the stack. Red ring, glows while locked.
	_lock_btn = _make_button("target", Color(1.0, 0.35, 0.3),
		Rect2(-136, -356, 76, 76))
	_lock_btn.triggered.connect(_on_lock_pressed)
	# Potion: left of dodge. Red ring.
	var potion_btn := _make_button("flask", Color(1.0, 0.35, 0.4),
		Rect2(-356, -136, 88, 88))
	potion_btn.triggered.connect(_on_potion_pressed)

func _on_stamina_changed(stamina: float, _max: int) -> void:
	# Dim the attack buttons while there is not enough stamina.
	_attack_btn.set_ready_dim(stamina < 1.0)
	_heavy_btn.set_ready_dim(stamina < 2.0)

func _on_heavy_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("try_heavy"):
		player.try_heavy()

func _on_lock_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("toggle_lock"):
		player.toggle_lock()

func _on_sprint_changed(sprinting: bool) -> void:
	_sprint_btn.set_active_glow(sprinting)

func _on_attack_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("try_attack"):
		player.try_attack()

func _on_dodge_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("try_dodge"):
		player.try_dodge()

func _on_sprint_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("toggle_sprint"):
		player.toggle_sprint()

func _on_potion_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("use_potion"):
		if not player.use_potion():
			AudioMan.play("click", 0.8, -4.0)

func _on_cast_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("cast_spell"):
		player.cast_spell()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and not _touch_on:
		_touch_on = true
		visible = not get_tree().paused
