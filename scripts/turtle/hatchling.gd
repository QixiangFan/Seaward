class_name Hatchling
extends RefCounted
## One hatchling of the clutch: where it is and what it is doing.
##
## Movement is integrated on the beach's height grid instead of a physics engine,
## which keeps a whole clutch cheap. A controller (the player, a sibling's
## instinct or the test autopilot) sets [member throttle], [member steer] and
## [member sprint] before each [method step].
##
## Once the water is deep enough to float in, the hatchling swims: into the
## waves, as real hatchlings do. Sprinting in the water is diving and swimming
## hard. A breaking wave knocks over a swimmer that is not diving under it, and
## the surf pushes it back towards the beach; it has reached the sea once it is
## past the breakers ([method Sea.safe_line]).

signal emerged
signal tired_changed(is_tired: bool)
signal tangled_changed(is_tangled: bool)
signal entered_water
signal tumbled
signal reached_sea
signal lost(cause: Cause)

## SWIMMING: in the surf. IN_SEA: past the breakers, swimming away. LOST: will not
## reach the sea and fades out. TAKEN: carried off by a predator, which moves it
## from then on.
enum State { BURIED, EMERGING, CRAWLING, SWIMMING, IN_SEA, LOST, TAKEN, GONE }
## Why a hatchling did not reach the sea.
enum Cause { NONE, LIGHTS, CRAB, BIRD, TRAPPED, TANGLED, SUN, FISH, TRAMPLED }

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
## A hatchling floats and swims in water deeper than FLOAT_DEPTH, and is back on
## its flippers on the sand where it is shallower than GROUND_DEPTH.
const FLOAT_DEPTH := 0.03
const GROUND_DEPTH := 0.012
const SWIM_SPEED := 0.42
const DIVE_FACTOR := 1.6
## Diving costs breath; plain swimming lets the hatchling get some back, more
## slowly than floating still.
const STAMINA_DIVE := 1.0 / 8.0
const SWIM_RECOVER := 0.25
const FLOAT_RECOVER := 0.6
## Swimming, it turns to face into the waves (rad/s at most).
const SWIM_PULL := 0.8
const SWIM_HEIGHT := 0.006
const DIVE_DEPTH := 0.035
## A breaking wave rolls a swimmer over for TUMBLE_TIME and carries it up to
## TUMBLE_PUSH metres back towards the beach; one that dives under is only
## nudged DUCK_PUSH metres. Diving also lets most of the rushing water pass over.
const TUMBLE_TIME := 1.4
const TUMBLE_PUSH := 2.2
const TUMBLE_STAMINA := 0.12
const DUCK_PUSH := 0.25
const DIVE_FLOW := 0.3
## How hard the brightest direction turns a crawling hatchling (rad/s at most).
const PULL_RATE := 2.5
## Climbing: up to STEEP the slope only slows the hatchling down; beyond its
## limit (rise per metre over its body length) it slides back. Sprinting digs in
## harder, and climbing at a slant makes any slope gentler.
const STEEP := 0.22
const CLIMB_CRAWL := 0.45
const CLIMB_SPRINT := 0.9
## Caught in fishing line, a hatchling frees itself by wriggling: turning one way,
## then the other. Each wriggle costs this much stamina. Once free, the line
## cannot catch it again for UNTANGLE_GRACE seconds.
const WRIGGLE_STAMINA := 0.04
const UNTANGLE_GRACE := 4.0
## A hatchling that gives out where it is lies still this long before fading.
const STILL_TIME := 1.2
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
## Seconds from leaving the nest until reaching the sea, and of those, how many
## in the surf.
var crawl_time := 0.0
var swim_time := 0.0
## Times knocked over by a breaking wave.
var tumbles := 0
var distance := 0.0
## Individual differences: crawling speed and how strongly light pulls it.
var vigor := 1.0
## How steep a wall this hatchling can climb, relative to the player's.
var strength := 1.0
var light_bias := 1.0
## Set by the difficulty for the player's hatchling: stamina spent (×) and how
## fast predators go for it (×).
var stamina_cost := 1.0
var chase_factor := 1.0

var throttle := 0.0
var steer := 0.0  # +1 turns right
var sprint := false
## Under the surface (sprinting while swimming).
var diving := false
## Seconds left of being rolled over by a wave (no control meanwhile).
var tumble := 0.0
## Multiplies the stamina spent crawling; the sand heats up towards dawn.
var heat := 1.0
## True while the slope ahead is too steep and the hatchling slides back.
var slipping := false
## How much fishing line still holds it (0 = free), how long it has been held,
## and how much each wriggle loosens it.
var tangle := 0.0
var tangled_time := 0.0
var wriggle_power := 0.16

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
var _tangle_grace := 0.0
var _tangle_heading := 0.0
var _last_wriggle := 0.0
var _twist := 0.0
var _velocity := Vector2.ZERO
var _sink := SWIM_HEIGHT
## The wave whose break this hatchling is in the way of, how hard it will hit,
## and whether it has dived under.
var _wave_seen := -1
var _wave_hit := 0.0
var _ducked := false
var _spin := 0.0
var _push := 0.0
var _roll := 0.0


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


func is_swimming() -> bool:
	return state == State.SWIMMING


## Crawling or swimming: a controller steers it.
func can_move() -> bool:
	return state == State.CRAWLING or state == State.SWIMMING


## Still on its way and in play: emerging, crawling or in the surf.
func is_active() -> bool:
	return state == State.EMERGING or state == State.CRAWLING or state == State.SWIMMING


## Still on the sand: emerging or crawling.
func is_on_beach() -> bool:
	return state == State.EMERGING or state == State.CRAWLING


func is_visible() -> bool:
	return state != State.BURIED and state != State.GONE


## Velocity (x, z) while crawling or swimming.
func velocity() -> Vector2:
	if state == State.SWIMMING:
		return _velocity
	return forward_2d() * _speed if state == State.CRAWLING and tangle <= 0.0 else Vector2.ZERO


## The hatchling will not reach the sea, because of [param why]. It fades out.
func lose(why: Cause) -> void:
	if state == State.IN_SEA or state == State.LOST or state == State.TAKEN or state == State.GONE:
		return
	var was_buried := state == State.BURIED
	state = State.GONE if was_buried else State.LOST
	cause = why
	_end_struggle()
	_timer = 0.0
	lost.emit(cause)


## A predator has caught the hatchling; it sets [member pos], [member height],
## [member heading] and [member up] from now on, and calls [method vanish].
func take(why: Cause) -> void:
	if not is_active():
		return
	state = State.TAKEN
	cause = why
	_end_struggle()
	_timer = 0.0
	lost.emit(cause)


func vanish() -> void:
	state = State.GONE


func _end_struggle() -> void:
	tired = false
	slipping = false
	tangle = 0.0
	diving = false
	tumble = 0.0
	_speed = 0.0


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
		State.SWIMMING:
			_swim(delta)
		State.IN_SEA:
			_swim_away(delta)
		State.LOST:
			_fade_out(delta)
		State.TAKEN:
			effort = 1.0
			stroke += delta * 3.0
	if state != State.GONE and state != State.TAKEN:
		var ground_up: Vector3
		if state == State.SWIMMING or state == State.IN_SEA:
			ground_up = sea.surface_normal(pos.x, pos.y)
			if tumble > 0.0:
				# Rolled right over by the wave.
				var forward := Vector3(-sin(heading), 0.0, -cos(heading))
				ground_up = ground_up.rotated(forward, _roll)
		else:
			ground_up = beach.normal_at(pos.x, pos.y)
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
	_tangle_grace -= delta
	if tangle <= 0.0 and _tangle_grace <= 0.0:
		var strength := beach.tangle_at(pos)
		if strength > 0.0:
			tangle = strength
			tangled_time = 0.0
			_tangle_heading = heading
			_last_wriggle = 0.0
			_speed = 0.0
			tangled_changed.emit(true)
	if tangle > 0.0:
		_struggle(delta)
		return
	var moving := throttle > 0.1 and not tired
	heading -= steer * TURN_RATE * (1.0 if moving else 0.7) * delta
	if moving:
		# Instinct: hatchlings turn towards the brightest part of the horizon.
		var error := wrapf(heading_towards(instinct) - heading, -PI, PI)
		heading += PULL_RATE * clarity * light_bias * sin(error) * delta
	var forward := forward_2d()
	var target_speed := 0.0
	slipping = false
	if moving:
		var sprinting := sprint and stamina > 0.0
		var firm := height < Sea.max_level() + 0.02
		target_speed = CRAWL_SPEED * vigor * throttle * _slope_factor(forward, sprinting) \
				* beach.slow_factor(pos) * (SPRINT_FACTOR if sprinting else 1.0) \
				* (FIRM_SAND_FACTOR if firm else 1.0)
		stroke += STROKES_PER_SECOND * (1.4 if sprinting else 1.0) * delta
		_use_stamina((STAMINA_SPRINT if sprinting else STAMINA_CRAWL) * heat * delta)
	else:
		_use_stamina(-STAMINA_REGEN / heat * delta)
		# Let the flippers come to rest at the end of a stroke.
		stroke = move_toward(stroke, roundf(stroke), delta)

	_speed = lerpf(_speed, target_speed, 1.0 - exp(-8.0 * delta))
	effort = lerpf(effort, 1.0 if moving else 0.0, 1.0 - exp(-6.0 * delta))
	# Hatchlings move in lunges: fast during the power stroke, slow in between.
	var surge := 0.45 + 0.55 * (1.0 - cos(TAU * stroke))
	var before := pos
	pos = beach.resolve(pos + forward * _speed * surge * delta, RADIUS)
	distance += before.distance_to(pos)
	height = beach.height_at(pos.x, pos.y)

	if sea.depth_at(pos.x, pos.y) > FLOAT_DEPTH:
		state = State.SWIMMING
		_sink = SWIM_HEIGHT
		_wave_seen = sea.wave_index() if sea.is_breaking() else -1
		_wave_hit = 0.0
		entered_water.emit()
	elif beach.is_lost_zone(pos):
		lose(Cause.LIGHTS)


## Speed multiplier for the slope ahead: below 1 uphill, above 1 downhill, and
## negative (sliding back, [member slipping]) where it is too steep to climb.
func _slope_factor(forward: Vector2, sprinting: bool) -> float:
	var grade := beach.slope_along(pos, forward)
	if grade <= STEEP:
		return clampf(1.0 - grade * 2.5, 0.45, 1.25)
	var limit := maxf((CLIMB_SPRINT if sprinting else CLIMB_CRAWL) * strength, STEEP + 0.05)
	if grade < limit:
		return lerpf(0.45, 0.12, (grade - STEEP) / (limit - STEEP))
	slipping = true
	return -lerpf(0.15, 0.6, smoothstep(limit, limit + 0.3, grade))


## Spends (or, when negative, recovers) stamina and tires out at zero.
func _use_stamina(amount: float) -> void:
	if amount > 0.0:
		amount *= stamina_cost
	stamina = clampf(stamina - amount, 0.0, 1.0)
	if not tired and stamina <= 0.0:
		tired = true
		rests += 1
		tired_changed.emit(true)
	elif tired and stamina >= RECOVER_AT:
		tired = false
		tired_changed.emit(false)


## Held by fishing line: the hatchling can only wriggle, turning one way and then
## the other, until the line lets go.
func _struggle(delta: float) -> void:
	tangled_time += delta
	slipping = false
	_speed = 0.0
	var wanted := signf(steer) if absf(steer) > 0.5 else 0.0
	if wanted != 0.0 and wanted != _last_wriggle and not tired:
		_last_wriggle = wanted
		tangle -= wriggle_power
		_twist = wanted * 0.4
		stroke += 0.5
		_use_stamina(WRIGGLE_STAMINA * heat)
	else:
		_use_stamina(-STAMINA_REGEN * 0.5 / heat * delta)
	_twist = move_toward(_twist, 0.0, delta * 1.5)
	heading = _tangle_heading + _twist
	effort = lerpf(effort, 0.2 if tired else 1.0, 1.0 - exp(-6.0 * delta))
	height = beach.height_at(pos.x, pos.y)
	if tangle <= 0.0:
		tangle = 0.0
		_tangle_grace = UNTANGLE_GRACE
		tangled_changed.emit(false)


## Moves the hatchling by [param offset] (pushed by a sibling), staying out of
## anything solid.
func nudge(offset: Vector2) -> void:
	if state == State.SWIMMING:
		pos += offset
		pos.x = clampf(pos.x, Beach.PLAY_X_MIN, Beach.PLAY_X_MAX)
	else:
		pos = beach.resolve(pos + offset, RADIUS)


## In the surf: swimming into the waves, diving under the breaking ones, pushed
## in and carried out by the water.
func _swim(delta: float) -> void:
	crawl_time += delta
	swim_time += delta
	slipping = false
	instinct = Vector2(0.0, -1.0)
	artificial = 0.0
	clarity = 1.0
	var before := pos
	_meet_wave()
	var moving := false
	if tumble > 0.0:
		tumble = maxf(0.0, tumble - delta)
		var left := tumble / TUMBLE_TIME
		heading += _spin * left * delta
		_roll = TAU * (1.0 - left)
		pos.y += _push * left * delta
		diving = false
		_speed = 0.0
		effort = 1.0
		swim_phase += delta * 4.0
	else:
		moving = throttle > 0.1
		diving = sprint and stamina > 0.0 and not tired
		if diving and _wave_hit > 0.0:
			_ducked = true
		heading -= steer * TURN_RATE * delta
		if moving:
			# Hatchlings in the surf swim into the oncoming waves.
			heading += SWIM_PULL * sin(wrapf(-heading, -PI, PI)) * delta
		var target_speed := 0.0
		if diving:
			target_speed = SWIM_SPEED * vigor * DIVE_FACTOR
		elif moving:
			target_speed = SWIM_SPEED * vigor * throttle * (0.4 if tired else 1.0)
		if diving:
			_use_stamina(STAMINA_DIVE * delta)
		else:
			_use_stamina(-STAMINA_REGEN * (SWIM_RECOVER if moving else FLOAT_RECOVER) * delta)
		_speed = lerpf(_speed, target_speed, 1.0 - exp(-4.0 * delta))
		effort = lerpf(effort, 1.0 if moving or diving else 0.3, 1.0 - exp(-4.0 * delta))
		swim_phase += delta * (1.2 + _speed * 4.0)
		pos += forward_2d() * _speed * delta
	pos.y += sea.flow_at(pos.x, pos.y) * (DIVE_FLOW if diving else 1.0) * delta
	pos.x = clampf(pos.x, Beach.PLAY_X_MIN, Beach.PLAY_X_MAX)
	distance += before.distance_to(pos)
	_velocity = (pos - before) / delta if delta > 0.0 else Vector2.ZERO
	_sink = lerpf(_sink, DIVE_DEPTH if diving else SWIM_HEIGHT, 1.0 - exp(-8.0 * delta))
	height = maxf(beach.height_at(pos.x, pos.y) + 0.008, sea.surface_at(pos.x, pos.y) - _sink)

	if pos.y < Sea.safe_line(pos.x):
		state = State.IN_SEA
		tired = false
		diving = false
		_timer = 0.0
		reached_sea.emit()
	elif sea.depth_at(pos.x, pos.y) < GROUND_DEPTH and tumble <= 0.0:
		# Washed up, or left behind by the backwash: on the sand again.
		state = State.CRAWLING
		diving = false
		_speed = 0.0


## The breaking wave: a swimmer in its way when it starts to come down is hit
## when the window ends, unless it dived under at some moment in between.
func _meet_wave() -> void:
	var wave := sea.wave_index()
	if sea.is_breaking():
		if _wave_seen != wave:
			_wave_seen = wave
			_wave_hit = Sea.hit_strength(pos.x, pos.y)
			_ducked = diving
		return
	if _wave_hit <= 0.0:
		return
	var strength := _wave_hit
	_wave_hit = 0.0
	if _ducked:
		pos.y += DUCK_PUSH * strength
		return
	tumble = TUMBLE_TIME
	tumbles += 1
	# Push and spin fade out over the tumble: in all, TUMBLE_PUSH * strength metres.
	_push = 2.0 * TUMBLE_PUSH * strength / TUMBLE_TIME
	_spin = (1.0 if (id + wave) % 2 == 0 else -1.0) * lerpf(3.0, 6.0, strength)
	_roll = 0.0
	diving = false
	_use_stamina(TUMBLE_STAMINA)
	tumbled.emit()


## Past the breakers: off to the open sea, out of sight.
func _swim_away(delta: float) -> void:
	_timer += delta
	swim_phase += delta * 2.4
	heading = lerp_angle(heading, 0.0, 1.0 - exp(-1.5 * delta))
	pos += forward_2d() * SWIM_SPEED * delta
	effort = 1.0
	height = maxf(beach.height_at(pos.x, pos.y) + 0.008, sea.surface_at(pos.x, pos.y) - SWIM_HEIGHT)
	if _timer > SWIM_AWAY:
		height -= minf(1.0, (_timer - SWIM_AWAY) / SINK_TIME) * 0.08
		if _timer > SWIM_AWAY + SINK_TIME:
			state = State.GONE


## A hatchling lost to the lights keeps crawling towards them until it is out of
## sight; one that gave out where it was lies still, then fades into the sand.
func _fade_out(delta: float) -> void:
	_timer += delta
	var hold := STILL_TIME
	if cause == Cause.LIGHTS:
		hold = LOST_WALK
		_sense()
		heading = lerp_angle(heading, heading_towards(instinct), 1.0 - exp(-2.0 * delta))
		stroke += STROKES_PER_SECOND * delta
		effort = 1.0
		pos += forward_2d() * CRAWL_SPEED * 0.8 * delta
	else:
		effort = lerpf(effort, 0.0, 1.0 - exp(-3.0 * delta))
		stroke = move_toward(stroke, roundf(stroke), delta)
	height = beach.height_at(pos.x, pos.y)
	if _timer > hold:
		height -= minf(1.0, (_timer - hold) / SINK_TIME) * 0.07
		if _timer > hold + SINK_TIME:
			state = State.GONE


## Where and how the hatchling sits in the world.
func transform() -> Transform3D:
	var forward := Vector3(-sin(heading), 0.0, -cos(heading))
	var right := forward.cross(up).normalized()
	var back := right.cross(up).normalized()
	return Transform3D(Basis(right, up, back), Vector3(pos.x, height, pos.y))
