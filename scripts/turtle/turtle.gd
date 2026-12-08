class_name Turtle
extends Node3D
## A hatchling crawling from the nest to the sea.
##
## Movement is integrated on the beach's height grid instead of a physics engine,
## which keeps it cheap enough for a whole clutch later. A controller (the player
## or the autopilot) sets [member throttle], [member steer] and [member sprint]
## every physics tick.

signal emerged
signal tired_changed(is_tired: bool)
signal reached_sea

enum State { BURIED, EMERGING, CRAWLING, IN_SEA }

const RADIUS := 0.028
const CRAWL_SPEED := 0.22       # m/s on flat dry sand
const SPRINT_FACTOR := 1.7
const FIRM_SAND_FACTOR := 1.25  # damp sand below the wave line is easier going
const STROKES_PER_SECOND := 1.5
const TURN_RATE := 2.2          # rad/s
const STAMINA_CRAWL := 1.0 / 55.0
const STAMINA_SPRINT := 1.0 / 14.0
const STAMINA_REGEN := 1.0 / 5.0
const RECOVER_AT := 0.45
const EMERGE_TIME := 2.5
const BURIED_DEPTH := 0.05
const WET_DEPTH := 0.012        # water this deep over the sand counts as the sea
const SWIM_SPEED := 0.45
const SCRAPE := preload("res://audio/sand_scrape.res")

var beach: Beach
var sea: Sea
var state := State.BURIED
## Position on the beach as (x, z).
var pos := Vector2.ZERO
## Facing angle around +Y; 0 faces the sea (-Z).
var heading := 0.0
var stamina := 1.0
var tired := false
var rests := 0
## Seconds from leaving the nest until reaching the sea.
var crawl_time := 0.0
var distance := 0.0

var throttle := 0.0
var steer := 0.0  # +1 turns right
var sprint := false

## Crawl strokes so far (fractional), and how hard it is crawling (0–1).
var stroke := 0.0
var effort := 0.0
## Only the player's hatchling makes stroke sounds.
var audible := false
var _speed := 0.0
var _emerge_t := 0.0
var _up := Vector3.UP
var _height := 0.0
var _scrape: AudioStreamPlayer
var _last_stroke := 0

@onready var model: TurtleModel = $Model


func setup(p_beach: Beach, p_sea: Sea, start: Vector2, start_heading: float) -> void:
	beach = p_beach
	sea = p_sea
	pos = start
	heading = start_heading
	_height = beach.height_at(pos.x, pos.y) - BURIED_DEPTH
	_up = beach.normal_at(pos.x, pos.y)
	_apply_transform()
	visible = false
	if audible:
		_scrape = AudioStreamPlayer.new()
		_scrape.stream = SCRAPE
		_scrape.volume_db = -16.0
		add_child(_scrape)


func emerge() -> void:
	state = State.EMERGING
	_emerge_t = 0.0
	visible = true


func forward_2d() -> Vector2:
	return Vector2(-sin(heading), -cos(heading))


func is_crawling() -> bool:
	return state == State.CRAWLING


func _physics_process(delta: float) -> void:
	match state:
		State.EMERGING:
			_emerge_t += delta
			var t := clampf(_emerge_t / EMERGE_TIME, 0.0, 1.0)
			effort = 0.6
			stroke += delta * 2.5
			_height = beach.height_at(pos.x, pos.y) - BURIED_DEPTH * (1.0 - smoothstep(0.0, 1.0, t))
			if t >= 1.0:
				state = State.CRAWLING
				emerged.emit()
		State.CRAWLING:
			_crawl(delta)
		State.IN_SEA:
			_swim(delta)
	_apply_transform()
	var mode := TurtleModel.Mode.SWIM if state == State.IN_SEA \
			else (TurtleModel.Mode.REST if tired else TurtleModel.Mode.CRAWL)
	model.animate(mode, stroke, effort, delta)


func _crawl(delta: float) -> void:
	crawl_time += delta
	var moving := throttle > 0.1 and not tired
	heading -= steer * TURN_RATE * (1.0 if moving else 0.7) * delta
	var forward := forward_2d()
	var target_speed := 0.0
	if moving:
		var sprinting := sprint and stamina > 0.0
		var grade := beach.gradient_at(pos.x, pos.y).dot(forward)
		var slope_factor := clampf(1.0 - grade * 4.0, 0.3, 1.25)
		var firm := beach.height_at(pos.x, pos.y) < Sea.max_level() + 0.02
		target_speed = CRAWL_SPEED * throttle * slope_factor * beach.slow_factor(pos) \
				* (SPRINT_FACTOR if sprinting else 1.0) * (FIRM_SAND_FACTOR if firm else 1.0)
		stroke += STROKES_PER_SECOND * (1.4 if sprinting else 1.0) * delta
		stamina -= (STAMINA_SPRINT if sprinting else STAMINA_CRAWL) * delta
	else:
		stamina += STAMINA_REGEN * delta
		# Let the flippers come to rest at the end of a stroke.
		stroke = move_toward(stroke, roundf(stroke), delta)
	stamina = clampf(stamina, 0.0, 1.0)
	if not tired and stamina <= 0.0:
		tired = true
		rests += 1
		tired_changed.emit(true)
	elif tired and stamina >= RECOVER_AT:
		tired = false
		tired_changed.emit(false)

	_speed = lerpf(_speed, target_speed, 1.0 - exp(-8.0 * delta))
	effort = lerpf(effort, 1.0 if moving else 0.0, 1.0 - exp(-6.0 * delta))
	# Hatchlings move in lunges: fast during the power stroke, slow in between.
	var surge := 0.45 + 0.55 * (1.0 - cos(TAU * stroke))
	var before := pos
	pos = beach.resolve(pos + forward * _speed * surge * delta, RADIUS)
	distance += before.distance_to(pos)
	_height = beach.height_at(pos.x, pos.y)
	if _scrape != null and moving and int(stroke) != _last_stroke:
		_last_stroke = int(stroke)
		_scrape.pitch_scale = randf_range(0.85, 1.2)
		_scrape.play()

	if sea.depth_at(pos.x, pos.y) > WET_DEPTH:
		state = State.IN_SEA
		tired = false
		reached_sea.emit()


func _swim(delta: float) -> void:
	heading = lerp_angle(heading, 0.0, 1.0 - exp(-1.5 * delta))
	pos += forward_2d() * SWIM_SPEED * delta
	effort = 1.0
	_height = maxf(beach.height_at(pos.x, pos.y) + 0.004, sea.level() - 0.012)


func _apply_transform() -> void:
	var ground_up := beach.normal_at(pos.x, pos.y) if state != State.IN_SEA else Vector3.UP
	_up = _up.lerp(ground_up, 0.2).normalized()
	var forward := Vector3(-sin(heading), 0.0, -cos(heading))
	var right := forward.cross(_up).normalized()
	var back := right.cross(_up).normalized()
	transform = Transform3D(Basis(right, _up, back), Vector3(pos.x, _height, pos.y))
