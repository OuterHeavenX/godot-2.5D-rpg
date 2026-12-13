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

func _ready() -> void:
	add_to_group("backdrop")
	_build_skirt()
	_build_forest()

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
