class_name Arrow
extends Node3D
## An arrow from the hero's bow. Flies flat and fast, strikes the first foe
## it reaches (or, piercing, every foe along its line), and sticks in
## whatever wall or tree stops it.
##
## The damage itself is worked out by whoever fired it, through
## `shooter._arrow_struck(foe, swing, scale, index)`, so crits, weapon
## modifiers and finishers behave exactly as they do for a sword.

const SPEED := 38.0
const STICK_TIME := 2.5

var velocity := Vector3.ZERO
var max_distance := 20.0
var pierce := 0
var shooter: Node3D
var swing := {}
var scale_dmg := 1.0
var hit_index := 0
var _traveled := 0.0
var _done := false
var _hit := {}
var _stick_t := 0.0
## Arrows loosed this session (read by the tests).
static var fired := 0

static func create(from_shooter: Node3D, from_pos: Vector3, dir: Vector3, p_swing: Dictionary,
		p_scale := 1.0, p_index := 0, p_pierce := 0, tint := Color(1, 1, 1), big := false) -> Arrow:
	var a := Arrow.new()
	fired += 1
	a.shooter = from_shooter
	a.swing = p_swing
	a.scale_dmg = p_scale
	a.hit_index = p_index
	a.pierce = p_pierce
	a.max_distance = float(p_swing.get("range", 20.0))
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, 1)
	a.velocity = dir * SPEED * (1.15 if big else 1.0)
	a.position = from_pos
	a.basis = Basis.looking_at(dir, Vector3.UP)
	a._build(tint, big)
	return a

func _build(tint: Color, big: bool) -> void:
	var s := 1.5 if big else 1.0
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.40, 0.25)
	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.022 * s
	sm.bottom_radius = 0.022 * s
	sm.height = 0.8 * s
	sm.radial_segments = 5
	sm.rings = 1
	shaft.mesh = sm
	shaft.material_override = wood
	shaft.rotation.x = PI * 0.5 # cylinder Y onto the flight axis (-Z)
	add_child(shaft)
	var head := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.0
	hm.bottom_radius = 0.055 * s
	hm.height = 0.14 * s
	hm.radial_segments = 4
	hm.rings = 1
	head.mesh = hm
	var steel := StandardMaterial3D.new()
	steel.albedo_color = tint.lerp(Color(0.8, 0.82, 0.86), 0.5)
	steel.emission_enabled = true
	steel.emission = tint
	steel.emission_energy_multiplier = 1.6 if big else 0.8
	head.material_override = steel
	head.rotation.x = -PI * 0.5
	head.position = Vector3(0, 0, -0.45 * s)
	add_child(head)
	var feather := StandardMaterial3D.new()
	feather.albedo_color = Color(0.92, 0.9, 0.86)
	feather.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in 2:
		var f := MeshInstance3D.new()
		var fm := QuadMesh.new()
		fm.size = Vector2(0.09 * s, 0.18 * s)
		f.mesh = fm
		f.material_override = feather
		f.position = Vector3(0, 0, 0.32 * s)
		f.rotation = Vector3(PI * 0.5, 0, PI * 0.5 * k)
		add_child(f)
	# A thin streak behind it so a fast arrow reads at a distance.
	var streak := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05 * s, 1.4 * s)
	streak.mesh = qm
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.albedo_color = Color(tint.r, tint.g, tint.b, 0.35 if big else 0.18)
	streak.material_override = glow
	streak.position = Vector3(0, 0, 0.9 * s)
	streak.rotation.x = PI * 0.5
	add_child(streak)
	if big:
		var light := OmniLight3D.new()
		light.light_color = tint
		light.light_energy = 1.2
		light.omni_range = 3.0
		add_child(light)

func _physics_process(delta: float) -> void:
	if _done:
		# Stuck in a wall: linger, then fade out of the world.
		_stick_t += delta
		if _stick_t > STICK_TIME:
			queue_free()
		return
	var step := velocity * delta
	# Walls, trees and rocks stop it (but not foes: those are hit-tested
	# below, generously, the same way a sword's reach is).
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step)
	q.collision_mask = 1
	var skip: Array = []
	if shooter != null and is_instance_valid(shooter) and shooter is CollisionObject3D:
		skip.append((shooter as CollisionObject3D).get_rid())
	var wall := {}
	# Only scenery stops an arrow: a foe's, a friend's or a dropped
	# item's body is looked straight past.
	for attempt in 6:
		q.exclude = skip
		wall = space.intersect_ray(q)
		if wall.is_empty():
			break
		var col: Object = wall.get("collider")
		if not (col is StaticBody3D):
			skip.append(wall["rid"])
			wall = {}
			continue
		break
	var limit := step.length()
	if not wall.is_empty():
		limit = global_position.distance_to(wall["position"])
	# Foes along this step.
	var from := global_position
	var dir := velocity.normalized()
	for node in get_tree().get_nodes_in_group("skeletons"):
		var n := node as Node3D
		if n == null or _hit.has(n) or bool(n.get("dead")) or not n.is_visible_in_tree():
			continue
		if not n.has_method("take_damage"):
			continue
		var to := n.global_position - from
		var along := to.x * dir.x + to.z * dir.z
		if along < -0.6 or along > limit + 0.6:
			continue
		var side := Vector2(to.x - dir.x * along, to.z - dir.z * along).length()
		var size_bonus := 0.5 * maxf(0.0, n.scale.x - 1.0)
		if side > 0.85 + size_bonus:
			continue
		if absf(n.global_position.y + 1.0 - from.y) > 2.2 + size_bonus:
			continue
		_hit[n] = true
		if shooter != null and is_instance_valid(shooter) and shooter.has_method("_arrow_struck"):
			shooter.call("_arrow_struck", n, swing, scale_dmg, hit_index)
		if pierce <= 0:
			_finish(n.global_position + Vector3(0, 1.0, 0), false)
			return
		pierce -= 1
	# Pots along the flight line break as it passes (they sit below it).
	for b in get_tree().get_nodes_in_group("breakables"):
		var bn := b as Node3D
		if bn == null or String(bn.get("kind")) != "pot" or bool(bn.get("is_broken")):
			continue
		var tb := bn.global_position - from
		var along_b := tb.x * dir.x + tb.z * dir.z
		if along_b < 0.0 or along_b > limit:
			continue
		if Vector2(tb.x - dir.x * along_b, tb.z - dir.z * along_b).length() < 0.6:
			bn.call("hit", 1.0, false)
	if not wall.is_empty():
		var wcol: Object = wall.get("collider")
		var owner_b: Node = (wcol as Node).get_parent() if wcol is Node else null
		if owner_b != null and owner_b.is_in_group("breakables"):
			owner_b.call("hit", 1.0, String(swing.get("kind", "")) == "pierce")
		global_position = wall["position"]
		_finish(global_position, true)
		return
	global_position += step
	_traveled += limit
	if _traveled >= max_distance:
		queue_free()

func _finish(at: Vector3, stick: bool) -> void:
	_done = true
	if stick:
		# Leave it quivering in the wood.
		position = at - velocity.normalized() * 0.3
		return
	HitEffects.burst(get_parent(), at, Color(0.95, 0.9, 0.75))
	queue_free()
