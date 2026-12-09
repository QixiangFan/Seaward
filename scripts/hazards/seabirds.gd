class_name Seabirds
extends Node3D
## Gulls that come with the dawn. Each circles over the lower beach and every few
## seconds dives at a hatchling crawling there, picking one on its own if it can.
## Its shadow on the sand is the warning. The dive takes DIVE_TIME and aims where
## the hatchling will be if it carries on as it is, so a hatchling that speeds
## up, stops or turns is somewhere else when the bird comes down.

## Something worth hearing happened at [param at]: "gull" for a call (arriving,
## now and then while circling, and as it dives), "wings" as it pulls up.
signal sound(kind: StringName, at: Vector3)

enum Mode { AWAY, ARRIVE, CIRCLE, DIVE, CLIMB, CARRY }

## When each gull arrives, in seconds after the dawn begins.
const ARRIVALS: Array[float] = [10.0, 40.0, 75.0]
const HEIGHT := 3.0
const RADIUS := 2.4
const SPEED := 3.2
const PATROL_SPEED := 0.9
## Gulls hunt the open lower beach, seaward of HUNT_Z.
const HUNT_Z := -7.0
const HUNT_REACH := 4.0
const HUNT_EVERY := Vector2(4.0, 8.0)
const DIVE_TIME := 1.4
const LEAD := 0.95
const STRIKE := 0.1
const CLIMB_TIME := 1.3
## A hatchling that has just dodged a dive is left alone this long (s).
const SPARE_TIME := 8.0
const CARRY_TIME := 3.0
const AWAY_AFTER_CATCH := 25.0
const WINGSPAN := 1.1
const SHADOW_SHADER := preload("res://shaders/bird_shadow.gdshader")

@export var beach: Beach
@export var night: Night

var birds: Array[Bird] = []
## Hatchlings that dodged a dive, and how long until they can be hunted again.
var _spared := {}
var _rng := RandomNumberGenerator.new()
## Times the calls, apart from _rng so the hunt plays out the same with or without sound.
var _voice_rng := RandomNumberGenerator.new()


class Bird:
	var mode := Seabirds.Mode.AWAY
	var arrive_at := 0.0
	var pos := Vector3.ZERO
	var velocity := Vector3.ZERO
	var centre := Vector2(0.0, -14.0)
	var patrol := Vector2(0.0, -14.0)
	var angle := 0.0
	var timer := 0.0
	var hunt_in := 6.0
	## How long this dive takes: longer at a hatchling that is easier to save.
	var dive_time := Seabirds.DIVE_TIME
	var patrol_in := 0.0
	var call_in := 3.0
	var target: Hatchling
	var strike := Vector2.ZERO
	var from := Vector3.ZERO
	var flap := 0.0
	var node: Node3D
	var wings: Array[Node3D] = []
	var shadow: MeshInstance3D
	var shadow_material: ShaderMaterial


func _ready() -> void:
	if beach == null:
		return
	if not beach.is_node_ready():
		await beach.ready
	build()


func build() -> void:
	for child in get_children():
		child.free()
	birds.clear()
	_spared.clear()
	_rng.seed = 17
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.8
	var body_mesh := _body_mesh()
	var wing_meshes := [_wing_mesh(-1.0), _wing_mesh(1.0)]
	for k in ARRIVALS.size():
		var bird := Bird.new()
		bird.arrive_at = ARRIVALS[k]
		bird.angle = _rng.randf() * TAU
		bird.centre = Vector2(_rng.randf_range(-5.0, 8.0), -15.0)
		bird.patrol = bird.centre
		bird.node = Node3D.new()
		bird.node.name = "Gull"
		add_child(bird.node)
		var body := MeshInstance3D.new()
		body.mesh = body_mesh
		body.material_override = material
		bird.node.add_child(body)
		for side in 2:
			var hinge := Node3D.new()
			hinge.position = Vector3(-0.05 if side == 0 else 0.05, 0.02, -0.02)
			bird.node.add_child(hinge)
			var wing := MeshInstance3D.new()
			wing.mesh = wing_meshes[side]
			wing.material_override = material
			hinge.add_child(wing)
			bird.wings.append(hinge)
		bird.shadow = MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE
		bird.shadow.mesh = plane
		bird.shadow_material = ShaderMaterial.new()
		bird.shadow_material.shader = SHADOW_SHADER
		bird.shadow.material_override = bird.shadow_material
		bird.shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bird.shadow)
		birds.append(bird)
	_update_nodes(0.0)


## Moves every gull on by [param delta] seconds.
func advance(delta: float, hatchlings: Array[Hatchling]) -> void:
	if night == null or delta <= 0.0:
		return
	var since_dawn := night.time - night.dawn_start()
	for h: Hatchling in _spared.keys():
		_spared[h] -= delta
		if _spared[h] <= 0.0:
			_spared.erase(h)
	for bird in birds:
		match bird.mode:
			Mode.AWAY:
				if since_dawn >= bird.arrive_at:
					bird.mode = Mode.ARRIVE
					bird.pos = Vector3(bird.centre.x + _rng.randf_range(-8.0, 8.0), 9.0, -42.0)
					sound.emit(&"gull", bird.pos)
			Mode.ARRIVE:
				if _fly(bird, _circle_point(bird), SPEED * 1.5, delta) < 0.6:
					bird.mode = Mode.CIRCLE
					bird.hunt_in = _rng.randf_range(HUNT_EVERY.x, HUNT_EVERY.y)
			Mode.CIRCLE:
				bird.call_in -= delta
				if bird.call_in <= 0.0:
					bird.call_in = _voice_rng.randf_range(5.0, 12.0)
					sound.emit(&"gull", bird.pos)
				_patrol(bird, hatchlings, delta)
				bird.angle += SPEED / RADIUS * delta
				_fly(bird, _circle_point(bird), SPEED * 1.4, delta)
				bird.hunt_in -= delta
				if bird.hunt_in <= 0.0 and _someone_diving():
					bird.hunt_in = 1.0
				elif bird.hunt_in <= 0.0:
					bird.hunt_in = _rng.randf_range(HUNT_EVERY.x, HUNT_EVERY.y)
					var prey := _choose(bird, hatchlings)
					if prey != null:
						bird.target = prey
						bird.mode = Mode.DIVE
						bird.timer = 0.0
						sound.emit(&"gull", bird.pos)
						bird.from = bird.pos
						bird.dive_time = DIVE_TIME / prey.chase_factor
						bird.strike = prey.pos + prey.velocity() * bird.dive_time * LEAD
			Mode.DIVE:
				bird.timer += delta
				var t := minf(1.0, bird.timer / bird.dive_time)
				var ground := Vector3(bird.strike.x, beach.height_at(bird.strike.x, bird.strike.y) + 0.06, bird.strike.y)
				var p := bird.from.lerp(ground, smoothstep(0.0, 1.0, t))
				p.y = lerpf(bird.from.y, ground.y, pow(t, 1.6))
				bird.velocity = (p - bird.pos) / delta
				bird.pos = p
				if t >= 1.0:
					_strike(bird, hatchlings)
			Mode.CLIMB:
				bird.timer += delta
				_fly(bird, _circle_point(bird), SPEED, delta)
				if bird.timer > CLIMB_TIME:
					bird.mode = Mode.CIRCLE
					bird.hunt_in = _rng.randf_range(HUNT_EVERY.x, HUNT_EVERY.y)
			Mode.CARRY:
				bird.timer += delta
				var away := Vector3(0.25, 0.55, -1.0).normalized()
				bird.velocity = away * SPEED
				bird.pos += bird.velocity * delta
				var h := bird.target
				h.pos = Vector2(bird.pos.x, bird.pos.z)
				h.height = bird.pos.y - 0.09
				h.up = Vector3.UP
				h.heading = Hatchling.heading_towards(Vector2(away.x, away.z))
				if bird.timer > CARRY_TIME:
					h.vanish()
					bird.target = null
					bird.mode = Mode.AWAY
					bird.arrive_at = since_dawn + AWAY_AFTER_CATCH


## Where the gull diving at [param h] will strike, or Vector2.INF.
func threat_to(h: Hatchling) -> Vector2:
	for bird in birds:
		if bird.mode == Mode.DIVE and bird.target == h:
			return bird.strike
	return Vector2.INF


## True once any gull has come to the beach.
func any_here() -> bool:
	for bird in birds:
		if bird.mode != Mode.AWAY:
			return true
	return false


func _circle_point(bird: Bird) -> Vector3:
	return Vector3(bird.centre.x + cos(bird.angle) * RADIUS, HEIGHT + 0.3 * sin(bird.angle * 2.0),
			bird.centre.y + sin(bird.angle) * RADIUS)


func _fly(bird: Bird, goal: Vector3, speed: float, delta: float) -> float:
	var to_goal := goal - bird.pos
	var dist := to_goal.length()
	var step := minf(dist, speed * delta)
	var move := to_goal / dist * step if dist > 1e-4 else Vector3.ZERO
	bird.velocity = bird.velocity.lerp(move / delta, 1.0 - exp(-6.0 * delta))
	bird.pos += move
	return dist - step


## Drifts the gull's circle towards hatchlings on the lower beach.
func _patrol(bird: Bird, hatchlings: Array[Hatchling], delta: float) -> void:
	bird.patrol_in -= delta
	if bird.patrol_in <= 0.0:
		bird.patrol_in = _rng.randf_range(3.0, 6.0)
		var options: Array[Hatchling] = []
		for h in hatchlings:
			if h.state == Hatchling.State.CRAWLING and h.pos.y < HUNT_Z:
				options.append(h)
		if options.is_empty():
			bird.patrol = Vector2(_rng.randf_range(-6.0, 10.0), _rng.randf_range(-18.0, -12.0))
		else:
			bird.patrol = options[_rng.randi() % options.size()].pos
	bird.centre = bird.centre.move_toward(bird.patrol, PATROL_SPEED * delta)


## The hatchling the gull goes for: near it, on the lower beach, preferably alone.
func _choose(bird: Bird, hatchlings: Array[Hatchling]) -> Hatchling:
	var below := Vector2(bird.pos.x, bird.pos.z)
	var best: Hatchling = null
	var best_score := INF
	for h in hatchlings:
		if h.state != Hatchling.State.CRAWLING or h.pos.y > HUNT_Z:
			continue
		var dist := h.pos.distance_to(below)
		if dist > HUNT_REACH or _hunted(h) or _spared.has(h):
			continue
		var company := 0
		for other in hatchlings:
			if other != h and other.is_active() and other.pos.distance_squared_to(h.pos) < 0.16:
				company += 1
		var score := dist + 1.5 * company
		if score < best_score:
			best_score = score
			best = h
	return best


## One gull dives at a time.
func _someone_diving() -> bool:
	for bird in birds:
		if bird.mode == Mode.DIVE:
			return true
	return false


func _hunted(h: Hatchling) -> bool:
	for bird in birds:
		if bird.target == h:
			return true
	return false


## The gull lands: it takes whichever hatchling is under it, if any.
func _strike(bird: Bird, hatchlings: Array[Hatchling]) -> void:
	var caught: Hatchling = null
	var best := STRIKE + Hatchling.RADIUS
	for h in hatchlings:
		if h.state != Hatchling.State.CRAWLING:
			continue
		var d := h.pos.distance_to(bird.strike)
		if d < best:
			best = d
			caught = h
	bird.timer = 0.0
	sound.emit(&"wings", bird.pos)
	if caught != null:
		caught.take(Hatchling.Cause.BIRD)
		bird.target = caught
		bird.mode = Mode.CARRY
	else:
		if bird.target != null:
			_spared[bird.target] = SPARE_TIME
		bird.target = null
		bird.mode = Mode.CLIMB


# --- Drawing -------------------------------------------------------------------

func _process(delta: float) -> void:
	_update_nodes(delta)


func _update_nodes(delta: float) -> void:
	for bird in birds:
		var here := bird.mode != Mode.AWAY
		bird.node.visible = here
		bird.shadow.visible = here
		if not here:
			continue
		var flat := Vector3(bird.velocity.x, 0.0, bird.velocity.z)
		var forward := flat.normalized() if flat.length_squared() > 1e-4 else -bird.node.global_basis.z
		var pitch := 0.0
		if bird.mode == Mode.DIVE:
			pitch = -0.6
		elif bird.mode == Mode.CARRY or bird.mode == Mode.CLIMB:
			pitch = 0.35
		var bank := 0.35 if bird.mode == Mode.CIRCLE else 0.0
		var basis := Basis.looking_at(forward, Vector3.UP) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, bank)
		bird.node.transform = Transform3D(basis, bird.pos)
		# Flap when climbing or carrying, glide while circling, fold to dive.
		var beat := 0.0
		match bird.mode:
			Mode.ARRIVE, Mode.CLIMB, Mode.CARRY:
				bird.flap += delta * 9.0
				beat = sin(bird.flap) * 0.55
			Mode.CIRCLE:
				bird.flap += delta * 2.5
				beat = sin(bird.flap) * 0.12
			Mode.DIVE:
				beat = 0.75
		for k in bird.wings.size():
			var side := -1.0 if k == 0 else 1.0
			bird.wings[k].rotation.z = side * beat
		var at := Vector2(bird.pos.x, bird.pos.z)
		var ground := beach.height_at(at.x, at.y)
		var height := maxf(0.0, bird.pos.y - ground)
		var size := WINGSPAN * (1.0 + height * 0.2)
		var darkness := clampf(0.6 - height * 0.12, 0.16, 0.6)
		var softness := clampf(height / 4.0, 0.0, 1.0)
		if bird.mode == Mode.DIVE:
			# The warning: the shadow races to where the gull will land and
			# tightens as it comes down, in front of the hatchling it is after.
			var t := clampf(bird.timer / bird.dive_time, 0.0, 1.0)
			at = at.lerp(bird.strike, smoothstep(0.0, 0.3, t))
			ground = beach.height_at(at.x, at.y)
			size = WINGSPAN * lerpf(1.8, 0.8, t)
			darkness = lerpf(0.3, 0.7, t)
			softness = lerpf(0.6, 0.0, t)
		bird.shadow.visible = height < 14.0
		bird.shadow.transform = Transform3D(Basis.looking_at(forward, Vector3.UP) * Basis.from_scale(Vector3(size, 1.0, size * 0.75)),
				Vector3(at.x, ground + 0.025, at.y))
		bird.shadow_material.set_shader_parameter("darkness", darkness)
		bird.shadow_material.set_shader_parameter("softness", softness)


func _body_mesh() -> ArrayMesh:
	var b := LowPoly.Builder.new()
	var white := Color(0.9, 0.91, 0.93)
	b.add_mesh(LowPoly.sphere(8, 4), Transform3D(Basis.from_scale(Vector3(0.11, 0.1, 0.36)), Vector3(0, 0, 0)), white)
	b.add_mesh(LowPoly.sphere(7, 4), Transform3D(Basis.from_scale(Vector3(0.08, 0.08, 0.09)),
			Vector3(0, 0.04, -0.18)), white)
	var beak := CylinderMesh.new()
	beak.top_radius = 0.0
	beak.bottom_radius = 0.014
	beak.height = 0.07
	beak.radial_segments = 5
	beak.rings = 1
	b.add_mesh(beak, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.035, -0.255)), Color(0.95, 0.78, 0.2))
	b.add_mesh(LowPoly.sphere(5, 3), Transform3D(Basis.from_scale(Vector3(0.012, 0.012, 0.012)),
			Vector3(0.028, 0.055, -0.2)), Color(0.05, 0.05, 0.05))
	b.add_mesh(LowPoly.sphere(5, 3), Transform3D(Basis.from_scale(Vector3(0.012, 0.012, 0.012)),
			Vector3(-0.028, 0.055, -0.2)), Color(0.05, 0.05, 0.05))
	# A short fan of a tail.
	_flat(b, [Vector3(-0.045, 0.0, 0.13), Vector3(0.045, 0.0, 0.13), Vector3(0.065, -0.005, 0.27),
			Vector3(-0.065, -0.005, 0.27)], Color(0.86, 0.87, 0.9))
	return b.commit()


## A wing reaching out along +X ([param side] 1) or -X (-1): a long tapering
## grey blade, swept back, with a black tip.
func _wing_mesh(side: float) -> ArrayMesh:
	var b := LowPoly.Builder.new()
	var grey := Color(0.64, 0.67, 0.72)
	# Outline in (x out from the body, z back), rising slightly to the tip.
	var p := func(x: float, z: float) -> Vector3: return Vector3(x * side, x * 0.05, z)
	var root_front: Vector3 = p.call(0.0, -0.07)
	var root_back: Vector3 = p.call(0.0, 0.08)
	var elbow_front: Vector3 = p.call(0.24, -0.075)
	var elbow_back: Vector3 = p.call(0.24, 0.07)
	var wrist_front: Vector3 = p.call(0.42, -0.03)
	var wrist_back: Vector3 = p.call(0.4, 0.075)
	var tip: Vector3 = p.call(0.56, 0.1)
	_flat(b, [root_front, elbow_front, elbow_back, root_back], grey)
	_flat(b, [elbow_front, wrist_front, wrist_back, elbow_back], grey)
	_flat(b, [wrist_front, tip, wrist_back], Color(0.08, 0.08, 0.09))
	return b.commit()


## A thin flat polygon (a fan from the first point), seen from above and below.
static func _flat(b: LowPoly.Builder, points: Array, color: Color) -> void:
	for k in range(1, points.size() - 1):
		var a: Vector3 = points[0]
		var c: Vector3 = points[k]
		var d: Vector3 = points[k + 1]
		b.add_triangle(a, c, d, color)
		b.add_triangle(a, d, c, color)
