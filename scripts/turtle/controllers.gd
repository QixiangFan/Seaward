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


## Pushes away from [param spots] (x, z, radius) near [param p], and round them
## rather than straight back.
static func keep_clear(p: Vector2, spots: Array[Vector3], reach: float) -> Vector2:
	var push := Vector2.ZERO
	for s in spots:
		var d := p - Vector2(s.x, s.y)
		var gap := d.length() - s.z
		if gap < reach and d.length_squared() > 1e-6:
			var away := d.normalized()
			var strength := 1.0 - maxf(gap, 0.0) / reach
			var round := Vector2(signf(d.x) if absf(d.x) > 0.05 else 1.0, 0.0)
			push += (away + round * 0.7) * strength * 1.6
	return push


## Knows where the sea is and heads straight for it, round driftwood, rocks,
## holes, fishing line and crab burrows, sprinting while it has breath to spare:
## up the walls of ruts, away from a crab, and out from under a diving gull.
## Used by automated checks.
class Autopilot:
	extends RefCounted

	var hatchling: Hatchling
	var beach: Beach
	var crabs: GhostCrabs
	var birds: Seabirds
	var _spots: Array[Vector3] = []
	var _wriggle := 1.0
	var _wriggle_in := 0.0
	var _climb := 0.0
	var _dodge := 0.0
	var _dodge_dir := Vector2.ZERO
	var _pausing := false

	func _init(h: Hatchling, p_beach: Beach, p_crabs: GhostCrabs = null, p_birds: Seabirds = null) -> void:
		hatchling = h
		beach = p_beach
		crabs = p_crabs
		birds = p_birds
		_spots = beach.danger_spots()

	func update(delta: float) -> void:
		var h := hatchling
		if h.tangle > 0.0:
			# Wriggle free: one way, then the other.
			_wriggle_in -= delta
			h.steer = 0.0
			if _wriggle_in <= 0.0:
				_wriggle_in = 0.18
				_wriggle = -_wriggle
				h.steer = _wriggle
			return
		var wanted := Vector2(0.0, -1.0) + TurtleControllers.keep_clear(h.pos + h.forward_2d() * 0.3, _spots, 0.6)
		# Never go round a danger onto the boardwalk or the dunes.
		for side: float in [-1.0, 1.0]:
			if Beach.is_lost_zone(h.pos + Vector2(side * 0.8, -0.3)):
				wanted.x -= side * 2.0
		# With gulls about, keep breath in reserve for dodging.
		var sprint := h.stamina > (0.8 if birds != null and birds.any_here() else 0.6)
		if h.slipping:
			_climb = 1.2
		_climb -= delta
		if _climb > 0.0:
			sprint = h.stamina > 0.05
		var crab: Vector2 = crabs.threat_to(h) if crabs != null else Vector2.INF
		if crab.x != INF:
			wanted = (h.pos - crab).normalized() * 2.0 + Vector2(0.0, -0.5)
			sprint = true
		var strike: Vector2 = birds.threat_to(h) if birds != null else Vector2.INF
		if strike.x != INF and _dodge <= 0.0:
			# Swerve to whichever side is clearer, and sprint, so the gull lands
			# where it is not. Any sharper and instinct would pull it back.
			_dodge = 1.2
			var left := h.forward_2d().rotated(-1.0)
			var right := h.forward_2d().rotated(1.0)
			var left_risk := TurtleControllers.keep_clear(h.pos + left * 0.5, _spots, 0.6).length()
			var right_risk := TurtleControllers.keep_clear(h.pos + right * 0.5, _spots, 0.6).length()
			_dodge_dir = left if left_risk < right_risk else right
		_dodge -= delta
		if _dodge > 0.0:
			wanted = _dodge_dir
			sprint = true
		# Stop for breath before running out, while nothing is attacking: a
		# hatchling worn out is too tired to dodge.
		var attacked := crab.x != INF or _dodge > 0.0 or _climb > 0.0
		if h.stamina < 0.2:
			_pausing = true
		elif h.stamina > 0.6:
			_pausing = false
		TurtleControllers.steer_towards(h, beach, wanted)
		h.throttle = 0.0 if _pausing and not attacked else 1.0
		h.sprint = sprint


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
## When it keeps sliding back down a slope, it scrambles (sprints) for a moment.
## Caught in fishing line it wriggles, more weakly than the player can; one still
## caught after GIVE_UP seconds is exhausted and lost.
class Sibling:
	extends RefCounted

	const WANDER := 0.9       # how fast the wandering angle drifts
	const WANDER_LIMIT := 1.1  # rad
	const DOWNHILL := 2.0
	const DOWNHILL_LIMIT := 0.6
	const SCRAMBLE_AFTER := 1.2
	const SCRAMBLE_TIME := 1.6
	const GIVE_UP := 35.0

	var hatchling: Hatchling
	var beach: Beach
	var _rng := RandomNumberGenerator.new()
	var _wander := 0.0
	var _slipped := 0.0
	var _scramble := 0.0
	var _wriggle := 1.0
	var _wriggle_in := 0.0

	func _init(h: Hatchling, p_beach: Beach, seed_value: int) -> void:
		hatchling = h
		beach = p_beach
		_rng.seed = seed_value
		_wander = _rng.randf_range(-0.6, 0.6)
		h.wriggle_power = 0.16 * _rng.randf_range(0.35, 0.8)

	func update(delta: float) -> void:
		var h := hatchling
		if h.tangle > 0.0:
			h.throttle = 0.0
			h.steer = 0.0
			_wriggle_in -= delta
			if _wriggle_in <= 0.0:
				_wriggle_in = _rng.randf_range(0.5, 1.5)
				_wriggle = -_wriggle
				h.steer = _wriggle
			if h.tangled_time > GIVE_UP:
				h.lose(Hatchling.Cause.TANGLED)
			return
		_wander = clampf(_wander * exp(-0.4 * delta) + _rng.randfn(0.0, 1.0) * WANDER * sqrt(delta),
				-WANDER_LIMIT, WANDER_LIMIT)
		var downhill := (-beach.gradient_at(h.pos.x, h.pos.y) * DOWNHILL).limit_length(DOWNHILL_LIMIT)
		TurtleControllers.steer_towards(h, beach, h.instinct.rotated(_wander) + downhill)
		_slipped = _slipped + delta if h.slipping else maxf(0.0, _slipped - delta * 0.5)
		if _slipped > SCRAMBLE_AFTER and h.stamina > 0.3:
			_slipped = 0.0
			_scramble = SCRAMBLE_TIME
		_scramble -= delta
		h.throttle = 1.0
		h.sprint = _scramble > 0.0
