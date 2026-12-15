class_name HitEffects
## Shared combat feedback: hit particle bursts and floating damage numbers.

static var _spark_mat: StandardMaterial3D
static var _spark_pm: ParticleProcessMaterial
static var _spark_mesh: QuadMesh
static var _flash_mesh: QuadMesh
static var _soft: GradientTexture2D

static func _soft_dot() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.3, Color(1, 1, 1, 0.75))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 32
		_soft.height = 32
	return _soft

static func _ensure_spark_res() -> void:
	if _spark_mat != null:
		return
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_spark_mat.vertex_color_use_as_albedo = true
	_spark_mat.albedo_texture = _soft_dot()
	_spark_pm = ParticleProcessMaterial.new()
	_spark_pm.direction = Vector3(0, 1, 0)
	_spark_pm.spread = 70.0
	_spark_pm.initial_velocity_min = 4.0
	_spark_pm.initial_velocity_max = 9.0
	_spark_pm.gravity = Vector3(0, -14.0, 0)
	_spark_pm.damping_min = 2.0
	_spark_pm.damping_max = 4.0
	_spark_pm.scale_min = 0.5
	_spark_pm.scale_max = 1.1
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	_spark_pm.scale_curve = shrink_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	_spark_pm.color_ramp = ramp
	_spark_mesh = QuadMesh.new()
	_spark_mesh.size = Vector2(0.16, 0.16)
	_spark_mesh.material = _spark_mat
	_flash_mesh = QuadMesh.new()
	_flash_mesh.size = Vector2(1.0, 1.0)

static var _tints := {}

## The spark material in one colour, made once per colour.
static func _tinted(c: Color, _flash: bool) -> StandardMaterial3D:
	var key := c.to_html()
	if not _tints.has(key):
		var m := _spark_mat.duplicate() as StandardMaterial3D
		m.albedo_color = c
		_tints[key] = m
		if _tints.size() > 64:
			_tints.clear()
			_tints[key] = m
	return _tints[key]

## Spawn a hit burst at a position: a quick flash and a spray of hot
## sparks, bright enough to bloom. Particle resources are shared; only
## the colour is per hit.
static func burst(parent: Node3D, pos: Vector3, color: Color = Color(1.0, 0.7, 0.2)) -> void:
	_ensure_spark_res()
	var hot := Color(color.r * 2.2 + 0.4, color.g * 2.2 + 0.3, color.b * 2.2 + 0.2, 1.0)
	var particles := GPUParticles3D.new()
	particles.amount = 14
	particles.lifetime = 0.45
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.process_material = _spark_pm
	particles.draw_pass_1 = _spark_mesh
	parent.add_child(particles)
	particles.global_position = pos
	particles.material_override = _tinted(hot, false)
	particles.emitting = true
	# The flash: a soft disc that swells and fades in a blink.
	var flash := MeshInstance3D.new()
	flash.mesh = _flash_mesh
	var fm := _spark_mat.duplicate() as StandardMaterial3D
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.vertex_color_use_as_albedo = false
	fm.albedo_color = hot * Color(1, 1, 1, 0.8)
	flash.material_override = fm
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flash)
	flash.global_position = pos
	flash.scale = Vector3.ONE * 0.4
	var tw := flash.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 1.5, 0.14).set_ease(Tween.EASE_OUT)
	tw.tween_property(fm, "albedo_color:a", 0.0, 0.14)
	tw.chain().tween_callback(flash.queue_free)
	var timer := parent.get_tree().create_timer(1.0)
	timer.timeout.connect(particles.queue_free)

static var _dust_mat: StandardMaterial3D
static var _dust_pm: ParticleProcessMaterial
static var _dust_mesh: QuadMesh

static func _ensure_dust_res() -> void:
	if _dust_mat != null:
		return
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_dust_mat.vertex_color_use_as_albedo = true
	_dust_mat.albedo_texture = _soft_dot()
	_dust_mat.albedo_color = Color(0.78, 0.74, 0.66, 0.8)
	_dust_pm = ParticleProcessMaterial.new()
	_dust_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_dust_pm.emission_sphere_radius = 0.25
	_dust_pm.direction = Vector3(0, 1, 0)
	_dust_pm.spread = 80.0
	_dust_pm.initial_velocity_min = 0.6
	_dust_pm.initial_velocity_max = 1.6
	_dust_pm.gravity = Vector3(0, 0.4, 0)
	_dust_pm.damping_min = 1.5
	_dust_pm.damping_max = 2.5
	_dust_pm.scale_min = 0.7
	_dust_pm.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	_dust_pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	_dust_pm.color_ramp = ramp
	_dust_mesh = QuadMesh.new()
	_dust_mesh.size = Vector2(0.9, 0.9)
	_dust_mesh.material = _dust_mat

## A soft puff of dust kicked up at the feet (dodges, sprint steps).
## amount: particles; a dodge uses ~10, a sprint step ~3.
static func dust(parent: Node3D, pos: Vector3, amount := 8) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	_ensure_dust_res()
	var particles := GPUParticles3D.new()
	particles.amount = maxi(amount, 1)
	particles.lifetime = 0.7
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.process_material = _dust_pm
	particles.draw_pass_1 = _dust_mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)
	particles.global_position = pos + Vector3(0, 0.15, 0)
	particles.emitting = true
	parent.get_tree().create_timer(1.2).timeout.connect(particles.queue_free)

## Spawn a floating damage number at a position.
## Text like "-43" (red) or "+30 XP" (gold).
static func damage_number(parent: Node3D, pos: Vector3, text: String, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.modulate = color
	label.outline_size = 12
	label.outline_modulate = Color(0, 0, 0, 0.8)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.01
	parent.add_child(label)
	label.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0.5, 0)
	# Animate: float up and fade out over 0.9 seconds.
	var tween := parent.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y + 1.2, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)

## A bigger, gold number for critical hits.
static func crit_number(parent: Node3D, pos: Vector3, amount: int) -> void:
	var label := Label3D.new()
	label.text = "%d!" % amount
	label.font_size = 96
	label.modulate = Color(1.0, 0.86, 0.2)
	label.outline_size = 16
	label.outline_modulate = Color(0.35, 0.05, 0.0, 0.95)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.01
	parent.add_child(label)
	label.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0.6, 0)
	label.scale = Vector3.ONE * 1.6
	var tween := parent.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "position:y", label.position.y + 1.4, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)

## A word popping over the field ("PERFECT", "BROKEN", "FINISHER").
static func callout(parent: Node3D, pos: Vector3, text: String, color: Color, size := 72) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.modulate = color
	label.outline_size = 14
	label.outline_modulate = Color(0, 0, 0, 0.9)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.01
	parent.add_child(label)
	label.global_position = pos
	label.scale = Vector3.ONE * 0.6
	var tween := parent.create_tween()
	tween.tween_property(label, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.45)
	tween.tween_property(label, "modulate:a", 0.0, 0.4)
	tween.tween_callback(label.queue_free)

## An expanding ring on the ground (slams, heavy blows, frost bursts).
static func shockwave(parent: Node3D, pos: Vector3, radius: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 6
	mi.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.8)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos + Vector3(0, 0.15, 0)
	mi.scale = Vector3(0.3, 0.15, 0.3)
	var tween := parent.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mi, "scale", Vector3(radius, 0.15, radius), 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.36)
	tween.chain().tween_callback(mi.queue_free)

static var _flash_mat: StandardMaterial3D

## A white flash over every mesh under `root` (the frame a blow lands).
static func flash(root: Node, seconds := 0.08) -> void:
	if root == null or not is_instance_valid(root):
		return
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.albedo_color = Color(1, 1, 1, 0.7)
		_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var meshes: Array = []
	_gather(root, meshes)
	for m in meshes:
		(m as MeshInstance3D).material_overlay = _flash_mat
	var timer := root.get_tree().create_timer(seconds, true, false, true)
	timer.timeout.connect(func():
		for m in meshes:
			if is_instance_valid(m) and (m as MeshInstance3D).material_overlay == _flash_mat:
				(m as MeshInstance3D).material_overlay = null)

static func _gather(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_gather(c, out)

## Shake the main camera (0..1 trauma).
static func shake(tree: SceneTree, strength: float) -> void:
	var rig := tree.get_first_node_in_group("camera_rig")
	if rig != null and rig.has_method("shake"):
		rig.shake(strength)
