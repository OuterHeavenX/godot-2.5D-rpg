class_name Breakable
extends Node3D
## Something in the world a blow can break: a clay pot with a few coins
## in it, or a cracked stretch of wall with a hidden nook behind.
##
## The hero's swings and arrows look for the "breakables" group and call
## `hit(damage, heavy)`. A cracked wall only gives to a heavy blow; a pot
## breaks to anything.

signal broken

## "pot" or "wall".
var kind := "pot"
## Saved once broken (walls only: pots come back each visit).
var flag_id := ""
var hits_needed := 1
var heavy_only := false
var size := Vector3(1, 1, 1)

var is_broken := false
var _hits := 0
var _body: StaticBody3D
var _visual: Node3D
var _hint_cd := 0.0

func _ready() -> void:
	add_to_group("breakables")
	if kind == "wall":
		hits_needed = 3
		heavy_only = true
		_build_wall()
		var qm := get_node_or_null("/root/QuestMan")
		if qm != null and flag_id != "" and bool(qm.call("has_flag", flag_id)):
			_set_broken_state()
	else:
		_build_pot()

## Reach test for melee swings: the radius a blow has to land inside.
func hit_radius() -> float:
	return maxf(size.x, size.z) * 0.5 + 0.3

func hit(_damage: float, heavy: bool) -> void:
	if is_broken:
		return
	if heavy_only and not heavy:
		_thunk(true)
		return
	_hits += 1
	if _hits < hits_needed:
		_thunk(false)
		return
	_shatter()

func _thunk(hint: bool) -> void:
	var audio := get_node_or_null("/root/AudioMan")
	if audio != null:
		audio.call("play", "hit", 0.6, -6.0)
	HitEffects.burst(get_parent(), global_position + Vector3(0, size.y * 0.5, 0), Color(0.7, 0.68, 0.62))
	if _visual != null:
		var tw := create_tween()
		tw.tween_property(_visual, "position:x", 0.06, 0.04)
		tw.tween_property(_visual, "position:x", -0.05, 0.05)
		tw.tween_property(_visual, "position:x", 0.0, 0.05)
	if hint and _hint_cd <= 0.0:
		_hint_cd = 1.0
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("toast"):
			hud.call("toast", "The cracked stones shift. A heavy blow might bring them down.")
		get_tree().create_timer(6.0).timeout.connect(func() -> void: _hint_cd = 0.0)

func _shatter() -> void:
	is_broken = true
	var audio := get_node_or_null("/root/AudioMan")
	if audio != null:
		audio.call("play", "bone_die" if kind == "pot" else "foe_thud", 1.3 if kind == "pot" else 0.7, -2.0)
	var col := Color(0.72, 0.45, 0.28) if kind == "pot" else Color(0.6, 0.6, 0.6)
	for i in (2 if kind == "pot" else 5):
		HitEffects.burst(get_parent(), global_position + Vector3(randf_range(-0.4, 0.4), size.y * 0.5, randf_range(-0.4, 0.4)), col)
	if kind == "pot":
		_spill()
		queue_free()
	else:
		var qm := get_node_or_null("/root/QuestMan")
		if qm != null and flag_id != "":
			qm.call("set_flag", flag_id)
		HitEffects.shake(get_tree(), 0.4)
		_set_broken_state()
	broken.emit()

func _set_broken_state() -> void:
	is_broken = true
	if _body != null:
		_body.queue_free()
		_body = null
	if _visual != null:
		_visual.queue_free()
		_visual = null
	# Rubble where the wall stood.
	var rock := LandMats.rock("rock", Color(0.5, 0.5, 0.5), Color(0.38, 0.38, 0.38), 2.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(flag_id)
	for i in 6:
		var mi := MeshInstance3D.new()
		mi.mesh = LandMats.stone_mesh(i, 5)
		mi.material_override = rock
		mi.scale = Vector3.ONE * rng.randf_range(0.25, 0.5)
		mi.position = Vector3(rng.randf_range(-size.x * 0.5, size.x * 0.5), 0.1, rng.randf_range(-0.6, 0.6))
		mi.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)
		add_child(mi)

## A pot holds a few coins and, now and then, a potion.
func _spill() -> void:
	var p := get_tree().get_first_node_in_group("player")
	var scene := get_tree().current_scene
	if p != null and p.has_method("add_gold"):
		var g := randi_range(2, 6) + int(p.get("level"))
		p.call("add_gold", g)
		HitEffects.damage_number(scene, global_position + Vector3(0, 1.4, 0), "+%d G" % g, Color(1.0, 0.75, 0.2))
	if randf() < 0.2:
		var potion: Node3D = preload("res://src/item/potion_drop.gd").new()
		potion.position = global_position + Vector3(0, 0.1, 0)
		scene.add_child(potion)

# ---------------------------------------------------------------- models

func _build_pot() -> void:
	size = Vector3(0.7, 0.8, 0.7)
	_visual = Node3D.new()
	add_child(_visual)
	var clay := StandardMaterial3D.new()
	var tints := [Color(0.66, 0.38, 0.22), Color(0.55, 0.42, 0.30), Color(0.48, 0.30, 0.20)]
	clay.albedo_color = tints[abs(hash(get_instance_id())) % tints.size()]
	clay.roughness = 0.85
	var belly := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.6
	sm.radial_segments = 10
	sm.rings = 6
	belly.mesh = sm
	belly.material_override = clay
	belly.position = Vector3(0, 0.32, 0)
	_visual.add_child(belly)
	var neck := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.16
	nm.bottom_radius = 0.12
	nm.height = 0.22
	nm.radial_segments = 10
	nm.rings = 1
	neck.mesh = nm
	neck.material_override = clay
	neck.position = Vector3(0, 0.66, 0)
	_visual.add_child(neck)
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.33
	bm.bottom_radius = 0.33
	bm.height = 0.05
	bm.radial_segments = 10
	bm.rings = 1
	band.mesh = bm
	var dark := StandardMaterial3D.new()
	dark.albedo_color = clay.albedo_color.darkened(0.45)
	band.material_override = dark
	band.position = Vector3(0, 0.4, 0)
	_visual.add_child(band)
	_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 0.8
	cs.shape = shape
	cs.position = Vector3(0, 0.4, 0)
	_body.add_child(cs)
	add_child(_body)

func _build_wall() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var stone := LandMats.rock("rock", Color(0.48, 0.47, 0.45), Color(0.36, 0.36, 0.35), 2.0, 1.0, 0.3)
	var blocks := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	blocks.mesh = bm
	blocks.material_override = stone
	blocks.position = Vector3(0, size.y * 0.5, 0)
	_visual.add_child(blocks)
	# Cracks: dark seams that glow faintly, so a sharp eye spots them.
	var seam := StandardMaterial3D.new()
	seam.albedo_color = Color(0.08, 0.07, 0.06)
	seam.emission_enabled = true
	seam.emission = Color(0.9, 0.6, 0.25)
	seam.emission_energy_multiplier = 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 7:
		var c := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(rng.randf_range(0.5, 1.3), 0.06, 0.05)
		c.mesh = cm
		c.material_override = seam
		c.position = Vector3(rng.randf_range(-size.x * 0.35, size.x * 0.35), rng.randf_range(0.4, size.y - 0.4), size.z * 0.5 + 0.01)
		c.rotation.z = rng.randf_range(-1.1, 1.1)
		_visual.add_child(c)
	_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = Vector3(0, size.y * 0.5, 0)
	_body.add_child(cs)
	add_child(_body)
