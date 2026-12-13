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
