@tool
class_name TurtleModel
extends MeshInstance3D
## A low-poly green turtle hatchling built from primitives. The parts are posed
## by shaders/turtle.gdshader from the crawl stroke, so no skeleton or animation
## files are needed, and a whole clutch can share the same mesh.
## Real green turtle hatchlings are about 5 cm long: dark on top, with pale edges
## and a white underside.

enum Mode { REST, CRAWL, SWIM }

const SHELL_COLOR := Color(0.1, 0.12, 0.11)
const RIM_COLOR := Color(0.78, 0.8, 0.76)
const SKIN_COLOR := Color(0.14, 0.16, 0.15)
const SHADER := preload("res://shaders/turtle.gdshader")

## Hinge points of the moving parts, indexed like the part tags: the shell (0,
## unused), the head, then front left, front right, hind left, hind right flippers.
const PIVOTS: Array[Vector3] = [
	Vector3.ZERO, Vector3(0.0, 0.012, -0.03),
	Vector3(-0.017, 0.009, -0.016), Vector3(0.017, 0.009, -0.016),
	Vector3(-0.015, 0.007, 0.022), Vector3(0.015, 0.007, 0.022),
]
const FRONT_FLIPPER := Vector3(0.042, 0.004, 0.013)
const HIND_FLIPPER := Vector3(0.018, 0.003, 0.011)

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
	_add(b, LowPoly.sphere(9, 4), Vector3(0.044, 0.016, 0.058), Vector3(0, 0.013, 0), SHELL_COLOR)
	_add(b, LowPoly.sphere(9, 3), Vector3(0.047, 0.009, 0.061), Vector3(0, 0.009, 0.001), RIM_COLOR)
	# A raised ridge down the middle of the shell.
	_add(b, LowPoly.sphere(5, 3), Vector3(0.012, 0.012, 0.048), Vector3(0, 0.017, 0.002), SKIN_COLOR)

	b.part = 1
	var head := PIVOTS[1]
	_add(b, LowPoly.sphere(7, 4), Vector3(0.016, 0.013, 0.02), head + Vector3(0, 0.001, -0.006), SKIN_COLOR)
	for side in [-1.0, 1.0]:
		_add(b, LowPoly.sphere(5, 3), Vector3(0.004, 0.004, 0.004),
				head + Vector3(side * 0.0065, 0.004, -0.011), Color(0.02, 0.02, 0.02))

	# Front flippers are long paddles; hind flippers small.
	for k in 4:
		b.part = 2 + k
		var side := -1.0 if k % 2 == 0 else 1.0
		var size := FRONT_FLIPPER if k < 2 else HIND_FLIPPER
		var pivot := PIVOTS[2 + k]
		var sweep := Basis(Vector3.UP, -side * 0.45)  # swept back
		b.add_mesh(LowPoly.sphere(6, 3), Transform3D(sweep * Basis.from_scale(size),
				pivot + sweep * Vector3(side * size.x * 0.45, 0, 0)), SKIN_COLOR)
		# Pale trailing edge, as on real hatchlings.
		b.add_mesh(LowPoly.sphere(6, 2), Transform3D(sweep * Basis.from_scale(size * Vector3(0.9, 0.6, 0.45)),
				pivot + sweep * Vector3(side * size.x * 0.5, -0.0005, size.z * 0.3)), RIM_COLOR)
	_mesh = b.commit()
	return _mesh


static func _add(b: LowPoly.Builder, sphere: Mesh, size: Vector3, offset: Vector3, color: Color) -> void:
	b.add_mesh(sphere, Transform3D(Basis.from_scale(size), offset), color)
