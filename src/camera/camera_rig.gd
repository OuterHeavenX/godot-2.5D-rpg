extends Node3D
## Third-person orbit camera, low behind the hero like a 3D platformer.
##
## - Orbit: drag with the mouse, the right stick, or a finger on empty
##   screen. Movement is camera-relative (up = away from the lens; see
##   Player.move_input). Left alone, the camera eases round behind the
##   way the hero is running.
## - Spring follow that is frame-rate independent, with a lead in the
##   direction the hero is moving so you see what you are walking into.
## - Three zoom presets (Z / D-pad down / mouse wheel), remembered in the
##   settings file.
## - Context framing: indoors it rises and looks down into the dollhouse
##   rooms from their open side; locked on, it swings round behind the
##   hero to keep the target in view; near a guardian that has noticed
##   you it pulls back to show the arena.
## - A wall behind the hero pulls the camera in rather than hiding it.
## - Trauma-based screen shake (`shake()`), used by heavy hits and bosses.
## - Occlusion: buildings, walls and other tagged structures that come
##   between the lens and the hero fade out, and when anything still hides
##   the hero a see-through silhouette shows where they are.

@export var target_path: NodePath
@export var follow_speed: float = 5.0
## Kept for older callers: the base offset the rest is derived from.
@export var camera_offset: Vector3 = Vector3(0, 4.663, 10)

## Zoom presets: distance multiplier (of the 11m base) and pitch in degrees.
const ZOOMS := [
	{"name": "CLOSE", "dist": 0.63, "pitch": 11.0},
	{"name": "NORMAL", "dist": 0.85, "pitch": 15.0},
	{"name": "FAR", "dist": 1.18, "pitch": 22.0},
]
const LOOK_HEIGHT := 1.35      # aim at the chest, not the feet
const FOV := 58.0
const FAR_CLIP := 150.0
const PITCH_MIN := -6.0        # player tilt range, around the preset
const PITCH_MAX := 38.0
const MOUSE_SENS := 0.0055     # radians per pixel
const TOUCH_SENS := 0.0075
const STICK_SPEED := 2.6       # radians per second at full tilt
const AUTO_DELAY := 1.1        # seconds after manual orbiting before auto-follow
const AUTO_RATE := 1.1         # how quickly it eases behind a running hero
const LOCK_YAW_RATE := 4.0
const MIN_ARM := 1.6           # closest a wall can pull the camera in
const INTERIOR_DIST := 0.82
const INTERIOR_PITCH := 42.0
const LEAD_TIME := 0.32        # seconds of travel to lead by
const LEAD_MAX := 2.4          # metres
const LOCK_BLEND := 0.34       # how far towards a lock-on target to frame
const BOSS_BLEND := 0.28
const BOSS_RANGE := 26.0
const OCCLUDE_FADE := 0.78     # transparency of a faded structure
const OCCLUDE_TICK := 0.08
const SETTINGS_PATH := "user://settings.cfg"

const XRAY_SHADER := """
shader_type spatial;
render_mode unshaded, depth_test_inverted, depth_draw_never, cull_back, blend_mix;
uniform vec4 tint : source_color = vec4(0.45, 0.85, 1.0, 0.55);
void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * (0.35 + 0.65 * rim);
}
"""

var target: Node3D
var zoom_index := 1

var _cam: Camera3D
var _base_dist := 11.0
var _focus := Vector3.ZERO
var _lead := Vector3.ZERO
var _dist_mult := 1.0
var _pitch := 14.0
var _yaw := 0.0            # 0 = south of the hero, looking north
var _pitch_user := 0.0     # the player's tilt on top of the preset
var _manual_t := 99.0      # seconds since the player last orbited
var _drag_touch := -1      # finger orbiting the camera, if any
var _drag_mouse := false
var _fill: OmniLight3D
var _arm := 1.0            # 0..1 of the full distance (walls pull it in)
var _trauma := 0.0
var _shake_t := 0.0
var _occl_timer := 0.0
var _faded := {}          # occluder Node3D -> its material swaps (faded now)
var _swaps := {}          # the same, kept until the originals are back
var _canopy_origins := {} # MultiMeshInstance3D -> world origins of its copies
var _canopy := {}         # "mmi_id:index" -> [mmi, index, transform, ghost, material]
var _aabb_cache := {}     # occluder Node3D -> AABB (global)
var _xray_mat: ShaderMaterial
var _xray_on := false
var _xray_meshes: Array = []
var _snapped := false

func _ready() -> void:
	add_to_group("camera_rig")
	if target_path != NodePath(""):
		target = get_node(target_path) as Node3D
	_cam = get_node_or_null("Camera3D") as Camera3D
	_base_dist = camera_offset.length()
	zoom_index = _load_zoom()
	_dist_mult = float(ZOOMS[zoom_index]["dist"])
	_pitch = float(ZOOMS[zoom_index]["pitch"])
	_xray_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = XRAY_SHADER
	_xray_mat.shader = sh
	_xray_mat.render_priority = 10
	if _cam != null:
		_cam.fov = FOV
		_cam.far = FAR_CLIP
	# A soft fill light from the lens side: seen from behind, the dark-clad
	# hero was a silhouette against the night.
	_fill = OmniLight3D.new()
	_fill.light_color = Color(0.85, 0.88, 1.0)
	_fill.light_energy = 0.7
	_fill.omni_range = 6.0
	_fill.omni_attenuation = 1.6
	_fill.shadow_enabled = false
	_fill.top_level = true
	add_child(_fill)
	if target != null:
		_focus = target.global_position
		recenter.call_deferred()
		_apply_transform()

# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		_drag_touch = -1
		_drag_mouse = false
		return
	if event.is_action_pressed("camera_zoom"):
		cycle_zoom()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_zoom(zoom_index - 1)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_zoom(zoom_index + 1)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_drag_mouse = mb.pressed
	# Touch: a finger that lands on empty screen (the joystick and the
	# buttons take theirs first) turns the camera.
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _drag_touch == -1:
			_drag_touch = st.index

## Once a drag is ours it stays ours: its moves and its release are read
## here, ahead of the GUI, so sliding over a button does not drop it.
func _input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventMouseMotion and _drag_mouse:
		orbit((event as InputEventMouseMotion).relative * MOUSE_SENS)
	elif event is InputEventMouseButton and _drag_mouse:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_drag_mouse = false
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _drag_touch:
			orbit(sd.relative * TOUCH_SENS)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if not st.pressed and st.index == _drag_touch:
			_drag_touch = -1

## Turn the camera: x swings it round the hero, y tilts it (radians).
func orbit(amount: Vector2) -> void:
	_yaw = wrapf(_yaw - amount.x, -PI, PI)
	_pitch_user = clampf(_pitch_user + rad_to_deg(amount.y), PITCH_MIN - 10.0, PITCH_MAX - 10.0)
	_manual_t = 0.0

## The camera's heading: 0 looks north, PI/2 looks west... Movement turns
## input through this (Player.move_input).
func get_yaw() -> float:
	return _yaw

## Swing round behind the hero, wherever they face.
func recenter() -> void:
	var r: Variant = target.get("rig") if target != null else null
	if r is Node3D:
		var f := (r as Node3D).rotation.y
		_yaw = wrapf(f + PI, -PI, PI) # behind: opposite the way they face
		_pitch_user = 0.0
		_manual_t = AUTO_DELAY

func cycle_zoom() -> void:
	set_zoom((zoom_index + 1) % ZOOMS.size())

func set_zoom(i: int) -> void:
	i = clampi(i, 0, ZOOMS.size() - 1)
	if i == zoom_index:
		return
	zoom_index = i
	_save_zoom()
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("toast"):
		hud.toast("Camera: %s" % String(ZOOMS[i]["name"]))

func zoom_name() -> String:
	return String(ZOOMS[zoom_index]["name"])

# ------------------------------------------------------------------ public

## Add screen shake. Trauma stacks and decays; strength 0..1.
func shake(strength: float) -> void:
	_trauma = minf(1.0, _trauma + strength)

## Jump straight to the hero (after a door or a teleport).
func snap() -> void:
	if target == null:
		return
	_focus = target.global_position
	_lead = Vector3.ZERO
	_snapped = true
	_apply_transform()

# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	if target == null:
		return
	var desired_focus := target.global_position
	var want_dist: float = ZOOMS[zoom_index]["dist"]
	var want_pitch: float = ZOOMS[zoom_index]["pitch"]
	var indoors := _is_indoors()

	# Lead: look where the hero is going.
	var lead_goal := Vector3.ZERO
	var body := target as CharacterBody3D
	if body != null and not indoors:
		var v := Vector3(body.velocity.x, 0.0, body.velocity.z) * LEAD_TIME
		v.z *= 0.75 # north-south lead reads stronger at this angle
		lead_goal = v.limit_length(LEAD_MAX)
	_lead = _lead.lerp(lead_goal, 1.0 - exp(-2.2 * delta))
	desired_focus += _lead

	_manual_t += delta
	_stick_orbit(delta)
	if indoors:
		want_dist = INTERIOR_DIST
		want_pitch = INTERIOR_PITCH
		# The dollhouse rooms are open to the south: look in from there.
		_yaw = lerp_angle(_yaw, 0.0, 1.0 - exp(-4.0 * delta))
	else:
		want_pitch = clampf(want_pitch + _pitch_user, PITCH_MIN, PITCH_MAX)
		_auto_yaw(delta)
		# Locked on: frame hero and target together.
		var lock := _lock_target()
		if lock != null:
			var tp := lock.global_position
			desired_focus = desired_focus.lerp(Vector3(tp.x, desired_focus.y, tp.z), LOCK_BLEND)
			var d := Vector2(tp.x - target.global_position.x, tp.z - target.global_position.z).length()
			want_dist += clampf((d - 4.0) * 0.04, 0.0, 0.25)
		# A guardian that has noticed you: show the arena.
		var boss := _engaged_boss()
		if boss != null:
			var bp := boss.global_position
			desired_focus = desired_focus.lerp(Vector3(bp.x, desired_focus.y, bp.z), BOSS_BLEND)
			want_dist = maxf(want_dist, 0.85) + 0.25
			want_pitch += 4.0

	if _snapped:
		_snapped = false
	else:
		var k := 1.0 - exp(-follow_speed * delta)
		var y := desired_focus.y
		desired_focus = _focus.lerp(desired_focus, k)
		desired_focus.y = y # height follows at once (stairs, the well)
	_focus = desired_focus
	_dist_mult = lerpf(_dist_mult, want_dist, 1.0 - exp(-3.0 * delta))
	_pitch = lerpf(_pitch, want_pitch, 1.0 - exp(-3.0 * delta))
	_apply_transform()
	_update_shake(delta)
	_occl_timer -= delta
	if _occl_timer <= 0.0:
		_occl_timer = OCCLUDE_TICK
		_update_occlusion()

func _apply_transform() -> void:
	var p := deg_to_rad(_pitch)
	var dist := _base_dist * _dist_mult
	var look := _look_point()
	var back := Vector3(sin(_yaw) * cos(p), sin(p), cos(_yaw) * cos(p))
	_update_arm(look, back * dist)
	global_position = look + back * dist * _arm
	global_rotation = Vector3(0.0, _yaw, 0.0)
	if _fill != null:
		_fill.global_position = look + Vector3(back.x, 0.35, back.z).normalized() * 2.6
	if _cam != null:
		_cam.rotation = Vector3(-p, 0.0, _cam.rotation.z)

## Indoors the view keeps looking down at the floor; outside, at the chest.
func _look_point() -> Vector3:
	return _focus + Vector3(0.0, 0.25 if _is_indoors() else LOOK_HEIGHT, 0.0)

## Walls and cliffs behind the hero pull the camera in. Village buildings
## fade instead (see _update_occlusion), so they do not count.
func _update_arm(look: Vector3, offset: Vector3) -> void:
	if not is_inside_tree() or _is_indoors():
		_arm = 1.0
		return
	var want := 1.0
	var q := PhysicsRayQueryParameters3D.create(look, look + offset * 1.04)
	q.collide_with_areas = false
	if target is CollisionObject3D:
		q.exclude = [(target as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit.get("collider") is StaticBody3D:
		var at: Vector3 = hit["position"]
		var faded := false
		for n in get_tree().get_nodes_in_group("cam_occluder"):
			if n is Node3D and _occluder_aabb(n).grow(0.4).has_point(at):
				faded = true
				break
		if not faded:
			var full := offset.length()
			want = clampf((look.distance_to(at) - 0.35) / full, MIN_ARM / full, 1.0)
	# In at once (never show the wall), out again gently.
	if want < _arm:
		_arm = want
	else:
		_arm = lerpf(_arm, want, 0.08)

func _stick_orbit(delta: float) -> void:
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() < 0.2:
		return
	orbit(stick * STICK_SPEED * delta)

## Ease round behind a running hero, or behind them facing the lock-on
## target. The player's own orbiting wins for a moment.
func _auto_yaw(delta: float) -> void:
	var lock := _lock_target()
	if lock != null:
		var to := lock.global_position - target.global_position
		to.y = 0.0
		if to.length() > 0.5:
			var want := atan2(-to.x, -to.z)
			_yaw = lerp_angle(_yaw, want, 1.0 - exp(-LOCK_YAW_RATE * delta))
		return
	if _manual_t < AUTO_DELAY:
		return
	var body := target as CharacterBody3D
	if body == null:
		return
	var v := Vector2(body.velocity.x, body.velocity.z)
	if v.length() < 1.5:
		return
	var want := atan2(-v.x, -v.y)
	var diff := absf(angle_difference(_yaw, want))
	# Running at the lens: let them, don't spin round.
	if diff > deg_to_rad(130.0):
		return
	var k := AUTO_RATE * clampf(v.length() / 5.0, 0.3, 1.0) * sin(minf(diff, PI * 0.5))
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-k * delta))

func _update_shake(delta: float) -> void:
	if _cam == null:
		return
	if _trauma <= 0.0:
		_cam.h_offset = 0.0
		_cam.v_offset = 0.0
		_cam.rotation.z = 0.0
		return
	_shake_t += delta * 38.0
	var amt := _trauma * _trauma
	_cam.h_offset = amt * 0.32 * (sin(_shake_t * 1.1) + 0.5 * sin(_shake_t * 2.7))
	_cam.v_offset = amt * 0.24 * (sin(_shake_t * 1.7 + 1.3) + 0.5 * sin(_shake_t * 3.1))
	_cam.rotation.z = amt * 0.025 * sin(_shake_t * 1.3 + 0.7)
	_trauma = maxf(0.0, _trauma - delta * 1.8)

# ------------------------------------------------------------------ context

func _is_indoors() -> bool:
	var doors := get_tree().get_first_node_in_group("doors")
	return doors != null and doors.has_method("is_in_interior") and bool(doors.is_in_interior())

func _lock_target() -> Node3D:
	var t: Variant = target.get("lock_target")
	# Check validity first: a freed lock target errors on any other test.
	if t == null or not is_instance_valid(t) or not (t is Node3D):
		return null
	if bool((t as Node3D).get("dead")):
		return null
	return t as Node3D

## The nearest living guardian that is actually fighting (not wandering).
func _engaged_boss() -> Node3D:
	var best: Node3D = null
	var best_d := BOSS_RANGE
	for b in get_tree().get_nodes_in_group("boss"):
		var n := b as Node3D
		if n == null or bool(n.get("dead")):
			continue
		var st: Variant = n.get("_state")
		if st != null and String(st) in ["wander", "dead", "lurk"]:
			continue
		var d := Vector2(n.global_position.x - target.global_position.x,
			n.global_position.z - target.global_position.z).length()
		if d < best_d:
			best = n
			best_d = d
	return best

# ------------------------------------------------------------------ occlusion

func _update_occlusion() -> void:
	if _cam == null:
		return
	var eye := _cam.global_position
	var chest := target.global_position + Vector3(0, 1.1, 0)
	var head := target.global_position + Vector3(0, 1.7, 0)
	# Fade any tagged structure whose box the sight line passes through.
	var now := {}
	for occ in get_tree().get_nodes_in_group("cam_occluder"):
		var n := occ as Node3D
		if n == null or not n.is_visible_in_tree():
			continue
		var box := _occluder_aabb(n)
		if box.size == Vector3.ZERO:
			continue
		if box.intersects_segment(eye, chest) or box.intersects_segment(eye, head):
			# Never fade the floor the hero stands in (interiors are boxes
			# the hero is inside of).
			if box.grow(-0.2).has_point(chest):
				continue
			now[n] = true
	_update_canopy(eye, chest, head)
	for n in _faded.keys():
		if not now.has(n):
			_set_fade(n, false)
	for n in now:
		if not _faded.has(n):
			_set_fade(n, true)
	# Anything solid still in the way (not a structure that just faded,
	# which the hero can already be seen through) lights the silhouette.
	var hidden := false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye, chest)
	q.collide_with_areas = false
	q.exclude = [target.get_rid()]
	for _i in 4:
		var hit := space.intersect_ray(q)
		if hit.is_empty() or not (hit.get("collider") is StaticBody3D):
			break
		# A wall of something already faded: look on past it. (Village
		# buildings share one collision body, so test the hit point.)
		var at: Vector3 = hit["position"]
		var faded := _inside_any(hit["collider"] as Node, now)
		if not faded:
			for n in now:
				if _occluder_aabb(n).grow(0.4).has_point(at):
					faded = true
					break
		if not faded:
			hidden = true
			break
		q.from = at + (chest - eye).normalized() * 0.05
	_set_xray(hidden)

## Batched scenery (trees) is one MultiMesh per patch of ground, so it can't
## fade as a whole. The single copy in the way is hidden and a see-through
## stand-in drawn where it stood, until the hero comes out from behind it.
func _update_canopy(eye: Vector3, chest: Vector3, head: Vector3) -> void:
	var hero := target.global_position
	var seen := {}
	for node in get_tree().get_nodes_in_group("cam_canopy"):
		var mmi := node as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or not mmi.is_visible_in_tree():
			continue
		var chunk := mmi.global_transform * mmi.get_aabb()
		if not chunk.grow(2.0).intersects_segment(eye, chest):
			continue
		var mm := mmi.multimesh
		var local_box := mm.mesh.get_aabb()
		var back := Vector2(eye.x - hero.x, eye.z - hero.z)
		var reach := back.length() + 2.0
		back = back.normalized()
		var to_world := mmi.global_transform
		# Where every copy stands, read once: the batches never move.
		var origins: PackedVector3Array = _canopy_origins.get(mmi, PackedVector3Array())
		if origins.is_empty():
			for i in mm.instance_count:
				origins.append(to_world * mm.get_instance_transform(i).origin)
			_canopy_origins[mmi] = origins
		for i in origins.size():
			# Cheap first cut: only copies near the hero, on the lens's side.
			var o := origins[i] - hero
			var along := o.x * back.x + o.z * back.y
			if along < -2.0 or along > reach or absf(o.x * back.y - o.z * back.x) > 6.0:
				continue
			var key := "%d:%d" % [mmi.get_instance_id(), i]
			var xf: Transform3D = _canopy[key][2] if _canopy.has(key) else mm.get_instance_transform(i)
			var box := to_world * (xf * local_box)
			if box.intersects_segment(eye, chest) or box.intersects_segment(eye, head):
				seen[key] = true
				if not _canopy.has(key):
					_fade_copy(key, mmi, i, xf)
	for key in _canopy.keys():
		if not seen.has(key):
			_unfade_copy(key)

func _fade_copy(key: String, mmi: MultiMeshInstance3D, i: int, xf: Transform3D) -> void:
	var mm := mmi.multimesh
	var src := mm.mesh.surface_get_material(0) if mm.mesh.get_surface_count() > 0 else null
	var mat: BaseMaterial3D = (src as BaseMaterial3D).duplicate() if src is BaseMaterial3D else StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var ghost := MeshInstance3D.new()
	ghost.mesh = mm.mesh
	ghost.material_override = mat
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.add_child(ghost)
	ghost.transform = xf
	mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), xf.origin))
	_canopy[key] = [mmi, i, xf, ghost, mat]
	var c := mat.albedo_color
	c.a = 1.0 - OCCLUDE_FADE
	create_tween().tween_property(mat, "albedo_color", c, 0.18)

func _unfade_copy(key: String) -> void:
	var entry: Array = _canopy[key]
	_canopy.erase(key)
	var mmi := entry[0] as MultiMeshInstance3D
	var ghost := entry[3] as MeshInstance3D
	if not is_instance_valid(mmi):
		return
	mmi.multimesh.set_instance_transform(int(entry[1]), entry[2])
	if is_instance_valid(ghost):
		ghost.queue_free()

func _inside_any(n: Node, roots: Dictionary) -> bool:
	while n != null:
		if roots.has(n):
			return true
		n = n.get_parent()
	return false

func _occluder_aabb(n: Node3D) -> AABB:
	if _aabb_cache.has(n):
		return _aabb_cache[n]
	var box := AABB()
	var first := true
	for gi in _geometry(n):
		var g := gi as VisualInstance3D
		var b: AABB = g.global_transform * g.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	_aabb_cache[n] = box
	n.tree_exiting.connect(func(): _aabb_cache.erase(n); _faded.erase(n); _swaps.erase(n), CONNECT_ONE_SHOT)
	return box

func _geometry(n: Node) -> Array:
	var out: Array = []
	if n is GeometryInstance3D and not (n is MultiMeshInstance3D) and not (n is Label3D):
		out.append(n)
	for c in n.get_children():
		out.append_array(_geometry(c))
	return out

## Fade a structure out of the way, or bring it back. The web build uses
## the Compatibility renderer, which ignores GeometryInstance3D.transparency,
## so each surface gets a see-through copy of its material instead; the
## originals are kept and put back when the hero comes out from behind it.
func _set_fade(n: Node3D, on: bool) -> void:
	if not is_instance_valid(n):
		_faded.erase(n)
		return
	if on:
		# Still fading back in from last time: reuse those copies.
		if _swaps.has(n):
			_faded[n] = _swaps[n]
			_tween_fade(_swaps[n], 1.0 - OCCLUDE_FADE)
			return
		var swaps: Array = []
		for g in _geometry(n):
			var mi := g as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for i in mi.mesh.get_surface_count():
				var orig := mi.get_active_material(i)
				var see: BaseMaterial3D
				if orig is BaseMaterial3D:
					see = (orig as BaseMaterial3D).duplicate() as BaseMaterial3D
				else:
					see = StandardMaterial3D.new()
				see.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				see.shadow_to_opacity = false
				see.cull_mode = BaseMaterial3D.CULL_BACK
				swaps.append([mi, i, mi.get_surface_override_material(i), see, see.albedo_color.a])
				mi.set_surface_override_material(i, see)
		_faded[n] = swaps
		_swaps[n] = swaps
		_tween_fade(swaps, 1.0 - OCCLUDE_FADE)
	else:
		var swaps: Array = _faded.get(n, [])
		_faded.erase(n)
		var tw := _tween_fade(swaps, 1.0)
		if tw != null:
			tw.finished.connect(func():
				# Faded in again; unless it was faded out again meanwhile.
				if _faded.has(n) or not _swaps.has(n):
					return
				_swaps.erase(n)
				for sw in swaps:
					if is_instance_valid(sw[0]):
						(sw[0] as MeshInstance3D).set_surface_override_material(int(sw[1]), sw[2]))

func _tween_fade(swaps: Array, alpha: float) -> Tween:
	if swaps.is_empty():
		return null
	var tw := create_tween().set_parallel(true)
	for sw in swaps:
		var see := sw[3] as BaseMaterial3D
		var c := see.albedo_color
		c.a = float(sw[4]) * alpha
		tw.tween_property(see, "albedo_color", c, 0.18)
	return tw

## The hero's see-through silhouette, drawn only where something solid
## stands between them and the lens.
func _set_xray(on: bool) -> void:
	if on == _xray_on:
		return
	_xray_on = on
	for m in _xray_meshes:
		if is_instance_valid(m):
			var mi := m as MeshInstance3D
			mi.material_overlay = mi.get_meta("pre_xray", null)
	_xray_meshes.clear()
	if not on:
		return
	# Gathered fresh each time: the hero's weapon model changes with gear.
	var rig := target.get_node_or_null("HeroRig")
	if rig != null:
		for g in _geometry(rig):
			if g is MeshInstance3D and (g as MeshInstance3D).visible:
				(g as MeshInstance3D).set_meta("pre_xray", (g as MeshInstance3D).material_overlay)
				(g as MeshInstance3D).material_overlay = _xray_mat
				_xray_meshes.append(g)

func is_hero_hidden() -> bool:
	return _xray_on

# ------------------------------------------------------------------ settings

func _load_zoom() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return 1
	return clampi(int(cfg.get_value("settings", "camera_zoom", 1)), 0, ZOOMS.size() - 1)

func _save_zoom() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("settings", "camera_zoom", zoom_index)
	cfg.save(SETTINGS_PATH)
