@tool
class_name Beach
extends Node3D
## The beach the hatchlings cross.
##
## Heights live on one regular grid that is both the rendered sand and the ground
## the turtles walk on, so nothing floats or sinks into it. The sea lies towards -Z
## and the nest sits near the origin at the foot of the dunes. Units are metres.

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

const SAND_SHADER := preload("res://shaders/sand.gdshader")
const GRASS_SHADER := preload("res://shaders/grass.gdshader")

@export var noise_seed := 7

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


## Something on the beach a turtle bumps into or wades through: a capsule from
## [member a] to [member b] (a circle when they are equal).
class Obstacle:
	var a: Vector2
	var b: Vector2
	var radius: float
	var blocks := true
	## Speed multiplier while inside (non-blocking obstacles only).
	var slow := 1.0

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
	var h00 := _heights[j * _nx + i]
	var h10 := _heights[j * _nx + i + 1]
	var h01 := _heights[(j + 1) * _nx + i]
	var h11 := _heights[(j + 1) * _nx + i + 1]
	if u + v <= 1.0:
		return h00 + (h10 - h00) * u + (h01 - h00) * v
	return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)


## Height gradient (dh/dx, dh/dz), smoothed over about a turtle's length.
func gradient_at(x: float, z: float) -> Vector2:
	const STEP := 0.12
	return Vector2(
			height_at(x + STEP, z) - height_at(x - STEP, z),
			height_at(x, z + STEP) - height_at(x, z - STEP)) / (2.0 * STEP)


func normal_at(x: float, z: float) -> Vector3:
	var g := gradient_at(x, z)
	return Vector3(-g.x, 1.0, -g.y).normalized()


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


# --- Obstacles -----------------------------------------------------------------

func _place_obstacles() -> void:
	obstacles.clear()
	_buckets.clear()
	for log_data: Array in LOGS:
		var center := Vector2(log_data[0], log_data[1])
		var dir := Vector2.from_angle(deg_to_rad(log_data[2]))
		var half: float = log_data[3] * 0.5
		_add_obstacle(Obstacle.new(center - dir * half, center + dir * half, log_data[4]))
	for rock_data: Array in ROCKS:
		var p := Vector2(rock_data[0], rock_data[1])
		_add_obstacle(Obstacle.new(p, p, rock_data[2]))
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
		_add_obstacle(clump)


func wrack_z(x: float) -> float:
	return WRACK_Z + 0.9 * sin(x * 0.31) - _shore_bend(x)


func _add_obstacle(o: Obstacle) -> void:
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
		if o.blocks:
			continue
		if p.distance_squared_to(o.closest_point(p)) < o.radius * o.radius:
			factor = minf(factor, o.slow)
	return factor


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
		if not o.blocks:
			continue
		var node := MeshInstance3D.new()
		node.material_override = props
		var mid := (o.a + o.b) * 0.5
		var ground := height_at(mid.x, mid.y)
		if o.a == o.b:
			node.mesh = LowPoly.ellipsoid(Vector3(2.0, 1.3, 2.0) * o.radius,
					Color(0.42, 0.42, 0.44), 7, 4, rng, 0.08, 0.12)
			node.position = Vector3(mid.x, ground + o.radius * 0.35, mid.y)
			node.rotation.y = rng.randf() * TAU
		else:
			node.mesh = _log_mesh(o.a.distance_to(o.b) + o.radius, o.radius, rng)
			node.position = Vector3(mid.x, ground + o.radius * 0.7, mid.y)
			node.rotation.y = -(o.b - o.a).angle()
		_generated.add_child(node)

	_generated.add_child(_wrack(rng, props))
	_generated.add_child(_grass(rng))
	_generated.add_child(_small_things(rng, props))
	for nest in NESTS:
		_generated.add_child(_nest(nest, rng, props))


func _log_mesh(length: float, radius: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius * 0.85
	cylinder.bottom_radius = radius
	cylinder.height = length
	cylinder.radial_segments = 7
	cylinder.rings = 2
	# Lay the cylinder along +X.
	var lay := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)
	return LowPoly.flatten(cylinder, lay, Color(0.5, 0.45, 0.38), 0.1, rng)


func _wrack(rng: RandomNumberGenerator, material: Material) -> MultiMeshInstance3D:
	var builder := LowPoly.Builder.new()
	for k in 3:
		var blob := Transform3D(Basis.from_scale(Vector3(1.0, 0.2, 0.45)).rotated(Vector3.UP, k * 1.1),
				Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3)))
		builder.add_mesh(LowPoly.sphere(6, 3), blob, Color(0.2, 0.22, 0.12), 0.15, rng)
	var mesh := builder.commit()
	var transforms: Array[Transform3D] = []
	for o in obstacles:
		if o.blocks:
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
