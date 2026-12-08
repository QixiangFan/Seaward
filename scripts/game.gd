extends Node3D
## Runs one night on the beach: the title shot, the crawl, reaching the sea and the
## end card. Owns the wiring between the world, the hatchling, the camera and the HUD.

enum Phase { TITLE, PLAYING, OUTRO, WON }

const OUTRO_TIME := 4.5
## The moon hangs low over the sea, a little to the left of straight ahead.
const MOON_ELEVATION_DEG := 21.0
const MOON_AZIMUTH_DEG := 14.0

## Set before reloading the scene so a restart skips the title.
static var skip_title := false

var phase := Phase.TITLE
var _controller: RefCounted
var _outro_left := 0.0
var _started_at := 0

@onready var beach: Beach = $Beach
@onready var sea: Sea = $Sea
@onready var turtle: Turtle = $Turtle
@onready var camera: ChaseCamera = $ChaseCamera
@onready var surf: SurfAudio = $SurfAudio
@onready var hud: Hud = $HUD
@onready var moon: DirectionalLight3D = $Moon


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for world_node: Node in [beach, sea, turtle, camera, surf, moon]:
		world_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	InputSetup.ensure_actions()
	_aim_moon()

	var start := Beach.NEST
	if DevTools.has("start"):
		var parts := DevTools.value("start").split(",")
		start = Vector2(parts[0].to_float(), parts[1].to_float())
	turtle.audible = true
	turtle.setup(beach, sea, start, deg_to_rad(DevTools.value("heading", "0").to_float()))
	turtle.emerged.connect(_on_emerged)
	turtle.tired_changed.connect(_on_tired_changed)
	turtle.reached_sea.connect(_on_reached_sea)
	if DevTools.has("autopilot"):
		_controller = TurtleControllers.Autopilot.new(turtle, beach)
	else:
		_controller = TurtleControllers.Player.new(turtle)

	camera.setup(turtle, beach, sea)
	surf.setup(sea, beach, camera)
	hud.restart_requested.connect(_restart)
	hud.resume_requested.connect(_set_paused.bind(false))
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


func _start() -> void:
	phase = Phase.PLAYING
	_started_at = Time.get_ticks_msec()
	hud.show_title(false)
	camera.follow()
	turtle.emerge()


func _on_emerged() -> void:
	hud.show_play_ui(true)
	hud.show_hint("INTRO_HINT", 7.0)


func _on_tired_changed(is_tired: bool) -> void:
	if is_tired and turtle.rests == 1:
		hud.show_hint("TIRED", 4.0)


func _on_reached_sea() -> void:
	phase = Phase.OUTRO
	_outro_left = OUTRO_TIME
	hud.show_play_ui(false)
	camera.outro()


func _physics_process(delta: float) -> void:
	# Main is the parent of the turtle, so this runs before the turtle moves.
	if phase == Phase.PLAYING and not get_tree().paused and turtle.is_crawling():
		_controller.update(delta)


func _process(delta: float) -> void:
	match phase:
		Phase.PLAYING:
			hud.set_stamina(turtle.stamina, turtle.tired)
		Phase.OUTRO:
			if get_tree().paused:
				return
			_outro_left -= delta
			if _outro_left <= 0.0:
				phase = Phase.WON
				hud.show_end(turtle.crawl_time, turtle.rests)
				DevTools.finished({
					"result": "reached_sea",
					"crawl_time": snappedf(turtle.crawl_time, 0.01),
					"distance": snappedf(turtle.distance, 0.01),
					"rests": turtle.rests,
					"end": [snappedf(turtle.pos.x, 0.01), snappedf(turtle.pos.y, 0.01)],
					"wall_seconds": snappedf((Time.get_ticks_msec() - _started_at) / 1000.0, 0.01),
				})


func _unhandled_input(event: InputEvent) -> void:
	match phase:
		Phase.TITLE:
			var click: bool = event is InputEventMouseButton and event.pressed
			if click or event.is_action_pressed(&"confirm") or event.is_action_pressed(&"crawl"):
				get_viewport().set_input_as_handled()
				_start()
		Phase.PLAYING, Phase.OUTRO:
			if event.is_action_pressed(&"pause"):
				get_viewport().set_input_as_handled()
				_set_paused(not get_tree().paused)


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
	get_tree().paused = false
	get_tree().reload_current_scene()
