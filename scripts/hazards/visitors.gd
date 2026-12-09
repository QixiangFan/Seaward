class_name Visitors
extends Node3D
## People who come down to the beach at night to see the hatchlings. Two pairs
## walk down during the night, stop to watch for a while, then walk on. Their
## torches and phone lights pull hatchlings towards them, just as the lights on
## land do (ShoreLights.Beam), so hatchlings crawl in among their feet, and in
## the dark nobody sees a hatchling underfoot. The phone's flash goes off now and
## then. In protector mode (NightPlan.careful) the same people keep well clear
## of the hatchlings' way, with their lights off.

## Footsteps, and the phone's camera.
signal sound(kind: StringName, at: Vector3)

enum Mode { WAITING, COMING, WATCHING, LEAVING, GONE }

## Each pair: when it arrives (s into the night), how long it watches, the way
## it comes down to where it stops, and the way it leaves; then the same for
## careful visitors, who stand off to the side of the hatchlings' way.
const GROUPS := [
	{
		"at": 28.0, "watch": 45.0,
		"come": [Vector2(14.2, -3.2), Vector2(3.4, -10.2)],
		"leave": [Vector2(2.4, -21.6), Vector2(26.0, -23.6)],
		"careful_come": [Vector2(14.2, -3.2), Vector2(14.0, -9.5)],
		"careful_leave": [Vector2(14.2, -3.2)],
	},
	{
		"at": 82.0, "watch": 32.0,
		"come": [Vector2(-26.0, -19.4), Vector2(-3.0, -19.8)],
		"leave": [Vector2(26.0, -21.2)],
		"careful_come": [Vector2(-26.0, -19.4), Vector2(-14.5, -19.2)],
		"careful_leave": [Vector2(-26.0, -19.4)],
	},
]
const WALK_SPEED := 1.0
const CAREFUL_SPEED := 0.7
## The two walk side by side this far from the middle of the pair (m).
const SIDE_GAP := 0.45
## Legs: hip height, the two leg segments, how far apart the feet are.
const HIP := 0.9
const THIGH := 0.45
const SHIN := 0.44
const ANKLE := 0.08
const FOOT_GAP := 0.11
## A foot steps when it is this far behind where it should be; a step takes
## STEP_TIME and lifts the foot STEP_LIFT.
const STEP_TRIGGER := 0.28
const STEP_TIME := 0.32
const STEP_LIFT := 0.12
## Standing, a foot only steps once it is this far out of place (a shift of
## stance, or a big turn).
const STAND_TRIGGER := 0.15
## Someone can see a hatchling this close to where their light points.
const SEEN_REACH := 0.8
## A planted shoe, as half its length and width (m); hatchlings bump into it,
## and one under it when it comes down is trampled.
const SHOE_HALF := Vector2(0.14, 0.055)
## While watching: how often someone shifts where they stand, and how far.
const SHIFT_EVERY := Vector2(4.0, 8.0)
const SHIFT := Vector2(0.15, 0.35)
const SHIFT_RANGE := 0.9
## The torches look for hatchlings this close, and change which one every few s.
const LOOK_REACH := 6.5
const LOOK_EVERY := Vector2(2.5, 4.5)
## The phone's flash: how often, and how long the burst of light lasts.
const FLASH_EVERY := Vector2(5.0, 9.0)
const FLASH_TIME := 0.12
const FLASH_POWER := 4.0
## How long a trampled hatchling stays before it is gone.
const PRESSED_TIME := 1.2

const TORCH_COLOR := Color(1.0, 0.95, 0.86)
const PHONE_COLOR := Color(0.9, 0.95, 1.0)
const BEAM_SHADER := preload("res://shaders/torch_beam.gdshader")
const HALO_SHADER := preload("res://shaders/halo.gdshader")
## Clothes: trousers or shorts (bare shins), top, skin, shoes.
const LOOKS := [
	[Color(0.13, 0.15, 0.22), Color(0.26, 0.3, 0.36), Color(0.72, 0.56, 0.45), Color(0.86, 0.86, 0.84), false],
	[Color(0.28, 0.3, 0.25), Color(0.55, 0.32, 0.28), Color(0.56, 0.42, 0.33), Color(0.12, 0.12, 0.13), true],
	[Color(0.2, 0.2, 0.22), Color(0.2, 0.36, 0.42), Color(0.8, 0.64, 0.52), Color(0.3, 0.3, 0.34), true],
	[Color(0.33, 0.27, 0.22), Color(0.72, 0.7, 0.62), Color(0.62, 0.47, 0.37), Color(0.85, 0.82, 0.76), false],
]

@export var beach: Beach
@export var lights: ShoreLights
## Watch from a distance, lights off (protector mode). Read in _ready.
@export var careful := false

var groups: Array[Group] = []
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _pressed: Array = []  # [Hatchling, seconds]


class Person:
	var pos := Vector2.ZERO
	var facing := 0.0
	var stand := Vector2.ZERO
	var feet: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	var foot_facing: Array[float] = [0.0, 0.0]
	var stepping := -1
	var step_t := 0.0
	var step_from := Vector2.ZERO
	var step_to := Vector2.ZERO
	var aim := Vector2.ZERO
	var look_at_h: Hatchling
	var look_in := 0.0
	var shift_in := 3.0
	var flash_in := 6.0
	var flash := 0.0
	var phone := false
	## The light is switched on (the flash can still go off while it is not).
	var lit := false
	## Where the light is held, in the person's own frame (hip height, facing -Z).
	var hand := Vector3.ZERO
	var beam := ShoreLights.Beam.new()
	var node: Node3D
	var upper: Node3D
	var legs: Array[MeshInstance3D] = []  # thigh, shin, thigh, shin
	var shoes: Array[MeshInstance3D] = []
	var torch: Node3D
	var spot: SpotLight3D
	var cone: MeshInstance3D
	var lens: MeshInstance3D

	func forward() -> Vector2:
		return Vector2(-sin(facing), -cos(facing))

	func right() -> Vector2:
		return Vector2(cos(facing), -sin(facing))


class Group:
	var mode := Visitors.Mode.WAITING
	var at := 0.0
	var watch := 0.0
	var route: Array[Vector2] = []
	var leave: Array[Vector2] = []
	var waypoint := 0
	var centre := Vector2.ZERO
	var heading := 0.0
	var spot := Vector2.ZERO
	var people: Array[Person] = []


func _ready() -> void:
	careful = careful or NightPlan.careful
	var look := 0
	for data: Dictionary in GROUPS:
		var g := Group.new()
		for k in 2:
			var person := Person.new()
			person.phone = k == 1
			_build_person(person, LOOKS[look % LOOKS.size()])
			look += 1
			g.people.append(person)
			if lights != null:
				lights.beams.append(person.beam)
		groups.append(g)
	reset()


## Starts the night over: nobody has come down yet. Reads [member careful].
func reset() -> void:
	_clock = 0.0
	_pressed.clear()
	_rng.seed = 41
	for i in groups.size():
		var data: Dictionary = GROUPS[i]
		var g := groups[i]
		g.mode = Mode.WAITING
		g.at = data["at"]
		g.watch = data["watch"]
		g.route.assign(data["careful_come" if careful else "come"])
		g.leave.assign(data["careful_leave" if careful else "leave"])
		g.spot = g.route[-1]
		g.centre = g.route[0]
		g.waypoint = 0
		for person in g.people:
			person.stepping = -1
			person.look_at_h = null
			person.look_in = 0.0
			person.shift_in = 3.0
			person.flash = 0.0
			person.flash_in = _rng.randf_range(FLASH_EVERY.x, FLASH_EVERY.y)
			person.lit = false
			person.beam.on = false
			person.node.visible = false


## Moves everyone on by [param delta] seconds; called by the clutch.
func advance(delta: float, hatchlings: Array[Hatchling]) -> void:
	_clock += delta
	for g in groups:
		_advance_group(g, delta, hatchlings)
		if g.mode != Mode.WAITING and g.mode != Mode.GONE:
			for person in g.people:
				_aim_beam(person)
	_keep_off_shoes(hatchlings)
	for i in range(_pressed.size() - 1, -1, -1):
		var h: Hatchling = _pressed[i][0]
		_pressed[i][1] += delta
		h.height = beach.height_at(h.pos.x, h.pos.y) - minf(0.02, _pressed[i][1] * 0.05)
		if _pressed[i][1] >= PRESSED_TIME:
			h.vanish()
			_pressed.remove_at(i)


## True while someone with a torch on is within [param reach] of [param p].
func torch_near(p: Vector2, reach: float) -> bool:
	for g in groups:
		for person in g.people:
			if person.lit and person.pos.distance_to(p) < reach:
				return true
	return false


## Where people stand, for pilots that steer clear of them (x, z, radius).
func people_spots() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for g in groups:
		if g.mode == Mode.COMING or g.mode == Mode.WATCHING or g.mode == Mode.LEAVING:
			for person in g.people:
				spots.append(Vector3(person.pos.x, person.pos.y, 0.6))
	return spots


func _advance_group(g: Group, delta: float, hatchlings: Array[Hatchling]) -> void:
	match g.mode:
		Mode.WAITING:
			if _clock < g.at:
				return
			g.mode = Mode.COMING
			g.waypoint = 1
			g.heading = Hatchling.heading_towards(g.route[1] - g.route[0])
			for k in g.people.size():
				var person := g.people[k]
				person.facing = g.heading
				person.pos = g.centre + person.right() * SIDE_GAP * (k * 2 - 1)
				for f in 2:
					person.feet[f] = person.pos + person.right() * FOOT_GAP * (f * 2 - 1)
					person.foot_facing[f] = person.facing
				person.node.visible = true
		Mode.COMING, Mode.LEAVING:
			var path := g.route if g.mode == Mode.COMING else g.leave
			var goal := path[g.waypoint]
			var to := goal - g.centre
			var step := (CAREFUL_SPEED if careful else WALK_SPEED) * delta
			if to.length() <= step:
				g.centre = goal
				g.waypoint += 1
				if g.waypoint >= path.size():
					if g.mode == Mode.COMING:
						g.mode = Mode.WATCHING
						for person in g.people:
							person.stand = person.pos
					else:
						g.mode = Mode.GONE
						for person in g.people:
							person.node.visible = false
							person.lit = false
							person.beam.on = false
					return
			else:
				g.centre += to.normalized() * step
				g.heading = lerp_angle(g.heading, Hatchling.heading_towards(to), 1.0 - exp(-4.0 * delta))
			for k in g.people.size():
				var person := g.people[k]
				person.facing = g.heading
				var right := Vector2(cos(g.heading), -sin(g.heading))
				person.pos = g.centre + right * SIDE_GAP * (k * 2 - 1)
				# Lights pointed at the sand a few steps ahead.
				person.aim = person.pos + person.forward() * 3.0 + right * sin(_clock * 0.9 + k) * 0.6
				person.lit = not careful
				_walk(person, delta, true, hatchlings)
		Mode.WATCHING:
			g.watch -= delta
			if g.watch <= 0.0:
				g.mode = Mode.LEAVING
				g.waypoint = 0
				return
			for person in g.people:
				_watch(person, g, delta, hatchlings)
				_walk(person, delta, false, hatchlings)


## Stands and looks at the hatchlings: the light follows one, and now and then
## the person shifts where they stand, a step closer or to the side.
func _watch(person: Person, g: Group, delta: float, hatchlings: Array[Hatchling]) -> void:
	person.lit = not careful
	person.look_in -= delta
	if person.look_in <= 0.0 or person.look_at_h == null or not person.look_at_h.is_crawling():
		person.look_in = _rng.randf_range(LOOK_EVERY.x, LOOK_EVERY.y)
		person.look_at_h = _pick_hatchling(person, hatchlings)
	var target := person.stand + person.forward() * 2.5
	if person.look_at_h != null:
		target = person.look_at_h.pos
	person.aim = person.aim.lerp(target, 1.0 - exp(-2.5 * delta))
	var to_aim := person.aim - person.pos
	if to_aim.length() > 0.3:
		person.facing = lerp_angle(person.facing, Hatchling.heading_towards(to_aim), 1.0 - exp(-1.5 * delta))
	if careful:
		return
	person.shift_in -= delta
	if person.shift_in <= 0.0:
		person.shift_in = _rng.randf_range(SHIFT_EVERY.x, SHIFT_EVERY.y)
		# Mostly a step towards what they are looking at.
		var dir := to_aim.normalized().rotated(_rng.randf_range(-1.2, 1.2)) if to_aim.length() > 0.1 \
				else Vector2.from_angle(_rng.randf() * TAU)
		var next := person.stand + dir * _rng.randf_range(SHIFT.x, SHIFT.y)
		var home := g.spot + Vector2(cos(g.heading), -sin(g.heading)) * SIDE_GAP * (g.people.find(person) * 2 - 1)
		if next.distance_to(home) < SHIFT_RANGE:
			person.stand = next
	person.pos = person.pos.move_toward(person.stand, 0.5 * delta)
	if person.phone:
		person.flash_in -= delta
		if person.flash_in <= 0.0 and person.look_at_h != null:
			person.flash_in = _rng.randf_range(FLASH_EVERY.x, FLASH_EVERY.y)
			person.flash = FLASH_TIME
			sound.emit(&"shutter", Vector3(person.pos.x, beach.height_at(person.pos.x, person.pos.y) + 1.3, person.pos.y))
	person.flash = maxf(0.0, person.flash - delta)


## Where the light is and where it points, for the hatchlings' senses.
func _aim_beam(person: Person) -> void:
	var held := Basis(Vector3.UP, person.facing) * person.hand
	person.beam.pos = person.pos + Vector2(held.x, held.z)
	person.beam.height = HIP + person.hand.y
	var dir := person.aim - person.beam.pos
	person.beam.dir = dir.normalized() if dir.length() > 0.01 else person.forward()
	var flash := person.flash > 0.0
	person.beam.power = (0.6 if person.phone else 1.0) * (FLASH_POWER if flash else 1.0)
	person.beam.on = person.lit or flash


func _pick_hatchling(person: Person, hatchlings: Array[Hatchling]) -> Hatchling:
	var best: Hatchling = null
	var best_score := INF
	for h in hatchlings:
		if not h.is_crawling():
			continue
		var d := person.pos.distance_to(h.pos)
		if d < 0.6 or d > LOOK_REACH:
			continue
		var score := d + _rng.randf() * 2.0
		if score < best_score:
			best_score = score
			best = h
	return best


## Plants the feet: one at a time, a foot that has fallen behind steps to where
## it should be. Where a shoe comes down, a hatchling under it is trampled.
func _walk(person: Person, delta: float, walking: bool, hatchlings: Array[Hatchling]) -> void:
	if person.stepping >= 0:
		person.step_t += delta / STEP_TIME
		if person.step_t >= 1.0:
			var f := person.stepping
			person.feet[f] = person.step_to
			person.foot_facing[f] = person.facing
			person.stepping = -1
			sound.emit(&"step", Vector3(person.step_to.x, beach.height_at(person.step_to.x, person.step_to.y), person.step_to.y))
			if not careful:
				_trample(person, hatchlings)
	else:
		var worst := -1
		var worst_gap := STEP_TRIGGER if walking else STAND_TRIGGER
		for f in 2:
			var want := person.pos + person.right() * FOOT_GAP * (f * 2 - 1)
			var gap := person.feet[f].distance_to(want)
			if gap > worst_gap:
				worst = f
				worst_gap = gap
		if worst >= 0:
			person.stepping = worst
			person.step_t = 0.0
			person.step_from = person.feet[worst]
			var ahead := person.forward() * (STEP_TRIGGER * 0.8 if walking else 0.0)
			person.step_to = person.pos + person.right() * FOOT_GAP * (worst * 2 - 1) + ahead


## A shoe has come down where [param person] stepped. A hatchling in their
## light they can see and step round; one in the dark they cannot.
func _trample(person: Person, hatchlings: Array[Hatchling]) -> void:
	var along := Vector2(-sin(person.facing), -cos(person.facing))
	var across := Vector2(along.y, -along.x)
	for h in hatchlings:
		if not h.is_crawling() or (person.lit and h.pos.distance_to(person.aim) < SEEN_REACH):
			continue
		var d := h.pos - person.step_to
		if absf(d.dot(along)) < SHOE_HALF.x + Hatchling.RADIUS * 0.3 \
				and absf(d.dot(across)) < SHOE_HALF.y + Hatchling.RADIUS * 0.3:
			h.take(Hatchling.Cause.TRAMPLED)
			_pressed.append([h, 0.0])


## Planted shoes are in the way: push hatchlings out from under them.
func _keep_off_shoes(hatchlings: Array[Hatchling]) -> void:
	var reach := SHOE_HALF.x + Hatchling.RADIUS
	for g in groups:
		if g.mode == Mode.WAITING or g.mode == Mode.GONE:
			continue
		for person in g.people:
			for f in 2:
				if f == person.stepping:
					continue
				var foot := person.feet[f]
				for h in hatchlings:
					if not h.is_crawling():
						continue
					var d := h.pos - foot
					if d.length_squared() < reach * reach:
						var along := Vector2(-sin(person.foot_facing[f]), -cos(person.foot_facing[f]))
						var across := Vector2(along.y, -along.x)
						var a := d.dot(along)
						var c := d.dot(across)
						var hx := SHOE_HALF.x + Hatchling.RADIUS
						var hy := SHOE_HALF.y + Hatchling.RADIUS
						if absf(a) < hx and absf(c) < hy:
							# Out by the nearest side.
							if hx - absf(a) < hy - absf(c):
								a = signf(a) * hx if a != 0.0 else hx
							else:
								c = signf(c) * hy if c != 0.0 else hy
							h.pos = foot + along * a + across * c


# --- Drawing -------------------------------------------------------------------

func _process(_delta: float) -> void:
	for g in groups:
		if g.mode == Mode.WAITING or g.mode == Mode.GONE:
			continue
		for person in g.people:
			_pose(person)


func _pose(person: Person) -> void:
	var ground := beach.height_at(person.pos.x, person.pos.y)
	var walking := person.stepping >= 0
	var bob := sin(person.step_t * PI) * 0.025 if walking else 0.0
	var hip_y := ground + HIP + bob
	person.upper.position = Vector3(person.pos.x, hip_y, person.pos.y)
	person.upper.rotation = Vector3(0.0, person.facing, 0.0)
	var right3 := Vector3(cos(person.facing), 0.0, -sin(person.facing))
	var forward3 := Vector3(-sin(person.facing), 0.0, -cos(person.facing))
	for f in 2:
		var foot := person.feet[f]
		var lift := 0.0
		var facing := person.foot_facing[f]
		if f == person.stepping:
			foot = person.step_from.lerp(person.step_to, smoothstep(0.0, 1.0, person.step_t))
			lift = sin(person.step_t * PI) * STEP_LIFT
			facing = lerp_angle(facing, person.facing, person.step_t)
		var foot_y := beach.height_at(foot.x, foot.y)
		var ankle := Vector3(foot.x, foot_y + ANKLE + lift, foot.y)
		var hip := Vector3(person.pos.x, hip_y, person.pos.y) + right3 * FOOT_GAP * (f * 2 - 1)
		var knee := _knee(hip, ankle, forward3)
		_segment(person.legs[f * 2], hip, knee)
		_segment(person.legs[f * 2 + 1], knee, ankle)
		var shoe := person.shoes[f]
		shoe.position = Vector3(foot.x, foot_y + lift, foot.y)
		shoe.rotation = Vector3(-lift * 2.0, facing, 0.0)
	# The light: a beam from the hand to where it points on the sand.
	var hand := person.torch.global_position
	var aim3 := Vector3(person.aim.x, beach.height_at(person.aim.x, person.aim.y), person.aim.y)
	if hand.distance_to(aim3) > 0.05:
		person.torch.look_at(aim3, Vector3.UP)
	var flash := person.flash > 0.0
	person.spot.visible = person.beam.on
	person.cone.visible = person.lit
	# The bright lens only shows from in front of the light.
	var toward := 1.0
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var to_camera := (camera.global_position - hand).normalized()
		toward = smoothstep(-0.1, 0.4, (-person.torch.global_basis.z).dot(to_camera))
	person.lens.visible = person.beam.on and toward > 0.0
	(person.lens.material_override as ShaderMaterial).set_shader_parameter("intensity", 0.9 * toward)
	person.spot.light_energy = (FLASH_POWER if flash else 1.0) * (1.4 if person.phone else 3.0)


## Where the knee goes for a leg from [param hip] to [param ankle]: bent forward.
static func _knee(hip: Vector3, ankle: Vector3, forward: Vector3) -> Vector3:
	var leg := ankle - hip
	var d := clampf(leg.length(), 0.05, THIGH + SHIN - 0.001)
	var along := leg.normalized()
	var a := (THIGH * THIGH - SHIN * SHIN + d * d) / (2.0 * d)
	var h := sqrt(maxf(0.0, THIGH * THIGH - a * a))
	var bend := (forward - along * forward.dot(along)).normalized()
	return hip + along * a + bend * h


## Stretches a unit-long limb mesh (along +Y) from [param a] to [param b].
static func _segment(node: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var y := b - a
	var x := y.cross(Vector3.FORWARD if absf(y.normalized().z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y.normalized())
	node.transform = Transform3D(Basis(x, y, z), a)


func _build_person(person: Person, look: Array) -> void:
	var trousers: Color = look[0]
	var top: Color = look[1]
	var skin: Color = look[2]
	var shoe_color: Color = look[3]
	var shorts: bool = look[4]
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9

	person.node = Node3D.new()
	add_child(person.node)
	# Legs: thigh and shin per leg, unit-long and stretched each frame.
	for f in 2:
		for part in 2:
			var b := LowPoly.Builder.new()
			var shin := part == 1
			var color := skin if shin and shorts else trousers
			b.add_limb(Vector3.ZERO, Vector3.UP, 0.075 if not shin else 0.055, 0.06 if not shin else 0.045, color, 7)
			var leg := MeshInstance3D.new()
			leg.mesh = b.commit()
			leg.material_override = material
			person.node.add_child(leg)
			person.legs.append(leg)
		var sb := LowPoly.Builder.new()
		sb.add_mesh(BoxMesh.new(), Transform3D(Basis.from_scale(Vector3(0.1, 0.07, 0.27)), Vector3(0.0, 0.035, -0.03)), shoe_color)
		sb.add_mesh(BoxMesh.new(), Transform3D(Basis.from_scale(Vector3(0.105, 0.02, 0.28)), Vector3(0.0, 0.01, -0.03)), shoe_color.darkened(0.45))
		var shoe := MeshInstance3D.new()
		shoe.mesh = sb.commit()
		shoe.material_override = material
		person.node.add_child(shoe)
		person.shoes.append(shoe)

	# Hips up, built facing -Z with the origin at hip height.
	var ub := LowPoly.Builder.new()
	ub.add_mesh(BoxMesh.new(), Transform3D(Basis.from_scale(Vector3(0.36, 0.2, 0.22)), Vector3(0.0, 0.02, 0.0)), trousers)
	ub.add_limb(Vector3(0.0, 0.1, 0.0), Vector3(0.0, 0.6, 0.0), 0.2, 0.22, top, 8)
	ub.add_limb(Vector3(0.0, 0.6, 0.0), Vector3(0.0, 0.66, 0.0), 0.22, 0.08, top, 8)
	ub.add_limb(Vector3(0.0, 0.64, 0.0), Vector3(0.0, 0.72, 0.0), 0.05, 0.05, skin, 6)
	ub.add_mesh(LowPoly.sphere(8, 5), Transform3D(Basis.from_scale(Vector3(0.2, 0.24, 0.22)), Vector3(0.0, 0.82, 0.0)), skin)
	# The free arm hangs; the other holds the light out in front.
	ub.add_limb(Vector3(-0.24, 0.58, 0.0), Vector3(-0.27, 0.3, 0.03), 0.055, 0.045, top, 6)
	ub.add_limb(Vector3(-0.27, 0.3, 0.03), Vector3(-0.27, 0.06, 0.0), 0.045, 0.04, skin, 6)
	var hand := Vector3(0.18, 0.38, -0.36) if person.phone else Vector3(0.22, 0.2, -0.3)
	ub.add_limb(Vector3(0.24, 0.58, 0.0), Vector3(0.25, 0.36, -0.08), 0.055, 0.045, top, 6)
	ub.add_limb(Vector3(0.25, 0.36, -0.08), hand, 0.045, 0.04, skin, 6)
	person.upper = MeshInstance3D.new()
	(person.upper as MeshInstance3D).mesh = ub.commit()
	(person.upper as MeshInstance3D).material_override = material
	person.node.add_child(person.upper)

	person.torch = Node3D.new()
	person.torch.position = hand + Vector3(0.0, 0.02, -0.04)
	person.hand = person.torch.position
	person.upper.add_child(person.torch)
	var body := MeshInstance3D.new()
	var tb := LowPoly.Builder.new()
	if person.phone:
		tb.add_mesh(BoxMesh.new(), Transform3D(Basis.from_scale(Vector3(0.075, 0.15, 0.01)), Vector3.ZERO), Color(0.08, 0.08, 0.09))
	else:
		tb.add_limb(Vector3(0.0, 0.0, 0.1), Vector3(0.0, 0.0, -0.06), 0.018, 0.026, Color(0.15, 0.15, 0.17), 6)
	body.mesh = tb.commit()
	body.material_override = material
	person.torch.add_child(body)
	var color := PHONE_COLOR if person.phone else TORCH_COLOR

	person.lens = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (0.25 if person.phone else 0.35)
	person.lens.mesh = quad
	var halo := ShaderMaterial.new()
	halo.shader = HALO_SHADER
	halo.set_shader_parameter("color", color)
	person.lens.material_override = halo
	person.lens.position = Vector3(0.0, 0.0, -0.08)
	person.lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	person.torch.add_child(person.lens)

	person.cone = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.9 if person.phone else 0.6
	cone.height = 4.0
	cone.radial_segments = 16
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	person.cone.mesh = cone
	var beam := ShaderMaterial.new()
	beam.shader = BEAM_SHADER
	beam.set_shader_parameter("color", color)
	beam.set_shader_parameter("strength", 0.05 if person.phone else 0.08)
	person.cone.material_override = beam
	# The cylinder runs along Y; turned so its narrow top is at the lens and it
	# widens away along -Z.
	person.cone.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, -2.08))
	person.cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	person.torch.add_child(person.cone)

	person.spot = SpotLight3D.new()
	person.spot.light_color = color
	person.spot.spot_range = 9.0
	person.spot.spot_angle = 30.0 if person.phone else 16.0
	person.spot.spot_attenuation = 1.0
	person.spot.shadow_enabled = false
	person.spot.position = Vector3(0.0, 0.0, -0.1)
	person.torch.add_child(person.spot)
