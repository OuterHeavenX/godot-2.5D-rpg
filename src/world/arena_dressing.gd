class_name ArenaDressing
extends RefCounted
## Set dressing for the Frozen Arena: what makes it a place and not a
## disc. Snowfields and frozen trees outside the ring, carved gate
## pillars with cold braziers, glowing runes and cracks in the black ice,
## the swords and shields of those who came before, banners, drifting
## frost. Purely visual: nothing here collides, so the fight is the same.
## Repeated pieces go in MultiMeshes to keep the draw count low on phones.

const C := Vector3(0, 0, -288)
## Top of the black-ice inlay and of the flagstone floor.
const INLAY_Y := 0.145
const FLOOR_Y := 0.065

var _arena: Node3D
var _rng: RandomNumberGenerator

func _init(arena: Node3D, rng: RandomNumberGenerator) -> void:
	_arena = arena
	_rng = rng

func build() -> void:
	_rng.seed = 51515
	_apron()
	_outer_rocks()
	_frozen_trees()
	_gate_pillars()
	_runes()
	_cracks()
	_rim_drifts()
	_remnants()
	_banners()
	_motes()

# --- helpers -----------------------------------------------------------

func _mat(col: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(col, 0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

func _mm(mesh: Mesh, mat: Material, xforms: Array, shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arena.add_child(mi)
	return mi

func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _cone(bottom: float, top: float, h: float, sides := 6) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = bottom
	c.top_radius = top
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c

func _xf(pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot) * Basis.from_scale(scl), pos)

## A spot on a ring around the centre, skipping the way in (south).
func _ring_spot(r_min: float, r_max: float, gap := 0.8) -> Vector3:
	for _try in 20:
		var ang := _rng.randf_range(0.0, TAU)
		if sin(ang) > gap:
			continue
		var r := _rng.randf_range(r_min, r_max)
		return C + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
	return C + Vector3(0, 0, -r_min)

## True for points in the playable rectangle of the north but clear of
## the corridor and the village wall.
func _outside_ok(p: Vector3) -> bool:
	if p.z > -272.5 or p.z < -305.0 or absf(p.x) > 31.0:
		return false
	if absf(p.x) < 6.0 and p.z > -281.0:
		return false
	return true

# --- outside the ring --------------------------------------------------

## Snow under and around the arena, above the dark backdrop.
func _apron() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(66.0, 35.0)
	mi.mesh = pm
	mi.material_override = LandMats.ground("snow", Color(0.62, 0.69, 0.80), Color(0.48, 0.55, 0.68), 6.0, 0.9)
	mi.position = Vector3(0.0, -0.14, -288.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arena.add_child(mi)

func _outer_rocks() -> void:
	var snow := LandMats.rock("snow", Color(0.80, 0.85, 0.92), Color(0.66, 0.72, 0.82), 2.0, 0.8)
	var stone := LandMats.rock("rock", Color(0.38, 0.42, 0.50), Color(0.27, 0.30, 0.38), 2.2, 1.0, 0.3)
	var drifts := {}
	var rocks := {}
	var caps := {}
	for k in 60:
		var p := C + Vector3(_rng.randf_range(-30.0, 30.0), 0.0, _rng.randf_range(-17.0, 17.0))
		if p.distance_to(C) < 16.5 or not _outside_ok(p):
			continue
		var seed := 700 + k % 6
		if k % 3 == 0:
			var s := _rng.randf_range(0.8, 2.2)
			var xf := _xf(p + Vector3(0, -0.2, 0), Vector3(0, _rng.randf() * TAU, 0), Vector3(s * 1.2, s * 0.8, s))
			rocks.get_or_add(seed, []).append(xf)
			caps.get_or_add(seed, []).append(xf.translated(Vector3(0, s * 0.22, 0)) \
				* Transform3D(Basis.from_scale(Vector3(0.92, 0.55, 0.92)), Vector3.ZERO))
		else:
			var s := _rng.randf_range(2.5, 6.0)
			drifts.get_or_add(seed, []).append(_xf(p + Vector3(0, -0.25, 0),
				Vector3(0, _rng.randf() * TAU, 0), Vector3(s, _rng.randf_range(0.35, 0.8), s * 0.6)))
	for seed in rocks:
		_mm(LandMats.stone_mesh(seed, 6), stone, rocks[seed])
		_mm(LandMats.stone_mesh(seed, 6), snow, caps[seed])
	for seed in drifts:
		_mm(LandMats.stone_mesh(seed, 7), snow, drifts[seed], false)

func _frozen_trees() -> void:
	var bark := LandMats.rock("bark", Color(0.42, 0.44, 0.50), Color(0.30, 0.32, 0.38), 1.2, 1.0)
	var trunks := []
	var limbs := []
	for k in 14:
		var p := C + Vector3(_rng.randf_range(-29.0, 29.0), 0.0, _rng.randf_range(-16.0, 16.0))
		if p.distance_to(C) < 18.0 or not _outside_ok(p):
			continue
		var h := _rng.randf_range(3.0, 6.0)
		var lean := Vector3(_rng.randf_range(-0.12, 0.12), 0, _rng.randf_range(-0.12, 0.12))
		var axis := (Vector3.UP + lean).normalized()
		var basis := Basis(Quaternion(Vector3.UP, axis)) * Basis.from_scale(Vector3(1, h, 1))
		trunks.append(Transform3D(basis, p + axis * h * 0.5))
		limbs.append_array(LandMats.limbs(_rng, p, axis, h, _rng.randi_range(2, 4)))
	_mm(_cone(0.26, 0.07, 1.0, 6), bark, trunks)
	_mm(_cone(0.07, 0.02, 1.0, 4), bark, limbs)

## Carved pillars at the mouth of the corridor, a cold fire on each.
func _gate_pillars() -> void:
	var stone: Material = LandMats.rock("paving", Color(0.42, 0.48, 0.60), Color(0.30, 0.35, 0.47), 1.7, 1.0, 0.3)
	var dark := _mat(Color(0.10, 0.12, 0.16), 0.5, 0.6)
	var snow := LandMats.rock("snow", Color(0.85, 0.89, 0.95), Color(0.72, 0.77, 0.86), 2.0, 0.8)
	var flame := _glow(Color(0.55, 0.85, 1.0), 4.0)
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ice := _mat(Color(0.70, 0.86, 1.0), 0.15, 0.1)
	var pillars := []
	var caps := []
	var copings := []
	var snows := []
	var bowls := []
	var flames := []
	var icicles := []
	for sx in [-1.0, 1.0]:
		var x: float = sx * 3.55
		pillars.append(_xf(Vector3(x, 2.2, -269.7), Vector3.ZERO, Vector3(1.25, 4.4, 1.3)))
		caps.append(_xf(Vector3(x, 4.55, -269.7), Vector3.ZERO, Vector3(1.7, 0.32, 1.75)))
		caps.append(_xf(Vector3(x, 0.25, -269.7), Vector3.ZERO, Vector3(1.6, 0.5, 1.65)))
		copings.append(_xf(Vector3(x, 3.1, -272.3), Vector3.ZERO, Vector3(1.3, 0.24, 4.6)))
		snows.append(_xf(Vector3(x, 4.74, -269.7), Vector3.ZERO, Vector3(1.6, 0.08, 1.65)))
		snows.append(_xf(Vector3(x, 3.25, -272.3), Vector3.ZERO, Vector3(1.15, 0.07, 4.4)))
		bowls.append(_xf(Vector3(x, 4.95, -269.7)))
		flames.append(_xf(Vector3(x, 5.35, -269.7), Vector3.ZERO, Vector3(1, 1, 1)))
		flames.append(_xf(Vector3(x + 0.12, 5.2, -269.6), Vector3(0.2, 0, 0.15), Vector3(0.6, 0.7, 0.6)))
		# Icicles off the inner edge of the caps and the corridor coping.
		for i in 9:
			var len := _rng.randf_range(0.25, 0.8)
			var ix: float = x - sx * 0.78
			var iz := _rng.randf_range(-270.4, -269.0) if i < 4 else _rng.randf_range(-274.4, -270.4)
			var top := 4.39 if i < 4 else 2.98
			ix = x - sx * (0.8 if i < 4 else 0.62)
			icicles.append(_xf(Vector3(ix, top - len * 0.5, iz), Vector3(PI, 0, 0), Vector3(1, len, 1)))
		var light := OmniLight3D.new()
		light.light_color = Color(0.45, 0.75, 1.0)
		light.light_energy = 1.6
		light.omni_range = 8.0
		light.shadow_enabled = false
		light.position = Vector3(x, 5.6, -269.4)
		_arena.add_child(light)
	_mm(BoxMesh.new(), stone, pillars)
	_mm(BoxMesh.new(), stone, caps)
	_mm(BoxMesh.new(), stone, copings)
	_mm(BoxMesh.new(), snow, snows, false)
	_mm(_cone(0.28, 0.5, 0.4, 8), dark, bowls)
	_mm(_cone(0.3, 0.0, 0.9, 5), flame, flames, false)
	_mm(_cone(0.07, 0.0, 1.0, 4), ice, icicles, false)

# --- the floor ---------------------------------------------------------

## Two rings and a circle of glyphs cut into the black ice, glowing.
func _runes() -> void:
	var rune := _glow(Color(0.45, 0.80, 1.0), 1.8)
	_arena.set("_rune_mat", rune)
	for rr in [[8.86, 9.06], [5.42, 5.56]]:
		var t := TorusMesh.new()
		t.inner_radius = rr[0]
		t.outer_radius = rr[1]
		t.rings = 64
		t.ring_segments = 4
		var mi := MeshInstance3D.new()
		mi.mesh = t
		mi.material_override = rune
		mi.scale = Vector3(1, 0.12, 1)
		mi.position = C + Vector3(0, INLAY_Y, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arena.add_child(mi)
	var bars := []
	var glyphs := 18
	for g in glyphs:
		var ang := TAU * g / glyphs
		var at := C + Vector3(cos(ang) * 7.2, INLAY_Y, sin(ang) * 7.2)
		var face := -ang + PI * 0.5
		var n := _rng.randi_range(2, 4)
		for b in n:
			var len := _rng.randf_range(0.35, 0.75)
			var off := Vector3(_rng.randf_range(-0.28, 0.28), 0, _rng.randf_range(-0.28, 0.28)).rotated(Vector3.UP, face)
			var rot: float = face + [0.0, PI * 0.5, PI * 0.25, -PI * 0.25][_rng.randi() % 4]
			bars.append(_xf(at + off, Vector3(0, rot, 0), Vector3(0.07, 0.012, len)))
	_mm(BoxMesh.new(), rune, bars, false)

## Cracks in the ice: faintly lit in the black inlay, dark in the stone.
func _cracks() -> void:
	var lit := _glow(Color(0.30, 0.60, 0.90), 0.9)
	var dark := _mat(Color(0.08, 0.12, 0.20), 0.4)
	var lit_xf := []
	var dark_xf := []
	for k in 22:
		var inner := k < 10
		var ang := _rng.randf_range(0.0, TAU)
		var r := _rng.randf_range(1.0, 4.5) if inner else _rng.randf_range(9.6, 12.0)
		var p := C + Vector3(cos(ang) * r, 0, sin(ang) * r)
		var heading := ang + _rng.randf_range(-0.6, 0.6)
		for seg in _rng.randi_range(3, 6):
			var len := _rng.randf_range(0.5, 1.3)
			heading += _rng.randf_range(-0.7, 0.7)
			var d := Vector3(cos(heading), 0, sin(heading)) * len
			var mid := p + d * 0.5
			var dist := Vector2(mid.x - C.x, mid.z - C.z).length()
			if inner and dist > 8.7:
				break
			if not inner and (dist > 12.6 or dist < 9.3):
				break
			var y := INLAY_Y if inner else FLOOR_Y
			var xf := _xf(mid + Vector3(0, y, 0), Vector3(0, -heading + PI * 0.5, 0),
				Vector3(_rng.randf_range(0.03, 0.07), 0.01, len + 0.04))
			(lit_xf if inner else dark_xf).append(xf)
			p += d
	_mm(BoxMesh.new(), lit, lit_xf, false)
	_mm(BoxMesh.new(), dark, dark_xf, false)

## Snow blown in against the foot of the shard ring.
func _rim_drifts() -> void:
	var snow := LandMats.rock("snow", Color(0.80, 0.85, 0.92), Color(0.66, 0.72, 0.82), 2.0, 0.8)
	var xfs := []
	for k in 22:
		var p := _ring_spot(11.2, 12.4, 0.75)
		var s := _rng.randf_range(1.2, 2.6)
		var ang := atan2(p.z - C.z, p.x - C.x)
		xfs.append(_xf(p + Vector3(0, FLOOR_Y - 0.1, 0), Vector3(0, -ang, 0),
			Vector3(s * 0.6, _rng.randf_range(0.25, 0.45), s)))
	_mm(LandMats.stone_mesh(733, 7), snow, xfs, false)

## Those who came before: swords in the ice, shields, helms, bones.
func _remnants() -> void:
	var steel := _mat(Color(0.62, 0.66, 0.72), 0.35, 0.8)
	var rust := _mat(Color(0.30, 0.24, 0.20), 0.8, 0.3)
	var wood := _mat(Color(0.30, 0.22, 0.16), 0.9)
	var bone := _mat(Color(0.82, 0.80, 0.72), 0.8)
	var blades := []
	var guards := []
	var grips := []
	var shields := []
	var bosses := []
	var helms := []
	var skulls := []
	var bones := []
	for k in 6:
		var p := _ring_spot(9.8, 11.6)
		var tilt := Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf() * TAU, _rng.randf_range(-0.35, 0.35))
		var b := Basis.from_euler(tilt)
		var base := p + Vector3(0, FLOOR_Y, 0)
		blades.append(Transform3D(b * Basis.from_scale(Vector3(0.09, 1.0, 0.025)), base + b * Vector3(0, 0.35, 0)))
		guards.append(Transform3D(b * Basis.from_scale(Vector3(0.36, 0.05, 0.06)), base + b * Vector3(0, 0.86, 0)))
		grips.append(Transform3D(b * Basis.from_scale(Vector3(0.05, 0.26, 0.05)), base + b * Vector3(0, 1.02, 0)))
	for k in 5:
		var p := _ring_spot(9.6, 12.0) + Vector3(0, FLOOR_Y + 0.02, 0)
		var rot := Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf() * TAU, _rng.randf_range(-0.25, 0.25))
		shields.append(_xf(p, rot))
		bosses.append(_xf(p + Basis.from_euler(rot) * Vector3(0, 0.05, 0), rot, Vector3(0.12, 0.08, 0.12)))
	for k in 4:
		var p := _ring_spot(9.8, 12.2) + Vector3(0, FLOOR_Y, 0)
		helms.append(_xf(p + Vector3(0, 0.1, 0), Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf() * TAU, 1.3)))
		skulls.append(_xf(p + Vector3(0.5, 0.11, 0.3), Vector3(0.3, _rng.randf() * TAU, 0), Vector3(0.9, 0.85, 1.0)))
		for i in 3:
			bones.append(_xf(p + Vector3(_rng.randf_range(-0.7, 0.7), 0.04, _rng.randf_range(-0.7, 0.7)),
				Vector3(PI * 0.5, _rng.randf() * TAU, 0), Vector3(1, _rng.randf_range(0.6, 1.0), 1)))
	_mm(BoxMesh.new(), steel, blades)
	_mm(BoxMesh.new(), rust, guards)
	_mm(BoxMesh.new(), wood, grips)
	_mm(_cone(0.45, 0.45, 0.06, 10), wood, shields)
	_mm(SphereMesh.new(), steel, bosses)
	var helm := SphereMesh.new()
	helm.radius = 0.2
	helm.height = 0.4
	helm.is_hemisphere = true
	_mm(helm, rust, helms)
	var skull := SphereMesh.new()
	skull.radius = 0.12
	skull.height = 0.22
	skull.radial_segments = 8
	skull.rings = 4
	_mm(skull, bone, skulls)
	_mm(_cone(0.03, 0.025, 0.5, 5), bone, bones)

## Tattered banners on poles beyond the ring, two flanking the way in.
func _banners() -> void:
	var pole := _mat(Color(0.14, 0.13, 0.14), 0.6, 0.4)
	var cloth := _mat(Color(0.16, 0.26, 0.46), 0.95)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trim := _mat(Color(0.75, 0.80, 0.88), 0.9)
	trim.cull_mode = BaseMaterial3D.CULL_DISABLED
	var poles := []
	var cloths := []
	var trims := []
	var spots := [Vector3(-5.6, 0, -276.0), Vector3(5.6, 0, -276.0)]
	for a in [PI * 1.25, PI * 1.5, PI * 1.75, PI * 0.95, PI * 0.05]:
		spots.append(C + Vector3(cos(a) * 16.2, 0, sin(a) * 16.2))
	for p in spots:
		var face := atan2(C.x - p.x, C.z - p.z)
		poles.append(_xf(p + Vector3(0, 2.4, 0), Vector3.ZERO, Vector3(1, 4.8, 1)))
		poles.append(_xf(p + Vector3(0, 4.6, 0), Vector3(0, face, PI * 0.5), Vector3(1, 1.3, 1)))
		var sway := _rng.randf_range(-0.08, 0.08)
		cloths.append(_xf(p + Vector3(0, 3.5, 0) + Vector3(sin(face), 0, cos(face)) * 0.06,
			Vector3(sway, face, 0), Vector3(1.0, 2.1, 1)))
		trims.append(_xf(p + Vector3(0, 2.4, 0) + Vector3(sin(face), 0, cos(face)) * 0.07,
			Vector3(sway, face, 0), Vector3(1.0, 0.14, 1)))
	_mm(_cone(0.06, 0.05, 1.0, 6), pole, poles)
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_mm(q, cloth, cloths)
	_mm(q, trim, trims, false)

## Motes of frost drifting up off the ice.
func _motes() -> void:
	var p := GPUParticles3D.new()
	p.amount = 48
	p.lifetime = 6.0
	p.preprocess = 6.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12, 0.3, 12)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.45
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	p.process_material = pm
	var dot := SphereMesh.new()
	dot.radius = 0.035
	dot.height = 0.07
	dot.radial_segments = 4
	dot.rings = 2
	dot.material = _glow(Color(0.6, 0.9, 1.0), 3.0)
	p.draw_pass_1 = dot
	p.position = C + Vector3(0, 0.5, 0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arena.add_child(p)
