extends Node
## AudioMan (autoload): pooled SFX players + region music with crossfades.
## PROCESS_MODE_ALWAYS so music keeps playing under the paused main menu.
## SFX are CC0 Kenney plus a few generated ones; music loops are generated.
##
## Music follows the hero from region to region (see Regions): the village
## and the southern wilds share a track, the north has its wind, the
## highlands their drums, the Mirefen its drone, the vault its bell. A
## living boss within range overrides all of it. The region is polled a few
## times a second; switching crossfades between two players.

const POOL_SIZE := 8
const MUSIC := {
	"village": "res://src/audio/music/village_ambient.wav",
	"north": "res://src/audio/music/north_wind.wav",
	"ash": "res://src/audio/music/ash_highlands.wav",
	"mire": "res://src/audio/music/mire_drone.wav",
	"vault": "res://src/audio/music/vault_deep.wav",
	"harbor": "res://src/audio/music/harbor_tide.wav",
	"boss": "res://src/audio/music/boss_drums.wav",
}
const MUSIC_DB := {"village": -16.0, "north": -14.0, "ash": -15.0,
	"mire": -15.0, "vault": -14.0, "harbor": -15.0, "boss": -13.0}
const CROSSFADE := 2.5
const BOSS_RANGE := 30.0
## The boss theme, once playing, holds until the hero is this far off, so
## circling the edge of an arena does not flip the music back and forth.
const BOSS_LEAVE_RANGE := 38.0
const SFX_NAMES := ["swing", "hit", "bone_hit", "bone_die", "dodge", "levelup", "click",
	"potion", "potion_drink", "cast", "heal", "step", "growl", "squish", "wisp", "laugh",
	# Foe voices and moves (generated): see FoeVoice for who uses which.
	"foe_whoosh", "foe_thud", "foe_rattle", "foe_clank", "foe_roar", "foe_snarl", "foe_grunt",
	"foe_grunt2", "foe_warcry", "foe_deathcry", "foe_moan", "foe_screech", "foe_whisper",
	"foe_gurgle", "foe_hiss", "foe_rumble", "foe_cackle"]
## Positional players for sounds that come from somewhere in the world.
const POOL_3D_SIZE := 12
## Past this a positional sound is not played at all.
const HEAR_RANGE := 32.0

var _sfx: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
## Last time (msec) each sound started at a position: a pack of foes
## shouting the same line in one frame is one shout, not eight.
var _last_3d := {}
var _streams: Dictionary = {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _current: AudioStreamPlayer  # the player carrying the audible track
var _region := ""
var _poll := 0.0
var _fade_tween: Tween
var music_enabled := true
var sfx_enabled := true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in POOL_3D_SIZE:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 7.0
		p3.max_distance = HEAR_RANGE
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.panning_strength = 0.6
		add_child(p3)
		_pool_3d.append(p3)
	for n in SFX_NAMES:
		var path := "res://src/audio/sfx/%s.ogg" % n
		if not ResourceLoader.exists(path):
			path = "res://src/audio/sfx/%s.wav" % n
		if ResourceLoader.exists(path):
			_sfx[n] = load(path)
	for key in MUSIC:
		if ResourceLoader.exists(MUSIC[key]):
			_streams[key] = load(MUSIC[key])
	_music_a = _make_music_player()
	_music_b = _make_music_player()
	_current = _music_a
	set_region("village", true)

func _make_music_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = -80.0
	add_child(p)
	# Imports are set to loop; this keeps a track going even without loop points.
	p.finished.connect(p.play)
	return p

func _process(delta: float) -> void:
	_poll += delta
	if _poll < 0.3:
		return
	_poll = 0.0
	var tree := get_tree()
	if tree == null:
		return
	var player := tree.get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var pp := player.global_position
	var want := "village"
	for b in tree.get_nodes_in_group("boss"):
		var boss := b as Node3D
		if boss == null or bool(boss.get("dead")):
			continue
		var d := Vector2(boss.global_position.x - pp.x, boss.global_position.z - pp.z).length()
		if d < (BOSS_LEAVE_RANGE if _region == "boss" else BOSS_RANGE):
			want = "boss"
			break
	if want != "boss":
		# Indoors, play the music of the place the door opened from: a
		# Grimholt inn is still in the frozen north, not the village.
		var at := pp
		var doors := tree.get_first_node_in_group("doors")
		if doors != null and doors.has_method("is_in_interior") and doors.is_in_interior():
			at = doors.get_return_pos()
		want = String(Regions.MUSIC.get(Regions.at(at.x, at.z), "village"))
	set_region(want)

## Switch the music region with a crossfade (instant when `now` is true).
func set_region(region: String, now := false) -> void:
	if region == _region or not _streams.has(region):
		return
	_region = region
	var next: AudioStreamPlayer = _music_b if _current == _music_a else _music_a
	var prev: AudioStreamPlayer = _current
	_current = next
	next.stream = _streams[region]
	next.volume_db = -80.0 if not now else float(MUSIC_DB[region])
	next.stream_paused = not music_enabled
	next.play()
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if now:
		prev.stop()
		return
	_fade_tween = create_tween()
	_fade_tween.set_parallel(true)
	_fade_tween.tween_property(next, "volume_db", float(MUSIC_DB[region]), CROSSFADE)
	_fade_tween.tween_property(prev, "volume_db", -80.0, CROSSFADE)
	_fade_tween.chain().tween_callback(prev.stop)

func current_region() -> String:
	return _region

func set_music_enabled(on: bool) -> void:
	music_enabled = on
	for p in [_music_a, _music_b]:
		if p != null:
			p.stream_paused = not on

func set_sfx_enabled(on: bool) -> void:
	sfx_enabled = on

func _load_settings() -> void:
	SaveGame.migrate_legacy()
	var cfg := ConfigFile.new()
	if cfg.load(SaveGame.SETTINGS_PATH) == OK:
		music_enabled = bool(cfg.get_value("settings", "music", true))
		sfx_enabled = bool(cfg.get_value("settings", "sfx", true))

## Play a named SFX. Pitch is randomized slightly for variety.
func play(sfx_name: String, pitch := 1.0, vol_db := 0.0) -> void:
	if not sfx_enabled:
		return
	if not _sfx.has(sfx_name):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _sfx[sfx_name]
			p.pitch_scale = pitch * randf_range(0.96, 1.04)
			p.volume_db = vol_db
			p.play()
			return

## Play a named SFX from a point in the world: it pans with the camera and
## fades with distance. Repeats of the same sound within a short window are
## dropped, and nothing past HEAR_RANGE from the camera is played.
func play_at(sfx_name: String, pos: Vector3, pitch := 1.0, vol_db := 0.0, min_gap_ms := 90) -> void:
	if not sfx_enabled or not _sfx.has(sfx_name):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		play(sfx_name, pitch, vol_db)
		return
	if cam.global_position.distance_to(pos) > HEAR_RANGE:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_3d.get(sfx_name, -100000)) < min_gap_ms:
		return
	_last_3d[sfx_name] = now
	for p in _pool_3d:
		if not p.playing:
			p.stream = _sfx[sfx_name]
			p.global_position = pos
			p.pitch_scale = pitch * randf_range(0.94, 1.06)
			p.volume_db = vol_db
			p.play()
			return
