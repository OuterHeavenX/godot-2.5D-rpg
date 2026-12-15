extends Node
## QuestMan (autoload): tracks quest states, objective progress, and rewards.
## Watches player/skeleton signals, drives quest dialogue, the HUD tracker,
## villager "!" markers, and the QUESTS menu tab.

signal quests_changed
signal quest_accepted(quest_id: String)
signal quest_turned_in(quest_id: String)
## A spoke of the world just opened (its guardian boss fell).
signal region_opened(region: String)
signal flags_changed

var _states := {} # quest_id -> {"state": int, "kills_at_accept": int}
var _talked_to := {} # npc_name -> true
var _bosses_slain := {} # boss_id -> true (e.g. "vorgath", "morvain")
## One-off things done in the world: chests opened, shrines lit, a
## mini-boss put down. Saved with the quests.
var _flags := {}
var _reach_timer := 0.0
var _player: Node = null
var _skel_mgr: Node = null
var _hud: Node = null

func _ready() -> void:
	# Initialize quest states immediately (villagers query markers in _ready).
	reset()
	call_deferred("_late_setup")

## Forget all progress (new game, or returning to the title screen).
## Autoloads outlive scene reloads, so this must be explicit.
func reset() -> void:
	_states.clear()
	for qid in QuestDB.quest_ids():
		_states[qid] = {"state": QuestDB.State.LOCKED, "kills_at_accept": 0}
	_talked_to.clear()
	_bosses_slain.clear()
	_flags.clear()
	flags_changed.emit()
	quests_changed.emit()

## Re-find the player, skeleton manager, HUD and boss. Called once at
## startup and again by the main menu after a scene reload.
func rebind() -> void:
	_late_setup()

func _late_setup() -> void:
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group("player")
	_skel_mgr = get_tree().get_first_node_in_group("skeleton_manager")
	_hud = get_tree().get_first_node_in_group("hud")
	# Every region's spawner reports kills; quests count them all.
	for mgr in get_tree().get_nodes_in_group("foe_spawner"):
		if not mgr.kills_changed.is_connected(_on_kills_changed):
			mgr.kills_changed.connect(_on_kills_changed)
	if _player != null:
		if not _player.potions_changed.is_connected(_on_potions_changed):
			_player.potions_changed.connect(_on_potions_changed)
		if not _player.leveled_up.is_connected(_on_leveled_up):
			_player.leveled_up.connect(_on_leveled_up)
	var boss := get_tree().get_first_node_in_group("boss")
	if boss != null and not boss.died.is_connected(_on_boss_died):
		boss.died.connect(_on_boss_died)
	# Connect to every other boss in the group (Morvain, ...).
	# died(self) emits the boss as its argument.
	for b in get_tree().get_nodes_in_group("boss"):
		if b != boss and not b.died.is_connected(_on_boss_died):
			b.died.connect(_on_boss_died)
	quests_changed.emit()

func _on_boss_died(boss: Node) -> void:
	var boss_id := "vorgath"
	if boss != null and boss.get("boss_id") != null:
		boss_id = String(boss.get("boss_id"))
	mark_boss_slain(boss_id)

## Record a guardian's fall and open whatever it was guarding.
func mark_boss_slain(boss_id: String) -> void:
	_bosses_slain[boss_id] = true
	# Open the gate before the quest bookkeeping: _check_completion emits
	# quests_changed, which re-syncs the gates and would snap this one
	# open before its own animation had a chance to play.
	for region in Regions.ORDER:
		if Regions.key_boss(region) == boss_id:
			region_opened.emit(region)
	_check_completion()

# ---------------------------------------------------------------- regions

## Mark a one-off world event (see _flags).
func set_flag(id: String) -> void:
	if _flags.has(id):
		return
	_flags[id] = true
	flags_changed.emit()

func has_flag(id: String) -> bool:
	return bool(_flags.get(id, false))

## True once this boss has been put down (this run or a loaded save).
func is_boss_slain(boss_id: String) -> bool:
	return bool(_bosses_slain.get(boss_id, false))

## True when the hero may walk into this region. Regions never re-lock:
## every spoke opened so far stays open for training.
func region_unlocked(region: String) -> bool:
	var need := Regions.key_boss(region)
	return need == "" or is_boss_slain(need)

## The furthest spoke opened so far, for the story and the map legend.
func deepest_region() -> String:
	var best := Regions.SOUTH
	for region in Regions.ORDER:
		if region_unlocked(region):
			best = region
	return best

func _process(delta: float) -> void:
	# Poll "reach" objectives a few times per second.
	_reach_timer += delta
	if _reach_timer < 0.25:
		return
	_reach_timer = 0.0
	if _player == null or not is_instance_valid(_player):
		return
	var any_reach := false
	for qid in QuestDB.quest_ids():
		if int(_states[qid]["state"]) == QuestDB.State.ACTIVE \
				and String(QuestDB.get_quest(qid)["objective_type"]) == "reach":
			any_reach = true
			break
	if any_reach:
		_check_completion()

# ---------------------------------------------------------------- state

## Dynamic state: prereqs gate AVAILABLE; stored state otherwise.
func get_state(quest_id: String) -> int:
	var stored: int = int(_states[quest_id]["state"])
	if stored == QuestDB.State.ACTIVE or stored == QuestDB.State.COMPLETE \
			or stored == QuestDB.State.TURNED_IN:
		return stored
	var q := QuestDB.get_quest(quest_id)
	var prereq := String(q.get("prereq", ""))
	if prereq == "" or get_state(prereq) == QuestDB.State.TURNED_IN:
		return QuestDB.State.AVAILABLE
	return QuestDB.State.LOCKED

## The most relevant quest for an NPC: a turn-in first, then a fresh
## offer, then a reminder for something already active. Offers outrank
## reminders so a giver with a long main-story chain (Old Fen) can still
## hand out side quests while a main quest is in progress.
func quest_by_giver(npc_name: String) -> Dictionary:
	var offer := {}
	var active := {}
	for qid in QuestDB.quest_ids():
		var q := QuestDB.get_quest(qid)
		if String(q["giver"]) != npc_name:
			continue
		match get_state(qid):
			QuestDB.State.COMPLETE:
				return q
			QuestDB.State.ACTIVE:
				if active.is_empty():
					active = q
			QuestDB.State.AVAILABLE:
				if offer.is_empty():
					offer = q
	return offer if not offer.is_empty() else active

func marker_for(npc_name: String) -> String:
	var q := quest_by_giver(npc_name)
	if q.is_empty():
		return ""
	match get_state(String(q["id"])):
		QuestDB.State.AVAILABLE:
			return "!"
		QuestDB.State.COMPLETE:
			return "?"
	return ""

# ---------------------------------------------------------------- objectives

func _kills() -> int:
	# Aggregate every region's spawner: a kill anywhere counts.
	var total := 0
	for mgr in get_tree().get_nodes_in_group("foe_spawner"):
		total += int(mgr.get("kills"))
	return total

func _player_ok() -> bool:
	return _player != null and is_instance_valid(_player)

func objective_progress(quest_id: String) -> int:
	var q := QuestDB.get_quest(quest_id)
	match String(q["objective_type"]):
		"kill":
			return _kills() - int(_states[quest_id]["kills_at_accept"])
		"collect":
			return int(_player.get("potions")) if _player_ok() else 0
		"level":
			return int(_player.get("level")) if _player_ok() else 0
		"talk":
			return 1 if _talked_to.has(String(q["objective_target"])) else 0
		"reach":
			if not _player_ok():
				return 0
			var t: Array = q["objective_target"]
			var pp: Vector3 = _player.global_position
			var d := Vector2(pp.x - float(t[0]), pp.z - float(t[1])).length()
			return 1 if d <= float(t[2]) else 0
		"bosskill":
			var boss_id := String(q.get("boss_id", "vorgath"))
			return 1 if bool(_bosses_slain.get(boss_id, false)) else 0
	return 0

func objective_target(quest_id: String) -> int:
	var q := QuestDB.get_quest(quest_id)
	if String(q["objective_type"]) in ["talk", "reach", "bosskill"]:
		return 1
	return int(q["objective_target"])

func objective_text(quest_id: String) -> String:
	var q := QuestDB.get_quest(quest_id)
	var target := objective_target(quest_id)
	var prog := mini(objective_progress(quest_id), target)
	if String(q["objective_type"]) in ["talk", "reach", "bosskill"]:
		return String(q["objective_text"])
	return "%s (%d/%d)" % [String(q["objective_text"]), prog, target]

func _check_completion() -> void:
	var changed := false
	for qid in QuestDB.quest_ids():
		if int(_states[qid]["state"]) != QuestDB.State.ACTIVE:
			continue
		if objective_progress(qid) >= objective_target(qid):
			_states[qid]["state"] = QuestDB.State.COMPLETE
			_announce("QUEST COMPLETE: %s" % String(QuestDB.get_quest(qid)["title"]))
			AudioMan.play("levelup", 1.0, 0.0)
			changed = true
	if changed:
		quests_changed.emit()

func _on_kills_changed(_count: int) -> void:
	_check_completion()

func _on_potions_changed(_count: int) -> void:
	_check_completion()

func _on_leveled_up(_new_level: int) -> void:
	_check_completion()

## Called by dialogue_ui when any NPC dialogue closes.
func on_dialogue_closed(npc_name: String) -> void:
	_talked_to[npc_name] = true
	_check_completion()

# ---------------------------------------------------------------- accept / turn in

func accept_quest(quest_id: String, via_dialogue: bool = false) -> void:
	if get_state(quest_id) != QuestDB.State.AVAILABLE:
		return
	_states[quest_id]["state"] = QuestDB.State.ACTIVE
	_states[quest_id]["kills_at_accept"] = _kills()
	# Talk quests require visiting after acceptance. If the player accepted
	# during a conversation with the giver and the target IS the giver,
	# that conversation counts as the talk. Auto-accepts (intro, etc.)
	# never count — the player still has to go talk to them.
	var q := QuestDB.get_quest(quest_id)
	if String(q["objective_type"]) == "talk":
		var tgt := String(q["objective_target"])
		if tgt == String(q["giver"]) and via_dialogue:
			_talked_to[tgt] = true
		else:
			_talked_to.erase(tgt)
	_announce("QUEST ACCEPTED: %s" % String(q["title"]))
	AudioMan.play("click", 1.0, 0.0)
	quest_accepted.emit(quest_id)
	_check_completion()
	quests_changed.emit()

func turn_in_quest(quest_id: String) -> void:
	if int(_states[quest_id]["state"]) != QuestDB.State.COMPLETE:
		return
	var q := QuestDB.get_quest(quest_id)
	_states[quest_id]["state"] = QuestDB.State.TURNED_IN
	if _player_ok():
		_player.add_gold(int(q["reward_gold"]))
		_player.gain_xp(int(q["reward_xp"]))
		# Quest spell rewards (e.g. Glacial Spike from The Frozen Heart).
		var rspell := String(q.get("reward_spell", ""))
		if rspell != "" and _player.has_method("unlock_spell"):
			_player.unlock_spell(rspell)
			var sinfo := Spells.get_info(rspell)
			_announce("SPELL LEARNED: %s" % String(sinfo.get("name", rspell)))
			AudioMan.play("levelup", 1.0, -2.0)
		# Quest companion rewards (recruitment).
		var rcomp := String(q.get("reward_companion", ""))
		if rcomp != "":
			# A full party does not turn anyone away: they wait, and the
			# party page can call them up. Say which of the two happened,
			# rather than announcing a join that did not take place.
			var joined := PartyMan.recruit(rcomp)
			var cinfo := PartyMan.get_info(rcomp)
			var cname := String(cinfo.get("name", rcomp)).to_upper()
			if joined:
				_announce("%s JOINED THE PARTY!" % cname)
				AudioMan.play("levelup", 1.0, -2.0)
			elif PartyMan.is_recruited(rcomp):
				_announce("%s WILL WAIT — YOUR PARTY IS FULL" % cname)
				AudioMan.play("levelup", 0.8, -6.0)
	_announce("QUEST TURNED IN: %s (+%dG)" % [String(q["title"]), int(q["reward_gold"])])
	AudioMan.play("levelup", 1.0, -4.0)
	quest_turned_in.emit(quest_id)
	quests_changed.emit()

func _announce(text: String) -> void:
	if _hud != null and is_instance_valid(_hud) and _hud.has_method("announce"):
		_hud.announce(text)

## True once the last main quest of all — the thing under the well — has
## been turned in.
func is_story_complete() -> bool:
	return int(_states["the_hollow_crown"]["state"]) == QuestDB.State.TURNED_IN

# ---------------------------------------------------------------- dialogue

## Contextual dialogue for an NPC: quest offer / turn-in / reminder / fallback.
## Returns {"lines": [...], "offer": quest_id or "", "turnin": quest_id or ""}.
func get_talk(npc_name: String, fallback_lines: Array) -> Dictionary:
	var q := quest_by_giver(npc_name)
	if q.is_empty():
		return {"lines": fallback_lines, "offer": "", "turnin": ""}
	var qid := String(q["id"])
	match get_state(qid):
		QuestDB.State.AVAILABLE:
			return {"lines": q["offer"], "offer": qid, "turnin": ""}
		QuestDB.State.COMPLETE:
			return {"lines": q["complete_lines"], "offer": "", "turnin": qid}
		QuestDB.State.ACTIVE:
			var lines: Array = (q["reminder"] as Array).duplicate()
			lines.append("Progress: %s" % objective_text(qid))
			return {"lines": lines, "offer": "", "turnin": ""}
	return {"lines": fallback_lines, "offer": "", "turnin": ""}

# ---------------------------------------------------------------- HUD + menu

## One-line tracker for the HUD: first active quest + objective.
func tracker_text() -> String:
	for qid in QuestDB.quest_ids():
		if int(_states[qid]["state"]) == QuestDB.State.ACTIVE:
			var q := QuestDB.get_quest(qid)
			return "%s: %s" % [String(q["title"]), objective_text(qid)]
	return ""

## World position of the tracked objective for the minimap arrow, or null:
## the first active quest's target, else the giver of a quest ready to turn in.
func objective_position() -> Variant:
	var at: Variant = _objective_spot()
	if at == null or not _player_ok():
		return at
	# Over the sea: point at the ship that goes there, not across the water.
	var here := Regions.in_land2(_player.global_position)
	if Regions.in_land2(at as Vector3) != here:
		return Saltmere.BOARD if here else ShipDock.BOARD
	return at

func _objective_spot() -> Variant:
	var active_id := ""
	var complete_id := ""
	for qid in QuestDB.quest_ids():
		var st := int(_states[qid]["state"])
		if st == QuestDB.State.ACTIVE and active_id == "":
			active_id = qid
		elif st == QuestDB.State.COMPLETE and complete_id == "":
			complete_id = qid
	if active_id == "":
		if complete_id == "":
			return null
		return _npc_position(String(QuestDB.get_quest(complete_id)["giver"]))
	var q := QuestDB.get_quest(active_id)
	match String(q["objective_type"]):
		"reach":
			var t: Array = q["objective_target"]
			return Vector3(float(t[0]), 0.0, float(t[1]))
		"talk":
			return _npc_position(String(q["objective_target"]))
		"bosskill":
			var want := String(q.get("boss_id", "vorgath"))
			for b in get_tree().get_nodes_in_group("boss"):
				var bid := String(b.get("boss_id")) if b.get("boss_id") != null else "vorgath"
				if bid == want and not bool(b.get("dead")):
					return (b as Node3D).global_position
			return null
		"kill":
			if not _player_ok():
				return null
			var best: Node3D = null
			var best_d := INF
			var pp: Vector3 = _player.global_position
			for n in get_tree().get_nodes_in_group("skeletons"):
				var f := n as Node3D
				if f == null or f.is_in_group("boss") or bool(f.get("dead")):
					continue
				var d := pp.distance_to(f.global_position)
				if d < best_d:
					best_d = d
					best = f
			return best.global_position if best != null else null
		"collect":
			# The market sells potions.
			for b in VillageLayout.BUILDINGS:
				if String(b[0]).ends_with("market.gltf"):
					return b[1]
	return null

func _npc_position(npc_name: String) -> Variant:
	# Captain Brisa stands at both ends of her run: prefer the one on the
	# hero's side of the sea.
	var found: Variant = null
	var here := _player_ok() and Regions.in_land2(_player.global_position)
	for n in get_tree().get_nodes_in_group("villagers"):
		var p := (n as Node3D).global_position
		if String(n.get("npc_name")) != npc_name or p.x > 400.0:
			continue
		if Regions.in_land2(p) == here:
			return p
		found = p
	if found == null and npc_name in _LAND2_PEOPLE and not here:
		# Saltmere is only built once visited: its people still have a place.
		return Saltmere.BOARD
	return found

# ---------------------------------------------------------------- save

const _LAND2_PEOPLE := ["Harbormaster Quill", "Ysolde", "Sister Lark", "Tamsin", "Fisher Ode", "Nessa", "Torvald", "Dalla", "Old Gull"]

func get_save_data() -> Dictionary:
	var states := {}
	for qid in _states:
		states[qid] = {
			"state": int(_states[qid]["state"]),
			"kills_at_accept": int(_states[qid]["kills_at_accept"]),
		}
	return {"states": states, "talked_to": _talked_to.keys(),
		"bosses_slain": _bosses_slain, "flags": _flags.keys()}

func load_save_data(d: Dictionary) -> void:
	_states.clear()
	var states: Dictionary = d.get("states", {})
	for qid in QuestDB.quest_ids():
		if states.has(qid):
			_states[qid] = {
				"state": int(states[qid].get("state", QuestDB.State.LOCKED)),
				"kills_at_accept": int(states[qid].get("kills_at_accept", 0)),
			}
		else:
			_states[qid] = {"state": QuestDB.State.LOCKED, "kills_at_accept": 0}
	_talked_to.clear()
	for n in d.get("talked_to", []):
		_talked_to[String(n)] = true
	_bosses_slain.clear()
	_flags.clear()
	for f in d.get("flags", []):
		_flags[String(f)] = true
	flags_changed.emit()
	# Migrate old saves: "boss_slain" meant Vorgath.
	if bool(d.get("boss_slain", false)):
		_bosses_slain["vorgath"] = true
	for bid in d.get("bosses_slain", {}):
		if bool(d["bosses_slain"][bid]):
			_bosses_slain[String(bid)] = true
	if not _bosses_slain.is_empty():
		# Slain bosses stay dead: remove them from the world.
		for boss in get_tree().get_nodes_in_group("boss"):
			var bid := "vorgath"
			if boss.get("boss_id") != null:
				bid = String(boss.get("boss_id"))
			if _bosses_slain.has(bid):
				boss.queue_free()
	quests_changed.emit()
