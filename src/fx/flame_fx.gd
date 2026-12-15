class_name FlameFX
extends RefCounted
## Living fire for campfires, watchfires and braziers: soft additive
## tongues of flame that rise, shrink and cool from yellow to red, with a
## few embers spiralling up out of them. Bright past the glow threshold,
## so the fire blooms.
##
##   FlameFX.make(parent, Vector3(0, 0.2, 0), 1.0)

static var _flame_mat: StandardMaterial3D
static var _ember_mat: StandardMaterial3D

## A fire of `size` (1.0 = a small campfire) at `at`, local to `parent`.
static func make(parent: Node3D, at: Vector3, size := 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Flames"
	root.position = at
	parent.add_child(root)
	root.add_child(_tongues(size))
	root.add_child(_embers(size))
	return root

static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.7))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex

static func _additive(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.no_depth_test = false
	return m

static func _tongues(size: float) -> GPUParticles3D:
	if _flame_mat == null:
		_flame_mat = _additive(_soft_dot())
	var p := GPUParticles3D.new()
	p.amount = 24
	p.lifetime = 0.8
	p.preprocess = 1.0
	p.local_coords = true
	p.visibility_aabb = AABB(Vector3(-2, -1, -2) * size, Vector3(4, 5, 4) * size)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25 * size
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.6 * size
	pm.initial_velocity_max = 1.2 * size
	pm.gravity = Vector3(0, 0.8 * size, 0)
	pm.scale_min = 0.8
	pm.scale_max = 1.3
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.6))
	shrink.add_point(Vector2(0.25, 1.0))
	shrink.add_point(Vector2(1.0, 0.1))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	pm.scale_curve = shrink_tex
	# Hot white-yellow at the root, cooling to a dim red as it rises.
	var heat := Gradient.new()
	heat.set_color(0, Color(2.6, 2.0, 0.9, 0.0))
	heat.set_color(1, Color(0.9, 0.15, 0.05, 0.0))
	heat.add_point(0.12, Color(2.6, 1.8, 0.7, 0.9))
	heat.add_point(0.5, Color(2.0, 0.8, 0.2, 0.7))
	var ramp := GradientTexture1D.new()
	ramp.gradient = heat
	pm.color_ramp = ramp
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.75, 0.9) * size
	quad.material = _flame_mat
	p.draw_pass_1 = quad
	return p

static func _embers(size: float) -> GPUParticles3D:
	if _ember_mat == null:
		_ember_mat = _additive(_soft_dot())
	var p := GPUParticles3D.new()
	p.amount = 10
	p.lifetime = 2.2
	p.preprocess = 2.0
	p.local_coords = true
	p.visibility_aabb = AABB(Vector3(-3, -1, -3) * size, Vector3(6, 8, 6) * size)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3 * size
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 1.0 * size
	pm.initial_velocity_max = 2.2 * size
	pm.gravity = Vector3(0, 0.2, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 1.5
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var cool := Gradient.new()
	cool.set_color(0, Color(3.0, 1.6, 0.5, 1.0))
	cool.set_color(1, Color(1.2, 0.2, 0.05, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = cool
	pm.color_ramp = ramp
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09) * size
	quad.material = _ember_mat
	p.draw_pass_1 = quad
	return p
