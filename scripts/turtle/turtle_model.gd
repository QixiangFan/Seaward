@tool
class_name TurtleModel
extends Node3D
## A low-poly green turtle hatchling built from primitives. The flippers are moved
## by code from the crawl stroke, so no skeleton or animation files are needed.
## Real green turtle hatchlings are about 5 cm long: dark on top, with pale edges
## and a white underside.

enum Mode { REST, CRAWL, SWIM }

const SHELL_COLOR := Color(0.1, 0.12, 0.11)
const RIM_COLOR := Color(0.78, 0.8, 0.76)
const SKIN_COLOR := Color(0.14, 0.16, 0.15)

var _material: StandardMaterial3D
var _body: Node3D
var _head: Node3D
var _flippers: Array[Node3D] = []  # front left, front right, hind left, hind right
var _swim_phase := 0.0


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		child.free()
	_flippers.clear()
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.roughness = 0.65
	_material.metallic_specular = 0.35

	_body = Node3D.new()
	add_child(_body)
	_part(_body, LowPoly.ellipsoid(Vector3(0.044, 0.016, 0.058), SHELL_COLOR, 9, 4), Vector3(0, 0.013, 0))
	_part(_body, LowPoly.ellipsoid(Vector3(0.047, 0.009, 0.061), RIM_COLOR, 9, 3), Vector3(0, 0.009, 0.001))
	# A raised ridge down the middle of the shell.
	_part(_body, LowPoly.ellipsoid(Vector3(0.012, 0.012, 0.048), Color(0.14, 0.16, 0.15), 5, 3), Vector3(0, 0.017, 0.002))

	_head = Node3D.new()
	_head.position = Vector3(0, 0.012, -0.03)
	_body.add_child(_head)
	_part(_head, LowPoly.ellipsoid(Vector3(0.016, 0.013, 0.02), SKIN_COLOR, 7, 4), Vector3(0, 0.001, -0.006))
	for side in [-1.0, 1.0]:
		_part(_head, LowPoly.ellipsoid(Vector3(0.004, 0.004, 0.004), Color(0.02, 0.02, 0.02), 5, 3),
				Vector3(side * 0.0065, 0.004, -0.011))

	# Front flippers are long paddles; hind flippers small.
	_flippers.append(_flipper(Vector3(-0.017, 0.009, -0.016), -1.0, Vector3(0.042, 0.004, 0.013)))
	_flippers.append(_flipper(Vector3(0.017, 0.009, -0.016), 1.0, Vector3(0.042, 0.004, 0.013)))
	_flippers.append(_flipper(Vector3(-0.015, 0.007, 0.022), -1.0, Vector3(0.018, 0.003, 0.011)))
	_flippers.append(_flipper(Vector3(0.015, 0.007, 0.022), 1.0, Vector3(0.018, 0.003, 0.011)))


func _part(parent: Node3D, mesh: Mesh, offset: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material
	node.position = offset
	parent.add_child(node)
	return node


## A flipper hinged at [param shoulder], pointing out to [param side] (-1 left, +1 right).
func _flipper(shoulder: Vector3, side: float, size: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = shoulder
	pivot.set_meta("side", side)
	_body.add_child(pivot)
	var builder := LowPoly.Builder.new()
	var sweep := Basis(Vector3.UP, -side * 0.45)  # swept back
	builder.add_mesh(LowPoly.sphere(6, 3), Transform3D(sweep * Basis.from_scale(size),
			sweep * Vector3(side * size.x * 0.45, 0, 0)), SKIN_COLOR)
	# Pale trailing edge, as on real hatchlings.
	builder.add_mesh(LowPoly.sphere(6, 2), Transform3D(sweep * Basis.from_scale(size * Vector3(0.9, 0.6, 0.45)),
			sweep * Vector3(side * size.x * 0.5, -0.0005, size.z * 0.3)), RIM_COLOR)
	var flipper := MeshInstance3D.new()
	flipper.mesh = builder.commit()
	flipper.material_override = _material
	pivot.add_child(flipper)
	return pivot


## Poses the hatchling. [param stroke] counts crawl strokes (one per unit);
## [param effort] is 0 when still and 1 when crawling flat out.
func animate(mode: Mode, stroke: float, effort: float, delta: float) -> void:
	if _flippers.size() < 4:
		return
	match mode:
		Mode.CRAWL, Mode.REST:
			var t := TAU * stroke
			for k in 4:
				var pivot := _flippers[k]
				var side: float = pivot.get_meta("side")
				var front := k < 2
				# Diagonal pairs move together: front-left with hind-right.
				var offset := 0.0 if (k == 0 or k == 3) else PI
				var swing := sin(t + offset) * (0.55 if front else 0.35) * effort
				var lift := maxf(0.0, cos(t + offset)) * 0.35 * effort
				pivot.rotation = Vector3(0.0, side * swing * (1.0 if front else -1.0), side * lift)
			_body.rotation = Vector3(0.0, sin(t) * 0.05 * effort, sin(t) * 0.04 * effort)
			var breath := 1.0 + (0.025 * sin(Time.get_ticks_msec() * 0.006) if mode == Mode.REST else 0.0)
			_body.scale = Vector3(1.0, breath, 1.0)
			_head.rotation.x = lerpf(_head.rotation.x, -0.35 if mode == Mode.REST else 0.1, minf(1.0, delta * 4.0))
		Mode.SWIM:
			_swim_phase += delta * 2.4
			var t := TAU * _swim_phase
			for k in 4:
				var pivot := _flippers[k]
				var side: float = pivot.get_meta("side")
				if k < 2:
					# Both front flippers beat together, like wings.
					pivot.rotation = Vector3(0.0, side * (0.3 + sin(t + 1.2) * 0.25), side * sin(t) * 0.7)
				else:
					pivot.rotation = Vector3(0.0, -side * 0.4, side * 0.2)
			_body.rotation = Vector3(sin(t) * 0.05, 0.0, 0.0)
			_body.scale = Vector3.ONE
			_head.rotation.x = 0.15
