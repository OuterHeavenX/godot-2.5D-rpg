class_name LandMats
extends RefCounted
## Textured materials for the land: the detail maps baked by
## tools/gen_ground_textures.gd, worn by the two land shaders. One map
## serves many colours (it only carries light and shade), so each region
## passes its own tints. Materials are cached by their arguments.

const DIR := "res://assets/textures/ground/"
const GROUND := preload("res://src/world/land/ground.gdshader")
const ROCK := preload("res://src/world/land/rock.gdshader")

static var _cache := {}

static func _tex(kind: String) -> Array:
	var key := "tex:" + kind
	if not _cache.has(key):
		_cache[key] = [load(DIR + kind + ".png"), load(DIR + kind + "_n.png")]
	return _cache[key]

## Flat ground in world space. tile: metres per repeat. ragged: width of
## the frayed edge along the plane's short side (0 = clean edge).
static func ground(kind: String, tint: Color, tint2: Color, tile := 6.0,
		contrast := 1.0, ragged := 0.0, normal_depth := 1.0) -> ShaderMaterial:
	var key := "g:%s:%s:%s:%s:%s:%s:%s" % [kind, tint, tint2, tile, contrast, ragged, normal_depth]
	if _cache.has(key):
		return _cache[key]
	var t := _tex(kind)
	var m := ShaderMaterial.new()
	m.shader = GROUND
	m.set_shader_parameter("detail", t[0])
	m.set_shader_parameter("detail_normal", t[1])
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tint2", tint2)
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("contrast", contrast)
	m.set_shader_parameter("ragged", ragged)
	m.set_shader_parameter("normal_depth", normal_depth)
	_cache[key] = m
	return m

## Triplanar surface for cliffs, rocks, mounds and trunks.
static func rock(kind: String, tint: Color, tint2: Color, tile := 3.0,
		contrast := 1.0, foot := 0.0) -> ShaderMaterial:
	var key := "r:%s:%s:%s:%s:%s:%s" % [kind, tint, tint2, tile, contrast, foot]
	if _cache.has(key):
		return _cache[key]
	var t := _tex(kind)
	var m := ShaderMaterial.new()
	m.shader = ROCK
	m.set_shader_parameter("detail", t[0])
	m.set_shader_parameter("detail_normal", t[1])
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tint2", tint2)
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("contrast", contrast)
	m.set_shader_parameter("foot", foot)
	_cache[key] = m
	return m

## A lumpy low-poly stone, unit size, its base flattened so it sits on
## the ground. Each seed gives a different shape.
static func stone_mesh(seed: int, detail := 7) -> ArrayMesh:
	var key := "stone:%d:%d" % [seed, detail]
	if _cache.has(key):
		return _cache[key]
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = detail
	sphere.rings = maxi(3, detail / 2)
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 1.6
	# Shared positions must move together or the seam tears open.
	for i in verts.size():
		var v := verts[i]
		var k := 1.0 + noise.get_noise_3dv(v * 2.0) * 0.35
		v *= k
		v.y = maxf(v.y, -0.12)
		verts[i] = v + Vector3(0, 0.12, 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in idx:
		st.add_vertex(verts[i])
	st.generate_normals()
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh

## A tuft of thin blades in the given colours: dry grass, reeds, sedge.
static func tuft(base: Color, tip: Color, height := 1.0) -> Array:
	var key := "tuft:%s:%s:%s" % [base, tip, height]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 9:
		var ang := TAU * b / 9.0 + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var h := rng.randf_range(0.25, 0.5) * height
		var lean := rng.randf_range(0.08, 0.3) * height
		var w := rng.randf_range(0.025, 0.04)
		var root := dir * rng.randf_range(0.0, 0.06)
		var top := root + dir * lean + Vector3.UP * h
		for v in [[root - side * w, 0.0], [root + side * w, 0.0], [top, 1.0]]:
			st.set_uv(Vector2(0.5, v[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	var mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/world/grass_wind.gdshader")
	m.set_shader_parameter("color_base", base)
	m.set_shader_parameter("color_tip", tip)
	m.set_shader_parameter("sway_strength", 0.04)
	mesh.surface_set_material(0, m)
	_cache[key] = [mesh, m]
	return _cache[key]

## Broken limbs for a dead trunk standing at `foot` with axis `axis` and
## height h, as transforms for a unit cylinder mesh (height 1, centred).
static func limbs(rng: RandomNumberGenerator, foot: Vector3, axis: Vector3,
		h: float, count: int) -> Array:
	var out := []
	for i in count:
		var at := foot + axis * h * rng.randf_range(0.45, 0.92)
		var yaw := rng.randf() * TAU
		var tilt := rng.randf_range(0.6, 1.15)
		var dir := (Vector3(cos(yaw) * sin(tilt), cos(tilt), sin(yaw) * sin(tilt))).normalized()
		var length := rng.randf_range(0.6, 1.6) * clampf(h / 3.5, 0.6, 1.3)
		var thick := rng.randf_range(0.7, 1.1)
		var basis := Basis(Quaternion(Vector3.UP, dir)) \
			* Basis.from_scale(Vector3(thick, length, thick))
		out.append(Transform3D(basis, at + dir * length * 0.5))
	return out

## Standing water with drifting scum.
static func water(deep: Color, scum: Color, alpha := 0.8, scum_amount := 0.35) -> ShaderMaterial:
	var key := "w:%s:%s:%s:%s" % [deep, scum, alpha, scum_amount]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/world/land/water.gdshader")
	m.set_shader_parameter("ripple", _tex("mud")[1])
	m.set_shader_parameter("deep", deep)
	m.set_shader_parameter("scum", scum)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("scum_amount", scum_amount)
	_cache[key] = m
	return m
