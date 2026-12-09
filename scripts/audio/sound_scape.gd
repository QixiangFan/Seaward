class_name SoundScape
extends Node3D
## Everything heard on the beach. Recorded beds (crickets, wind in the dune grass,
## traffic beyond the hotel, the distant surf) are mixed by where the player's
## hatchling is: the dunes behind it, the water ahead. Each breaking wave crashes
## at the break line and washes up at the waterline, in step with the Sea. The
## gulls, crabs and fish report what they do through their `sound` signals and
## are heard where they are. Under the water everything turns muffled.
## The recordings are cut by tools/prepare_sounds.py, the rest made by
## tools/synth_audio.gd; see CREDITS.md.

const CRICKETS := preload("res://audio/ambience/crickets.ogg")
const WIND := preload("res://audio/ambience/wind_grass.ogg")
const TRAFFIC := preload("res://audio/ambience/traffic.ogg")
const SURF_FAR := preload("res://audio/ambience/surf_far.ogg")
const UNDERWATER := preload("res://audio/ambience/underwater.ogg")
const CRASHES: Array[AudioStream] = [
	preload("res://audio/sfx/wave_crash_1.ogg"), preload("res://audio/sfx/wave_crash_2.ogg"),
	preload("res://audio/sfx/wave_crash_3.ogg"), preload("res://audio/sfx/wave_crash_4.ogg"),
]
const SWASHES: Array[AudioStream] = [
	preload("res://audio/sfx/swash_1.ogg"), preload("res://audio/sfx/swash_2.ogg"),
	preload("res://audio/sfx/swash_3.ogg"), preload("res://audio/sfx/swash_4.ogg"),
	preload("res://audio/sfx/swash_5.ogg"),
]
const GULLS: Array[AudioStream] = [
	preload("res://audio/sfx/gull_1.ogg"), preload("res://audio/sfx/gull_2.ogg"),
	preload("res://audio/sfx/gull_3.ogg"), preload("res://audio/sfx/gull_4.ogg"),
	preload("res://audio/sfx/gull_5.ogg"),
]
const WINGS: Array[AudioStream] = [preload("res://audio/sfx/wings_1.ogg"), preload("res://audio/sfx/wings_2.ogg")]
const SPLASHES: Array[AudioStream] = [
	preload("res://audio/sfx/splash_1.ogg"), preload("res://audio/sfx/splash_2.ogg"),
	preload("res://audio/sfx/splash_3.ogg"), preload("res://audio/sfx/splash_4.ogg"),
	preload("res://audio/sfx/splash_5.ogg"), preload("res://audio/sfx/splash_6.ogg"),
	preload("res://audio/sfx/splash_7.ogg"), preload("res://audio/sfx/splash_8.ogg"),
	preload("res://audio/sfx/splash_9.ogg"),
]
const SCUTTLE := preload("res://audio/crab_scuttle.res")
const SCRAPE := preload("res://audio/sand_scrape.res")
const BUBBLES := preload("res://audio/bubbles.res")
const FOOTSTEP := preload("res://audio/footstep.res")
const SHUTTER := preload("res://audio/shutter.res")
const CHIME_SEA := preload("res://audio/chime_sea.res")
const LOST_TONE := preload("res://audio/lost_tone.res")
## Music: over the title and the first moments on the beach, and in the deep sea.
const TITLE_MUSIC := preload("res://audio/music/first_light_particles.ogg")
const DEEP_MUSIC := preload("res://audio/music/underwater_theme_ii.ogg")

## Bus for everything in the world (muffled under water), and for music and UI.
## They are set up in default_bus_layout.tres: buses added at run time leave
## their playing streams behind when the game quits.
const WORLD_BUS := &"World"
const MUSIC_BUS := &"Music"
const UI_BUS := &"UI"
## Overall volume (dB) on the Master bus.
const MASTER_VOLUME_DB := -6.0
## Low-pass cutoff in the open air and under the water (Hz).
const AIR_CUTOFF := 20000.0
const WATER_CUTOFF := 650.0
## The world is also turned down under the water (dB). Web builds play sounds as
## Web Audio samples, which skip bus effects, so there this does all the work.
const WATER_DUCK_DB := -3.0
const WATER_DUCK_WEB_DB := -12.0
## Linear volume of each bed: [near the dunes, near the water].
const CRICKETS_MIX := Vector2(0.4, 0.06)
const WIND_MIX := Vector2(0.22, 0.1)
const TRAFFIC_MIX := Vector2(0.1, 0.03)
const SURF_MIX := Vector2(0.18, 0.55)
## Seconds for a bed to follow a change in the mix.
const MIX_TIME := 0.8
## How many sounds can play at points in the world at once.
const VOICES := 14
## The swash runs up the sand this long after a wave breaks (fraction of a cycle).
const SWASH_DELAY := 0.05

var sea: Sea
var beach: Beach
var night: Night
var turtle: Turtle

var _beds := {}
var _underwater: AudioStreamPlayer
var _music: AudioStreamPlayer
var _ui: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _muffle: AudioEffectLowPassFilter
var _submerged := 0.0
var _was_diving := false
var _last_phase := -1.0
var _rng := RandomNumberGenerator.new()
var _deep := false
var _music_fade: Tween


func setup(p_sea: Sea, p_beach: Beach, p_night: Night, p_turtle: Turtle) -> void:
	sea = p_sea
	beach = p_beach
	night = p_night
	turtle = p_turtle
	_rng.randomize()
	Settings.apply_volume()
	for bed: Array in [["crickets", CRICKETS], ["wind", WIND], ["traffic", TRAFFIC], ["surf", SURF_FAR]]:
		var player := _player(bed[1], WORLD_BUS)
		player.volume_db = -60.0
		_beds[bed[0]] = player
		# Start each loop somewhere different, so they never line up the same way.
		player.play(_rng.randf() * (bed[1] as AudioStream).get_length())
	_underwater = _player(UNDERWATER, UI_BUS)
	_underwater.volume_db = -60.0
	_underwater.process_mode = Node.PROCESS_MODE_ALWAYS
	_music = _player(null, MUSIC_BUS)
	_music.process_mode = Node.PROCESS_MODE_ALWAYS
	_ui = _player(null, UI_BUS)
	_ui.process_mode = Node.PROCESS_MODE_ALWAYS
	for k in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = WORLD_BUS
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(voice)
		_voices.append(voice)


func _player(stream: AudioStream, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	add_child(player)
	return player


func _process(delta: float) -> void:
	if sea == null or turtle == null or turtle.hatchling == null or _deep:
		return
	var h := turtle.hatchling
	var at := turtle.global_position
	# 1 by the nests and dunes, 0 at the water's edge.
	var inland := smoothstep(Sea.SHORE_Z, Sea.SHORE_Z + 22.0, at.z)
	var dawn := night.dawn() if night != null else 0.0
	var wet := h.state == Hatchling.State.SWIMMING or h.state == Hatchling.State.IN_SEA
	_mix("crickets", lerpf(CRICKETS_MIX.y, CRICKETS_MIX.x, inland) * (1.0 - smoothstep(0.05, 0.5, dawn)), delta)
	_mix("wind", lerpf(WIND_MIX.y, WIND_MIX.x, inland), delta)
	_mix("traffic", lerpf(TRAFFIC_MIX.y, TRAFFIC_MIX.x, inland), delta)
	_mix("surf", 0.7 if wet else lerpf(SURF_MIX.y, SURF_MIX.x, inland), delta)

	# Under the water: muffle the world and let the water's own sound in.
	var under := wet and (h.diving or h.tumble > 0.0)
	_submerged = move_toward(_submerged, 1.0 if under else 0.0, delta / 0.15)
	_muffle_world(_submerged)
	_underwater.volume_db = linear_to_db(maxf(_submerged * 0.5, 0.0001))
	if _submerged > 0.0 and not _underwater.playing:
		_underwater.play(_rng.randf() * UNDERWATER.get_length())
	elif _submerged == 0.0 and _underwater.playing:
		_underwater.stop()
	if wet and h.diving and not _was_diving:
		_play_at(BUBBLES, at, -8.0, _rng.randf_range(0.9, 1.15), 1.0)
	_was_diving = h.diving and wet

	_waves(at)


func _mix(bed: String, linear: float, delta: float) -> void:
	var player: AudioStreamPlayer = _beds[bed]
	var current := db_to_linear(player.volume_db)
	player.volume_db = linear_to_db(maxf(lerpf(current, linear, minf(1.0, delta / MIX_TIME)), 0.0001))


func _muffle_world(amount: float) -> void:
	var bus := AudioServer.get_bus_index(WORLD_BUS)
	if _muffle == null:
		_muffle = AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter
	# Sweep on a log scale, so the change is even to the ear.
	_muffle.cutoff_hz = exp(lerpf(log(AIR_CUTOFF), log(WATER_CUTOFF), amount))
	AudioServer.set_bus_volume_db(bus, amount * (WATER_DUCK_WEB_DB if OS.has_feature("web") else WATER_DUCK_DB))


## Each wave crashes at the break line and washes up the sand a moment later,
## heard from the stretch of shore nearest the hatchling.
func _waves(at: Vector3) -> void:
	var p := sea.phase()
	if _last_phase >= 0.0:
		if _crossed(_last_phase, p, Sea.BREAK_PHASE):
			var crash := Vector3(at.x, Sea.BASE_LEVEL, Sea.break_line(at.x))
			_play_at(_pick(CRASHES), crash, 2.0, _rng.randf_range(0.92, 1.06), 12.0, 150.0)
		if _crossed(_last_phase, p, Sea.BREAK_PHASE + SWASH_DELAY):
			var edge := Vector3(at.x, Sea.BASE_LEVEL, _waterline_z(at.x, at.z))
			_play_at(_pick(SWASHES), edge, -2.0, _rng.randf_range(0.9, 1.1), 4.0, 60.0)
	_last_phase = p


static func _crossed(before: float, now: float, mark: float) -> bool:
	if now >= before:
		return before < mark and now >= mark
	return before < mark or now >= mark


## Where the water currently meets the sand, walking seaward from [param z].
func _waterline_z(x: float, z: float) -> float:
	var level := sea.level()
	var probe := minf(z, Sea.SHORE_Z + 8.0)
	while probe > Beach.Z_MIN + 1.0 and beach.height_at(x, probe) > level:
		probe -= 0.5
	return probe


## Listens to a hazard's `sound(kind, at)` signal.
func listen_to(source: Object) -> void:
	source.connect(&"sound", _on_sound)


func _on_sound(kind: StringName, at: Vector3) -> void:
	match kind:
		&"gull":
			_play_at(_pick(GULLS), at, 0.0, _rng.randf_range(0.9, 1.1), 14.0, 120.0)
		&"wings":
			_play_at(_pick(WINGS), at, -2.0, _rng.randf_range(0.9, 1.1), 3.0, 40.0)
		&"crab_rush":
			_play_at(SCUTTLE, at, -4.0, _rng.randf_range(0.9, 1.2), 1.2, 25.0)
		&"crab_dig":
			_play_at(SCRAPE, at, -6.0, 0.6, 1.0, 20.0)
		&"fish_lunge":
			_play_at(_pick(SPLASHES), at, -10.0, _rng.randf_range(1.2, 1.5), 2.0, 40.0)
		&"fish_strike":
			_play_at(_pick(SPLASHES), at, -4.0, _rng.randf_range(0.9, 1.1), 3.0, 40.0)
		&"step":
			_play_at(FOOTSTEP, at, -6.0, _rng.randf_range(0.85, 1.15), 2.0, 30.0)
		&"shutter":
			_play_at(SHUTTER, at, -10.0, _rng.randf_range(0.95, 1.05), 2.0, 25.0)


## The player's hatchling reaches the water, or is rolled over by a wave.
func splash(at: Vector3, big: bool) -> void:
	_play_at(_pick(SPLASHES), at, -2.0 if big else -9.0, _rng.randf_range(0.85, 1.0) if big else 1.35, 2.0)


func play_ui(stream: AudioStream, volume_db := -6.0) -> void:
	_ui.stream = stream
	_ui.volume_db = volume_db
	_ui.play()


func reached_sea() -> void:
	play_ui(CHIME_SEA, -8.0)


func lost() -> void:
	play_ui(LOST_TONE, -10.0)


## Fades in [param stream] on the music bus, after fading out what was playing.
func play_music(stream: AudioStream, fade := 2.0, volume_db := -8.0) -> void:
	var tween := _music_tween()
	if _music.playing:
		tween.tween_property(_music, "volume_db", -60.0, fade * 0.5)
	tween.tween_callback(func() -> void:
		_music.stream = stream
		_music.volume_db = -60.0
		_music.play())
	tween.tween_property(_music, "volume_db", volume_db, fade)


## Lets the music play on for [param delay] seconds, then fades it out.
func stop_music(fade := 2.0, delay := 0.0) -> void:
	if not _music.playing:
		return
	var tween := _music_tween()
	tween.tween_interval(delay)
	# Ease in: the fade starts gently and falls away at the end.
	tween.tween_property(_music, "volume_db", -60.0, fade).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_music.stop)


## One music change at a time: a new one replaces a fade still running.
func _music_tween() -> Tween:
	if _music_fade != null:
		_music_fade.kill()
	_music_fade = create_tween()
	_music_fade.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return _music_fade


## The ending's deep sea: the beach falls silent; the open water and its music
## are heard.
func enter_deep_sea() -> void:
	_deep = true
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for player: AudioStreamPlayer in _beds.values():
		tween.parallel().tween_property(player, "volume_db", -60.0, 1.2)
	tween.tween_callback(func() -> void:
		for player: AudioStreamPlayer in _beds.values():
			player.stop()
		for voice in _voices:
			voice.stop())
	_muffle_world(0.0)
	if not _underwater.playing:
		_underwater.play()
	_underwater.volume_db = -30.0
	create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(_underwater, "volume_db", -12.0, 2.5)
	play_music(DEEP_MUSIC, 3.0, -5.0)


## Stops every sound, gives the mixer a moment to let go of them, then quits.
## Streams still playing at the moment the game quits are left behind in the
## audio server (reported as leaked resources).
static func quit_cleanly(tree: SceneTree) -> void:
	for player: Node in tree.root.find_children("*", "AudioStreamPlayer", true, false):
		(player as AudioStreamPlayer).stop()
	for player: Node in tree.root.find_children("*", "AudioStreamPlayer3D", true, false):
		(player as AudioStreamPlayer3D).stop()
	await tree.create_timer(0.1, true, false, true).timeout
	tree.quit()


func _pick(streams: Array[AudioStream]) -> AudioStream:
	return streams[_rng.randi_range(0, streams.size() - 1)]


func _play_at(stream: AudioStream, at: Vector3, volume_db: float, pitch: float, unit_size: float,
		max_distance := 60.0) -> void:
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stop()
	voice.stream = stream
	voice.global_position = at
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.unit_size = unit_size
	voice.max_distance = max_distance
	voice.play()
