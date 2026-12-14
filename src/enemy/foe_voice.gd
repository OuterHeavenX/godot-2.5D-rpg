class_name FoeVoice
extends RefCounted
## What each kind of foe sounds like. A foe names its kit (`sound_kit`)
## and calls FoeVoice.play(self, event) at the moments that matter:
##
##   aggro  - it has spotted the party
##   windup - it is drawing back for a blow (the telegraph)
##   swing  - the blow itself
##   hurt   - it was struck
##   die    - it fell
##   idle   - now and then while it is near the hero
##
## Every sound is positional (AudioMan.play_at): it pans with the camera
## and fades with distance, so a fight across the field is a murmur and
## the skeleton at your shoulder is loud.
##
## Entries are [sfx, pitch, volume_db]; one is picked at random.

const KITS := {
	"bone": {
		"aggro": [["foe_rattle", 0.9, -2.0], ["foe_rattle", 1.1, -2.0]],
		"windup": [["foe_rattle", 1.25, -6.0]],
		"swing": [["foe_whoosh", 1.0, -6.0]],
		"hurt": [["bone_hit", 1.0, -3.0], ["bone_hit", 1.15, -3.0]],
		"die": [["bone_die", 0.8, -1.0]],
		"idle": [["foe_rattle", 0.8, -11.0]],
	},
	"husk": {
		"aggro": [["foe_gurgle", 0.9, -1.0], ["foe_moan", 1.1, -2.0]],
		"windup": [["foe_gurgle", 1.2, -6.0]],
		"swing": [["foe_whoosh", 0.85, -6.0]],
		"hurt": [["bone_hit", 0.85, -4.0], ["foe_gurgle", 1.35, -5.0]],
		"die": [["foe_moan", 0.8, -2.0]],
		"idle": [["foe_moan", 1.0, -10.0], ["foe_gurgle", 0.8, -11.0]],
	},
	"reaver": {
		"aggro": [["foe_warcry", 1.0, -1.0], ["foe_warcry", 0.9, -1.0]],
		"windup": [["foe_grunt", 1.0, -4.0], ["foe_grunt2", 1.0, -4.0]],
		"swing": [["foe_whoosh", 0.9, -4.0]],
		"hurt": [["foe_grunt", 1.1, -3.0], ["foe_grunt2", 0.95, -3.0]],
		"die": [["foe_deathcry", 0.9, -1.0], ["foe_deathcry", 1.0, -1.0]],
		"idle": [["foe_snarl", 1.3, -12.0]],
	},
	"bandit": {
		"aggro": [["laugh", 1.1, -3.0], ["foe_cackle", 0.9, -3.0]],
		"windup": [["foe_grunt2", 1.1, -5.0]],
		"swing": [["foe_whoosh", 1.15, -5.0]],
		"hurt": [["foe_grunt2", 1.15, -3.0], ["foe_grunt", 1.25, -3.0]],
		"die": [["foe_deathcry", 1.15, -2.0]],
		"idle": [["laugh", 1.4, -13.0]],
	},
	"wight": {
		"aggro": [["foe_roar", 0.95, 0.0]],
		"windup": [["foe_snarl", 0.7, -3.0]],
		"swing": [["foe_whoosh", 0.7, -3.0]],
		"hurt": [["foe_clank", 1.0, -3.0], ["foe_clank", 0.85, -3.0]],
		"die": [["foe_moan", 0.7, 0.0]],
		"idle": [["foe_moan", 0.75, -9.0]],
	},
	"ghost": {
		"aggro": [["foe_screech", 1.0, -3.0], ["foe_screech", 1.15, -3.0]],
		"windup": [["foe_hiss", 1.0, -4.0]],
		"swing": [["foe_whoosh", 1.3, -7.0]],
		"hurt": [["wisp", 1.2, -4.0], ["foe_hiss", 1.3, -6.0]],
		"die": [["foe_screech", 0.7, -2.0]],
		"idle": [["foe_whisper", 1.0, -6.0], ["foe_whisper", 0.85, -6.0]],
	},
	"slime": {
		"aggro": [["squish", 1.2, -3.0]],
		"windup": [["squish", 0.8, -5.0]],
		"swing": [["squish", 0.6, -4.0]],
		"hurt": [["squish", 1.3, -3.0], ["squish", 1.1, -3.0]],
		"die": [["squish", 0.7, 0.0], ["squish", 0.6, 0.0]],
		"idle": [["squish", 1.5, -12.0]],
	},
	"pumpkin": {
		"aggro": [["foe_cackle", 1.25, -2.0]],
		"windup": [["foe_hiss", 0.8, -6.0]],
		"swing": [["foe_whoosh", 1.2, -6.0]],
		"hurt": [["foe_thud", 1.6, -4.0]],
		"die": [["squish", 0.5, -1.0], ["foe_thud", 1.2, -2.0]],
		"idle": [["foe_cackle", 1.5, -13.0]],
	},
	"beast": {
		"aggro": [["foe_roar", 0.8, 1.0]],
		"windup": [["foe_snarl", 0.6, -2.0]],
		"swing": [["foe_whoosh", 0.6, -2.0], ["foe_thud", 0.8, -3.0]],
		"hurt": [["foe_snarl", 0.75, -4.0], ["squish", 0.6, -4.0]],
		"die": [["foe_roar", 0.6, 2.0]],
		"idle": [["foe_roar", 0.7, -9.0], ["foe_snarl", 0.55, -8.0]],
	},
	"golem": {
		"aggro": [["foe_rumble", 0.9, 1.0]],
		"windup": [["foe_rumble", 1.2, -2.0]],
		"swing": [["foe_whoosh", 0.55, -2.0]],
		"hurt": [["foe_thud", 1.1, -3.0], ["foe_clank", 0.6, -6.0]],
		"die": [["foe_rumble", 0.7, 3.0]],
		"idle": [["foe_rumble", 1.0, -10.0]],
	},
}

## Seconds between idle sounds, and how near the hero must be.
const IDLE_MIN := 5.0
const IDLE_MAX := 11.0
const IDLE_RANGE := 16.0

## Play `event` for this foe. Returns false when its kit has no such sound
## (the caller may then fall back on an older voice line).
static func play(foe: Node3D, event: String, chance := 1.0) -> bool:
	var kit_name := String(foe.get("sound_kit")) if foe.get("sound_kit") != null else ""
	if kit_name == "" or not KITS.has(kit_name):
		return false
	var lines: Array = KITS[kit_name].get(event, [])
	if lines.is_empty():
		return false
	if chance < 1.0 and randf() > chance:
		return true
	var e: Array = lines[randi() % lines.size()]
	var scale: float = float(foe.get("kit_pitch")) if foe.get("kit_pitch") != null else 1.0
	var am := foe.get_node_or_null("/root/AudioMan")
	if am == null:
		return false
	am.play_at(String(e[0]), foe.global_position + Vector3(0, 1.0, 0),
		float(e[1]) * scale, float(e[2]))
	return true

## Counts down a foe's idle timer; plays a sound when it runs out and the
## hero is close. Returns the next timer value.
static func tick_idle(foe: Node3D, timer: float, delta: float) -> float:
	timer -= delta
	if timer > 0.0:
		return timer
	var player := foe.get_tree().get_first_node_in_group("player") as Node3D
	if player != null and player.global_position.distance_to(foe.global_position) < IDLE_RANGE:
		play(foe, "idle")
	return randf_range(IDLE_MIN, IDLE_MAX)
