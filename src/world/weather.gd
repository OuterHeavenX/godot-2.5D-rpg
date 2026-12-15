extends Node3D
## Weather, by region: snow that thickens the further north you go, mist
## over the black water, and ash falling through the highlands in the west.
## Also breathes on the world fog — denser and colder in the north, heavier
## near the water, a dry brown haze on the ash.

const SNOW_START_Z := -30.0    # the north gate
const SNOW_FULL_Z := -150.0    # full blizzard from here on
const ASH_START_X := -30.0     # the west gate
const ASH_FULL_X := -120.0     # thick ashfall from here on
const MIST_COUNT := 7

var _snow: GPUParticles3D
var _ash: GPUParticles3D
var _fireflies: GPUParticles3D
## Low sheets of mist drifting over the ground round the hero.
var _ground_mist: Array[MeshInstance3D] = []
var _ground_mist_mat: StandardMaterial3D
var _mist_alpha := 0.0
const GROUND_MIST_COUNT := 12
const GROUND_MIST_RADIUS := 26.0
## Warm lights (lamps, torches, campfires) that flicker like flame.
var _flames: Array = []
var _flame_scan := 1.5
var _env: Environment
var _mist: Array[MeshInstance3D] = []
var _t := 0.0
## The clear-weather baseline. Held as constants rather than read off
## the Environment: that resource is shared between runs of the scene, so
## quitting to the title in a fogged region and starting again used to
## read the fogged value back as "clear" and pile the region's fog on top
## of it, thicker every time until the village was fogged in.
## Thick enough that the far clip (150 m) is lost in it: the world fades
## into the night instead of ending at a line.
const BASE_FOG_DENSITY := 0.02
const BASE_FOG_COLOR := Color(0.1, 0.13, 0.2)

var _base_fog_density := BASE_FOG_DENSITY
var _base_fog_color := BASE_FOG_COLOR

func _ready() -> void:
	var we := get_tree().current_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null:
		# A copy of our own, so nothing we do to the fog outlives the run.
		_env = we.environment.duplicate()
		we.environment = _env
		_env.fog_density = _base_fog_density
		_env.fog_light_color = _base_fog_color
	_build_snow()
	_build_ash()
	_build_mist()
	_build_fireflies()
	_build_ground_mist()

func _build_snow() -> void:
	_snow = GPUParticles3D.new()
	_snow.amount = 500
	_snow.lifetime = 5.0
	_snow.preprocess = 3.0
	_snow.emitting = false
	_snow.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 40, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 1, 22)
	pm.direction = Vector3(0.3, -1, 0.1)
	pm.spread = 10.0
	pm.initial_velocity_min = 1.8
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 4.0
	pm.scale_min = 0.03
	pm.scale_max = 0.09
	pm.color = Color(0.92, 0.96, 1.0, 0.9)
	_snow.process_material = pm
	var flake := SphereMesh.new()
	flake.radius = 0.06
	flake.height = 0.12
	flake.radial_segments = 4
	flake.rings = 2
	_snow.draw_pass_1 = flake
	add_child(_snow)

## Ash drifting down over the highlands: slower and heavier than snow,
## and the colour of a cold fire.
func _build_ash() -> void:
	_ash = GPUParticles3D.new()
	_ash.amount = 320
	_ash.lifetime = 7.0
	_ash.preprocess = 4.0
	_ash.emitting = false
	_ash.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 40, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 1, 22)
	pm.direction = Vector3(-0.4, -1, 0.0)
	pm.spread = 14.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.9
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.9
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.04
	pm.scale_max = 0.12
	pm.color = Color(0.62, 0.58, 0.55, 0.85)
	_ash.process_material = pm
	var flake := BoxMesh.new()
	flake.size = Vector3(0.09, 0.02, 0.09)
	_ash.draw_pass_1 = flake
	add_child(_ash)

## Fireflies over the green country at night: soft points that drift,
## swell and fade, bright enough to bloom.
func _build_fireflies() -> void:
	_fireflies = GPUParticles3D.new()
	_fireflies.amount = 110
	_fireflies.lifetime = 6.0
	_fireflies.preprocess = 4.0
	_fireflies.emitting = false
	_fireflies.visibility_aabb = AABB(Vector3(-30, -6, -30), Vector3(60, 14, 60))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 1.3, 16)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.4
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.4
	pm.turbulence_noise_scale = 2.5
	pm.turbulence_noise_speed_random = 0.4
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color(1, 1, 1, 1))
	fade.add_point(0.5, Color(1, 1, 1, 0.35))
	fade.add_point(0.75, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	_fireflies.process_material = pm
	var dot := QuadMesh.new()
	dot.size = Vector2(0.26, 0.26)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	# A soft round glow, bright at the heart and fading to nothing.
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.18, Color(1, 1, 1, 0.9))
	g.add_point(0.45, Color(1, 1, 1, 0.25))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	mat.albedo_texture = tex
	# Over 1.0 on purpose: past the glow threshold, so each one blooms.
	mat.albedo_color = Color(2.4, 2.6, 0.9)
	dot.material = mat
	_fireflies.draw_pass_1 = dot
	add_child(_fireflies)

## A soft round blot, opaque at the heart and gone at the edge: mist
## sheets drawn with it have no corners to give them away.
static func _soft_blot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.4, Color(1, 1, 1, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex

func _build_ground_mist() -> void:
	var tex := _soft_blot()
	_ground_mist_mat = StandardMaterial3D.new()
	_ground_mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ground_mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ground_mist_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ground_mist_mat.albedo_texture = tex
	_ground_mist_mat.albedo_color = Color(0.55, 0.65, 0.8, 0.0)
	# Soft where it meets the ground and props instead of a hard line.
	_ground_mist_mat.proximity_fade_enabled = true
	_ground_mist_mat.proximity_fade_distance = 0.6
	_ground_mist_mat.disable_receive_shadows = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for i in GROUND_MIST_COUNT:
		var mi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		var w := rng.randf_range(9.0, 15.0)
		plane.size = Vector2(w, w * rng.randf_range(0.6, 0.9))
		mi.mesh = plane
		mi.material_override = _ground_mist_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("drift", Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.3, 0.3)))
		mi.set_meta("height", rng.randf_range(0.25, 0.9))
		mi.rotation.y = rng.randf() * TAU
		mi.visible = false
		add_child(mi)
		_ground_mist.append(mi)

## Keep the sheets in a ring round the hero, drifting with the wind; one
## that falls behind is moved to the far side, unseen in the fog.
func _update_ground_mist(pp: Vector3, want: float, delta: float) -> void:
	_mist_alpha = move_toward(_mist_alpha, want, delta * 0.15)
	var on := _mist_alpha > 0.005
	var c := _env.fog_light_color.lerp(Color(0.6, 0.68, 0.82), 0.55) if _env != null else Color(0.55, 0.65, 0.8)
	c.a = _mist_alpha
	_ground_mist_mat.albedo_color = c
	for i in _ground_mist.size():
		var mi := _ground_mist[i]
		if mi.visible != on:
			mi.visible = on
			if on:
				var ang := TAU * float(i) / _ground_mist.size()
				var r := randf_range(4.0, GROUND_MIST_RADIUS)
				mi.global_position = pp + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		if not on:
			continue
		var drift: Vector2 = mi.get_meta("drift")
		var p := mi.global_position + Vector3(drift.x, 0.0, drift.y) * delta
		var off := Vector2(p.x - pp.x, p.z - pp.z)
		if off.length() > GROUND_MIST_RADIUS:
			off = -off.normalized() * GROUND_MIST_RADIUS * 0.9
			p.x = pp.x + off.x
			p.z = pp.z + off.y
		p.y = pp.y - 0.1 + float(mi.get_meta("height")) + 0.08 * sin(_t * 0.3 + i)
		mi.global_position = p

## Every warm light in the world, found by its colour: lamps, torches,
## braziers and campfires. Rescanned now and then for ones built late.
func _scan_flames() -> void:
	_flames.clear()
	for n in get_tree().current_scene.find_children("*", "OmniLight3D", true, false):
		var l := n as OmniLight3D
		var c := l.light_color
		if c.r > 0.85 and c.g > 0.35 and c.g < 0.85 and c.b < 0.55:
			if not l.has_meta("flame_base"):
				l.set_meta("flame_base", l.light_energy)
				l.set_meta("flame_seed", randf() * 100.0)
			_flames.append(weakref(l))

## Firelight breathes: two slow waves and a quick one, a little each.
func _flicker(pp: Vector3) -> void:
	for ref in _flames:
		var l := (ref as WeakRef).get_ref() as OmniLight3D
		if l == null or not l.is_visible_in_tree():
			continue
		var lp := l.global_position
		if absf(lp.x - pp.x) > 40.0 or absf(lp.z - pp.z) > 40.0:
			continue
		var k: float = l.get_meta("flame_seed")
		var t := _t + k
		var f := 1.0 + 0.10 * sin(t * 7.3) + 0.06 * sin(t * 13.1 + 1.7) + 0.05 * sin(t * 2.1)
		l.light_energy = float(l.get_meta("flame_base")) * f

## Low translucent sheets drifting over the black water near the shore.
func _build_mist() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.65, 0.8, 0.3)
	mat.albedo_texture = _soft_blot()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in MIST_COUNT:
		var mi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(rng.randf_range(8, 14), rng.randf_range(6, 10))
		mi.mesh = plane
		mi.material_override = mat
		mi.position = Vector3(
			rng.randf_range(IslandLake.WATER_X0 - 2.0, IslandLake.WATER_X0 + 22.0),
			rng.randf_range(0.4, 1.1),
			rng.randf_range(IslandLake.WATER_Z0 + 2.0, IslandLake.WATER_Z1 - 2.0))
		mi.set_meta("phase", rng.randf() * TAU)
		mi.set_meta("home", mi.position)
		add_child(mi)
		_mist.append(mi)

func _process(delta: float) -> void:
	_t += delta
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var pp := player.global_position
	var indoors := pp.x > 400.0
	# Snow: none south of the gate, a full blizzard deep in the north.
	var north := clampf((SNOW_START_Z - pp.z) / (SNOW_START_Z - SNOW_FULL_Z), 0.0, 1.0)
	if indoors:
		north = 0.0
	_snow.amount_ratio = maxf(0.05, north)
	_snow.emitting = north > 0.04
	_snow.global_position = Vector3(pp.x, pp.y + 9.0, pp.z)
	# Ash: only in the highlands, thickening towards Kael's end of the road.
	var ash := 0.0
	if not indoors and Regions.at(pp.x, pp.z) == Regions.WEST:
		ash = clampf((ASH_START_X - pp.x) / (ASH_START_X - ASH_FULL_X), 0.15, 1.0)
	_ash.amount_ratio = maxf(0.05, ash)
	_ash.emitting = ash > 0.04
	_ash.global_position = Vector3(pp.x, pp.y + 9.0, pp.z)
	# Fireflies over the village, the southern wilds and the fen.
	var region := Regions.at(pp.x, pp.z)
	var green := not indoors and region in [Regions.TOWN, Regions.SOUTH, Regions.EAST, Regions.PORT]
	_fireflies.emitting = green
	_fireflies.global_position = Vector3(pp.x, pp.y + 1.4, pp.z)
	_flame_scan -= delta
	if _flame_scan <= 0.0:
		_flame_scan = 8.0
		_scan_flames()
	_flicker(pp)
	# Ground mist: thickest by the water and in the fen, thin in the open
	# wilds, barely there in the village, none on the ash or indoors.
	var mist_want := 0.0
	if not indoors:
		match region:
			Regions.TOWN: mist_want = 0.06
			Regions.SOUTH, Regions.NORTH, Regions.PORT: mist_want = 0.2
			Regions.EAST: mist_want = 0.28
			Regions.DEEP: mist_want = 0.1
		mist_want = minf(0.32, mist_want + 0.1 * water_near_now(pp))
	_update_ground_mist(pp, mist_want, delta)
	# Mist drifts slowly.
	for mi in _mist:
		var home: Vector3 = mi.get_meta("home")
		var ph: float = mi.get_meta("phase")
		mi.position = home + Vector3(sin(_t * 0.15 + ph) * 2.0, sin(_t * 0.4 + ph) * 0.1, cos(_t * 0.12 + ph) * 1.5)
	# Fog: heavier by the water, denser and colder in the north.
	if _env != null:
		var dx := maxf(0.0, maxf(IslandLake.WATER_X0 - pp.x, pp.x - IslandLake.WATER_X1))
		var dz := maxf(0.0, maxf(IslandLake.WATER_Z0 - pp.z, pp.z - IslandLake.WATER_Z1))
		var water_near := clampf(1.0 - Vector2(dx, dz).length() / 18.0, 0.0, 1.0)
		if indoors:
			water_near = 0.0
		var density := _base_fog_density + 0.028 * water_near + 0.014 * north \
			+ 0.012 * ash
		_env.fog_density = lerpf(_env.fog_density, density, minf(1.0, delta * 1.5))
		var tint := _base_fog_color.lerp(Color(0.55, 0.65, 0.78), north * 0.6)
		tint = tint.lerp(Color(0.34, 0.26, 0.22), ash * 0.75)
		_env.fog_light_color = _env.fog_light_color.lerp(tint, minf(1.0, delta * 1.5))
		_push_haze()

func water_near_now(pp: Vector3) -> float:
	var dx := maxf(0.0, maxf(IslandLake.WATER_X0 - pp.x, pp.x - IslandLake.WATER_X1))
	var dz := maxf(0.0, maxf(IslandLake.WATER_Z0 - pp.z, pp.z - IslandLake.WATER_Z1))
	return clampf(1.0 - Vector2(dx, dz).length() / 18.0, 0.0, 1.0)

func snow_intensity() -> float:
	return _snow.amount_ratio if _snow.emitting else 0.0

func ash_intensity() -> float:
	return _ash.amount_ratio if _ash.emitting else 0.0

var _haze_sent := Color(-1, -1, -1)

## The far mountains and the sky's horizon glow wear the colour the fog
## shows: its light colour at its energy. Sent only when it has moved
## enough to see, since a change redraws the sky.
func _push_haze() -> void:
	var c := _env.fog_light_color * _env.fog_light_energy
	c.a = 1.0
	if absf(c.r - _haze_sent.r) + absf(c.g - _haze_sent.g) + absf(c.b - _haze_sent.b) < 0.006:
		return
	_haze_sent = c
	RenderingServer.global_shader_parameter_set("haze_color", c)
