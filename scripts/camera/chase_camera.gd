class_name ChaseCamera
extends Camera3D
## Follows the hatchling from just behind and above it, at turtle height, so the
## beach looks as big as it must feel to a 5 cm animal. Also frames the title
## shot and the swim out to sea.

enum Mode { TITLE, FOLLOW, OUTRO }

const BACK := 0.3
const UP := 0.085
const LOOK_AHEAD := 0.9
const MIN_CLEARANCE := 0.035
const BLEND_TIME := 2.5
## Title shot, relative to the nest.
const TITLE_EYE := Vector3(0.75, 0.42, 1.5)
const TITLE_LOOK := Vector3(-0.3, -0.25, -10.0)

var mode := Mode.TITLE
var turtle: Turtle
var beach: Beach
var sea: Sea

var _yaw := 0.0
var _blend := 0.0
var _clock := 0.0
var _eye := Vector3.ZERO
var _look := Vector3.ZERO


func setup(p_turtle: Turtle, p_beach: Beach, p_sea: Sea) -> void:
	turtle = p_turtle
	beach = p_beach
	sea = p_sea
	_yaw = turtle.heading
	_eye = _title_eye()
	_look = _title_look()
	_place(_eye, _look)


func follow() -> void:
	mode = Mode.FOLLOW
	_blend = 0.0


func outro() -> void:
	mode = Mode.OUTRO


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
			_yaw = lerp_angle(_yaw, turtle.heading, 1.0 - exp(-3.0 * delta))
			var forward := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
			var target := turtle.global_position
			var eye := target - forward * BACK + Vector3.UP * UP
			var look := target + forward * LOOK_AHEAD + Vector3.UP * 0.02
			var k := smoothstep(0.0, 1.0, _blend)
			var follow_rate := 1.0 - exp(-9.0 * delta)
			_eye = _eye.lerp(_title_eye().lerp(eye, k), follow_rate if k >= 1.0 else 1.0)
			_look = _look.lerp(_title_look().lerp(look, k), follow_rate if k >= 1.0 else 1.0)
		Mode.OUTRO:
			var target := turtle.global_position
			var eye := target + Vector3(0.0, 0.6, 1.4)
			var rate := 1.0 - exp(-0.8 * delta)
			_eye = _eye.lerp(eye, rate)
			_look = _look.lerp(target + Vector3(0.0, 0.0, -4.0), rate)
	var ground := beach.height_at(_eye.x, _eye.z) + MIN_CLEARANCE
	if mode == Mode.OUTRO:
		ground = maxf(ground, sea.level() + 0.08)
	_eye.y = maxf(_eye.y, ground)
	_place(_eye, _look)


func _place(eye: Vector3, look: Vector3) -> void:
	global_position = eye
	if not eye.is_equal_approx(look):
		look_at(look, Vector3.UP)
