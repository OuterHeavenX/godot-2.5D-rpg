extends Node3D
## Follow camera for the fixed-angle, old-school Final Fantasy field view.
##
## The angle never swings round (movement is world-aligned: up is always
## north), but everything else about the view works for the player:
##
## - Spring follow that is frame-rate independent, with a lead in the
##   direction the hero is moving so you see what you are walking into.
## - Three zoom presets (Z / D-pad down / mouse wheel), remembered in the
##   settings file. Far zoom also tilts the camera down a little.
## - Context framing: indoors it moves in and looks down into the
##   dollhouse rooms; locked on, it frames hero and target together; near
##   a guardian that has noticed you it pulls back to show the arena.
## - Trauma-based screen shake (`shake()`), used by heavy hits and bosses.
## - Occlusion: buildings, walls and other tagged structures that come
##   between the lens and the hero fade out, and when anything still hides
##   the hero a see-through silhouette shows where they are.

@export var target_path: NodePath
@export var follow_speed: float = 5.0
## Kept for older callers: the base offset the rest is derived from.
@export var camera_offset: Vector3 = Vector3(0, 4.663, 10)

## Zoom presets: distance multiplier and pitch in degrees.
const ZOOMS := [
	{"name": "CLOSE", "dist": 0.74, "pitch": 22.0},
	{"name": "NORMAL", "dist": 1.0, "pitch": 25.0},
	{"name": "FAR", "dist": 1.38, "pitch": 33.0},
]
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
var _pitch := 25.0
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
	if target != null:
		_focus = target.global_position
		_apply_transform()

# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("camera_zoom"):
		cycle_zoom()
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_zoom(zoom_index - 1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_zoom(zoom_index + 1)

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

	if indoors:
		want_dist = INTERIOR_DIST
		want_pitch = INTERIOR_PITCH
	else:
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
			want_dist = maxf(want_dist, 1.0) + 0.28
			want_pitch += 5.0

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
	global_position = _focus + Vector3(0.0, sin(p) * dist, cos(p) * dist)
	if _cam != null:
		_cam.rotation = Vector3(-p, 0.0, _cam.rotation.z)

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
	if t is Node3D and is_instance_valid(t) and not bool((t as Node3D).get("dead")):
		return t as Node3D
	return null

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
		var to_world := mmi.global_transform
		# Where every copy stands, read once: the batches never move.
		var origins: PackedVector3Array = _canopy_origins.get(mmi, PackedVector3Array())
		if origins.is_empty():
			for i in mm.instance_count:
				origins.append(to_world * mm.get_instance_transform(i).origin)
			_canopy_origins[mmi] = origins
		for i in origins.size():
			# Cheap first cut: only copies near the hero, on the lens's side.
			var o := origins[i]
			if o.z < hero.z - 2.0 or o.z > eye.z + 2.0 or absf(o.x - hero.x) > 6.0:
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
