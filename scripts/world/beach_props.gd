class_name BeachProps
extends RefCounted
## Low-poly meshes for what people left on the beach (sandcastles, litter, fishing
## line, a torn net) and for ghost crab burrows. Litter meshes lie along +X with
## the origin on the sand, so a node rotated like a log points them the right way.

const SAND := Color(0.6, 0.51, 0.38)
const LINE := Color(0.74, 0.84, 0.8)
const NET := Color(0.2, 0.36, 0.31)


static func _cylinder(segments := 7) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.radial_segments = segments
	c.rings = 1
	return c


static func _tube(b: LowPoly.Builder, radius_bottom: float, radius_top: float, height: float,
		xform: Transform3D, color: Color, rng: RandomNumberGenerator = null, segments := 7) -> void:
	var c := _cylinder(segments)
	c.bottom_radius = radius_bottom
	c.top_radius = radius_top
	c.height = height
	b.add_mesh(c, xform, color, 0.06 if rng != null else 0.0, rng)


## A sandcastle of [param radius]: a moulded base, a keep and four turrets.
static func sandcastle(radius: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var b := LowPoly.Builder.new()
	var base_h := radius * 0.45
	_tube(b, radius, radius * 0.86, base_h, Transform3D(Basis(), Vector3(0, base_h * 0.5 - 0.01, 0)), SAND, rng, 9)
	var keep_h := radius * 0.55
	_tube(b, radius * 0.38, radius * 0.32, keep_h,
			Transform3D(Basis(), Vector3(0, base_h + keep_h * 0.5, 0)), SAND * 1.04, rng)
	for k in 4:
		var angle := k * TAU / 4.0 + 0.4
		var at := Vector3(cos(angle), 0, sin(angle)) * radius * 0.66
		var h := radius * rng.randf_range(0.3, 0.42)
		_tube(b, radius * 0.17, radius * 0.14, h, Transform3D(Basis(), at + Vector3(0, base_h + h * 0.5, 0)),
				SAND * 0.97, rng, 6)
	# Crenellations on the keep.
	for k in 6:
		var angle := k * TAU / 6.0
		var at := Vector3(cos(angle), 0, sin(angle)) * radius * 0.3 + Vector3(0, base_h + keep_h + 0.01, 0)
		b.add_mesh(BoxMesh.new(), Transform3D(Basis.from_scale(Vector3.ONE * radius * 0.09), at), SAND * 1.04)
	return b.commit()


## One piece of litter, lying along +X on the sand.
static func litter(kind: String, rng: RandomNumberGenerator) -> ArrayMesh:
	var b := LowPoly.Builder.new()
	var lying := Basis(Vector3.BACK, PI * 0.5)  # cylinder axis along +X
	match kind:
		"bottle":
			var body := Color(0.7, 0.82, 0.8)
			_tube(b, 0.034, 0.034, 0.19, Transform3D(lying, Vector3(0, 0.033, 0)), body)
			_tube(b, 0.034, 0.014, 0.05, Transform3D(lying, Vector3(0.12, 0.033, 0)), body)
			_tube(b, 0.016, 0.016, 0.016, Transform3D(lying, Vector3(0.152, 0.033, 0)), Color(0.15, 0.35, 0.75))
		"can":
			_tube(b, 0.033, 0.033, 0.12, Transform3D(lying, Vector3(0, 0.032, 0)), Color(0.7, 0.12, 0.12))
			_tube(b, 0.031, 0.031, 0.004, Transform3D(lying, Vector3(0.061, 0.032, 0)), Color(0.75, 0.75, 0.78))
		"cup":
			var tipped := Basis(Vector3.BACK, PI * 0.5 - 0.12)
			_tube(b, 0.032, 0.046, 0.1, Transform3D(tipped, Vector3(0, 0.04, 0)), Color(0.92, 0.92, 0.9))
			_tube(b, 0.041, 0.044, 0.02, Transform3D(tipped, Vector3(0.03, 0.044, 0)), Color(0.8, 0.2, 0.2))
		"flipflop":
			b.add_mesh(LowPoly.sphere(8, 2), Transform3D(Basis.from_scale(Vector3(0.26, 0.014, 0.095)),
					Vector3(0, 0.007, 0)), Color(0.15, 0.4, 0.7))
			for side: float in [-1.0, 1.0]:
				b.add_mesh(BoxMesh.new(), Transform3D(Basis(Vector3.UP, side * 0.7)
						* Basis.from_scale(Vector3(0.075, 0.008, 0.012)),
						Vector3(0.035, 0.018, side * 0.022)), Color(0.9, 0.85, 0.3))
		"bucket":
			# Upside down, as it was left after moulding the castle.
			_tube(b, 0.1, 0.08, 0.15, Transform3D(Basis(), Vector3(0, 0.075, 0)), Color(0.85, 0.2, 0.15), null, 9)
			_tube(b, 0.103, 0.103, 0.012, Transform3D(Basis(), Vector3(0, 0.006, 0)), Color(0.7, 0.15, 0.1), null, 9)
		"spade":
			b.add_mesh(BoxMesh.new(), Transform3D(Basis.from_scale(Vector3(0.11, 0.008, 0.09)),
					Vector3(0.0, 0.006, 0)), Color(0.95, 0.75, 0.15))
			_tube(b, 0.009, 0.009, 0.2, Transform3D(lying, Vector3(0.15, 0.012, 0)), Color(0.95, 0.75, 0.15))
		"bag":
			b.add_mesh(LowPoly.sphere(8, 4), Transform3D(Basis.from_scale(Vector3(0.32, 0.035, 0.24)),
					Vector3(0, 0.012, 0)), Color(0.82, 0.84, 0.87), 0.12, rng, 0.25)
			b.add_mesh(LowPoly.sphere(6, 3), Transform3D(Basis.from_scale(Vector3(0.12, 0.05, 0.1)),
					Vector3(0.09, 0.02, 0.04)), Color(0.86, 0.87, 0.9), 0.12, rng, 0.2)
	return b.commit()


## A thin strand on the ground from [param a] to [param b] (world space).
static func _strand(b: LowPoly.Builder, a: Vector3, c: Vector3, thickness: float, color: Color) -> void:
	var d := c - a
	var length := d.length()
	if length < 1e-4:
		return
	var x := d / length
	var z := x.cross(Vector3.UP).normalized()
	var y := z.cross(x)
	var basis := Basis(x * length, y * thickness * 0.7, z * thickness)
	b.add_mesh(BoxMesh.new(), Transform3D(basis, (a + c) * 0.5), color)


## Loops of fishing line around (x, z) within [param radius], in world space,
## lying on [param beach]; with a float on one of them.
static func fishing_line(beach: Beach, centre: Vector2, radius: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var b := LowPoly.Builder.new()
	for loop in 6:
		var c := centre + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * radius * 0.5
		var r := rng.randf_range(0.05, radius * 0.6)
		var squash := rng.randf_range(0.5, 1.0)
		var start := rng.randf() * TAU
		var segments := 14
		var previous := Vector3.ZERO
		for k in segments + 1:
			var angle := start + k * TAU / segments * 1.1
			var wobble := 1.0 + rng.randf_range(-0.15, 0.15)
			var q := c + Vector2(cos(angle) * r * wobble, sin(angle) * r * squash * wobble)
			var point := Vector3(q.x, beach.height_at(q.x, q.y) + 0.004, q.y)
			if k > 0:
				_strand(b, previous, point, 0.006, LINE)
			previous = point
	var bob := centre + Vector2.from_angle(rng.randf() * TAU) * radius * 0.5
	var bob_y := beach.height_at(bob.x, bob.y)
	b.add_mesh(LowPoly.sphere(6, 4), Transform3D(Basis.from_scale(Vector3(0.03, 0.04, 0.03)),
			Vector3(bob.x, bob_y + 0.018, bob.y)), Color(0.85, 0.15, 0.1))
	b.add_mesh(LowPoly.sphere(6, 2, true), Transform3D(Basis.from_scale(Vector3(0.03, 0.02, 0.03)),
			Vector3(bob.x, bob_y + 0.024, bob.y)), Color(0.95, 0.95, 0.92))
	return b.commit()


## A torn piece of net within [param radius] of (x, z), draped on the sand.
static func net(beach: Beach, centre: Vector2, radius: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var b := LowPoly.Builder.new()
	const MESH := 0.08
	var dirs := [Vector2(1, 1).normalized(), Vector2(1, -1).normalized()]
	for k in 2:
		var dir: Vector2 = dirs[k]
		var across: Vector2 = dirs[1 - k]
		var offset := -radius
		while offset <= radius:
			var previous := Vector3.ZERO
			var has_previous := false
			var t := -radius
			while t <= radius:
				var q := centre + dir * t + across * offset
				var edge := radius * (0.75 + 0.25 * sin(atan2(q.y - centre.y, q.x - centre.x) * 3.0 + 1.0))
				if q.distance_to(centre) > edge:
					has_previous = false
				else:
					var point := Vector3(q.x, beach.height_at(q.x, q.y) + 0.006, q.y)
					if has_previous:
						_strand(b, previous, point, 0.008, NET * rng.randf_range(0.9, 1.1))
					previous = point
					has_previous = true
				t += MESH
			offset += MESH
	return b.commit()


## A ghost crab burrow: a dark hole with a fan of dug-out sand on one side.
static func burrow(rng: RandomNumberGenerator) -> ArrayMesh:
	var b := LowPoly.Builder.new()
	b.add_mesh(LowPoly.sphere(8, 2), Transform3D(Basis.from_scale(Vector3(0.09, 0.006, 0.08)),
			Vector3(0, 0.002, 0)), Color(0.04, 0.035, 0.03))
	b.add_mesh(LowPoly.sphere(8, 2), Transform3D(Basis.from_scale(Vector3(0.13, 0.012, 0.12)),
			Vector3(0, 0.0, 0)), SAND * 0.85, 0.05, rng)
	for k in 6:
		var angle := rng.randf_range(-0.9, 0.9) - PI * 0.5
		var dist := rng.randf_range(0.09, 0.26)
		var size := rng.randf_range(0.04, 0.09)
		b.add_mesh(LowPoly.sphere(6, 2), Transform3D(Basis.from_scale(Vector3(size, size * 0.3, size * 0.8))
				.rotated(Vector3.UP, rng.randf() * TAU), Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)),
				SAND * 1.08, 0.06, rng)
	return b.commit()
