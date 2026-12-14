extends CanvasLayer
## Shop UI: buy items with gold. Supports different sellers with custom inventories.
## Shows a TALK prompt near the shopkeeper, opens the shop panel on talk.

const MERCHANT_TITLE := "MERCHANT'S WARES"
const BLACKSMITH_TITLE := "BLACKSMITH'S FORGE"
const MERCHANT_ITEMS := [
	{"name": "Potion", "price": 50, "desc": "Restores 50 HP"},
	{"name": "Potion Bundle", "price": 140, "desc": "Three potions (150 HP in all)"},
]

var _items: Array = MERCHANT_ITEMS.duplicate()
var _shop_title := MERCHANT_TITLE
var _greeting := "Merchant: \"Welcome, traveler!\""

var _talk_prompt: Control
var _greeting_label: Label
var _shop_panel: Control
var _title_label: Label
var _gold_label: Label
var _items_box: VBoxContainer
var _card: PanelContainer
var _line_label: Label
var _close_btn: Button
var _player: Node3D

func _ready() -> void:
	add_to_group("shop_ui")
	# Above the touch controls, the door prompt and the HUD.
	layer = 20
	# Must process while paused, or the BUY buttons freeze.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_tree().get_first_node_in_group("player")
	_build_talk_prompt()
	_build_shop_panel()
	visible = true

func _build_talk_prompt() -> void:
	# A floating card at the bottom: what the seller says, and TALK.
	_talk_prompt = Control.new()
	_talk_prompt.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_talk_prompt.offset_top = -220
	_talk_prompt.offset_bottom = -100
	_talk_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk_prompt.visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk_prompt.add_child(center)
	var card := UIStyle.prompt_card()
	center.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	card.add_child(row)
	_greeting_label = UIStyle.label(_greeting, 19, UIStyle.TEXT)
	_greeting_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_greeting_label.custom_minimum_size = Vector2(240, 0)
	_greeting_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_greeting_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_greeting_label)
	var talk_btn := Button.new()
	talk_btn.text = "SHOP" if DisplayServer.is_touchscreen_available() else "SHOP  (E)"
	UIStyle.pill(talk_btn, UIStyle.GREEN, 19, 120, 48)
	talk_btn.focus_mode = Control.FOCUS_NONE
	talk_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	talk_btn.pressed.connect(_on_talk_pressed)
	row.add_child(talk_btn)
	add_child(_talk_prompt)

func _build_shop_panel() -> void:
	_shop_panel = Control.new()
	_shop_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shop_panel.visible = false
	# Dim the world; a tap outside the card closes the shop.
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
	_shop_panel.add_child(dim)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UIStyle.panel())
	_shop_panel.add_child(_card)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_card.add_child(vbox)
	# Header: title and the seller's line on the left; gold and the close
	# button on the right, always on screen however long the list is.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	_title_label = UIStyle.label(_shop_title, 28, UIStyle.TEXT)
	titles.add_child(_title_label)
	_line_label = UIStyle.label(_greeting, 16, UIStyle.MUTED)
	_line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(_line_label)
	var gold_chip := PanelContainer.new()
	gold_chip.add_theme_stylebox_override("panel", UIStyle.chip(UIStyle.GOLD))
	gold_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(gold_chip)
	_gold_label = UIStyle.label("", 20, UIStyle.GOLD)
	gold_chip.add_child(_gold_label)
	var close_btn := UIStyle.close_button()
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(_on_close_pressed)
	header.add_child(close_btn)
	_close_btn = close_btn
	var rule := ColorRect.new()
	rule.color = Color(1, 1, 1, 0.07)
	rule.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(rule)
	# The wares scroll; drag on a phone, wheel or d-pad elsewhere.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	vbox.add_child(scroll)
	TouchScroll.attach(scroll)
	_items_box = VBoxContainer.new()
	_items_box.add_theme_constant_override("separation", 10)
	_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_items_box)
	var hint := UIStyle.label("Tap outside or the X to leave" if DisplayServer.is_touchscreen_available() \
		else "Esc / B to leave", 14, Color(UIStyle.MUTED.r, UIStyle.MUTED.g, UIStyle.MUTED.b, 0.7))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(hint)
	_refresh_items()
	add_child(_shop_panel)
	get_viewport().size_changed.connect(_layout_card)
	_layout_card()

## Size the card to the screen: as wide as reads well, never taller than
## the screen with a margin, centred.
func _layout_card() -> void:
	if _card == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var w := minf(vp.x - 32.0, 760.0)
	var h := minf(vp.y - 32.0, 680.0)
	_card.position = (vp - Vector2(w, h)) * 0.5
	_card.size = Vector2(w, h)
	_card.custom_minimum_size = Vector2(w, h)

func _on_dim_input(event: InputEvent) -> void:
	var tapped: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if tapped and _shop_panel.visible:
		_on_close_pressed()

## What a row's action is, and its colour.
func _action_for(item: Dictionary) -> Array:
	if item.has("sell"):
		return ["SELL", UIStyle.AMBER]
	if item.has("craft") or item.has("gear") or item.has("reforge"):
		return ["FORGE", UIStyle.BLUE]
	return ["BUY", UIStyle.GREEN]

## A letter badge and colour for a row.
func _badge_for(item: Dictionary, display_name: String) -> Array:
	if item.has("sell"):
		return [display_name.substr(6, 1), UIStyle.AMBER]
	if item.has("weapon_type") or item.has("reforge"):
		return ["W", UIStyle.RED]
	if item.has("craft") or item.has("gear"):
		return ["F", UIStyle.BLUE]
	if item.has("cape_level") or item.has("hood_level"):
		return ["A", Color(0.7, 0.55, 0.95)]
	if String(item["name"]).begins_with("Potion"):
		return ["P", Color(0.95, 0.35, 0.45)]
	return [String(item["name"]).substr(0, 1), UIStyle.GREEN]

func _refresh_items() -> void:
	# Keep keyboard / gamepad focus on the same row across a rebuild.
	var focus_row := -1
	var rows := _items_box.get_children()
	for i in rows.size():
		if UIFocus.has_focus_inside(rows[i]):
			focus_row = i
	for child in rows:
		_items_box.remove_child(child)
		child.queue_free()
	_update_gold_label()
	var buttons: Array[Button] = []
	for item in _items:
		var display_name: String = item["name"]
		# Upgrade items show the equipment name.
		if item["name"] == "CapeUp" and item.has("cape_level"):
			display_name = Equipment.cape_name(item["cape_level"])
		elif item["name"] == "HoodUp" and item.has("hood_level"):
			display_name = Equipment.hood_name(item["hood_level"])
		elif item.has("weapon_type"):
			display_name = "Buy: " + String(WeaponDB.type_info(String(item["weapon_type"]))["name"])
		elif item.has("reforge"):
			display_name = "Reforge: " + String(_player.find_weapon(int(item["reforge"])).get("name", "weapon"))
		elif item.has("craft"):
			display_name = "Forge: " + ItemDB.item_name(String(item["craft"]))
		elif item.has("gear"):
			display_name = "Forge: " + PartyMan.gear_name(String(item["gear"]))
		elif item.has("sell"):
			display_name = "Sell: %s" % ItemDB.item_name(String(item["sell"]))
		# Disable if can't afford or don't meet the level requirement.
		var can_buy := true
		var why := ""
		if _player != null:
			if not item.has("sell") and _player.get("gold") < item["price"]:
				can_buy = false
				why = "Not enough gold"
			if item.has("req_level") and _player.get("level") < item["req_level"]:
				can_buy = false
				why = "Needs Lv %d" % int(item["req_level"])
			if item.has("craft"):
				var needs: Dictionary = ItemDB.RECIPES[String(item["craft"])]["needs"]
				for mat in needs:
					if not _player.has_item(String(mat), int(needs[mat])):
						can_buy = false
						why = "Missing materials"
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UIStyle.card())
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		row.add_child(h)
		var bdg := _badge_for(item, display_name)
		h.add_child(UIStyle.badge(String(bdg[0]).to_upper(), bdg[1]))
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", 2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(text)
		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", 10)
		text.add_child(name_row)
		var name_label := UIStyle.label(display_name, 19, UIStyle.TEXT)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_row.add_child(name_label)
		var owned := _owned_text(item)
		if owned != "":
			var chip := PanelContainer.new()
			chip.add_theme_stylebox_override("panel", UIStyle.chip(UIStyle.BLUE))
			chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			chip.add_child(UIStyle.label(owned, 14, UIStyle.BLUE.lightened(0.45)))
			name_row.add_child(chip)
		var desc := UIStyle.label(String(item["desc"]) if why == "" else "%s  ·  %s" % [item["desc"], why],
			14, UIStyle.MUTED if why == "" else Color(0.95, 0.55, 0.5))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(desc)
		var side := VBoxContainer.new()
		side.add_theme_constant_override("separation", 6)
		side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(side)
		var price := UIStyle.label("%s%d G" % ["+" if item.has("sell") else "", int(item["price"])], 17, UIStyle.GOLD)
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		side.add_child(price)
		var act := _action_for(item)
		var buy_btn := Button.new()
		buy_btn.text = String(act[0])
		UIStyle.pill(buy_btn, act[1], 17, 104, 42)
		buy_btn.disabled = not can_buy
		buy_btn.pressed.connect(_on_buy_pressed.bind(item))
		side.add_child(buy_btn)
		buttons.append(buy_btn)
		_items_box.add_child(row)
	if _shop_panel != null and _shop_panel.visible:
		var keep: Control = null
		if focus_row >= 0 and focus_row < buttons.size():
			keep = buttons[focus_row]
		if keep == null or (keep as BaseButton).disabled:
			keep = _close_btn
		if focus_row >= 0 or not UIFocus.has_focus_inside(_shop_panel):
			UIFocus.focus_first(_shop_panel, keep)

## What the hero already has of a row's wares, or "" when it says nothing.
func _owned_text(item: Dictionary) -> String:
	if _player == null:
		return ""
	if item.has("sell"):
		return "Have %d" % _player.item_count(String(item["sell"]))
	if item.has("craft"):
		return "Have %d" % _player.item_count(String(item["craft"]))
	if item.has("weapon_type"):
		var n := 0
		for w in _player.get("weapons"):
			if String(w.get("type", "")) == String(item["weapon_type"]):
				n += 1
		return "Have %d" % n
	if item.has("gear"):
		return "Now Lv %d" % PartyMan.gear_level(String(item["gear"]))
	if item.has("cape_level"):
		var lvc := int(_player.get("cape_level"))
		return "Now Lv %d" % lvc if lvc > 0 else "None yet"
	if item.has("hood_level"):
		var lvh := int(_player.get("hood_level"))
		return "Now Lv %d" % lvh if lvh > 0 else "None yet"
	if String(item["name"]).begins_with("Potion"):
		return "Have %d" % int(_player.get("potions"))
	return ""

func _update_gold_label() -> void:
	if _player != null:
		_gold_label.text = "%d G" % _player.get("gold")

## True while the hero stands at a counter. Opening the shop hides the
## prompt but does not mean they walked off, so this is what says whether
## it should come back when they close it.
var _at_counter := false

func show_talk_prompt() -> void:
	# Sellers can be indoors (merchant, smith, innkeepers) or out in the
	# open (Wren in Grimholt); the prompt only ever comes from a seller.
	_at_counter = true
	if _shop_panel.visible:
		return
	UIStyle.place_prompt(_talk_prompt, 100.0, 120.0)
	_talk_prompt.visible = true

func hide_talk_prompt() -> void:
	_at_counter = false
	_talk_prompt.visible = false

func _on_talk_pressed() -> void:
	_talk_prompt.visible = false
	_shop_panel.visible = true
	_title_label.text = _shop_title
	_refresh_merchant_inventory()
	_refresh_blacksmith_inventory()
	_refresh_wren_inventory()
	_refresh_items()
	UIFocus.focus_first(_shop_panel)
	# Pause the game while shopping (like the menu does), whoever the seller is.
	_update_pause()

## True when the interact action should go to this UI.
func wants_interact() -> bool:
	return _talk_prompt.visible or _shop_panel.visible

## Keyboard / gamepad: the interact action opens the shop from the prompt.
func _unhandled_input(event: InputEvent) -> void:
	# Back out of the shop with Esc, Tab, Start or B, like any other menu.
	if _shop_panel.visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("menu")):
		_on_close_pressed()
		get_viewport().set_input_as_handled()
		return
	if _menu_open():
		return
	if event.is_action_pressed("interact") and _talk_prompt.visible and not _shop_panel.visible:
		_on_talk_pressed()
		get_viewport().set_input_as_handled()

## Build the merchant inventory: potions + next cape/hood upgrades.
func _refresh_merchant_inventory() -> void:
	# Only for the merchant (not the innkeeper or blacksmith).
	if _shop_title != MERCHANT_TITLE:
		return
	var items: Array = MERCHANT_ITEMS.duplicate(true)
	if _player != null:
		var cape_lvl: int = _player.get("cape_level")
		var hood_lvl: int = _player.get("hood_level")
		if cape_lvl < Equipment.MAX_LEVEL:
			var next_cape := cape_lvl + 1
			var req := Equipment.required_player_level(next_cape)
			var req_text := " (Requires Lv.%d)" % req if req > 0 else ""
			items.append({
				"name": "CapeUp",
				"price": Equipment.upgrade_price(cape_lvl),
				"desc": "+%d Max HP%s" % [int(Equipment.cape_hp_bonus(next_cape)), req_text],
				"cape_level": next_cape,
				"req_level": req,
			})
		if hood_lvl < Equipment.MAX_LEVEL:
			var next_hood := hood_lvl + 1
			var req := Equipment.required_player_level(next_hood)
			var req_text := " (Requires Lv.%d)" % req if req > 0 else ""
			items.append({
				"name": "HoodUp",
				"price": Equipment.upgrade_price(hood_lvl),
				"desc": "+%.1f ATK%s" % [Equipment.hood_attack_bonus(next_hood), req_text],
				"hood_level": next_hood,
				"req_level": req,
			})
	items.append_array(_sell_rows())
	_items = items

## Wren in Grimholt trades potions and buys reagents.
func _refresh_wren_inventory() -> void:
	if _shop_title != "WREN'S WARES":
		return
	var items: Array = []
	for it in _items:
		if not it.has("sell"):
			items.append(it)
	items.append_array(_sell_rows())
	_items = items

## Sellable reagents and spare consumables the player carries.
func _sell_rows() -> Array:
	var rows := []
	if _player == null:
		return rows
	var ids: Array = (_player.get("items") as Dictionary).keys()
	ids.sort()
	for id in ids:
		var info := ItemDB.get_item(String(id))
		if info.is_empty() or _player.item_count(String(id)) <= 0:
			continue
		if String(id) == String(_player.get("accessory")):
			continue
		rows.append({"name": "Sell", "sell": String(id), "price": int(info.get("sell", 0)),
			"desc": String(info.get("desc", ""))})
	return rows

## Build the blacksmith inventory: next weapon upgrade, then the forge recipes.
func _refresh_blacksmith_inventory() -> void:
	if _shop_title != BLACKSMITH_TITLE:
		return
	var items := []
	if _player != null:
		# Plain weapons of every type at the hero's level. Better ones —
		# with modifiers — only come from the field.
		var lvl := int(_player.get("level"))
		for t in WeaponDB.TYPE_ORDER:
			var sample := WeaponDB.make(String(t), lvl, WeaponDB.COMMON)
			items.append({
				"name": "BuyWeapon",
				"weapon_type": String(t),
				"ilvl": lvl,
				"price": WeaponDB.shop_price(lvl),
				"desc": "Common, item level %d (+%d ATK). %s" % [lvl, int(round(WeaponDB.weapon_atk(sample))),
					String(WeaponDB.type_info(String(t))["desc"])],
			})
		var held: Dictionary = _player.equipped_weapon()
		if int(held.get("rarity", 0)) > WeaponDB.COMMON:
			items.append({
				"name": "Reforge",
				"reforge": int(held["uid"]),
				"price": WeaponDB.reforge_price(held),
				"desc": "Reroll the modifiers on the weapon in your hand. Its rarity and level stay.",
			})
	for cid in PartyMan.recruited:
		if PartyMan.gear_level(String(cid)) >= PartyMan.GEAR_MAX:
			continue
		items.append({
			"name": "Gear",
			"gear": String(cid),
			"price": PartyMan.gear_price(String(cid)),
			"desc": "+2 damage, +10%% HP for %s." % String(PartyMan.get_info(String(cid)).get("name", cid)),
		})
	for rid in ItemDB.recipe_ids():
		var recipe: Dictionary = ItemDB.RECIPES[rid]
		items.append({
			"name": "Craft",
			"craft": String(rid),
			"price": int(recipe.get("fee", 0)),
			"desc": "%s Needs %s." % [String(ItemDB.get_item(String(rid)).get("desc", "")), ItemDB.recipe_text(String(rid))],
		})
	_items = items

func _menu_open() -> bool:
	var menu := get_tree().get_first_node_in_group("char_menu")
	return menu != null and menu.has_method("is_menu_open") and menu.is_menu_open()

func _on_close_pressed() -> void:
	UIFocus.release(_shop_panel)
	_shop_panel.visible = false
	# The game is paused while shopping, so the hero is still at the
	# counter. Without putting the prompt back there was no way to open
	# the shop again without stepping out of the seller's radius — and
	# indoors the interact key exited the building instead.
	if _at_counter:
		_talk_prompt.visible = true
		_say(_greeting)
	_update_pause()

## Returns true if the shop panel is currently open.
func is_shop_open() -> bool:
	return _shop_panel.visible

## Update the pause state: paused if shop, dialogue, or menu is open.
func _update_pause() -> void:
	var paused := _shop_panel.visible
	var dialogue := get_tree().get_first_node_in_group("dialogue_ui")
	if dialogue != null and dialogue.has_method("is_dialogue_open") and dialogue.is_dialogue_open():
		paused = true
	var menu := get_tree().get_first_node_in_group("char_menu")
	if menu != null and menu.has_method("is_menu_open") and menu.is_menu_open():
		paused = true
	get_tree().paused = paused

func _on_buy_pressed(item: Dictionary) -> void:
	if _player == null:
		return
	# Enforce level requirement (in case the button was enabled).
	if item.has("req_level") and _player.get("level") < item["req_level"]:
		return
	if item.has("sell"):
		if _player.remove_item(String(item["sell"]), 1):
			_player.add_gold(int(item["price"]))
			AudioMan.play("potion", 0.9, 0.0)
		_refresh_merchant_inventory()
		_refresh_blacksmith_inventory()
		_refresh_wren_inventory()
		_refresh_items()
		return
	if item.has("gear"):
		if PartyMan.upgrade_gear(String(item["gear"])):
			AudioMan.play("levelup", 1.4, -8.0)
		else:
			AudioMan.play("click", 0.8, -4.0)
		_refresh_blacksmith_inventory()
		_refresh_items()
		return
	if item.has("reforge"):
		if _player.reforge_weapon(int(item["reforge"])):
			AudioMan.play("levelup", 1.4, -8.0)
			_say("There. Try the balance of it now.")
		else:
			AudioMan.play("click", 0.8, -4.0)
		_refresh_blacksmith_inventory()
		_refresh_items()
		return
	if item.has("weapon_type"):
		if _player.get("weapons").size() >= _player.WEAPON_BAG:
			_say("Your pack is full of blades already. Scrap one first.")
			AudioMan.play("click", 0.8, -4.0)
			return
		if not _player.spend_gold(int(item["price"])):
			return
		var w := WeaponDB.make(String(item["weapon_type"]), int(item["ilvl"]), WeaponDB.COMMON)
		_player.add_weapon(w)
		_player.equip_weapon_uid(int(w["uid"]))
		AudioMan.play("potion", 1.0, 0.0)
		_say("Fresh from the anvil. It's in your hand.")
		_refresh_blacksmith_inventory()
		_refresh_items()
		return
	if item.has("craft"):
		if _player.craft(String(item["craft"])):
			AudioMan.play("levelup", 1.4, -8.0)
		else:
			AudioMan.play("click", 0.8, -4.0)
		_refresh_blacksmith_inventory()
		_refresh_items()
		return
	# Refuse a drink or a bed that would do nothing before the gold is
	# taken. Buying Ale at full health used to cost ten gold and heal
	# nothing at all.
	var full_hp: bool = float(_player.get("hp")) >= float(_player.get("max_hp")) - 0.01
	var full_mp: bool = float(_player.get("mp")) >= float(_player.get("max_mp")) - 0.01
	if item["name"] == "Ale" and full_hp:
		_say("You are in no need of a drink just now.")
		AudioMan.play("click", 0.8, -4.0)
		return
	if item["name"] == "Rest" and full_hp and full_mp:
		_say("You are rested already. Keep your coin.")
		AudioMan.play("click", 0.8, -4.0)
		return
	if not _player.spend_gold(item["price"]):
		return  # Can't afford (button should be disabled anyway).
	# Give the item.
	if item["name"] == "Potion":
		_player.add_potion(1)
	elif item["name"] == "Potion Bundle":
		_player.add_potion(3)
	elif item["name"] == "Ale":
		# Restore 25 HP directly.
		var new_hp = minf(_player.get("max_hp"), _player.get("hp") + 25.0)
		_player.set("hp", new_hp)
		if _player.has_signal("hp_changed"):
			_player.hp_changed.emit(new_hp, _player.get("max_hp"))
	elif item["name"] == "Rest":
		# Full heal, body and mind.
		_player.set("hp", _player.get("max_hp"))
		_player.set("mp", _player.get("max_mp"))
		if _player.has_signal("hp_changed"):
			_player.hp_changed.emit(_player.get("hp"), _player.get("max_hp"))
		if _player.has_signal("mp_changed"):
			_player.mp_changed.emit(_player.get("mp"), _player.get("max_mp"))
	elif item["name"] == "CapeUp" and item.has("cape_level"):
		if _player.has_method("equip_cape"):
			_player.equip_cape(item["cape_level"])
	elif item["name"] == "HoodUp" and item.has("hood_level"):
		if _player.has_method("equip_hood"):
			_player.equip_hood(item["hood_level"])
	AudioMan.play("potion", 1.0, 0.0)
	# Rebuild inventories (upgrades show next level after purchase).
	_refresh_merchant_inventory()
	_refresh_blacksmith_inventory()
	_refresh_items()

## A line back from the seller, shown where the greeting sits.
func _say(line: String) -> void:
	if _greeting_label != null:
		_greeting_label.text = line
	if _line_label != null:
		_line_label.text = line

## Set a custom shop inventory (for different sellers). The greeting is
## the line shown on the TALK prompt.
func set_shop(title: String, items: Array, greeting := "") -> void:
	_shop_title = title
	_items = items
	_greeting = greeting if greeting != "" else "Welcome, traveler!"
	if _greeting_label != null:
		_greeting_label.text = _greeting
	if _title_label != null:
		_title_label.text = _shop_title
	if _line_label != null:
		_line_label.text = _greeting
