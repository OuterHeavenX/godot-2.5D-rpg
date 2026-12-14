class_name ShipModel
extends Node3D
## The Grey Gull: Captain Brisa's two-masted ship, built from primitives.
## The same model waits at the black-water jetty in Emberfell and at
## Saltmere's long pier. It lies along its local +Z (bow forward) and
## rides a slow swell. Visual only: the hero boards from the jetty.

const LENGTH := 16.0
const BEAM := 4.4
const DECK_Y := 1.4

var _t := 0.0
var _bob := 1.0
var _base_y := 0.0

## base_y: the height of the hull's origin (the keel sits 0.9 below it,
## the deck 1.4 above), so each harbour can sit her at its own waterline.
func _init(base_y := 0.0, bob := 1.0) -> void:
	_base_y = base_y
	_bob = bob

func _ready() -> void:
	_build()

func _process(delta: float) -> void:
	_t += delta
	var swell := sin(_t * 0.9)
	position.y = _base_y + swell * 0.07 * _bob
	rotation.z = sin(_t * 0.7) * 0.025 * _bob
	rotation.x = cos(_t * 0.55) * 0.012 * _bob

func _mat(col: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _part(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	add_child(mi)
	return mi

func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _cyl(r_bottom: float, r_top: float, h: float, sides := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r_bottom
	c.top_radius = r_top
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c

## A hull section that narrows toward the keel: a prism lying on its side.
func _hull_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Cross-sections along z: [z, half-beam at deck, half-beam at keel, deck y]
	var secs := [
		[-LENGTH * 0.5, BEAM * 0.40, BEAM * 0.18, DECK_Y + 0.5],
		[-LENGTH * 0.3, BEAM * 0.50, BEAM * 0.22, DECK_Y],
		[LENGTH * 0.15, BEAM * 0.50, BEAM * 0.22, DECK_Y],
		[LENGTH * 0.38, BEAM * 0.34, BEAM * 0.10, DECK_Y + 0.15],
		[LENGTH * 0.5, 0.05, 0.02, DECK_Y + 0.45],
	]
	var keel := -0.9
	for i in secs.size() - 1:
		var a: Array = secs[i]
		var b: Array = secs[i + 1]
		for side in [-1.0, 1.0]:
			var a_top := Vector3(side * a[1], a[3], a[0])
			var a_bot := Vector3(side * a[2], keel, a[0])
			var b_top := Vector3(side * b[1], b[3], b[0])
			var b_bot := Vector3(side * b[2], keel, b[0])
			var quad := [a_top, b_top, b_bot, a_top, b_bot, a_bot]
			if side < 0.0:
				quad = [a_top, b_bot, b_top, a_top, a_bot, b_bot]
			for v in quad:
				st.add_vertex(v)
		# Keel strip between the two sides.
		var kq := [Vector3(-a[2], keel, a[0]), Vector3(b[2], keel, b[0]), Vector3(-b[2], keel, b[0]),
			Vector3(-a[2], keel, a[0]), Vector3(a[2], keel, a[0]), Vector3(b[2], keel, b[0])]
		for v in kq:
			st.add_vertex(v)
	# Transom (the flat stern).
	var s0: Array = secs[0]
	for v in [Vector3(-s0[1], s0[3], s0[0]), Vector3(s0[2], keel, s0[0]), Vector3(-s0[2], keel, s0[0]),
			Vector3(-s0[1], s0[3], s0[0]), Vector3(s0[1], s0[3], s0[0]), Vector3(s0[2], keel, s0[0])]:
		st.add_vertex(v)
	st.generate_normals()
	return st.commit()

func _build() -> void:
	var hull_mat := LandMats.rock("bark", Color(0.34, 0.22, 0.14), Color(0.24, 0.15, 0.10), 1.4, 1.0)
	var deck_mat := LandMats.rock("bark", Color(0.52, 0.40, 0.27), Color(0.42, 0.32, 0.22), 1.0, 0.8)
	var dark := _mat(Color(0.12, 0.09, 0.07))
	var paint := _mat(Color(0.20, 0.32, 0.46), 0.7)
	var trim := _mat(Color(0.78, 0.66, 0.36), 0.4, 0.6)
	var canvas := _mat(Color(0.90, 0.86, 0.76), 0.95)
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	var stripe := _mat(Color(0.25, 0.42, 0.60), 0.95)
	stripe.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rope := _mat(Color(0.55, 0.47, 0.34), 1.0)
	var glow := _mat(Color(1.0, 0.78, 0.42))
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.72, 0.35)
	glow.emission_energy_multiplier = 2.5

	_part(_hull_mesh(), hull_mat, Vector3.ZERO)
	# A painted band and a gilded rail along the gunwale.
	for side in [-1.0, 1.0]:
		_part(_box(Vector3(0.08, 0.32, LENGTH * 0.62)), paint, Vector3(side * BEAM * 0.505, DECK_Y - 0.35, -0.6))
		_part(_box(Vector3(0.12, 0.1, LENGTH * 0.66)), trim, Vector3(side * BEAM * 0.49, DECK_Y + 0.55, -0.6))
		for k in 7:
			var z := -LENGTH * 0.38 + k * 1.6
			_part(_box(Vector3(0.1, 0.55, 0.1)), dark, Vector3(side * BEAM * 0.49, DECK_Y + 0.27, z))
	# Deck, the raised quarterdeck aft, and its cabin.
	_part(_box(Vector3(BEAM * 0.96, 0.12, LENGTH * 0.72)), deck_mat, Vector3(0, DECK_Y, -0.8))
	_part(_box(Vector3(BEAM * 0.8, 0.9, 3.2)), hull_mat, Vector3(0, DECK_Y + 0.45, -LENGTH * 0.5 + 1.8))
	_part(_box(Vector3(BEAM * 0.84, 0.1, 3.4)), deck_mat, Vector3(0, DECK_Y + 0.95, -LENGTH * 0.5 + 1.8))
	for side in [-1.0, 1.0]:
		_part(_box(Vector3(0.06, 0.35, 0.5)), glow, Vector3(side * BEAM * 0.41, DECK_Y + 0.5, -LENGTH * 0.5 + 1.2))
	# Stern lantern and the bowsprit.
	_part(_box(Vector3(0.35, 0.5, 0.35)), glow, Vector3(0, DECK_Y + 1.6, -LENGTH * 0.5 + 0.4))
	_part(_cyl(0.12, 0.05, 5.0, 6), dark, Vector3(0, DECK_Y + 1.1, LENGTH * 0.5 + 1.4), Vector3(-PI * 0.42, 0, 0))
	# Masts, yards and sails: a tall main and a shorter fore.
	for m in [[-1.2, 10.5, 1.0], [3.6, 8.5, 0.8]]:
		var z: float = m[0]
		var h: float = m[1]
		var w: float = m[2]
		_part(_cyl(0.2, 0.13, h, 8), dark, Vector3(0, DECK_Y + h * 0.5, z))
		_part(_box(Vector3(0.5, 0.35, 0.5)), dark, Vector3(0, DECK_Y + h * 0.78, z))
		for yard in [[0.42, 4.6], [0.72, 3.8]]:
			var y: float = DECK_Y + h * float(yard[0])
			var span: float = float(yard[1]) * w
			_part(_cyl(0.08, 0.08, span, 6), dark, Vector3(0, y + h * 0.2, z), Vector3(0, 0, PI * 0.5))
			var sail := _part(_box(Vector3(span * 0.92, h * 0.27, 0.04)), canvas,
				Vector3(0, y + h * 0.065, z + 0.12), Vector3(-0.08, 0, 0))
			sail.scale = Vector3(1, 1, 1)
			_part(_box(Vector3(span * 0.92, h * 0.05, 0.05)), stripe,
				Vector3(0, y + h * 0.065, z + 0.15), Vector3(-0.08, 0, 0))
		# Shrouds: a fan of lines from the masthead to each rail.
		for side in [-1.0, 1.0]:
			for k in 3:
				var foot := Vector3(side * BEAM * 0.48, DECK_Y + 0.5, z - 0.8 + k * 0.8)
				var head := Vector3(side * 0.15, DECK_Y + h * 0.8, z)
				var mid := (foot + head) * 0.5
				var len := foot.distance_to(head)
				var line := _part(_cyl(0.018, 0.018, len, 4), rope, mid)
				line.basis = Basis(Quaternion(Vector3.UP, (head - foot).normalized()))
		# A pennant at the top.
		_part(_box(Vector3(0.02, 0.35, 1.2)), stripe, Vector3(0, DECK_Y + h + 0.1, z - 0.6))
	# Stays from the bowsprit to the fore masthead.
	var bow := Vector3(0, DECK_Y + 2.2, LENGTH * 0.5 + 3.4)
	var top := Vector3(0, DECK_Y + 8.5 * 0.8, 3.6)
	var stay := _part(_cyl(0.02, 0.02, bow.distance_to(top), 4), rope, (bow + top) * 0.5)
	stay.basis = Basis(Quaternion(Vector3.UP, (top - bow).normalized()))
	# Barrels, a coil of rope and crates on deck.
	for p in [Vector3(1.1, DECK_Y + 0.35, 1.2), Vector3(-1.2, DECK_Y + 0.35, 0.4), Vector3(-1.0, DECK_Y + 0.35, 1.1)]:
		_part(_cyl(0.3, 0.3, 0.6, 8), hull_mat, p)
	_part(_box(Vector3(0.8, 0.6, 0.8)), deck_mat, Vector3(1.2, DECK_Y + 0.3, -2.8))
	var coil := TorusMesh.new()
	coil.inner_radius = 0.18
	coil.outer_radius = 0.38
	coil.rings = 12
	coil.ring_segments = 6
	_part(coil, rope, Vector3(-1.1, DECK_Y + 0.1, 5.0))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.45)
	light.light_energy = 1.2
	light.omni_range = 7.0
	light.position = Vector3(0, DECK_Y + 1.8, -LENGTH * 0.5 + 0.6)
	add_child(light)
