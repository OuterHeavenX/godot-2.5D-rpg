class_name WeaponDrop
extends Node3D
## A weapon lying where a foe fell: the model turning slowly inside a beam
## of its rarity's colour, with its name over it. Walk over it to pick it
## up; with a full bag it stays put and says so.

const PICKUP_RADIUS := 1.5

var weapon: Dictionary = {}
var _t := 0.0
var _spin: Node3D
var _collected := false
var _warned := false
var _area: Area3D
var _retry := 0.0

static func create(w: Dictionary) -> WeaponDrop:
	var d := WeaponDrop.new()
	d.weapon = w
	return d

func _ready() -> void:
	add_to_group("weapon_drop")
	var col := WeaponDB.rarity_color(int(weapon.get("rarity", 0)))
	_spin = Node3D.new()
	add_child(_spin)
	var model := WeaponVisual.build_model(String(weapon.get("type", "daggers")))
	if model != null:
		model.rotation_degrees = Vector3(0, 0, 70)
		model.position = Vector3(0, 0.45, 0)
		_spin.add_child(model)
	# Beam of light: taller and brighter the rarer it is.
	var rarity := int(weapon.get("rarity", 0))
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.28
	cyl.height = 2.0 + 1.2 * float(rarity)
	cyl.radial_segments = 10
	cyl.cap_top = false
	cyl.cap_bottom = false
	beam.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(col.r, col.g, col.b, 0.22 + 0.06 * float(rarity))
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position.y = cyl.height * 0.5
	add_child(beam)
	if rarity >= WeaponDB.RARE:
		var light := OmniLight3D.new()
		light.light_color = col
		light.light_energy = 0.8 + 0.4 * float(rarity - WeaponDB.RARE)
		light.omni_range = 3.0
		light.shadow_enabled = false
		light.position.y = 0.6
		add_child(light)
	var label := Label3D.new()
	label.text = String(weapon.get("name", "Weapon"))
	label.font_size = 40
	label.pixel_size = 0.0045
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = col.lightened(0.25)
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.9)
	label.position = Vector3(0, 1.25, 0)
	add_child(label)
	var area := Area3D.new()
	_area = area
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = PICKUP_RADIUS
	cs.shape = sphere
	area.add_child(cs)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(func(_b): _warned = false)
	add_child(area)
	if rarity >= WeaponDB.EPIC:
		AudioMan.play("levelup", 1.6, -8.0)

func _process(delta: float) -> void:
	_t += delta
	_spin.position.y = sin(_t * 2.4) * 0.08
	_spin.rotation.y = _t * 1.2
	# Standing on it with a full bag, then scrapping something: pick it up
	# without having to step off and back on.
	_retry -= delta
	if _retry <= 0.0 and _warned and _area != null:
		_retry = 0.5
		for b in _area.get_overlapping_bodies():
			if try_collect(b):
				return

func _on_body_entered(body: Node3D) -> void:
	try_collect(body)

## Pick the weapon up (also used by tests).
func try_collect(body: Node) -> bool:
	if _collected or not body.is_in_group("player") or not body.has_method("add_weapon") \
			or bool(body.get("dead")):
		return false
	if not body.add_weapon(weapon):
		if not _warned:
			_warned = true
			var hud := get_tree().get_first_node_in_group("hud")
			if hud != null and hud.has_method("toast"):
				hud.toast("Weapon bag full — scrap something (ARMS tab)")
		return false
	_collected = true
	AudioMan.play("potion", 0.9, -2.0)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("loot_toast"):
		hud.loot_toast(weapon)
	queue_free()
	return true
