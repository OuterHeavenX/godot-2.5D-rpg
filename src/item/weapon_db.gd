class_name WeaponDB
## Weapon types, rarity tiers, random modifiers and legendary powers.
##
## A weapon is a plain Dictionary so it saves as-is:
##   {"uid": int, "type": "sword", "rarity": 2, "ilvl": 7,
##    "mods": [["crit", 6.0], ["burn", 12.0]], "power": "", "name": "..."}
## Its attack bonus is derived (weapon_atk), never baked into the hero's
## stats, so swapping weapons can never leak or lose attack.

const TYPES := {
	"daggers": {
		"name": "Twin Daggers", "desc": "Fast. Big crit chance. Heavy: a darting stab across the field.",
		"atk_mult": 0.78, "crit": 0.14, "poise": 0.65, "range": 2.4, "arc": 110.0,
		# Light combo: per step [damage mult, swing time, animation, lunge speed]
		"combo": [[0.75, 0.24, "Dualwield_Melee_Attack_Slice", 6.0],
			[0.75, 0.24, "Dualwield_Melee_Attack_Chop", 6.0],
			[1.25, 0.32, "Dualwield_Melee_Attack_Stab", 9.0]],
		"heavy": {"mult": 2.3, "time": 0.42, "windup": 0.16, "anim": "1H_Melee_Attack_Stab",
			"lunge": 16.0, "arc": 60.0, "range": 2.6, "poise": 3.0, "kind": "dash"},
		"model": "",
	},
	"sword": {
		"name": "Sword", "desc": "Balanced reach and speed. Heavy: a full spinning cut.",
		"atk_mult": 1.0, "crit": 0.06, "poise": 1.0, "range": 2.7, "arc": 120.0,
		"combo": [[1.0, 0.34, "1H_Melee_Attack_Slice_Horizontal", 7.0],
			[1.0, 0.34, "1H_Melee_Attack_Slice_Diagonal", 7.0],
			[1.55, 0.42, "1H_Melee_Attack_Chop", 8.0]],
		"heavy": {"mult": 2.0, "time": 0.5, "windup": 0.22, "anim": "2H_Melee_Attack_Spin",
			"lunge": 3.0, "arc": 360.0, "range": 3.0, "poise": 3.0, "kind": "spin"},
		"model": "res://src/player/weapons/sword_1handed.gltf",
	},
	"greatsword": {
		"name": "Greatsword", "desc": "Long reach, heavy blows. Heavy: an overhead cleave that breaks guards.",
		"atk_mult": 1.18, "crit": 0.05, "poise": 1.5, "range": 3.3, "arc": 140.0,
		"combo": [[1.35, 0.48, "2H_Melee_Attack_Slice", 5.0],
			[1.45, 0.5, "2H_Melee_Attack_Chop", 5.0],
			[2.1, 0.58, "2H_Melee_Attack_Stab", 8.0]],
		"heavy": {"mult": 3.0, "time": 0.6, "windup": 0.34, "anim": "2H_Melee_Attack_Chop",
			"lunge": 4.0, "arc": 100.0, "range": 3.6, "poise": 5.0, "kind": "cleave"},
		"model": "res://src/player/weapons/sword_2handed.gltf",
	},
	"greataxe": {
		"name": "Greataxe", "desc": "Slowest and hardest-hitting. The finisher spins. Heavy: a whirlwind.",
		"atk_mult": 1.32, "crit": 0.05, "poise": 2.0, "range": 3.0, "arc": 160.0,
		"combo": [[1.55, 0.56, "2H_Melee_Attack_Chop", 4.0],
			[1.65, 0.58, "2H_Melee_Attack_Slice", 4.0],
			[2.3, 0.66, "2H_Melee_Attack_Spin", 3.0]],
		"heavy": {"mult": 1.6, "time": 0.8, "windup": 0.28, "anim": "2H_Melee_Attack_Spinning",
			"lunge": 2.5, "arc": 360.0, "range": 3.3, "poise": 2.5, "kind": "whirl", "hits": 3},
		"model": "res://src/player/weapons/axe_2handed.gltf",
	},
	"bow": {
		"name": "Longbow", "desc": "Strike from range, auto-aimed at the nearest foe ahead. Every third shot looses three arrows. Heavy: hop back and fire a charged arrow that pierces a whole line.",
		"atk_mult": 0.82, "crit": 0.10, "poise": 0.55, "range": 20.0, "arc": 0.0, "ranged": true,
		# [damage mult, shot time, animation, lunge (negative: step back)]
		"combo": [[0.85, 0.30, "1H_Ranged_Shoot", 0.0],
			[0.85, 0.30, "1H_Ranged_Shoot", 0.0],
			[0.7, 0.40, "1H_Ranged_Shoot", 0.0]],
		"heavy": {"mult": 2.6, "time": 0.5, "windup": 0.36, "anim": "1H_Ranged_Shoot",
			"lunge": -6.0, "arc": 0.0, "range": 26.0, "poise": 3.5, "kind": "pierce"},
		"model": "",
	},
}
const TYPE_ORDER := ["daggers", "sword", "greatsword", "greataxe", "bow"]

const COMMON := 0
const UNCOMMON := 1
const RARE := 2
const EPIC := 3
const LEGENDARY := 4

const RARITIES := [
	{"name": "Common", "color": Color(0.86, 0.86, 0.86), "mult": 1.0, "mods": 0, "weight": 52.0},
	{"name": "Uncommon", "color": Color(0.35, 0.9, 0.4), "mult": 1.08, "mods": 1, "weight": 30.0},
	{"name": "Rare", "color": Color(0.35, 0.6, 1.0), "mult": 1.16, "mods": 2, "weight": 13.0},
	{"name": "Epic", "color": Color(0.72, 0.4, 1.0), "mult": 1.25, "mods": 3, "weight": 4.2},
	{"name": "Legendary", "color": Color(1.0, 0.6, 0.15), "mult": 1.36, "mods": 3, "weight": 0.8},
]

## Random modifiers: id -> [label format, min, max]. Values are percents
## except where the label says otherwise.
const MODS := {
	"atk": ["+%d%% damage", 4.0, 12.0],
	"crit": ["+%d%% crit chance", 3.0, 10.0],
	"crit_dmg": ["+%d%% crit damage", 15.0, 45.0],
	"lifesteal": ["Heal %d%% of damage dealt", 2.0, 5.0],
	"burn": ["%d%% chance to set foes burning", 8.0, 22.0],
	"frost": ["%d%% chance to chill foes", 10.0, 25.0],
	"poise": ["+%d%% stagger damage", 15.0, 40.0],
	"stamina": ["+%d%% stamina recovery", 8.0, 20.0],
	"mana": ["Restore %d MP on kill", 2.0, 6.0],
}

const POWERS := {
	"frostwake": {"name": "Frostwake", "desc": "Dodging leaves a burst of frost that chills foes around you."},
	"bloodthirst": {"name": "Bloodthirst", "desc": "Kills restore a stamina pip and 5% of your health."},
	"executioner": {"name": "Executioner", "desc": "Double damage to broken (staggered) foes."},
	"echo": {"name": "Echo Edge", "desc": "Combo finishers strike a second time."},
}

const PREFIX := {
	"atk": "Keen", "crit": "Deadly", "crit_dmg": "Cruel", "lifesteal": "Thirsting",
	"burn": "Smouldering", "frost": "Rimed", "poise": "Crushing", "stamina": "Tireless",
	"mana": "Mystic",
}
const LEGEND_NAMES := {
	"daggers": ["Whisper and Hush", "The Last Breath"],
	"sword": ["Dawnbringer", "Oathkeeper"],
	"greatsword": ["Kingsfall", "The Long Night"],
	"greataxe": ["Gravemaker", "Widow's Reach"],
	"bow": ["Skylark", "The Long Silence"],
}

static var _uid_counter := 0

static func type_info(t: String) -> Dictionary:
	return TYPES.get(t, TYPES["daggers"])

## True for weapons that shoot instead of swing.
static func is_ranged(t: String) -> bool:
	return bool(type_info(t).get("ranged", false))

static func rarity_info(r: int) -> Dictionary:
	return RARITIES[clampi(r, 0, RARITIES.size() - 1)]

static func rarity_color(r: int) -> Color:
	return rarity_info(r)["color"]

## Attack a weapon adds on top of the hero's own attack.
static func weapon_atk(w: Dictionary) -> float:
	if w.is_empty():
		return 0.0
	var t := type_info(String(w.get("type", "daggers")))
	var base := 3.0 + 1.15 * float(int(w.get("ilvl", 1)))
	return base * float(t["atk_mult"]) * float(rarity_info(int(w.get("rarity", 0)))["mult"])

## Sum of a modifier across a weapon (0 when absent).
static func mod_value(w: Dictionary, id: String) -> float:
	var total := 0.0
	for m in w.get("mods", []):
		if String(m[0]) == id:
			total += float(m[1])
	return total

## Unique weapon ids: milliseconds since 1970, never repeating within a
## session. (They used to wrap every 11.6 days and restart their counter
## each session, so a new weapon could share an old one's id.)
static func next_uid() -> int:
	_uid_counter = maxi(_uid_counter + 1, int(Time.get_unix_time_from_system() * 1000.0))
	return _uid_counter

## The hero's starting knives.
static func starter() -> Dictionary:
	var w := {"uid": next_uid(), "type": "daggers", "rarity": COMMON, "ilvl": 1,
		"mods": [], "power": ""}
	w["name"] = "Rusty Knives"
	return w

## A plain weapon of a type: what the blacksmith sells.
static func make(type_id: String, ilvl: int, rarity := COMMON, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var w := {"uid": next_uid(), "type": type_id, "rarity": rarity, "ilvl": maxi(1, ilvl),
		"mods": [], "power": ""}
	roll_mods(w, rng)
	if rarity == LEGENDARY:
		var keys := POWERS.keys()
		w["power"] = String(keys[rng.randi() % keys.size()])
	w["name"] = _make_name(w, rng)
	return w

## A random drop. `luck` shifts the rarity roll (elites and bosses).
## `floor_rarity` is the lowest tier it can roll.
static func roll_drop(ilvl: int, luck := 0.0, floor_rarity := COMMON, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var t: String = TYPE_ORDER[rng.randi() % TYPE_ORDER.size()]
	return make(t, ilvl, roll_rarity(luck, floor_rarity, rng), rng)

static func roll_rarity(luck: float, floor_rarity: int, rng: RandomNumberGenerator) -> int:
	var weights: Array = []
	var total := 0.0
	for i in RARITIES.size():
		var w := float(RARITIES[i]["weight"])
		if i < floor_rarity:
			w = 0.0
		elif i >= RARE:
			w *= 1.0 + luck * float(i)
		weights.append(w)
		total += w
	var r := rng.randf() * total
	for i in weights.size():
		r -= float(weights[i])
		if r <= 0.0:
			return i
	return floor_rarity

## (Re)roll the random modifiers for the weapon's rarity. Distinct mods,
## values scaled a little by item level.
static func roll_mods(w: Dictionary, rng: RandomNumberGenerator) -> void:
	var count := int(rarity_info(int(w["rarity"]))["mods"])
	var pool := MODS.keys()
	var mods: Array = []
	var lvl_bonus := 1.0 + clampf(float(int(w["ilvl"])) / 40.0, 0.0, 0.5)
	for i in count:
		if pool.is_empty():
			break
		var id: String = pool[rng.randi() % pool.size()]
		pool.erase(id)
		var spec: Array = MODS[id]
		var v := rng.randf_range(float(spec[1]), float(spec[2]))
		if id != "mana":
			v *= lvl_bonus
		mods.append([id, float(round(v))])
	w["mods"] = mods

static func _make_name(w: Dictionary, rng: RandomNumberGenerator) -> String:
	var t := String(w["type"])
	var base := String(type_info(t)["name"])
	if int(w["rarity"]) == LEGENDARY:
		var names: Array = LEGEND_NAMES.get(t, [base])
		return String(names[rng.randi() % names.size()])
	var mods: Array = w.get("mods", [])
	if mods.is_empty():
		return base
	return "%s %s" % [String(PREFIX.get(String(mods[0][0]), "Fine")), base]

## One line per stat, for tooltips and the ARMS tab.
static func describe(w: Dictionary) -> Array:
	var lines: Array = []
	if w.is_empty():
		return lines
	var t := type_info(String(w["type"]))
	lines.append("+%d ATK   ·   item level %d" % [int(round(weapon_atk(w))), int(w["ilvl"])])
	for m in w.get("mods", []):
		var spec: Array = MODS.get(String(m[0]), ["%d", 0, 0])
		lines.append(String(spec[0]) % int(m[1]))
	if String(w.get("power", "")) != "":
		var p: Dictionary = POWERS.get(String(w["power"]), {})
		lines.append("%s: %s" % [String(p.get("name", "")), String(p.get("desc", ""))])
	lines.append(String(t["desc"]))
	return lines

## Gold for scrapping a weapon.
static func scrap_value(w: Dictionary) -> int:
	return int(round((8.0 + 3.0 * float(int(w.get("ilvl", 1)))) * (1.0 + 1.6 * float(int(w.get("rarity", 0))))))

## Blacksmith price for a fresh common weapon at an item level.
static func shop_price(ilvl: int) -> int:
	return 60 + 28 * maxi(1, ilvl)

## Blacksmith fee to reroll a weapon's modifiers.
static func reforge_price(w: Dictionary) -> int:
	return 40 + int(round(18.0 * float(int(w.get("ilvl", 1))) * (1.0 + float(int(w.get("rarity", 0))))))

## A weapon from an old save's 60-tier ladder: the same attack, give or
## take, as a sword of a matching rarity.
static func from_legacy_level(level: int) -> Dictionary:
	if level <= 0:
		return starter()
	var rarity := clampi((level - 1) / 12, COMMON, LEGENDARY - 1)
	# Legacy bonus was 0.5 ATK per tier; solve weapon_atk for the item level.
	var mult: float = float(rarity_info(rarity)["mult"])
	var ilvl := maxi(1, int(round((0.5 * float(level) / mult - 3.0) / 1.15)))
	var rng := RandomNumberGenerator.new()
	rng.seed = level
	return make("sword", ilvl, rarity, rng)
