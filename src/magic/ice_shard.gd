class_name IceShard
extends Node3D
## Hostile ice projectile (Morvain's shard volley). Flies at the player,
## dealing damage and chilling them on hit.

var velocity := Vector3.ZERO
var damage := 18.0
var chill_duration := 3.0
var max_distance := 24.0
var _traveled := 0.0
var _dead := false
var _passed := false
var color := Color(0.55, 0.85, 1.0)

## Also the generic hostile bolt: crypt shades, wisps and lanterns fire it
## in their own colour, with no chill.
static func create(from_pos: Vector3, direction: Vector3, damage: float, chill: float,
		tint := Color(0.55, 0.85, 1.0), speed := 11.0, height := 1.6) -> IceShard:
	var p := IceShard.new()
	p.damage = damage
	p.chill_duration = chill
	p.color = tint
	p.velocity = direction.normalized() * speed
	p.position = from_pos + Vector3(0, height, 0) + direction.normalized() * 1.0
	# Visual: jagged shard + glow.
	var color := tint
	var mesh_inst := MeshInstance3D.new()
	var shard := CylinderMesh.new()
	shard.top_radius = 0.0
	shard.bottom_radius = 0.22
	shard.height = 0.9
	shard.radial_segments = 6
	mesh_inst.mesh = shard
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mesh_inst.set_surface_override_material(0, mat)
	# Orient along flight direction.
	mesh_inst.rotation.x = PI * 0.5
	p.add_child(mesh_inst)
	# No dynamic light per shard: volleys spawn up to 8 at once and the
	# combined light count freezes low-end GPUs (iOS). Emission carries the glow.
	return p

func _physics_process(delta: float) -> void:
	if _dead:
		return
	var step: Vector3 = velocity * delta
	position += step
	_traveled += step.length()
	# Spin for a vicious look.
	rotate_y(delta * 9.0)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and not bool(player.get("dead")):
		var to: Vector3 = player.global_position + Vector3(0, 1.0, 0) - global_position
		if to.length() < 1.1 and player.has_method("take_damage"):
			# A dodge carries the hero clean through it.
			if player.has_method("is_invulnerable") and player.is_invulnerable():
				if not _passed and player.has_method("notify_dodged_hit"):
					_passed = true
					player.notify_dodged_hit()
			else:
				_impact(player)
				return
	if _traveled >= max_distance or position.y < -1.0:
		_fizzle()

func _impact(player: Node) -> void:
	if _dead:
		return
	_dead = true
	player.take_damage(damage, global_position)
	if chill_duration > 0.0 and player.has_method("apply_chill"):
		player.apply_chill(chill_duration)
	var HitFx := preload("res://src/fx/hit_effects.gd")
	HitFx.burst(get_parent(), global_position, color)
	AudioMan.play("hit", 0.9, 2.0)
	queue_free()

func _fizzle() -> void:
	if _dead:
		return
	_dead = true
	var HitFx := preload("res://src/fx/hit_effects.gd")
	HitFx.burst(get_parent(), global_position, color)
	queue_free()
