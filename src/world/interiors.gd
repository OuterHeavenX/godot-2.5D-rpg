extends Node3D
## Builds interior rooms for enterable buildings. Rooms are placed far
## off-map (x=500+) so the player can be teleported inside.
## Each room: open-fronted shell, collision, light, NPC; interior_decor.gd
## supplies textures and furniture.

const _Decor := preload("res://src/world/interior_decor.gd")

const ROOM_X := 500.0  # Base X for interiors
const ROOM_SPACING := 40.0  # Distance between rooms

# Room definitions: [name, size (Vector2 xz), wall_color, floor_color]
const ROOMS := [
	{"name": "market", "size": Vector2(12, 10), "wall": Color(0.55, 0.42, 0.30), "floor": Color(0.45, 0.35, 0.25)},
	{"name": "tavern", "size": Vector2(14, 12), "wall": Color(0.50, 0.38, 0.28), "floor": Color(0.42, 0.32, 0.22)},
	{"name": "blacksmith", "size": Vector2(12, 10), "wall": Color(0.45, 0.38, 0.32), "floor": Color(0.35, 0.30, 0.25)},
	{"name": "house_a", "size": Vector2(10, 8), "wall": Color(0.60, 0.52, 0.42), "floor": Color(0.48, 0.40, 0.30)},
	# Grimholt: colder stone, northern NPCs.
	{"name": "grimholt_tavern", "size": Vector2(14, 12), "wall": Color(0.42, 0.45, 0.52), "floor": Color(0.34, 0.36, 0.42)},
	{"name": "grimholt_market", "size": Vector2(12, 10), "wall": Color(0.48, 0.44, 0.40), "floor": Color(0.38, 0.35, 0.32)},
	{"name": "grimholt_house", "size": Vector2(10, 8), "wall": Color(0.52, 0.50, 0.46), "floor": Color(0.40, 0.38, 0.34)},
]

var _rooms := {}  # name -> {"origin": Vector3, "exit_pos": Vector3}

func _ready() -> void:
	for i in ROOMS.size():
		var room = ROOMS[i]
		var origin := Vector3(ROOM_X + i * ROOM_SPACING, 0, 0)
		_build_room(room, origin)
		_rooms[room["name"]] = {
			"origin": origin,
			"exit_pos": origin + Vector3(0, 0, room["size"].y / 2 - 1.0),
		}

func get_room(name: String) -> Dictionary:
	return _rooms.get(name, {})

func _build_room(room: Dictionary, origin: Vector3) -> void:
	var size: Vector2 = room["size"]
	var wall_color: Color = room["wall"]
	var floor_color: Color = room["floor"]
	var w := size.x
	var d := size.y
	var h := 4.0  # Wall height

	# Plain outer wall shells (north, east, west). No south wall (dollhouse
	# view) and no ceiling: the follow camera looks in from the south and above.
	# The textured floor and inner wall finish come from InteriorDecor.
	for data in [
		[Vector3(w, h, 0.3), Vector3(0, h / 2, -d / 2)],
		[Vector3(0.3, h, d), Vector3(w / 2, h / 2, 0)],
		[Vector3(0.3, h, d), Vector3(-w / 2, h / 2, 0)],
	]:
		var shell := _box(data[0], wall_color.darkened(0.3))
		shell.position = origin + data[1]
		add_child(shell)

	# Collision: static bodies for floor and walls.
	_add_collision(origin, w, d, h)

	# Wall finish, windows, sconces, rugs and furniture.
	_furnish(room, origin)

	# Warm interior light.
	var light := OmniLight3D.new()
	light.position = origin + Vector3(0, 3.0, 0)
	light.light_color = Color(1.0, 0.85, 0.65)
	light.light_energy = 1.0
	light.omni_range = 15.0
	add_child(light)
	# Shopkeeper in the market.
	if room["name"] == "market":
		_add_shopkeeper(origin)
	# Innkeeper in the tavern.
	elif room["name"] == "tavern":
		_add_innkeeper(origin)
	# Blacksmith in the forge.
	elif room["name"] == "blacksmith":
		_add_blacksmith(origin)
	# Villager in houses.
	elif room["name"] == "house_a":
		_add_house_villager(origin)
	# Grimholt tavern: northern innkeeper.
	elif room["name"] == "grimholt_tavern":
		_add_grimholt_innkeeper(origin)
	# Grimholt market: northern trader.
	elif room["name"] == "grimholt_market":
		_add_grimholt_merchant(origin)
	# Grimholt houses: northern villagers.
	elif room["name"] == "grimholt_house":
		_add_grimholt_villager(origin)

func _box(size: Vector3, color: Color, tex: Texture2D = null, uv_scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if tex != null:
		mat.albedo_texture = tex
		mat.uv1_scale = uv_scale
	mat.roughness = 0.9
	mi.set_surface_override_material(0, mat)
	return mi

func _add_collision(origin: Vector3, w: float, d: float, h: float) -> void:
	var body := StaticBody3D.new()
	body.position = origin
	# Floor.
	var floor_col := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(w, 0.2, d)
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0, -0.1, 0)
	body.add_child(floor_col)
	# Walls.
	for data in [
		[Vector3(w, h, 0.3), Vector3(0, h / 2, -d / 2)],  # North
		[Vector3(0.3, h, d), Vector3(w / 2, h / 2, 0)],   # East
		[Vector3(0.3, h, d), Vector3(-w / 2, h / 2, 0)],  # West
	]:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = data[0]
		col.shape = shape
		col.position = data[1]
		body.add_child(col)
	# South wall: full width, no gap (invisible — keeps player from walking
	# into the void; exit is via the EXIT button).
	var scol := CollisionShape3D.new()
	var sshape := BoxShape3D.new()
	sshape.size = Vector3(w, h, 0.3)
	scol.shape = sshape
	scol.position = Vector3(0, h / 2, d / 2)
	body.add_child(scol)
	add_child(body)

## Dresses a room: textured shell, windows and sconces, then the furniture
## for its kind. Keeps the counter spot (0, 0, -2.5) and the walk up from
## the south edge clear.
func _furnish(room: Dictionary, origin: Vector3) -> void:
	var name: String = room["name"]
	var cold := name.begins_with("grimholt")
	var stone := cold or name == "blacksmith"
	var dc := _Decor.new(self, origin, room["size"], stone, cold)
	var floor_tint: Color = room["floor"]
	var wall_tint: Color = room["wall"]
	dc.dress_shell(floor_tint.lightened(0.15), wall_tint.lightened(0.35 if not stone else 0.2))
	match name:
		"market", "grimholt_market":
			_furnish_market(dc, cold)
		"blacksmith":
			_furnish_smithy(dc)
		"tavern":
			_add_tavern_furniture(origin)
			_furnish_tavern_extras(dc)
		"grimholt_tavern":
			_furnish_grimholt_tavern(dc)
		_:
			_furnish_house(dc, cold)

func _furnish_market(dc, cold: bool) -> void:
	var hd: float = dc.d / 2
	var hw: float = dc.w / 2
	dc.counter(Vector3(0, 0, -1.5), 3.4)
	dc.bottle(Vector3(-1.3, 1.0, -1.5), Color(0.85, 0.15, 0.15))
	dc.bottle(Vector3(-1.1, 1.0, -1.4), Color(0.2, 0.45, 0.95))
	dc.coin_pile(Vector3(1.1, 1.0, -1.5))
	dc.book_row(Vector3(0.5, 1.0, -1.6), 3)
	dc.window_north(0.0, 2.6)
	dc.sconce_north(-1.5)
	dc.sconce_north(1.5)
	dc.shelf_north(-3.0, 1.3, "potions")
	dc.shelf_north(-3.0, 2.2, "jars")
	dc.shelf_north(3.0, 1.3, "jars")
	dc.shelf_north(3.0, 2.2, "potions")
	dc.crate_stack(Vector3(-hw + 0.8, 0, -hd + 0.8), 0.1)
	dc.prop("sack.gltf", Vector3(-hw + 1.9, 0, -hd + 0.7), 0.4)
	dc.prop("sack.gltf", Vector3(-hw + 2.0, 0, -hd + 1.3), -0.3)
	dc.barrels(Vector3(hw - 0.8, 0, -hd + 0.8))
	# East wall: weapons and a display table.
	dc.prop("weaponrack.gltf", Vector3(hw - 0.5, 0, -0.6), -PI / 2, 6.0)
	dc.kay("table_small_decorated_A.gltf.glb", Vector3(hw - 1.4, 0, 1.6), 0.3)
	dc.solid(Vector3(hw - 1.4, 0, 1.6), Vector3(1.0, 1.0, 1.0))
	dc.kay("stool.gltf.glb", Vector3(hw - 2.4, 0, 1.9), 0.4)
	dc.window_side(true, 3.0)
	dc.sconce_side(true, -2.4)
	# West wall: goods table with crates.
	dc.kay("table_medium.gltf.glb", Vector3(-hw + 1.4, 0, 1.0), 0.0, 0.8)
	dc.solid(Vector3(-hw + 1.4, 0, 1.0), Vector3(1.6, 0.85, 1.6))
	dc.prop("crate_A_small.gltf", Vector3(-hw + 1.2, 0.8, 0.8), 0.3, 3.0)
	dc.jar(Vector3(-hw + 1.7, 0.8, 1.4), Color(0.55, 0.42, 0.3))
	dc.bottle(Vector3(-hw + 1.5, 0.8, 1.5), Color(0.25, 0.8, 0.35))
	dc.prop("barrel.gltf", Vector3(-hw + 0.7, 0, 3.4))
	dc.solid(Vector3(-hw + 0.7, 0, 3.4), Vector3(0.9, 0.9, 0.9))
	dc.window_side(false, 3.0)
	dc.sconce_side(false, -2.4)
	dc.rug(Vector3(0, 0, 1.6), Vector2(3.2, 4.2), "fur" if cold else "rug_red")

func _furnish_smithy(dc) -> void:
	var hd: float = dc.d / 2
	var hw: float = dc.w / 2
	dc.forge(Vector3(-3.2, 0, -hd + 1.05))
	dc.prop("barrel.gltf", Vector3(-1.5, 0, -hd + 0.75))
	dc.cyl(Vector3(-1.5, 0.82, -hd + 0.75), 0.33, 0.02, dc.mat(Color(0.15, 0.3, 0.45), null, Vector3.ONE, 0.2))
	dc.solid(Vector3(-1.5, 0, -hd + 0.75), Vector3(0.9, 0.9, 0.9))
	dc.anvil(Vector3(1.7, 0, -1.8))
	dc.shelf_north(2.6, 1.6, "ingots")
	dc.shelf_north(4.2, 1.6, "ingots")
	dc.sconce_north(1.0)
	dc.window_north(3.4, 2.8, 1.2, 0.8)
	dc.prop("weaponrack.gltf", Vector3(hw - 0.5, 0, -2.6), -PI / 2, 6.0)
	dc.prop("weaponrack.gltf", Vector3(hw - 0.5, 0, -0.9), -PI / 2, 6.0)
	dc.prop("resource_lumber.gltf", Vector3(hw - 1.6, 0, 3.4), PI / 2 + 0.05, 3.2)
	dc.solid(Vector3(hw - 1.6, 0, 3.4), Vector3(1.1, 0.7, 2.2))
	dc.sconce_side(true, 1.2)
	dc.tool_bench(Vector3(-hw + 1.2, 0, 1.2))
	dc.prop("resource_stone.gltf", Vector3(-hw + 1.1, 0, 3.8), 0.4, 3.0)
	dc.sconce_side(false, -1.2)
	dc.window_side(false, 3.2, 2.6, 1.0, 0.8)
	dc.rug(Vector3(0.6, 0, 0.6), Vector2(2.6, 3.2), "rug_blue")

func _furnish_tavern_extras(dc) -> void:
	var hd: float = dc.d / 2
	var hw: float = dc.w / 2
	dc.fireplace(Vector3(hw - 0.6, 0, -2.0), false, -1.0)
	dc.window_north(3.4, 2.6)
	dc.sconce_north(1.4)
	dc.sconce_north(-1.4)
	dc.sconce_side(false, -1.8)
	dc.window_side(false, 3.2)
	dc.kay("table_small.gltf.glb", Vector3(-3.6, 0, 4.0), 0.3)
	dc.kay("stool.gltf.glb", Vector3(-4.6, 0, 4.2), 0.2)
	dc.kay("stool.gltf.glb", Vector3(-2.7, 0, 3.6), -0.5)
	dc.bottle(Vector3(-3.6, 1.0, 4.0), Color(0.5, 0.3, 0.12))
	dc.rug(Vector3(0, 0, 2.6), Vector2(3.4, 3.8), "rug_red")
	dc.crate_stack(Vector3(hw - 0.8, 0, hd - 2.6), 0.2)

func _furnish_grimholt_tavern(dc) -> void:
	var hd: float = dc.d / 2
	var hw: float = dc.w / 2
	dc.counter(Vector3(0, 0, -1.5), 3.8)
	for x in [-1.4, -0.2, 1.0]:
		dc.bottle(Vector3(x, 1.0, -1.55), Color(0.35, 0.2, 0.1))
	for sx in [-1.2, 0.0, 1.2]:
		dc.kay("stool.gltf.glb", Vector3(sx, 0, -0.5), randf() * 0.4)
	dc.kay("keg.gltf.glb", Vector3(-hw + 1.0, 0, -hd + 0.9), 0.4, 0.7)
	dc.kay("keg.gltf.glb", Vector3(-hw + 2.3, 0, -hd + 0.8), 2.2, 0.7)
	dc.solid(Vector3(-hw + 1.6, 0, -hd + 0.9), Vector3(2.6, 1.3, 1.4))
	dc.shelf_north(2.4, 1.5, "jars")
	dc.shelf_north(2.4, 2.3, "potions")
	dc.window_north(-2.2, 2.6)
	dc.sconce_north(0.0, 2.6)
	dc.sconce_north(4.4)
	dc.fireplace(Vector3(hw - 0.6, 0, -1.6), false, -1.0)
	dc.kay("table_medium.gltf.glb", Vector3(3.6, 0, 3.0), 0.0)
	dc.solid(Vector3(3.6, 0, 3.0), Vector3(1.9, 0.9, 1.9))
	dc.kay("chair.gltf.glb", Vector3(2.2, 0, 3.0), -PI / 2)
	dc.kay("chair.gltf.glb", Vector3(5.0, 0, 3.0), PI / 2)
	dc.kay("table_small_decorated_A.gltf.glb", Vector3(-4.6, 0, 1.2), 0.2)
	dc.solid(Vector3(-4.6, 0, 1.2), Vector3(1.0, 1.0, 1.0))
	dc.kay("stool.gltf.glb", Vector3(-3.6, 0, 1.3), 0.1)
	dc.kay("stool.gltf.glb", Vector3(-5.6, 0, 1.0), -0.2)
	dc.sconce_side(false, -1.4)
	dc.window_side(false, 3.6)
	dc.barrels(Vector3(-hw + 1.6, 0, hd - 2.4))
	dc.rug(Vector3(0, 0, 2.4), Vector2(3.6, 4.0), "fur")
	dc.rug(Vector3(hw - 2.2, 0, -1.6), Vector2(1.8, 2.6), "fur", 0.1)

func _furnish_house(dc, cold: bool) -> void:
	var hd: float = dc.d / 2
	var hw: float = dc.w / 2
	dc.bed(Vector3(-hw + 1.2, 0, -hd + 1.4), Color(0.30, 0.38, 0.55) if cold else Color(0.55, 0.20, 0.18))
	dc.chest(Vector3(-hw + 1.2, 0, -hd + 3.0))
	dc.window_north(-0.6, 2.4, 1.2, 0.9)
	dc.sconce_north(-2.4, 2.2)
	dc.shelf_north(1.6, 1.6, "books")
	dc.kay("shelf_small_candles.gltf.glb", Vector3(1.6, 2.4, -hd + 0.3))
	dc.fireplace(Vector3(hw - 0.6, 0, -hd + 2.0), false, -1.0)
	dc.kay("table_small.gltf.glb", Vector3(2.4, 0, 1.6), 0.1)
	dc.solid(Vector3(2.4, 0, 1.6), Vector3(1.0, 0.9, 1.0))
	dc.kay("chair.gltf.glb", Vector3(1.5, 0, 1.6), -PI / 2)
	dc.kay("chair.gltf.glb", Vector3(3.3, 0, 1.7), PI / 2)
	dc.bottle(Vector3(2.3, 1.0, 1.5), Color(0.5, 0.3, 0.12))
	dc.jar(Vector3(2.55, 1.0, 1.75), Color(0.6, 0.5, 0.35))
	dc.prop("barrel.gltf", Vector3(-hw + 0.7, 0, hd - 1.0))
	dc.prop("sack.gltf", Vector3(-hw + 1.6, 0, hd - 0.9), 0.5)
	dc.solid(Vector3(-hw + 0.7, 0, hd - 1.0), Vector3(0.9, 0.9, 0.9))
	dc.sconce_side(false, 0.8)
	dc.window_side(true, 1.6, 2.4, 1.1, 0.9)
	dc.rug(Vector3(0.3, 0, 0.6), Vector2(2.8, 2.2), "fur" if cold else "rug_green")

# KayKit Dungeon Pack (CC0) furniture for the Emberfell
# tavern. Bar counter = table_long turned sideways (the free pack has no
# dedicated bar piece; the paid EXTRA modular bar is not used).
func _add_tavern_furniture(origin: Vector3) -> void:
	# Bar counter along the north side; Dora stands behind it.
	_place_kaykit("table_long.gltf.glb", origin + Vector3(0, 0, -2.0), PI / 2)
	# Stools on the customer side of the bar.
	for sx in [-1.3, 0.0, 1.3]:
		_place_kaykit("stool.gltf.glb", origin + Vector3(sx, 0, -0.3), randf() * 0.4)
	# Guest table + chairs, east side.
	_place_kaykit("table_medium.gltf.glb", origin + Vector3(4.3, 0, 2.2), 0.0)
	_place_kaykit("chair.gltf.glb", origin + Vector3(2.9, 0, 2.2), -PI / 2)
	_place_kaykit("chair.gltf.glb", origin + Vector3(5.7, 0, 2.2), PI / 2)
	# Small decorated table (mugs) + stools, west side.
	_place_kaykit("table_small_decorated_A.gltf.glb", origin + Vector3(-4.8, 0, 0.6), 0.2)
	_place_kaykit("stool.gltf.glb", origin + Vector3(-3.9, 0, 0.6), 0.1)
	_place_kaykit("stool.gltf.glb", origin + Vector3(-5.7, 0, 0.6), -0.2)
	# Kegs and a barrel by the north wall.
	_place_kaykit("keg.gltf.glb", origin + Vector3(-5.9, 0, -4.6), 0.4, 0.7)
	_place_kaykit("keg.gltf.glb", origin + Vector3(-4.7, 0, -5.0), 2.2, 0.7)
	_place_kaykit("barrel_small.gltf.glb", origin + Vector3(5.9, 0, -4.6), 1.1)
	# Candle shelf on the north wall.
	_place_kaykit("shelf_small_candles.gltf.glb", origin + Vector3(-3.2, 1.7, -5.6), 0.0)

func _place_kaykit(file: String, pos: Vector3, rot_y: float, s := 1.0) -> void:
	var packed := load("res://assets/kaykit_dungeon/" + file) as PackedScene
	if packed == null:
		push_error("tavern furniture: failed to load " + file)
		return
	var inst := packed.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * s
	# Grimdark sit: darken albedo slightly so the pieces read as one room.
	_tint_furniture(inst)
	add_child(inst)

func _tint_furniture(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var mat: Material = mi.get_surface_override_material(i)
				if mat == null:
					mat = mi.get_active_material(i)
				if mat is StandardMaterial3D:
					var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					sm.albedo_color = sm.albedo_color.darkened(0.12)
					mi.set_surface_override_material(i, sm)
	for c in n.get_children():
		_tint_furniture(c)

func _add_shopkeeper(origin: Vector3) -> void:
	var keeper := preload("res://src/npc/shopkeeper.gd").new()
	# Behind the table (north side).
	keeper.position = origin + Vector3(0, 0, -2.5)
	add_child(keeper)

func _add_blacksmith(origin: Vector3) -> void:
	var smith := preload("res://src/npc/blacksmith.gd").new()
	# Behind the forge (north side).
	smith.position = origin + Vector3(0, 0, -2.5)
	add_child(smith)

func _add_innkeeper(origin: Vector3) -> void:
	var v: Node3D = preload("res://src/npc/villager.gd").new()
	# Behind the bar counter (draft furnishing moved the counter in front).
	v.position = origin + Vector3(0, 0, -3.7)
	v.set("npc_name", "Innkeeper Dora")
	v.set("tunic_color", Color(0.60, 0.35, 0.25))
	v.set("wanders", false)
	# Seller: opens shop with Rest and Ale.
	v.set("shop_title", "THE RUSTY DAGGER")
	v.set("shop_items", [
		{"name": "Rest", "price": 50, "desc": "Full HP restore, cozy bed"},
		{"name": "Ale", "price": 10, "desc": "Restores 25 HP, tasty"},
	])
	add_child(v)

func _add_house_villager(origin: Vector3) -> void:
	var v: Node3D = preload("res://src/npc/villager.gd").new()
	v.position = origin + Vector3(1.5, 0, -1.0)
	v.set("npc_name", "Villager")
	v.set("dialogue", [
		"Oh! A visitor. We don't get many adventurers in here.",
		"It's cozy, isn't it? The village is a safe place.",
	])
	v.set("tunic_color", Color(0.50, 0.45, 0.35))
	v.set("wanders", false)
	add_child(v)

func _add_grimholt_innkeeper(origin: Vector3) -> void:
	var v: Node3D = preload("res://src/npc/villager.gd").new()
	v.position = origin + Vector3(0, 0, -2.5)
	v.set("npc_name", "Innkeeper Yrsa")
	v.set("tunic_color", Color(0.45, 0.40, 0.50))
	v.set("wanders", false)
	v.set("kaykit_model", "Mage")
	# Seller: warm bed and hot stew against the northern cold.
	v.set("shop_title", "THE FROSTBOUND REST")
	v.set("shop_items", [
		{"name": "Rest", "price": 50, "desc": "Full HP restore, warm bed"},
		{"name": "Ale", "price": 10, "desc": "Restores 25 HP, mulled wine"},
	])
	add_child(v)

func _add_grimholt_merchant(origin: Vector3) -> void:
	var keeper := preload("res://src/npc/shopkeeper.gd").new()
	# Behind the table (north side).
	keeper.position = origin + Vector3(0, 0, -2.5)
	add_child(keeper)

func _add_grimholt_villager(origin: Vector3) -> void:
	var v: Node3D = preload("res://src/npc/villager.gd").new()
	v.position = origin + Vector3(1.5, 0, -1.0)
	v.set("npc_name", "Grimholt Villager")
	v.set("dialogue", [
		"The cold keeps the dead slow, they say. I don't find that comforting.",
		"Grimholt has stood a hundred winters. It'll stand a hundred more.",
		"You've seen the southern lands? What's it like, where the grass is green?",
	])
	v.set("tunic_color", Color(0.40, 0.42, 0.48))
	v.set("wanders", false)
	add_child(v)
