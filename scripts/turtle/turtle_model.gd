@tool
class_name TurtleModel
extends MeshInstance3D
## A low-poly green turtle hatchling, built in code. The parts are posed by
## shaders/turtle.gdshader from the crawl stroke, so no skeleton or animation
## files are needed, and a whole clutch can share the same mesh.
## Real green turtle hatchlings are about 5 cm long: a dark carapace of plated
## scutes with a thin white margin, a white underside, and long front flippers
## edged in white. The alpha of each vertex colour is how wet and shiny that
## part is (see the shader).

enum Mode { REST, CRAWL, SWIM }

const SHELL_COLOR := Color(0.085, 0.105, 0.1, 1.0)
const SCUTE_COLOR := Color(0.11, 0.135, 0.125, 1.0)
const RIM_COLOR := Color(0.8, 0.82, 0.78, 0.7)
const SKIN_COLOR := Color(0.12, 0.14, 0.135, 0.3)
const BELLY_COLOR := Color(0.84, 0.85, 0.8, 0.25)
const SIDE_COLOR := Color(0.5, 0.53, 0.52, 0.3)
const UNDER_FLIPPER := Color(0.55, 0.57, 0.55, 0.35)
## The thin pale trailing edge of a flipper, softer than the shell rim.
const FLIPPER_EDGE := Color(0.5, 0.52, 0.49, 0.3)
const EYE_COLOR := Color(0.012, 0.012, 0.014, 1.0)
const SHADER := preload("res://shaders/turtle.gdshader")

## The carapace, in metres: half its width, how far it reaches forward and back
## of the middle, the height of its dome above the edge, and the edge's height.
const SHELL_HALF_WIDTH := 0.0215
const SHELL_FRONT := 0.025
const SHELL_BACK := 0.029
const SHELL_DOME := 0.0105
const SHELL_EDGE := 0.0065
const BELLY_Y := 0.0022

## Hinge points of the moving parts, indexed like the part tags: the shell (0,
## unused), the head, then front left, front right, hind left, hind right flippers.
const PIVOTS: Array[Vector3] = [
	Vector3.ZERO, Vector3(0.0, 0.0102, -0.0195),
	Vector3(-0.016, 0.0085, -0.013), Vector3(0.016, 0.0085, -0.013),
	Vector3(-0.0135, 0.0065, 0.021), Vector3(0.0135, 0.0065, 0.021),
]
## Front flippers: length, widest chord, thickness at the root.
const FRONT_FLIPPER := Vector3(0.041, 0.0135, 0.0026)
const HIND_FLIPPER := Vector3(0.017, 0.011, 0.002)

## The ring between the inner scutes and the marginal scutes, sampled every
## 15 degrees from the front (radius in the unit disc the carapace is drawn in).
const RING := 0.8
const RING_STEPS := 24

static var _mesh: ArrayMesh


func _ready() -> void:
	mesh = shared_mesh()
	material_override = make_material(false)


## Poses the hatchling. [param stroke] counts crawl strokes (one per unit);
## [param effort] is 0 when still and 1 when crawling flat out.
func animate(mode: Mode, stroke: float, effort: float, swim_phase: float) -> void:
	(material_override as ShaderMaterial).set_shader_parameter("pose", pose(mode, stroke, effort, swim_phase))


static func pose(mode: Mode, stroke: float, effort: float, swim_phase: float) -> Color:
	return Color(fposmod(stroke, 1.0), effort, float(mode), fposmod(swim_phase, 1.0))


## Material for one turtle, or for a MultiMesh that passes poses as custom data.
static func make_material(per_instance: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("pivots", PackedVector3Array(PIVOTS))
	material.set_shader_parameter("per_instance", per_instance)
	return material


## The hatchling mesh, built once and shared by every turtle.
static func shared_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var b := LowPoly.Builder.new()
	b.part = 0
	_build_carapace(b)
	_build_underside(b)
	_build_tail(b)
	b.part = 1
	_build_head(b)
	for k in 4:
		b.part = 2 + k
		var side := -1.0 if k % 2 == 0 else 1.0
		if k < 2:
			_build_flipper(b, PIVOTS[2 + k], side, FRONT_FLIPPER, 0.42, 0.2,
					[0.55, 0.82, 1.0, 0.96, 0.8, 0.55, 0.15], [0.0, 0.15, 0.35, 0.55, 0.75, 0.9, 1.0])
		else:
			_build_flipper(b, PIVOTS[2 + k], side, HIND_FLIPPER, 0.95, 0.25,
					[0.6, 0.95, 1.0, 0.75, 0.2], [0.0, 0.25, 0.5, 0.8, 1.0])
	_mesh = b.commit()
	return _mesh


## A point of the carapace from the unit disc it is laid out in: x across, y
## along (negative towards the head). Radius 1 is the edge.
static func shell_point(d: Vector2, lift := 0.0) -> Vector3:
	var r := d.length()
	var x := d.x * SHELL_HALF_WIDTH * (1.0 - 0.06 * d.y) * (1.0 - 0.2 * pow(maxf(d.y, 0.0), 2.0))
	var z := d.y * (SHELL_BACK if d.y > 0.0 else SHELL_FRONT)
	# A low dome that flattens out towards the edge, with a ridge down the middle.
	var dome := pow(maxf(cos(minf(r, 1.0) * PI * 0.5), 0.0), 0.8)
	var keel := 0.0011 * exp(-pow(d.x / 0.14, 2.0)) * dome
	var droop := 0.0006 * maxf(r - 1.0, 0.0) / 0.06
	return Vector3(x, SHELL_EDGE + SHELL_DOME * dome + keel + lift - droop, z)


static func _ring(step: int) -> Vector2:
	var a := TAU * float(posmod(step, RING_STEPS)) / RING_STEPS
	return Vector2(sin(a), -cos(a)) * RING


## The plated top: five vertebral scutes down the middle, four costal scutes each
## side, and a ring of marginal scutes with a thin pale edge, saw-toothed at the
## back. Each scute rises a little to its middle, so its facets catch the light.
static func _build_carapace(b: LowPoly.Builder) -> void:
	var z: Array[float] = [-0.773, -0.464, -0.155, 0.155, 0.464, 0.773]
	for side: float in [-1.0, 1.0]:
		var s := side
		var corner := func(k: int) -> Vector2:
			return Vector2(s * 0.2, z[k])
		var apex := func(k: int) -> Vector2:
			return Vector2(s * 0.3, (z[k] + z[k + 1]) * 0.5)
		var ring := func(step: int) -> Vector2:
			return _ring(step if s > 0.0 else RING_STEPS - step)
		# Costal scutes, between the vertebral column and the ring.
		_scute(b, [ring.call(1), ring.call(2), ring.call(3), ring.call(4),
				apex.call(1), corner.call(1), apex.call(0)], SCUTE_COLOR, 0.0011)
		_scute(b, [ring.call(4), ring.call(5), ring.call(6), apex.call(2), corner.call(2), apex.call(1)],
				SHELL_COLOR, 0.0011)
		_scute(b, [ring.call(6), ring.call(7), ring.call(8), apex.call(3), corner.call(3), apex.call(2)],
				SCUTE_COLOR, 0.0011)
		_scute(b, [ring.call(8), ring.call(9), ring.call(10), ring.call(11), apex.call(4),
				corner.call(4), apex.call(3)], SHELL_COLOR, 0.0011)
	var vertebral := func(k: int) -> Array:
		var right := [Vector2(0.2, z[k]), Vector2(0.3, (z[k] + z[k + 1]) * 0.5), Vector2(0.2, z[k + 1])]
		if k == 0:
			right = [_ring(0), _ring(1), Vector2(0.3, (z[0] + z[1]) * 0.5), Vector2(0.2, z[1])]
		elif k == 4:
			right = [Vector2(0.2, z[4]), Vector2(0.3, (z[4] + z[5]) * 0.5), _ring(11), _ring(12)]
		var outline := right.duplicate()
		for i in range(right.size() - 1, -1, -1):
			var p: Vector2 = right[i]
			if absf(p.x) > 0.001:
				outline.append(Vector2(-p.x, p.y))
		return outline
	for k in 5:
		_scute(b, vertebral.call(k), SHELL_COLOR if k % 2 == 0 else SCUTE_COLOR, 0.0013)
	# Marginal scutes: dark, then a thin pale edge.
	for i in RING_STEPS:
		var a := TAU * float(i) / RING_STEPS
		var c := TAU * float(i + 1) / RING_STEPS
		var dir_a := Vector2(sin(a), -cos(a))
		var dir_c := Vector2(sin(c), -cos(c))
		var mid := (a + c) * 0.5
		var dir_mid := Vector2(sin(mid), -cos(mid))
		var inner_a := shell_point(dir_a * RING)
		var inner_c := shell_point(dir_c * RING)
		var band_a := shell_point(dir_a * 0.94)
		var band_c := shell_point(dir_c * 0.94)
		var edge_a := shell_point(dir_a)
		var edge_c := shell_point(dir_c)
		var color := SHELL_COLOR if i % 2 == 0 else SCUTE_COLOR
		b.add_quad(inner_a, inner_c, band_c, band_a, color, Vector3.UP)
		b.add_quad(band_a, band_c, edge_c, edge_a, RIM_COLOR, Vector3.UP)
		# The back edge is saw-toothed: each marginal there ends in a point.
		if dir_mid.y > 0.45:
			var tooth := shell_point(dir_mid * 1.06)
			b.add_face(edge_a, edge_c, tooth, RIM_COLOR, Vector3.UP)
			b.add_face(edge_a, edge_c, tooth, RIM_COLOR, Vector3.DOWN)


## One scute: a fan from its raised middle to its outline (points in the disc).
static func _scute(b: LowPoly.Builder, outline: Array, color: Color, bulge: float) -> void:
	var centre := Vector2.ZERO
	for p: Vector2 in outline:
		centre += p
	centre /= outline.size()
	var top := shell_point(centre, bulge)
	for i in outline.size():
		b.add_face(top, shell_point(outline[i]), shell_point(outline[(i + 1) % outline.size()]), color, Vector3.UP)


## The white plastron and the pale band between it and the carapace edge.
static func _build_underside(b: LowPoly.Builder) -> void:
	var middle := Vector3(0.0, BELLY_Y - 0.0004, 0.001)
	for i in RING_STEPS:
		var a := TAU * float(i) / RING_STEPS
		var c := TAU * float(i + 1) / RING_STEPS
		var dir_a := Vector2(sin(a), -cos(a))
		var dir_c := Vector2(sin(c), -cos(c))
		var edge_a := shell_point(dir_a)
		var edge_c := shell_point(dir_c)
		var belly_a := _belly_point(dir_a)
		var belly_c := _belly_point(dir_c)
		var out := Vector3(dir_a.x + dir_c.x, -0.6, dir_a.y + dir_c.y)
		b.add_quad(edge_a, edge_c, belly_c, belly_a, SIDE_COLOR, out)
		b.add_face(middle, belly_a, belly_c, BELLY_COLOR, Vector3.DOWN)


static func _belly_point(dir: Vector2) -> Vector3:
	var p := shell_point(dir * 0.86)
	return Vector3(p.x, BELLY_Y, p.z)


static func _build_tail(b: LowPoly.Builder) -> void:
	var root := Vector3(0.0, 0.0045, 0.026)
	var tip := Vector3(0.0, 0.0035, 0.034)
	var l := root + Vector3(-0.0025, 0.0, 0.0)
	var r := root + Vector3(0.0025, 0.0, 0.0)
	var t := root + Vector3(0.0, 0.0018, 0.0)
	var d := root + Vector3(0.0, -0.0015, 0.0)
	b.add_face(l, t, tip, SKIN_COLOR, Vector3(-1, 1, 0))
	b.add_face(t, r, tip, SKIN_COLOR, Vector3(1, 1, 0))
	b.add_face(r, d, tip, BELLY_COLOR, Vector3(1, -1, 0))
	b.add_face(d, l, tip, BELLY_COLOR, Vector3(-1, -1, 0))


## A rounded head with a short beak, dark above and white below, big dark eyes,
## and a short neck back under the shell.
static func _build_head(b: LowPoly.Builder) -> void:
	var pivot := PIVOTS[1]
	var centre := pivot + Vector3(0.0, 0.0008, -0.0098)
	var size := Vector3(0.015, 0.012, 0.0185)
	var sphere := LowPoly.sphere(9, 6)
	var arrays := sphere.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var shaped := PackedVector3Array()
	shaped.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		# Narrow and lower the front into a blunt beak; flatten the top.
		var front := clampf(-v.z * 2.0, 0.0, 1.0)
		v.x *= 1.0 - 0.3 * front * front
		v.y = v.y * (0.85 if v.y > 0.0 else 1.0) - 0.08 * front * front
		shaped[i] = centre + v * size
	for t in index.size() / 3:
		var p := shaped[index[t * 3]]
		var q := shaped[index[t * 3 + 1]]
		var r := shaped[index[t * 3 + 2]]
		var mid := (p + q + r) / 3.0
		var color := BELLY_COLOR if mid.y < centre.y - size.y * 0.18 else SKIN_COLOR
		b.add_face(p, q, r, color, mid - centre)
	for side: float in [-1.0, 1.0]:
		b.add_mesh(LowPoly.sphere(6, 4), Transform3D(Basis.from_scale(Vector3.ONE * 0.0037),
				centre + Vector3(side * 0.0057, 0.0019, -0.0042)), EYE_COLOR)
	var neck := CylinderMesh.new()
	neck.radial_segments = 7
	neck.rings = 1
	neck.top_radius = 0.0045
	neck.bottom_radius = 0.0055
	neck.height = 0.008
	b.add_mesh(neck, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), pivot + Vector3(0.0, -0.001, 0.0015)), SKIN_COLOR)


## A flat, tapering flipper reaching out from [param pivot]: dark on top with a
## white trailing edge and tip, paler below. [param widths] is the chord at each
## of [param stations] along its length (fractions of [param size].y and .x).
static func _build_flipper(b: LowPoly.Builder, pivot: Vector3, side: float, size: Vector3,
		sweep: float, droop: float, widths: Array, stations: Array) -> void:
	var basis := Basis(Vector3.UP, -side * sweep) * Basis(Vector3.BACK, -side * droop)
	var rows: Array[PackedVector3Array] = []
	var tops: Array[PackedVector3Array] = []
	var bottoms: Array[PackedVector3Array] = []
	for k in stations.size():
		var t: float = stations[k]
		var chord: float = widths[k] * size.y
		var thick := size.z * (1.0 - 0.75 * t)
		# The tip curves back a little.
		var lead := -chord * 0.35 + size.y * 0.3 * t * t
		var span := side * size.x * t
		var fractions := [0.0, 0.45, 0.88, 1.0]
		var top_y := [0.0, thick * 0.5, thick * 0.25, 0.0]
		var bottom_y := [0.0, -thick * 0.5, -thick * 0.2, 0.0]
		var top := PackedVector3Array()
		var bottom := PackedVector3Array()
		for j in 4:
			var along: float = lead + chord * fractions[j]
			top.append(pivot + basis * Vector3(span, top_y[j], along))
			bottom.append(pivot + basis * Vector3(span, bottom_y[j], along))
		tops.append(top)
		bottoms.append(bottom)
	var up := basis * Vector3.UP
	for k in stations.size() - 1:
		var tip: bool = stations[k] >= 0.85
		for j in 3:
			var color := FLIPPER_EDGE if j == 2 or tip else SKIN_COLOR
			b.add_quad(tops[k][j], tops[k][j + 1], tops[k + 1][j + 1], tops[k + 1][j], color, up)
			b.add_quad(bottoms[k][j], bottoms[k][j + 1], bottoms[k + 1][j + 1], bottoms[k + 1][j],
					FLIPPER_EDGE if j == 2 else UNDER_FLIPPER, -up)
	# Close the root and the leading/trailing edges are already shared.
	var root_top := tops[0]
	var root_bottom := bottoms[0]
	for j in 3:
		b.add_quad(root_top[j], root_top[j + 1], root_bottom[j + 1], root_bottom[j], SKIN_COLOR,
				basis * Vector3(-side, 0.0, 0.0))
