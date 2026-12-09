class_name ChaseCamera
extends Camera3D
## Follows the hatchling from just behind and above it, at turtle height, so the
## beach looks as big as it must feel to a 5 cm animal. Also frames the title
## shot, the swim out to sea, and the look back at the beach from the water.

enum Mode { TITLE, FOLLOW, OUTRO, OVERVIEW, HOLD }

const BACK := 0.3
const UP := 0.085
const LOOK_AHEAD := 0.9
## In the water the camera sits further back and higher, to see the waves
## coming and the fish in the water ahead, and rides the swell more lazily.
const WET_BACK := 0.55
const WET_UP := 0.18
const WET_LOOK_AHEAD := 1.8
const WATER_CLEARANCE := 0.06
const MIN_CLEARANCE := 0.035
const BLEND_TIME := 2.5
## Title shot, relative to the nest.
const TITLE_EYE := Vector3(0.75, 0.42, 1.5)
const TITLE_LOOK := Vector3(-0.3, -0.25, -10.0)
## Looking back from the water's edge at the rest of the clutch crawling down
## the beach, with the lit shore behind them.
const OVERVIEW_Z := -25.8
const OVERVIEW_HEIGHT := 0.32
const OVERVIEW_LOOK_Z := -12.0

var mode := Mode.TITLE
## Where along the beach the overview looks (x); the game keeps it near the
## siblings still crawling.
var overview_x := 0.0
var turtle: Turtle
var beach: Beach
var sea: Sea

var _yaw := 0.0
var _blend := 0.0
## 0 on the sand, 1 in the water (eased).
var _wet := 0.0
var _clock := 0.0
var _eye := Vector3.ZERO
var _look := Vector3.ZERO
var _hold_from := Vector3.ZERO
var _hold_dir := Vector3.BACK
var _hold_distance := 0.5
var _hold_rise := 0.2


func setup(p_turtle: Turtle, p_beach: Beach, p_sea: Sea) -> void:
	turtle = p_turtle
	beach = p_beach
	sea = p_sea
	_yaw = turtle.heading()
	_eye = _title_eye()
	_look = _title_look()
	_place(_eye, _look)


func follow() -> void:
	mode = Mode.FOLLOW
	_blend = 0.0


## Jumps straight behind the turtle (after taking over a sibling).
func cut() -> void:
	mode = Mode.FOLLOW
	_blend = 1.0
	_yaw = turtle.heading()
	var eye_look := _follow_points()
	_eye = eye_look[0]
	_look = eye_look[1]
	_place(_eye, _look)


func outro() -> void:
	mode = Mode.OUTRO


func overview() -> void:
	mode = Mode.OVERVIEW


## Stops following and keeps the turtle in view while a predator takes it,
## easing back to [param distance] behind where it was and [param rise] up.
func hold(distance := 0.5, rise := 0.2) -> void:
	mode = Mode.HOLD
	_hold_from = turtle.global_position
	var back := _eye - _hold_from
	back.y = 0.0
	_hold_dir = back.normalized() if back.length_squared() > 1e-4 else Vector3.BACK
	_hold_distance = distance
	_hold_rise = rise


func _follow_points() -> Array[Vector3]:
	var forward := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var target := turtle.global_position
	var back := lerpf(BACK, WET_BACK, _wet)
	var up := lerpf(UP, WET_UP, _wet)
	var ahead := lerpf(LOOK_AHEAD, WET_LOOK_AHEAD, _wet)
	return [target - forward * back + Vector3.UP * up, target + forward * ahead + Vector3.UP * 0.02]


func _nest_point() -> Vector3:
	return Vector3(Beach.NEST.x, beach.height_at(Beach.NEST.x, Beach.NEST.y), Beach.NEST.y)


func _title_eye() -> Vector3:
	return _nest_point() + TITLE_EYE + Vector3(sin(_clock * 0.13) * 0.12, sin(_clock * 0.21) * 0.03, 0.0)


func _title_look() -> Vector3:
	return _nest_point() + TITLE_LOOK


func _process(delta: float) -> void:
	_clock += delta
	if turtle == null:
		return
	match mode:
		Mode.TITLE:
			_eye = _title_eye()
			_look = _title_look()
		Mode.FOLLOW:
			_blend = minf(1.0, _blend + delta / BLEND_TIME)
			_wet = move_toward(_wet, 1.0 if turtle.is_wet() else 0.0, delta / 1.5)
			# A wave rolling the hatchling over does not spin the view with it.
			if not turtle.is_tumbling():
				_yaw = lerp_angle(_yaw, turtle.heading(), 1.0 - exp(-3.0 * delta))
			var eye_look := _follow_points()
			var eye := eye_look[0]
			var look := eye_look[1]
			var k := smoothstep(0.0, 1.0, _blend)
			var follow_rate := 1.0 - exp(-9.0 * delta)
			var old_y := _eye.y
			_eye = _eye.lerp(_title_eye().lerp(eye, k), follow_rate if k >= 1.0 else 1.0)
			_look = _look.lerp(_title_look().lerp(look, k), follow_rate if k >= 1.0 else 1.0)
			if k >= 1.0 and _wet > 0.0:
				# Ride the swell up and down more slowly than the hatchling does.
				_eye.y = lerpf(_eye.y, lerpf(old_y, eye.y, 1.0 - exp(-5.0 * delta)), _wet)
		Mode.OUTRO:
			var target := turtle.global_position
			var eye := target + Vector3(0.0, 0.6, 1.4)
			var rate := 1.0 - exp(-0.8 * delta)
			_eye = _eye.lerp(eye, rate)
			_look = _look.lerp(target + Vector3(0.0, 0.0, -4.0), rate)
		Mode.OVERVIEW:
			var x := clampf(overview_x, -7.0, 10.0)
			var eye := Vector3(x - 1.0, Sea.BASE_LEVEL + OVERVIEW_HEIGHT, OVERVIEW_Z)
			var look := Vector3(x + 1.5, 0.75, OVERVIEW_LOOK_Z)
			var rate := 1.0 - exp(-0.7 * delta)
			_eye = _eye.lerp(eye, rate)
			_look = _look.lerp(look, rate)
		Mode.HOLD:
			var eye := _hold_from + _hold_dir * _hold_distance + Vector3.UP * _hold_rise
			_eye = _eye.lerp(eye, 1.0 - exp(-2.5 * delta))
			_look = _look.lerp(turtle.global_position, 1.0 - exp(-4.0 * delta))
	var ground := beach.height_at(_eye.x, _eye.z) + MIN_CLEARANCE
	if mode == Mode.OUTRO or mode == Mode.OVERVIEW:
		ground = maxf(ground, sea.surface_at(_eye.x, _eye.z) + 0.08)
	elif _wet > 0.0 or mode == Mode.HOLD:
		ground = maxf(ground, sea.surface_at(_eye.x, _eye.z) + WATER_CLEARANCE)
	_eye.y = maxf(_eye.y, ground)
	_place(_eye, _look)


func _place(eye: Vector3, look: Vector3) -> void:
	global_position = eye
	if not eye.is_equal_approx(look):
		look_at(look, Vector3.UP)
