extends CharacterBody3D
## Classic JRPG-style movement for 2.5D RPG, with ATB combat.
## Camera is angled like old-school Final Fantasy; movement is on the XZ plane.
## Supports keyboard (WASD/arrows) and the on-screen virtual joystick.
## The player is a real 3D animated character (custom ninja built on the
## KayKit "Adventurers" rig, CC0).
##
## Combat runs on stamina pips (three to start). A light attack or a dodge
## spends one pip, a heavy attack two; pips refill a moment after you stop
## spending. Light attacks chain into a three-hit combo whose shape depends
## on the weapon type (daggers, sword, greatsword, greataxe). Dodging just
## as a blow lands is a PERFECT dodge: time slows, a pip comes back and the
## next swing is a guaranteed critical. Lock on (T / R3) to keep a foe
## framed and every swing and spell aimed at it.

@export var speed: float = 7.5
@export var accel: float = 50.0  # reaches full speed in about 0.15s
@export var turn_speed: float = 16.0

const ANIM_IDLE := "Idle"
const ANIM_WALK := "Walking_A"
const ANIM_ATTACK := "1H_Melee_Attack_Slice_Horizontal"
const ANIM_DODGE := "Dodge_Forward"
const ANIM_HIT := "Hit_A"
const ANIM_DEATH := "Death_A"

const MAX_HP := 100.0
const ATTACK_RANGE := 2.6
const MAX_PIPS := 3
const PIP_TIME := 0.55        # seconds to refill one stamina pip
const PIP_DELAY := 0.35       # pause after spending before refilling
const PERFECT_WINDOW := 0.2   # dodge this close to a blow for PERFECT
const COUNTER_TIME := 1.6     # how long a perfect dodge's counter lasts
const LOCK_RANGE := 16.0
const LOCK_BREAK := 22.0
const WEAPON_BAG := 24
const BASE_CRIT := 0.05
const CRIT_MULT := 1.75
const DODGE_IFRAMES := 0.4
const DODGE_DISTANCE := 3.5
const DODGE_TIME := 0.28
const SPRINT_MULT := 1.5
const XP_BASE := 100

signal hp_changed(hp: float, max_hp: float)
signal mp_changed(mp: float, max_mp: float)
signal atb_changed(atb: float) # stamina as a 0..1 fraction (older listeners)
signal stamina_changed(stamina: float, max_stamina: int)
signal weapons_changed()
signal lock_changed(target: Node3D)
signal perfect_dodge()
signal sprint_changed(sprinting: bool)
signal xp_changed(xp: int, xp_next: int, level: int)
signal leveled_up(new_level: int)
signal died

const MAX_MP := 30.0
const MP_REGEN := 2.5

var max_mp := MAX_MP
var mp := MAX_MP
var selected_spell := Spells.FIREBALL
var bonus_spells: Array = [] # Quest-unlocked spells (e.g. Glacial Spike).

var max_hp := MAX_HP
var attack_damage := 14.0
var level := 1
var xp := 0
var deaths := 0
var play_time := 0.0
var hp := MAX_HP
var stamina := float(MAX_PIPS)
var max_stamina := MAX_PIPS
## Stamina as a 0..1 fraction; kept for older code and tests.
var atb: float:
	get:
		return stamina / float(max_stamina)
	set(v):
		stamina = clampf(v, 0.0, 1.0) * float(max_stamina)
var potions := 0
var gold := 0
var cape_level := 0
var hood_level := 0
var weapon_level := 0 # legacy 60-tier ladder; only read when loading old saves
# Weapon bag: WeaponDB dictionaries. The equipped one is found by uid.
var weapons: Array = []
var equipped_uid := 0
# Lock-on target (a foe), or null.
var lock_target: Node3D = null

signal potions_changed(count: int)
signal gold_changed(amount: int)
signal equipment_changed()
signal items_changed()
signal skills_changed()

# Inventory beyond potions: item id -> count (see ItemDB).
var items := {}
# Skill tree: skill id -> rank (see Skills). One point per level-up.
var skills := {}
var skill_points := 0
# One equipped accessory (ItemDB id), or "".
var accessory := ""
var sprinting := false
var dead := false
var _hood_mat: ShaderMaterial
var _cape_mat: ShaderMaterial
var _mask_mat: StandardMaterial3D

const HOOD_SHADER := preload("res://src/player/hood_two_tone.gdshader")
const CAPE_SHADER := preload("res://src/player/cape_two_tone.gdshader")
const ROGUE_TEXTURE := preload("res://src/player/rogue_hooded_rogue_texture.png")
const RESPAWN_POS := Vector3(0, 0.1, 0)
const DEATH_GOLD_LOSS := 0.10  # fraction of gold dropped on death

# Weapon/prop meshes that ship with the KayKit rig; we keep only the dagger.
const HIDDEN_PROPS := ["Knife_Offhand", "1H_Crossbow", "2H_Crossbow", "Throwable"]

var _attack_timer := 0.0
var _attack_dir := Vector3.ZERO
var _hit_timer := 0.0
var _dodge_timer := 0.0
var _dodge_cd := 0.0
var _dodge_dir := Vector3.ZERO
var _iframes := 0.0
var _chill_timer := 0.0 # Player chill: enemy ice slows movement.
var _burn_timer := 0.0
var _burn_dps := 0.0
var _burn_tick := 0.0
var _stamina_delay := 0.0
var _combo_step := 0
var _combo_window := 0.0
var _swing := {}            # the swing in progress
var _buffer := ""           # "light" / "heavy" / "dodge" pressed early
var _buffer_t := 0.0
var _counter_timer := 0.0   # after a perfect dodge: next swing crits
var _dodge_started := 0.0   # seconds since the last dodge began
var _perfect_used := false
var _swing_tween: Tween      # the pending blows of the current swing
var _time_fx: Array = []    # [end_msec, time_scale]
var _lock_ring: MeshInstance3D
var _heavy_held := false
var _step_dist := 0.0   # Distance walked since the last footstep sound.
var _slash: MeshInstance3D

## Chill the player (ice attacks): movement slowed to 60% while active.
func apply_chill(duration: float) -> void:
	if dead or _iframes > 0.0 or bool(ItemDB.get_item(accessory).get("chill_immune", false)):
		return
	_chill_timer = maxf(_chill_timer, duration)

# ---------------------------------------------------------------- inventory

func add_item(id: String, count := 1) -> void:
	if id == "potion":
		add_potion(count)
		return
	items[id] = int(items.get(id, 0)) + count
	items_changed.emit()

func has_item(id: String, count := 1) -> bool:
	if id == "potion":
		return potions >= count
	return int(items.get(id, 0)) >= count

func item_count(id: String) -> int:
	if id == "potion":
		return potions
	return int(items.get(id, 0))

func remove_item(id: String, count := 1) -> bool:
	if not has_item(id, count):
		return false
	if id == "potion":
		potions -= count
		potions_changed.emit(potions)
		return true
	items[id] = int(items[id]) - count
	if int(items[id]) <= 0:
		items.erase(id)
	items_changed.emit()
	return true

## Drink or apply a consumable from the inventory. Returns false if it
## could not be used (none owned, nothing to restore, dead).
func use_item(id: String) -> bool:
	if id == "potion":
		return use_potion()
	if dead or not has_item(id):
		return false
	var info := ItemDB.get_item(id)
	if not ItemDB.is_kind(id, ItemDB.KIND_CONSUMABLE):
		return false
	if bool(info.get("full", false)):
		if hp >= max_hp and mp >= max_mp:
			return false
		hp = max_hp
		mp = max_mp
	elif info.has("mp"):
		if mp >= max_mp:
			return false
		mp = minf(max_mp, mp + float(info["mp"]))
	else:
		return false
	remove_item(id)
	hp_changed.emit(hp, max_hp)
	mp_changed.emit(mp, max_mp)
	AudioMan.play("potion_drink", 1.1, 0.0)
	return true

## What the hero actually hits for: the bare stat with the worn
## accessory's bonuses laid on top.
##
## The accessory is never folded into attack_damage. It used to be —
## multiplied in on equip and divided back out on unequip — and every
## level earned while wearing it was taxed on the way off, because the
## flat +2 a level adds was added after the multiply and divided by it
## after. Applying the bonus here instead means taking a charm off
## always leaves exactly what was there without it.
func total_attack() -> float:
	return attack_with(equipped_weapon(), accessory)

## total_attack() as it would be holding `w` and wearing `acc`, so the
## menus can show what a swap would do before it is made.
func attack_with(w: Dictionary, acc: String) -> float:
	var base := attack_damage + WeaponDB.weapon_atk(w)
	var pct := 1.0 + WeaponDB.mod_value(w, "atk") / 100.0
	if acc == "":
		return base * pct
	var info := ItemDB.get_item(acc)
	return (base + float(info.get("atk", 0.0))) * float(info.get("atk_mult", 1.0)) * pct

## The numbers a swap would change, as they would read with `w` in hand
## and `acc` worn: attack per swing (skills included), max HP, crit
## chance and crit damage in percent, and the XP multiplier.
func stats_with(w: Dictionary, acc: String) -> Dictionary:
	var t := WeaponDB.type_info(String(w.get("type", "daggers")))
	var hp_now := float(ItemDB.get_item(accessory).get("hp", 0.0)) if accessory != "" else 0.0
	var hp_then := float(ItemDB.get_item(acc).get("hp", 0.0)) if acc != "" else 0.0
	return {
		"atk": attack_with(w, acc) * attack_multiplier(),
		"hp": max_hp - hp_now + hp_then,
		"crit": (BASE_CRIT + float(t["crit"]) + WeaponDB.mod_value(w, "crit") / 100.0) * 100.0,
		"crit_dmg": (CRIT_MULT + WeaponDB.mod_value(w, "crit_dmg") / 100.0) * 100.0,
		"xp": (float(ItemDB.get_item(acc).get("xp_mult", 1.0)) if acc != "" else 1.0) * 100.0 - 100.0,
	}

## Wear an accessory from the inventory (swapping out the current one).
## Max HP is a stored stat, so it is adjusted here; attack is derived by
## total_attack() and needs no bookkeeping.
func equip_accessory(id: String) -> bool:
	if id != "" and (not has_item(id) or not ItemDB.is_kind(id, ItemDB.KIND_ACCESSORY)):
		return false
	# Health moves with the ceiling in both directions. Taking a +HP charm
	# off used to only clamp, which did nothing while health was already
	# below the lower ceiling — so wearing it again handed back the full
	# bonus, and WEAR/REMOVE on the same panel was free healing forever.
	if accessory != "":
		var old := ItemDB.get_item(accessory)
		var lost := float(old.get("hp", 0.0))
		max_hp -= lost
		hp = minf(hp - lost, max_hp)
	accessory = id
	if id != "":
		var info := ItemDB.get_item(id)
		var gained := float(info.get("hp", 0.0))
		max_hp += gained
		hp = minf(max_hp, hp + gained)
	hp = maxf(hp, 1.0)
	hp_changed.emit(hp, max_hp)
	equipment_changed.emit()
	items_changed.emit()
	return true

## Craft a recipe from ItemDB at the forge: consumes the materials and the
## smith's fee. Returns false if anything is missing.
func craft(result_id: String) -> bool:
	if not ItemDB.RECIPES.has(result_id):
		return false
	var recipe: Dictionary = ItemDB.RECIPES[result_id]
	var needs: Dictionary = recipe["needs"]
	for mat in needs:
		if not has_item(String(mat), int(needs[mat])):
			return false
	if gold < int(recipe.get("fee", 0)):
		return false
	for mat in needs:
		remove_item(String(mat), int(needs[mat]))
	spend_gold(int(recipe.get("fee", 0)))
	add_item(result_id, 1)
	return true

# ---------------------------------------------------------------- skills

func skill_rank(id: String) -> int:
	return int(skills.get(id, 0))

## Spend a skill point on a skill. Returns false if maxed or no points.
func learn_skill(id: String) -> bool:
	if skill_points <= 0 or not Skills.SKILLS.has(id):
		return false
	if skill_rank(id) >= Skills.max_rank(id):
		return false
	skills[id] = skill_rank(id) + 1
	skill_points -= 1
	skills_changed.emit()
	return true

## Seconds to refill one stamina pip (Swift Blade and weapon mods speed it).
func pip_refill_time() -> float:
	var w := equipped_weapon()
	var bonus := 1.0 + WeaponDB.mod_value(w, "stamina") / 100.0
	return PIP_TIME / (1.0 + 0.12 * skill_rank("swift_blade")) / bonus

## Older name: the time to refill the whole gauge.
func atb_fill_time() -> float:
	return pip_refill_time() * float(max_stamina)

func dodge_distance() -> float:
	return DODGE_DISTANCE * (1.0 + 0.2 * skill_rank("long_step"))

func attack_multiplier() -> float:
	return 1.0 + 0.06 * skill_rank("keen_edge")

func damage_taken_multiplier() -> float:
	return 1.0 - 0.08 * skill_rank("iron_skin")

func mp_regen_rate() -> float:
	return MP_REGEN * (1.0 + 0.4 * skill_rank("deep_well"))

func spell_cost(base: int) -> int:
	return maxi(1, int(round(base * (1.0 - 0.2 * skill_rank("arcane_focus")))))

## Weapon effects on any kill (bosses included).
func on_foe_slain_by_weapon() -> void:
	if dead:
		return
	var w := equipped_weapon()
	var mana := WeaponDB.mod_value(w, "mana")
	if mana > 0.0 and mp < max_mp:
		mp = minf(max_mp, mp + mana)
		mp_changed.emit(mp, max_mp)
	if String(w.get("power", "")) == "bloodthirst":
		_gain_stamina(1.0)
		hp = minf(max_hp, hp + max_hp * 0.05)
		hp_changed.emit(hp, max_hp)

## Called by foes when the party slays them.
func on_foe_slain() -> void:
	if dead or skill_rank("second_wind") <= 0 or hp >= max_hp:
		return
	hp = minf(max_hp, hp + max_hp * 0.10)
	hp_changed.emit(hp, max_hp)

func xp_multiplier() -> float:
	return float(ItemDB.get_item(accessory).get("xp_mult", 1.0))

func is_chilled() -> bool:
	return _chill_timer > 0.0

## True if the spell is usable: by level, or unlocked via quest reward.
func is_spell_unlocked(spell_id: String) -> bool:
	if level >= int(Spells.get_info(spell_id).get("unlock_level", 99)):
		return true
	return String(spell_id) in bonus_spells

## Grant a quest-reward spell permanently.
func unlock_spell(spell_id: String) -> void:
	if String(spell_id) not in bonus_spells:
		bonus_spells.append(String(spell_id))

@onready var rig: Node3D = $HeroRig
@onready var anim: AnimationPlayer = $HeroRig/AnimationPlayer

func _ready() -> void:
	add_to_group("player")
	for prop_name in HIDDEN_PROPS:
		var prop := rig.find_child(prop_name) as MeshInstance3D
		if prop != null:
			prop.visible = false
	_apply_two_tone()
	ensure_weapon()
	anim.play(ANIM_IDLE)

## Slow motion and hit-stop must never outlive the moment: a menu opened
## mid-effect froze the game's speed, and quitting to the title carried
## it into the next game.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_EXIT_TREE:
		_time_fx.clear()
		Engine.time_scale = 1.0

func _cancel_swing() -> void:
	if _swing_tween != null and _swing_tween.is_valid():
		_swing_tween.kill()
	_swing_tween = null
	_attack_timer = 0.0

func _process(delta: float) -> void:
	_update_time_fx()
	_update_lock(delta)
	# Burning: health ticks away, no flinch.
	if _burn_timer > 0.0 and not dead:
		_burn_timer -= delta
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = 0.5
			var dmg := _burn_dps * 0.5 * damage_taken_multiplier()
			hp -= dmg
			hp_changed.emit(hp, max_hp)
			HitEffects.damage_number(get_tree().current_scene, global_position + Vector3(0, 1.8, 0),
				"-%d" % int(dmg), Color(1.0, 0.55, 0.15))
			if hp <= 0.0:
				_die()
		if _burn_timer <= 0.0:
			_burn_dps = 0.0
	# Total adventuring time (pauses with the game).
	play_time += delta
	# Mana regenerates over time.
	if not dead and mp < max_mp:
		mp = minf(max_mp, mp + mp_regen_rate() * delta)
		mp_changed.emit(mp, max_mp)

## Black-outside / red-inside materials for the hood and the cape.
## Colors update based on equipped cape/hood levels.
## The ninja hero has no hood: his face mask takes the hood color instead
## (red headband stays signature red).
func _apply_two_tone() -> void:
	var head := rig.find_child("Rogue_Head_Hooded") as MeshInstance3D
	if head != null:
		_hood_mat = ShaderMaterial.new()
		_hood_mat.shader = HOOD_SHADER
		_hood_mat.set_shader_parameter("albedo_tex", ROGUE_TEXTURE)
		head.set_surface_override_material(0, _hood_mat)
	var mask := rig.find_child("Ninja_Mask") as MeshInstance3D
	if mask != null:
		_mask_mat = StandardMaterial3D.new()
		_mask_mat.roughness = 0.9
		mask.set_surface_override_material(0, _mask_mat)
	var cape := rig.find_child("Rogue_Cape") as MeshInstance3D
	if cape != null:
		_cape_mat = ShaderMaterial.new()
		_cape_mat.shader = CAPE_SHADER
		cape.set_surface_override_material(0, _cape_mat)
	_update_equipment_colors()

## Update hood/cape colors from equipped levels.
func _update_equipment_colors() -> void:
	if _hood_mat != null:
		var hood_color := Equipment.get_color(hood_level)
		_hood_mat.set_shader_parameter("outside_color", Vector3(hood_color.r, hood_color.g, hood_color.b))
		# Keep the red lining, or match it to the hood? Keep red for now.
	if _mask_mat != null:
		_mask_mat.albedo_color = Equipment.get_color(hood_level)
	if _cape_mat != null:
		var cape_color := Equipment.get_color(cape_level)
		_cape_mat.set_shader_parameter("outside_color", Vector3(cape_color.r, cape_color.g, cape_color.b))

## Equip a cape level. Returns true if equipped (must be higher than current).
func equip_cape(level: int) -> bool:
	if level <= cape_level or level > Equipment.MAX_LEVEL:
		return false
	var old_bonus := Equipment.cape_hp_bonus(cape_level)
	cape_level = level
	var new_bonus := Equipment.cape_hp_bonus(cape_level)
	# Add the delta to max_hp and heal it.
	var delta := new_bonus - old_bonus
	max_hp += delta
	hp = minf(max_hp, hp + delta)
	hp_changed.emit(hp, max_hp)
	_update_equipment_colors()
	equipment_changed.emit()
	return true

## Equip a hood level. Returns true if equipped.
func equip_hood(level: int) -> bool:
	if level <= hood_level or level > Equipment.MAX_LEVEL:
		return false
	var old_bonus := Equipment.hood_attack_bonus(hood_level)
	hood_level = level
	var new_bonus := Equipment.hood_attack_bonus(hood_level)
	attack_damage += new_bonus - old_bonus
	_update_equipment_colors()
	equipment_changed.emit()
	return true

## Called after loading a save: set levels and update colors
## (stats are already in the save, so no bonus recalc needed).
func load_equipment(cape: int, hood: int, weapon: int = 0) -> void:
	cape_level = cape
	hood_level = hood
	weapon_level = weapon
	_update_equipment_colors()
	equipment_changed.emit()

# ---------------------------------------------------------------- weapons

## The weapon in hand (a WeaponDB dictionary). Never empty once ready.
func equipped_weapon() -> Dictionary:
	for w in weapons:
		if int(w.get("uid", -1)) == equipped_uid:
			return w
	return {} if weapons.is_empty() else weapons[0]

func weapon_type() -> String:
	return String(equipped_weapon().get("type", "daggers"))

func find_weapon(uid: int) -> Dictionary:
	for w in weapons:
		if int(w.get("uid", -1)) == uid:
			return w
	return {}

## Put a weapon in the bag. False when the bag is full.
func add_weapon(w: Dictionary) -> bool:
	if w.is_empty() or weapons.size() >= WEAPON_BAG:
		return false
	# Never two weapons with one id (equip and scrap find them by it).
	while not find_weapon(int(w.get("uid", 0))).is_empty() or int(w.get("uid", 0)) == 0:
		w["uid"] = WeaponDB.next_uid()
	weapons.append(w)
	if equipped_uid == 0 or find_weapon(equipped_uid).is_empty():
		equipped_uid = int(w["uid"])
		refresh_weapon_visual()
	weapons_changed.emit()
	return true

func equip_weapon_uid(uid: int) -> bool:
	if find_weapon(uid).is_empty():
		return false
	equipped_uid = uid
	_combo_step = 0
	refresh_weapon_visual()
	equipment_changed.emit()
	weapons_changed.emit()
	return true

## Break a weapon down for gold. The one in hand cannot be scrapped.
func scrap_weapon(uid: int) -> int:
	if uid == equipped_uid:
		return 0
	var w := find_weapon(uid)
	if w.is_empty():
		return 0
	weapons.erase(w)
	var value := WeaponDB.scrap_value(w)
	add_gold(value)
	weapons_changed.emit()
	return value

## Pay the smith to reroll a weapon's modifiers (keeps type, level, rarity).
func reforge_weapon(uid: int) -> bool:
	var w := find_weapon(uid)
	if w.is_empty() or int(w.get("rarity", 0)) == WeaponDB.COMMON:
		return false
	if not spend_gold(WeaponDB.reforge_price(w)):
		return false
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	WeaponDB.roll_mods(w, rng)
	weapons_changed.emit()
	equipment_changed.emit()
	return true

## Make sure the hero has something in hand (new game or an old save).
func ensure_weapon() -> void:
	if weapons.is_empty():
		var w := WeaponDB.starter()
		weapons.append(w)
		equipped_uid = int(w["uid"])
	elif find_weapon(equipped_uid).is_empty():
		equipped_uid = int(weapons[0]["uid"])
	refresh_weapon_visual()

func refresh_weapon_visual() -> void:
	if rig != null:
		WeaponVisual.equip_on(rig, equipped_weapon())

## Below this the hero has left the world through a hole in the floor,
## and nothing below will ever stop the fall.
const VOID_Y := -40.0

func _physics_process(delta: float) -> void:
	if dead:
		return
	# A last resort, not a licence for holes: every one found is fixed at
	# the geometry. But a fall off the map is unrecoverable and costs the
	# whole run back to the last autosave, so catch it and put the hero
	# back at the well rather than let them drop forever.
	if global_position.y < VOID_Y:
		_recover_from_void()
		return
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_hit_timer = maxf(0.0, _hit_timer - delta)
	_dodge_timer = maxf(0.0, _dodge_timer - delta)
	_dodge_cd = maxf(0.0, _dodge_cd - delta)
	_iframes = maxf(0.0, _iframes - delta)
	_chill_timer = maxf(0.0, _chill_timer - delta)
	_counter_timer = maxf(0.0, _counter_timer - delta)
	_dodge_started += delta
	_buffer_t = maxf(0.0, _buffer_t - delta)
	if _buffer_t <= 0.0:
		_buffer = ""
	if _attack_timer <= 0.0:
		_combo_window = maxf(0.0, _combo_window - delta)
		if _combo_window <= 0.0:
			_combo_step = 0

	# Stamina pips refill once you stop spending them.
	if stamina < float(max_stamina) and _attack_timer <= 0.0 and _dodge_timer <= 0.0:
		_stamina_delay -= delta
		if _stamina_delay <= 0.0:
			_gain_stamina(delta / pip_refill_time())

	if Input.is_action_just_pressed("attack"):
		try_attack()
	if Input.is_action_just_pressed("heavy_attack"):
		try_heavy()
	if Input.is_action_just_pressed("lock_on"):
		toggle_lock()
	_run_buffer()
	if Input.is_action_just_pressed("cast"):
		cast_spell()
	if Input.is_action_just_pressed("dodge"):
		try_dodge()
	if Input.is_action_just_pressed("sprint"):
		toggle_sprint()
	if Input.is_action_just_pressed("use_potion"):
		if not use_potion():
			AudioMan.play("click", 0.8, -4.0)
	if Input.is_action_just_pressed("party_command"):
		PartyMan.cycle_stance_all()

	var direction := move_input()
	var busy := _attack_timer > 0.0 or _dodge_timer > 0.0 or _hit_timer > 0.0

	if _dodge_timer > 0.0:
		# Dodge dash: committed movement in the dodge direction.
		var t := 1.0 - _dodge_timer / DODGE_TIME
		var dash_speed := dodge_distance() / DODGE_TIME * (1.0 - t * 0.5)
		velocity.x = _dodge_dir.x * dash_speed
		velocity.z = _dodge_dir.z * dash_speed
	elif _attack_timer > 0.0:
		# Attack lunge: drive forward through the active part of the swing,
		# then plant the feet for the recovery.
		var lunge := float(_swing.get("lunge", 7.0))
		var elapsed := float(_swing.get("total", 0.4)) - _attack_timer
		var windup := float(_swing.get("windup", 0.0))
		if elapsed < windup:
			lunge = 0.0
		elif elapsed > windup + float(_swing.get("time", 0.4)) * 0.6:
			lunge *= 0.15
		velocity.x = _attack_dir.x * lunge
		velocity.z = _attack_dir.z * lunge
	elif direction != Vector3.ZERO and not busy:
		var move_speed := speed * (SPRINT_MULT if sprinting else 1.0)
		if _chill_timer > 0.0:
			move_speed *= 0.6 # Chilled: sluggish in the cold.
		velocity.x = move_toward(velocity.x, direction.x * move_speed, accel * delta)
		velocity.z = move_toward(velocity.z, direction.z * move_speed, accel * delta)
		# Smoothly turn the 3D model to face the movement direction.
		var target_yaw := atan2(direction.x, direction.z)
		rig.rotation.y = lerp_angle(rig.rotation.y, target_yaw, minf(1.0, turn_speed * delta))
		_play(ANIM_WALK)
	else:
		if not busy:
			velocity.x = move_toward(velocity.x, 0.0, accel * delta)
			velocity.z = move_toward(velocity.z, 0.0, accel * delta)
			anim.speed_scale = 1.0
			_play(_idle_anim())

	# Simple gravity for 2.5D grounding.
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	else:
		velocity.y = 0.0

	move_and_slide()
	_footsteps(delta)

## A soft step every stride while walking on the ground.
func _footsteps(delta: float) -> void:
	var speed_xz := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor() or speed_xz < 1.0 or _dodge_timer > 0.0:
		_step_dist = 0.0
		return
	_step_dist += speed_xz * delta
	var stride := 1.5 if sprinting else 1.1
	if _step_dist >= stride:
		_step_dist = 0.0
		AudioMan.play("step", randf_range(0.85, 1.05), -20.0)
		if sprinting and global_position.x < 400.0:
			HitEffects.dust(get_parent(), global_position, 3)

## Toggle sprint on/off (run button or F key).
func toggle_sprint() -> void:
	if dead:
		return
	sprinting = not sprinting
	if anim.current_animation == ANIM_WALK:
		anim.speed_scale = 1.6 if sprinting else 1.25
	sprint_changed.emit(sprinting)

## XP needed to go from the current level to the next.
func xp_for_next() -> int:
	return XP_BASE * level

## Award XP (called on skeleton kills). Handles multi-level-ups.
func gain_xp(amount: int) -> void:
	if dead:
		return
	xp += int(round(amount * xp_multiplier()))
	var leveled := false
	while xp >= xp_for_next():
		xp -= xp_for_next()
		level += 1
		max_hp += 15.0
		max_mp += 5.0
		attack_damage += 2.0
		hp = max_hp  # full heal on level up
		mp = max_mp
		skill_points += 1
		leveled = true
	hp_changed.emit(hp, max_hp)
	mp_changed.emit(mp, max_mp)
	xp_changed.emit(xp, xp_for_next(), level)
	if leveled:
		AudioMan.play("levelup")
		skills_changed.emit()
		leveled_up.emit(level)

func add_potion(count: int) -> void:
	potions += count
	potions_changed.emit(potions)

## Re-emit every stat signal so the HUD and menus match the current values
## (used after loading a save, which writes fields directly).
func emit_all_stats() -> void:
	hp_changed.emit(hp, max_hp)
	mp_changed.emit(mp, max_mp)
	atb_changed.emit(atb)
	xp_changed.emit(xp, xp_for_next(), level)
	gold_changed.emit(gold)
	potions_changed.emit(potions)
	equipment_changed.emit()
	items_changed.emit()
	skills_changed.emit()
	stamina_changed.emit(stamina, max_stamina)
	weapons_changed.emit()
	refresh_weapon_visual()

func use_potion() -> bool:
	if dead or potions <= 0 or hp >= max_hp:
		return false
	potions -= 1
	hp = minf(max_hp, hp + 50.0)
	hp_changed.emit(hp, max_hp)
	potions_changed.emit(potions)
	AudioMan.play("potion_drink", 1.0, 0.0)
	return true

func add_gold(amount: int) -> void:
	gold += amount
	gold_changed.emit(gold)

func spend_gold(amount: int) -> bool:
	if gold < amount:
		return false
	gold -= amount
	gold_changed.emit(gold)
	return true

# ---------------------------------------------------------------- input

## The stick (keys, pad or touch joystick) as a direction on the ground,
## turned to match the camera: up runs away from the lens, left and right
## run across it. Length 0..1.
func move_input() -> Vector3:
	var input_dir := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down"))
	var joystick := get_tree().get_first_node_in_group("virtual_joystick")
	if joystick != null:
		input_dir += joystick.output
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()
	var yaw := 0.0
	var cam := get_tree().get_first_node_in_group("camera_rig")
	if cam != null and cam.has_method("get_yaw"):
		yaw = float(cam.call("get_yaw"))
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return right * input_dir.x - forward * input_dir.y

# ---------------------------------------------------------------- stamina

func _gain_stamina(amount: float) -> void:
	var before := stamina
	stamina = minf(float(max_stamina), stamina + amount)
	if stamina != before:
		stamina_changed.emit(stamina, max_stamina)
		atb_changed.emit(atb)

func _spend_stamina(amount: float) -> bool:
	if stamina < amount - 0.001:
		return false
	stamina = maxf(0.0, stamina - amount)
	_stamina_delay = PIP_DELAY
	stamina_changed.emit(stamina, max_stamina)
	atb_changed.emit(atb)
	return true

# ---------------------------------------------------------------- attacks

## True while a swing is still in its active part (no new action yet).
func _swing_locked() -> bool:
	if _attack_timer <= 0.0:
		return false
	# The recovery after the blow can be cancelled into the next action.
	return _attack_timer > float(_swing.get("cancel", 0.0))

func _busy_for_action() -> bool:
	return dead or _hit_timer > 0.0 or _dodge_timer > 0.0 or _swing_locked()

## Remember a press made a moment too early, and act on it when allowed.
func _queue(what: String) -> void:
	_buffer = what
	_buffer_t = 0.3

func _run_buffer() -> void:
	if _buffer == "" or _busy_for_action():
		return
	var what := _buffer
	_buffer = ""
	match what:
		"light":
			try_attack()
		"heavy":
			try_heavy()
		"dodge":
			try_dodge()

## Light attack: the next step of the weapon's three-hit combo. Costs a pip.
func try_attack() -> void:
	if dead:
		return
	if _busy_for_action():
		if _attack_timer > 0.0 or _dodge_timer > 0.0:
			_queue("light")
		return
	if not _spend_stamina(1.0):
		return
	var t := WeaponDB.type_info(weapon_type())
	var combo: Array = t["combo"]
	var step := _combo_step % combo.size()
	var c: Array = combo[step]
	var finisher := step == combo.size() - 1
	var swing := {
		"kind": "light", "step": step, "finisher": finisher,
		"mult": float(c[0]), "time": float(c[1]), "anim": String(c[2]), "lunge": float(c[3]),
		"range": float(t["range"]), "arc": 360.0 if (finisher and weapon_type() == "greataxe") else float(t["arc"]),
		"poise": float(t["poise"]) * (1.6 if finisher else 1.0),
		"knockback": 7.0 if finisher else 2.5, "windup": 0.0, "hits": 1,
	}
	_combo_step = step + 1 if not finisher else 0
	_start_swing(swing)

## Heavy attack: a slower, harder blow that breaks guards. Costs two pips.
## Against a BROKEN foe it is a FINISHER.
func try_heavy() -> void:
	if dead:
		return
	if _busy_for_action():
		if _attack_timer > 0.0 or _dodge_timer > 0.0:
			_queue("heavy")
		return
	if not _spend_stamina(2.0):
		AudioMan.play("click", 0.8, -6.0)
		return
	var t := WeaponDB.type_info(weapon_type())
	var h: Dictionary = t["heavy"]
	var swing := {
		"kind": "heavy", "step": 0, "finisher": true, "heavy_kind": String(h["kind"]),
		"mult": float(h["mult"]), "time": float(h["time"]), "anim": String(h["anim"]),
		"lunge": float(h["lunge"]), "range": float(h["range"]), "arc": float(h["arc"]),
		"poise": float(t["poise"]) * float(h["poise"]), "knockback": 9.0,
		"windup": float(h["windup"]), "hits": int(h.get("hits", 1)),
	}
	_combo_step = 0
	_start_swing(swing)

func _start_swing(swing: Dictionary) -> void:
	var total: float = float(swing["windup"]) + float(swing["time"])
	swing["total"] = total
	# The recovery (last 35%) can be cancelled into the next action.
	swing["cancel"] = float(swing["time"]) * 0.35
	_swing = swing
	_attack_timer = total
	_combo_window = total + 0.45
	_aim_swing(float(swing["range"]) + 1.6)
	_attack_dir = Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
	var heavy := String(swing["kind"]) == "heavy"
	if heavy:
		# Gather: a beat of stillness and a spark before the blow.
		HitEffects.burst(get_parent(), global_position + Vector3(0, 1.2, 0), Color(1.0, 0.85, 0.4))
		AudioMan.play("dodge", 0.6, -6.0)
	if _swing_tween != null and _swing_tween.is_valid():
		_swing_tween.kill()
	var tw := create_tween()
	_swing_tween = tw
	if float(swing["windup"]) > 0.0:
		tw.tween_interval(float(swing["windup"]))
	tw.tween_callback(_begin_blow.bind(swing))
	var hits := int(swing["hits"])
	var time := float(swing["time"])
	for i in hits:
		tw.tween_interval(time * (0.42 if i == 0 else 0.55 / float(hits)))
		tw.tween_callback(_deal_attack_hit.bind(swing, 1.0, i))
	if not heavy and skill_rank("twin_slash") > 0:
		tw.tween_interval(0.1)
		tw.tween_callback(_deal_attack_hit.bind(swing, 0.5, 99))
	if not heavy and bool(swing["finisher"]) and String(equipped_weapon().get("power", "")) == "echo":
		tw.tween_interval(0.12)
		tw.tween_callback(_deal_attack_hit.bind(swing, 0.6, 98))

func _begin_blow(swing: Dictionary) -> void:
	if dead:
		return
	_play_scaled(String(swing["anim"]), float(swing["time"]))
	if WeaponDB.is_ranged(weapon_type()):
		return # the bow plays its own sound as the arrow leaves
	AudioMan.play("swing", 0.85 if String(swing["kind"]) == "heavy" else randf_range(0.95, 1.1))
	var arc := float(swing["arc"])
	_spawn_slash(arc, float(swing["range"]) * 0.75, String(swing["kind"]) == "heavy" or bool(swing["finisher"]))

## Swing at whoever is locked on, or failing that whoever is nearest in
## the direction you are pushing (or facing).
func _aim_swing(reach: float) -> void:
	if _lock_valid():
		var d := lock_target.global_position.distance_to(global_position)
		if d < reach + 3.0:
			_face_now(lock_target.global_position - global_position)
			return
	var want := Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
	var stick := move_input()
	if stick.length() > 0.3:
		want = stick.normalized()
	var best: Node3D = null
	var best_d := reach
	for node in get_tree().get_nodes_in_group("skeletons"):
		var n := node as Node3D
		if n == null or bool(n.get("dead")):
			continue
		var to := n.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > best_d or d < 0.01:
			continue
		if to.normalized().dot(want) < 0.35: # within ~70 degrees
			continue
		best = n
		best_d = d
	if best != null:
		_face_now(best.global_position - global_position)
	else:
		_face_now(want)

func _face_now(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length() > 0.01:
		rig.rotation.y = atan2(dir.x, dir.z)

func _deal_attack_hit(swing: Dictionary, scale_dmg := 1.0, hit_index := 0) -> void:
	if dead:
		return
	if WeaponDB.is_ranged(weapon_type()):
		_shoot(swing, scale_dmg, hit_index)
		return
	var facing := Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
	var reach := float(swing["range"])
	var half_arc := deg_to_rad(float(swing["arc"]) * 0.5)
	var min_dot := cos(half_arc) if half_arc < PI else -2.0
	var heavy := String(swing["kind"]) == "heavy"
	var extra := hit_index >= 98 # twin slash / echo: lighter follow-ups
	var hit_any := false
	var crit_any := false
	var finisher_any := false
	for node in get_tree().get_nodes_in_group("skeletons"):
		if node == null or bool(node.get("dead")) or not node.has_method("take_damage"):
			continue
		if not (node as Node3D).is_visible_in_tree():
			continue
		var to: Vector3 = node.global_position - global_position
		to.y = 0.0
		var size_bonus := 0.6 * maxf(0.0, (node as Node3D).scale.x - 1.0)
		if to.length() > reach + size_bonus:
			continue
		if to.length() > 0.3 and to.normalized().dot(facing) < min_dot:
			continue
		var res := _strike(node as Node3D, swing, scale_dmg, hit_index)
		crit_any = crit_any or bool(res["crit"])
		finisher_any = finisher_any or bool(res["finisher"])
		hit_any = true
	_smash_breakables(facing, reach, min_dot, heavy)
	if not hit_any:
		return
	_counter_timer = 0.0
	_hit_feel(heavy, bool(swing["finisher"]), extra, crit_any, finisher_any)

## Pots and cracked walls in reach of a swing. Walls measure reach to
## their face, so a wide one can be struck anywhere along it.
func _smash_breakables(facing: Vector3, reach: float, min_dot: float, heavy: bool) -> void:
	for b in get_tree().get_nodes_in_group("breakables"):
		var n := b as Node3D
		if n == null or bool(n.get("is_broken")) or not n.is_visible_in_tree():
			continue
		var local := n.global_transform.affine_inverse() * global_position
		var half: Vector3 = n.get("size") * 0.5
		var nearest := n.global_transform * Vector3(clampf(local.x, -half.x, half.x), 0.0, clampf(local.z, -half.z, half.z))
		var to := nearest - global_position
		to.y = 0.0
		if to.length() > reach + 0.4:
			continue
		if to.length() > 0.5 and to.normalized().dot(facing) < minf(min_dot, 0.3):
			continue
		n.call("hit", total_attack(), heavy)

## One blow landing on one foe: damage, crits, finishers, modifiers and
## lifesteal. Shared by every swing and every arrow.
func _strike(node: Node3D, swing: Dictionary, scale_dmg: float, hit_index: int) -> Dictionary:
	var w := equipped_weapon()
	var t := WeaponDB.type_info(weapon_type())
	var heavy := String(swing["kind"]) == "heavy"
	var extra := hit_index >= 98
	var dmg := total_attack() * attack_multiplier() * float(swing["mult"]) * scale_dmg
	var crit_chance := BASE_CRIT + float(t["crit"]) + WeaponDB.mod_value(w, "crit") / 100.0
	var crit := _counter_timer > 0.0 or randf() < crit_chance
	if crit:
		dmg *= CRIT_MULT + WeaponDB.mod_value(w, "crit_dmg") / 100.0
	var broken_mult := 1.0
	var finisher := false
	var core: Variant = node.get("core")
	var target_broken := core != null and bool(core.call("is_broken"))
	if target_broken and String(w.get("power", "")) == "executioner":
		broken_mult *= 2.0
	if target_broken and heavy and not extra and hit_index == 0:
		broken_mult *= 2.0 # FINISHER
		finisher = true
		HitEffects.callout(get_tree().current_scene, node.global_position + Vector3(0, 3.0, 0),
			"FINISHER", Color(1.0, 0.4, 0.2), 88)
	var info := {
		# A multi-hit swing (the whirl) shares its poise damage out
		# across its hits instead of dealing it in full each time.
		"poise": 0.0 if extra else float(swing["poise"]) / float(maxi(1, int(swing["hits"]))) \
			* (1.0 + WeaponDB.mod_value(w, "poise") / 100.0) * (1.5 if _counter_timer > 0.0 else 1.0),
		"knockback": 0.0 if extra else float(swing["knockback"]),
		"crit": crit, "broken_mult": broken_mult,
		"burn": WeaponDB.mod_value(w, "burn"), "frost": WeaponDB.mod_value(w, "frost"),
	}
	node.call("take_damage", dmg, global_position, info)
	var ls := WeaponDB.mod_value(w, "lifesteal")
	if ls > 0.0 and hp < max_hp:
		hp = minf(max_hp, hp + dmg * ls / 100.0)
		hp_changed.emit(hp, max_hp)
	return {"crit": crit, "finisher": finisher}

## Hit-stop and shake for a blow that connected.
func _hit_feel(heavy: bool, finisher_swing: bool, extra: bool, crit_any: bool, finisher_any: bool) -> void:
	AudioMan.play("hit", 0.85 if heavy else 1.0)
	if finisher_any:
		_time_effect(0.15, 0.22)
		HitEffects.shake(get_tree(), 0.6)
	elif heavy:
		_time_effect(0.04, 0.1)
		HitEffects.shake(get_tree(), 0.35)
	elif finisher_swing and not extra:
		_time_effect(0.05, 0.08)
		HitEffects.shake(get_tree(), 0.16)
	elif not extra:
		_time_effect(0.06, 0.05)
		if crit_any:
			HitEffects.shake(get_tree(), 0.1)

## Loose arrows along the hero's (already aimed) facing. The third shot of
## the combo is a fan of three; the heavy is one charged arrow that goes
## through everything in its line.
func _shoot(swing: Dictionary, scale_dmg: float, hit_index: int) -> void:
	var facing := Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
	var origin := global_position + Vector3(0, 1.25, 0) + facing * 0.6
	var heavy := String(swing["kind"]) == "heavy"
	var w := equipped_weapon()
	var tint := WeaponDB.rarity_color(int(w.get("rarity", 0)))
	if WeaponDB.mod_value(w, "burn") > 0.0:
		tint = Color(1.0, 0.55, 0.2)
	elif WeaponDB.mod_value(w, "frost") > 0.0:
		tint = Color(0.55, 0.85, 1.0)
	var angles: Array = [0.0]
	if heavy:
		angles = [0.0]
	elif bool(swing["finisher"]) and hit_index < 98:
		angles = [-0.2, 0.0, 0.2]
	for ang in angles:
		var dir := facing.rotated(Vector3.UP, float(ang))
		var arrow := Arrow.create(self, origin, dir, swing, scale_dmg, hit_index,
			6 if heavy else 0, tint, heavy)
		get_parent().add_child(arrow)
	AudioMan.play("swing", 1.7 if not heavy else 1.2, -2.0 if not heavy else 1.0)
	if heavy:
		HitEffects.burst(get_parent(), origin, tint)

## An arrow of ours found a foe (called by the arrow).
func _arrow_struck(node: Node3D, swing: Dictionary, scale_dmg: float, hit_index: int) -> void:
	if not is_instance_valid(node) or bool(node.get("dead")):
		return
	var res := _strike(node, swing, scale_dmg, hit_index)
	_counter_timer = 0.0
	var heavy := String(swing["kind"]) == "heavy"
	# Lighter feel than a sword: the hero is not the one taking the jolt.
	AudioMan.play("hit", 1.1 if not heavy else 0.9, -3.0)
	if bool(res["finisher"]):
		_time_effect(0.15, 0.2)
		HitEffects.shake(get_tree(), 0.5)
	elif heavy or bool(res["crit"]):
		_time_effect(0.08, 0.05)

## Time effects (hit-stop, slow motion): the slowest active one wins and
## each ends on the real clock, whatever the game speed.
func _time_effect(scale: float, seconds: float) -> void:
	_time_fx.append([Time.get_ticks_msec() + int(seconds * 1000.0), scale])
	_update_time_fx()

func _update_time_fx() -> void:
	if _time_fx.is_empty():
		return
	var now := Time.get_ticks_msec()
	var slowest := 1.0
	var keep: Array = []
	for fx in _time_fx:
		if int(fx[0]) > now:
			keep.append(fx)
			slowest = minf(slowest, float(fx[1]))
	_time_fx = keep
	Engine.time_scale = slowest

## Cast the currently selected spell. Returns false if it fizzles
## (not enough MP, dead, or spell locked).
func cast_spell() -> bool:
	return cast_specific_spell(selected_spell)

func cast_specific_spell(spell_id: String) -> bool:
	if dead or _hit_timer > 0.0 or _dodge_timer > 0.0 or _swing_locked():
		return false
	var info := Spells.get_info(spell_id)
	if info.is_empty():
		return false
	if not is_spell_unlocked(spell_id):
		return false
	var cost := spell_cost(int(info["mp"]))
	if String(info["kind"]) == "instant" and hp >= max_hp:
		AudioMan.play("click")
		return false
	if mp < cost:
		AudioMan.play("click")
		return false
	mp -= cost
	mp_changed.emit(mp, max_mp)
	# Locked on: spells fly at the target.
	if _lock_valid():
		_face_now(lock_target.global_position - global_position)
	var facing := Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
	match String(info["kind"]):
		"projectile":
			var dmg := total_attack() * float(info["dmg_mult"])
			var proj := MagicProjectile.create(spell_id, global_position, facing, dmg)
			get_parent().add_child(proj)
			_play(ANIM_ATTACK)
			AudioMan.play("cast")
		"instant":
			var heal_amount := max_hp * float(info.get("heal_frac", 0.4))
			hp = minf(max_hp, hp + heal_amount)
			hp_changed.emit(hp, max_hp)
			HitEffects.burst(get_parent(), global_position + Vector3(0, 1.0, 0), info["color"])
			HitEffects.damage_number(get_parent(), global_position + Vector3(0, 2.2, 0),
				"+%d" % int(heal_amount), Color(0.3, 1.0, 0.5))
			AudioMan.play("heal")
	return true

## Heal the player by amount (used by Mira's mending and other helpers).
func heal(amount: float) -> void:
	if dead:
		return
	hp = minf(max_hp, hp + amount)
	hp_changed.emit(hp, max_hp)
	HitEffects.damage_number(get_parent(), global_position + Vector3(0, 2.2, 0),
		"+%d" % int(amount), Color(0.3, 1.0, 0.5))

## Switch the selected spell (from the MAGIC tab).
func select_spell(spell_id: String) -> void:
	if is_spell_unlocked(spell_id):
		selected_spell = spell_id

## White crescent slash arc that sweeps and fades. Bigger and warmer for
## finishers and heavy blows.
func _spawn_slash(arc_deg := 100.0, radius := 1.6, big := false) -> void:
	if _slash != null and is_instance_valid(_slash):
		_slash.queue_free()
	_slash = MeshInstance3D.new()
	_slash.mesh = _build_slash_mesh(arc_deg, maxf(1.4, radius))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var col := WeaponDB.rarity_color(int(equipped_weapon().get("rarity", 0)))
	mat.albedo_color = Color(1.0, 0.85, 0.5, 0.95) if big else Color(col.r, col.g, col.b, 0.85).lerp(Color(1, 1, 1, 0.9), 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_slash.material_override = mat
	add_child(_slash)
	_slash.position = Vector3(0, 1.1, 0)
	var sweep := deg_to_rad(minf(arc_deg, 140.0)) * 0.5
	_slash.rotation.y = rig.rotation.y - sweep
	var tw := _slash.create_tween()
	tw.set_parallel(true)
	tw.tween_property(_slash, "rotation:y", _slash.rotation.y + sweep * 2.0, 0.18)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.22 if big else 0.18)
	tw.chain().tween_callback(_slash.queue_free)

## A flat crescent fan of the given arc and radius.
static func _build_slash_mesh(arc_deg := 100.0, radius := 1.6) -> ArrayMesh:
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	var steps := maxi(10, int(arc_deg / 10.0))
	var inner := radius * 0.45
	var arc := deg_to_rad(minf(arc_deg, 359.0))
	for i in range(steps + 1):
		var a := -arc * 0.5 + arc * float(i) / float(steps)
		var dir := Vector3(sin(a), 0, cos(a))
		verts.append(dir * inner)
		verts.append(dir * radius)
		if i < steps:
			var b := i * 2
			indices.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Dodge: a quick dash with i-frames, one pip. Direction of movement, else
## facing. Timed against an incoming blow it is a PERFECT dodge.
func try_dodge() -> void:
	if dead or _dodge_cd > 0.0 or _hit_timer > 0.0:
		return
	if _dodge_timer > 0.0 or _swing_locked():
		_queue("dodge")
		return
	if not _spend_stamina(1.0):
		return
	_cancel_swing() # a dodge cancels a swing's recovery, and any blow still to come
	_dodge_cd = 0.35
	_dodge_timer = DODGE_TIME
	_iframes = DODGE_IFRAMES
	_dodge_started = 0.0
	_perfect_used = false
	AudioMan.play("dodge", 1.0, -4.0)
	var stick := move_input()
	if stick.length() > 0.2:
		_dodge_dir = stick.normalized()
	else:
		_dodge_dir = Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
	rig.rotation.y = atan2(_dodge_dir.x, _dodge_dir.z)
	_play(ANIM_DODGE)
	if global_position.x < 400.0 and is_on_floor():
		HitEffects.dust(get_parent(), global_position, 10)
	if String(equipped_weapon().get("power", "")) == "frostwake":
		_frostwake()
	if _threat_imminent():
		_perfect_dodge()

## Is a blow about to land on the hero? Foes report it themselves.
func _threat_imminent() -> bool:
	for node in get_tree().get_nodes_in_group("skeletons"):
		var n := node as Node3D
		if n == null or bool(n.get("dead")) or not n.has_method("is_about_to_strike"):
			continue
		var reach := 4.5 * maxf(1.0, n.scale.x)
		if n.global_position.distance_to(global_position) > reach + 3.0:
			continue
		if bool(n.call("is_about_to_strike", self)):
			return true
	return false

## A hostile projectile passed through the hero during a dodge.
func notify_dodged_hit() -> void:
	if _iframes > 0.0 and _dodge_started <= PERFECT_WINDOW + 0.1 and not _perfect_used:
		_perfect_dodge()

func is_invulnerable() -> bool:
	return _iframes > 0.0

func _perfect_dodge() -> void:
	if _perfect_used:
		return
	_perfect_used = true
	_iframes = maxf(_iframes, 0.6)
	_counter_timer = COUNTER_TIME
	_gain_stamina(1.0)
	_time_effect(0.3, 0.45)
	HitEffects.callout(get_tree().current_scene, global_position + Vector3(0, 2.6, 0),
		"PERFECT", Color(0.45, 0.95, 1.0), 84)
	HitEffects.burst(get_parent(), global_position + Vector3(0, 1.0, 0), Color(0.45, 0.95, 1.0))
	AudioMan.play("wisp", 1.6, -2.0)
	perfect_dodge.emit()

## Frostwake (legendary): dodging bursts frost around the hero.
func _frostwake() -> void:
	HitEffects.shockwave(get_tree().current_scene, global_position, 3.5, Color(0.5, 0.85, 1.0))
	for node in get_tree().get_nodes_in_group("skeletons"):
		var n := node as Node3D
		if n != null and not bool(n.get("dead")) and n.global_position.distance_to(global_position) < 3.5:
			if n.has_method("apply_slow"):
				n.apply_slow(3.0)

## Set the hero burning (elite foes): damage over time, no flinch.
func apply_burn(seconds: float, dps: float) -> void:
	if dead or _iframes > 0.0:
		return
	_burn_timer = maxf(_burn_timer, seconds)
	_burn_dps = maxf(_burn_dps, dps)

# ---------------------------------------------------------------- lock-on

func _lock_valid() -> bool:
	return lock_target != null and is_instance_valid(lock_target) and not bool(lock_target.get("dead")) \
		and lock_target.is_visible_in_tree()

## Lock onto the best foe in front of the hero, or let go.
func toggle_lock() -> void:
	if _lock_valid():
		set_lock(null)
		return
	set_lock(_best_lock_candidate(LOCK_RANGE, null))
	if lock_target == null:
		# Nothing to lock on to: swing the camera round behind the hero.
		var cam := get_tree().get_first_node_in_group("camera_rig")
		if cam != null and cam.has_method("recenter"):
			cam.call("recenter")

func _best_lock_candidate(max_range: float, exclude: Node3D) -> Node3D:
	var facing := Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y))
	var best: Node3D = null
	var best_score := INF
	for node in get_tree().get_nodes_in_group("skeletons"):
		var n := node as Node3D
		if n == null or n == exclude or bool(n.get("dead")):
			continue
		if not n.is_visible_in_tree():
			continue
		var to := n.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > max_range:
			continue
		var score := d - 4.0 * (to.normalized().dot(facing) if d > 0.01 else 1.0)
		if n.is_in_group("boss"):
			score -= 6.0
		if score < best_score:
			best_score = score
			best = n
	return best

func set_lock(t: Node3D) -> void:
	lock_target = t
	if _lock_ring == null:
		_lock_ring = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.9
		torus.outer_radius = 1.05
		torus.rings = 28
		torus.ring_segments = 4
		_lock_ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.3, 0.2, 0.85)
		mat.no_depth_test = true
		mat.render_priority = 5
		_lock_ring.material_override = mat
		_lock_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lock_ring.top_level = true
		add_child(_lock_ring)
	_lock_ring.visible = t != null
	if t != null:
		AudioMan.play("click", 1.4, -6.0)
	lock_changed.emit(t)

func _update_lock(delta: float) -> void:
	if lock_target == null:
		return
	if not _lock_valid() or dead:
		# Target fell: hop to the next foe close by, if any.
		var next: Node3D = null
		if not dead:
			next = _best_lock_candidate(10.0, lock_target if is_instance_valid(lock_target) else null)
		set_lock(next)
		return
	if lock_target.global_position.distance_to(global_position) > LOCK_BREAK:
		set_lock(null)
		return
	if _lock_ring != null:
		var s := maxf(0.8, lock_target.scale.x)
		_lock_ring.global_position = lock_target.global_position + Vector3(0, 0.12, 0)
		_lock_ring.rotation.y += delta * 2.0
		var pulse := 1.0 + 0.08 * sin(Time.get_ticks_msec() * 0.008)
		_lock_ring.scale = Vector3(s * pulse, 0.25, s * pulse)

# ---------------------------------------------------------------- hurt

func take_damage(amount: float, from_pos: Vector3) -> void:
	if dead:
		return
	if _iframes > 0.0:
		# Caught by the i-frames right at the start of a dodge: PERFECT.
		if _dodge_started <= PERFECT_WINDOW and not _perfect_used:
			_perfect_dodge()
		return
	amount *= damage_taken_multiplier()
	hp -= amount
	hp_changed.emit(hp, max_hp)
	AudioMan.play("hit", 0.7, -2.0)
	HitEffects.shake(get_tree(), clampf(amount / maxf(1.0, max_hp) * 2.2, 0.12, 0.5))
	# Red damage number above the player.
	HitEffects.damage_number(get_tree().current_scene, global_position + Vector3(0, 1.8, 0), "-%d" % int(amount), Color(1.0, 0.3, 0.25))
	if hp <= 0.0:
		_die()
	else:
		# A blow knocks you out of a swing, blows still to come included.
		_cancel_swing()
		_combo_step = 0
		_hit_timer = 0.35
		_play(ANIM_HIT)
		var away: Vector3 = global_position - from_pos
		away.y = 0.0
		if away.length() > 0.01:
			velocity = away.normalized() * 6.0

func _die() -> void:
	if dead:
		return
	dead = true
	deaths += 1
	hp = 0.0
	stamina = 0.0
	_burn_timer = 0.0
	_burn_dps = 0.0
	_cancel_swing()
	_combo_step = 0
	_buffer = ""
	_time_fx.clear()
	Engine.time_scale = 1.0
	set_lock(null)
	velocity = Vector3.ZERO
	if sprinting:
		toggle_sprint()
	_play(ANIM_DEATH)
	# Death costs a cut of your purse; the rest of you wakes at the well.
	var lost := int(floor(gold * DEATH_GOLD_LOSS))
	if lost > 0:
		gold -= lost
		gold_changed.emit(gold)
		HitEffects.damage_number(get_tree().current_scene,
			global_position + Vector3(0, 2.4, 0), "-%d G" % lost, Color(1.0, 0.75, 0.2))
	died.emit()
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(_respawn)

## Put the hero (and the party) back on solid ground after a fall out of
## the world. Cheaper than dying: no gold is lost, since this is the
## game's mistake and not the player's.
func _recover_from_void() -> void:
	var spot := _home_spot()
	global_position = spot
	velocity = Vector3.ZERO
	PartyMan.teleport_with(spot)
	var runtime := get_tree().get_first_node_in_group("region_runtime")
	if runtime != null and runtime.has_method("sync_now"):
		runtime.call("sync_now")
	_snap_camera()
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("toast"):
		hud.toast("You lost your footing")

## Over the sea the hero comes back on Saltmere's quay, not in Emberfell.
func _home_spot() -> Vector3:
	if Regions.in_land2(global_position):
		return Regions.LAND2_LANDING
	# A lit waystone is where a fall in the Barrowglen wakes you.
	if Barrowglen.contains(global_position) and QuestMan.has_flag(Barrowglen.SHRINE_FLAG):
		return Barrowglen.SHRINE_LANDING
	return RESPAWN_POS

func _respawn() -> void:
	var spot := _home_spot()
	global_position = spot
	velocity = Vector3.ZERO
	# The party comes back with you. Left behind, companions kept fighting
	# a boss that had just healed to full, went down, and stayed down for
	# half a minute — and a sleeping region has no floor to stand on.
	PartyMan.teleport_with(spot)
	hp = max_hp
	mp = max_mp
	stamina = float(max_stamina)
	_burn_timer = 0.0
	_burn_dps = 0.0
	_chill_timer = 0.0
	_counter_timer = 0.0
	_cancel_swing()
	_swing = {}
	_combo_step = 0
	_buffer = ""
	_stamina_delay = 0.0
	_perfect_used = false
	_hit_timer = 0.0
	_dodge_timer = 0.0
	_dodge_cd = 0.0
	_iframes = 0.0
	dead = false
	hp_changed.emit(hp, max_hp)
	mp_changed.emit(mp, max_mp)
	atb_changed.emit(atb)
	stamina_changed.emit(stamina, max_stamina)
	_play(_idle_anim())
	_snap_camera()

## Cut the camera straight to the hero after a jump across the map (a
## respawn, a fall, a load) instead of letting it sweep over the world.
func _snap_camera() -> void:
	var cam := get_tree().get_first_node_in_group("camera_rig")
	if cam != null and cam.has_method("snap"):
		cam.call("snap")

func _play(clip: StringName) -> void:
	if anim.current_animation != clip:
		# The run cycle keeps pace with the faster hero (no foot sliding).
		anim.speed_scale = (1.6 if sprinting else 1.25) if clip == ANIM_WALK else 1.0
		anim.play(clip, 0.12)

## Play an attack clip so its strike lands inside `seconds`.
func _play_scaled(clip: String, seconds: float) -> void:
	if not anim.has_animation(clip):
		clip = ANIM_ATTACK
	var length := anim.get_animation(clip).length
	anim.play(clip)
	# KayKit swings connect a little under halfway through the clip.
	anim.speed_scale = clampf(length * 0.45 / maxf(0.05, seconds * 0.42), 0.8, 3.5)
	anim.seek(0.0, true)

## Two-handed weapons stand in a two-handed guard.
func _idle_anim() -> String:
	var t := weapon_type()
	if (t == "greatsword" or t == "greataxe") and anim.has_animation("2H_Melee_Idle"):
		return "2H_Melee_Idle"
	return ANIM_IDLE
