class_name ShipDock
extends Node3D
## The old jetty on the south shore of the black water. For four hundred
## years nothing came up the water to use it. Once the Hollow Crown falls,
## the Grey Gull is tied up at its end and Captain Brisa waits on the
## boards, ready to carry the hero over the sea to Saltmere.

const JETTY_Z := 69.5
const JETTY_X0 := 21.5  # Landward end, on the grass.
const JETTY_X1 := 33.0  # Seaward end.
const JETTY_W := 3.0
## Where the boarding prompt waits, and where a voyage home lands.
const BOARD := Vector3(31.0, 0.0, JETTY_Z)
const ARRIVE := Vector3(26.5, 0.1, JETTY_Z)
const SHIP_POS := Vector3(41.5, 0.0, JETTY_Z + 0.2)

const CAPTAIN := {
	"name": "Captain Brisa",
	"dialogue": [
		"The Grey Gull. Fastest hull between here and the salt cliffs, and the only one fool enough to come up this water.",
		"Saltmere's three days west with a fair wind. Step aboard when you're ready.",
	],
	"tunic": Color(0.22, 0.34, 0.50),
	"kaykit": "Rogue",
}

var _ship: Node3D
var _captain: Node3D

func _ready() -> void:
	add_to_group("scenery")
	add_to_group("ship_dock")
	set_meta("region", Regions.SOUTH)
	_build_jetty()
	var qm := get_node("/root/QuestMan")
	qm.quests_changed.connect(_sync)
	qm.region_opened.connect(func(_r: String) -> void: _sync())
	_sync()

## True for points on the jetty's boards (monsters keep off it).
static func is_on_jetty(x: float, z: float, margin := 0.0) -> bool:
	return x > JETTY_X0 - margin and x < JETTY_X1 + margin \
		and absf(z - JETTY_Z) < JETTY_W * 0.5 + margin

func _sync() -> void:
	# Looked up, not named: this class is compiled before the autoloads
	# exist when a tool script loads it.
	var docked: bool = get_node("/root/QuestMan").region_unlocked(Regions.PORT)
	if docked and _ship == null:
		_ship = ShipModel.new()
		_ship.position = SHIP_POS
		# Lying alongside, bow to the east, out toward the open water.
		_ship.rotation.y = PI * 0.5
		add_child(_ship)
		_add_captain()
	elif not docked and _ship != null:
		_ship.queue_free()
		_ship = null
		if _captain != null:
			_captain.queue_free()
			_captain = null

func _add_captain() -> void:
	var v: Node3D = preload("res://src/npc/villager.gd").new()
	v.position = Vector3(23.6, 0.0, JETTY_Z + 0.9)
	v.set("npc_name", CAPTAIN["name"])
	v.set("dialogue", CAPTAIN["dialogue"])
	v.set("tunic_color", CAPTAIN["tunic"])
	v.set("wanders", false)
	v.set("kaykit_model", CAPTAIN["kaykit"])
	add_child(v)
	_captain = v

func _build_jetty() -> void:
	var wood := LandMats.rock("bark", Color(0.36, 0.28, 0.20), Color(0.27, 0.21, 0.15), 1.0, 0.9)
	var dark := LandMats.rock("bark", Color(0.20, 0.16, 0.12), Color(0.15, 0.12, 0.09), 1.0, 1.0)
	var length := JETTY_X1 - JETTY_X0
	var deck := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(length, 0.18, JETTY_W)
	deck.mesh = dm
	deck.material_override = wood
	deck.position = Vector3((JETTY_X0 + JETTY_X1) * 0.5, 0.01, JETTY_Z)
	add_child(deck)
	# Plank seams and the piles that hold it up.
	var x := JETTY_X0 + 0.4
	while x < JETTY_X1:
		var seam := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.04, 0.02, JETTY_W)
		seam.mesh = sm
		seam.material_override = dark
		seam.position = Vector3(x, 0.105, JETTY_Z)
		add_child(seam)
		x += 0.55
	for k in 6:
		var px := lerpf(JETTY_X0 + 1.0, JETTY_X1 - 0.2, float(k) / 5.0)
		for side in [-1.0, 1.0]:
			var pile := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.16
			pm.bottom_radius = 0.18
			pm.height = 1.6
			pm.radial_segments = 6
			pile.mesh = pm
			pile.material_override = dark
			pile.position = Vector3(px, 0.4, JETTY_Z + side * (JETTY_W * 0.5 + 0.05))
			add_child(pile)
	# A mooring post with a lantern at the end.
	var lamp := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.3, 0.4, 0.3)
	lamp.mesh = lm
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.8, 0.5)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.72, 0.38)
	glow.emission_energy_multiplier = 2.0
	lamp.material_override = glow
	lamp.position = Vector3(JETTY_X1 - 0.3, 1.25, JETTY_Z + 1.3)
	add_child(lamp)
	# Keep the hero on the boards: rails down both sides and across the end.
	var body := StaticBody3D.new()
	body.name = "JettyRails"
	add_child(body)
	for side in [-1.0, 1.0]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(length - 1.0, 3.0, 0.4)
		cs.shape = box
		cs.position = Vector3((JETTY_X0 + JETTY_X1) * 0.5 + 0.5, 1.5, JETTY_Z + side * (JETTY_W * 0.5 + 0.2))
		body.add_child(cs)
	# The shore blockers leave a gap for the jetty wider than its boards:
	# close the corners either side of it.
	for wing in [[66.6, 2.2], [71.9, 1.2]]:
		var wc := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(1.4, 3.0, float(wing[1]))
		wc.shape = wb
		wc.position = Vector3(IslandLake.WATER_X0 - 0.6, 1.0, float(wing[0]))
		body.add_child(wc)
	var end := CollisionShape3D.new()
	var eb := BoxShape3D.new()
	eb.size = Vector3(0.4, 3.0, JETTY_W + 0.8)
	end.shape = eb
	end.position = Vector3(JETTY_X1 + 0.2, 1.5, JETTY_Z)
	body.add_child(end)
	# The town's ground stops short of the water, so the boards need a floor.
	var floor_cs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(length + 4.0, 1.0, JETTY_W + 1.0)
	floor_cs.shape = fb
	floor_cs.position = Vector3((JETTY_X0 + JETTY_X1) * 0.5 + 1.0, -0.5, JETTY_Z)
	body.add_child(floor_cs)
