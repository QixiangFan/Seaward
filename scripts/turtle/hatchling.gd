class_name Hatchling
extends RefCounted
## One hatchling of the clutch: where it is and what it is doing.
##
## Movement is integrated on the beach's height grid instead of a physics engine,
## which keeps a whole clutch cheap. A controller (the player, a sibling's
## instinct or the test autopilot) sets [member throttle], [member steer] and
## [member sprint] before each [method step].

signal emerged
signal tired_changed(is_tired: bool)
signal reached_sea
signal lost(cause: Cause)

enum State { BURIED, EMERGING, CRAWLING, IN_SEA, LOST, GONE }
enum Cause { NONE, LIGHTS }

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
## How hard the brightest direction turns a crawling hatchling (rad/s at most).
const PULL_RATE := 2.5
## Seconds a hatchling stays visible after it is lost or has swum off.
const LOST_WALK := 4.0
const SWIM_AWAY := 5.0
const SINK_TIME := 1.5
const SENSE_INTERVAL := 0.2

var id := 0
var beach: Beach
var sea: Sea
var lights: ShoreLights
var state := State.BURIED
var cause := Cause.NONE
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
## Individual differences: crawling speed and how strongly light pulls it.
var vigor := 1.0
var light_bias := 1.0

var throttle := 0.0
var steer := 0.0  # +1 turns right
var sprint := false

## What the hatchling's eyes say: the brightest direction (unit, x/z), how much
## of that brightness is artificial (0–1) and how clear the direction is (0–1).
var instinct := Vector2(0.0, -1.0)
var artificial := 0.0
var clarity := 1.0

## Animation state: crawl strokes so far (fractional), effort (0–1), swim beats.
var stroke := 0.0
var effort := 0.0
var swim_phase := 0.0
## Ground-aligned up vector and height of the body.
var up := Vector3.UP
var height := 0.0

var _speed := 0.0
var _timer := 0.0
var _sense_in := 0.0


func _init(p_beach: Beach, p_sea: Sea, p_lights: ShoreLights, start: Vector2, start_heading: float) -> void:
	beach = p_beach
	sea = p_sea
	lights = p_lights
	pos = start
	heading = start_heading
	height = beach.height_at(pos.x, pos.y) - BURIED_DEPTH
	up = beach.normal_at(pos.x, pos.y)
	_sense()


## Puts a hatchling that has not emerged yet somewhere else (for testing).
func place(start: Vector2, start_heading: float) -> void:
	pos = start
	heading = start_heading
	height = beach.height_at(pos.x, pos.y) - BURIED_DEPTH
	up = beach.normal_at(pos.x, pos.y)
	_sense()


func emerge() -> void:
	if state == State.BURIED:
		state = State.EMERGING
		_timer = 0.0


func forward_2d() -> Vector2:
	return Vector2(-sin(heading), -cos(heading))


## Heading that faces along [param direction] (x, z).
static func heading_towards(direction: Vector2) -> float:
	return atan2(-direction.x, -direction.y)


func is_crawling() -> bool:
	return state == State.CRAWLING


## Still on the beach and in play (emerging or crawling).
func is_active() -> bool:
	return state == State.EMERGING or state == State.CRAWLING


func is_visible() -> bool:
	return state != State.BURIED and state != State.GONE


func step(delta: float) -> void:
	match state:
		State.EMERGING:
			_timer += delta
			var t := clampf(_timer / EMERGE_TIME, 0.0, 1.0)
			effort = 0.6
			stroke += delta * 2.5
			height = beach.height_at(pos.x, pos.y) - BURIED_DEPTH * (1.0 - smoothstep(0.0, 1.0, t))
			if t >= 1.0:
				state = State.CRAWLING
				emerged.emit()
		State.CRAWLING:
			_crawl(delta)
		State.IN_SEA:
			_swim(delta)
		State.LOST:
			_wander_off(delta)
	if state != State.GONE:
		var ground_up := Vector3.UP if state == State.IN_SEA else beach.normal_at(pos.x, pos.y)
		up = up.lerp(ground_up, 1.0 - exp(-12.0 * delta)).normalized()


func _sense() -> void:
	var sensed := lights.sense(pos) if lights != null else Vector4(0.0, -1.0, 0.0, 1.0)
	instinct = Vector2(sensed.x, sensed.y)
	artificial = sensed.z
	clarity = sensed.w


func _crawl(delta: float) -> void:
	crawl_time += delta
	_sense_in -= delta
	if _sense_in <= 0.0:
		_sense_in = SENSE_INTERVAL
		_sense()
	var moving := throttle > 0.1 and not tired
	heading -= steer * TURN_RATE * (1.0 if moving else 0.7) * delta
	if moving:
		# Instinct: hatchlings turn towards the brightest part of the horizon.
		var error := wrapf(heading_towards(instinct) - heading, -PI, PI)
		heading += PULL_RATE * clarity * light_bias * sin(error) * delta
	var forward := forward_2d()
	var target_speed := 0.0
	if moving:
		var sprinting := sprint and stamina > 0.0
		var grade := beach.gradient_at(pos.x, pos.y).dot(forward)
		var slope_factor := clampf(1.0 - grade * 2.5, 0.45, 1.25)
		var firm := height < Sea.max_level() + 0.02
		target_speed = CRAWL_SPEED * vigor * throttle * slope_factor * beach.slow_factor(pos) \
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
	height = beach.height_at(pos.x, pos.y)

	if sea.depth_at(pos.x, pos.y) > WET_DEPTH:
		state = State.IN_SEA
		tired = false
		_timer = 0.0
		reached_sea.emit()
	elif beach.is_lost_zone(pos):
		state = State.LOST
		cause = Cause.LIGHTS
		tired = false
		_timer = 0.0
		lost.emit(cause)


## Moves the hatchling by [param offset] (pushed by a sibling), staying out of
## anything solid.
func nudge(offset: Vector2) -> void:
	pos = beach.resolve(pos + offset, RADIUS)


func _swim(delta: float) -> void:
	_timer += delta
	swim_phase += delta * 2.4
	heading = lerp_angle(heading, 0.0, 1.0 - exp(-1.5 * delta))
	pos += forward_2d() * SWIM_SPEED * delta
	effort = 1.0
	height = maxf(beach.height_at(pos.x, pos.y) + 0.004, sea.level() - 0.012)
	if _timer > SWIM_AWAY:
		height -= minf(1.0, (_timer - SWIM_AWAY) / SINK_TIME) * 0.08
		if _timer > SWIM_AWAY + SINK_TIME:
			state = State.GONE


## A lost hatchling keeps crawling towards the light until it is out of sight.
func _wander_off(delta: float) -> void:
	_timer += delta
	_sense()
	heading = lerp_angle(heading, heading_towards(instinct), 1.0 - exp(-2.0 * delta))
	stroke += STROKES_PER_SECOND * delta
	effort = 1.0
	pos += forward_2d() * CRAWL_SPEED * 0.8 * delta
	height = beach.height_at(pos.x, pos.y)
	if _timer > LOST_WALK:
		height -= minf(1.0, (_timer - LOST_WALK) / SINK_TIME) * 0.07
		if _timer > LOST_WALK + SINK_TIME:
			state = State.GONE


## Where and how the hatchling sits in the world.
func transform() -> Transform3D:
	var forward := Vector3(-sin(heading), 0.0, -cos(heading))
	var right := forward.cross(up).normalized()
	var back := right.cross(up).normalized()
	return Transform3D(Basis(right, up, back), Vector3(pos.x, height, pos.y))
