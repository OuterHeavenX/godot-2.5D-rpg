class_name WeaponVisual
## Weapon models: the one in the hero's hand and the ones lying on the
## ground. The KayKit weapons fit the hero rig's hand slots as they are.

const MODELS := {
	"daggers": "res://src/player/weapons/dagger.gltf",
	"sword": "res://src/player/weapons/sword_1handed.gltf",
	"greatsword": "res://src/player/weapons/sword_2handed.gltf",
	"greataxe": "res://src/player/weapons/axe_2handed.gltf",
}
const HAND_NODE := "EquippedWeapon"

static var _cache := {}

static func build_model(type_id: String) -> Node3D:
	if type_id == "bow":
		return build_bow()
	var path := String(MODELS.get(type_id, ""))
	if path == "":
		return null
	if not _cache.has(path):
		_cache[path] = load(path)
	var packed := _cache[path] as PackedScene
	return packed.instantiate() as Node3D if packed != null else null

## Put a weapon in the hero's hands. Daggers are the ninja's own knives
## (both hands); everything else replaces the right-hand knife.
static func equip_on(rig: Node3D, weapon: Dictionary) -> void:
	if rig == null:
		return
	var type_id := String(weapon.get("type", "daggers"))
	var right := rig.find_child("handslot_r", true, false) as Node3D
	var knife := rig.find_child("Knife", true, false) as MeshInstance3D
	var offhand := rig.find_child("Knife_Offhand", true, false) as MeshInstance3D
	if right != null:
		var old := right.get_node_or_null(HAND_NODE)
		if old != null:
			right.remove_child(old)
			old.queue_free()
	var daggers := type_id == "daggers"
	if knife != null:
		knife.visible = daggers
	if offhand != null:
		offhand.visible = daggers
	var col := WeaponDB.rarity_color(int(weapon.get("rarity", 0)))
	var rarity := int(weapon.get("rarity", 0))
	if not daggers and right != null:
		var model := build_model(type_id)
		if model != null:
			model.name = HAND_NODE
			right.add_child(model)
			_glow(model, col, rarity)
	else:
		if knife != null:
			_glow(knife, col, rarity)
		if offhand != null:
			_glow(offhand, col, rarity)

## A recurve longbow, built from parts: two curved limbs, a wrapped grip
## and the string. It lies along the hand slot's Y axis, like a blade.
static func build_bow() -> Node3D:
	var root := Node3D.new()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.62, 0.42, 0.24)
	wood.roughness = 0.7
	var wrap := StandardMaterial3D.new()
	wrap.albedo_color = Color(0.20, 0.14, 0.11)
	var string_mat := StandardMaterial3D.new()
	string_mat.albedo_color = Color(0.92, 0.9, 0.82)
	const HALF := 0.62
	const BULGE := 0.16
	var pts: Array = []
	var n := 12
	for i in n + 1:
		var t := -1.0 + 2.0 * float(i) / float(n)
		var y := t * HALF
		# Belly forward of the grip, tips curling back (a recurve).
		var z := BULGE * (1.0 - t * t) - 0.05 * absf(t * t * t)
		pts.append(Vector3(0, y, z))
	for i in n:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var thick := 0.045 - 0.016 * absf(float(i) / float(n - 1) * 2.0 - 1.0)
		cm.top_radius = thick
		cm.bottom_radius = thick
		cm.height = a.distance_to(b) + 0.01
		cm.radial_segments = 6
		cm.rings = 1
		seg.mesh = cm
		seg.material_override = wood
		seg.position = (a + b) * 0.5
		var d := (b - a).normalized()
		seg.basis = Basis(Vector3(1, 0, 0), atan2(d.z, d.y))
		root.add_child(seg)
	var grip := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.038
	gm.bottom_radius = 0.038
	gm.height = 0.16
	gm.radial_segments = 8
	grip.mesh = gm
	grip.material_override = wrap
	grip.position = pts[n / 2]
	root.add_child(grip)
	var tip_a: Vector3 = pts[0]
	var tip_b: Vector3 = pts[n]
	var str_mi := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.01
	sm.bottom_radius = 0.01
	sm.height = tip_a.distance_to(tip_b)
	sm.radial_segments = 4
	sm.rings = 1
	str_mi.mesh = sm
	str_mi.material_override = string_mat
	str_mi.position = (tip_a + tip_b) * 0.5
	root.add_child(str_mi)
	root.scale = Vector3.ONE * 1.25
	return root

## Rare and better weapons shimmer in their colour.
static func _glow(n: Node, col: Color, rarity: int) -> void:
	var meshes: Array = []
	HitEffects._gather(n, meshes)
	var overlay: StandardMaterial3D = null
	if rarity >= WeaponDB.RARE:
		overlay = StandardMaterial3D.new()
		overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		overlay.albedo_color = Color(col.r, col.g, col.b, 0.18 + 0.08 * float(rarity - WeaponDB.RARE))
	for m in meshes:
		(m as MeshInstance3D).material_overlay = overlay
