class_name Barrowglen
extends Node3D
## The Barrowglen: a sunken valley below the southern wilds, through a gap
## in the wilderness wall. It makes the first spoke of the world longer
## and gives it places worth finding:
##
##   - a waystone shrine: light it and it heals the party, becomes the
##     place you wake after a fall here, and lets you travel to and from
##     Emberfell's south gate;
##   - a bandit camp on the western shelf, held by three elites, with a
##     chest that opens once the camp is cleared;
##   - an old barrow at the far end, guarded by Ossric the Gravewarden,
##     with a grand chest sealed until he falls;
##   - a nook behind a cracked stretch of cliff (a heavy blow brings it
##     down), with a chest inside;
##   - two plain chests and pots to smash all along the way.
##
## The foes live in GlenSpawner; this script is the land and the things
## lying about on it.

const GATE := Vector3(-13, 0, 70)
const SHRINE_POS := Vector3(-8, 0, 86)
const CAMP_POS := Vector3(-35, 0, 104)
const RUIN_POS := Vector3(2, 0, 124)
const NOOK_POS := Vector3(-46, 0, 126)
const NOOK_WALL_X := -41.6
## Where the hero lands when travelling to the shrine, and wakes after a fall.
const SHRINE_LANDING := Vector3(-8, 0.1, 82.6)
## The matching waystone just inside Emberfell's south gate.
const TOWN_STONE := Vector3(6, 0, 25.5)
const TOWN_LANDING := Vector3(6, 0.1, 22.4)

const X0 := -50.0
const X1 := 20.0
const Z0 := 70.0
const Z1 := 140.0
const JUT_X := -42.0     # the western cliff steps in here south of z=112
const JUT_Z := 112.0

const SHRINE_FLAG := "shrine:glen"
const SHRINE_RANGE := 3.0
const HEAL_COOLDOWN := 20.0

const POTS := [
	Vector3(-11.5, 0, 75.5), Vector3(-15.0, 0, 76.4), Vector3(-5.6, 0, 88.6),
	Vector3(-10.6, 0, 89.2), Vector3(-30.5, 0, 99.8), Vector3(-31.4, 0, 98.6),
	Vector3(-39.6, 0, 108.4), Vector3(-40.4, 0, 99.0), Vector3(-26.0, 0, 109.0),
	Vector3(7.8, 0, 117.0), Vector3(-4.2, 0, 116.4), Vector3(9.4, 0, 131.8),
	Vector3(-5.4, 0, 132.4), Vector3(15.6, 0, 94.6), Vector3(12.4, 0, 90.4),
	Vector3(-44.0, 0, 79.6),
]
## [id, position, yaw, tier, sealed_by, hint]
const CHESTS := [
	["glen_east", Vector3(14.5, 0, 92.0), -PI * 0.5, 0, "", ""],
	["glen_north", Vector3(-44.5, 0, 76.5), PI * 0.5, 0, "", ""],
	["glen_camp", Vector3(-38.5, 0, 108.5), PI * 0.75, 1, "camp:glen",
		"Bandit locks. Clear the camp and they will not be back to stop you."],
	["glen_barrow", Vector3(2, 0, 128.4), PI, 2, "mini:ossric",
		"Grave-iron chains. Whoever set them still walks this barrow."],
	["glen_nook", Vector3(-46.5, 0, 126.0), PI * 0.5, 1, "", ""],
]

var shrine_lit := false
var _flame: Node3D
var _shrine_light: OmniLight3D
var _runes: Array[MeshInstance3D] = []
var _rune_mat: StandardMaterial3D
var _town_glow: Node3D
var _heal_cd := 0.0
var _inside := false
var _pots := {}
var _rock_mat: Material
var _rng := RandomNumberGenerator.new()
## Rocks and trees go out as a few MultiMesh draws, not hundreds of nodes.
var _batch := PropBatch.new()
var _rock_meshes := {}

func _ready() -> void:
	add_to_group("scenery")
	add_to_group("barrowglen")
	set_meta("region", Regions.GLEN)
	_rng.seed = 7070
	_rock_mat = LandMats.rock("rock", Color(0.44, 0.45, 0.43), Color(0.32, 0.34, 0.31), 2.6, 1.0, 0.35)
	_build_ground()
	_build_cliffs()
	_build_paths()
	_build_grass()
	_build_trees()
	_batch.build(self)
	# The cliffs are the valley's skyline: never fade them out.
	for child in get_children():
		if child is MultiMeshInstance3D and String(child.name).begins_with("Batch_glen_rock"):
			(child as MultiMeshInstance3D).visibility_range_end = 0.0
	_build_shrine()
	_build_camp()
	_build_ruin()
	_build_nook()
	_build_chests()
	_respawn_pots()
	_build_town_stone()
	visibility_changed.connect(_on_visibility_changed)
	var qm := _qm()
	if qm != null:
		qm.connect("flags_changed", _sync_flags)
	_sync_flags()

func _qm() -> Node:
	return get_node_or_null("/root/QuestMan")

func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D

## True anywhere down in the valley.
static func contains(p: Vector3) -> bool:
	return p.x > X0 and p.x < X1 and p.z > Z0 + 1.0 and p.z < Z1

func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_respawn_pots()

func _sync_flags() -> void:
	var qm := _qm()
	var lit := qm != null and bool(qm.call("has_flag", SHRINE_FLAG))
	if lit and not shrine_lit:
		shrine_lit = true
	elif not lit:
		shrine_lit = false
	_flame.visible = shrine_lit
	_shrine_light.visible = shrine_lit
	_rune_mat.emission_energy_multiplier = 2.2 if shrine_lit else 0.15
	if _town_glow != null:
		_town_glow.visible = shrine_lit

func _process(delta: float) -> void:
	_heal_cd = maxf(0.0, _heal_cd - delta)
	var p := _player()
	if p == null:
		return
	var pos := p.global_position
	# Entering the valley is worth a banner.
	var inside := contains(pos)
	if inside and not _inside:
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("announce"):
			hud.call("announce", "THE BARROWGLEN")
	_inside = inside
	if Vector2(pos.x - SHRINE_POS.x, pos.z - SHRINE_POS.z).length() < SHRINE_RANGE:
		touch_shrine()
	if shrine_lit and _flame != null:
		_flame.scale = Vector3.ONE * (1.0 + 0.08 * sin(Time.get_ticks_msec() * 0.012))

## Light the waystone (the first time) and mend the party.
func touch_shrine() -> void:
	var qm := _qm()
	var first := not shrine_lit
	if first:
		if qm != null:
			qm.call("set_flag", SHRINE_FLAG)
		shrine_lit = true
		_sync_flags()
		var audio := get_node_or_null("/root/AudioMan")
		if audio != null:
			audio.call("play", "levelup", 1.2, -2.0)
		HitEffects.shockwave(get_parent(), SHRINE_POS, 4.0, Color(0.5, 0.8, 1.0))
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("toast"):
			hud.call("toast", "Waystone lit. You will wake here if you fall in the glen, and can travel here from Emberfell's south gate.")
		get_tree().call_group("autosave", "save_now", "Waystone lit")
	elif _heal_cd > 0.0:
		return
	_heal_cd = HEAL_COOLDOWN
	var p := _player()
	if p != null:
		var hurt := float(p.get("hp")) < float(p.get("max_hp")) - 0.5 or float(p.get("mp")) < float(p.get("max_mp")) - 0.5
		if p.has_method("heal"):
			p.call("heal", float(p.get("max_hp")))
		p.set("mp", float(p.get("max_mp")))
		if p.has_signal("mp_changed"):
			p.emit_signal("mp_changed", float(p.get("mp")), float(p.get("max_mp")))
		if hurt and not first:
			HitEffects.damage_number(get_parent(), p.global_position + Vector3(0, 2.2, 0), "RESTORED", Color(0.55, 0.85, 1.0))
	for c in get_tree().get_nodes_in_group("companions"):
		if c.has_method("heal") and not bool(c.get("knocked_out")):
			c.call("heal", 99999.0)

# ---------------------------------------------------------------- land

func _build_ground() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://src/world/grass_ground.png")
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.4, 0.4, 0.4)
	mat.albedo_color = Color(0.86, 0.92, 0.84)
	mat.roughness = 0.95
	var w := X1 - X0 + 6.0
	var d := Z1 - Z0 + 5.0
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, d)
	mi.mesh = pm
	mi.material_override = mat
	mi.position = Vector3((X0 + X1) * 0.5, 0.0, Z0 + d * 0.5)
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "GlenGround"
	_box(body, Vector3((X0 + X1) * 0.5, -0.5, Z0 + d * 0.5), Vector3(w, 1.0, d))
	add_child(body)

## Rock walls all round the valley, solid behind an invisible box.
func _build_cliffs() -> void:
	var body := StaticBody3D.new()
	body.name = "GlenCliffs"
	add_child(body)
	var h := 9.0
	# West, east and south rims, the shelf west of the wilderness wall,
	# and the jut the nook is cut into.
	_box(body, Vector3(X0 - 0.6, h * 0.5, (Z0 + Z1) * 0.5), Vector3(1.2, h, Z1 - Z0 + 2))
	_box(body, Vector3(X1 + 0.6, h * 0.5, (Z0 + Z1) * 0.5), Vector3(1.2, h, Z1 - Z0 + 2))
	_box(body, Vector3((X0 + X1) * 0.5, h * 0.5, Z1 + 0.6), Vector3(X1 - X0 + 2, h, 1.2))
	_box(body, Vector3((X0 - 30.0) * 0.5, h * 0.5, Z0 + 0.6), Vector3(-30.0 - X0 + 1, h, 1.2))
	_box(body, Vector3((X0 + JUT_X) * 0.5, h * 0.5, (JUT_Z + 121.0) * 0.5), Vector3(JUT_X - X0, h, 121.0 - JUT_Z))
	_box(body, Vector3((X0 + JUT_X) * 0.5, h * 0.5, (131.0 + Z1) * 0.5), Vector3(JUT_X - X0, h, Z1 - 131.0))
	# The rock itself: a wall of boulders, taller to the south.
	var spots: Array = []
	var z := Z0 + 2.0
	while z <= Z1 + 1.0:
		spots.append([Vector3(X0 - 2.5, 0, z), 7.0, 11.0])
		spots.append([Vector3(X1 + 2.5, 0, z), 7.0, 11.0])
		z += 3.6
	var x := X0
	while x <= X1 + 1.0:
		spots.append([Vector3(x, 0, Z1 + 3.0), 13.0, 19.0])
		x += 3.6
	x = X0
	while x <= -31.0:
		spots.append([Vector3(x, 0, Z0 - 1.0), 6.0, 9.0])
		x += 3.6
	# The jut, either side of the nook.
	for zz in [113.5, 117.0, 120.0, 132.0, 135.5, 139.0]:
		spots.append([Vector3(JUT_X - 2.2, 0, zz), 7.0, 10.0])
	for s in spots:
		var hgt := _rng.randf_range(float(s[1]), float(s[2]))
		var wid := _rng.randf_range(4.5, 6.5)
		var scl := Vector3(wid, hgt, wid * _rng.randf_range(0.8, 1.2))
		var pos := (s[0] as Vector3) + Vector3(_rng.randf_range(-0.6, 0.6), -0.4, _rng.randf_range(-0.6, 0.6))
		_add_rock(_rng.randi() % 9, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU) * Basis.from_scale(scl), pos))

## One boulder into the batch. Each stone shape gets its own copy of the
## mesh carrying the cliff material (the shared ones stay untouched).
func _add_rock(shape: int, xform: Transform3D) -> void:
	if not _rock_meshes.has(shape):
		var m := LandMats.stone_mesh(shape, 7).duplicate() as ArrayMesh
		m.surface_set_material(0, _rock_mat)
		_rock_meshes[shape] = m
	_batch.add("glen_rock%d" % shape, _rock_meshes[shape], xform)

## Beaten earth from the gate to the shrine, then on to the camp and the barrow.
func _build_paths() -> void:
	var mat := LandMats.ground("gravel", Color(0.48, 0.40, 0.30), Color(0.38, 0.32, 0.25), 3.0, 0.9, 0.35)
	var legs := [
		[GATE + Vector3(0, 0, -1), SHRINE_POS + Vector3(-1.5, 0, -2.5)],
		[SHRINE_POS + Vector3(-1.5, 0, 2.0), Vector3(-14, 0, 100)],
		[Vector3(-14, 0, 100), CAMP_POS + Vector3(5, 0, 0)],
		[Vector3(-14, 0, 100), Vector3(-4, 0, 112)],
		[Vector3(-4, 0, 112), RUIN_POS + Vector3(0, 0, -8)],
	]
	for leg in legs:
		var a: Vector3 = leg[0]
		var b: Vector3 = leg[1]
		var mid := (a + b) * 0.5
		var length := a.distance_to(b) + 2.0
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(3.0, length)
		mi.mesh = pm
		mi.material_override = mat
		mi.position = Vector3(mid.x, 0.015, mid.z)
		mi.rotation.y = atan2(b.x - a.x, b.z - a.z)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _build_grass() -> void:
	var tuft: Mesh = LandMats.tuft(Color(0.18, 0.30, 0.16), Color(0.50, 0.62, 0.32), 1.2)[0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft
	var xs: Array = []
	for i in 900:
		var p := Vector3(_rng.randf_range(X0 + 1, X1 - 1), 0, _rng.randf_range(Z0 + 1.5, Z1 - 1))
		if p.x < JUT_X and p.z > JUT_Z:
			continue
		var s := _rng.randf_range(0.8, 1.5)
		xs.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), p))
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GlenGrass"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

## A few dark pines and dead trees, kept off the paths and landmarks.
func _build_trees() -> void:
	var body := StaticBody3D.new()
	body.name = "GlenTrees"
	add_child(body)
	var bark := LandMats.rock("bark", Color(0.33, 0.26, 0.20), Color(0.25, 0.20, 0.16), 1.2, 1.0)
	var needles := StandardMaterial3D.new()
	needles.albedo_color = Color(0.13, 0.27, 0.17)
	needles.roughness = 0.95
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.3
	trunk.height = 1.0
	trunk.radial_segments = 6
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 7
	trunk.material = bark
	cone.material = needles
	var placed := 0
	var guard := 0
	while placed < 22 and guard < 400:
		guard += 1
		var p := Vector3(_rng.randf_range(X0 + 2, X1 - 2), 0, _rng.randf_range(Z0 + 4, Z1 - 3))
		if p.x < JUT_X + 1.5 and p.z > JUT_Z - 1.0:
			continue
		if not _clear_of_landmarks(p, 4.5):
			continue
		var s := _rng.randf_range(0.9, 1.5)
		_batch.add("glen_trunk", trunk, Transform3D(Basis.from_scale(Vector3(s, 2.4 * s, s)), p + Vector3(0, 1.2 * s, 0)))
		for k in 3:
			var r := (1.7 - k * 0.42) * s
			_batch.add("pine_cone", cone, Transform3D(Basis.from_scale(Vector3(r, 2.2 * s, r)),
				p + Vector3(0, (2.2 + k * 1.25) * s, 0)))
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.35 * s
		shape.height = 3.0
		cs.shape = shape
		cs.position = p + Vector3(0, 1.5, 0)
		body.add_child(cs)
		placed += 1

func _clear_of_landmarks(p: Vector3, margin: float) -> bool:
	var flat := Vector2(p.x, p.z)
	for spot in [SHRINE_POS, CAMP_POS, RUIN_POS, GATE + Vector3(0, 0, 4)]:
		var r := 4.0 if spot == SHRINE_POS else 11.0
		if spot == GATE + Vector3(0, 0, 4):
			r = 5.0
		if flat.distance_to(Vector2(spot.x, spot.z)) < r + margin:
			return false
	for pot in POTS:
		if flat.distance_to(Vector2(pot.x, pot.z)) < 1.6:
			return false
	for c in CHESTS:
		var cp: Vector3 = c[1]
		if flat.distance_to(Vector2(cp.x, cp.z)) < 3.0:
			return false
	# Off the paths: near the gate→shrine→fork line and the fork→ruin line.
	if _dist_seg(flat, Vector2(GATE.x, GATE.z), Vector2(SHRINE_POS.x, SHRINE_POS.z)) < 3.0:
		return false
	if _dist_seg(flat, Vector2(SHRINE_POS.x, SHRINE_POS.z), Vector2(-14, 100)) < 3.0:
		return false
	if _dist_seg(flat, Vector2(-14, 100), Vector2(CAMP_POS.x, CAMP_POS.z)) < 3.0:
		return false
	if _dist_seg(flat, Vector2(-14, 100), Vector2(RUIN_POS.x, RUIN_POS.z)) < 3.5:
		return false
	return true

static func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
	return p.distance_to(a + ab * t)

# ---------------------------------------------------------------- shrine

func _build_shrine() -> void:
	var root := Node3D.new()
	root.name = "Waystone"
	root.position = SHRINE_POS
	add_child(root)
	var stone := LandMats.rock("paving", Color(0.58, 0.60, 0.64), Color(0.44, 0.46, 0.50), 2.0, 0.9, 0.3)
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 1.5
	bm.bottom_radius = 1.7
	bm.height = 0.35
	bm.radial_segments = 8
	base.mesh = bm
	base.material_override = stone
	base.position = Vector3(0, 0.17, 0)
	root.add_child(base)
	var pillar := MeshInstance3D.new()
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.7, 2.4, 0.7)
	pillar.mesh = pmesh
	pillar.material_override = stone
	pillar.position = Vector3(0, 1.55, 0)
	root.add_child(pillar)
	var bowl := MeshInstance3D.new()
	var bwm := CylinderMesh.new()
	bwm.top_radius = 0.6
	bwm.bottom_radius = 0.3
	bwm.height = 0.3
	bwm.radial_segments = 8
	bowl.mesh = bwm
	bowl.material_override = stone
	bowl.position = Vector3(0, 2.9, 0)
	root.add_child(bowl)
	_rune_mat = StandardMaterial3D.new()
	_rune_mat.albedo_color = Color(0.1, 0.16, 0.24)
	_rune_mat.emission_enabled = true
	_rune_mat.emission = Color(0.45, 0.75, 1.0)
	_rune_mat.emission_energy_multiplier = 0.15
	for side in 4:
		var rune := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.22, 1.4, 0.03)
		rune.mesh = rm
		rune.material_override = _rune_mat
		var ang := side * PI * 0.5
		rune.position = Vector3(sin(ang) * 0.36, 1.6, cos(ang) * 0.36)
		rune.rotation.y = ang
		root.add_child(rune)
		_runes.append(rune)
	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.32
	fm.height = 0.9
	flame.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(0.6, 0.85, 1.0)
	fmat.emission_enabled = true
	fmat.emission = Color(0.5, 0.8, 1.0)
	fmat.emission_energy_multiplier = 3.0
	flame.material_override = fmat
	flame.position = Vector3(0, 3.35, 0)
	root.add_child(flame)
	_flame = flame
	_shrine_light = OmniLight3D.new()
	_shrine_light.light_color = Color(0.55, 0.8, 1.0)
	_shrine_light.light_energy = 2.2
	_shrine_light.omni_range = 9.0
	_shrine_light.position = Vector3(0, 3.2, 0)
	root.add_child(_shrine_light)
	var body := StaticBody3D.new()
	_box(body, Vector3(0, 1.4, 0), Vector3(0.9, 2.8, 0.9))
	root.add_child(body)
	var label := Label3D.new()
	label.text = "Waystone"
	label.font_size = 40
	label.pixel_size = 0.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.modulate = Color(0.75, 0.88, 1.0)
	label.position = Vector3(0, 4.1, 0)
	label.visibility_range_end = 18.0
	root.add_child(label)

## The waystone's twin inside Emberfell's south gate. It lives outside the
## glen's scenery so it shows from the village.
func _build_town_stone() -> void:
	var root := Node3D.new()
	root.name = "TownWaystone"
	root.position = TOWN_STONE
	var stone := LandMats.rock("paving", Color(0.58, 0.60, 0.64), Color(0.44, 0.46, 0.50), 2.0, 0.9, 0.3)
	var pillar := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.6, 1.8, 0.6)
	pillar.mesh = pm
	pillar.material_override = stone
	pillar.position = Vector3(0, 0.9, 0)
	root.add_child(pillar)
	var glow := Node3D.new()
	var orb := MeshInstance3D.new()
	var om := SphereMesh.new()
	om.radius = 0.22
	om.height = 0.44
	orb.mesh = om
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.6, 0.85, 1.0)
	orb.material_override = mat
	orb.position = Vector3(0, 2.05, 0)
	glow.add_child(orb)
	var light := OmniLight3D.new()
	light.light_color = Color(0.55, 0.8, 1.0)
	light.light_energy = 1.2
	light.omni_range = 5.0
	light.position = Vector3(0, 2.0, 0)
	glow.add_child(light)
	root.add_child(glow)
	_town_glow = glow
	var body := StaticBody3D.new()
	_box(body, Vector3(0, 0.9, 0), Vector3(0.7, 1.8, 0.7))
	root.add_child(body)
	get_parent().call_deferred("add_child", root)

# ---------------------------------------------------------------- camp

func _build_camp() -> void:
	var root := Node3D.new()
	root.name = "BanditCamp"
	root.position = CAMP_POS
	add_child(root)
	var body := StaticBody3D.new()
	root.add_child(body)
	# Fire: a ring of stones, logs and a low flame.
	var ring_mat := _rock_mat
	for i in 8:
		var st := MeshInstance3D.new()
		st.mesh = LandMats.stone_mesh(i, 6)
		st.material_override = ring_mat
		st.scale = Vector3(0.45, 0.3, 0.45)
		var ang := TAU * i / 8.0
		st.position = Vector3(cos(ang) * 0.9, 0.05, sin(ang) * 0.9)
		root.add_child(st)
	var log_mat := LandMats.rock("bark", Color(0.32, 0.24, 0.18), Color(0.24, 0.18, 0.14), 1.2, 1.0)
	for i in 3:
		var lg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.1
		lm.bottom_radius = 0.1
		lm.height = 1.1
		lm.radial_segments = 6
		lg.mesh = lm
		lg.material_override = log_mat
		lg.rotation = Vector3(PI * 0.5, TAU * i / 3.0, 0)
		lg.position = Vector3(0, 0.12, 0)
		root.add_child(lg)
	var fire := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.35
	fm.height = 0.8
	fire.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.55, 0.18)
	fire.material_override = fmat
	fire.position = Vector3(0, 0.4, 0)
	root.add_child(fire)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 2.0
	light.omni_range = 10.0
	light.position = Vector3(0, 1.2, 0)
	root.add_child(light)
	# Tents round the fire.
	var cloths := [Color(0.42, 0.18, 0.16), Color(0.30, 0.28, 0.22), Color(0.36, 0.22, 0.14)]
	var tent_at := [Vector3(-5.0, 0, -3.0), Vector3(-4.5, 0, 4.0), Vector3(1.5, 0, -6.0)]
	for i in 3:
		var tent := MeshInstance3D.new()
		var tm := PrismMesh.new()
		tm.size = Vector3(3.0, 2.2, 3.6)
		tent.mesh = tm
		var cm := StandardMaterial3D.new()
		cm.albedo_color = cloths[i]
		cm.roughness = 0.95
		tent.material_override = cm
		var at: Vector3 = tent_at[i]
		tent.position = at + Vector3(0, 1.1, 0)
		tent.rotation.y = atan2(-at.x, -at.z)
		root.add_child(tent)
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.6, 2.0, 3.2)
		cs.shape = shape
		cs.position = at + Vector3(0, 1.0, 0)
		cs.rotation.y = tent.rotation.y
		body.add_child(cs)
	# Crates and a banner pole.
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.32, 0.2)
	for at in [Vector3(4.0, 0, 3.5), Vector3(4.8, 0, 2.6), Vector3(3.2, 0, 4.6)]:
		var crate := MeshInstance3D.new()
		var cm2 := BoxMesh.new()
		cm2.size = Vector3(0.9, 0.9, 0.9)
		crate.mesh = cm2
		crate.material_override = wood
		crate.position = at + Vector3(0, 0.45, 0)
		crate.rotation.y = _rng.randf() * TAU
		root.add_child(crate)
		var ccs := CollisionShape3D.new()
		var cshape := BoxShape3D.new()
		cshape.size = Vector3(0.9, 0.9, 0.9)
		ccs.shape = cshape
		ccs.position = crate.position
		body.add_child(ccs)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.06
	pm.bottom_radius = 0.08
	pm.height = 4.2
	pole.mesh = pm
	pole.material_override = wood
	pole.position = Vector3(5.5, 2.1, -2.0)
	root.add_child(pole)
	var flag := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.4, 0.9)
	flag.mesh = qm
	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = Color(0.5, 0.1, 0.1)
	flag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flag.material_override = flag_mat
	flag.position = Vector3(6.2, 3.6, -2.0)
	root.add_child(flag)

# ---------------------------------------------------------------- barrow

func _build_ruin() -> void:
	var root := Node3D.new()
	root.name = "Barrow"
	root.position = RUIN_POS
	add_child(root)
	var body := StaticBody3D.new()
	root.add_child(body)
	var stone := LandMats.rock("paving", Color(0.50, 0.50, 0.48), Color(0.38, 0.39, 0.37), 2.2, 1.0, 0.4)
	# A broken ring of standing stones.
	for i in 9:
		var ang := TAU * i / 9.0
		if i == 6 or i == 7:
			continue # the gap the path comes in by (north side)
		var hgt := _rng.randf_range(1.4, 3.6) if i % 3 != 0 else _rng.randf_range(0.6, 1.2)
		var pil := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.9, hgt, 0.7)
		pil.mesh = pm
		pil.material_override = stone
		var at := Vector3(cos(ang) * 9.0, hgt * 0.5, sin(ang) * 9.0)
		pil.position = at
		pil.rotation = Vector3(_rng.randf_range(-0.08, 0.08), -ang, _rng.randf_range(-0.08, 0.08))
		root.add_child(pil)
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.9, hgt, 0.7)
		cs.shape = shape
		cs.position = at
		cs.rotation.y = -ang
		body.add_child(cs)
	# The barrow mound, its dark door facing north into the ring.
	var mound := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.is_hemisphere = true
	mound.mesh = sm
	var turf := StandardMaterial3D.new()
	turf.albedo_color = Color(0.22, 0.30, 0.18)
	turf.roughness = 1.0
	mound.material_override = turf
	mound.scale = Vector3(7.0, 4.0, 5.5)
	mound.position = Vector3(0, 0, 11.0)
	root.add_child(mound)
	var mcs := CollisionShape3D.new()
	var mshape := CylinderShape3D.new()
	mshape.radius = 5.5
	mshape.height = 4.0
	mcs.shape = mshape
	mcs.position = Vector3(0, 2.0, 11.0)
	body.add_child(mcs)
	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var postm := BoxMesh.new()
		postm.size = Vector3(0.6, 2.6, 0.6)
		post.mesh = postm
		post.material_override = stone
		post.position = Vector3(side * 1.1, 1.3, 6.0)
		root.add_child(post)
	var lintel := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(3.0, 0.5, 0.8)
	lintel.mesh = lm
	lintel.material_override = stone
	lintel.position = Vector3(0, 2.8, 6.0)
	root.add_child(lintel)
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(1.6, 2.5, 0.2)
	door.mesh = dm
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.02, 0.03)
	door.material_override = dark
	door.position = Vector3(0, 1.25, 6.05)
	root.add_child(door)
	var grave_light := OmniLight3D.new()
	grave_light.light_color = Color(0.5, 0.65, 1.0)
	grave_light.light_energy = 1.4
	grave_light.omni_range = 8.0
	grave_light.position = Vector3(0, 2.0, 5.0)
	root.add_child(grave_light)
	# Gravestones lean about the ring.
	for i in 10:
		var g := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.7, 1.0, 0.18)
		g.mesh = gm
		g.material_override = stone
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(3.5, 7.5)
		var at := Vector3(cos(ang) * r, 0.4, sin(ang) * r)
		if at.z > 3.0 and absf(at.x) < 2.5:
			at.x += 3.0 * signf(at.x + 0.01)
		g.position = at
		g.rotation = Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf() * TAU, _rng.randf_range(-0.2, 0.2))
		root.add_child(g)

# ---------------------------------------------------------------- nook

## A stretch of cracked cliff on the western jut. A heavy blow brings it
## down; behind it a chest has waited a long time.
func _build_nook() -> void:
	var wall: Node3D = preload("res://src/world/breakable.gd").new()
	wall.set("kind", "wall")
	wall.set("flag_id", "wall:glen_nook")
	wall.set("size", Vector3(10.0, 4.0, 1.2))
	wall.name = "CrackedWall"
	wall.position = Vector3(NOOK_WALL_X, 0, (121.0 + 131.0) * 0.5)
	wall.rotation.y = PI * 0.5
	add_child(wall)
	# Roof rocks over the nook so it reads as cut into the cliff.
	for zz in [123.0, 126.0, 129.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = LandMats.stone_mesh(int(zz), 7)
		mi.material_override = _rock_mat
		mi.scale = Vector3(6.0, 5.0, 4.0)
		mi.position = Vector3(X0 - 1.5, 4.0, zz)
		add_child(mi)

# ---------------------------------------------------------------- loot

func _build_chests() -> void:
	for c in CHESTS:
		var chest: Node3D = preload("res://src/world/treasure_chest.gd").new()
		chest.set("chest_id", String(c[0]))
		chest.set("tier", int(c[3]))
		chest.set("sealed_by", String(c[4]))
		if String(c[5]) != "":
			chest.set("sealed_hint", String(c[5]))
		chest.position = c[1]
		chest.rotation.y = float(c[2])
		chest.name = "Chest_" + String(c[0])
		add_child(chest)

## Fresh pots wherever one was broken, each time the glen wakes.
func _respawn_pots() -> void:
	for i in POTS.size():
		var have: Variant = _pots.get(i)
		if have != null and is_instance_valid(have):
			continue
		var pot: Node3D = preload("res://src/world/breakable.gd").new()
		pot.set("kind", "pot")
		pot.position = POTS[i]
		pot.rotation.y = _rng.randf() * TAU
		add_child(pot)
		_pots[i] = pot

func _box(parent: Node, center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = center
	parent.add_child(cs)
