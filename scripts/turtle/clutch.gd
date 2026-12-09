class_name Clutch
extends Node3D
## Tonight's hatchlings: about a hundred, from several nests along the dunes.
## Each nest's group digs out together over a few seconds, and the nests open at
## different times. One hatchling is the player's; the rest follow their
## instinct. They are drawn as one MultiMesh.

signal counts_changed

const SIZE := 100
## The player's nestmates come out between HOME_LEAD seconds before the player
## and HOME_LATE seconds after, so the player starts among them (see prewarm).
## The other nests
## open one after another, nearest first, about NEST_INTERVAL seconds apart
## from FIRST_NEST on: the nearest ones opened before the player's, so their
## hatchlings are ahead of the player on the beach. Each group emerges over
## GROUP_SPREAD seconds, most of them early.
const HOME_LEAD := 3.0
const HOME_LATE := 1.5
const FIRST_NEST := -12.0
const NEST_INTERVAL := 3.0
const GROUP_SPREAD := 6.0
const NEST_RADIUS := 0.12
## Siblings further than this from the camera are updated less often; at that
## distance a 20 Hz step is invisible.
const NEAR_DISTANCE := 5.0
const FAR_EVERY := 3
const MAX_STEP := 1.0 / 15.0
## Floats per instance in the MultiMesh buffer: transform, colour, custom data.
const STRIDE := 20

@export var beach: Beach
@export var sea: Sea
@export var lights: ShoreLights
## The night's clock and the predators; each is optional (tests can leave them out).
@export var night: Night
@export var crabs: GhostCrabs
@export var birds: Seabirds
@export var fish: PredatorFish
@export var visitors: Visitors

var hatchlings: Array[Hatchling] = []
## The hatchling the player controls; drawn by the player's own turtle node.
var player: Hatchling
## LOD centre (usually the camera); with none, everything updates every tick.
var focus: Node3D
var reached := 0
var lost := 0
## How many were lost to each [enum Hatchling.Cause].
var lost_by := {}
var running := false

var _brains: Array = []
var _emerge_at := PackedFloat32Array()
var _clock := 0.0
var _tick := 0
var _owed := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _sun_up := false
var _multimesh: MultiMesh
var _buffer := PackedFloat32Array()
var _cells := {}


## Lays the eggs: [param size] hatchlings shared between [param nests]. The first
## one, in the first nest, emerges at once and is meant for the player.
func setup(size: int, seed_value: int, nests: Array[Vector2]) -> void:
	_rng.seed = seed_value
	hatchlings.clear()
	_brains.clear()
	_emerge_at.resize(size)
	_owed.resize(size)
	var order := range(1, nests.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return nests[a].distance_to(nests[0]) < nests[b].distance_to(nests[0]))
	var opens_at := PackedFloat32Array()
	opens_at.resize(nests.size())
	for rank in order.size():
		opens_at[order[rank]] = FIRST_NEST + NEST_INTERVAL * rank + _rng.randf_range(0.0, 3.0)
	for i in size:
		var k := i % nests.size()
		var nest := nests[k]
		var angle := _rng.randf() * TAU
		var r := NEST_RADIUS * sqrt(_rng.randf())
		var start := nest + Vector2(cos(angle), sin(angle)) * r if i > 0 else nest
		var h := Hatchling.new(beach, sea, lights, start, 0.0 if i == 0 else _rng.randf_range(-PI, PI))
		h.id = i
		if i > 0:
			h.vigor = _rng.randf_range(0.85, 1.12)
			h.light_bias = _rng.randf_range(0.6, 1.4)
			# Some are too weak to scramble out of a deep hole or rut.
			h.strength = _rng.randf_range(0.65, 1.1)
			# Freshly emerged hatchlings orient quickly; start roughly towards the light.
			h.heading = Hatchling.heading_towards(h.instinct) + _rng.randf_range(-1.2, 1.2)
		h.reached_sea.connect(_on_reached_sea)
		h.lost.connect(_on_lost)
		hatchlings.append(h)
		_brains.append(null if i == 0 else TurtleControllers.Sibling.new(h, beach, _rng.randi(), fish))
		if i == 0:
			_emerge_at[i] = 0.0
		elif k == 0:
			_emerge_at[i] = -HOME_LEAD + (HOME_LEAD + HOME_LATE) * pow(_rng.randf(), 1.3)
		else:
			_emerge_at[i] = opens_at[k] + 0.3 + GROUP_SPREAD * pow(_rng.randf(), 1.6)
		_owed[i] = 0.0
	player = hatchlings[0]
	_build_renderer(size)


func start() -> void:
	prewarm()
	running = true


## Plays the seconds before the player's hatchling surfaces, in which the nearest
## nests and some of its nestmates have already dug out. Call once, before the
## first advance.
func prewarm() -> void:
	for t in _emerge_at:
		_clock = minf(_clock, t)
	while _clock < 0.0:
		var dt := minf(MAX_STEP, -_clock)
		_clock += dt
		for i in range(1, hatchlings.size()):
			var h := hatchlings[i]
			if h.state == Hatchling.State.BURIED:
				if _clock < _emerge_at[i]:
					continue
				h.emerge()
			if _brains[i] != null and h.can_move():
				_brains[i].update(dt)
			h.step(dt)
		_separate()
	_clock = 0.0


## Makes [param h] the player's hatchling; its sibling brain is dropped. It can
## climb anything the first one could, so a player is never stuck for good.
func set_player(h: Hatchling) -> void:
	player = h
	_brains[h.id] = null
	h.strength = maxf(h.strength, 1.0)
	if h.state == Hatchling.State.BURIED:
		h.emerge()


## Lets [param h] follow its instinct like the other siblings.
func make_sibling(h: Hatchling) -> void:
	if h == player:
		player = null
	_brains[h.id] = TurtleControllers.Sibling.new(h, beach, _rng.randi(), fish)


## Hatchlings still on their way: not yet out of the nest, on the beach, or in
## the surf.
func remaining() -> int:
	return hatchlings.size() - reached - lost


## The sibling still on its way nearest to [param p] (on the beach or in the
## surf), or null.
func nearest_active(p: Vector2) -> Hatchling:
	var best: Hatchling = null
	var best_score := INF
	for h in hatchlings:
		if h == player:
			continue
		var score := INF
		match h.state:
			Hatchling.State.CRAWLING, Hatchling.State.SWIMMING:
				score = h.pos.distance_squared_to(p)
			Hatchling.State.EMERGING:
				score = h.pos.distance_squared_to(p) + 25.0
			Hatchling.State.BURIED:
				score = h.pos.distance_squared_to(p) + 100.0
		if score < best_score:
			best_score = score
			best = h
	return best


func _physics_process(delta: float) -> void:
	if running:
		advance(delta)


## Moves the whole clutch on by [param delta] seconds.
func advance(delta: float) -> void:
	_clock += delta
	_tick += 1
	var heat := 1.0
	if night != null:
		night.advance(delta)
		heat = night.heat()
	var centre := Vector2.ZERO
	if focus != null:
		centre = Vector2(focus.global_position.x, focus.global_position.z)
	for i in hatchlings.size():
		var h := hatchlings[i]
		if h.state == Hatchling.State.BURIED:
			if _clock >= _emerge_at[i]:
				h.emerge()
			else:
				continue
		if h.state == Hatchling.State.GONE:
			continue
		var dt := delta
		if focus != null and h != player and h.pos.distance_squared_to(centre) > NEAR_DISTANCE * NEAR_DISTANCE:
			_owed[i] += delta
			if (_tick + i) % FAR_EVERY != 0:
				continue
			dt = _owed[i]
		_owed[i] = 0.0
		h.heat = heat
		while dt > 0.0:
			var sub := minf(dt, MAX_STEP)
			if _brains[i] != null and h.can_move():
				_brains[i].update(sub)
			h.step(sub)
			dt -= sub
	if _tick % 2 == 0:
		_separate()
	if crabs != null:
		crabs.advance(delta, hatchlings)
	if birds != null:
		birds.advance(delta, hatchlings)
	if fish != null:
		fish.advance(delta, hatchlings)
	if visitors != null:
		visitors.advance(delta, hatchlings)
	if night != null and night.has_risen() and not _sun_up:
		_sun_up = true
		_sunrise()


## The sun is up: every hatchling still on the beach is lost, to the heat, or to
## the hole or the fishing line that held it until now. Those already in the
## surf carry on.
func _sunrise() -> void:
	for h in hatchlings:
		if h.is_on_beach() or h.state == Hatchling.State.BURIED:
			var why := Hatchling.Cause.SUN
			if h.tangle > 0.0:
				why = Hatchling.Cause.TANGLED
			elif beach.in_hole(h.pos):
				why = Hatchling.Cause.TRAPPED
			h.lose(why)


## Pushes overlapping hatchlings apart.
func _separate() -> void:
	const CELL := 0.07  # a little more than two radii
	var min_dist := Hatchling.RADIUS * 2.0
	_cells.clear()
	for h in hatchlings:
		if h.is_active():
			var key := Vector2i(floori(h.pos.x / CELL), floori(h.pos.y / CELL))
			if _cells.has(key):
				_cells[key].append(h)
			else:
				_cells[key] = [h]
	for key: Vector2i in _cells:
		for a: Hatchling in _cells[key]:
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					var other_key := key + Vector2i(dx, dz)
					if not _cells.has(other_key):
						continue
					for b: Hatchling in _cells[other_key]:
						if b.id <= a.id:
							continue
						var d := b.pos - a.pos
						var dist2 := d.length_squared()
						if dist2 < min_dist * min_dist:
							var dist := sqrt(dist2)
							var away := d / dist if dist > 1e-6 else Vector2(1.0, 0.0)
							var push := away * (min_dist - dist) * 0.5
							a.nudge(-push)
							b.nudge(push)


func _on_reached_sea() -> void:
	reached += 1
	counts_changed.emit()


func _on_lost(cause: Hatchling.Cause) -> void:
	lost += 1
	lost_by[cause] = lost_by.get(cause, 0) + 1
	counts_changed.emit()


# --- Drawing -------------------------------------------------------------------

func _build_renderer(size: int) -> void:
	for child in get_children():
		child.queue_free()
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	# Instance colours stay white; without them the Compatibility renderer
	# tints the turtles with the custom (pose) data.
	_multimesh.use_colors = true
	_multimesh.use_custom_data = true
	_multimesh.mesh = TurtleModel.shared_mesh()
	_multimesh.instance_count = size
	_buffer.resize(size * STRIDE)
	_buffer.fill(1.0)
	var node := MultiMeshInstance3D.new()
	node.name = "Siblings"
	node.multimesh = _multimesh
	node.material_override = TurtleModel.make_material(true)
	# Hatchlings spread over the whole beach; never cull the batch.
	node.custom_aabb = AABB(Vector3(-30.0, -3.0, -45.0), Vector3(60.0, 10.0, 60.0))
	add_child(node)


func _process(_delta: float) -> void:
	if _multimesh == null:
		return
	# A copy of the template (instance colours already white), filled below and
	# handed to the MultiMesh in one call.
	var buffer := _buffer
	for i in hatchlings.size():
		var h := hatchlings[i]
		var o := i * STRIDE
		if h == player or not h.is_visible():
			for k in 12:
				buffer[o + k] = 0.0
			continue
		var t := h.transform()
		var b := t.basis
		buffer[o] = b.x.x
		buffer[o + 1] = b.y.x
		buffer[o + 2] = b.z.x
		buffer[o + 3] = t.origin.x
		buffer[o + 4] = b.x.y
		buffer[o + 5] = b.y.y
		buffer[o + 6] = b.z.y
		buffer[o + 7] = t.origin.y
		buffer[o + 8] = b.x.z
		buffer[o + 9] = b.y.z
		buffer[o + 10] = b.z.z
		buffer[o + 11] = t.origin.z
		var mode := TurtleModel.Mode.SWIM if h.state == Hatchling.State.SWIMMING or h.state == Hatchling.State.IN_SEA \
				else (TurtleModel.Mode.REST if h.tired else TurtleModel.Mode.CRAWL)
		# buffer[o + 12 .. 15] is the instance colour, left white.
		buffer[o + 16] = fposmod(h.stroke, 1.0)
		buffer[o + 17] = h.effort
		buffer[o + 18] = float(mode)
		buffer[o + 19] = fposmod(h.swim_phase, 1.0)
	_multimesh.buffer = buffer
