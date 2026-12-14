class_name Companion
extends CharacterBody3D
## A recruited party companion with a mind of their own.
##
## They grow with the hero (their level is the hero's level), wear armour,
## heal up between fights and get back up quickly once a fight is over.
## Out of combat they keep a loose distance and drift about rather than
## copying every step; in combat each one plays a role:
##   melee (Bram)  - wades in, circles the foe, and cleaves everything close.
##   tank  (Ilsa)  - pulls foes off the hero with a taunt and braces behind
##                   her shield.
##   ranged (Mira) - keeps her distance, shoots what threatens the hero,
##                   mends whoever is hurt worst and blasts back anything
##                   that gets in her face.
## All of them step out of a foe's telegraphed swing.

var companion_id := ""
var info := {}
var hp := 70.0
var max_hp := 70.0
var damage := 12.0
var level := 1
var knocked_out := false
## Foes ask anything they hit whether it is "dead"; for a companion that
## means knocked out.
var dead: bool:
	get:
		return knocked_out

var _role := "melee"
var _move_speed := 4.0
var _base_hp := 70.0
var _base_damage := 12.0
var _armor := 0.25
var _gear := 0
var _stance := "follow"
var _hold_pos := Vector3.ZERO
var _bubble: Label3D = null
var _bubble_timer := 0.0
var _attack_range := 2.2
var _attack_cd := 0.0
var _heal_cd := 0.0
var _skill_cd := 4.0
var _guard_timer := 0.0
var _ko_timer := 0.0
var _calm_timer := 0.0
var _target: Node3D = null
var _model: Node3D = null
var _anim: AnimationPlayer = null
var _nameplate: Label3D = null
var _level_check := 0.0

func setup(cid: String, data: Dictionary) -> void:
	companion_id = cid
	info = data
	_role = String(data.get("role", "melee"))
	_base_hp = float(data.get("hp", 70.0))
	_base_damage = float(data.get("damage", 12.0))
	_armor = float(data.get("armor", 0.25))
	_move_speed = float(data.get("move_speed", 4.0))
	_attack_range = float(data.get("attack_range", 2.2))
	_recalc_stats()
	hp = max_hp

func _ready() -> void:
	add_to_group("companions")
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.6
	cs.shape = cap
	cs.position = Vector3(0, 0.8, 0)
	add_child(cs)
	_build_model()
	_build_nameplate()
	_slot_side = -1.0 if PartyMan.active.find(companion_id) % 2 == 0 else 1.0
	sync_level()
	hp = max_hp

func _build_model() -> void:
	var path := "res://src/npc/%s.glb" % String(info.get("kaykit", "Rogue"))
	var packed: PackedScene = load(path)
	if packed == null:
		return
	_model = packed.instantiate() as Node3D
	add_child(_model)
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_play("Idle")

## Forge gear: +2 damage and +10% HP per level (keeps the HP fraction).
func apply_gear(gear_level: int) -> void:
	_gear = gear_level
	_recalc_stats()

## A companion is always as seasoned as the hero they walk with: their
## level follows the hero's and their health and blows grow with it, the
## same way the foes they face grow tier by tier.
func sync_level() -> void:
	var p := _player()
	var want := int(p.get("level")) if p != null and p.get("level") != null else 1
	if want != level:
		level = maxi(1, want)
		_recalc_stats()

func _recalc_stats() -> void:
	var frac := hp / maxf(max_hp, 1.0)
	var lv := float(maxi(level, 1) - 1)
	max_hp = _base_hp * (1.0 + 0.14 * lv) * (1.0 + 0.1 * _gear)
	damage = _base_damage * (1.0 + 0.10 * lv) + 2.0 * _gear
	hp = clampf(max_hp * frac, 0.0, max_hp)
	if knocked_out:
		hp = 0.0

## follow: trail the hero. stay: hold this spot, fight only what comes
## close. attack: range far ahead and take the hero's nearest foe.
func set_stance(stance: String) -> void:
	_stance = stance
	if stance == "stay":
		_hold_pos = global_position
	_target = null

## Make wherever the companion is standing the spot they hold. Called
## after a teleport, so a STAY order does not point back across the map.
func hold_here() -> void:
	_hold_pos = global_position

func get_stance() -> String:
	return _stance

## A line of banter in a bubble over the head for a few seconds.
func say(text: String) -> void:
	if _bubble == null:
		_bubble = Label3D.new()
		_bubble.font_size = 30
		_bubble.pixel_size = 0.004
		_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_bubble.no_depth_test = true
		_bubble.modulate = Color(1.0, 0.97, 0.85)
		_bubble.outline_size = 8
		_bubble.outline_modulate = Color(0.05, 0.05, 0.1, 0.95)
		_bubble.position = Vector3(0, 2.7, 0)
		_bubble.width = 260.0
		_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(_bubble)
	_bubble.text = text
	_bubble.visible = true
	_bubble_timer = 4.5
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("toast"):
		hud.toast("%s: %s" % [String(info.get("name", "Ally")), text])

func _build_nameplate() -> void:
	_nameplate = Label3D.new()
	_nameplate.text = String(info.get("name", "Ally"))
	_nameplate.font_size = 32
	_nameplate.pixel_size = 0.004
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.no_depth_test = true
	_nameplate.modulate = Color(0.6, 1.0, 0.7)
	_nameplate.outline_size = 8
	_nameplate.outline_modulate = Color(0, 0, 0, 0.9)
	_nameplate.position = Vector3(0, 2.2, 0)
	add_child(_nameplate)

# KayKit Adventurers clip names, in order of preference.
const WALK_CLIPS := ["Walking_A", "Walk"]
const RUN_CLIPS := ["Running_A", "Running_B", "Walking_A", "Walk"]
const MELEE_CLIPS := ["1H_Melee_Attack_Slice_Horizontal", "2H_Melee_Attack_Chop", "Attack"]
const SPIN_CLIPS := ["2H_Melee_Attack_Spin", "1H_Melee_Attack_Slice_Diagonal", "2H_Melee_Attack_Chop"]
const CAST_CLIPS := ["Spellcast_Shoot", "Spellcasting", "1H_Melee_Attack_Slice_Horizontal"]
const BLOCK_CLIPS := ["Block", "Blocking", "Idle"]
const CHEER_CLIPS := ["Cheer", "Idle"]
const LOOK_CLIPS := ["Idle_B", "Idle"]
const CATCH_UP_DISTANCE := 22.0
## Out of a fight they stay this close to the hero, but no closer than
## COMFORT: inside that ring they do their own thing.
const LEASH := 6.5
const COMFORT := 2.4
const KO_TIME := 14.0
const KO_TIME_CALM := 3.0

var _stuck_timer := 0.0
var _flash_timer := 0.0
var _slot_side := -1.0
var _hero_dir := Vector3(0, 0, 1)
var _idle_timer := 2.0
var _wander_to := Vector3.INF
var _dodge_timer := 0.0
var _dodge_dir := Vector3.ZERO
var _orbit := 1.0
var _orbit_timer := 0.0
var _foe_cache: Array = []
var _trail: Array = []
var _foe_cache_t := 0.0

func _play(clip: StringName) -> void:
	if _anim != null and _anim.has_animation(clip):
		if _anim.current_animation != clip:
			_anim.play(clip)

## Play the first clip the rig actually has.
func _play_first(clips: Array) -> void:
	if _anim == null:
		return
	for c in clips:
		if _anim.has_animation(c):
			_play(c)
			return
	_play("Idle")

func _physics_process(delta: float) -> void:
	_level_check -= delta
	_foe_cache_t -= delta
	if _level_check <= 0.0:
		_level_check = 1.0
		sync_level()
	if knocked_out:
		_ko_timer -= delta
		# Once the fight is over they shake it off and get straight up.
		if not _foe_within(global_position, 14.0):
			_ko_timer = minf(_ko_timer, KO_TIME_CALM)
		if _ko_timer <= 0.0:
			_revive()
		return
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_heal_cd = maxf(0.0, _heal_cd - delta)
	_skill_cd = maxf(0.0, _skill_cd - delta)
	_guard_timer = maxf(0.0, _guard_timer - delta)
	_flash_timer = maxf(0.0, _flash_timer - delta)
	if _bubble_timer > 0.0:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0 and _bubble != null:
			_bubble.visible = false
	if _nameplate != null and _flash_timer <= 0.0:
		_nameplate.modulate = Color(0.6, 1.0, 0.7)
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	else:
		velocity.y = 0.0
	_track_hero(delta)
	_try_heal()
	_update_target()
	if _target != null:
		_calm_timer = 0.0
	else:
		_calm_timer += delta
		# Catch their breath between fights.
		if _calm_timer > 3.0 and hp < max_hp:
			hp = minf(max_hp, hp + max_hp * 0.06 * delta)
	if _dodge_timer > 0.0:
		_dodge_timer -= delta
		velocity.x = _dodge_dir.x * 7.0
		velocity.z = _dodge_dir.z * 7.0
		_play_first(RUN_CLIPS)
	elif _target != null:
		_combat(delta)
	else:
		_follow(delta)
	move_and_slide()

## Which way the hero is travelling, smoothed over a second or so. The
## follow spot hangs off this rather than off the hero's facing, so a
## spin on the spot (or every swing of a sword) does not drag the whole
## party round with it.
func _track_hero(delta: float) -> void:
	var p := _player()
	if p == null:
		return
	# Breadcrumbs of where the hero has actually walked. A jump (door,
	# portal, respawn) starts a fresh trail.
	var hp3 := p.global_position
	if _trail.is_empty() or _trail[-1].distance_to(hp3) > 6.0:
		_trail = [hp3]
	elif _trail[-1].distance_to(hp3) > 0.5:
		_trail.append(hp3)
		if _trail.size() > 40:
			_trail.pop_front()
	var pv: Vector3 = p.get("velocity")
	pv.y = 0.0
	if pv.length() > 1.5:
		_hero_dir = _hero_dir.lerp(pv.normalized(), clampf(delta * 1.2, 0.0, 1.0))
		if _hero_dir.length() > 0.01:
			_hero_dir = _hero_dir.normalized()

## Heal whoever needs it most: the hero below 55%, or a companion below
## 45%. Only the mage heals.
func _try_heal() -> void:
	if _role != "ranged" or _heal_cd > 0.0:
		return
	var player := _player()
	var who: Node3D = null
	var worst := 1.0
	if player != null and not bool(player.get("dead")):
		var f := float(player.get("hp")) / maxf(float(player.get("max_hp")), 1.0)
		if f < 0.55:
			who = player
			worst = f
	for c in get_tree().get_nodes_in_group("companions"):
		if bool(c.get("knocked_out")):
			continue
		var f2 := float(c.get("hp")) / maxf(float(c.get("max_hp")), 1.0)
		if f2 < 0.45 and f2 < worst:
			who = c
			worst = f2
	if who == null:
		return
	who.call("heal", float(who.get("max_hp")) * 0.25)
	_heal_cd = 9.0
	HitEffects.damage_number(get_tree().current_scene, who.global_position + Vector3(0, 2.0, 0),
		"+%d" % int(float(who.get("max_hp")) * 0.25), Color(0.5, 1.0, 0.6))
	AudioMan.play("heal", 1.0, -4.0)
	_play_first(CAST_CLIPS)
	if who == player:
		say("Hold on — I've got you!")

func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D

## Living, awake foes near the party. Rebuilt a few times a second rather
## than every call: the world holds hundreds of sleeping foes and walking
## the whole group several times a frame per companion cost real frames.
func _foes() -> Array:
	if _foe_cache_t > 0.0:
		var live: Array = []
		for n in _foe_cache:
			if is_instance_valid(n) and not bool(n.get("dead")):
				live.append(n)
		return live
	_foe_cache_t = 0.25
	_foe_cache = []
	var p := _player()
	var centre := p.global_position if p != null else global_position
	for e in get_tree().get_nodes_in_group("skeletons"):
		var n := e as Node3D
		if n == null or n == self or not n.is_visible_in_tree():
			continue
		if centre.distance_squared_to(n.global_position) > 900.0 \
				and global_position.distance_squared_to(n.global_position) > 900.0:
			continue
		if bool(n.get("dead")):
			continue
		_foe_cache.append(n)
	return _foe_cache.duplicate()

func _foe_within(at: Vector3, r: float) -> bool:
	for n in _foes():
		if at.distance_to(n.global_position) < r:
			return true
	return false

## Pick a foe by role. Everyone cares most about what is hurting the
## hero; the mage shoots it, the fighters go and stand on it.
func _update_target() -> void:
	var player := _player()
	var hero_pos := player.global_position if player != null else global_position
	var anchor := hero_pos
	var reach := 15.0
	match _stance:
		"attack":
			reach = 24.0
		"stay":
			anchor = _hold_pos
			reach = 9.0
	if _target != null:
		if not is_instance_valid(_target) or bool(_target.get("dead")) \
				or not _target.is_visible_in_tree() \
				or anchor.distance_to(_target.global_position) > reach + 4.0:
			_target = null
	var best: Node3D = null
	var best_score := INF
	for n in _foes():
		var to_anchor := anchor.distance_to(n.global_position)
		if to_anchor > reach:
			continue
		var score := global_position.distance_to(n.global_position)
		var to_hero := hero_pos.distance_to(n.global_position)
		if to_hero < 3.5:
			score -= 5.0  # on top of the hero: deal with it first
		if _role == "ranged":
			score = to_hero
		if n.is_in_group("boss"):
			score -= 2.0
		if n == _target:
			score -= 3.0  # don't flip-flop between two foes
		if score < best_score:
			best_score = score
			best = n
	_target = best

func _follow(delta: float) -> void:
	var player := _player()
	if player == null:
		_halt(delta)
		return
	var hero := player.global_position
	if _stance == "stay":
		_walk_to(_hold_pos, 0.6, delta)
		return
	var gap := Vector2(hero.x - global_position.x, hero.z - global_position.z).length()
	# Left far behind, or wedged for good on something the trail could not
	# get them round: catch up at once rather than pathfind.
	if gap > CATCH_UP_DISTANCE or (_stuck_timer > 1.5 and gap > 4.0):
		var back := _trail_point(hero)
		global_position = back + Vector3(0, 0.1, 0)
		velocity = Vector3.ZERO
		_stuck_timer = 0.0
		_wander_to = Vector3.INF
		return
	var pv: Vector3 = player.get("velocity")
	var hero_speed := Vector2(pv.x, pv.z).length()
	var hero_moving := hero_speed > 1.5
	var town := _in_town()
	# In town they walk at the hero's heel; out in the wilds they keep a
	# looser leash and do their own thing until the hero moves on.
	var trail_gap := 2.8 if town else LEASH
	if gap > trail_gap or (hero_moving and gap > (2.4 if town else 3.6)):
		_wander_to = Vector3.INF
		if _stuck_timer > 1.0 and gap <= 4.0:
			# Close enough and blocked (by a friend, a post): just wait.
			_halt(delta)
			_face_toward(hero, delta)
			return
		# Walk the hero's own footsteps: whatever path they took is clear,
		# where a spot "behind" them may be inside a wall.
		_walk_to(_trail_point(hero), 0.6, delta, hero_speed)
		return
	if town:
		_halt(delta)
		_face_toward(hero, delta)
		return
	if gap < COMFORT and _stuck_timer < 0.6:
		# Too close: give the hero some room.
		var away := global_position - hero
		away.y = 0.0
		if away.length() < 0.05:
			away = _hero_dir.cross(Vector3.UP) * _slot_side
		_walk_to(global_position + away.normalized() * 1.5, 0.3, delta)
		return
	# Inside the leash with nothing to fight: their own time. Now and then
	# they wander a few steps, look about, or turn to keep an eye out. A
	# wander that runs into something is simply given up.
	if _wander_to != Vector3.INF:
		if _walk_to(_wander_to, 0.4, delta, 0.0, 0.55) or _stuck_timer > 0.5:
			_wander_to = Vector3.INF
			_stuck_timer = 0.0
		return
	_halt(delta)
	_idle_timer -= delta
	if _idle_timer <= 0.0:
		_idle_timer = randf_range(3.0, 7.0)
		var r := randf()
		if r < 0.5:
			var a := randf() * TAU
			var pick := hero + Vector3(sin(a), 0, cos(a)) * randf_range(COMFORT + 0.5, LEASH - 1.5)
			_wander_to = pick
		elif r < 0.8:
			_play_first(LOOK_CLIPS)
			if _model != null:
				_model.rotation.y += randf_range(-1.6, 1.6)

## Emberfell, Saltmere and the insides of buildings.
func _in_town() -> bool:
	var p := _player()
	if p == null:
		return false
	var r := Regions.at_pos(p.global_position)
	return r == Regions.TOWN or r == Regions.PORT

## A point on the hero's recent path, a couple of metres back (further for
## the second companion, so they walk in single file rather than collide).
func _trail_point(hero: Vector3) -> Vector3:
	var want := 2.0 + 1.3 * float(maxi(PartyMan.active.find(companion_id), 0))
	var walked := 0.0
	var prev := hero
	for i in range(_trail.size() - 1, -1, -1):
		var c: Vector3 = _trail[i]
		walked += prev.distance_to(c)
		if walked >= want:
			return c
		prev = c
	return _trail[0] if not _trail.is_empty() else hero - _hero_dir * want

func _face_toward(at: Vector3, delta: float) -> void:
	var to := at - global_position
	to.y = 0.0
	if to.length() > 0.3:
		_face(to.normalized(), delta)

## Walk toward a point. Returns true once there.
func _walk_to(spot: Vector3, arrive: float, delta: float, hero_speed := 0.0, pace_mult := 1.0) -> bool:
	var to := spot - global_position
	to.y = 0.0
	if to.length() <= arrive:
		_halt(delta)
		return true
	var dir := to.normalized()
	var pace := _move_speed * pace_mult
	if to.length() > 1.5 and hero_speed > 0.0:
		pace = maxf(pace, hero_speed * 1.08)
	velocity.x = dir.x * pace
	velocity.z = dir.z * pace
	_face(dir, delta)
	_play_first(RUN_CLIPS if pace > 5.0 else WALK_CLIPS)
	# Pushing and not getting anywhere: a wall, a cart, a corner.
	var real := get_real_velocity()
	if Vector2(real.x, real.z).length() < pace * 0.3:
		_stuck_timer += delta
	else:
		_stuck_timer = maxf(0.0, _stuck_timer - delta * 2.0)
	return false

func _halt(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	_stuck_timer = maxf(0.0, _stuck_timer - delta)
	if _anim != null and (_anim.current_animation in WALK_CLIPS or _anim.current_animation in RUN_CLIPS):
		_play("Idle")

func _face(dir: Vector3, delta: float) -> void:
	if _model == null or dir.length() < 0.01:
		return
	var want := atan2(dir.x, dir.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, want, clampf(delta * 12.0, 0.0, 1.0))

func _anim_has(clip: StringName) -> bool:
	return _anim != null and _anim.has_animation(clip)

func _combat(delta: float) -> void:
	var to: Vector3 = _target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to.normalized() if dist > 0.01 else Vector3(0, 0, 1)
	# A telegraphed swing aimed this way: step out of it to the side.
	if dist < 4.0 and String(_target.get("_state")) == "windup" and randf() < 0.85:
		var fwd := Vector3(sin(_target.rotation.y), 0, cos(_target.rotation.y))
		if _target.get("rig") is Node3D:
			var r: Node3D = _target.get("rig")
			fwd = Vector3(sin(r.global_rotation.y), 0, cos(r.global_rotation.y))
		if fwd.dot(-dir) > 0.3:
			_dodge_dir = (dir.cross(Vector3.UP) * _orbit - dir * 0.6).normalized()
			_dodge_timer = 0.35
			_orbit = -_orbit
			return
	_face(dir, delta)
	_use_skill()
	match _role:
		"ranged":
			_combat_ranged(dir, dist, delta)
		_:
			_combat_melee(dir, dist, delta)

func _combat_ranged(dir: Vector3, dist: float, delta: float) -> void:
	var close := _nearest_foe_dist()
	var hero := _player()
	var hero_gap := global_position.distance_to(hero.global_position) if hero != null else 0.0
	if hero_gap > 9.0 and hero != null:
		# Never kite off into the wilds: fall back toward the hero.
		var home := hero.global_position - global_position
		home.y = 0.0
		home = home.normalized()
		velocity.x = home.x * _move_speed * 1.2
		velocity.z = home.z * _move_speed * 1.2
		_play_first(RUN_CLIPS)
	elif close < 4.0:
		# Someone in her face: back off, angling away.
		var away := (-dir + dir.cross(Vector3.UP) * _orbit * 0.5).normalized()
		velocity.x = away.x * _move_speed * 1.1
		velocity.z = away.z * _move_speed * 1.1
		_play_first(RUN_CLIPS)
	elif dist > _attack_range:
		velocity.x = dir.x * _move_speed
		velocity.z = dir.z * _move_speed
		_play_first(WALK_CLIPS)
	else:
		# In range: drift sideways so she is not a sitting target.
		_orbit_timer -= delta
		if _orbit_timer <= 0.0:
			_orbit_timer = randf_range(1.5, 3.0)
			_orbit = -_orbit if randf() < 0.5 else _orbit
		var side := dir.cross(Vector3.UP) * _orbit
		velocity.x = side.x * _move_speed * 0.45
		velocity.z = side.z * _move_speed * 0.45
		if _attack_cd > 0.6:
			_play_first(WALK_CLIPS)
	if dist < _attack_range + 3.0 and _attack_cd <= 0.0:
		_fire_bolt(dir)
		_attack_cd = 1.6
	_face(dir, delta)

func _combat_melee(dir: Vector3, dist: float, delta: float) -> void:
	if dist > _attack_range:
		velocity.x = dir.x * _move_speed * 1.15
		velocity.z = dir.z * _move_speed * 1.15
		_play_first(RUN_CLIPS)
		return
	# In reach: strike, and between strikes work round to the foe's side.
	_orbit_timer -= delta
	if _orbit_timer <= 0.0:
		_orbit_timer = randf_range(1.2, 2.6)
		if randf() < 0.4:
			_orbit = -_orbit
	var side := dir.cross(Vector3.UP) * _orbit
	var press := dir * (0.6 if dist > _attack_range * 0.7 else -0.3)
	var drift := (side * 0.8 + press)
	velocity.x = drift.x * _move_speed * 0.5
	velocity.z = drift.z * _move_speed * 0.5
	if _attack_cd <= 0.0:
		_melee_strike()
		_attack_cd = 1.15 if _role == "melee" else 1.4
	elif _attack_cd < 0.8:
		_play("Idle")

func _nearest_foe_dist() -> float:
	var best := INF
	for n in _foes():
		best = minf(best, global_position.distance_to(n.global_position))
	return best

## Each role has one thing they do on a cooldown.
func _use_skill() -> void:
	if _skill_cd > 0.0:
		return
	match String(info.get("skill", "")):
		"cleave":
			var hits := _foes_near(global_position, 3.4)
			if hits.size() >= 1 and global_position.distance_to(_target.global_position) < 3.4:
				for n in hits:
					_hit(n, damage * 1.7, {"poise": 2.5, "knockback": 5.0})
				_play_first(SPIN_CLIPS)
				AudioMan.play("swing", 0.6, 1.0)
				HitEffects.damage_number(get_tree().current_scene, global_position + Vector3(0, 2.3, 0),
					"CLEAVE", Color(1.0, 0.7, 0.3))
				_skill_cd = 7.0
				if randf() < 0.3:
					say("Out of the way!")
		"taunt":
			var near := _foes_near(global_position, 10.0)
			var pulled := 0
			var until := Time.get_ticks_msec() + 6000
			for n in near:
				n.set_meta("taunt_by", self)
				n.set_meta("taunt_until", until)
				pulled += 1
			if pulled > 0:
				_guard_timer = 6.0
				_play_first(BLOCK_CLIPS)
				AudioMan.play("foe_clank", 0.9, -4.0)
				HitEffects.damage_number(get_tree().current_scene, global_position + Vector3(0, 2.3, 0),
					"TAUNT", Color(0.6, 0.8, 1.0))
				_skill_cd = 11.0
				if randf() < 0.35:
					say("Face me, not them!")
		"frost_nova":
			var crowd := _foes_near(global_position, 3.8)
			if not crowd.is_empty():
				for n in crowd:
					_hit(n, damage * 1.2, {"poise": 3.0, "knockback": 9.0, "frost": 100.0})
				_play_first(CAST_CLIPS)
				AudioMan.play("cast", 0.6, 0.0)
				HitEffects.damage_number(get_tree().current_scene, global_position + Vector3(0, 2.3, 0),
					"FROST NOVA", Color(0.6, 0.9, 1.0))
				_skill_cd = 8.0

func _foes_near(at: Vector3, r: float) -> Array:
	var out: Array = []
	for n in _foes():
		if at.distance_to(n.global_position) < r:
			out.append(n)
	return out

func _hit(n: Node3D, amount: float, extra := {}) -> void:
	if n == null or not is_instance_valid(n) or not n.has_method("take_damage"):
		return
	var info_d := {"poise": 1.0, "knockback": 1.5, "from_ally": true}
	info_d.merge(extra, true)
	n.call("take_damage", amount, global_position, info_d)

func _fire_bolt(dir: Vector3) -> void:
	# Bare position, exactly as the hero casts: MagicProjectile.create()
	# already lifts the bolt to chest height.
	var proj := MagicProjectile.create("frost_bolt", global_position, dir, damage)
	get_parent().add_child(proj)
	AudioMan.play("cast", 0.8, 1.0)
	_play_first(CAST_CLIPS)

func _melee_strike() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	_hit(_target, damage)
	AudioMan.play("swing", 0.8, -2.0)
	_play_first(MELEE_CLIPS)

func take_damage(amount: float, from_pos: Vector3, _info := {}) -> void:
	if knocked_out:
		return
	var cut := _armor + (0.3 if _guard_timer > 0.0 else 0.0)
	amount *= 1.0 - clampf(cut, 0.0, 0.8)
	hp -= amount
	HitEffects.damage_number(get_tree().current_scene,
		global_position + Vector3(0, 1.8, 0), "-%d" % int(amount), Color(1.0, 0.6, 0.4))
	AudioMan.play("hit", 0.9, -6.0)
	_flash_timer = 0.25
	if _nameplate != null:
		_nameplate.modulate = Color(1.0, 0.4, 0.3)
	# Shoved back a step.
	var away: Vector3 = global_position - from_pos
	away.y = 0.0
	if away.length() > 0.01:
		velocity.x = away.normalized().x * 3.0
		velocity.z = away.normalized().z * 3.0
	if hp <= 0.0:
		hp = 0.0
		knocked_out = true
		_ko_timer = KO_TIME
		_target = null
		velocity = Vector3.ZERO
		if _model != null:
			_model.rotation.z = 1.35 # toppled over
		if _nameplate != null:
			_nameplate.text = "%s (KO)" % String(info.get("name", "Ally"))
			_nameplate.modulate = Color(1.0, 0.5, 0.5)

func _revive() -> void:
	knocked_out = false
	hp = max_hp * 0.6
	_calm_timer = 0.0
	if _model != null:
		_model.rotation.z = 0.0
	if _nameplate != null:
		_nameplate.text = String(info.get("name", "Ally"))
		_nameplate.modulate = Color(0.6, 1.0, 0.7)
	_play_first(CHEER_CLIPS)

func full_revive() -> void:
	_revive()
	hp = max_hp

func heal(amount: float) -> void:
	if knocked_out:
		return
	hp = minf(max_hp, hp + amount)
