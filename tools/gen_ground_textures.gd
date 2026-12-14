extends SceneTree
## Bakes the tiling detail textures the land shaders use, into
## res://assets/textures/ground/. Each kind is a grey detail map whose
## mean sits near 0.5 (the shader multiplies it into a tint, so one map
## serves many colours) and a normal map baked from the same heights.
##
##   godot --headless --path . -s tools/gen_ground_textures.gd
##
## Every map is seamless: the noise is sampled on a torus.

const OUT := "res://assets/textures/ground/"
const SIZE := 512

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_bake("ash", _ash)
	_bake("gravel", _gravel)
	_bake("mud", _mud)
	_bake("rock", _rock)
	_bake("bark", _bark)
	_bake("snow", _snow)
	_bake("paving", _paving)
	print("ground textures baked")
	quit(0)

func _noise(seed: int, freq: float, kind := FastNoiseLite.TYPE_SIMPLEX_SMOOTH,
		octaves := 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = kind
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = octaves
	return n

## A seamless noise layer, normalised to 0..1, as a flat array.
func _layer(n: FastNoiseLite) -> PackedFloat32Array:
	var img := n.get_seamless_image(SIZE, SIZE, false, false, 0.15, true)
	var out := PackedFloat32Array()
	out.resize(SIZE * SIZE)
	for y in SIZE:
		for x in SIZE:
			out[y * SIZE + x] = img.get_pixel(x, y).r
	return out

## Tiling Voronoi on a cells x cells grid: per pixel F1, F2 - F1 (both in
## cell units) and a 0..1 value per cell. Wraps exactly at the edges.
func _voronoi(seed: int, cells: int, jitter := 0.9) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var pts := PackedVector2Array()
	var vals := PackedFloat32Array()
	for j in cells:
		for i in cells:
			pts.append(Vector2(i + 0.5 + rng.randf_range(-0.5, 0.5) * jitter,
				j + 0.5 + rng.randf_range(-0.5, 0.5) * jitter))
			vals.append(rng.randf())
	var f1 := PackedFloat32Array()
	var edge := PackedFloat32Array()
	var cv := PackedFloat32Array()
	f1.resize(SIZE * SIZE)
	edge.resize(SIZE * SIZE)
	cv.resize(SIZE * SIZE)
	var k := float(cells) / SIZE
	for y in SIZE:
		for x in SIZE:
			var p := Vector2((x + 0.5) * k, (y + 0.5) * k)
			var ci := int(p.x)
			var cj := int(p.y)
			var d1 := INF
			var d2 := INF
			var best := 0
			for dj in range(-1, 2):
				for di in range(-1, 2):
					var gi := ci + di
					var gj := cj + dj
					var wi := posmod(gi, cells)
					var wj := posmod(gj, cells)
					var q := pts[wj * cells + wi] + Vector2(gi - wi, gj - wj)
					var d := p.distance_to(q)
					if d < d1:
						d2 = d1
						d1 = d
						best = wj * cells + wi
					elif d < d2:
						d2 = d
			var idx := y * SIZE + x
			f1[idx] = d1
			edge[idx] = d2 - d1
			cv[idx] = vals[best]
	return [f1, edge, cv]

func _bake(name: String, fn: Callable) -> void:
	var h := PackedFloat32Array()
	h.resize(SIZE * SIZE)
	var c := PackedFloat32Array()
	c.resize(SIZE * SIZE)
	fn.call(h, c)
	# Normalise the colour map to a mean of 0.5, keeping its contrast.
	var mean := 0.0
	for v in c:
		mean += v
	mean /= c.size()
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
	var bump := Image.create(SIZE, SIZE, false, Image.FORMAT_RF)
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var v := clampf(c[i] - mean + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
			var hv := clampf(h[i], 0.0, 1.0)
			bump.set_pixel(x, y, Color(hv, hv, hv))
	img.save_png(OUT + name + ".png")
	bump.convert(Image.FORMAT_RGBA8)
	bump.bump_map_to_normal_map(6.0)
	bump.save_png(OUT + name + "_n.png")
	print("  ", name)

## Wind-packed ash: soft drifts, a net of fine cracks, cinders and pale grit.
func _ash(h: PackedFloat32Array, c: PackedFloat32Array) -> void:
	var drift := _layer(_noise(11, 0.008, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 5))
	var grain := _layer(_noise(12, 0.2, FastNoiseLite.TYPE_VALUE, 2))
	var plates := _voronoi(13, 4, 1.0)
	var fine := _voronoi(15, 11, 1.0)
	var grit := _voronoi(14, 40, 1.0)
	for i in SIZE * SIZE:
		var d := drift[i]
		var g := grain[i]
		# Thin dark cracks along the plate borders, fading where drift covers.
		# Cracks wander: a second, finer net breaks up the big plates, and
		# both fade out under the drifts.
		var cover := smoothstep(0.7, 0.3, d)
		var crack := (1.0 - smoothstep(0.0, 0.05, plates[1][i] + (g - 0.5) * 0.06)) * cover
		crack = maxf(crack, (1.0 - smoothstep(0.0, 0.06, fine[1][i])) * cover * 0.35)
		var peb := 1.0 - smoothstep(0.12, 0.28, grit[0][i])
		var pv: float = grit[2][i]
		var hh := d * 0.55 + g * 0.1 - crack * 0.3
		var col := 0.40 + d * 0.28 + g * 0.14 - crack * 0.2
		if pv > 0.9:
			hh += peb * 0.3
			col += peb * 0.12
		elif pv < 0.07:
			hh += peb * 0.15
			col -= peb * 0.16
		h[i] = hh
		c[i] = col

## Packed road grit: small stones of mixed shades in darker fines.
func _gravel(h: PackedFloat32Array, c: PackedFloat32Array) -> void:
	var st := _voronoi(21, 22, 0.9)
	var fine := _layer(_noise(22, 0.3, FastNoiseLite.TYPE_VALUE, 2))
	var ruts := _layer(_noise(23, 0.01, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3))
	for i in SIZE * SIZE:
		var top := smoothstep(0.04, 0.22, st[1][i])
		var dome := 1.0 - clampf(st[0][i] * 1.4, 0.0, 1.0)
		var sv: float = st[2][i]
		var f := fine[i]
		var r := ruts[i]
		h[i] = top * (0.35 + dome * 0.35) + f * 0.08
		c[i] = 0.26 + top * (0.24 + sv * 0.26 + dome * 0.08) + f * 0.1 + r * 0.1

## Fen mud: wet smears, pooled hollows, a fine silt and trodden streaks.
func _mud(h: PackedFloat32Array, c: PackedFloat32Array) -> void:
	var blot := _layer(_noise(31, 0.007, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 5))
	var silt := _layer(_noise(32, 0.15, FastNoiseLite.TYPE_VALUE, 3))
	var smear := _layer(_noise(33, 0.025, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3))
	var bits := _voronoi(34, 30, 1.0)
	for i in SIZE * SIZE:
		var b := blot[i]
		var s := silt[i]
		var m := smear[i]
		var wet := smoothstep(0.36, 0.22, b)
		var bit := (1.0 - smoothstep(0.1, 0.22, bits[0][i])) * float(bits[2][i] > 0.85)
		h[i] = b * 0.6 + s * 0.08 + m * 0.1 - wet * 0.15 + bit * 0.3
		c[i] = 0.34 + b * 0.28 + s * 0.12 + m * 0.08 - wet * 0.18 + bit * 0.16

## Basalt: horizontal strata broken by joints, rough at every scale.
func _rock(h: PackedFloat32Array, c: PackedFloat32Array) -> void:
	var warp := _layer(_noise(41, 0.01, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3))
	var rough := _layer(_noise(42, 0.05, FastNoiseLite.TYPE_SIMPLEX, 5))
	var blocks := _voronoi(43, 4, 0.8)
	var grit := _layer(_noise(44, 0.35, FastNoiseLite.TYPE_VALUE, 1))
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			# Strata repeat a whole number of times so the map still tiles.
			var band := sin((y / float(SIZE) * 6.0 + warp[i] * 0.5) * TAU) * 0.5 + 0.5
			var r := rough[i]
			var joint := 1.0 - smoothstep(0.0, 0.07, blocks[1][i])
			var g := grit[i]
			var tone: float = blocks[2][i]
			h[i] = r * 0.5 + band * 0.2 - joint * 0.4 + g * 0.06
			c[i] = 0.34 + r * 0.24 + band * 0.12 + tone * 0.1 - joint * 0.32 + g * 0.1

## Bark: long vertical fibres split by deep furrows.
func _bark(h: PackedFloat32Array, c: PackedFloat32Array) -> void:
	var fib := _noise(51, 0.02, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 4)
	var raw := fib.get_seamless_image(SIZE, SIZE / 8, false, false, 0.15, true)
	raw.resize(SIZE, SIZE, Image.INTERPOLATE_CUBIC)
	var grain := _layer(_noise(52, 0.3, FastNoiseLite.TYPE_VALUE, 1))
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			# Generated 8x squashed then stretched back: fibres along the trunk.
			var f := raw.get_pixel(x, y).r
			var fur := smoothstep(0.36, 0.26, f)
			var g := grain[i]
			h[i] = f * 0.6 - fur * 0.4 + g * 0.05
			c[i] = 0.4 + f * 0.25 - fur * 0.3 + g * 0.1

## Old snow: soft wind ripples and a sparkle of crust.
func _snow(h: PackedFloat32Array, c: PackedFloat32Array) -> void:
	var soft := _layer(_noise(61, 0.01, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 4))
	var rip := _layer(_noise(62, 0.04, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 2))
	var crust := _layer(_noise(63, 0.4, FastNoiseLite.TYPE_VALUE, 1))
	for i in SIZE * SIZE:
		h[i] = soft[i] * 0.6 + rip[i] * 0.25
		c[i] = 0.44 + soft[i] * 0.14 + rip[i] * 0.06 + crust[i] * 0.06

## Worn paving: courses of slabs of uneven length, sunk mortar between,
## each slab its own shade and pitted all over.
func _paving(h: PackedFloat32Array, c: PackedFloat32Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	var rows := 8
	var rh := SIZE / rows
	var pit := _layer(_noise(72, 0.08, FastNoiseLite.TYPE_SIMPLEX, 4))
	var wear := _layer(_noise(73, 0.012, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3))
	# Slab edges per row: whole-texture widths so each row still wraps.
	var cuts := []
	var shades := []
	for r in rows:
		var row_cuts := [0]
		var x := 0
		while true:
			x += rng.randi_range(60, 150)
			if x > SIZE - 50:
				break
			row_cuts.append(x)
		row_cuts.append(SIZE)
		cuts.append(row_cuts)
		var sh := []
		for k in row_cuts.size():
			sh.append(rng.randf())
		shades.append(sh)
	for y in SIZE:
		var r := y / rh
		var ry := y - r * rh
		var row_cuts: Array = cuts[r]
		for x in SIZE:
			var k := 0
			while k < row_cuts.size() - 2 and x >= int(row_cuts[k + 1]):
				k += 1
			var x0: int = row_cuts[k]
			var x1: int = row_cuts[k + 1]
			var ex := mini(x - x0, x1 - x)
			var ey := mini(ry, rh - ry)
			var e := float(mini(ex, ey))
			var i := y * SIZE + x
			var bevel := smoothstep(2.0, 9.0, e + (pit[i] - 0.5) * 6.0)
			var shade: float = shades[r][k]
			h[i] = bevel * (0.55 + pit[i] * 0.25) + wear[i] * 0.1
			c[i] = 0.22 + bevel * (0.3 + shade * 0.18 + pit[i] * 0.16) + wear[i] * 0.1
