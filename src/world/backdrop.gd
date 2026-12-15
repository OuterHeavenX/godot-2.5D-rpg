extends Node3D
## What lies beyond the walls. The camera rides low behind the hero now,
## so it sees past every wall: a flat edge of ground, then night. This
## puts dark earth under the whole map and a forest of silhouettes all
## round the outside of the playable land, tinted to each region (frosted
## in the north, ashen in the west, drowned in the fen), and lets the fog
## swallow it. Purely visual: nothing here collides or is ever reached.

## The playable land, a few metres past its walls. Nothing is planted in
## here. The vault is a box of its own far to the south; it is kept clear.
const PLAY := [
	[Regions.TOWN, Rect2(-33, -33, 66, 66)],
	[Regions.SOUTH, Rect2(-33, 27, 108, 51)],
	[Regions.SOUTH, Rect2(-53, 68, 76, 75)], # the Barrowglen
	[Regions.NORTH, Rect2(-33, -306, 66, 276)],
	[Regions.WEST, Rect2(-306, -33, 276, 66)],
	[Regions.EAST, Rect2(30, -33, 276, 66)],
]
const VAULT_CLEAR := Rect2(-48, 150, 96, 240)
## How deep the forest runs outside the walls, and how far apart.
const BAND := 34.0
const STEP := 5.0
const CHUNK := 96.0
const SKIRT_Y := -0.3

const TINT := {
	Regions.TOWN: Color(0.10, 0.17, 0.13),
	Regions.SOUTH: Color(0.09, 0.15, 0.12),
	Regions.NORTH: Color(0.30, 0.36, 0.42),
	Regions.WEST: Color(0.20, 0.16, 0.14),
	Regions.EAST: Color(0.10, 0.16, 0.13),
}

## Mountain ridges past the forest, per region: [rock, peak, snow].
const RIDGE_TINT := {
	Regions.TOWN: [Color(0.10, 0.13, 0.14), Color(0.30, 0.35, 0.40), 0.0],
	Regions.SOUTH: [Color(0.10, 0.13, 0.13), Color(0.28, 0.33, 0.36), 0.0],
	Regions.NORTH: [Color(0.18, 0.20, 0.26), Color(0.40, 0.44, 0.52), 1.0],
	Regions.WEST: [Color(0.18, 0.13, 0.12), Color(0.44, 0.35, 0.30), 0.0],
	Regions.EAST: [Color(0.09, 0.13, 0.12), Color(0.26, 0.33, 0.31), 0.0],
}
## Two ranges: [distance past the walls, lowest, highest, haze density].
const RIDGES := [
	[BAND + 16.0, 16.0, 38.0, 0.006],
	[BAND + 52.0, 34.0, 74.0, 0.004],
]
const RIDGE_STEP := 4.0

func _ready() -> void:
	add_to_group("backdrop")
	_build_skirt()
	_build_forest()
	_build_ridges()
	_build_sky()

## Dark earth a little under every region's own ground, so a gap, a
## sleeping neighbour or the edge of a region never shows the void.
func _build_skirt() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Skirt"
	var pm := PlaneMesh.new()
	# x stops short of the interiors, which are built past x = 400.
	pm.size = Vector2(720.0, 760.0)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.07, 0.09, 0.08)
	mat.roughness = 1.0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, SKIRT_Y, 20.0)
	add_child(mi)

## A low-poly pine: two stacked cones, unit height.
static func _pine_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := CylinderMesh.new()
	low.top_radius = 0.0
	low.bottom_radius = 0.34
	low.height = 0.62
	low.radial_segments = 6
	low.rings = 0
	var high := CylinderMesh.new()
	high.top_radius = 0.0
	high.bottom_radius = 0.24
	high.height = 0.5
	high.radial_segments = 6
	high.rings = 0
	st.append_from(low, 0, Transform3D(Basis(), Vector3(0, 0.36, 0)))
	st.append_from(high, 0, Transform3D(Basis(), Vector3(0, 0.75, 0)))
	return st.commit()

static func _inside_play(p: Vector2, margin: float) -> bool:
	if VAULT_CLEAR.grow(margin).has_point(p):
		return true
	for entry in PLAY:
		if (entry[1] as Rect2).grow(margin).has_point(p):
			return true
	return false

## The region whose land is nearest, and how far it is.
static func _nearest(p: Vector2) -> Array:
	var best := ""
	var best_d := INF
	for entry in PLAY:
		var r: Rect2 = entry[1]
		var dx := maxf(0.0, maxf(r.position.x - p.x, p.x - r.end.x))
		var dy := maxf(0.0, maxf(r.position.y - p.y, p.y - r.end.y))
		var d := Vector2(dx, dy).length()
		if d < best_d:
			best_d = d
			best = String(entry[0])
	return [best, best_d]

## Every tree, as [position, height, tint]. Seeded: the same forest every run.
static func forest_spots() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var out := []
	var x := -340.0
	while x <= 340.0:
		var z := -340.0
		while z <= 150.0:
			var p := Vector2(x + rng.randf_range(-2.2, 2.2), z + rng.randf_range(-2.2, 2.2))
			z += STEP
			if _inside_play(p, 2.0):
				continue
			var near := _nearest(p)
			var d: float = near[1]
			if d > BAND:
				continue
			# Thinner toward the outside, where the fog has it anyway.
			if rng.randf() < d / BAND * 0.45:
				continue
			var h := rng.randf_range(9.0, 17.0) * (1.0 + d / BAND * 0.3)
			var tint: Color = TINT.get(String(near[0]), TINT[Regions.TOWN])
			tint = tint.darkened(rng.randf_range(0.0, 0.25))
			out.append([Vector3(p.x, SKIRT_Y, p.y), h, tint])
		x += STEP
	return out

func _build_forest() -> void:
	var mesh := _pine_mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var chunks := {}
	for spot in forest_spots():
		var pos: Vector3 = spot[0]
		var key := Vector2i(floori(pos.x / CHUNK), floori(pos.z / CHUNK))
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(spot)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for key in chunks:
		var list: Array = chunks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			var spot: Array = list[i]
			var h: float = spot[1]
			var w := h * rng.randf_range(0.55, 0.75)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w))
			mm.set_instance_transform(i, Transform3D(b, spot[0]))
			mm.set_instance_color(i, spot[2])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Forest_%d_%d" % [key.x, key.y]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

## The night sky: a gradient, stars and the moon's halo (night_sky.gdshader).
func _build_sky() -> void:
	var we := get_tree().current_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	var env := we.environment
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://src/world/land/night_sky.gdshader")
	# The moon hangs where the light comes from, but low over the ridges,
	# where the camera can see it.
	var sun := get_tree().current_scene.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		var toward := sun.global_transform.basis.z  # the light shines along -Z
		var flat := Vector3(toward.x, 0.0, toward.z)
		if flat.length() > 0.01:
			var md := flat.normalized() * cos(deg_to_rad(9.0))
			md.y = sin(deg_to_rad(9.0))
			sky_mat.set_shader_parameter("moon_dir", md)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	# The sky draws its own haze along the horizon.
	env.fog_sky_affect = 0.0

## Ranges of mountains all round the land, beyond the forest. Each point
## of a range belongs to the region nearest it, so two regions never lay
## the same ridge twice; the heights come from noise on world position,
## so the ranges of neighbouring regions meet without a step.
func _build_ridges() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 7171
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.018
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 3
	for li in RIDGES.size():
		var layer: Array = RIDGES[li]
		var dist: float = layer[0]
		for entry in PLAY:
			var region := String(entry[0])
			var rect: Rect2 = (entry[1] as Rect2).grow(dist)
			var mesh := _ridge_mesh(region, rect, dist, layer, noise)
			if mesh == null:
				continue
			var tint: Array = RIDGE_TINT.get(region, RIDGE_TINT[Regions.TOWN])
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://src/world/land/ridge.gdshader")
			# The far range is paler, as distance would make it.
			var fade := 0.0 if li == 0 else 0.25
			mat.set_shader_parameter("rock", (tint[0] as Color).lerp(Color(0.2, 0.22, 0.28), fade))
			mat.set_shader_parameter("peak", (tint[1] as Color).lerp(Color(0.3, 0.32, 0.4), fade))
			mat.set_shader_parameter("snow", float(tint[2]) if li == 1 or region == Regions.NORTH else 0.0)
			mat.set_shader_parameter("density", float(layer[3]))
			var mi := MeshInstance3D.new()
			mi.name = "Ridge_%s_%d" % [region, li]
			mi.mesh = mesh
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)

## Points round `rect` every RIDGE_STEP metres, each with the outward
## normal of its side.
static func _perimeter(rect: Rect2) -> Array:
	var out := []
	var sides := [
		[rect.position, Vector2(rect.end.x, rect.position.y), Vector2(0, -1)],
		[Vector2(rect.end.x, rect.position.y), rect.end, Vector2(1, 0)],
		[rect.end, Vector2(rect.position.x, rect.end.y), Vector2(0, 1)],
		[Vector2(rect.position.x, rect.end.y), rect.position, Vector2(-1, 0)],
	]
	for side in sides:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var n := int(ceil(a.distance_to(b) / RIDGE_STEP))
		for i in n:
			out.append([a.lerp(b, float(i) / n), side[2]])
	return out

func _ridge_mesh(region: String, rect: Rect2, dist: float, layer: Array,
		noise: FastNoiseLite) -> ArrayMesh:
	var lo: float = layer[1]
	var hi: float = layer[2]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := _perimeter(rect)
	var prev: Array = []
	var any := false
	for i in pts.size() + 1:
		var pt: Array = pts[i % pts.size()]
		var p: Vector2 = pt[0]
		var keep := not VAULT_CLEAR.grow(dist).has_point(p) and not _inside_play(p, dist - 6.0) \
			and String(_nearest(p)[0]) == region
		if not keep:
			prev = []
			continue
		var n: Vector2 = pt[1]
		var k := noise.get_noise_2d(p.x, p.y) * 0.5 + 0.5
		var h := lo + (hi - lo) * k * k
		var back := 6.0 + k * 10.0
		var col := [
			[Vector3(p.x, -3.0, p.y), 0.0],
			[Vector3(p.x + n.x * back * 0.45, h * 0.5, p.y + n.y * back * 0.45), 0.5],
			[Vector3(p.x + n.x * back, h, p.y + n.y * back), 1.0],
		]
		if not prev.is_empty():
			for r in 2:
				var a0: Array = prev[r]
				var a1: Array = prev[r + 1]
				var b0: Array = col[r]
				var b1: Array = col[r + 1]
				for v in [a0, b0, b1, a0, b1, a1]:
					st.set_uv(Vector2(0.0, v[1]))
					st.add_vertex(v[0])
			any = true
		prev = col
	if not any:
		return null
	return st.commit()
