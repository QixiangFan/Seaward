extends Node3D
## Runs one night on the beach: the title shot, the clutch's crawl, losing a
## hatchling and carrying on as a sibling, reaching the sea, the look back at the
## rest of the clutch, and the end card. Owns the wiring between the world, the
## clutch, the player's turtle, the camera and the HUD.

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

## Set before reloading the scene so a restart skips the title.
static var skip_title := false

var phase := Phase.TITLE
var _player: Hatchling
var _controller: RefCounted
var _played := 1
var _made_it := false
var _outro_left := 0.0
var _overview_time := 0.0
var _started_at := 0
var _light_hint_shown := false

@onready var beach: Beach = $Beach
@onready var sea: Sea = $Sea
@onready var lights: ShoreLights = $ShoreLights
@onready var clutch: Clutch = $Clutch
@onready var turtle: Turtle = $Turtle
@onready var camera: ChaseCamera = $ChaseCamera
@onready var surf: SurfAudio = $SurfAudio
@onready var hud: Hud = $HUD
@onready var moon: DirectionalLight3D = $Moon


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for world_node: Node in [beach, sea, lights, clutch, turtle, camera, surf, moon]:
		world_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.time_scale = 1.0
	InputSetup.ensure_actions()
	_aim_moon()
	lights.sky_material = ($WorldEnvironment as WorldEnvironment).environment.sky.sky_material
	lights.lights_on = DevTools.value("lights", "on") != "off"

	var size := DevTools.value("clutch", str(Clutch.SIZE)).to_int()
	var seed_value := DevTools.value("seed", str(randi())).to_int()
	clutch.setup(size, seed_value, Beach.NESTS)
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
	surf.setup(sea, beach, camera)
	hud.restart_requested.connect(_restart)
	hud.resume_requested.connect(_set_paused.bind(false))
	hud.continue_requested.connect(_carry_on)
	hud.visible = not DevTools.has("hide-ui")

	if skip_title or DevTools.has("skip-title"):
		skip_title = false
		_start()
	else:
		hud.show_title(true)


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
		return TurtleControllers.Autopilot.new(h, beach)
	return TurtleControllers.Player.new(h)


## Listens to the hatchling the player now is.
func _watch(h: Hatchling) -> void:
	h.emerged.connect(_on_emerged)
	h.tired_changed.connect(_on_tired_changed)
	h.reached_sea.connect(_on_reached_sea)
	h.lost.connect(_on_lost)


func _unwatch(h: Hatchling) -> void:
	h.emerged.disconnect(_on_emerged)
	h.tired_changed.disconnect(_on_tired_changed)
	h.reached_sea.disconnect(_on_reached_sea)
	h.lost.disconnect(_on_lost)


func _start() -> void:
	phase = Phase.PLAYING
	_started_at = Time.get_ticks_msec()
	hud.show_title(false)
	camera.follow()
	clutch.start()
	_update_counts()


func _on_emerged() -> void:
	hud.show_play_ui(true)
	if _played == 1:
		hud.show_hint("INTRO_HINT", 7.0)


func _on_tired_changed(is_tired: bool) -> void:
	if is_tired and _player.rests == 1 and _played == 1:
		hud.show_hint("TIRED", 4.0)


func _on_reached_sea() -> void:
	DevTools.event("player reached the sea")
	phase = Phase.OUTRO
	_made_it = true
	_outro_left = OUTRO_TIME
	hud.show_play_ui(false)
	hud.hide_hint()
	camera.outro()


func _on_lost(_cause: Hatchling.Cause) -> void:
	DevTools.event("player lost at (%.1f, %.1f)" % [_player.pos.x, _player.pos.y])
	phase = Phase.LOSING
	hud.show_play_ui(false)
	hud.hide_hint()
	await hud.fade_to(1.0, LOSE_FADE).finished
	# Hold the night still while the card is read.
	get_tree().paused = true
	phase = Phase.CARD
	hud.show_lost_card("LOST_LIGHTS_TITLE", "FACT_LIGHTS", clutch.nearest_active(_player.pos) != null)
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
	_player = next
	_played += 1
	_controller.hatchling = next
	_watch(next)
	turtle.follow(next)
	camera.cut()
	hud.fade_to(0.0, 1.2)
	phase = Phase.PLAYING
	if next.is_crawling():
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
	hud.show_end(_made_it, clutch.hatchlings.size(), clutch.reached, clutch.lost, clutch.remaining(), _played)
	DevTools.finished({
		"result": "reached_sea" if _made_it else "lost",
		"hatchlings_played": _played,
		"clutch": clutch.hatchlings.size(),
		"reached": clutch.reached,
		"lost": clutch.lost,
		"still_out": clutch.remaining(),
		"lights": lights.lights_on,
		"crawl_time": snappedf(_player.crawl_time, 0.01),
		"rests": _player.rests,
		"end": [snappedf(_player.pos.x, 0.01), snappedf(_player.pos.y, 0.01)],
		"wall_seconds": snappedf((Time.get_ticks_msec() - _started_at) / 1000.0, 0.01),
	})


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
	if phase == Phase.PLAYING and not get_tree().paused and _player.is_crawling():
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
			# Crawling well away from the sea while the lights pull: say so, once.
			if not _light_hint_shown and _player.is_crawling() and _player.effort > 0.5 \
					and _player.artificial > 0.42 and absf(wrapf(_player.heading, -PI, PI)) > 1.0:
				_light_hint_shown = true
				DevTools.event("light hint")
				hud.show_hint("LIGHT_HINT", 7.0)
		Phase.OUTRO:
			_outro_left -= delta
			if _outro_left <= 0.0:
				_begin_overview()
		Phase.OVERVIEW:
			camera.overview_x = lerpf(camera.overview_x, _crawling_centre_x(), 1.0 - exp(-0.5 * delta))
			_overview_time += delta / Engine.time_scale
			if clutch.remaining() == 0 or _overview_time > OVERVIEW_LIMIT:
				_finish()


func _unhandled_input(event: InputEvent) -> void:
	match phase:
		Phase.TITLE:
			var click: bool = event is InputEventMouseButton and event.pressed
			if click or event.is_action_pressed(&"confirm") or event.is_action_pressed(&"crawl"):
				get_viewport().set_input_as_handled()
				_start()
		Phase.PLAYING, Phase.OUTRO, Phase.OVERVIEW:
			if event.is_action_pressed(&"pause"):
				get_viewport().set_input_as_handled()
				_set_paused(not get_tree().paused)
			elif phase == Phase.OVERVIEW and event.is_action_pressed(&"confirm"):
				get_viewport().set_input_as_handled()
				Engine.time_scale = OVERVIEW_FAST


func _notification(what: int) -> void:
	# Pause when the window or browser tab loses focus mid-crawl.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and phase == Phase.PLAYING \
			and not DevTools.automated():
		_set_paused(true)


func _set_paused(on: bool) -> void:
	get_tree().paused = on
	hud.show_pause(on)


func _restart() -> void:
	skip_title = true
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().reload_current_scene()
