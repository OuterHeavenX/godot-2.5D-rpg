extends RefCounted
## Furnishes and dresses the interior rooms built by interiors.gd: textured
## floors and walls (plaster over wood panelling, or stone), timber posts,
## windows, wall sconces, rugs and per-room props. Everything is placed
## relative to the room origin; the shopkeeper spot (0, 0, -2.5) and the
## walkway up from the south edge are kept clear.

const KAY := "res://assets/kaykit_dungeon/"
const PROPS := "res://src/world/props/"
const H := 4.0  # wall height (matches interiors.gd)

var root: Node3D
var o: Vector3          # room origin
var w: float            # width (x)
var d: float            # depth (z)
var stone := false      # stone walls instead of plaster + panelling
var cold := false       # Grimholt palette (fur rugs, frosty windows)
var body: StaticBody3D  # collision for the larger furniture

static var _tex := {}

func _init(parent: Node3D, origin: Vector3, size: Vector2, stone_walls: bool, cold_room: bool) -> void:
	root = parent
	o = origin
	w = size.x
	d = size.y
	stone = stone_walls
	cold = cold_room
	body = StaticBody3D.new()
	body.position = o
	root.add_child(body)

# ---------------------------------------------------------------- textures

static func tex(key: String) -> Texture2D:
	if not _tex.has(key):
		match key:
			"plank": _tex[key] = _make_plank()
			"stone": _tex[key] = _make_stone()
			"plaster": _tex[key] = _make_plaster()
			"flag": _tex[key] = _make_flagstone()
			"rug_red": _tex[key] = _make_rug(Color(0.55, 0.14, 0.12), Color(0.85, 0.66, 0.30), Color(0.20, 0.10, 0.12))
			"rug_blue": _tex[key] = _make_rug(Color(0.16, 0.24, 0.42), Color(0.82, 0.72, 0.45), Color(0.10, 0.12, 0.20))
			"rug_green": _tex[key] = _make_rug(Color(0.20, 0.34, 0.22), Color(0.80, 0.70, 0.42), Color(0.12, 0.16, 0.10))
			"fur": _tex[key] = _make_fur()
	return _tex[key]

static func _make_plank() -> Texture2D:
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77031
	var ph := s / 8
	var tones: Array[float] = []
	for p in 8:
		tones.append(rng.randf_range(0.82, 1.0))
	for y in s:
		var plank: int = mini(y / ph, 7)
		for x in s:
			var v: float = tones[plank]
			v *= 1.0 + 0.07 * sin(float(x) * 0.13 + float(plank) * 2.3) + 0.05 * sin(float(x) * 0.037 + float(y) * 0.9)
			v *= 1.0 + rng.randf_range(-0.04, 0.04)
			var c := Color(0.92 * v, 0.86 * v, 0.78 * v)
			if y % ph < 1:
				c = Color(0.30, 0.26, 0.22)
			var seam := (plank * 53 + 20) % s
			if absi(x - seam) < 1:
				c = Color(0.34, 0.30, 0.26)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_stone() -> Texture2D:
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91337
	var ch := s / 6
	var bw := s / 2
	for y in s:
		var course: int = mini(y / ch, 5)
		var off := (course % 2) * (bw / 2)
		for x in s:
			var bx := (x + off) % s
			var block := bx / bw
			var tone := 0.86 + 0.14 * absf(sin(float(course * 7 + block) * 3.1))
			var v := tone * (1.0 + rng.randf_range(-0.05, 0.05))
			var c := Color(0.86 * v, 0.84 * v, 0.80 * v)
			var ey := y % ch
			var ex := bx % bw
			if ey < 2 or ex < 2:
				c = Color(0.30, 0.28, 0.26)
			elif ey == 2 or ex == 2:
				c = c.darkened(0.25)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_flagstone() -> Texture2D:
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var cell := s / 4
	for y in s:
		var row := y / cell
		var off := (row % 2) * (cell / 2)
		for x in s:
			var cx := ((x + off) % s) / cell
			var tone := 0.80 + 0.2 * absf(sin(float(row * 5 + cx) * 2.7))
			var v := tone * (1.0 + rng.randf_range(-0.06, 0.06))
			var c := Color(0.82 * v, 0.80 * v, 0.76 * v)
			if y % cell < 2 or (x + off) % cell < 2:
				c = Color(0.26, 0.24, 0.22)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_plaster() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 5150
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var src := noise.get_seamless_image(128, 128)
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	for y in 128:
		for x in 128:
			var n := src.get_pixel(x, y).r
			var v := 0.84 + 0.16 * n + rng.randf_range(-0.02, 0.02)
			img.set_pixel(x, y, Color(v, v * 0.97, v * 0.92))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_rug(base: Color, accent: Color, dark: Color) -> Texture2D:
	var sw := 96
	var sh := 128
	var img := Image.create(sw, sh, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for y in sh:
		for x in sw:
			var e: int = mini(mini(x, sw - 1 - x), mini(y, sh - 1 - y))
			var c := base
			if e < 4:
				c = dark
			elif e < 7:
				c = accent
			elif e < 12:
				c = dark.lerp(base, 0.4)
				if (x + y) % 6 < 2:
					c = accent.darkened(0.2)
			elif e < 14:
				c = accent
			else:
				# Diamond medallion and a lattice of small diamonds.
				var dx := absf(float(x) - sw * 0.5) / (sw * 0.5)
				var dy := absf(float(y) - sh * 0.5) / (sh * 0.5)
				var dd := dx + dy
				if dd < 0.32:
					c = accent if dd > 0.24 else dark.lerp(base, 0.3)
				elif dd < 0.38:
					c = dark
				elif (x / 8 + y / 8) % 2 == 0 and (x % 8 + y % 8) % 8 == 4:
					c = accent.darkened(0.15)
			c = c * (1.0 + rng.randf_range(-0.05, 0.05))
			img.set_pixel(x, y, Color(c.r, c.g, c.b))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_fur() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.09
	var src := noise.get_seamless_image(96, 96)
	var img := Image.create(96, 96, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for y in 96:
		for x in 96:
			var n := src.get_pixel(x, y).r
			var v := 0.72 + 0.25 * n + rng.randf_range(-0.1, 0.1)
			img.set_pixel(x, y, Color(v * 0.96, v * 0.93, v * 0.88))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- helpers

func mat(color: Color, t: Texture2D = null, uv := Vector3.ONE, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.88
	if t != null:
		m.albedo_texture = t
		m.uv1_scale = uv
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m

func box(p: Vector3, size: Vector3, m: Material, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = o + p
	mi.rotation.y = rot_y
	root.add_child(mi)
	return mi

func cyl(p: Vector3, r: float, h: float, m: Material, top_r := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r if top_r < 0.0 else top_r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = o + p + Vector3(0, h * 0.5, 0)
	root.add_child(mi)
	return mi

func ball(p: Vector3, r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = m
	mi.position = o + p
	root.add_child(mi)
	return mi

func solid(p: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = p + Vector3(0, size.y * 0.5, 0)
	body.add_child(cs)

func light(p: Vector3, col: Color, energy: float, rng_m: float) -> void:
	var l := OmniLight3D.new()
	l.position = o + p
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	root.add_child(l)

func model(path: String, p: Vector3, rot_y := 0.0, s := 1.0) -> Node3D:
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("interior decor: failed to load " + path)
		return null
	var inst := packed.instantiate() as Node3D
	inst.position = o + p
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * s
	root.add_child(inst)
	return inst

func kay(file: String, p: Vector3, rot_y := 0.0, s := 1.0) -> Node3D:
	return model(KAY + file, p, rot_y, s)

func prop(file: String, p: Vector3, rot_y := 0.0, s := 4.0) -> Node3D:
	return model(PROPS + file, p, rot_y, s)

var wood: StandardMaterial3D:
	get: return mat(Color(0.42, 0.28, 0.18), tex("plank"), Vector3(1, 1, 1))
var dark_wood: StandardMaterial3D:
	get: return mat(Color(0.26, 0.17, 0.11), tex("plank"), Vector3(1, 1, 1))
var iron: StandardMaterial3D:
	get:
		var m := mat(Color(0.22, 0.22, 0.24))
		m.metallic = 0.6
		m.roughness = 0.5
		return m

# ---------------------------------------------------------------- shell

## Floor, wall finish, panelling, posts, windows and sconces.
func dress_shell(floor_tint: Color, wall_tint: Color) -> void:
	# Floor.
	var ft := tex("flag") if stone else tex("plank")
	var floor_uv := Vector3(w / 2.0, d / 2.0, 1) if stone else Vector3(w / 2.2, d / 1.6, 1)
	var floor := box(Vector3(0, -0.1, 0), Vector3(w, 0.2, d), mat(floor_tint, ft, floor_uv))
	floor.name = "Floor"
	# Wall faces, with a cladding slightly inside the collision walls.
	var wt := tex("stone") if stone else tex("plaster")
	var t := 0.06
	var inset := 0.15 + t * 0.5
	var nuv := Vector3(w / 2.4, H / 2.4, 1) if stone else Vector3(w / 4.0, 1.0, 1)
	var suv := Vector3(d / 2.4, H / 2.4, 1) if stone else Vector3(d / 4.0, 1.0, 1)
	box(Vector3(0, H / 2, -d / 2 + inset), Vector3(w, H, t), mat(wall_tint, wt, nuv))
	box(Vector3(-w / 2 + inset, H / 2, 0), Vector3(t, H, d), mat(wall_tint, wt, suv))
	box(Vector3(w / 2 - inset, H / 2, 0), Vector3(t, H, d), mat(wall_tint, wt, suv))
	var trim := dark_wood
	var face := 0.15 + t + 0.03
	if not stone:
		# Wood panelling on the lower wall, topped with a rail.
		var ph := 1.15
		var pan := mat(Color(0.38, 0.25, 0.16), tex("plank"), Vector3(w / 3.0, 0.6, 1))
		box(Vector3(0, ph / 2, -d / 2 + face), Vector3(w, ph, 0.05), pan)
		var pan_s := mat(Color(0.38, 0.25, 0.16), tex("plank"), Vector3(d / 3.0, 0.6, 1))
		box(Vector3(-w / 2 + face, ph / 2, 0), Vector3(0.05, ph, d), pan_s)
		box(Vector3(w / 2 - face, ph / 2, 0), Vector3(0.05, ph, d), pan_s)
		box(Vector3(0, ph, -d / 2 + face + 0.04), Vector3(w, 0.1, 0.12), trim)
		box(Vector3(-w / 2 + face + 0.04, ph, 0), Vector3(0.12, 0.1, d), trim)
		box(Vector3(w / 2 - face - 0.04, ph, 0), Vector3(0.12, 0.1, d), trim)
	else:
		# Plinth course along the foot of the stone walls.
		var pm := mat(Color(0.36, 0.34, 0.33), tex("stone"), Vector3(w / 2.0, 0.3, 1))
		box(Vector3(0, 0.2, -d / 2 + face), Vector3(w, 0.4, 0.14), pm)
		box(Vector3(-w / 2 + face, 0.2, 0), Vector3(0.14, 0.4, d), pm)
		box(Vector3(w / 2 - face, 0.2, 0), Vector3(0.14, 0.4, d), pm)
	# Top beam and posts (posts every ~3 m, plus the corners).
	box(Vector3(0, H - 0.12, -d / 2 + face + 0.05), Vector3(w, 0.24, 0.22), trim)
	box(Vector3(-w / 2 + face + 0.05, H - 0.12, 0), Vector3(0.22, 0.24, d), trim)
	box(Vector3(w / 2 - face - 0.05, H - 0.12, 0), Vector3(0.22, 0.24, d), trim)
	var nx: int = maxi(2, int(round(w / 3.0)))
	for i in nx + 1:
		var x: float = -w / 2 + 0.25 + (w - 0.5) * float(i) / float(nx)
		box(Vector3(x, H / 2, -d / 2 + face + 0.05), Vector3(0.24, H, 0.2), trim)
	var nz: int = maxi(2, int(round(d / 3.0)))
	for i in nz + 1:
		var z: float = -d / 2 + 0.25 + (d - 0.5) * float(i) / float(nz)
		if z > d / 2 - 0.6:
			z = d / 2 - 0.12  # end post right at the open south edge
		box(Vector3(-w / 2 + face + 0.05, H / 2, z), Vector3(0.2, H, 0.24), trim)
		box(Vector3(w / 2 - face - 0.05, H / 2, z), Vector3(0.2, H, 0.24), trim)

func window_north(x: float, y := 2.5, ww := 1.3, wh := 1.0) -> void:
	var z := -d / 2 + 0.26
	_window(Vector3(x, y, z), Vector3(ww, wh, 0.04), false)

func window_side(east: bool, z: float, y := 2.5, ww := 1.3, wh := 1.0) -> void:
	var x := (w / 2 - 0.26) * (1.0 if east else -1.0)
	_window(Vector3(x, y, z), Vector3(0.04, wh, ww), true)

func _window(c: Vector3, size: Vector3, side: bool) -> void:
	var glass_col := Color(0.62, 0.78, 0.95) if cold else Color(0.55, 0.70, 0.88)
	box(c, size, mat(glass_col, null, Vector3.ONE, 0.9))
	var f := dark_wood
	var span := size.z if side else size.x
	var hgt := size.y
	var bar := 0.09
	var dep := 0.12
	var along := func(off: float, length: float, horizontal: bool) -> void:
		var p := c
		var s := Vector3()
		if horizontal:
			p.y += off
			s = Vector3(dep, bar, length) if side else Vector3(length, bar, dep)
		else:
			if side: p.z += off
			else: p.x += off
			s = Vector3(dep, length, bar) if side else Vector3(bar, length, dep)
		box(p, s, f)
	along.call(hgt / 2, span + bar * 2, true)
	along.call(-hgt / 2, span + bar * 2, true)
	along.call(0.0, span, true)
	along.call(span / 2, hgt, false)
	along.call(-span / 2, hgt, false)
	along.call(0.0, hgt, false)
	# Sill.
	var sill := c + Vector3(0, -hgt / 2 - 0.08, 0)
	if side: sill.x += -0.06 * signf(c.x)
	else: sill.z += 0.06
	box(sill, Vector3(0.22, 0.07, span + 0.3) if side else Vector3(span + 0.3, 0.07, 0.22), f)

## Iron wall sconce with a candle flame and a small warm light.
func sconce(p: Vector3, facing: Vector3) -> void:
	box(p - facing * 0.04, Vector3(0.14, 0.26, 0.14), iron)
	box(p + facing * 0.1 + Vector3(0, -0.06, 0), Vector3(0.22, 0.04, 0.22), iron)
	cyl(p + facing * 0.1 + Vector3(0, -0.04, 0), 0.04, 0.16, mat(Color(0.93, 0.89, 0.78)))
	ball(p + facing * 0.1 + Vector3(0, 0.16, 0), 0.05, mat(Color(1.0, 0.72, 0.32), null, Vector3.ONE, 4.0))
	light(p + facing * 0.4 + Vector3(0, 0.1, 0), Color(1.0, 0.72, 0.42), 0.9, 5.0)

func sconce_north(x: float, y := 2.3) -> void:
	sconce(Vector3(x, y, -d / 2 + 0.3), Vector3(0, 0, 1))

func sconce_side(east: bool, z: float, y := 2.3) -> void:
	var s := 1.0 if east else -1.0
	sconce(Vector3(s * (w / 2 - 0.3), y, z), Vector3(-s, 0, 0))

func rug(p: Vector3, size: Vector2, key: String, rot_y := 0.0) -> void:
	var m := mat(Color(1, 1, 1), tex(key))
	if key == "fur":
		m.albedo_color = Color(0.70, 0.68, 0.64)
	box(p + Vector3(0, 0.012, 0), Vector3(size.x, 0.02, size.y), m, rot_y)

# ---------------------------------------------------------------- props

## A shop counter with a dark top; solid.
func counter(p: Vector3, length: float, depth := 0.7) -> void:
	box(p + Vector3(0, 0.46, 0), Vector3(length, 0.92, depth), mat(Color(0.40, 0.27, 0.17), tex("plank"), Vector3(length / 1.5, 0.6, 1)))
	box(p + Vector3(0, 0.96, 0), Vector3(length + 0.14, 0.08, depth + 0.12), dark_wood)
	box(p + Vector3(0, 0.05, depth * 0.5 + 0.02), Vector3(length, 0.1, 0.04), dark_wood)
	solid(p, Vector3(length + 0.1, 1.0, depth + 0.1))

func bottle(p: Vector3, col: Color, s := 1.0) -> void:
	var m := mat(col, null, Vector3.ONE, 0.35)
	m.roughness = 0.25
	cyl(p, 0.07 * s, 0.18 * s, m)
	cyl(p + Vector3(0, 0.18 * s, 0), 0.07 * s, 0.06 * s, m, 0.025 * s)
	cyl(p + Vector3(0, 0.24 * s, 0), 0.026 * s, 0.05 * s, mat(Color(0.55, 0.40, 0.25)))

func jar(p: Vector3, col: Color) -> void:
	cyl(p, 0.1, 0.2, mat(col))
	cyl(p + Vector3(0, 0.2, 0), 0.08, 0.04, mat(Color(0.45, 0.32, 0.22)))

func book_row(p: Vector3, n: int, along_x := true) -> void:
	var cols := [Color(0.45, 0.12, 0.10), Color(0.15, 0.25, 0.40), Color(0.20, 0.32, 0.18), Color(0.50, 0.38, 0.15), Color(0.30, 0.20, 0.30)]
	var off := 0.0
	for i in n:
		var t := 0.06 + 0.02 * float(i % 3)
		var h := 0.24 + 0.04 * float((i * 7) % 3)
		var q := p + (Vector3(off, h / 2, 0) if along_x else Vector3(0, h / 2, off))
		box(q, Vector3(t, h, 0.18) if along_x else Vector3(0.18, h, t), mat(cols[i % cols.size()]))
		off += t + 0.01

func coin_pile(p: Vector3) -> void:
	var g := mat(Color(0.95, 0.75, 0.30), null, Vector3.ONE, 0.25)
	g.metallic = 0.8
	g.roughness = 0.35
	cyl(p, 0.12, 0.04, g)
	cyl(p + Vector3(0.05, 0.04, 0.02), 0.08, 0.035, g)
	cyl(p + Vector3(-0.08, 0, 0.09), 0.05, 0.02, g)

## Wall shelf (KayKit) on the north wall with things on it.
func shelf_north(x: float, y: float, items: String) -> void:
	var z := -d / 2 + 0.3
	kay("shelf_small.gltf.glb", Vector3(x, y, z))
	var top := y + 0.1
	match items:
		"potions":
			var cols := [Color(0.85, 0.15, 0.15), Color(0.2, 0.45, 0.95), Color(0.25, 0.8, 0.35), Color(0.75, 0.3, 0.85)]
			for i in 4:
				bottle(Vector3(x - 0.36 + i * 0.24, top, z + 0.25), cols[i])
		"jars":
			jar(Vector3(x - 0.3, top, z + 0.25), Color(0.62, 0.50, 0.34))
			jar(Vector3(x + 0.0, top, z + 0.25), Color(0.40, 0.48, 0.42))
			jar(Vector3(x + 0.3, top, z + 0.25), Color(0.60, 0.42, 0.30))
		"books":
			book_row(Vector3(x - 0.4, top, z + 0.25), 9)
		"ingots":
			var ir := iron
			for i in 3:
				box(Vector3(x - 0.3 + i * 0.3, top + 0.04, z + 0.25), Vector3(0.24, 0.08, 0.12), ir)
			var gold := mat(Color(0.9, 0.7, 0.3))
			gold.metallic = 0.8
			box(Vector3(x, top + 0.12, z + 0.25), Vector3(0.24, 0.08, 0.12), gold)

func crate_stack(p: Vector3, rot := 0.0) -> void:
	prop("crate_A_big.gltf", p, rot)
	solid(p + Vector3(0, 0, 0.9), Vector3(0.9, 0.9, 1.8))
	prop("crate_B_big.gltf", p + Vector3(0, 0, 0.9), rot + 0.3)
	prop("crate_A_small.gltf", p + Vector3(0, 0.84, 0.4), rot - 0.2)

func barrels(p: Vector3) -> void:
	prop("barrel.gltf", p)
	prop("barrel.gltf", p + Vector3(0, 0, 0.9), 0.6)
	prop("barrel.gltf", p + Vector3(-0.8, 0, 0.4), 1.2)
	solid(p + Vector3(-0.4, 0, 0.45), Vector3(1.7, 0.9, 1.8))

## Hearth with fire and a stone chimney breast against a wall.
func fireplace(p: Vector3, along_x: bool, facing: float) -> void:
	var sm := mat(Color(0.55, 0.52, 0.50), tex("stone"), Vector3(1.2, 0.8, 1))
	var wdt := 2.2
	var dep := 0.8
	var sz := Vector3(wdt, 1.3, dep) if along_x else Vector3(dep, 1.3, wdt)
	box(p + Vector3(0, 0.65, 0), sz, sm)
	var chim := Vector3(wdt * 0.7, H - 1.3, dep * 0.7) if along_x else Vector3(dep * 0.7, H - 1.3, wdt * 0.7)
	var back := (Vector3(0, 0, -dep * 0.15) if along_x else Vector3(-dep * 0.15, 0, 0)) * facing
	box(p + back + Vector3(0, 1.3 + chim.y / 2, 0), chim, sm)
	# Mantel shelf.
	var mantel := Vector3(wdt + 0.3, 0.1, dep + 0.15) if along_x else Vector3(dep + 0.15, 0.1, wdt + 0.3)
	box(p + Vector3(0, 1.35, 0), mantel, dark_wood)
	# Fire opening + embers on the face.
	var fwd := (Vector3(0, 0, dep * 0.5 + 0.01) if along_x else Vector3(dep * 0.5 + 0.01, 0, 0)) * facing
	var hole := Vector3(1.1, 0.7, 0.04) if along_x else Vector3(0.04, 0.7, 1.1)
	box(p + fwd + Vector3(0, 0.45, 0), hole, mat(Color(0.05, 0.03, 0.02)))
	var ember := mat(Color(1.0, 0.45, 0.12), null, Vector3.ONE, 3.0)
	box(p + fwd * 1.02 + Vector3(0, 0.18, 0), Vector3(0.7, 0.12, 0.05) if along_x else Vector3(0.05, 0.12, 0.7), ember)
	ball(p + fwd * 1.04 + Vector3(0, 0.36, 0), 0.16, mat(Color(1.0, 0.62, 0.2), null, Vector3.ONE, 3.5))
	light(p + fwd * 2.2 + Vector3(0, 0.6, 0), Color(1.0, 0.55, 0.25), 2.0, 6.5)
	solid(p, sz + Vector3(0.1, 0, 0.1))

func bed(p: Vector3, blanket: Color) -> void:
	# Head against the north wall, running south.
	box(p + Vector3(0, 0.22, 0), Vector3(1.3, 0.3, 2.2), wood)
	box(p + Vector3(0, 0.45, 0.05), Vector3(1.2, 0.18, 2.05), mat(Color(0.88, 0.84, 0.74)))
	box(p + Vector3(0, 0.56, 0.35), Vector3(1.24, 0.06, 1.5), mat(blanket))
	box(p + Vector3(0, 0.6, -0.75), Vector3(0.8, 0.14, 0.4), mat(Color(0.95, 0.93, 0.88)))
	box(p + Vector3(0, 0.6, -1.1), Vector3(1.4, 1.2, 0.12), dark_wood)
	box(p + Vector3(0, 0.3, 1.1), Vector3(1.4, 0.6, 0.1), dark_wood)
	solid(p, Vector3(1.4, 0.7, 2.3))

func chest(p: Vector3, rot := 0.0) -> void:
	box(p + Vector3(0, 0.25, 0), Vector3(0.95, 0.5, 0.55), wood, rot)
	box(p + Vector3(0, 0.55, 0), Vector3(0.97, 0.12, 0.57), dark_wood, rot)
	var ir := iron
	box(p + Vector3(0, 0.3, 0), Vector3(1.0, 0.06, 0.6), ir, rot)
	box(p + Vector3(0, 0.36, 0), Vector3(0.1, 0.14, 0.6), ir, rot)
	solid(p, Vector3(1.0, 0.6, 0.6))

func anvil(p: Vector3) -> void:
	cyl(p, 0.32, 0.5, mat(Color(0.34, 0.22, 0.14)))
	var ir := iron
	box(p + Vector3(0, 0.56, 0), Vector3(0.36, 0.12, 0.26), ir)
	box(p + Vector3(0, 0.7, 0), Vector3(0.72, 0.18, 0.28), ir)
	box(p + Vector3(0.45, 0.72, 0), Vector3(0.24, 0.1, 0.16), ir)
	solid(p, Vector3(0.7, 0.8, 0.6))

func forge(p: Vector3) -> void:
	var sm := mat(Color(0.48, 0.44, 0.42), tex("stone"), Vector3(1.0, 0.6, 1))
	box(p + Vector3(0, 0.5, 0), Vector3(2.2, 1.0, 1.4), sm)
	box(p + Vector3(0, 1.02, 0.05), Vector3(1.6, 0.06, 0.9), mat(Color(0.20, 0.08, 0.05)))
	for i in 7:
		ball(p + Vector3(-0.6 + i * 0.2, 1.06, 0.05 + 0.15 * sin(i * 1.7)), 0.09, mat(Color(1.0, 0.30 + 0.08 * (i % 3), 0.06), null, Vector3.ONE, 2.5))
	# Hood and chimney up to the beam.
	box(p + Vector3(0, 2.1, -0.15), Vector3(1.9, 0.5, 1.1), sm)
	box(p + Vector3(0, 3.1, -0.35), Vector3(1.1, 1.6, 0.7), sm)
	light(p + Vector3(0, 1.6, 1.0), Color(1.0, 0.5, 0.2), 2.6, 7.0)
	solid(p, Vector3(2.3, 1.1, 1.5))

func tool_bench(p: Vector3) -> void:
	kay("table_long.gltf.glb", p, 0.0, 0.8)
	solid(p, Vector3(1.6, 0.85, 3.2))
	var ir := iron
	box(p + Vector3(0.1, 0.84, -0.9), Vector3(0.5, 0.06, 0.08), mat(Color(0.4, 0.28, 0.16)))
	box(p + Vector3(0.38, 0.86, -0.9), Vector3(0.12, 0.1, 0.18), ir)
	box(p + Vector3(-0.2, 0.84, 0.2), Vector3(0.12, 0.05, 0.7), ir)
	for i in 3:
		box(p + Vector3(0.2, 0.84, 0.6 + i * 0.25), Vector3(0.3, 0.07, 0.14), ir)
