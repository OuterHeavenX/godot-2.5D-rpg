class_name Saltmere
extends Node3D
## Saltmere: a harbour town on a shelf of land under the salt cliffs, the
## hub of Act Two. It lies far to the west of the first land (Regions.LAND2_X)
## and is only built the first time it wakes, so a hero who never sails
## never pays for it.
##
## Layout, in metres from ORIGIN (north is -z, the sea is to the south):
##   the town shelf   x -40..40, z -40..34, with the square at its heart
##   the quay         along z 34, a seawall dropping to the water
##   the long pier    x -2..2, out to z 64; the Grey Gull lies east of it
##   the lighthouse   on its rock at the east end of the quay
##   four roads out   north (the Sunscar Dunes), west (Emberleaf Wood),
##                    east (Glimmerdeep) and the cliff stair (Skyreach),
##                    each closed for now with something in the way.

const ORIGIN := Vector3(Regions.LAND2_X, 0.0, 0.0)
const HALF := 40.0
const NORTH_Z := -40.0
const QUAY_Z := 34.0
const SEA_Y := -1.1
const PIER_HALF := 2.0
const PIER_END := 64.0
const FISH_PIER := Vector2(-24.5, 50.0)  # x centre, seaward end z
const FISH_HALF := 1.5
const SHIP_LOCAL := Vector3(9.6, 0.0, 51.0)
## The boarding prompt on the pier, and where a voyage from Emberfell lands.
const BOARD := ORIGIN + Vector3(0.6, 0.0, 51.0)
const ARRIVE := Regions.LAND2_LANDING
const LIGHTHOUSE := Vector3(31.0, 0.0, 22.0)
const LIGHTHOUSE_R := 4.2
const PLAZA := Vector3(0.0, 0.0, -2.0)
const PLAZA_R := 10.0
const BUILDING_SCALE := 5.0
## Local position, model, collision footprint at 1x (same models as Emberfell).
const BUILDINGS := [
	["res://src/world/buildings/tavern.gltf", Vector3(-17, 0, -15), Vector2(1.17, 1.33)],
	["res://src/world/buildings/market.gltf", Vector3(13, 0, -17), Vector2(1.80, 1.32)],
	["res://src/world/buildings/blacksmith.gltf", Vector3(23, 0, 1), Vector2(1.29, 1.25)],
	["res://src/world/buildings/house_a.gltf", Vector3(-25, 0, 5), Vector2(0.80, 0.86)],
	["res://src/world/buildings/house_b.gltf", Vector3(-11, 0, 15), Vector2(0.87, 1.10)],
	["res://src/world/buildings/house_a.gltf", Vector3(14, 0, 16), Vector2(0.80, 0.86)],
	["res://src/world/buildings/house_b.gltf", Vector3(-29, 0, -27), Vector2(0.87, 1.10)],
	["res://src/world/buildings/house_a.gltf", Vector3(27, 0, -29), Vector2(0.80, 0.86)],
]
## The roads out, each shut for now: [id, local centre, along x?, line].
const ROADS := [
	["dunes", Vector3(0, 0, NORTH_Z), true,
		"A wall of blowing sand closes the dune road. Ysolde says no caravan has crossed in a month."],
	["wood", Vector3(-HALF, 0, -2), false,
		"Great red trees lie fallen across the forest road, and something has woven the gaps shut."],
	["glimmer", Vector3(HALF, 0, -8), false,
		"The cave mouth is boarded over. A cold green light leaks out between the planks."],
	["sky", Vector3(29, 0, NORTH_Z), true,
		"The cliff stair is broken half way up. The wind howls through the gap."],
]
const ROAD_HALF := 4.0
const HINT_RANGE := 7.5
const HINT_COOLDOWN := 8.0

## Saltmere's people. Positions are local to ORIGIN.
const PEOPLE := [
	{
		"name": "Harbormaster Quill",
		"pos": Vector3(3.5, 0, 28),
		"dialogue": ["Every hull that ties up here, I log. Every hull that doesn't come back, I log that too.",
			"Mind the edge of the quay. The water's colder than it looks, and it looks cold."],
		"tunic": Color(0.25, 0.30, 0.42), "kaykit": "Knight", "wanders": false,
	},
	{
		"name": "Captain Brisa",
		"pos": Vector3(1.0, 0, 57.5),
		"dialogue": ["The Gull's yours whenever you want her. Emberfell's three days east.",
			"Stand at the gangplank and say the word."],
		"tunic": Color(0.22, 0.34, 0.50), "kaykit": "Rogue", "wanders": false,
	},
	{
		"name": "Nessa",
		"pos": Vector3(-6, 0, 27),
		"dialogue": ["Fresh off the boats, or near enough."],
		"tunic": Color(0.55, 0.32, 0.30), "kaykit": "Mage", "wanders": false,
		"shop_title": "MERCHANT'S WARES",
	},
	{
		"name": "Torvald",
		"pos": Vector3(23, 0, 9.5),
		"dialogue": ["Anchors, chain, harpoons. Swords, if you ask nicely."],
		"tunic": Color(0.36, 0.30, 0.26), "kaykit": "Barbarian", "wanders": false,
		"shop_title": "BLACKSMITH'S FORGE",
	},
	{
		"name": "Dalla",
		"pos": Vector3(-17, 0, -6.5),
		"dialogue": ["A bed and a bowl of chowder. That's the Gull's Rest."],
		"tunic": Color(0.48, 0.38, 0.22), "kaykit": "Mage", "wanders": false,
		"shop_title": "THE GULL'S REST",
		"shop_items": [
			{"name": "Rest", "price": 60, "desc": "Full HP restore, a bed that sways a little"},
			{"name": "Ale", "price": 12, "desc": "Restores 25 HP, salt-rimmed"},
			{"name": "Potion", "price": 55, "desc": "Restores 50 HP"},
		],
	},
	{
		"name": "Ysolde",
		"pos": Vector3(5.5, 0, -33),
		"dialogue": ["The caravans don't move while the storm blows. I don't move either. We wait together.",
			"Past the storm the dunes run all the way to the Sunscar. Something big moves under that sand."],
		"tunic": Color(0.62, 0.48, 0.28), "kaykit": "Rogue", "wanders": false,
	},
	{
		"name": "Old Gull",
		"pos": Vector3(-10, 0, 4),
		"dialogue": ["Sixty years at sea and they named me after a bird. I've stopped minding.",
			"West road goes to the Emberleaf. Red trees, red all year. Folk go in to pick the berries and come out a week later thinking it was an hour."],
		"tunic": Color(0.30, 0.36, 0.40), "kaykit": "Barbarian", "wanders": true,
	},
	{
		"name": "Tamsin",
		"pos": Vector3(8, 0, 6),
		"dialogue": ["I light the lamps! All of them! Except the big one. Nobody's lit the big one since I was little.",
			"There's a cave east where the mushrooms glow. Mum says if you can see the glow, it can see you."],
		"tunic": Color(0.70, 0.55, 0.25), "kaykit": "Rogue", "wanders": true,
	},
	{
		"name": "Fisher Ode",
		"pos": Vector3(-24.5, 0, 46),
		"dialogue": ["Shh. They're biting. Or they were.",
			"Look up on a clear day and you'll see stones floating over the north cliffs. Skyreach, they call it. Nobody's been up in years."],
		"tunic": Color(0.32, 0.40, 0.30), "kaykit": "Knight", "wanders": false,
	},
	{
		"name": "Sister Lark",
		"pos": Vector3(26.5, 0, 25.5),
		"dialogue": ["I keep the lighthouse. Kept. There is nothing to keep without the flame.",
			"The flame went out the night your Crown fell, three seasons ago. I don't think that was a coincidence."],
		"tunic": Color(0.80, 0.80, 0.84), "kaykit": "Mage", "wanders": false,
	},
]

var _built := false
var _rng := RandomNumberGenerator.new()
var _hint_cd := {}
var _poll := 0.0
var _lamp_light: OmniLight3D
var _lamp_mat: StandardMaterial3D
var _beam: MeshInstance3D

func _ready() -> void:
	add_to_group("scenery")
	add_to_group("saltmere")
	set_meta("region", Regions.PORT)
	# Hidden until the region runtime wakes it; waking builds it.
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	get_node("/root/QuestMan").quests_changed.connect(_sync_lighthouse)

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree() and not _built:
		build()

## Build the town now if it has not been built yet.
func build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = 90210
	_build_ground()
	_build_sea()
	_build_quay_and_piers()
	_build_walls()
	_build_cliffs()
	_build_buildings()
	_build_plaza()
	_build_stalls()
	_build_lighthouse()
	_build_roads()
	_build_lamps()
	_build_dressing()
	_build_ship()
	_build_people()
	_sync_lighthouse()

func is_built() -> bool:
	return _built

static func to_world(local: Vector3) -> Vector3:
	return ORIGIN + local

## True for a world point on the town shelf, the quay or a pier.
static func is_walkable(p: Vector3) -> bool:
	var l := p - ORIGIN
	if absf(l.x) <= HALF and l.z >= NORTH_Z and l.z <= QUAY_Z:
		return true
	if absf(l.x) <= PIER_HALF and l.z <= PIER_END:
		return true
	return absf(l.x - FISH_PIER.x) <= FISH_HALF and l.z <= FISH_PIER.y

# --------------------------------------------------------------- helpers

func _mat(col: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(col, 0.4)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

func _mesh(mesh: Mesh, mat: Material, local: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = ORIGIN + local
	mi.rotation = rot
	mi.scale = scl
	add_child(mi)
	return mi

func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _cyl(bottom: float, top: float, h: float, sides := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = bottom
	c.top_radius = top
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c

func _xf(local: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot) * Basis.from_scale(scl), ORIGIN + local)

func _mm(mesh: Mesh, mat: Material, xforms: Array, shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## A solid, invisible box in local coordinates.
func _wall(body: StaticBody3D, local: Vector3, size: Vector3, yaw := 0.0) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = ORIGIN + local
	cs.rotation.y = yaw
	body.add_child(cs)

func _body(name_: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = name_
	add_child(b)
	return b

# --------------------------------------------------------------- land

func _build_ground() -> void:
	# Dark earth far under everything inland, so no gap shows the void.
	var skirt := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(520.0, 300.0)
	skirt.mesh = pm
	skirt.material_override = _mat(Color(0.20, 0.18, 0.15), 1.0)
	skirt.position = ORIGIN + Vector3(0, -0.32, -116.0)
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(skirt)
	# The shelf: sandy gravel, a little grass at the foot of the cliffs.
	var shelf := MeshInstance3D.new()
	var sm := PlaneMesh.new()
	sm.size = Vector2(HALF * 2.0 + 24.0, QUAY_Z - NORTH_Z + 14.0)
	shelf.mesh = sm
	shelf.material_override = LandMats.ground("gravel", Color(0.76, 0.66, 0.48), Color(0.62, 0.53, 0.38), 4.0, 0.9)
	shelf.position = ORIGIN + Vector3(0, 0.0, (QUAY_Z + NORTH_Z - 14.0) * 0.5)
	shelf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shelf)
	var body := _body("SaltmereGround")
	_wall(body, Vector3(0, -0.5, (QUAY_Z + NORTH_Z - 10.0) * 0.5), Vector3(HALF * 2.0 + 20.0, 1.0, QUAY_Z - NORTH_Z + 10.0))
	# Sea grass along the cliff foot.
	var tuft: Mesh = LandMats.tuft(Color(0.30, 0.34, 0.20), Color(0.66, 0.66, 0.42), 1.1)[0]
	var xfs := []
	for k in 320:
		var lp := Vector3(_rng.randf_range(-HALF + 1, HALF - 1), 0, _rng.randf_range(NORTH_Z + 1, QUAY_Z - 3))
		var edge := minf(HALF - absf(lp.x), lp.z - NORTH_Z)
		if edge > 9.0 and _rng.randf() < 0.7:
			continue
		if _under_building(lp, 1.5) or Vector2(lp.x - PLAZA.x, lp.z - PLAZA.z).length() < PLAZA_R + 1.0:
			continue
		xfs.append(_xf(lp, Vector3(0, _rng.randf() * TAU, 0), Vector3.ONE * _rng.randf_range(0.8, 1.4)))
	if not xfs.is_empty():
		_mm(tuft, null, xfs, false)

func _under_building(lp: Vector3, margin: float) -> bool:
	for b in BUILDINGS:
		var c: Vector3 = b[1]
		var fp: Vector2 = b[2] * BUILDING_SCALE * 0.5
		if absf(lp.x - c.x) < fp.x + margin and absf(lp.z - c.z) < fp.y + margin:
			return true
	if Vector2(lp.x - LIGHTHOUSE.x, lp.z - LIGHTHOUSE.z).length() < LIGHTHOUSE_R + margin:
		return true
	return false

func _build_sea() -> void:
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(700.0, 420.0)
	pm.subdivide_width = 1
	sea.mesh = pm
	sea.material_override = LandMats.water(Color(0.05, 0.16, 0.24), Color(0.55, 0.66, 0.72), 0.86, 0.12)
	sea.position = ORIGIN + Vector3(0, SEA_Y, QUAY_Z + 210.0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	var bed := MeshInstance3D.new()
	var bm := PlaneMesh.new()
	bm.size = Vector2(700.0, 420.0)
	bed.mesh = bm
	bed.material_override = _mat(Color(0.05, 0.08, 0.09), 1.0)
	bed.position = ORIGIN + Vector3(0, SEA_Y - 2.5, QUAY_Z + 210.0)
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bed)
	# Far rocky islets on the horizon.
	var rock := LandMats.rock("rock", Color(0.30, 0.32, 0.36), Color(0.22, 0.24, 0.28), 3.0, 1.0)
	for i in 7:
		var lp := Vector3(_rng.randf_range(-220, 220), SEA_Y - 1.0, _rng.randf_range(130, 260))
		var s := _rng.randf_range(10.0, 26.0)
		_mesh(LandMats.stone_mesh(820 + i, 6), rock, lp, Vector3(0, _rng.randf() * TAU, 0),
			Vector3(s * 1.6, s * _rng.randf_range(0.5, 0.9), s))

func _build_quay_and_piers() -> void:
	var stone := LandMats.rock("paving", Color(0.55, 0.54, 0.50), Color(0.42, 0.42, 0.40), 2.0, 0.9, 0.3)
	var wood := LandMats.rock("bark", Color(0.40, 0.31, 0.22), Color(0.30, 0.23, 0.16), 1.0, 0.9)
	var dark := LandMats.rock("bark", Color(0.20, 0.16, 0.12), Color(0.15, 0.12, 0.09), 1.0, 1.0)
	# The quay: a paved strip and the seawall face below it.
	_mesh(_box(Vector3(HALF * 2.0 + 10.0, 0.2, 6.0)), stone, Vector3(0, 0.0, QUAY_Z - 3.0))
	_mesh(_box(Vector3(HALF * 2.0 + 10.0, 3.0, 1.2)), stone, Vector3(0, -1.5, QUAY_Z + 0.5))
	# Bollards along the edge.
	var bollards := []
	var x := -HALF + 2.0
	while x < HALF:
		if absf(x) > PIER_HALF + 1.0 and absf(x - FISH_PIER.x) > FISH_HALF + 1.0:
			bollards.append(_xf(Vector3(x, 0.4, QUAY_Z - 0.4)))
		x += 6.0
	_mm(_cyl(0.22, 0.18, 0.6, 8), _mat(Color(0.16, 0.16, 0.18), 0.5, 0.6), bollards)
	# Piers: decks on piles.
	var piles := []
	for pier in [[0.0, PIER_HALF, PIER_END], [FISH_PIER.x, FISH_HALF, FISH_PIER.y]]:
		var cx: float = pier[0]
		var hw: float = pier[1]
		var end_z: float = pier[2]
		var length := end_z - QUAY_Z
		_mesh(_box(Vector3(hw * 2.0, 0.2, length)), wood, Vector3(cx, 0.0, QUAY_Z + length * 0.5))
		var z := QUAY_Z + 3.0
		while z < end_z:
			for side in [-1.0, 1.0]:
				piles.append(_xf(Vector3(cx + side * (hw + 0.1), -1.0, z)))
			z += 4.0
		# Seams across the boards.
		var seams := []
		z = QUAY_Z + 0.3
		while z < end_z:
			seams.append(_xf(Vector3(cx, 0.105, z)))
			z += 0.6
		_mm(_box(Vector3(hw * 2.0, 0.01, 0.04)), dark, seams, false)
	_mm(_cyl(0.18, 0.2, 2.6, 6), dark, piles)
	# Collision: the quay edge (gaps at the piers), pier rails and ends.
	var body := _body("QuayWalls")
	var gaps := [[-PIER_HALF, PIER_HALF], [FISH_PIER.x - FISH_HALF, FISH_PIER.x + FISH_HALF]]
	var x0 := -HALF - 8.0
	for g in [gaps[1], gaps[0], [HALF + 8.0, HALF + 8.0]]:
		var a: float = g[0]
		if a > x0:
			_wall(body, Vector3((x0 + a) * 0.5, 1.5, QUAY_Z + 0.4), Vector3(a - x0, 3.0, 0.6))
		x0 = g[1]
	for pier in [[0.0, PIER_HALF, PIER_END], [FISH_PIER.x, FISH_HALF, FISH_PIER.y]]:
		var cx: float = pier[0]
		var hw: float = pier[1]
		var end_z: float = pier[2]
		var length := end_z - QUAY_Z
		for side in [-1.0, 1.0]:
			_wall(body, Vector3(cx + side * (hw + 0.25), 1.5, QUAY_Z + length * 0.5 + 0.3), Vector3(0.5, 3.0, length))
		_wall(body, Vector3(cx, 1.5, end_z + 0.25), Vector3(hw * 2.0 + 1.0, 3.0, 0.5))
		# The pier's own floor: the shelf collider stops at the quay.
		_wall(body, Vector3(cx, -0.4, QUAY_Z + length * 0.5), Vector3(hw * 2.0, 0.8, length))
	# Rowboats tied off the fishing pier.
	for k in 3:
		var bz := 38.0 + k * 4.0
		var boat := _mesh(_box(Vector3(1.3, 0.45, 3.2)), wood, Vector3(FISH_PIER.x - 3.0, SEA_Y + 0.2, bz),
			Vector3(0, _rng.randf_range(-0.2, 0.2), 0))
		boat.scale = Vector3(1, 1, 1)
		_mesh(_box(Vector3(1.0, 0.12, 2.8)), dark, Vector3(FISH_PIER.x - 3.0, SEA_Y + 0.4, bz),
			Vector3(0, boat.rotation.y, 0))

func _build_walls() -> void:
	# The edge of the shelf. Each road out is shut by its own blocker in
	# _build_roads, so the walls here run unbroken.
	var body := _body("ShelfWalls")
	_wall(body, Vector3(-HALF - 0.5, 2.0, (QUAY_Z + NORTH_Z) * 0.5), Vector3(1.0, 4.0, QUAY_Z - NORTH_Z + 2.0))
	_wall(body, Vector3(HALF + 0.5, 2.0, (QUAY_Z + NORTH_Z) * 0.5), Vector3(1.0, 4.0, QUAY_Z - NORTH_Z + 2.0))
	_wall(body, Vector3(0, 2.0, NORTH_Z - 0.5), Vector3(HALF * 2.0 + 2.0, 4.0, 1.0))

func _build_cliffs() -> void:
	# A ring of salt cliffs around the shelf, open to the sea, with the
	# road gaps left clear so the eye follows each one out.
	var rock := LandMats.rock("rock", Color(0.56, 0.53, 0.48), Color(0.42, 0.40, 0.37), 3.0, 1.0, 0.2)
	var groups := {}
	var spots := []
	for i in 22:
		spots.append(Vector3(-HALF - 6.0 - _rng.randf_range(0, 6), 0, lerpf(QUAY_Z + 2.0, NORTH_Z - 6.0, i / 21.0)))
		spots.append(Vector3(HALF + 6.0 + _rng.randf_range(0, 6), 0, lerpf(QUAY_Z + 2.0, NORTH_Z - 6.0, i / 21.0)))
	for i in 26:
		spots.append(Vector3(lerpf(-HALF - 8.0, HALF + 8.0, i / 25.0), 0, NORTH_Z - 6.0 - _rng.randf_range(0, 6)))
	for lp in spots:
		var blocked := false
		for road in ROADS:
			var c: Vector3 = road[1]
			if Vector2(lp.x - c.x, lp.z - c.z).length() < 10.0:
				blocked = true
		if blocked:
			continue
		var seed := 840 + _rng.randi() % 5
		var h := _rng.randf_range(9.0, 18.0)
		var w := _rng.randf_range(8.0, 13.0)
		groups.get_or_add(seed, []).append(_xf(lp + Vector3(0, -1.0, 0),
			Vector3(0, _rng.randf() * TAU, 0), Vector3(w, h, w * 0.8)))
	# A taller second rank behind, so the cliffs read as a wall of land.
	for i in 30:
		var t := i / 29.0
		var lp: Vector3
		if t < 0.33:
			lp = Vector3(-HALF - 20.0, 0, lerpf(QUAY_Z, NORTH_Z - 20.0, t * 3.0))
		elif t < 0.66:
			lp = Vector3(lerpf(-HALF - 20.0, HALF + 20.0, (t - 0.33) * 3.0), 0, NORTH_Z - 20.0)
		else:
			lp = Vector3(HALF + 20.0, 0, lerpf(NORTH_Z - 20.0, QUAY_Z, (t - 0.66) * 3.0))
		var seed := 850 + i % 4
		var h := _rng.randf_range(20.0, 34.0)
		groups.get_or_add(seed, []).append(_xf(lp + Vector3(_rng.randf_range(-4, 4), -2.0, _rng.randf_range(-4, 4)),
			Vector3(0, _rng.randf() * TAU, 0), Vector3(16, h, 14)))
	for seed in groups:
		_mm(LandMats.stone_mesh(seed, 7), rock, groups[seed])

func _build_buildings() -> void:
	var body := _body("SaltmereHouses")
	for spec in BUILDINGS:
		var packed := load(String(spec[0])) as PackedScene
		if packed == null:
			continue
		var inst := packed.instantiate() as Node3D
		var lp: Vector3 = spec[1]
		inst.position = ORIGIN + lp
		inst.scale = Vector3.ONE * BUILDING_SCALE
		add_child(inst)
		inst.add_to_group("cam_occluder")
		var fp: Vector2 = spec[2] * BUILDING_SCALE * 0.92
		_wall(body, lp + Vector3(0, 2.0, 0), Vector3(fp.x, 4.0, fp.y))

func _build_plaza() -> void:
	var paving := LandMats.ground("paving", Color(0.62, 0.60, 0.55), Color(0.50, 0.49, 0.45), 2.4, 0.9)
	var disc := _cyl(PLAZA_R, PLAZA_R, 0.06, 40)
	_mesh(disc, paving, PLAZA + Vector3(0, 0.03, 0))
	# Streets from the square to the quay and to each road.
	for seg in [[PLAZA, Vector3(0, 0, QUAY_Z - 4.0)], [PLAZA, Vector3(0, 0, NORTH_Z)],
			[PLAZA, Vector3(-HALF, 0, -2)], [PLAZA, Vector3(HALF, 0, -8)], [Vector3(0, 0, NORTH_Z + 6), Vector3(29, 0, NORTH_Z)]]:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var mid := (a + b) * 0.5
		var len := a.distance_to(b)
		_mesh(_box(Vector3(3.6, 0.04, len)), paving, mid + Vector3(0, 0.02, 0),
			Vector3(0, atan2(b.x - a.x, b.z - a.z), 0))
	# The anchor fountain.
	var stone := LandMats.rock("paving", Color(0.62, 0.62, 0.60), Color(0.50, 0.50, 0.49), 1.6, 0.9)
	var iron := _mat(Color(0.18, 0.20, 0.22), 0.45, 0.7)
	_mesh(_cyl(3.0, 3.0, 0.7, 12), stone, PLAZA + Vector3(0, 0.35, 0))
	_mesh(_cyl(2.6, 2.6, 0.05, 12), LandMats.water(Color(0.08, 0.22, 0.30), Color(0.6, 0.7, 0.75), 0.8, 0.1),
		PLAZA + Vector3(0, 0.62, 0))
	_mesh(_cyl(0.6, 0.6, 1.2, 8), stone, PLAZA + Vector3(0, 1.0, 0))
	_mesh(_box(Vector3(0.28, 3.0, 0.28)), iron, PLAZA + Vector3(0, 2.9, 0))
	_mesh(_box(Vector3(1.6, 0.22, 0.24)), iron, PLAZA + Vector3(0, 3.9, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.18
	ring.outer_radius = 0.32
	ring.rings = 12
	ring.ring_segments = 6
	_mesh(ring, iron, PLAZA + Vector3(0, 4.55, 0), Vector3(PI * 0.5, 0, 0))
	var arm := TorusMesh.new()
	arm.inner_radius = 1.1
	arm.outer_radius = 1.38
	arm.rings = 20
	arm.ring_segments = 6
	var hook := _mesh(arm, iron, PLAZA + Vector3(0, 1.85, 0), Vector3(PI * 0.5, 0, 0))
	hook.scale = Vector3(1, 1, 0.6)
	var body := _body("Fountain")
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 3.0
	cyl.height = 3.0
	cs.shape = cyl
	cs.position = ORIGIN + PLAZA + Vector3(0, 1.5, 0)
	body.add_child(cs)

func _build_stalls() -> void:
	# Market stalls along the quay, striped awnings in harbour colours.
	var wood := LandMats.rock("bark", Color(0.42, 0.32, 0.22), Color(0.32, 0.24, 0.17), 1.0, 0.9)
	var colors := [Color(0.70, 0.22, 0.20), Color(0.18, 0.36, 0.58), Color(0.78, 0.60, 0.22), Color(0.22, 0.48, 0.40)]
	var cream := _mat(Color(0.90, 0.86, 0.76), 0.95)
	var fish := _mat(Color(0.62, 0.68, 0.72), 0.35, 0.4)
	var body := _body("Stalls")
	var stall_x := [-14.0, -6.0, 8.0, 16.0]
	for i in stall_x.size():
		var sx: float = stall_x[i]
		var z := QUAY_Z - 4.5
		var stripe := _mat(colors[i], 0.95)
		_mesh(_box(Vector3(3.4, 0.9, 1.4)), wood, Vector3(sx, 0.45, z))
		for p in [Vector3(-1.6, 1.2, -0.65), Vector3(1.6, 1.2, -0.65), Vector3(-1.6, 1.2, 0.65), Vector3(1.6, 1.2, 0.65)]:
			_mesh(_box(Vector3(0.12, 2.4, 0.12)), wood, Vector3(sx, 0, z) + p)
		for k in 6:
			var mat: Material = stripe if k % 2 == 0 else cream
			_mesh(_box(Vector3(0.6, 0.06, 2.0)), mat, Vector3(sx - 1.5 + k * 0.6, 2.45, z + 0.1), Vector3(0.22, 0, 0))
		# Wares on the counter.
		for k in 4:
			_mesh(_box(Vector3(0.5, 0.08, 0.18)), fish, Vector3(sx - 1.0 + k * 0.6, 0.95, z + _rng.randf_range(-0.3, 0.3)),
				Vector3(0, _rng.randf_range(-0.4, 0.4), 0))
		_wall(body, Vector3(sx, 1.0, z), Vector3(3.6, 2.0, 1.6))
	# Crates, barrels and sacks from the Emberfell props.
	var props := [
		["res://src/world/props/barrel.gltf", [Vector3(-19, 0, 30), Vector3(-18.2, 0, 31), Vector3(20, 0, 30.5), Vector3(-30, 0, -10)]],
		["res://src/world/props/crate_A_big.gltf", [Vector3(-21, 0, 31), Vector3(4, 0, 31), Vector3(22, 0, 31.2)]],
		["res://src/world/props/crate_A_small.gltf", [Vector3(5, 0, 32), Vector3(-21.5, 0, 29.6)]],
		["res://src/world/props/sack.gltf", [Vector3(-3.2, 0, 31.5), Vector3(12, 0, 31.6), Vector3(-30.5, 0, -8.8)]],
		["res://src/world/props/pallet.gltf", [Vector3(26, 0, 12), Vector3(-6, 0, -35)]],
		["res://src/world/props/resource_lumber.gltf", [Vector3(27, 0, 7)]],
		["res://src/world/props/weaponrack.gltf", [Vector3(19, 0, 8)]],
		["res://src/world/props/wheelbarrow.gltf", [Vector3(-8, 0, -33)]],
	]
	for entry in props:
		var packed := load(String(entry[0])) as PackedScene
		if packed == null:
			continue
		for lp in entry[1]:
			var inst := packed.instantiate() as Node3D
			inst.position = ORIGIN + lp
			inst.rotation.y = _rng.randf() * TAU
			inst.scale = Vector3.ONE * 2.2
			add_child(inst)

func _build_lighthouse() -> void:
	var rock := LandMats.rock("rock", Color(0.46, 0.45, 0.42), Color(0.34, 0.33, 0.31), 2.4, 1.0, 0.3)
	var white := LandMats.rock("paving", Color(0.86, 0.85, 0.80), Color(0.74, 0.73, 0.69), 1.4, 0.7)
	var red := _mat(Color(0.62, 0.16, 0.14), 0.7)
	var iron := _mat(Color(0.16, 0.17, 0.19), 0.45, 0.7)
	var c := LIGHTHOUSE
	_mesh(LandMats.stone_mesh(877, 8), rock, c + Vector3(0, -0.6, 0), Vector3.ZERO,
		Vector3(LIGHTHOUSE_R * 2.4, 2.2, LIGHTHOUSE_R * 2.4))
	_mesh(_cyl(2.4, 2.0, 1.2, 12), white, c + Vector3(0, 0.9, 0))
	_mesh(_cyl(1.9, 1.35, 12.0, 12), white, c + Vector3(0, 7.5, 0))
	for y in [4.0, 8.5]:
		_mesh(_cyl(1.82 - y * 0.035, 1.75 - y * 0.035, 1.3, 12), red, c + Vector3(0, y, 0))
	_mesh(_cyl(1.9, 1.9, 0.3, 12), iron, c + Vector3(0, 13.6, 0))
	_lamp_mat = _glow(Color(0.25, 0.25, 0.22), 0.0)
	_mesh(_cyl(1.1, 1.1, 1.6, 8), _lamp_mat, c + Vector3(0, 14.6, 0))
	_mesh(_cyl(1.3, 0.2, 1.2, 8), red, c + Vector3(0, 16.0, 0))
	# A door on the town side, and the rail round the gallery.
	_mesh(_box(Vector3(1.1, 2.0, 0.2)), iron, c + Vector3(-1.6, 2.4, 0.9), Vector3(0, -0.9, 0))
	var rail := TorusMesh.new()
	rail.inner_radius = 1.95
	rail.outer_radius = 2.05
	rail.rings = 24
	rail.ring_segments = 4
	_mesh(rail, iron, c + Vector3(0, 14.3, 0))
	# The beam: a long faint cone that turns once the flame is lit.
	var cone := _cyl(0.4, 3.5, 34.0, 10)
	var beam_mat := _mat(Color(1.0, 0.92, 0.65))
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.albedo_color = Color(1.0, 0.92, 0.65, 0.10)
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam = MeshInstance3D.new()
	_beam.mesh = cone
	_beam.material_override = beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pivot := Node3D.new()
	pivot.name = "BeamPivot"
	pivot.position = ORIGIN + c + Vector3(0, 14.6, 0)
	add_child(pivot)
	pivot.add_child(_beam)
	_beam.rotation.z = PI * 0.5
	_beam.position = Vector3(17.0, 0, 0)
	_beam.visible = false
	_lamp_light = OmniLight3D.new()
	_lamp_light.light_color = Color(1.0, 0.85, 0.55)
	_lamp_light.light_energy = 0.0
	_lamp_light.omni_range = 26.0
	_lamp_light.position = ORIGIN + c + Vector3(0, 14.6, 0)
	add_child(_lamp_light)
	var body := _body("Lighthouse")
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 2.4
	cyl.height = 6.0
	cs.shape = cyl
	cs.position = ORIGIN + c + Vector3(0, 3.0, 0)
	body.add_child(cs)

## The flame burns once Sister Lark's lamp has been seen to.
static func lighthouse_lit() -> bool:
	# Looked up, not named: this class is compiled before the autoloads
	# exist when a tool script loads it.
	var qm := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("QuestMan")
	return qm != null and int(qm.get_state("the_dark_lamp")) == QuestDB.State.TURNED_IN

func _sync_lighthouse() -> void:
	if _lamp_mat == null:
		return
	var lit := lighthouse_lit()
	_lamp_mat.albedo_color = Color(1.0, 0.86, 0.5) if lit else Color(0.25, 0.25, 0.22)
	_lamp_mat.emission = Color(1.0, 0.80, 0.42)
	_lamp_mat.emission_energy_multiplier = 4.0 if lit else 0.0
	_lamp_light.light_energy = 2.2 if lit else 0.0
	_beam.visible = lit

func _process(delta: float) -> void:
	if _beam != null and _beam.visible:
		(_beam.get_parent() as Node3D).rotation.y += delta * 0.6
	_poll += delta
	if _poll < 0.3:
		return
	_poll = 0.0
	_road_hints()

# --------------------------------------------------------------- roads

func _build_roads() -> void:
	var body := _body("RoadBlocks")
	var wood := LandMats.rock("bark", Color(0.40, 0.30, 0.20), Color(0.30, 0.22, 0.15), 1.0, 0.9)
	for road in ROADS:
		var id := String(road[0])
		var c: Vector3 = road[1]
		var along_x: bool = road[2]
		var out := Vector3(0, 0, -1) if along_x else Vector3(signf(c.x), 0, 0)
		# Road surface running out of the gap.
		var road_mat := LandMats.ground("gravel", Color(0.66, 0.58, 0.44), Color(0.52, 0.46, 0.36), 3.0, 0.9)
		var span := Vector3(ROAD_HALF * 2.0, 0.04, 18.0) if along_x else Vector3(18.0, 0.04, ROAD_HALF * 2.0)
		_mesh(_box(span), road_mat, c + out * 9.0 + Vector3(0, 0.03, 0))
		# The blocker itself.
		match id:
			"dunes":
				_build_dune_gate(c, wood)
			"wood":
				_build_fallen_trees(c)
			"glimmer":
				_build_cave_mouth(c, wood)
			"sky":
				_build_cliff_stair(c)
		var size := Vector3(ROAD_HALF * 2.0 + 2.0, 4.0, 1.2) if along_x else Vector3(1.2, 4.0, ROAD_HALF * 2.0 + 2.0)
		_wall(body, c + out * 0.8 + Vector3(0, 2.0, 0), size)

func _build_dune_gate(c: Vector3, wood: Material) -> void:
	# A timber gate on the caravan road, and the storm beyond it.
	for side in [-1.0, 1.0]:
		_mesh(_box(Vector3(0.7, 5.0, 0.7)), wood, c + Vector3(side * 4.4, 2.5, 0))
	_mesh(_box(Vector3(9.6, 0.6, 0.7)), wood, c + Vector3(0, 4.8, 0))
	for k in 8:
		_mesh(_box(Vector3(0.9, 3.6, 0.25)), wood, c + Vector3(-3.5 + k, 1.8, 0.1),
			Vector3(0, 0, _rng.randf_range(-0.03, 0.03)))
	_mesh(_box(Vector3(8.4, 0.3, 0.3)), wood, c + Vector3(0, 2.6, 0.3), Vector3(0, 0, 0.42))
	# Dunes and the sand wall past the gate.
	var sand := LandMats.rock("ash", Color(0.80, 0.66, 0.44), Color(0.68, 0.55, 0.36), 4.0, 0.7)
	for k in 7:
		var lp := c + Vector3(_rng.randf_range(-14, 14), -0.6, -_rng.randf_range(10, 30))
		var s := _rng.randf_range(6.0, 12.0)
		_mesh(LandMats.stone_mesh(861 + k % 3, 7), sand, lp, Vector3(0, _rng.randf() * TAU, 0), Vector3(s * 1.4, s * 0.35, s))
	var storm := GPUParticles3D.new()
	storm.amount = 90
	storm.lifetime = 3.0
	storm.preprocess = 3.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12, 4, 6)
	pm.direction = Vector3(1, 0.1, 0)
	pm.spread = 15.0
	pm.initial_velocity_min = 6.0
	pm.initial_velocity_max = 10.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	storm.process_material = pm
	var grain := QuadMesh.new()
	grain.size = Vector2(1.6, 0.5)
	var gm := _mat(Color(0.86, 0.72, 0.48))
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.86, 0.72, 0.48, 0.35)
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	grain.material = gm
	storm.draw_pass_1 = grain
	storm.position = ORIGIN + c + Vector3(-6, 3, -12)
	storm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(storm)
	# A haze sheet: the storm wall itself.
	var wall := _mat(Color(0.82, 0.66, 0.44))
	wall.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wall.albedo_color = Color(0.82, 0.66, 0.44, 0.55)
	wall.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(40, 16)
	_mesh(q, wall, c + Vector3(0, 6, -24))

func _build_fallen_trees(c: Vector3) -> void:
	# Red-barked giants down across the forest road, crimson canopy behind.
	var bark := LandMats.rock("bark", Color(0.45, 0.20, 0.14), Color(0.32, 0.14, 0.10), 1.3, 1.0)
	var leaves := _mat(Color(0.70, 0.18, 0.12), 0.9)
	var leaves2 := _mat(Color(0.86, 0.38, 0.14), 0.9)
	for k in 3:
		var y := 0.7 + k * 0.9
		_mesh(_cyl(0.8, 0.7, 13.0, 8), bark, c + Vector3(-1.5 - k * 1.2, y, _rng.randf_range(-1, 1)),
			Vector3(PI * 0.5, _rng.randf_range(-0.25, 0.25), 0))
	# Webbing in the gaps: pale strands.
	var web := _mat(Color(0.92, 0.90, 0.86, 0.5), 0.6)
	web.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	web.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in 5:
		_mesh(_box(Vector3(0.02, 2.6, 0.04)), web, c + Vector3(-1.0, 1.6, -3.5 + k * 1.7),
			Vector3(_rng.randf_range(-0.6, 0.6), 0, 0))
	var trunk := []
	var crowns := []
	var crowns2 := []
	for k in 16:
		var lp := c + Vector3(-_rng.randf_range(6, 26), 0, _rng.randf_range(-16, 16))
		var h := _rng.randf_range(7, 13)
		trunk.append(_xf(lp + Vector3(0, h * 0.5, 0), Vector3.ZERO, Vector3(1, h, 1)))
		var crown := _xf(lp + Vector3(0, h + 1.0, 0), Vector3(0, _rng.randf() * TAU, 0), Vector3.ONE * _rng.randf_range(3.5, 5.5))
		(crowns if k % 3 else crowns2).append(crown)
	_mm(_cyl(0.5, 0.35, 1.0, 7), bark, trunk)
	var blob := SphereMesh.new()
	blob.radius = 1.0
	blob.height = 1.6
	blob.radial_segments = 8
	blob.rings = 4
	_mm(blob, leaves, crowns)
	_mm(blob, leaves2, crowns2)

func _build_cave_mouth(c: Vector3, wood: Material) -> void:
	var rock := LandMats.rock("rock", Color(0.42, 0.42, 0.44), Color(0.30, 0.30, 0.33), 2.6, 1.0, 0.3)
	# An arch of rock with a dark mouth, boarded over.
	_mesh(LandMats.stone_mesh(870, 7), rock, c + Vector3(7, -1, 0), Vector3(0, 0.4, 0), Vector3(12, 14, 18))
	var mouth := _mat(Color(0.02, 0.03, 0.03), 1.0)
	_mesh(_box(Vector3(0.4, 5.0, 7.0)), mouth, c + Vector3(1.8, 2.5, 0))
	for k in 6:
		_mesh(_box(Vector3(0.2, 0.5, 7.6)), wood, c + Vector3(1.4, 0.6 + k * 0.8, 0),
			Vector3(_rng.randf_range(-0.08, 0.08), 0, 0))
	# The glow leaking out, and a few mushrooms either side.
	var glow := _glow(Color(0.35, 0.95, 0.65), 2.2)
	var cap := _glow(Color(0.30, 0.85, 0.75), 1.6)
	var stems := []
	var caps := []
	for k in 9:
		var lp := c + Vector3(_rng.randf_range(-1.5, 1.0), 0, _rng.randf_range(-6, 6))
		if absf(lp.z - c.z) < 3.8:
			lp.z = c.z + signf(lp.z - c.z + 0.01) * _rng.randf_range(3.9, 6.0)
		var h := _rng.randf_range(0.4, 1.1)
		stems.append(_xf(lp + Vector3(0, h * 0.5, 0), Vector3.ZERO, Vector3(1, h, 1)))
		caps.append(_xf(lp + Vector3(0, h, 0), Vector3.ZERO, Vector3.ONE * _rng.randf_range(0.6, 1.2)))
	_mm(_cyl(0.07, 0.06, 1.0, 5), _mat(Color(0.8, 0.85, 0.78)), stems)
	var dome := SphereMesh.new()
	dome.radius = 0.35
	dome.height = 0.35
	dome.is_hemisphere = true
	dome.radial_segments = 8
	dome.rings = 3
	_mm(dome, cap, caps, false)
	for k in 3:
		_mesh(_box(Vector3(0.05, 0.4, 1.2)), glow, c + Vector3(1.25, 1.0 + k * 1.2, _rng.randf_range(-2.5, 2.5)))
	var light := OmniLight3D.new()
	light.light_color = Color(0.4, 1.0, 0.7)
	light.light_energy = 1.0
	light.omni_range = 6.0
	light.position = ORIGIN + c + Vector3(-0.5, 1.5, 0)
	add_child(light)

func _build_cliff_stair(c: Vector3) -> void:
	# Steps cut up the cliff face, broken half way, and floating stones
	# high above: Skyreach.
	var stone := LandMats.rock("paving", Color(0.58, 0.56, 0.52), Color(0.46, 0.45, 0.42), 1.5, 0.9)
	var rock := LandMats.rock("rock", Color(0.52, 0.50, 0.47), Color(0.40, 0.38, 0.36), 3.0, 1.0)
	for k in 9:
		if k == 6:
			continue  # the broken step
		_mesh(_box(Vector3(5.0, 0.7, 1.6)), stone, c + Vector3(0, 0.35 + k * 0.7, -1.0 - k * 1.5))
	_mesh(LandMats.stone_mesh(880, 6), rock, c + Vector3(0, 3.6, -7.0), Vector3(0, 0, 0.9), Vector3(1.4, 1.0, 1.0))
	for k in 5:
		var lp := c + Vector3(_rng.randf_range(-20, 20), _rng.randf_range(24, 34), -_rng.randf_range(22, 40))
		var s := _rng.randf_range(4.0, 8.0)
		_mesh(LandMats.stone_mesh(881 + k, 6), rock, lp, Vector3(PI, _rng.randf() * TAU, 0), Vector3(s, s * 1.4, s))
		_mesh(_box(Vector3(s * 0.8, 0.3, s * 0.8)), stone, lp + Vector3(0, 0.2, 0))

func _road_hints() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var lp := player.global_position - ORIGIN
	for road in ROADS:
		var c: Vector3 = road[1]
		if Vector2(lp.x - c.x, lp.z - c.z).length() > HINT_RANGE:
			continue
		var id := String(road[0])
		var now := float(Time.get_ticks_msec()) * 0.001
		if now - float(_hint_cd.get(id, -100.0)) < HINT_COOLDOWN:
			continue
		_hint_cd[id] = now
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("toast"):
			hud.toast(String(road[3]))

# --------------------------------------------------------------- life

func _build_lamps() -> void:
	var iron := _mat(Color(0.14, 0.14, 0.16), 0.5, 0.6)
	var glow := _glow(Color(1.0, 0.78, 0.45), 2.6)
	var posts := []
	var heads := []
	var spots := [Vector3(-8, 0, -8), Vector3(8, 0, 4), Vector3(-3, 0, 31), Vector3(3, 0, 31),
		Vector3(-14, 0, 22), Vector3(18, 0, -6), Vector3(-26, 0, -14), Vector3(3, 0, -30),
		Vector3(1.6, 0, 44), Vector3(-1.6, 0, 58), Vector3(25, 0, 30)]
	for lp in spots:
		posts.append(_xf(lp + Vector3(0, 1.6, 0)))
		heads.append(_xf(lp + Vector3(0, 3.35, 0)))
	_mm(_cyl(0.08, 0.1, 3.2, 6), iron, posts)
	_mm(_box(Vector3(0.36, 0.46, 0.36)), glow, heads, false)
	# A few real lights: the square, the pier head, the inn door.
	for lp in [Vector3(-8, 0, -8), Vector3(3, 0, 31), Vector3(-1.6, 0, 58), Vector3(-14, 0, 22)]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.75, 0.45)
		l.light_energy = 1.3
		l.omni_range = 9.0
		l.position = ORIGIN + lp + Vector3(0, 3.4, 0)
		add_child(l)

func _build_dressing() -> void:
	# Nets drying on frames, coiled rope, gulls on the bollards.
	var wood := LandMats.rock("bark", Color(0.40, 0.31, 0.22), Color(0.30, 0.23, 0.16), 1.0, 0.9)
	var net := _mat(Color(0.30, 0.36, 0.34, 0.75), 0.9)
	net.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net.cull_mode = BaseMaterial3D.CULL_DISABLED
	for lp in [Vector3(-30, 0, 24), Vector3(-34, 0, 14)]:
		for side in [-1.0, 1.0]:
			_mesh(_box(Vector3(0.15, 2.4, 0.15)), wood, lp + Vector3(side * 2.0, 1.2, 0))
		_mesh(_box(Vector3(4.0, 0.12, 0.12)), wood, lp + Vector3(0, 2.35, 0))
		_mesh(_box(Vector3(3.8, 1.9, 0.02)), net, lp + Vector3(0, 1.4, 0), Vector3(0.05, 0, 0))
	var gull_body := _mat(Color(0.92, 0.92, 0.90), 0.8)
	var gulls := []
	for k in 6:
		var x := _rng.randf_range(-HALF + 4, HALF - 4)
		gulls.append(_xf(Vector3(x, 0.78, QUAY_Z - 0.4), Vector3(0, _rng.randf() * TAU, 0)))
	var gull := SphereMesh.new()
	gull.radius = 0.16
	gull.height = 0.26
	gull.radial_segments = 6
	gull.rings = 3
	_mm(gull, gull_body, gulls)

func _build_ship() -> void:
	# Saltmere's sea is a metre below the quay: she rides lower here.
	var ship := ShipModel.new(SEA_Y + 0.4)
	ship.position = ORIGIN + SHIP_LOCAL
	# Alongside the pier, bow out to sea.
	add_child(ship)
	# The gangplank.
	var wood := LandMats.rock("bark", Color(0.40, 0.31, 0.22), Color(0.30, 0.23, 0.16), 1.0, 0.9)
	_mesh(_box(Vector3(5.6, 0.12, 1.2)), wood, Vector3(PIER_HALF + 2.4, 0.4, SHIP_LOCAL.z), Vector3(0, 0, 0.1))

func _build_people() -> void:
	var villager_script := preload("res://src/npc/villager.gd")
	for data in PEOPLE:
		var v: Node3D = villager_script.new()
		v.position = ORIGIN + data["pos"]
		v.set("npc_name", data["name"])
		v.set("dialogue", data["dialogue"])
		v.set("tunic_color", data["tunic"])
		v.set("wanders", data["wanders"])
		v.set("kaykit_model", data["kaykit"])
		if data.has("shop_title"):
			v.set("shop_title", data["shop_title"])
		if data.has("shop_items"):
			v.set("shop_items", data["shop_items"])
		add_child(v)
