extends RegionSpawner
## The Barrowglen's foes: the dead and the desperate that roam the valley,
## the bandit elites holding the camp on its western shelf, and Ossric in
## his barrow. Wakes only near the glen itself.
##
## The camp's elites come back each time the glen wakes, but clearing the
## camp the first time sets "camp:glen" and unseals the camp chest. Ossric
## stays dead once slain ("mini:ossric").

const SKELETON_SCENE := preload("res://src/enemy/skeleton.tscn")
const BANDIT_SCENE := preload("res://src/enemy/shadow_bandit.tscn")
const WARDEN_SCENE := preload("res://src/enemy/gravewarden.tscn")
const SLIME_SCRIPT := preload("res://src/enemy/slime.gd")
const WISP_SCRIPT := preload("res://src/enemy/wisp.gd")

const CAMP_FLAG := "camp:glen"
const CAMP_AFFIXES := ["burning", "shielded", "swift"]

# [kind, scene/script, count, x_min, x_max, z_min, z_max, hp_mult, dmg_mult]
const POPULATIONS := [
	["scene", SKELETON_SCENE, 4, -24.0, 14.0, 90.0, 118.0, 1.1, 1.05],
	["script", SLIME_SCRIPT, 2, -30.0, -4.0, 80.0, 96.0, 1.0, 1.0],
	["script", WISP_SCRIPT, 2, -10.0, 16.0, 100.0, 134.0, 1.0, 1.0],
]

var camp_foes: Array[Node] = []
var warden: Node = null

func _ready() -> void:
	region = Regions.GLEN
	populations = POPULATIONS
	roam_min = Vector2(-47, 75)
	roam_max = Vector2(17, 137)
	avoid_lake = false
	super._ready()
	add_to_group("glen_spawner")

func wake() -> void:
	if awake:
		return
	super.wake()
	_spawn_camp()
	_spawn_warden()

func sleep() -> void:
	if not awake:
		return
	super.sleep()
	for f in camp_foes:
		if is_instance_valid(f):
			f.queue_free()
	camp_foes.clear()
	if warden != null and is_instance_valid(warden):
		warden.queue_free()
	warden = null

func _qm() -> Node:
	return get_node_or_null("/root/QuestMan")

## Keep roaming foes off the shrine, the camp and the barrow.
func _pick_spawn_pos(spec: Array) -> Vector3:
	for attempt in 10:
		var p := super._pick_spawn_pos(spec)
		var flat := Vector2(p.x, p.z)
		if flat.distance_to(Vector2(Barrowglen.SHRINE_POS.x, Barrowglen.SHRINE_POS.z)) < 9.0:
			continue
		if flat.distance_to(Vector2(Barrowglen.CAMP_POS.x, Barrowglen.CAMP_POS.z)) < 12.0:
			continue
		if flat.distance_to(Vector2(Barrowglen.RUIN_POS.x, Barrowglen.RUIN_POS.z)) < 10.0:
			continue
		return p
	return Vector3(-4, 0.1, 108)

func _spawn_camp() -> void:
	camp_foes.clear()
	var lvl := _player_level()
	for i in CAMP_AFFIXES.size():
		var foe := BANDIT_SCENE.instantiate() as CharacterBody3D
		var ang := TAU * float(i) / CAMP_AFFIXES.size() + 0.4
		foe.position = Barrowglen.CAMP_POS + Vector3(cos(ang) * 4.0, 0.1, sin(ang) * 4.0)
		# They hold their camp: a tight leash round the fire.
		foe.set("roam_min", Vector2(Barrowglen.CAMP_POS.x - 9.0, Barrowglen.CAMP_POS.z - 9.0))
		foe.set("roam_max", Vector2(Barrowglen.CAMP_POS.x + 9.0, Barrowglen.CAMP_POS.z + 9.0))
		foe.set("avoid_lake", false)
		if foe.has_method("scale_to_level"):
			foe.call("scale_to_level", lvl + 1)
		foe.connect("died", _on_camp_foe_died)
		add_child(foe)
		var core: Variant = foe.get("core")
		if core != null:
			core.call("make_elite", String(CAMP_AFFIXES[i]))
		camp_foes.append(foe)

func _on_camp_foe_died(_who: Variant = null) -> void:
	kills += 1
	kills_changed.emit(kills)
	for f in camp_foes:
		if is_instance_valid(f) and not bool(f.get("dead")):
			return
	var qm := _qm()
	if qm != null and not bool(qm.call("has_flag", CAMP_FLAG)):
		qm.call("set_flag", CAMP_FLAG)
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("announce"):
			hud.call("announce", "BANDIT CAMP CLEARED")

func _spawn_warden() -> void:
	var qm := _qm()
	if qm != null and bool(qm.call("has_flag", "mini:ossric")):
		return
	var w := WARDEN_SCENE.instantiate() as CharacterBody3D
	w.position = Barrowglen.RUIN_POS + Vector3(0, 0.1, 0.0)
	w.set("roam_min", Vector2(Barrowglen.RUIN_POS.x - 11.0, Barrowglen.RUIN_POS.z - 11.0))
	w.set("roam_max", Vector2(Barrowglen.RUIN_POS.x + 11.0, Barrowglen.RUIN_POS.z + 9.0))
	w.set("avoid_lake", false)
	if w.has_method("scale_to_level"):
		w.call("scale_to_level", _player_level())
	w.connect("died", _on_warden_died)
	add_child(w)
	warden = w

func _on_warden_died(_who: Variant = null) -> void:
	kills += 1
	kills_changed.emit(kills)
