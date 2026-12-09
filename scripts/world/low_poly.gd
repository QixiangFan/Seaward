@tool
class_name LowPoly
extends RefCounted
## Builders for the faceted low-poly look: every triangle gets its own flat normal
## and a vertex colour, so one plain material can draw everything.


## Flat-shaded copy of the first surface of [param src], moved by [param xform] and
## tinted with [param color]. Each face's brightness varies by up to
## [param shade_jitter] when an [param rng] is given. A position-based
## [param bumpiness] displaces vertices (same offset for duplicated seam vertices,
## so no cracks open).
static func flatten(src: Mesh, xform := Transform3D.IDENTITY, color := Color.WHITE,
		shade_jitter := 0.0, rng: RandomNumberGenerator = null, bumpiness := 0.0) -> ArrayMesh:
	var builder := Builder.new()
	builder.add_mesh(src, xform, color, shade_jitter, rng, bumpiness)
	return builder.commit()


## Ellipsoid of the given full size, flat shaded.
static func ellipsoid(size: Vector3, color: Color, segments := 8, rings := 4,
		rng: RandomNumberGenerator = null, shade_jitter := 0.0, bumpiness := 0.0) -> ArrayMesh:
	return flatten(sphere(segments, rings), Transform3D(Basis.from_scale(size), Vector3.ZERO),
			color, shade_jitter, rng, bumpiness)


static func sphere(segments: int, rings: int, hemisphere := false) -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 0.5 if hemisphere else 1.0
	sphere.is_hemisphere = hemisphere
	sphere.radial_segments = segments
	sphere.rings = rings
	return sphere


## Deterministic offset for a point, used to make rocks lumpy.
static func lumpy_offset(p: Vector3, amount: float) -> Vector3:
	var k := Vector3(
			sin(p.x * 12.9898 + p.y * 78.233 + p.z * 37.719),
			sin(p.x * 39.346 + p.y * 11.135 + p.z * 83.155),
			sin(p.x * 73.156 + p.y * 52.235 + p.z * 9.151))
	return Vector3(fmod(abs(k.x) * 43758.5453, 1.0), fmod(abs(k.y) * 22578.1459, 1.0),
			fmod(abs(k.z) * 19642.3490, 1.0)) * 2.0 * amount - Vector3.ONE * amount


## Collects flat-shaded triangles from several pieces into one mesh.
class Builder:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	## When 0 or more, every triangle added is tagged with this number in UV2.x,
	## so a shader can move parts of one mesh separately.
	var part := -1
	var uv2s := PackedVector2Array()

	## Adds one triangle; vertices in Godot's front-face winding order.
	func add_triangle(a: Vector3, b: Vector3, c: Vector3, color: Color,
			uv_a := Vector2.ZERO, uv_b := Vector2.ZERO, uv_c := Vector2.ZERO,
			normal_override := Vector3.ZERO) -> void:
		var n := normal_override
		if n == Vector3.ZERO:
			n = (a - c).cross(a - b)
			n = Vector3.UP if n.length_squared() < 1e-16 else n.normalized()
		verts.append(a)
		verts.append(b)
		verts.append(c)
		for _k in 3:
			normals.append(n)
			colors.append(color)
		uvs.append(uv_a)
		uvs.append(uv_b)
		uvs.append(uv_c)
		if part >= 0:
			for _k in 3:
				uv2s.append(Vector2(part, 0.0))

	## Adds a triangle facing [param outward], whatever order its points are in.
	func add_face(p: Vector3, q: Vector3, r: Vector3, color: Color, outward: Vector3) -> void:
		if (p - r).cross(p - q).dot(outward) < 0.0:
			add_triangle(p, r, q, color)
		else:
			add_triangle(p, q, r, color)

	## Two triangles facing [param outward]; the points go round the quad.
	func add_quad(p: Vector3, q: Vector3, r: Vector3, s: Vector3, color: Color, outward: Vector3) -> void:
		add_face(p, q, r, color, outward)
		add_face(p, r, s, color, outward)

	## A tapering prism from [param from] to [param to], closed at both ends.
	func add_limb(from: Vector3, to: Vector3, radius_from: float, radius_to: float, color: Color,
			sides := 5, tip_color := Color(0, 0, 0, 0)) -> void:
		var dir := (to - from).normalized()
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(dir).normalized()
		var near := PackedVector3Array()
		var far := PackedVector3Array()
		for j in sides:
			var a := TAU * j / sides
			var offset := side * cos(a) + up * sin(a)
			near.append(from + offset * radius_from)
			far.append(to + offset * radius_to)
		var end_color := color if tip_color.a == 0.0 else tip_color
		for j in sides:
			var n := (j + 1) % sides
			var out := (near[j] + near[n]) * 0.5 - from
			add_quad(near[j], near[n], far[n], far[j], color, out)
			add_face(far[j], far[n], to, end_color, dir)
			add_face(near[j], near[n], from, color, -dir)

	func add_mesh(src: Mesh, xform := Transform3D.IDENTITY, color := Color.WHITE,
			shade_jitter := 0.0, rng: RandomNumberGenerator = null, bumpiness := 0.0) -> void:
		var arrays := src.surface_get_arrays(0)
		var src_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var raw_index: Variant = arrays[Mesh.ARRAY_INDEX]
		var index: PackedInt32Array
		if raw_index is PackedInt32Array and not (raw_index as PackedInt32Array).is_empty():
			index = raw_index
		else:
			index = PackedInt32Array(range(src_verts.size()))
		var raw_uv: Variant = arrays[Mesh.ARRAY_TEX_UV]
		var src_uvs: PackedVector2Array = raw_uv if raw_uv is PackedVector2Array else PackedVector2Array()
		var mirrored := xform.basis.determinant() < 0.0
		for t in index.size() / 3:
			var ia := index[t * 3]
			var ib := index[t * 3 + 1]
			var ic := index[t * 3 + 2]
			if mirrored:
				var swap := ib
				ib = ic
				ic = swap
			var pa := src_verts[ia]
			var pb := src_verts[ib]
			var pc := src_verts[ic]
			if bumpiness > 0.0:
				pa += LowPoly.lumpy_offset(pa, bumpiness)
				pb += LowPoly.lumpy_offset(pb, bumpiness)
				pc += LowPoly.lumpy_offset(pc, bumpiness)
			var shade := 1.0
			if rng != null and shade_jitter > 0.0:
				shade = 1.0 + rng.randf_range(-shade_jitter, shade_jitter)
			var face_color := Color(color.r * shade, color.g * shade, color.b * shade, color.a)
			var ua := src_uvs[ia] if not src_uvs.is_empty() else Vector2.ZERO
			var ub := src_uvs[ib] if not src_uvs.is_empty() else Vector2.ZERO
			var uc := src_uvs[ic] if not src_uvs.is_empty() else Vector2.ZERO
			add_triangle(xform * pa, xform * pb, xform * pc, face_color, ua, ub, uc)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		if not uv2s.is_empty():
			assert(uv2s.size() == verts.size(), "set part before adding the first triangle")
			arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		var mesh := ArrayMesh.new()
		if not verts.is_empty():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
