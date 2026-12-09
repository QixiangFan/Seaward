class_name GhostCrabs
extends Node3D
## Ghost crabs in their burrows on the middle of the beach ([constant Beach.BURROWS]).
## A crab watches from its burrow with only its eyes showing. When a hatchling
## crawls within TRIGGER it climbs out and runs, sideways, after the nearest one;
## it gives up on any that get more than LEASH from home. A caught hatchling is
## dragged down into the burrow, and the crab stays below for a while.

## Something worth hearing happened at [param at]: "crab_rush" while a crab runs,
## "crab_dig" as it drags a hatchling down.
signal sound(kind: StringName, at: Vector3)

enum Mode { WATCH, RISE, CHASE, RETURN, DRAG, BELOW }

const TRIGGER := 1.0
const LEASH := 2.0
const RISE_TIME := 0.55
const SPEED := 0.6
const RETURN_SPEED := 0.4
const DRAG_SPEED := 0.28
const GRAB := 0.06
const SINK_TIME := 0.8
## Seconds a crab stays in its burrow after a meal, and after a chase that failed.
const FED_REST := 45.0
const MISSED_REST := 3.0
const BODY := Color(0.8, 0.74, 0.6)
const HALO_SHADER := preload("res://shaders/halo.gdshader")

@export var beach: Beach

var crabs: Array[Crab] = []


class Crab:
	var home: Vector2
	var pos: Vector2
	## Which way the body faces (radians, like a hatchling's heading).
	var facing := 0.0
	var mode := GhostCrabs.Mode.WATCH
	var timer := 0.0
	var target: Hatchling
	var gait := 0.0
	var moving := false
	var scuttle_in := 0.0
	var node: Node3D
	var legs: Array[Node3D] = []
	var eyes: Node3D


func _ready() -> void:
	if beach == null:
		return
	if not beach.is_node_ready():
		await beach.ready
	build()


func build() -> void:
	for child in get_children():
		child.free()
	crabs.clear()
	var shell := StandardMaterial3D.new()
	shell.vertex_color_use_as_albedo = true
	shell.roughness = 0.7
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for home in Beach.BURROWS:
		var crab := Crab.new()
		crab.home = home
		crab.pos = home
		crab.facing = rng.randf() * TAU
		_build_crab(crab, shell)
		crab.eyes = _build_eyes(home, rng)
		crabs.append(crab)
	_update_nodes()


## Moves every crab on by [param delta] seconds.
func advance(delta: float, hatchlings: Array[Hatchling]) -> void:
	for crab in crabs:
		match crab.mode:
			Mode.WATCH:
				var h := _nearest(hatchlings, crab.home, TRIGGER, crab.home)
				if h != null:
					crab.target = h
					crab.mode = Mode.RISE
					crab.timer = RISE_TIME
			Mode.RISE:
				crab.timer -= delta
				if crab.timer <= 0.0:
					crab.mode = Mode.CHASE
					crab.scuttle_in = 0.0
			Mode.CHASE:
				crab.scuttle_in -= delta
				if crab.scuttle_in <= 0.0:
					crab.scuttle_in = 0.9
					sound.emit(&"crab_rush", _crab_at(crab))
				if not _still_prey(crab.target, crab.home):
					crab.target = _nearest(hatchlings, crab.home, LEASH, crab.pos)
				if crab.target == null:
					crab.mode = Mode.RETURN
				elif _run(crab, crab.target.pos, SPEED * crab.target.chase_factor, delta) < GRAB + Hatchling.RADIUS:
					crab.target.take(Hatchling.Cause.CRAB)
					crab.mode = Mode.DRAG
					sound.emit(&"crab_dig", _crab_at(crab))
					crab.timer = 0.0
			Mode.RETURN:
				if _run(crab, crab.home, RETURN_SPEED, delta) < 0.02:
					crab.mode = Mode.BELOW
					crab.timer = MISSED_REST
			Mode.DRAG:
				var h := crab.target
				if _run(crab, crab.home, DRAG_SPEED, delta, true) < 0.02:
					crab.timer += delta
				var front := Vector2(-sin(crab.facing), -cos(crab.facing))
				h.pos = crab.pos + front * 0.045
				h.heading = crab.facing + PI
				h.up = beach.normal_at(h.pos.x, h.pos.y)
				h.height = beach.height_at(h.pos.x, h.pos.y) - 0.06 * minf(1.0, crab.timer / SINK_TIME)
				if crab.timer >= SINK_TIME:
					h.vanish()
					crab.target = null
					crab.mode = Mode.BELOW
					crab.timer = FED_REST
			Mode.BELOW:
				crab.timer -= delta
				if crab.timer <= 0.0:
					crab.pos = crab.home
					crab.mode = Mode.WATCH


func _crab_at(crab: Crab) -> Vector3:
	return Vector3(crab.pos.x, beach.height_at(crab.pos.x, crab.pos.y) + 0.02, crab.pos.y)


## Where the crab after [param h] is, or Vector2.INF if none is.
func threat_to(h: Hatchling) -> Vector2:
	for crab in crabs:
		if crab.target == h and (crab.mode == Mode.RISE or crab.mode == Mode.CHASE):
			return crab.pos
	return Vector2.INF


## True if a crab is watching from a burrow within [param reach] of [param p].
func watching_near(p: Vector2, reach: float) -> bool:
	for crab in crabs:
		if crab.mode == Mode.WATCH and crab.home.distance_squared_to(p) < reach * reach:
			return true
	return false


## The crawling hatchling nearest to [param from] that is within [param reach] of
## [param home], or null.
func _nearest(hatchlings: Array[Hatchling], home: Vector2, reach: float, from: Vector2) -> Hatchling:
	var best: Hatchling = null
	var best_d := INF
	for h in hatchlings:
		if h.state != Hatchling.State.CRAWLING or h.pos.distance_squared_to(home) > reach * reach:
			continue
		var d := h.pos.distance_squared_to(from)
		if d < best_d:
			best_d = d
			best = h
	return best


func _still_prey(h: Hatchling, home: Vector2) -> bool:
	return h != null and h.state == Hatchling.State.CRAWLING and h.pos.distance_to(home) < LEASH


## Runs the crab towards [param goal]; returns the distance left. Ghost crabs run
## sideways, so the body turns across the way it goes (or faces backwards when
## dragging a catch home).
func _run(crab: Crab, goal: Vector2, speed: float, delta: float, backwards := false) -> float:
	var to_goal := goal - crab.pos
	var dist := to_goal.length()
	crab.moving = dist > 0.005
	if dist < 1e-4:
		return 0.0
	var dir := to_goal / dist
	crab.pos = beach.resolve(crab.pos + dir * minf(dist, speed * delta), 0.03)
	var travel := Hatchling.heading_towards(dir)
	var wanted := travel + PI if backwards else travel + PI * 0.5
	crab.facing = lerp_angle(crab.facing, wanted, 1.0 - exp(-10.0 * delta))
	crab.gait += speed * delta * 40.0
	return crab.pos.distance_to(goal)


# --- Drawing -------------------------------------------------------------------

func _process(_delta: float) -> void:
	_update_nodes()


func _update_nodes() -> void:
	for crab in crabs:
		var out := crab.mode != Mode.WATCH and crab.mode != Mode.BELOW
		crab.node.visible = out
		crab.eyes.visible = crab.mode == Mode.WATCH
		if not out:
			continue
		var ground := beach.height_at(crab.pos.x, crab.pos.y)
		var lift := 0.012
		if crab.mode == Mode.RISE:
			lift -= 0.05 * crab.timer / RISE_TIME
		elif crab.mode == Mode.DRAG:
			lift -= 0.06 * minf(1.0, crab.timer / SINK_TIME)
		var up := beach.normal_at(crab.pos.x, crab.pos.y)
		var forward := Vector3(-sin(crab.facing), 0.0, -cos(crab.facing))
		var right := forward.cross(up).normalized()
		crab.node.transform = Transform3D(Basis(right, up, right.cross(up)), Vector3(crab.pos.x, ground + lift, crab.pos.y))
		for k in crab.legs.size():
			var phase := crab.gait + (k % 4) * 1.6 + (k / 4) * PI
			var swing := sin(phase) * 0.45 if crab.moving else 0.0
			crab.legs[k].rotation.y = swing
			# Lift each foot as it swings forward (the same sign raises a leg on either side).
			crab.legs[k].rotation.z = maxf(0.0, cos(phase)) * 0.3 * float(crab.moving)


func _build_crab(crab: Crab, material: Material) -> void:
	var node := Node3D.new()
	node.name = "Crab"
	add_child(node)
	var b := LowPoly.Builder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = crabs.size() * 7 + 1
	# A boxy carapace, a little wider than long, pale like the sand it hides on.
	var shell := LowPoly.sphere(8, 4)
	var arrays := shell.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for v in verts.size():
		var p := verts[v]
		# Square off the outline and flatten the back.
		var q := Vector2(p.x, p.z)
		var r := q.length()
		if r > 0.0001:
			q = q / r * pow(r * 2.0, 0.55) * 0.5 * (1.0 + 0.2 * absf(sin(2.0 * atan2(q.y, q.x))))
		verts[v] = Vector3(q.x * 0.052, p.y * 0.022 + 0.012, q.y * 0.044)
	for t in index.size() / 3:
		var pa := verts[index[t * 3]]
		var pb := verts[index[t * 3 + 1]]
		var pc := verts[index[t * 3 + 2]]
		var mid := (pa + pb + pc) / 3.0
		var shade := rng.randf_range(0.93, 1.05)
		var color := BODY * shade
		color.a = 1.0
		b.add_face(pa, pb, pc, color, mid - Vector3(0.0, 0.012, 0.0))
	for side: float in [-1.0, 1.0]:
		# Eyes on stalks at the front corners: the dark eye runs most of the stalk.
		var root := Vector3(side * 0.016, 0.02, -0.02)
		var top := Vector3(side * 0.02, 0.046, -0.019)
		b.add_limb(root, top.lerp(root, 0.45), 0.0032, 0.003, BODY * 0.95)
		b.add_limb(top.lerp(root, 0.45), top, 0.0045, 0.0035, Color(0.12, 0.11, 0.1), 6)
		# Claws: one bigger than the other, each an arm, a palm and two fingers.
		var size := 1.3 if side < 0.0 else 0.9
		var shoulder := Vector3(side * 0.02, 0.012, -0.018)
		var elbow := Vector3(side * 0.03, 0.014, -0.032)
		var wrist := Vector3(side * 0.018, 0.012, -0.042 - 0.004 * size)
		b.add_limb(shoulder, elbow, 0.004, 0.0045 * size, BODY * 0.97)
		b.add_limb(elbow, wrist, 0.0055 * size, 0.0065 * size, BODY * 1.04, 6)
		var tip := wrist + Vector3(-side * 0.012 * size, 0.0, -0.006 * size)
		b.add_limb(wrist + Vector3(0.0, 0.0025 * size, 0.0), tip + Vector3(0.0, 0.002, 0.0), 0.003 * size, 0.0008,
				BODY * 0.9, 4, Color(0.3, 0.27, 0.22))
		b.add_limb(wrist - Vector3(0.0, 0.002 * size, 0.0), tip - Vector3(0.0, 0.0015, 0.002), 0.0025 * size, 0.0008,
				BODY * 0.9, 4, Color(0.3, 0.27, 0.22))
	var body := MeshInstance3D.new()
	body.mesh = b.commit()
	body.material_override = material
	node.add_child(body)
	# Legs: up to a knee, then down to the sand, along +X from the hinge.
	var leg_builder := LowPoly.Builder.new()
	var knee := Vector3(0.024, 0.016, 0.0)
	var foot := Vector3(0.047, -0.02, 0.0)
	leg_builder.add_limb(Vector3.ZERO, knee, 0.0034, 0.003, BODY * 0.93, 4)
	leg_builder.add_limb(knee, foot, 0.0028, 0.0009, BODY * 0.88, 4, Color(0.35, 0.31, 0.25))
	var leg_mesh := leg_builder.commit()
	for k in 8:
		var side := 1.0 if k < 4 else -1.0
		var leg := MeshInstance3D.new()
		leg.mesh = leg_mesh
		leg.material_override = material
		var hinge := Node3D.new()
		var row := k % 4
		hinge.position = Vector3(side * 0.022, 0.01, -0.012 + row * 0.009)
		# Fanned out: the front legs reach forward, the back ones back.
		hinge.rotation.y = (0.0 if side > 0.0 else PI) + side * (0.35 - row * 0.25)
		node.add_child(hinge)
		var swing := Node3D.new()
		hinge.add_child(swing)
		swing.add_child(leg)
		crab.legs.append(swing)
	crab.node = node


## Two eyes on stalks peeping out of the burrow, catching the moonlight.
func _build_eyes(home: Vector2, rng: RandomNumberGenerator) -> Node3D:
	var eyes := Node3D.new()
	eyes.name = "Eyes"
	var ground := beach.height_at(home.x, home.y)
	eyes.position = Vector3(home.x, ground, home.y)
	eyes.rotation.y = rng.randf() * TAU
	add_child(eyes)
	var stalk := StandardMaterial3D.new()
	stalk.albedo_color = BODY * 0.9
	var glint := StandardMaterial3D.new()
	glint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glint.albedo_color = Color(1.0, 0.97, 0.85)
	var halo := ShaderMaterial.new()
	halo.shader = HALO_SHADER
	halo.set_shader_parameter("color", Color(0.9, 0.95, 1.0))
	for side: float in [-1.0, 1.0]:
		var s := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.0025
		c.bottom_radius = 0.003
		c.height = 0.03
		c.radial_segments = 5
		s.mesh = c
		s.material_override = stalk
		s.position = Vector3(side * 0.012, 0.012, 0)
		eyes.add_child(s)
		var tip := MeshInstance3D.new()
		tip.mesh = LowPoly.ellipsoid(Vector3(0.009, 0.012, 0.009), Color.WHITE, 5, 3)
		tip.material_override = glint
		tip.position = Vector3(side * 0.012, 0.03, 0)
		eyes.add_child(tip)
		var glow := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.06
		glow.mesh = quad
		glow.material_override = halo
		glow.position = Vector3(side * 0.012, 0.03, 0)
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eyes.add_child(glow)
	return eyes
