class_name GhostCrabs
extends Node3D
## Ghost crabs in their burrows on the middle of the beach ([constant Beach.BURROWS]).
## A crab watches from its burrow with only its eyes showing. When a hatchling
## crawls within TRIGGER it climbs out and runs, sideways, after the nearest one;
## it gives up on any that get more than LEASH from home. A caught hatchling is
## dragged down into the burrow, and the crab stays below for a while.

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
			Mode.CHASE:
				if not _still_prey(crab.target, crab.home):
					crab.target = _nearest(hatchlings, crab.home, LEASH, crab.pos)
				if crab.target == null:
					crab.mode = Mode.RETURN
				elif _run(crab, crab.target.pos, SPEED, delta) < GRAB + Hatchling.RADIUS:
					crab.target.take(Hatchling.Cause.CRAB)
					crab.mode = Mode.DRAG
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
			crab.legs[k].rotation.z = (0.35 + maxf(0.0, cos(phase)) * 0.3 * float(crab.moving)) * (1.0 if k < 4 else -1.0)


func _build_crab(crab: Crab, material: Material) -> void:
	var node := Node3D.new()
	node.name = "Crab"
	add_child(node)
	var b := LowPoly.Builder.new()
	# Carapace, a little wider than long, and the eyes up on stalks.
	b.add_mesh(LowPoly.sphere(8, 4), Transform3D(Basis.from_scale(Vector3(0.05, 0.02, 0.042)),
			Vector3(0, 0.012, 0)), BODY)
	for side: float in [-1.0, 1.0]:
		var stalk := CylinderMesh.new()
		stalk.top_radius = 0.0025
		stalk.bottom_radius = 0.003
		stalk.height = 0.024
		stalk.radial_segments = 5
		stalk.rings = 1
		b.add_mesh(stalk, Transform3D(Basis(Vector3.BACK, side * 0.25), Vector3(side * 0.012, 0.03, -0.016)), BODY * 0.95)
		b.add_mesh(LowPoly.sphere(5, 3), Transform3D(Basis.from_scale(Vector3(0.008, 0.012, 0.008)),
				Vector3(side * 0.015, 0.043, -0.016)), Color(0.05, 0.05, 0.05))
		# One claw is bigger than the other.
		var claw := 0.02 if side < 0.0 else 0.014
		b.add_mesh(LowPoly.sphere(6, 3), Transform3D(Basis.from_scale(Vector3(claw * 0.8, claw * 0.6, claw * 1.2)),
				Vector3(side * 0.02, 0.012, -0.03)), BODY * 1.05)
	var body := MeshInstance3D.new()
	body.mesh = b.commit()
	body.material_override = material
	node.add_child(body)
	var leg_mesh := LowPoly.flatten(BoxMesh.new(), Transform3D(Basis.from_scale(Vector3(0.04, 0.005, 0.007)),
			Vector3(0.02, 0, 0)), BODY * 0.92)
	for k in 8:
		var side := 1.0 if k < 4 else -1.0
		var leg := MeshInstance3D.new()
		leg.mesh = leg_mesh
		leg.material_override = material
		var hinge := Node3D.new()
		hinge.position = Vector3(side * 0.02, 0.01, -0.012 + (k % 4) * 0.009)
		hinge.rotation.y = 0.0 if side > 0.0 else PI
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
