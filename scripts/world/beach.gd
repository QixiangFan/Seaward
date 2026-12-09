@tool
class_name Beach
extends Node3D
## The beach the hatchlings cross.
##
## Heights live on one regular grid that is both the rendered sand and the ground
## the turtles walk on, so nothing floats or sinks into it. Where people have left
## traces (tyre ruts, footprints, holes) the grid cells are split into a finer grid,
## so dents a few centimetres across are real ground too. The sea lies towards -Z
## and the nests sit near the origin at the foot of the dunes. Units are metres.

const X_MIN := -24.0
const X_MAX := 24.0
const Z_MIN := -40.0
const Z_MAX := 10.0
const CELL := 0.3

## Turtles stay inside this area; the beach continues beyond it as scenery.
const PLAY_X_MIN := -10.0
const PLAY_X_MAX := 14.0
const PLAY_Z_MAX := 5.0
const NEST := Vector2(0.0, 0.0)
## Nests hatching tonight along the foot of the dunes; the first is the player's.
const NESTS: Array[Vector2] = [
	NEST, Vector2(-8.6, 0.6), Vector2(-6.4, -0.4), Vector2(-4.0, 0.8), Vector2(-1.7, -0.4),
	Vector2(1.8, 0.6), Vector2(4.2, -0.5), Vector2(6.6, 0.5), Vector2(8.7, -0.3), Vector2(10.6, 0.4),
]
## A hatchling that crawls this far towards the lights is lost: up the dunes
## towards the road, or along the upper beach to the lit boardwalk.
const LOST_Z := 3.2
const LOST_X := 12.5
const LOST_X_SEAWARD_LIMIT := -16.0

## Heights the water heightmap can represent; the sea never reaches higher.
const HEIGHTMAP_RANGE := Vector2(-1.5, 0.5)

## Cross-shore profile, (z, height) from the dune crest down under the sea.
const PROFILE: Array[Vector2] = [
	Vector2(10.0, 2.2), Vector2(6.0, 1.9), Vector2(3.0, 1.15), Vector2(1.0, 0.74),
	Vector2(-8.0, 0.53), Vector2(-16.0, 0.4), Vector2(-21.0, 0.25),
	Vector2(-26.0, 0.0), Vector2(-31.0, -0.35), Vector2(-40.0, -1.1),
]

## Driftwood: centre x, centre z, angle (degrees), length, radius.
const LOGS := [
	[-1.4, -6.0, 12.0, 2.3, 0.1],
	[2.8, -10.5, -28.0, 1.9, 0.075],
	[-4.2, -12.5, 75.0, 1.5, 0.085],
	[5.5, -15.0, 20.0, 2.6, 0.12],
]
## Rocks: x, z, radius.
const ROCKS := [
	[0.9, -3.3, 0.2], [-2.5, -9.2, 0.32], [4.6, -5.8, 0.36],
	[1.5, -19.5, 0.26], [-5.8, -19.8, 0.42], [-0.6, -14.2, 0.16],
]
## The wrack line: seaweed left by the last high tide. Crawling through it is slow.
const WRACK_Z := -17.0
const WRACK_SLOW := 0.45

## Cells with traces in them are split into FINE x FINE quads (5 cm).
const FINE := 6
## A four-wheel drive came along the beach. The middle of its track runs along
## z = TRACK_Z + TRACK_WAVE * sin(TRACK_FREQ * x + 0.4); the two wheel ruts are
## TRACK_GAUGE apart and fade out beyond TRACK_X.
const TRACK_Z := -7.6
const TRACK_WAVE := 0.35
const TRACK_FREQ := 0.21
const TRACK_GAUGE := 1.5
const TRACK_X := Vector2(-21.0, 23.0)
const RUT_DEPTH := 0.045
const RUT_HALF_WIDTH := 0.11
const RUT_WALL := 0.07
const RUT_BERM := 0.008
const RUT_REACH := RUT_HALF_WIDTH + 0.12
## Holes dug in the sand: x, z, radius, depth. Their walls are steep enough that a
## hatchling has to sprint, or climb at a slant, to get out.
const PITS := [[0.6, -4.7, 0.45, 0.15], [-4.6, -3.6, 0.38, 0.13], [7.4, -5.2, 0.42, 0.14]]
const PIT_WALL := 0.28
const PIT_RIM := 0.025
const PIT_REACH := 0.26
## Sandcastles beside two of the holes: x, z, radius.
const CASTLES := [[1.5, -4.3, 0.3], [8.15, -4.7, 0.26]]
## Footprint trails left by people walking: from, to.
const TRAILS := [
	[Vector2(13.2, -3.9), Vector2(3.0, -21.0)],
	[Vector2(-10.5, -13.7), Vector2(14.5, -11.3)],
]
const STEP_LENGTH := 0.68
const FOOT_HALF := Vector2(0.135, 0.052)  # half length, half width
const FOOT_DEPTH := 0.014
const FOOT_RIM := 0.004
## Litter: kind, x, z, angle (degrees).
const LITTER := [
	["bottle", -1.8, -4.3, 30.0], ["bottle", 5.2, -9.0, -70.0], ["bottle", -6.1, -14.4, 10.0],
	["bottle", 9.4, -9.3, 95.0], ["cup", 2.4, -7.2, 0.0], ["can", -3.6, -7.4, 40.0],
	["can", 6.3, -13.9, -20.0], ["flipflop", 1.3, -15.3, 60.0], ["cup", -8.2, -9.6, 0.0],
	["bucket", 2.05, -4.95, 0.0], ["spade", 1.0, -5.3, -35.0], ["bag", -2.2, -10.7, 15.0],
]
## Fishing line and a torn piece of net, mostly washed up along the wrack line:
## x, z, radius, how tightly it holds (1 = one fishing line).
const TANGLES := [
	[-3.4, -16.4, 0.28, 1.0], [2.6, -17.6, 0.3, 1.0], [8.4, -16.9, 0.26, 1.0],
	[-7.6, -17.3, 0.45, 2.6], [5.8, -9.9, 0.24, 1.0],
]
## Ghost crab burrows on the middle of the beach: x, z.
const BURROWS: Array[Vector2] = [
	Vector2(-6.6, -11.2), Vector2(-2.6, -12.2), Vector2(0.8, -12.9), Vector2(3.9, -12.6),
	Vector2(7.0, -11.6), Vector2(10.3, -13.4), Vector2(-1.0, -16.2),
]
## Hatchlings and pilots that know better keep this far from a burrow.
const BURROW_CLEARANCE := 1.4

const SAND_SHADER := preload("res://shaders/sand.gdshader")
const GRASS_SHADER := preload("res://shaders/grass.gdshader")

@export var noise_seed := 7
## Protector mode: holes filled in, sand castles flattened and no tyre ruts
## (flat); litter and fishing line taken away (clean). Read when built.
@export var flat := false
@export var clean := false

var heightmap_texture: ImageTexture
var sand_material: ShaderMaterial
var obstacles: Array[Obstacle] = []

var _nx := 0
var _nz := 0
var _heights := PackedFloat32Array()
var _noise := FastNoiseLite.new()
var _fine := FastNoiseLite.new()
var _buckets := {}
var _generated: Node3D
## Fine grid: for each coarse cell, the index of its block of (FINE + 1)^2 heights
## in _fine_heights, or -1.
var _fine_index := PackedInt32Array()
var _fine_heights := PackedFloat32Array()
var _fine_traces := PackedFloat32Array()
var _fine_cells := 0
var _prints: Array[Vector4] = []  # x, z, dir.x, dir.z
var _print_buckets := {}


## Something on the beach a turtle bumps into or wades through: a capsule from
## [member a] to [member b] (a circle when they are equal).
class Obstacle:
	var a: Vector2
	var b: Vector2
	var radius: float
	var blocks := true
	## Speed multiplier while inside (non-blocking obstacles only).
	var slow := 1.0
	## How tightly it tangles a hatchling crawling into it (0 = not at all).
	var tangle := 0.0
	## What it is, for drawing: "rock", "log", "castle", a kind of litter, "line",
	## "net" or "wrack".
	var kind := ""

	func _init(p_a: Vector2, p_b: Vector2, p_radius: float) -> void:
		a = p_a
		b = p_b
		radius = p_radius

	func closest_point(p: Vector2) -> Vector2:
		var ab := b - a
		var len2 := ab.length_squared()
		if len2 < 1e-9:
			return a
		return a + ab * clampf((p - a).dot(ab) / len2, 0.0, 1.0)


func _ready() -> void:
	flat = flat or NightPlan.flat
	clean = clean or NightPlan.clean
	build()


## Recomputes the terrain and regenerates all scenery.
func build() -> void:
	_noise.seed = noise_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.16
	_noise.fractal_octaves = 3
	_fine.seed = noise_seed + 1
	_fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_fine.frequency = 0.9
	_fine.fractal_octaves = 1
	_compute_heights()
	_build_heightmap()
	_compute_traces()
	if is_instance_valid(_generated):
		_generated.free()
	_generated = Node3D.new()
	_generated.name = "Generated"
	add_child(_generated)
	_build_sand()
	_place_obstacles()
	_scatter_scenery()


# --- Terrain -------------------------------------------------------------------

## Height of the cross-shore profile at [param z] (monotone cubic interpolation).
static func profile_height(z: float) -> float:
	var n := PROFILE.size()
	if z >= PROFILE[0].x:
		return PROFILE[0].y
	if z <= PROFILE[n - 1].x:
		return PROFILE[n - 1].y
	var i := 0
	while PROFILE[i + 1].x > z:
		i += 1
	var p1 := PROFILE[i]
	var p2 := PROFILE[i + 1]
	var span := p1.x - p2.x
	var t := (p1.x - z) / span
	var m1 := _profile_tangent(i)
	var m2 := _profile_tangent(i + 1)
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * p1.y + (t3 - 2.0 * t2 + t) * span * m1 \
			+ (-2.0 * t3 + 3.0 * t2) * p2.y + (t3 - t2) * span * m2


## Slope (height change per metre walked seaward) at profile point [param i].
static func _profile_tangent(i: int) -> float:
	var n := PROFILE.size()
	var before := 0.0
	var after := 0.0
	if i > 0:
		before = (PROFILE[i].y - PROFILE[i - 1].y) / (PROFILE[i - 1].x - PROFILE[i].x)
	if i < n - 1:
		after = (PROFILE[i + 1].y - PROFILE[i].y) / (PROFILE[i].x - PROFILE[i + 1].x)
	if i == 0:
		return after
	if i == n - 1:
		return before
	if before * after <= 0.0:
		return 0.0
	# Harmonic mean (Fritsch–Butland): never overshoots, so the beach has no
	# hidden dips where the slope changes sharply.
	return 2.0 * before * after / (before + after)


## Size of the bumps on the sand: big hummocks on the dunes, gentle on the open
## beach, almost flat where the waves run up and down.
static func _undulation(z: float) -> float:
	var dune := smoothstep(0.5, 4.0, z)
	var swash := smoothstep(-19.0, -22.0, z) * (1.0 - smoothstep(-28.0, -31.0, z))
	return lerpf(0.06, 0.32, dune) * lerpf(1.0, 0.2, swash)


## The shoreline is not quite straight.
static func _shore_bend(x: float) -> float:
	return 1.1 * sin(x * 0.09 + 0.6)


func _compute_heights() -> void:
	_nx = int(round((X_MAX - X_MIN) / CELL)) + 1
	_nz = int(ceil((Z_MAX - Z_MIN) / CELL)) + 1
	_heights.resize(_nx * _nz)
	for j in _nz:
		var z := Z_MIN + j * CELL
		var amp := _undulation(z)
		for i in _nx:
			var x := X_MIN + i * CELL
			var bumps := _noise.get_noise_2d(x, z) + 0.3 * _fine.get_noise_2d(x, z)
			_heights[j * _nx + i] = profile_height(z + _shore_bend(x)) + amp * bumps


func _grid(i: int, j: int) -> float:
	return _heights[clampi(j, 0, _nz - 1) * _nx + clampi(i, 0, _nx - 1)]


## Ground height under (x, z), exactly on the rendered sand triangles.
func height_at(x: float, z: float) -> float:
	var fx := clampf((x - X_MIN) / CELL, 0.0, _nx - 1.0001)
	var fz := clampf((z - Z_MIN) / CELL, 0.0, _nz - 1.0001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	if not _fine_index.is_empty():
		var block := _fine_index[j * (_nx - 1) + i]
		if block >= 0:
			return _fine_height(block, u, v)
	return _coarse_height(i, j, u, v)


func _coarse_height(i: int, j: int, u: float, v: float) -> float:
	var h00 := _heights[j * _nx + i]
	var h10 := _heights[j * _nx + i + 1]
	var h01 := _heights[(j + 1) * _nx + i]
	var h11 := _heights[(j + 1) * _nx + i + 1]
	if u + v <= 1.0:
		return h00 + (h10 - h00) * u + (h01 - h00) * v
	return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)


func _fine_height(block: int, u: float, v: float) -> float:
	var gx := u * FINE
	var gz := v * FINE
	var a := mini(int(gx), FINE - 1)
	var b := mini(int(gz), FINE - 1)
	var uu := gx - a
	var vv := gz - b
	var k := block * (FINE + 1) * (FINE + 1) + b * (FINE + 1) + a
	var h00 := _fine_heights[k]
	var h10 := _fine_heights[k + 1]
	var h01 := _fine_heights[k + FINE + 1]
	var h11 := _fine_heights[k + FINE + 2]
	if uu + vv <= 1.0:
		return h00 + (h10 - h00) * uu + (h01 - h00) * vv
	return h11 + (h01 - h11) * (1.0 - uu) + (h10 - h11) * (1.0 - vv)


## Height gradient (dh/dx, dh/dz), smoothed over [param step] either side.
func gradient_at(x: float, z: float, step := 0.12) -> Vector2:
	return Vector2(
			height_at(x + step, z) - height_at(x - step, z),
			height_at(x, z + step) - height_at(x, z - step)) / (2.0 * step)


## Which way is up for a hatchling at (x, z): the ground's slope over its length.
func normal_at(x: float, z: float) -> Vector3:
	var g := gradient_at(x, z, 0.04)
	return Vector3(-g.x, 1.0, -g.y).normalized()


## How steeply the ground rises under a hatchling at [param p] facing [param dir]
## (rise per metre over its body length; negative going downhill).
func slope_along(p: Vector2, dir: Vector2) -> float:
	const HALF := 0.03
	return (height_at(p.x + dir.x * HALF, p.y + dir.y * HALF)
			- height_at(p.x - dir.x * HALF, p.y - dir.y * HALF)) / (2.0 * HALF)


# --- Traces people left -------------------------------------------------------

## Middle of the vehicle track at [param x].
static func track_z(x: float) -> float:
	return TRACK_Z + TRACK_WAVE * sin(TRACK_FREQ * x + 0.4)


## 0 at [param a], rising to 1 halfway, back to 0 at [param b].
static func _bump(s: float, a: float, b: float) -> float:
	var mid := (a + b) * 0.5
	return smoothstep(a, mid, s) * (1.0 - smoothstep(mid, b, s))


## How much the traces lower (negative) or raise the sand at (x, z).
func trace_height(x: float, z: float) -> float:
	return _rut_height(x, z) + _pit_height(x, z) + _print_height(x, z)


## The holes dug in the sand tonight (none once they are filled in).
func pits() -> Array:
	return [] if flat else PITS


## True inside a rut, a hole or a footprint deep enough to hold a hatchling.
func in_hole(p: Vector2) -> bool:
	return trace_height(p.x, p.y) < -0.025


func _rut_height(x: float, z: float) -> float:
	if flat or x <= TRACK_X.x or x >= TRACK_X.y:
		return 0.0
	var fade := smoothstep(TRACK_X.x, TRACK_X.x + 3.0, x) * (1.0 - smoothstep(TRACK_X.y - 3.0, TRACK_X.y, x))
	var centre := track_z(x)
	var h := 0.0
	for side: float in [-0.5, 0.5]:
		var s := absf(z - centre - side * TRACK_GAUGE)
		if s < RUT_REACH:
			h += -RUT_DEPTH * (1.0 - smoothstep(RUT_HALF_WIDTH - RUT_WALL, RUT_HALF_WIDTH, s)) \
					+ RUT_BERM * _bump(s, RUT_HALF_WIDTH - 0.01, RUT_REACH)
	return h * fade


func _pit_height(x: float, z: float) -> float:
	var h := 0.0
	for pit: Array in pits():
		var r := Vector2(x - pit[0], z - pit[1]).length()
		var radius: float = pit[2]
		if r < radius + PIT_REACH:
			h += -(pit[3] as float) * (1.0 - smoothstep(radius - PIT_WALL, radius, r)) \
					+ PIT_RIM * _bump(r, radius - 0.04, radius + PIT_REACH)
	return h


func _print_height(x: float, z: float) -> float:
	var key := Vector2i(floori(x), floori(z))
	if not _print_buckets.has(key):
		return 0.0
	var h := 0.0
	for k: int in _print_buckets[key]:
		var f := _prints[k]
		var d := Vector2(x - f.x, z - f.y)
		var along := d.dot(Vector2(f.z, f.w)) / FOOT_HALF.x
		var across := d.dot(Vector2(-f.w, f.z)) / FOOT_HALF.y
		var e := Vector2(along, across).length()
		if e < 1.5:
			# A little deeper at the heel.
			var shape := 1.0 - 0.3 * clampf(along, -1.0, 1.0)
			h += -FOOT_DEPTH * shape * (1.0 - smoothstep(0.25, 1.0, e)) + FOOT_RIM * _bump(e, 0.85, 1.5)
	return h


func _make_prints() -> void:
	_prints.clear()
	_print_buckets.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed + 21
	for trail: Array in TRAILS:
		var from: Vector2 = trail[0]
		var to: Vector2 = trail[1]
		var dir := (to - from).normalized()
		var left := Vector2(dir.y, -dir.x)
		var steps := int(from.distance_to(to) / STEP_LENGTH)
		for k in steps:
			var foot := 1.0 if k % 2 == 0 else -1.0
			# The walker meanders a little; toes turn out.
			var centre := from + dir * (k * STEP_LENGTH) + left * (0.15 * sin(k * 0.37) + foot * 0.09)
			var facing := dir.rotated(rng.randf_range(-0.1, 0.1) - foot * 0.1)
			var index := _prints.size()
			_prints.append(Vector4(centre.x, centre.y, facing.x, facing.y))
			var reach := FOOT_HALF.x * 1.55
			for bx in range(floori(centre.x - reach), floori(centre.x + reach) + 1):
				for bz in range(floori(centre.y - reach), floori(centre.y + reach) + 1):
					var key := Vector2i(bx, bz)
					if not _print_buckets.has(key):
						_print_buckets[key] = []
					_print_buckets[key].append(index)


## Splits every coarse cell that has traces in it into a fine grid of heights.
func _compute_traces() -> void:
	_make_prints()
	var cells_x := _nx - 1
	var cells_z := _nz - 1
	_fine_index = PackedInt32Array()
	_fine_index.resize(cells_x * cells_z)
	_fine_index.fill(-1)
	var blocks := 0
	for j in cells_z:
		for i in cells_x:
			if _cell_has_traces(X_MIN + i * CELL, Z_MIN + j * CELL):
				_fine_index[j * cells_x + i] = blocks
				blocks += 1
	_fine_cells = blocks
	var n := FINE + 1
	_fine_heights.resize(blocks * n * n)
	_fine_traces.resize(blocks * n * n)
	for j in cells_z:
		for i in cells_x:
			var block := _fine_index[j * cells_x + i]
			if block < 0:
				continue
			for b in n:
				for a in n:
					var u := float(a) / FINE
					var v := float(b) / FINE
					var trace := trace_height(X_MIN + (i + u) * CELL, Z_MIN + (j + v) * CELL)
					var k := block * n * n + b * n + a
					_fine_traces[k] = trace
					_fine_heights[k] = _coarse_height(i, j, u, v) + trace


func _cell_has_traces(x0: float, z0: float) -> bool:
	var x1 := x0 + CELL
	var z1 := z0 + CELL
	if not flat and x1 > TRACK_X.x and x0 < TRACK_X.y:
		var lo := minf(track_z(x0), track_z(x1))
		var hi := maxf(track_z(x0), track_z(x1))
		for side: float in [-0.5, 0.5]:
			if z1 > lo + side * TRACK_GAUGE - RUT_REACH and z0 < hi + side * TRACK_GAUGE + RUT_REACH:
				return true
	for pit: Array in pits():
		var centre := Vector2(pit[0], pit[1])
		var nearest := Vector2(clampf(centre.x, x0, x1), clampf(centre.y, z0, z1))
		if nearest.distance_to(centre) < (pit[2] as float) + PIT_REACH:
			return true
	var reach := FOOT_HALF.x * 1.55
	for bx in range(floori(x0), floori(x1) + 1):
		for bz in range(floori(z0), floori(z1) + 1):
			var key := Vector2i(bx, bz)
			if not _print_buckets.has(key):
				continue
			for k: int in _print_buckets[key]:
				var f := _prints[k]
				var nearest := Vector2(clampf(f.x, x0, x1), clampf(f.y, z0, z1))
				if nearest.distance_to(Vector2(f.x, f.y)) < reach:
					return true
	return false


func _build_heightmap() -> void:
	var data := PackedByteArray()
	data.resize(_nx * _nz)
	for k in _nx * _nz:
		var t := inverse_lerp(HEIGHTMAP_RANGE.x, HEIGHTMAP_RANGE.y, _heights[k])
		data[k] = clampi(int(round(t * 255.0)), 0, 255)
	var image := Image.create_from_data(_nx, _nz, false, Image.FORMAT_R8, data)
	heightmap_texture = ImageTexture.create_from_image(image)


## Uniforms the water shader needs to look up the sand height under the water.
func heightmap_uniforms() -> Dictionary:
	return {
		"heightmap": heightmap_texture,
		"hm_origin": Vector2(X_MIN, Z_MIN),
		"hm_cell": CELL,
		"hm_dims": Vector2(_nx, _nz),
		"hm_range": HEIGHTMAP_RANGE,
	}


func _build_sand() -> void:
	var builder := LowPoly.Builder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed
	for j in _nz - 1:
		var z0 := Z_MIN + j * CELL
		var z1 := z0 + CELL
		for i in _nx - 1:
			var x0 := X_MIN + i * CELL
			var x1 := x0 + CELL
			var block := _fine_index[j * (_nx - 1) + i]
			if block >= 0:
				_add_fine_cell(builder, block, x0, z0, rng)
				continue
			var p00 := Vector3(x0, _heights[j * _nx + i], z0)
			var p10 := Vector3(x1, _heights[j * _nx + i + 1], z0)
			var p01 := Vector3(x0, _heights[(j + 1) * _nx + i], z1)
			var p11 := Vector3(x1, _heights[(j + 1) * _nx + i + 1], z1)
			var s1 := 1.0 + rng.randf_range(-0.035, 0.035)
			var s2 := 1.0 + rng.randf_range(-0.035, 0.035)
			builder.add_triangle(p00, p10, p01, Color(s1, s1, s1))
			builder.add_triangle(p10, p11, p01, Color(s2, s2, s2))
	sand_material = ShaderMaterial.new()
	sand_material.shader = SAND_SHADER
	var sand := MeshInstance3D.new()
	sand.name = "Sand"
	sand.mesh = builder.commit()
	sand.material_override = sand_material
	sand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_generated.add_child(sand)


## The fine quads of one coarse cell; sand in ruts and holes is a little darker.
func _add_fine_cell(builder: LowPoly.Builder, block: int, x0: float, z0: float,
		rng: RandomNumberGenerator) -> void:
	var n := FINE + 1
	var step := CELL / FINE
	var base := block * n * n
	for b in FINE:
		for a in FINE:
			var k := base + b * n + a
			var p00 := Vector3(x0 + a * step, _fine_heights[k], z0 + b * step)
			var p10 := Vector3(x0 + (a + 1) * step, _fine_heights[k + 1], z0 + b * step)
			var p01 := Vector3(x0 + a * step, _fine_heights[k + n], z0 + (b + 1) * step)
			var p11 := Vector3(x0 + (a + 1) * step, _fine_heights[k + n + 1], z0 + (b + 1) * step)
			var t1 := (_fine_traces[k] + _fine_traces[k + 1] + _fine_traces[k + n]) / 3.0
			var t2 := (_fine_traces[k + 1] + _fine_traces[k + n + 1] + _fine_traces[k + n]) / 3.0
			var s1 := (1.0 + clampf(t1, -0.08, 0.02) * 3.5) * (1.0 + rng.randf_range(-0.02, 0.02))
			var s2 := (1.0 + clampf(t2, -0.08, 0.02) * 3.5) * (1.0 + rng.randf_range(-0.02, 0.02))
			builder.add_triangle(p00, p10, p01, Color(s1, s1, s1))
			builder.add_triangle(p10, p11, p01, Color(s2, s2, s2))


# --- Obstacles -----------------------------------------------------------------

func _place_obstacles() -> void:
	obstacles.clear()
	_buckets.clear()
	for log_data: Array in LOGS:
		var center := Vector2(log_data[0], log_data[1])
		var dir := Vector2.from_angle(deg_to_rad(log_data[2]))
		var half: float = log_data[3] * 0.5
		_add_obstacle(Obstacle.new(center - dir * half, center + dir * half, log_data[4]), "log")
	for rock_data: Array in ROCKS:
		var p := Vector2(rock_data[0], rock_data[1])
		_add_obstacle(Obstacle.new(p, p, rock_data[2]), "rock")
	for castle: Array in ([] if flat else CASTLES):
		var p := Vector2(castle[0], castle[1])
		_add_obstacle(Obstacle.new(p, p, castle[2]), "castle")
	for item: Array in ([] if clean else LITTER):
		var p := Vector2(item[1], item[2])
		var dir := Vector2.from_angle(deg_to_rad(item[3]))
		var half := 0.0
		var radius := 0.05
		match item[0]:
			"bottle":
				half = 0.09
				radius = 0.04
			"can":
				half = 0.05
				radius = 0.035
			"flipflop":
				half = 0.09
			"cup":
				half = 0.03
				radius = 0.05
			"bucket":
				radius = 0.1
			"spade":
				half = 0.1
				radius = 0.04
			"bag":
				radius = 0.16
		var o := Obstacle.new(p - dir * half, p + dir * half, radius)
		if item[0] == "spade":
			o.blocks = false
		elif item[0] == "bag":
			o.blocks = false
			o.tangle = 0.6
		_add_obstacle(o, item[0])
	for tangle_data: Array in ([] if clean else TANGLES):
		var p := Vector2(tangle_data[0], tangle_data[1])
		var tangle := Obstacle.new(p, p, tangle_data[2])
		tangle.blocks = false
		tangle.tangle = tangle_data[3]
		_add_obstacle(tangle, "net" if tangle.tangle > 1.5 else "line")
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed + 11
	var x := -20.0
	while x < 20.0:
		x += rng.randf_range(0.18, 0.4)
		if _noise.get_noise_2d(x * 3.0, 91.0) < -0.25:
			continue  # gaps in the wrack line
		var p := Vector2(x, wrack_z(x) + rng.randf_range(-0.35, 0.35))
		var clump := Obstacle.new(p, p, rng.randf_range(0.05, 0.13))
		clump.blocks = false
		clump.slow = WRACK_SLOW
		_add_obstacle(clump, "wrack")


func wrack_z(x: float) -> float:
	return WRACK_Z + 0.9 * sin(x * 0.31) - _shore_bend(x)


func _add_obstacle(o: Obstacle, kind: String) -> void:
	o.kind = kind
	obstacles.append(o)
	var lo := Vector2(minf(o.a.x, o.b.x), minf(o.a.y, o.b.y)) - Vector2.ONE * o.radius
	var hi := Vector2(maxf(o.a.x, o.b.x), maxf(o.a.y, o.b.y)) + Vector2.ONE * o.radius
	for bx in range(floori(lo.x), floori(hi.x) + 1):
		for bz in range(floori(lo.y), floori(hi.y) + 1):
			var key := Vector2i(bx, bz)
			if not _buckets.has(key):
				_buckets[key] = []
			_buckets[key].append(o)


func _nearby(p: Vector2) -> Array:
	var result := []
	var cx := floori(p.x)
	var cz := floori(p.y)
	for bx in range(cx - 1, cx + 2):
		for bz in range(cz - 1, cz + 2):
			var key := Vector2i(bx, bz)
			if _buckets.has(key):
				result.append_array(_buckets[key])
	return result


## Moves a turtle of [param radius] at [param p] out of anything solid and back
## inside the playable strip.
func resolve(p: Vector2, radius: float) -> Vector2:
	for o: Obstacle in _nearby(p):
		if not o.blocks:
			continue
		var c := o.closest_point(p)
		var d := p - c
		var min_dist := o.radius + radius
		var dist2 := d.length_squared()
		if dist2 < min_dist * min_dist:
			var dist := sqrt(dist2)
			var away := d / dist if dist > 1e-6 else Vector2(0.0, -1.0)
			p = c + away * min_dist
	p.x = clampf(p.x, PLAY_X_MIN, PLAY_X_MAX)
	p.y = clampf(p.y, Z_MIN + 3.0, PLAY_Z_MAX)
	return p


## True where a hatchling has gone too far towards the lights to come back.
static func is_lost_zone(p: Vector2) -> bool:
	return p.y > LOST_Z or (p.x > LOST_X and p.y > LOST_X_SEAWARD_LIMIT)


## Speed multiplier from soft things underfoot (seaweed) at [param p].
func slow_factor(p: Vector2) -> float:
	var factor := 1.0
	for o: Obstacle in _nearby(p):
		if o.blocks or o.tangle > 0.0:
			continue
		if p.distance_squared_to(o.closest_point(p)) < o.radius * o.radius:
			factor = minf(factor, o.slow)
	return factor


## How tightly fishing line or plastic at [param p] would hold a hatchling
## (0 where there is none).
func tangle_at(p: Vector2) -> float:
	var strength := 0.0
	for o: Obstacle in _nearby(p):
		if o.tangle > 0.0 and p.distance_squared_to(o.closest_point(p)) < o.radius * o.radius:
			strength = maxf(strength, o.tangle)
	return strength


## Places a hatchling that knows the beach would keep away from: holes, fishing
## line and crab burrows, as (x, z, radius).
func danger_spots() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for pit: Array in pits():
		spots.append(Vector3(pit[0], pit[1], (pit[2] as float) + 0.15))
	for o in obstacles:
		if o.tangle > 0.0:
			spots.append(Vector3(o.a.x, o.a.y, o.radius + 0.15))
	for burrow in BURROWS:
		spots.append(Vector3(burrow.x, burrow.y, BURROW_CLEARANCE))
	return spots


## Direction pointing away from nearby solid obstacles, stronger when closer.
func avoidance(p: Vector2, reach: float) -> Vector2:
	var push := Vector2.ZERO
	for o: Obstacle in _nearby(p):
		if not o.blocks:
			continue
		var d := p - o.closest_point(p)
		var dist := d.length() - o.radius
		if dist < reach and d.length_squared() > 1e-9:
			push += d.normalized() * (1.0 - maxf(dist, 0.0) / reach)
	return push


# --- Scenery -------------------------------------------------------------------

func _scatter_scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed + 3
	var props := StandardMaterial3D.new()
	props.vertex_color_use_as_albedo = true
	props.roughness = 0.9

	for o in obstacles:
		if o.kind != "rock" and o.kind != "log":
			continue
		var node := MeshInstance3D.new()
		node.material_override = props
		var mid := (o.a + o.b) * 0.5
		var ground := height_at(mid.x, mid.y)
		if o.kind == "rock":
			node.mesh = LowPoly.ellipsoid(Vector3(2.0, 1.3, 2.0) * o.radius,
					Color(0.42, 0.42, 0.44), 7, 4, rng, 0.08, 0.12)
			node.position = Vector3(mid.x, ground + o.radius * 0.35, mid.y)
			node.rotation.y = rng.randf() * TAU
		else:
			node.mesh = BeachProps.driftwood(o.a.distance_to(o.b) + o.radius, o.radius, rng)
			node.position = Vector3(mid.x, ground + o.radius * 0.7, mid.y)
			node.rotation.y = -(o.b - o.a).angle()
		_generated.add_child(node)

	_generated.add_child(_traces_scenery(rng, props))
	_generated.add_child(_wrack(rng, props))
	_generated.add_child(_grass(rng))
	_generated.add_child(_small_things(rng, props))
	for nest in NESTS:
		_generated.add_child(_nest(nest, rng, props))


## Sandcastles, litter, fishing line and crab burrows.
func _traces_scenery(rng: RandomNumberGenerator, material: Material) -> Node3D:
	var group := Node3D.new()
	group.name = "Traces"
	var plastic := StandardMaterial3D.new()
	plastic.vertex_color_use_as_albedo = true
	plastic.roughness = 0.35
	plastic.metallic_specular = 0.7
	for o in obstacles:
		var node := MeshInstance3D.new()
		var mid := (o.a + o.b) * 0.5
		var flat_angle := -(o.b - o.a).angle() if o.a != o.b else rng.randf() * TAU
		node.position = Vector3(mid.x, height_at(mid.x, mid.y), mid.y)
		node.rotation.y = flat_angle
		match o.kind:
			"castle":
				node.mesh = BeachProps.sandcastle(o.radius, rng)
				node.material_override = material
				node.position.y -= 0.02
			"bottle", "can", "cup", "flipflop", "bucket", "spade", "bag":
				node.mesh = BeachProps.litter(o.kind, rng)
				node.material_override = plastic
				node.position.y -= 0.004
			"line", "net":
				node.mesh = BeachProps.net(self, o.a, o.radius, rng) if o.kind == "net" \
						else BeachProps.fishing_line(self, o.a, o.radius, rng)
				node.material_override = plastic
				node.position = Vector3.ZERO
				node.rotation = Vector3.ZERO
			_:
				node.free()
				continue
		group.add_child(node)
	for burrow in BURROWS:
		var hole := MeshInstance3D.new()
		hole.mesh = BeachProps.burrow(rng)
		hole.material_override = material
		hole.position = Vector3(burrow.x, height_at(burrow.x, burrow.y), burrow.y)
		group.add_child(hole)
	return group


func _wrack(rng: RandomNumberGenerator, material: Material) -> MultiMeshInstance3D:
	var builder := LowPoly.Builder.new()
	for k in 3:
		var blob := Transform3D(Basis.from_scale(Vector3(1.0, 0.2, 0.45)).rotated(Vector3.UP, k * 1.1),
				Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3)))
		builder.add_mesh(LowPoly.sphere(6, 3), blob, Color(0.2, 0.22, 0.12), 0.15, rng)
	var mesh := builder.commit()
	var transforms: Array[Transform3D] = []
	for o in obstacles:
		if o.kind != "wrack":
			continue
		var s := o.radius * 2.0
		var basis := Basis.from_scale(Vector3(s, s * rng.randf_range(0.4, 0.8), s)) \
				.rotated(Vector3.UP, rng.randf() * TAU)
		transforms.append(Transform3D(basis, Vector3(o.a.x, height_at(o.a.x, o.a.y), o.a.y)))
	return _multimesh("Wrack", mesh, transforms, material, false)


func _grass(rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var builder := LowPoly.Builder.new()
	for k in 6:
		var angle := rng.randf() * TAU
		var base := Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05))
		var lean := Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(0.04, 0.16)
		var height := rng.randf_range(0.28, 0.55)
		var side := Vector3(-sin(angle), 0.0, cos(angle)) * 0.008
		var tip := base + lean + Vector3.UP * height
		var tint := rng.randf_range(0.85, 1.1)
		builder.add_triangle(base - side, base + side, tip, Color(tint, tint, tint),
				Vector2(0, 0), Vector2(0, 0), Vector2(0, 1), Vector3.UP)
	var mesh := builder.commit()
	var transforms: Array[Transform3D] = []
	var tries := 0
	while transforms.size() < 1800 and tries < 20000:
		tries += 1
		var x := rng.randf_range(X_MIN + 1.0, X_MAX - 1.0)
		var z := rng.randf_range(0.8, Z_MAX - 0.5)
		var density := smoothstep(0.8, 3.5, z) * (0.55 + 0.45 * _noise.get_noise_2d(x * 2.0, z * 2.0))
		if rng.randf() > density or _near_nest(Vector2(x, z), 0.9):
			continue
		var s := rng.randf_range(0.7, 1.3)
		var basis := Basis.from_scale(Vector3(s, s, s)).rotated(Vector3.UP, rng.randf() * TAU)
		transforms.append(Transform3D(basis, Vector3(x, height_at(x, z) - 0.01, z)))
	var material := ShaderMaterial.new()
	material.shader = GRASS_SHADER
	return _multimesh("Grass", mesh, transforms, material, true)


func _small_things(rng: RandomNumberGenerator, material: Material) -> Node3D:
	var group := Node3D.new()
	group.name = "ShellsAndPebbles"
	var shell := LowPoly.flatten(LowPoly.sphere(6, 2, true),
			Transform3D(Basis.from_scale(Vector3(1.0, 0.5, 0.8)), Vector3.ZERO), Color(0.92, 0.86, 0.82))
	var pebble := LowPoly.ellipsoid(Vector3(1.0, 0.55, 0.8), Color(0.5, 0.49, 0.47), 5, 3, rng, 0.1, 0.1)
	for kind in 2:
		var transforms: Array[Transform3D] = []
		for k in 700:
			var x := rng.randf_range(-14.0, 14.0)
			var z := rng.randf_range(-24.0, 1.5)
			var s := rng.randf_range(0.008, 0.03)
			var up := normal_at(x, z)
			var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
			basis = basis.scaled(Vector3(s, s, s))
			transforms.append(Transform3D(basis, Vector3(x, height_at(x, z) - s * 0.1, z)))
		group.add_child(_multimesh("Shells" if kind == 0 else "Pebbles",
				shell if kind == 0 else pebble, transforms, material, false))
	return group


## The nest: a shallow crater with bits of eggshell around it.
func _near_nest(p: Vector2, distance: float) -> bool:
	for nest in NESTS:
		if p.distance_to(nest) < distance:
			return true
	return false


func _nest(at: Vector2, rng: RandomNumberGenerator, material: Material) -> Node3D:
	var nest := Node3D.new()
	nest.name = "Nest"
	nest.position = Vector3(at.x, height_at(at.x, at.y), at.y)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.06
	rim.outer_radius = 0.2
	rim.rings = 10
	rim.ring_segments = 4
	var rim_node := MeshInstance3D.new()
	rim_node.mesh = LowPoly.flatten(rim, Transform3D(Basis.from_scale(Vector3(1.0, 0.35, 1.0)), Vector3.ZERO),
			Color(0.62, 0.53, 0.4), 0.06, rng)
	rim_node.material_override = material
	nest.add_child(rim_node)
	var hole := MeshInstance3D.new()
	hole.mesh = LowPoly.ellipsoid(Vector3(0.15, 0.004, 0.15), Color(0.09, 0.08, 0.06), 8, 2)
	hole.material_override = material
	hole.position.y = 0.001
	nest.add_child(hole)
	var shell := LowPoly.flatten(LowPoly.sphere(5, 2, true),
			Transform3D(Basis.from_scale(Vector3(0.012, 0.008, 0.01)), Vector3.ZERO), Color(0.95, 0.94, 0.9))
	for k in 14:
		var piece := MeshInstance3D.new()
		piece.mesh = shell
		piece.material_override = material
		var angle := rng.randf() * TAU
		var dist := rng.randf_range(0.1, 0.32)
		piece.position = Vector3(cos(angle) * dist, 0.01, sin(angle) * dist)
		piece.rotation = Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))
		nest.add_child(piece)
	return nest


func _multimesh(node_name: String, mesh: Mesh, transforms: Array[Transform3D],
		material: Material, shadows: bool) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for k in transforms.size():
		multimesh.set_instance_transform(k, transforms[k])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
