extends Node3D
## Runs one night on the beach: the title shot, the clutch's crawl, losing a
## hatchling and carrying on as a sibling, the swim out through the surf, the look
## back at the rest of the clutch, and the ending. Owns the wiring between the
## world, the night's clock, the predators, the visitors, the clutch, the
## player's turtle, the camera and the HUD. Which night it is (the beach, how
## hard, what protections) comes from NightPlan; menus reload the scene to start
## another.

enum Phase { TITLE, PLAYING, LOSING, CARD, OUTRO, OVERVIEW, END }

const OUTRO_TIME := 4.5
const LOSE_FADE := 2.2
## Time-lapse speeds while watching the rest of the clutch, and the longest it
## may take (real seconds).
const OVERVIEW_SPEED := 5.0
const OVERVIEW_FAST := 8.0
const OVERVIEW_LIMIT := 40.0
## The moon hangs low over the sea, a little to the left of straight ahead.
const MOON_ELEVATION_DEG := 21.0
const MOON_AZIMUTH_DEG := 14.0
## Watching a predator take the player's hatchling before the screen fades.
const TAKEN_WATCH := 1.0
## The card for each way of being lost: title, fact.
const CARDS := {
	Hatchling.Cause.LIGHTS: ["LOST_LIGHTS_TITLE", "FACT_LIGHTS"],
	Hatchling.Cause.CRAB: ["LOST_CRAB_TITLE", "FACT_CRAB"],
	Hatchling.Cause.BIRD: ["LOST_BIRD_TITLE", "FACT_BIRD"],
	Hatchling.Cause.TRAPPED: ["LOST_TRAPPED_TITLE", "FACT_HOLES"],
	Hatchling.Cause.TANGLED: ["LOST_TANGLED_TITLE", "FACT_LITTER"],
	Hatchling.Cause.SUN: ["LOST_SUN_TITLE", "FACT_SUN"],
	Hatchling.Cause.FISH: ["LOST_FISH_TITLE", "FACT_FISH"],
	Hatchling.Cause.TRAMPLED: ["LOST_TRAMPLED_TITLE", "FACT_TORCHES"],
}
## How far from a burrow the crab's eyes are worth pointing out (m), and from
## a fish.
const EYES_HINT_REACH := 3.2
const FISH_HINT_REACH := 2.5
## How close a lit torch is worth pointing out (m).
const TORCH_HINT_REACH := 7.0

## Set before reloading the scene so a restart skips the title.
static var skip_title := false
## Set before reloading the scene, which then fades in from black.
static var reloaded := false

var phase := Phase.TITLE
var _player: Hatchling
var _controller: RefCounted
var _played := 1
var _made_it := false
var _outro_left := 0.0
var _overview_time := 0.0
var _started_at := 0
var _hints_shown := {}
var _slipping_for := 0.0
var _restarting := false
var _seed := 0

@onready var beach: Beach = $Beach
@onready var sea: Sea = $Sea
@onready var lights: ShoreLights = $ShoreLights
@onready var clutch: Clutch = $Clutch
@onready var turtle: Turtle = $Turtle
@onready var camera: ChaseCamera = $ChaseCamera
@onready var sound: SoundScape = $Sound
@onready var hud: Hud = $HUD
@onready var moon: DirectionalLight3D = $Moon
@onready var night: Night = $Night
@onready var crabs: GhostCrabs = $GhostCrabs
@onready var birds: Seabirds = $Seabirds
@onready var fish: PredatorFish = $PredatorFish
@onready var visitors: Visitors = $Visitors


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	Settings.load_once()
	Settings.apply()
	for world_node: Node in [beach, sea, lights, night, crabs, birds, fish, visitors, clutch, turtle, camera, moon]:
		world_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.time_scale = 1.0
	get_viewport().disable_3d = false
	InputSetup.ensure_actions()
	_aim_moon()
	# The dawn recolours the environment and sky; work on a copy, because the
	# scene's own is shared with the next run after a restart.
	var world := $WorldEnvironment as WorldEnvironment
	world.environment = world.environment.duplicate(true)
	var environment := world.environment
	lights.sky_material = environment.sky.sky_material
	lights.lights_on = DevTools.value("lights", "on") != "off" and not NightPlan.lights_off
	night.environment = environment
	night.sky_material = environment.sky.sky_material
	night.light = moon
	night.lights = lights
	night.time = DevTools.value("night-start", "0").to_float()

	var size := DevTools.value("clutch", str(Clutch.SIZE)).to_int()
	_seed = NightPlan.seed_value if NightPlan.seed_value >= 0 else DevTools.value("seed", str(randi())).to_int()
	clutch.setup(size, _seed, Beach.NESTS)
	clutch.focus = camera
	clutch.counts_changed.connect(_update_counts)
	_player = clutch.player
	if DevTools.has("start") or DevTools.has("heading"):
		var start := Beach.NEST
		if DevTools.has("start"):
			var parts := DevTools.value("start").split(",")
			start = Vector2(parts[0].to_float(), parts[1].to_float())
		_player.place(start, deg_to_rad(DevTools.value("heading", "0").to_float()))
	_controller = _make_controller(_player)
	_watch(_player)
	turtle.follow(_player)

	camera.setup(turtle, beach, sea)
	# The sound stays live while paused, so the night is still heard behind the cards.
	sound.setup(sea, beach, night, turtle)
	for source: Node in [crabs, birds, fish, visitors]:
		sound.listen_to(source)
	hud.start_requested.connect(func() -> void:
		if phase == Phase.TITLE:
			_start())
	hud.protect_requested.connect(_protect_night)
	hud.new_night_requested.connect(_new_night)
	hud.title_requested.connect(_to_title)
	hud.restart_requested.connect(_restart)
	hud.resume_requested.connect(_set_paused.bind(false))
	hud.continue_requested.connect(_carry_on)
	hud.deep_sea_started.connect(_on_deep_sea)
	hud.visible = not DevTools.has("hide-ui")

	if reloaded:
		# Come back in from the black the last run faded to.
		hud.fade_from_black(0.8)
		reloaded = false
	if skip_title or DevTools.has("skip-title"):
		skip_title = false
		_start()
	else:
		hud.show_title(true)
		sound.play_music(SoundScape.TITLE_MUSIC, 1.5, -9.0)
		if DevTools.has("panel"):
			hud.open_panel_named(DevTools.value("panel"))
	if DevTools.has("ending"):
		_jump_to_ending.call_deferred(DevTools.value("ending"))


func _aim_moon() -> void:
	var elevation := deg_to_rad(MOON_ELEVATION_DEG)
	var azimuth := deg_to_rad(MOON_AZIMUTH_DEG)
	var toward_moon := Vector3(-sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation))
	# A directional light shines along its -Z axis, i.e. away from the moon.
	moon.look_at_from_position(toward_moon * 10.0, Vector3.ZERO, Vector3.UP)


func _make_controller(h: Hatchling) -> RefCounted:
	if DevTools.has("autopilot"):
		if DevTools.value("autopilot") == "naive":
			return TurtleControllers.Naive.new(h)
		return TurtleControllers.Autopilot.new(h, beach, crabs, birds, fish, visitors)
	return TurtleControllers.Player.new(h)


## Listens to the hatchling the player now is.
func _watch(h: Hatchling) -> void:
	h.emerged.connect(_on_emerged)
	h.tired_changed.connect(_on_tired_changed)
	h.tangled_changed.connect(_on_tangled_changed)
	h.entered_water.connect(_on_entered_water)
	h.tumbled.connect(_on_tumbled)
	h.reached_sea.connect(_on_reached_sea)
	h.lost.connect(_on_lost)


func _unwatch(h: Hatchling) -> void:
	h.emerged.disconnect(_on_emerged)
	h.tired_changed.disconnect(_on_tired_changed)
	h.tangled_changed.disconnect(_on_tangled_changed)
	h.entered_water.disconnect(_on_entered_water)
	h.tumbled.disconnect(_on_tumbled)
	h.reached_sea.disconnect(_on_reached_sea)
	h.lost.disconnect(_on_lost)


func _start() -> void:
	phase = Phase.PLAYING
	_started_at = Time.get_ticks_msec()
	# A new night is as hard as the settings say; a protected one is as hard as
	# the night it is compared with. (Scripted runs set theirs with --difficulty.)
	if not NightPlan.is_protected() and not DevTools.automated():
		NightPlan.difficulty = Settings.difficulty
	Difficulty.apply_to(_player, NightPlan.difficulty)
	night.length_scale = Difficulty.NIGHT[NightPlan.difficulty]
	hud.show_title(false)
	# The title music carries over the first moments on the beach, then leaves
	# the night to itself. (In a browser this is the first music heard: sound
	# only starts with the click or key press that starts the game.)
	sound.stop_music(9.0, 5.0)
	camera.follow()
	clutch.start()
	_update_counts()


func _on_emerged() -> void:
	hud.show_play_ui(true)
	if _played == 1:
		hud.show_hint("PROTECTED_HINT" if NightPlan.is_protected() else "INTRO_HINT", 7.0)


func _on_tired_changed(is_tired: bool) -> void:
	if is_tired and _player.rests == 1 and _played == 1 and _player.tangle <= 0.0 and _player.is_crawling():
		hud.show_hint("TIRED", 4.0)


func _on_entered_water() -> void:
	DevTools.event("player in the water")
	sound.splash(turtle.global_position, false)
	_hint_once("SURF_HINT", 8.0, true)


func _on_tumbled() -> void:
	DevTools.event("player rolled over by a wave")
	sound.splash(turtle.global_position, true)
	if _player.tumbles >= 1:
		_hint_once("TUMBLE_HINT", 6.0, true)


func _on_tangled_changed(is_tangled: bool) -> void:
	if is_tangled:
		DevTools.event("player tangled")
		hud.show_hint("TANGLE_HINT", 6.0)
	else:
		DevTools.event("player free after %.1f s" % _player.tangled_time)
		hud.hide_hint()


## Shows the hint [param key] unless it has been shown this night already. One
## that is not [param urgent] waits until the hint on screen has been read.
func _hint_once(key: String, seconds: float, urgent := false) -> void:
	if _hints_shown.has(key) or (hud.is_hint_showing() and not urgent):
		return
	_hints_shown[key] = true
	DevTools.event("hint " + key)
	hud.show_hint(key, seconds)


func _on_reached_sea() -> void:
	DevTools.event("player reached the sea (%d tumbles, %.0f s in the surf)" % [_player.tumbles, _player.swim_time])
	phase = Phase.OUTRO
	_made_it = true
	sound.reached_sea()
	_outro_left = OUTRO_TIME
	hud.show_play_ui(false)
	hud.show_hint("FRENZY_HINT", OUTRO_TIME)
	camera.outro()


func _on_lost(cause: Hatchling.Cause) -> void:
	DevTools.event("player lost (%s) at (%.1f, %.1f)" % [_cause_name(cause), _player.pos.x, _player.pos.y])
	phase = Phase.LOSING
	sound.lost()
	hud.show_play_ui(false)
	hud.hide_hint()
	if cause in [Hatchling.Cause.CRAB, Hatchling.Cause.BIRD, Hatchling.Cause.FISH, Hatchling.Cause.TRAMPLED]:
		# Back off enough to see what happens: a gull carries its catch high.
		match cause:
			Hatchling.Cause.BIRD:
				camera.hold(1.6, 0.45)
			Hatchling.Cause.FISH:
				camera.hold(0.9, 0.35)
			_:
				camera.hold(0.55, 0.2)
		await get_tree().create_timer(TAKEN_WATCH).timeout
	await hud.fade_to(1.0, LOSE_FADE).finished
	# Hold the night still while the card is read.
	get_tree().paused = true
	phase = Phase.CARD
	var card: Array = CARDS.get(cause, CARDS[Hatchling.Cause.LIGHTS])
	hud.show_lost_card(card[0], card[1], clutch.nearest_active(_player.pos) != null)
	if DevTools.automated():
		await get_tree().create_timer(2.5).timeout
		_carry_on()


## After the lost card: become the nearest sibling still on the beach.
func _carry_on() -> void:
	if phase != Phase.CARD:
		return
	hud.hide_lost_card()
	get_tree().paused = false
	var next := clutch.nearest_active(_player.pos)
	if next == null:
		camera.overview()
		hud.fade_to(0.0, 1.5)
		_finish()
		return
	_unwatch(_player)
	clutch.set_player(next)
	Difficulty.apply_to(next, NightPlan.difficulty)
	_player = next
	_played += 1
	_controller.hatchling = next
	_watch(next)
	turtle.follow(next)
	camera.cut()
	hud.fade_to(0.0, 1.2)
	phase = Phase.PLAYING
	if next.can_move():
		hud.show_play_ui(true)


func _begin_overview() -> void:
	if clutch.remaining() == 0:
		_finish()
		return
	DevTools.event("overview")
	phase = Phase.OVERVIEW
	_overview_time = 0.0
	camera.overview_x = _crawling_centre_x()
	camera.overview()
	Engine.time_scale = OVERVIEW_SPEED
	hud.show_hint("OVERVIEW_HINT", 600.0)


func _finish() -> void:
	phase = Phase.END
	Engine.time_scale = 1.0
	var compare: Dictionary = Settings.first_night if NightPlan.is_protected() else {}
	hud.show_end(_made_it, clutch.hatchlings.size(), clutch.reached, clutch.lost_by, clutch.remaining(), _played,
			compare)
	var causes := {}
	for cause: Hatchling.Cause in clutch.lost_by:
		causes[_cause_name(cause)] = clutch.lost_by[cause]
	# Remember an unprotected night, to compare a protected one with.
	if not NightPlan.is_protected() and not DevTools.automated():
		Settings.first_night = {
			"seed": _seed, "difficulty": NightPlan.difficulty, "total": clutch.hatchlings.size(),
			"reached": clutch.reached, "lost_by": causes,
		}
		Settings.save()
	DevTools.finished({
		"result": "reached_sea" if _made_it else "lost",
		"hatchlings_played": _played,
		"clutch": clutch.hatchlings.size(),
		"reached": clutch.reached,
		"lost": clutch.lost,
		"causes": causes,
		"still_out": clutch.remaining(),
		"night_time": snappedf(night.time, 0.1),
		"lights": lights.lights_on,
		"protected": [NightPlan.lights_off, NightPlan.flat, NightPlan.clean, NightPlan.careful],
		"difficulty": NightPlan.difficulty,
		"crawl_time": snappedf(_player.crawl_time, 0.01),
		"swim_time": snappedf(_player.swim_time, 0.01),
		"tumbles": _player.tumbles,
		"rests": _player.rests,
		"end": [snappedf(_player.pos.x, 0.01), snappedf(_player.pos.y, 0.01)],
		"wall_seconds": snappedf((Time.get_ticks_msec() - _started_at) / 1000.0, 0.01),
	})


static func _cause_name(cause: Hatchling.Cause) -> String:
	return (Hatchling.Cause.keys()[cause] as String).to_lower()


## The ending has moved on to the deep sea: the beach is out of sight, so hold
## it still, stop drawing it and let the beach fall silent.
func _on_deep_sea() -> void:
	get_tree().paused = true
	get_viewport().disable_3d = true
	sound.enter_deep_sea()


## --ending=numbers|deep|actions: shows that page of the ending straight away.
func _jump_to_ending(page: String) -> void:
	# Wait until the hatchling is out and its first hints have gone.
	await get_tree().create_timer(3.0).timeout
	_finish()
	if page == "deep" or page == "actions":
		hud.skip_to(page)


## Average x of the siblings still crawling, nearest the sea counting most.
func _crawling_centre_x() -> float:
	var sum := 0.0
	var weight := 0.0
	for h in clutch.hatchlings:
		if h.is_crawling():
			var w := 1.0 + maxf(0.0, -h.pos.y) * 0.2
			sum += h.pos.x * w
			weight += w
	return sum / weight if weight > 0.0 else camera.overview_x


func _update_counts() -> void:
	if phase != Phase.TITLE:
		hud.set_counts(clutch.reached, clutch.lost, clutch.remaining())


func _physics_process(delta: float) -> void:
	# Main is the parent of the clutch, so this runs before the hatchlings move.
	if phase == Phase.PLAYING and not get_tree().paused and _player.can_move():
		_controller.update(delta)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	match phase:
		Phase.PLAYING:
			hud.set_stamina(_player.stamina, _player.tired)
			var toward := Hatchling.heading_towards(_player.instinct)
			var right_of_heading := wrapf(_player.heading - toward, -PI, PI)
			hud.set_instinct(right_of_heading, _player.clarity, _player.artificial)
			_show_threat()
			_check_hints(delta)
		Phase.OUTRO:
			_outro_left -= delta
			if _outro_left <= 0.0:
				_begin_overview()
		Phase.OVERVIEW:
			camera.overview_x = lerpf(camera.overview_x, _crawling_centre_x(), 1.0 - exp(-0.5 * delta))
			_overview_time += delta / Engine.time_scale
			if clutch.remaining() == 0 or _overview_time > OVERVIEW_LIMIT:
				_finish()
	if phase != Phase.TITLE:
		hud.set_dawn(night.progress(), night.dawn())


## Glows at the screen edge on the side a fish is coming from, brighter once it
## lunges, so one coming from off screen is not a surprise.
func _show_threat() -> void:
	var at := fish.threat_to(_player)
	if at.x == INF:
		hud.set_threat(0.0, 0.0)
		return
	var basis := camera.global_basis
	var ahead := Vector2(-basis.z.x, -basis.z.z).normalized()
	var right := Vector2(basis.x.x, basis.x.z).normalized()
	var to := at - Vector2(camera.global_position.x, camera.global_position.z)
	var angle := atan2(to.dot(right), to.dot(ahead))
	var pulse := 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.012)
	var strength := (1.0 if fish.is_charging(_player) else 0.6) * pulse
	hud.set_threat(angle, strength * lerpf(0.5, 1.0, smoothstep(0.3, 0.8, absf(angle))))


## Points out each danger the first time the player meets it.
func _check_hints(delta: float) -> void:
	var h := _player
	hud.set_swimming(h.is_swimming())
	if h.is_swimming():
		if fish.threat_to(h).x != INF:
			_hint_once("FISH_RUN_HINT", 4.0, true)
		elif fish.any_near(h.pos, FISH_HINT_REACH):
			_hint_once("FISH_HINT", 7.0)
		return
	if not h.is_crawling():
		return
	# Crawling well away from the sea while the lights pull.
	if h.effort > 0.5 and h.artificial > 0.42 and absf(wrapf(h.heading, -PI, PI)) > 1.0:
		_hint_once("LIGHT_HINT", 7.0)
	_slipping_for = _slipping_for + delta if h.slipping else 0.0
	if _slipping_for > 0.5:
		_hint_once("HOLE_HINT", 6.0, true)
	if visitors.torch_near(h.pos, TORCH_HINT_REACH):
		_hint_once("TORCH_HINT", 7.0, true)
	if crabs.threat_to(h).x != INF:
		_hint_once("CRAB_RUN_HINT", 4.0, true)
	elif crabs.watching_near(h.pos, EYES_HINT_REACH):
		_hint_once("CRAB_EYES_HINT", 7.0)
	if birds.any_here():
		_hint_once("BIRD_HINT", 8.0)
	elif night.has_begun_dawn():
		_hint_once("DAWN_HINT", 6.0)


func _unhandled_input(event: InputEvent) -> void:
	match phase:
		Phase.PLAYING, Phase.OUTRO, Phase.OVERVIEW:
			if event.is_action_pressed(&"pause"):
				get_viewport().set_input_as_handled()
				_set_paused(not get_tree().paused)
			elif phase == Phase.OVERVIEW and event.is_action_pressed(&"confirm"):
				get_viewport().set_input_as_handled()
				Engine.time_scale = OVERVIEW_FAST


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		SoundScape.quit_cleanly(get_tree())
	# Pause when the window or browser tab loses focus mid-crawl.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and phase == Phase.PLAYING \
			and not DevTools.automated():
		_set_paused(true)


func _set_paused(on: bool) -> void:
	get_tree().paused = on
	hud.show_pause(on)


## This night again from the start.
func _restart() -> void:
	_reload(true)


## A new beach and clutch, with nothing protected.
func _new_night() -> void:
	NightPlan.new_beach()
	_reload(true)


## The remembered night's beach again, with these protections.
func _protect_night(lights_off: bool, flat: bool, clean: bool, careful: bool) -> void:
	NightPlan.protect(lights_off, flat, clean, careful)
	_reload(true)


func _to_title() -> void:
	NightPlan.new_beach()
	_reload(false)


func _reload(skip: bool) -> void:
	if _restarting:
		return
	_restarting = true
	sound.stop_music(0.5)
	await hud.fade_to(1.0, 0.5).finished
	skip_title = skip
	reloaded = true
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_viewport().disable_3d = false
	get_tree().reload_current_scene()
