class_name HitEffects
## Shared combat feedback: hit particle bursts and floating damage numbers.

## Spawn a hit particle burst at a position.
static func burst(parent: Node3D, pos: Vector3, color: Color = Color(1.0, 0.7, 0.2)) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = 12
	particles.lifetime = 0.4
	particles.one_shot = true
	particles.explosiveness = 0.9
	# Particle material: small bright quads flying outward.
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 45.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 7.0
	pm.gravity = Vector3(0, -9.0, 0)
	pm.scale_min = 0.08
	pm.scale_max = 0.15
	pm.color = color
	particles.process_material = pm
	# Draw as small billboard quads.
	var quad := QuadMesh.new()
	quad.size = Vector2(0.15, 0.15)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = mat
	particles.draw_pass_1 = quad
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	# Clean up after the burst finishes.
	var timer := parent.get_tree().create_timer(1.0)
	timer.timeout.connect(particles.queue_free)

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
