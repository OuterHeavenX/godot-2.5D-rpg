class_name FoeCore
extends RefCounted
## The combat systems every foe shares, whichever base class it comes from
## (Skeleton for rigged foes, Monster for procedural ones):
##
## - Poise and stagger. Blows wear poise down; at zero the foe is BROKEN:
##   it drops what it was doing, reels for a couple of seconds and takes
##   extra damage. Heavy attacks and big weapons break faster.
## - Knockback, burning, and the on-hit procs a weapon can carry.
## - Elite affixes (Burning, Vampiric, Frozen, Swift, Shielded).
## - A special attack per breed (lunge, slam, bolt) with a telegraph on
##   the ground, and the telegraph under ordinary wind-ups.
## - Weapon drops when the foe dies.
##
## The foe owns one of these as `core` and calls tick(), process_moves()
## and on_hit() from its own loop; see Skeleton and Monster.

const BROKEN_DAMAGE_MULT := 1.5
const POISE_REGEN_DELAY := 2.5
const POISE_REGEN_RATE := 0.25 # of max per second
const KNOCK_DECAY := 22.0
const WEAPON_DROP_CHANCE := 0.07

const AFFIXES := {
	"burning": {"name": "Burning", "color": Color(1.0, 0.45, 0.12)},
	"vampiric": {"name": "Vampiric", "color": Color(0.85, 0.1, 0.25)},
	"frozen": {"name": "Frozen", "color": Color(0.45, 0.85, 1.0)},
	"swift": {"name": "Swift", "color": Color(0.85, 1.0, 0.4)},
	"shielded": {"name": "Shielded", "color": Color(1.0, 0.85, 0.35)},
}

var foe: CharacterBody3D

# Poise / stagger.
var max_poise := 3.5
var poise := 3.5
var stagger_time := 2.2
var stagger_timer := 0.0
var times_broken := 0
var _poise_idle := 0.0
var _broken_label: Label3D

# Motion and damage over time.
var knock := Vector3.ZERO
var knock_resist := 0.0
## The most a weapon's burn proc can do per second to a boss or an elite.
const BURN_DPS_CAP := 8.0
var _burn_timer := 0.0
var _burn_dps := 0.0
var _burn_tick := 0.0

# Elite.
var affix := ""
var shield_up := false
var _aura: Node3D
var _elite_applied := false

# Special attack.
var special := ""
var special_color := Color(0.6, 0.4, 1.0)
var special_cooldown := 7.0
var _special_cd := 3.0
var _sp_phase := ""
var _sp_timer := 0.0
var _sp_dir := Vector3.ZERO
var _sp_hit := false
var _sp_from := Vector3.ZERO
var _telegraph: Telegraph

func _init(owner: CharacterBody3D) -> void:
	foe = owner

## Called at the end of the foe's _ready, once its own stats are set.
func setup() -> void:
	special = String(foe.get("special_move")) if foe.get("special_move") != null else ""
	if foe.get("special_tint") is Color:
		special_color = foe.get("special_tint")
	var boss := _is_boss()
	if boss:
		max_poise = 16.0
		stagger_time = 3.0
		knock_resist = 0.85
		special_cooldown = 9.0
	poise = max_poise
	_special_cd = randf_range(2.0, special_cooldown)
	if not foe.died.is_connected(_on_died):
		foe.died.connect(_on_died)

func _is_boss() -> bool:
	return foe.is_in_group("boss") or foe.get("boss_id") != null or foe.get("boss_name") != null

func is_broken() -> bool:
	return stagger_timer > 0.0

func poise_frac() -> float:
	return clampf(poise / maxf(0.01, max_poise), 0.0, 1.0)

# ---------------------------------------------------------------- per frame

## Timers that run whatever the foe is doing.
func tick(delta: float) -> void:
	if knock.length_squared() > 0.01:
		foe.move_and_collide(Vector3(knock.x, 0.0, knock.z) * delta)
		knock = knock.move_toward(Vector3.ZERO, KNOCK_DECAY * delta)
	_special_cd = maxf(0.0, _special_cd - delta)
	if not is_broken():
		_poise_idle += delta
		if _poise_idle > POISE_REGEN_DELAY and poise < max_poise:
			poise = minf(max_poise, poise + max_poise * POISE_REGEN_RATE * delta)
	if _burn_timer > 0.0:
		_burn_timer -= delta
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = 0.5
			foe.take_damage(_burn_dps * 0.5, foe.global_position, {"dot": true, "poise": 0.0, "color": Color(1.0, 0.55, 0.15)})
	if _aura != null and is_instance_valid(_aura):
		_aura.rotation.y += delta * 1.5

## Stagger and special attacks take over the foe's movement while they
## run. Returns true when they did, so the foe skips its own state machine.
func process_moves(delta: float, victim: Node3D, dist: float) -> bool:
	if bool(foe.get("dead")):
		return false
	if is_broken():
		stagger_timer -= delta
		foe.velocity.x = move_toward(foe.velocity.x, 0.0, 20.0 * delta)
		foe.velocity.z = move_toward(foe.velocity.z, 0.0, 20.0 * delta)
		if _broken_label != null:
			_broken_label.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.012)
		if stagger_timer <= 0.0:
			_end_stagger()
		return true
	if _sp_phase != "":
		_run_special(delta, victim)
		return true
	var state := String(foe.get("_state"))
	if special != "" and _special_cd <= 0.0 and state == "chase" and victim != null:
		if _special_in_range(dist):
			_begin_special(victim)
			return true
	return false

# ---------------------------------------------------------------- damage

## Scale an incoming blow (broken bonus, elite shield). Returns the amount.
func modify_incoming(amount: float, info: Dictionary) -> float:
	# Burns tick on regardless; only real blows find the opening.
	if is_broken() and not bool(info.get("dot", false)):
		amount *= BROKEN_DAMAGE_MULT
		amount *= float(info.get("broken_mult", 1.0))
	if shield_up and not bool(info.get("dot", false)):
		amount *= 0.4
	return amount

## After the hp change: poise, knockback, procs, flash.
func on_hit(from_pos: Vector3, info: Dictionary) -> void:
	if bool(info.get("dot", false)):
		return
	var away := foe.global_position - from_pos
	away.y = 0.0
	var kb := float(info.get("knockback", 0.0)) * (1.0 - knock_resist)
	if kb > 0.0 and away.length() > 0.01:
		knock += away.normalized() * kb
	if randf() * 100.0 < float(info.get("burn", 0.0)):
		# A share of the foe's health, but a boss or an elite is not
		# meant to melt to one lucky proc.
		var burn_dps := float(foe.get("max_hp")) * 0.03
		if _is_boss() or affix != "":
			burn_dps = minf(burn_dps, BURN_DPS_CAP)
		ignite(4.0, maxf(3.0, burn_dps))
	if randf() * 100.0 < float(info.get("frost", 0.0)) and foe.has_method("apply_slow"):
		foe.apply_slow(3.0)
		HitEffects.burst(foe.get_tree().current_scene, foe.global_position + Vector3(0, 1.0, 0), Color(0.5, 0.85, 1.0))
	var p := float(info.get("poise", 0.5))
	if p > 0.0 and not is_broken():
		_poise_idle = 0.0
		poise -= p
		if poise <= 0.0:
			break_poise()

func ignite(seconds: float, dps: float) -> void:
	_burn_timer = maxf(_burn_timer, seconds)
	_burn_dps = maxf(_burn_dps, dps)
	_burn_tick = minf(_burn_tick, 0.25)

## Knock the foe off its feet.
func break_poise() -> void:
	poise = 0.0
	times_broken += 1
	stagger_timer = stagger_time
	cancel_special()
	if foe.has_method("cancel_windup"):
		foe.cancel_windup()
	foe.set("_state", "stagger")
	var scene := foe.get_tree().current_scene
	var top := foe.global_position + Vector3(0, 2.4 * foe.scale.y, 0)
	HitEffects.callout(scene, top + Vector3(0, 0.4, 0), "BROKEN", Color(1.0, 0.85, 0.25), 80)
	HitEffects.shockwave(scene, foe.global_position, 2.2, Color(1.0, 0.85, 0.3))
	HitEffects.shake(foe.get_tree(), 0.25)
	AudioMan.play("bone_die", 1.4, -2.0)
	if shield_up:
		shield_up = false
		HitEffects.burst(scene, foe.global_position + Vector3(0, 1.2, 0), AFFIXES["shielded"]["color"])
		HitEffects.callout(scene, top, "SHIELD SHATTERED", AFFIXES["shielded"]["color"], 56)
	if _broken_label == null:
		_broken_label = Label3D.new()
		_broken_label.text = "* BROKEN *"
		_broken_label.font_size = 40
		# Same size on screen however near the camera is.
		_broken_label.fixed_size = true
		_broken_label.pixel_size = 0.0007
		_broken_label.modulate = Color(1.0, 0.85, 0.25)
		_broken_label.outline_size = 8
		_broken_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_broken_label.no_depth_test = true
		foe.add_child(_broken_label)
		_broken_label.position = Vector3(0, 2.15, 0)
	_broken_label.visible = true
	var anim_hit: Variant = foe.get("anim_hit")
	if anim_hit != null and foe.has_method("_play"):
		foe.call("_play", String(anim_hit))

func _end_stagger() -> void:
	stagger_timer = 0.0
	poise = max_poise
	_poise_idle = 0.0
	if _broken_label != null:
		_broken_label.visible = false
	if not bool(foe.get("dead")):
		foe.set("_state", "chase")

## A boss resetting after the hero falls: back on its feet, guard up,
## no special half-cast, no fire still eating at it.
func reset_fight() -> void:
	stagger_timer = 0.0
	poise = max_poise
	_poise_idle = 0.0
	if _broken_label != null:
		_broken_label.visible = false
	cancel_special()
	clear_telegraph()
	_burn_timer = 0.0
	_burn_dps = 0.0
	knock = Vector3.ZERO

# ---------------------------------------------------------------- telegraphs

## The ground marker under an ordinary wind-up.
func telegraph_windup(seconds: float) -> void:
	clear_telegraph()
	var shape := String(foe.get("windup_shape")) if foe.get("windup_shape") != null else "cone"
	var reach := float(foe.get("attack_range")) * float(foe.get("hit_reach") if foe.get("hit_reach") != null else 1.4)
	if shape == "circle":
		var r: Variant = foe.get("_slam_radius")
		reach = float(r) if r != null else reach
	_telegraph = Telegraph.spawn(foe.get_tree().current_scene, foe.global_position, shape,
		reach, seconds, {"arc": 110.0})
	_telegraph.set_yaw(_yaw())

func clear_telegraph() -> void:
	if _telegraph != null and is_instance_valid(_telegraph):
		_telegraph.finish()
	_telegraph = null

## Keep the marker under a foe that turns or drifts during its wind-up.
func follow_telegraph() -> void:
	if _telegraph != null and is_instance_valid(_telegraph):
		var p := foe.global_position
		_telegraph.global_position = Vector3(p.x, p.y + 0.06, p.z)
		_telegraph.set_yaw(_yaw())

func _yaw() -> float:
	if foe.has_method("facing_yaw"):
		return float(foe.call("facing_yaw"))
	return 0.0

# ---------------------------------------------------------------- specials

func _special_in_range(d: float) -> bool:
	match special:
		"lunge":
			return d > 3.2 and d < 7.5
		"slam":
			return d < 2.6
		"bolt":
			return d > 4.0 and d < 13.0
	return false

func _begin_special(victim: Node3D) -> void:
	foe.set("_state", "special")
	_sp_hit = false
	_sp_dir = victim.global_position - foe.global_position
	_sp_dir.y = 0.0
	_sp_dir = _sp_dir.normalized() if _sp_dir.length() > 0.01 else Vector3.FORWARD
	var scene := foe.get_tree().current_scene
	var warn: Variant = foe.get("_warn_label")
	if warn is Label3D:
		(warn as Label3D).visible = true
	match special:
		"lunge":
			_sp_phase = "windup"
			_sp_timer = 0.65
			clear_telegraph()
			_telegraph = Telegraph.spawn(scene, foe.global_position, "line", 6.0, _sp_timer, {"width": 1.5})
			_telegraph.set_yaw(atan2(_sp_dir.x, _sp_dir.z))
		"slam":
			_sp_phase = "windup"
			_sp_timer = 0.95
			clear_telegraph()
			_telegraph = Telegraph.spawn(scene, foe.global_position, "circle", 3.0 * maxf(1.0, foe.scale.x * 0.8), _sp_timer)
		"bolt":
			_sp_phase = "windup"
			_sp_timer = 0.6
			HitEffects.burst(scene, foe.global_position + Vector3(0, 1.6, 0), special_color)
	AudioMan.play("swing", 0.6, -4.0)

func _run_special(delta: float, victim: Node3D) -> void:
	_sp_timer -= delta
	var scene := foe.get_tree().current_scene
	match _sp_phase:
		"windup":
			foe.velocity.x = move_toward(foe.velocity.x, 0.0, 20.0 * delta)
			foe.velocity.z = move_toward(foe.velocity.z, 0.0, 20.0 * delta)
			if special == "bolt" and victim != null:
				var to := victim.global_position - foe.global_position
				to.y = 0.0
				if to.length() > 0.01:
					_sp_dir = to.normalized()
			_face(_sp_dir, delta)
			if _sp_timer <= 0.0:
				_act(scene)
		"act":
			if special == "lunge":
				var spd := 12.0
				foe.velocity.x = _sp_dir.x * spd
				foe.velocity.z = _sp_dir.z * spd
				if not _sp_hit:
					for v in _victims():
						var d := Vector2(v.global_position.x - foe.global_position.x,
							v.global_position.z - foe.global_position.z).length()
						if d < 1.4:
							_sp_hit = true
							_strike(v, 1.35)
							break
			if _sp_timer <= 0.0:
				_sp_phase = "recover"
				_sp_timer = 0.55
				foe.velocity.x = 0.0
				foe.velocity.z = 0.0
		"recover":
			foe.velocity.x = move_toward(foe.velocity.x, 0.0, 30.0 * delta)
			foe.velocity.z = move_toward(foe.velocity.z, 0.0, 30.0 * delta)
			if _sp_timer <= 0.0:
				_finish_special()

func _act(scene: Node) -> void:
	var warn: Variant = foe.get("_warn_label")
	if warn is Label3D:
		(warn as Label3D).visible = false
	clear_telegraph()
	_sp_phase = "act"
	var anim_attack: Variant = foe.get("anim_attack")
	if anim_attack != null and foe.has_method("_play"):
		foe.call("_play", String(anim_attack))
	if foe.has_method("_on_attack_start"):
		foe.call("_on_attack_start")
	match special:
		"lunge":
			_sp_timer = 0.48
			AudioMan.play("dodge", 0.7, -2.0)
		"slam":
			_sp_timer = 0.1
			var r := 3.0 * maxf(1.0, foe.scale.x * 0.8)
			HitEffects.shockwave(scene, foe.global_position, r, Color(1.0, 0.35, 0.2))
			HitEffects.burst(scene, foe.global_position + Vector3(0, 0.3, 0), Color(0.8, 0.6, 0.4))
			AudioMan.play("hit", 0.6, -1.0)
			for v in _victims():
				var d := Vector2(v.global_position.x - foe.global_position.x,
					v.global_position.z - foe.global_position.z).length()
				if d < r + 0.3:
					_strike(v, 1.25)
			var player := foe.get_tree().get_first_node_in_group("player") as Node3D
			if player != null and player.global_position.distance_to(foe.global_position) < 12.0:
				HitEffects.shake(foe.get_tree(), 0.35 if _is_boss() else 0.2)
		"bolt":
			_sp_timer = 0.1
			var dmg := float(foe.get("attack_damage")) * 1.1
			var bolt := IceShard.create(foe.global_position, _sp_dir, dmg, 0.0, special_color, 12.0, 1.2)
			if affix == "frozen":
				bolt.chill_duration = 2.0
			scene.add_child(bolt)
			AudioMan.play("cast", 0.8, -4.0)

func _finish_special() -> void:
	_sp_phase = ""
	_special_cd = special_cooldown * randf_range(0.8, 1.25)
	if not bool(foe.get("dead")) and String(foe.get("_state")) == "special":
		foe.set("_state", "chase")

func cancel_special() -> void:
	if _sp_phase == "":
		clear_telegraph()
		return
	_sp_phase = ""
	clear_telegraph()
	_special_cd = special_cooldown * 0.5
	var warn: Variant = foe.get("_warn_label")
	if warn is Label3D:
		(warn as Label3D).visible = false

func is_in_special() -> bool:
	return _sp_phase != ""

## True in the instant before a blow lands (for perfect dodges).
func special_about_to_land() -> bool:
	return _sp_phase == "windup" and _sp_timer < 0.25 or _sp_phase == "act" and special == "lunge"

func _strike(target: Node3D, mult: float) -> void:
	if not target.has_method("take_damage"):
		return
	var dmg := float(foe.get("attack_damage")) * mult
	target.take_damage(dmg, foe.global_position)
	on_dealt_hit(target, dmg)

func _face(dir: Vector3, delta: float) -> void:
	if foe.has_method("_face"):
		foe.call("_face", dir, delta)

func _victims() -> Array:
	var out: Array = []
	var player := foe.get_tree().get_first_node_in_group("player")
	if player != null and not bool(player.get("dead")):
		out.append(player)
	for c in foe.get_tree().get_nodes_in_group("companions"):
		if not bool(c.get("knocked_out")):
			out.append(c)
	return out

# ---------------------------------------------------------------- elites

## Turn the foe into an elite with an affix. Safe to call once.
func make_elite(p_affix: String) -> void:
	if not AFFIXES.has(p_affix) or affix != "":
		return
	affix = p_affix
	apply_elite_stats()
	var info: Dictionary = AFFIXES[affix]
	var col: Color = info["color"]
	foe.scale *= 1.18
	foe.add_to_group("elite")
	# Aura: a ring at the feet and a coloured light.
	_aura = Node3D.new()
	foe.add_child(_aura)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.75
	torus.outer_radius = 0.9
	torus.rings = 20
	torus.ring_segments = 4
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.75)
	ring.material_override = mat
	ring.scale = Vector3(1.0, 0.2, 1.0)
	ring.position.y = 0.08
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aura.add_child(ring)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.4
	light.omni_range = 4.0
	light.shadow_enabled = false
	light.position.y = 1.2
	_aura.add_child(light)
	var plate := Label3D.new()
	var breed := String(foe.get("display_name")) if foe.get("display_name") != null else "Foe"
	plate.text = "%s %s" % [String(info["name"]), breed]
	plate.font_size = 34
	plate.fixed_size = true
	plate.pixel_size = 0.0006
	plate.modulate = col
	plate.outline_size = 8
	plate.outline_modulate = Color(0, 0, 0, 0.9)
	plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plate.position = Vector3(0, 2.6, 0)
	plate.visibility_range_end = 26.0
	foe.add_child(plate)
	if affix == "shielded":
		shield_up = true

## The elite multipliers on top of the foe's (level-scaled) stats. Also
## re-run after scale_to_level resets them.
func apply_elite_stats() -> void:
	if affix == "":
		return
	foe.set("max_hp", float(foe.get("max_hp")) * 2.2)
	foe.set("hp", float(foe.get("max_hp")))
	foe.set("attack_damage", float(foe.get("attack_damage")) * 1.3)
	foe.set("xp_reward", int(foe.get("xp_reward")) * 3)
	foe.set("gold_min", int(foe.get("gold_min")) * 3)
	foe.set("gold_max", int(foe.get("gold_max")) * 3)
	# chase_speed is rebuilt by every scale_to_level, so the swift pace is
	# re-applied each time; the rest is only ever set once.
	if affix == "swift":
		foe.set("chase_speed", float(foe.get("chase_speed")) * 1.4)
	if not _elite_applied:
		max_poise *= 1.6
		poise = max_poise
		if affix == "swift":
			foe.set("windup_time", float(foe.get("windup_time")) * 0.8)
			foe.set("attack_cooldown", float(foe.get("attack_cooldown")) * 0.75)
	_elite_applied = true

## Elite on-hit effects, called whenever this foe lands a blow.
func on_dealt_hit(target: Node3D, dmg: float) -> void:
	if not is_instance_valid(target) or bool(target.get("dead")):
		return
	# A blow that passed through a dodge carries no affix with it.
	if target.has_method("is_invulnerable") and bool(target.call("is_invulnerable")):
		return
	match affix:
		"burning":
			if target.has_method("apply_burn"):
				target.apply_burn(3.0, maxf(2.0, dmg * 0.12))
		"frozen":
			if target.has_method("apply_chill"):
				target.apply_chill(2.5)
		"vampiric":
			var hp := float(foe.get("hp"))
			var mx := float(foe.get("max_hp"))
			if hp < mx:
				foe.set("hp", minf(mx, hp + dmg * 0.5))
				HitEffects.damage_number(foe.get_tree().current_scene,
					foe.global_position + Vector3(0, 2.0, 0), "+%d" % int(dmg * 0.5), Color(0.9, 0.2, 0.3))

# ---------------------------------------------------------------- death

func _on_died(_who: Variant = null) -> void:
	clear_telegraph()
	cancel_special()
	if _broken_label != null:
		_broken_label.visible = false
	_burn_timer = 0.0
	var scene := foe.get_tree().current_scene if foe.is_inside_tree() else null
	if scene == null:
		return
	var player := foe.get_tree().get_first_node_in_group("player")
	var lvl := int(player.get("level")) if player != null else 1
	var drops: Array = []
	if _is_boss():
		drops.append(WeaponDB.roll_drop(lvl + 2, 1.0, WeaponDB.EPIC))
		drops.append(WeaponDB.roll_drop(lvl + 1, 0.6, WeaponDB.RARE))
	elif affix != "":
		drops.append(WeaponDB.roll_drop(lvl + 1, 0.5, WeaponDB.RARE))
	elif randf() < WEAPON_DROP_CHANCE:
		drops.append(WeaponDB.roll_drop(lvl))
	for i in drops.size():
		var d := WeaponDrop.create(drops[i])
		scene.add_child(d)
		d.global_position = foe.global_position + Vector3(randf_range(-1.0, 1.0), 0.1, 0.8 + float(i) * 0.9)
	if player != null and player.has_method("on_foe_slain_by_weapon"):
		player.on_foe_slain_by_weapon()
