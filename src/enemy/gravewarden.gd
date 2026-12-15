extends "res://src/enemy/skeleton.gd"
## Ossric, the Gravewarden: keeper of the barrow at the bottom of the
## Barrowglen. A mini-boss: a big, slow skeleton knight in grave-iron who
## shows on the boss bar and drops a boss's loot, but guards no region.
##
## Twice in the fight he calls the barrow's dead up around him. Slain, he
## sets the world flag "mini:ossric", which unseals the barrow's chest and
## keeps him in his grave for good.
##
## Not in the "boss" group on purpose: that group means a region's key
## boss (quest and save code read it), so he joins "miniboss" instead.

const BOSS_NAME := "OSSRIC, THE GRAVEWARDEN"
const FLAG := "mini:ossric"
const RAISE_AT := [0.66, 0.33]
const ADD_SCENE := preload("res://src/enemy/skeleton.tscn")

var boss_name := BOSS_NAME

var _raises_done := 0
var _adds: Array[Node] = []

func _init() -> void:
	display_name = "Ossric"
	phase_marks = RAISE_AT.duplicate()
	max_hp = 230.0
	walk_speed = 1.6
	chase_speed = 3.3
	turn_speed = 5.0
	aggro_range = 14.0
	attack_range = 2.9
	attack_damage = 22.0
	attack_cooldown = 2.0
	windup_time = 0.85
	xp_reward = 420
	gold_min = 120
	gold_max = 180
	hit_reach = 1.5
	special_move = "slam"
	sound_kit = "bone"
	kit_pitch = 0.7
	voice_pitch = 0.5
	drops = [["elixir", 1.0, 1, 1], ["bone_shard", 1.0, 3, 5]]

func _ready() -> void:
	super._ready()
	add_to_group("miniboss")
	scale = Vector3(1.65, 1.65, 1.65)
	_tint_rig(Color(0.55, 0.62, 0.70))
	_build_nameplate()
	died.connect(_on_ossric_died)

func _build_nameplate() -> void:
	var plate := Label3D.new()
	plate.text = BOSS_NAME
	plate.font_size = 44
	plate.pixel_size = 0.002
	plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plate.modulate = Color(0.75, 0.85, 1.0)
	plate.outline_size = 10
	plate.outline_modulate = Color(0, 0, 0, 0.9)
	plate.position = Vector3(0, 2.5, 0)
	plate.visibility_range_end = 26.0
	add_child(plate)

func take_damage(amount: float, from_pos: Vector3, info := {}) -> void:
	super.take_damage(amount, from_pos, info)
	if dead or _raises_done >= RAISE_AT.size():
		return
	if hp / maxf(1.0, max_hp) <= float(RAISE_AT[_raises_done]):
		_raises_done += 1
		_raise_dead()

## Two of the barrow's dead claw up out of the ground beside him.
func _raise_dead() -> void:
	var audio := get_node_or_null("/root/AudioMan")
	if audio != null:
		audio.call("play", "foe_roar", 0.6, 0.0)
	HitEffects.shockwave(get_parent(), global_position, 5.0, Color(0.6, 0.75, 1.0))
	var lvl := 1
	var p := _player()
	if p != null:
		lvl = int(p.get("level"))
	for i in 2:
		var add := ADD_SCENE.instantiate() as CharacterBody3D
		var side := -1.0 if i == 0 else 1.0
		var right := global_transform.basis.x.normalized()
		add.position = global_position + right * side * 2.6 + Vector3(0, 0.1, 0)
		add.set("roam_min", roam_min)
		add.set("roam_max", roam_max)
		add.set("avoid_lake", false)
		get_parent().add_child(add)
		if add.has_method("scale_to_level"):
			add.call("scale_to_level", lvl)
		_adds.append(add)

func _on_ossric_died(_who: Variant = null) -> void:
	var qm := get_node_or_null("/root/QuestMan")
	if qm != null:
		qm.call("set_flag", FLAG)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("announce"):
		hud.call("announce", "THE GRAVEWARDEN FALLS")
	# His raised dead go back into the ground with him.
	for a in _adds:
		if is_instance_valid(a) and not bool(a.get("dead")) and a.has_method("take_damage"):
			a.call("take_damage", 99999.0, a.global_position, {})
