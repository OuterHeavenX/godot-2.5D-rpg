class_name Telegraph
extends Node3D
## A danger zone painted on the ground under an incoming attack.
##
## The outline shows where the blow will land; the fill grows from the
## middle to the edge over the wind-up, so the moment it is full is the
## moment it hits. Shapes: "circle" (radius), "cone" (radius + arc, faces
## -Z rotated by yaw... see set_yaw) and "line" (length + width, along the
## facing).
##
##   var t := Telegraph.spawn(scene, pos, "cone", 2.6, 0.7, {"arc": 100.0})
##   t.set_yaw(yaw)   # every frame while the attacker turns
##   t.finish()       # fade out early (interrupted)

const COLOR := Color(1.0, 0.18, 0.12)

var shape := "circle"
var duration := 0.7
var _t := 0.0
var _fill: MeshInstance3D
var _edge: MeshInstance3D
var _fill_mat: StandardMaterial3D
var _edge_mat: StandardMaterial3D
var _done := false

static func spawn(parent: Node, pos: Vector3, p_shape: String, size: float, p_duration: float,
		opts := {}) -> Telegraph:
	var t := Telegraph.new()
	t.shape = p_shape
	t.duration = maxf(0.05, p_duration)
	t._build(size, opts)
	parent.add_child(t)
	t.global_position = Vector3(pos.x, pos.y + 0.06, pos.z)
	return t

func _build(size: float, opts: Dictionary) -> void:
	var col: Color = opts.get("color", COLOR)
	_edge_mat = _mat(Color(col.r, col.g, col.b, 0.32))
	_fill_mat = _mat(Color(col.r, col.g, col.b, 0.45))
	var mesh: ArrayMesh
	match shape:
		"cone":
			mesh = _sector(size, deg_to_rad(float(opts.get("arc", 90.0))))
		"line":
			mesh = _rect(size, float(opts.get("width", 1.4)))
		_:
			mesh = _sector(size, TAU)
	_edge = MeshInstance3D.new()
	_edge.mesh = mesh
	_edge.material_override = _edge_mat
	_edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_edge)
	_fill = MeshInstance3D.new()
	_fill.mesh = mesh
	_fill.material_override = _fill_mat
	_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fill.position.y = 0.01
	_fill.scale = Vector3(0.001, 1.0, 0.001) if shape != "line" else Vector3(1.0, 1.0, 0.001)
	add_child(_fill)

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = 2
	return m

## Facing, in the same yaw convention as the rigs (atan2(dir.x, dir.z)).
func set_yaw(yaw: float) -> void:
	rotation.y = yaw

func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	var f := clampf(_t / duration, 0.0, 1.0)
	if shape == "line":
		_fill.scale = Vector3(1.0, 1.0, maxf(0.001, f))
	else:
		_fill.scale = Vector3(maxf(0.001, f), 1.0, maxf(0.001, f))
	# Brighten as the blow arrives.
	_edge_mat.albedo_color.a = 0.25 + 0.35 * f
	if _t >= duration + 0.08:
		finish()

## Fade out and free.
func finish() -> void:
	if _done:
		return
	_done = true
	if not is_inside_tree():
		queue_free()
		return
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_fill_mat, "albedo_color:a", 0.0, 0.15)
	tw.tween_property(_edge_mat, "albedo_color:a", 0.0, 0.15)
	tw.chain().tween_callback(queue_free)

## A flat fan (or full disc) of radius r centred on the origin, opening
## along +Z.
static func _sector(r: float, arc: float) -> ArrayMesh:
	var steps := maxi(8, int(arc / TAU * 40.0))
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	for i in range(steps + 1):
		var a := -arc * 0.5 + arc * float(i) / float(steps)
		verts.append(Vector3(sin(a) * r, 0.0, cos(a) * r))
		if i > 0:
			idx.append_array([0, i, i + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

## A strip from the origin forward along +Z.
static func _rect(length: float, width: float) -> ArrayMesh:
	var h := width * 0.5
	var verts := PackedVector3Array([Vector3(-h, 0, 0), Vector3(h, 0, 0),
		Vector3(h, 0, length), Vector3(-h, 0, length)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
