class_name TreasureChest
extends Node3D
## A treasure chest out in the wilds. Walk up to it and it opens: the lid
## swings back, gold and a burst of loot spill out, and it stays open for
## good (the world flag "chest:<id>" is saved).
##
## A chest can be sealed behind something: a cleared camp, a slain
## mini-boss. Sealed chests are chained shut and glow red until the flag
## they wait on is set.
##
## Autoloads are reached by path: this script is compiled by the tests
## before the autoloads exist.

const OPEN_RANGE := 1.9

## Unique id, saved once opened.
var chest_id := ""
## Loot tier: 0 plain, 1 fine (a weapon of Rare or better), 2 grand.
var tier := 0
## A world flag that has to be set before the chest will open ("" = none).
var sealed_by := ""
## What the hero is told while it is sealed.
var sealed_hint := "Sealed."

var opened := false
var _lid: Node3D
var _chains: Node3D
var _glow: OmniLight3D
var _hint_cd := 0.0

func _ready() -> void:
	add_to_group("treasure_chests")
	_build()
	_sync_from_flags()
	var qm := _qm()
	if qm != null:
		qm.connect("flags_changed", _sync_from_flags)

func _qm() -> Node:
	return get_node_or_null("/root/QuestMan")

func is_sealed() -> bool:
	if sealed_by == "":
		return false
	var qm := _qm()
	return qm != null and not bool(qm.call("has_flag", sealed_by))

func _sync_from_flags() -> void:
	var qm := _qm()
	if qm != null and bool(qm.call("has_flag", "chest:" + chest_id)) and not opened:
		opened = true
		_lid.rotation.x = -1.9
	if _chains != null:
		_chains.visible = is_sealed() and not opened
	if _glow != null:
		_glow.visible = not opened
		_glow.light_color = Color(1.0, 0.3, 0.2) if is_sealed() else Color(1.0, 0.78, 0.35)

func _process(delta: float) -> void:
	if opened or not is_visible_in_tree():
		return
	_hint_cd = maxf(0.0, _hint_cd - delta)
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or bool(p.get("dead")):
		return
	var d := Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()
	if d > OPEN_RANGE:
		return
	if is_sealed():
		if _hint_cd <= 0.0:
			_hint_cd = 6.0
			var hud := get_tree().get_first_node_in_group("hud")
			if hud != null and hud.has_method("toast"):
				hud.call("toast", sealed_hint)
		return
	open()

## Open it and spill the loot. Safe to call twice.
func open() -> void:
	if opened:
		return
	opened = true
	var qm := _qm()
	if qm != null:
		qm.call("set_flag", "chest:" + chest_id)
	var tw := create_tween()
	tw.tween_property(_lid, "rotation:x", -1.9, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _glow != null:
		tw.parallel().tween_property(_glow, "light_energy", 0.0, 1.2)
	var audio := get_node_or_null("/root/AudioMan")
	if audio != null:
		audio.call("play", "levelup", 1.4, -6.0)
	HitEffects.burst(get_parent(), global_position + Vector3(0, 1.0, 0), Color(1.0, 0.82, 0.35))
	_spill()

func _spill() -> void:
	var p := get_tree().get_first_node_in_group("player")
	var lvl := int(p.get("level")) if p != null else 1
	var scene := get_tree().current_scene
	var gold := randi_range(15, 30) * (tier + 1) + lvl * 3 * (tier + 1)
	if p != null and p.has_method("add_gold"):
		p.call("add_gold", gold)
		HitEffects.damage_number(scene, global_position + Vector3(0, 1.8, 0), "+%d G" % gold, Color(1.0, 0.75, 0.2))
	var drops: Array = []
	drops.append(preload("res://src/item/potion_drop.gd").new())
	if tier >= 1 or randf() < 0.5:
		var item := preload("res://src/item/item_drop.gd").new()
		item.set("item_id", "ether" if tier < 2 else "elixir")
		item.set("count", 1)
		drops.append(item)
	for i in drops.size():
		var d: Node3D = drops[i]
		d.position = global_position + global_basis.z * 1.1 + Vector3(-0.6 + 1.2 * float(i), 0.1, 0)
		scene.add_child(d)
	if tier >= 1 or randf() < 0.45:
		var floor_r := WeaponDB.RARE if tier >= 1 else WeaponDB.UNCOMMON
		if tier >= 2:
			floor_r = WeaponDB.EPIC
		var w := WeaponDB.roll_drop(lvl + tier, 0.4 * float(tier), floor_r)
		var wd := WeaponDrop.create(w)
		scene.add_child(wd)
		wd.global_position = global_position + global_basis.z * 1.6 + Vector3(0, 0.1, 0)

# ---------------------------------------------------------------- model

func _build() -> void:
	var wood := LandMats.rock("bark", Color(0.46, 0.30, 0.17), Color(0.34, 0.22, 0.13), 1.0, 0.9)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.22, 0.22, 0.24)
	iron.metallic = 0.6
	iron.roughness = 0.45
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.72, 0.25) if tier < 2 else Color(0.85, 0.55, 1.0)
	gold.metallic = 0.8
	gold.roughness = 0.3
	var w := 1.2 if tier < 2 else 1.45
	var dpt := 0.8 if tier < 2 else 0.95
	_box(Vector3(w, 0.62, dpt), Vector3(0, 0.31, 0), wood)
	for bx in [-w * 0.36, w * 0.36]:
		_box(Vector3(0.09, 0.64, dpt + 0.04), Vector3(bx, 0.32, 0), iron)
	# The lid hinges along the back edge.
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.62, -dpt * 0.5)
	add_child(_lid)
	var lid := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = dpt * 0.5
	lm.bottom_radius = dpt * 0.5
	lm.height = w
	lm.radial_segments = 10
	lm.rings = 1
	lid.mesh = lm
	lid.material_override = wood
	lid.rotation.z = PI * 0.5
	lid.scale = Vector3(1, 1, 0.55)
	lid.position = Vector3(0, 0.0, dpt * 0.5)
	_lid.add_child(lid)
	for bx in [-w * 0.36, w * 0.36]:
		var band := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = dpt * 0.52
		bm.bottom_radius = dpt * 0.52
		bm.height = 0.1
		bm.radial_segments = 10
		bm.rings = 1
		band.mesh = bm
		band.material_override = iron
		band.rotation.z = PI * 0.5
		band.scale = Vector3(1, 1, 0.57)
		band.position = Vector3(bx, 0.0, dpt * 0.5)
		_lid.add_child(band)
	var lock := MeshInstance3D.new()
	var km := BoxMesh.new()
	km.size = Vector3(0.18, 0.22, 0.08)
	lock.mesh = km
	lock.material_override = gold
	lock.position = Vector3(0, 0.0, dpt + 0.02)
	_lid.add_child(lock)
	# Chains across a sealed chest.
	_chains = Node3D.new()
	add_child(_chains)
	var chain_mat := StandardMaterial3D.new()
	chain_mat.albedo_color = Color(0.35, 0.33, 0.32)
	chain_mat.emission_enabled = true
	chain_mat.emission = Color(0.6, 0.08, 0.05)
	chain_mat.emission_energy_multiplier = 0.6
	for k in 2:
		var c := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.07, 0.07, dpt + 0.5)
		c.mesh = cm
		c.material_override = chain_mat
		c.position = Vector3(-0.22 + 0.44 * k, 0.66, 0)
		c.rotation.y = 0.35 * (1 - 2 * k)
		_chains.add_child(c)
	_glow = OmniLight3D.new()
	_glow.position = Vector3(0, 1.0, 0.4)
	_glow.light_color = Color(1.0, 0.78, 0.35)
	_glow.light_energy = 0.9 if tier < 2 else 1.4
	_glow.omni_range = 3.5
	_glow.shadow_enabled = false
	add_child(_glow)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(w, 1.0, dpt)
	cs.shape = shape
	cs.position = Vector3(0, 0.5, 0)
	body.add_child(cs)
	add_child(body)

func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
