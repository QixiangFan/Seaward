class_name TurtleControllers
extends RefCounted
## Things that steer a [Hatchling]: the player's keys, a sibling's instinct, or
## pilots used by automated checks. Each sets throttle, steer and sprint before the
## hatchling's step.


## Steers [param h] towards [param wanted] (x, z), going round obstacles.
static func steer_towards(h: Hatchling, beach: Beach, wanted: Vector2) -> void:
	var ahead := h.pos + h.forward_2d() * 0.4
	var w := wanted + beach.avoidance(ahead, 0.45) * 1.6 + beach.avoidance(h.pos, 0.2)
	if w.length_squared() < 1e-6:
		w = wanted
	var error := wrapf(Hatchling.heading_towards(w) - h.heading, -PI, PI)
	h.steer = clampf(-error * 2.5, -1.0, 1.0)


## Reads the input actions set up by [InputSetup].
class Player:
	extends RefCounted

	var hatchling: Hatchling

	func _init(h: Hatchling) -> void:
		hatchling = h

	func update(_delta: float) -> void:
		hatchling.throttle = Input.get_action_strength(&"crawl")
		hatchling.steer = Input.get_action_strength(&"turn_right") - Input.get_action_strength(&"turn_left")
		hatchling.sprint = Input.is_action_pressed(&"sprint")


## Knows where the sea is and heads straight for it, round driftwood and rocks,
## sprinting while it has breath to spare. Used by automated checks.
class Autopilot:
	extends RefCounted

	var hatchling: Hatchling
	var beach: Beach

	func _init(h: Hatchling, p_beach: Beach) -> void:
		hatchling = h
		beach = p_beach

	func update(_delta: float) -> void:
		TurtleControllers.steer_towards(hatchling, beach, Vector2(0.0, -1.0))
		hatchling.throttle = 1.0
		hatchling.sprint = hatchling.stamina > 0.6


## Holds "crawl" and never steers: shows where instinct alone takes a hatchling.
class Naive:
	extends RefCounted

	var hatchling: Hatchling

	func _init(h: Hatchling) -> void:
		hatchling = h

	func update(_delta: float) -> void:
		hatchling.throttle = 1.0
		hatchling.steer = 0.0
		hatchling.sprint = false


## A sibling: crawls towards the brightest horizon, a little downhill, with some
## individual wandering. This is what real hatchlings do, and why lights fool them.
class Sibling:
	extends RefCounted

	const WANDER := 0.9       # how fast the wandering angle drifts
	const WANDER_LIMIT := 1.1  # rad
	const DOWNHILL := 2.0

	var hatchling: Hatchling
	var beach: Beach
	var _rng := RandomNumberGenerator.new()
	var _wander := 0.0

	func _init(h: Hatchling, p_beach: Beach, seed_value: int) -> void:
		hatchling = h
		beach = p_beach
		_rng.seed = seed_value
		_wander = _rng.randf_range(-0.6, 0.6)

	func update(delta: float) -> void:
		var h := hatchling
		_wander = clampf(_wander * exp(-0.4 * delta) + _rng.randfn(0.0, 1.0) * WANDER * sqrt(delta),
				-WANDER_LIMIT, WANDER_LIMIT)
		var downhill := -beach.gradient_at(h.pos.x, h.pos.y) * DOWNHILL
		TurtleControllers.steer_towards(h, beach, h.instinct.rotated(_wander) + downhill)
		h.throttle = 1.0
		h.sprint = false
