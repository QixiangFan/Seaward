class_name PredatorFish
extends Node3D
## Predatory fish waiting just past the breaking waves, where hatchlings come out
## of the surf. Each cruises along the shore under the surface. At night it shows
## as a dark shape traced by the glow of the plankton it stirs up, and by its
## fin. A swimming hatchling that comes within NOTICE makes it stop and turn
## towards it (the warning), then lunge. The lunge is aimed at where the
## hatchling will be if it carries on as it is, so one that turns hard or dives
## once the fish has lunged is somewhere else when it gets there. A fish that
## has eaten goes deep for a while.

## Something worth hearing happened at [param at]: "fish_lunge" as a fish starts
## a lunge, "fish_strike" when it catches a hatchling.
signal sound(kind: StringName, at: Vector3)

enum Mode { CRUISE, TURN, CHARGE, MISSED, FEED, DEEP }

## Where along the beach (x) each fish keeps to, and how far either side it roams.
const HOMES: Array[float] = [-5.0, 2.5, 10.0]
const ROAM := 4.0
## Fish keep to the water between the break line and a little short of where
## a hatchling is clear of the surf.
const BAND_INSIDE := 1.0
const BAND_OUTSIDE := 0.3
const LENGTH := 0.5
const CRUISE_SPEED := 0.3
const CRUISE_TURN := 1.0
const NOTICE := 1.2
const TURN_TIME := 0.6
const CHARGE_SPEED := 1.5
## A lunge runs this much past the point it aimed at, then gives up.
const CHARGE_EXTRA := 0.35
const GRAB := 0.06
const MISSED_TIME := 3.0
const FEED_TIME := 1.4
## Seconds a fish stays deep after a meal, and to rise from or sink into the deep.
const FED_DEEP := 30.0
const FADE := 1.2
const FIN_COLOR := Color(0.03, 0.04, 0.05)

@export var sea: Sea

var fish: Array[Fish] = []
var _rng := RandomNumberGenerator.new()


class Fish:
	var home_x := 0.0
	var pos := Vector2.ZERO
	## Which way it faces (radians, like a hatchling's heading).
	var heading := 0.0
	var mode := PredatorFish.Mode.CRUISE
	var timer := 0.0
	var target: Hatchling
	var charge_left := 0.0
	var goal := Vector2.ZERO
	var speed := 0.0
	## Lunge speed, set for the hatchling it lunges at.
	var charge_speed := PredatorFish.CHARGE_SPEED
	var beat := 0.0
	## How far up out of the deep it is: 0 (out of sight) – 1.
	var shown := 1.0
	var fin: MeshInstance3D

	func forward() -> Vector2:
		return Vector2(-sin(heading), -cos(heading))

	func mouth() -> Vector2:
		return pos + forward() * PredatorFish.LENGTH * 0.46


func _ready() -> void:
	build()


func build() -> void:
	for child in get_children():
		child.free()
	fish.clear()
	_rng.seed = 11
	var fin_mesh := _fin_mesh()
	var material := StandardMaterial3D.new()
	material.albedo_color = FIN_COLOR
	material.roughness = 0.4
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for home_x in HOMES:
		var f := Fish.new()
		f.home_x = home_x
		f.pos = Vector2(home_x + _rng.randf_range(-1.0, 1.0), _band_middle(home_x))
		f.heading = PI * 0.5 if _rng.randf() < 0.5 else -PI * 0.5
		f.goal = _pick_goal(f)
		f.beat = _rng.randf()
		f.fin = MeshInstance3D.new()
		f.fin.name = "Fin"
		f.fin.mesh = fin_mesh
		f.fin.material_override = material
		f.fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(f.fin)
		fish.append(f)


## Moves every fish on by [param delta] seconds.
func advance(delta: float, hatchlings: Array[Hatchling]) -> void:
	for f in fish:
		match f.mode:
			Mode.CRUISE:
				_cruise(f, delta, CRUISE_SPEED)
				var prey := _prey_near(f, hatchlings)
				if prey != null:
					f.target = prey
					f.mode = Mode.TURN
					f.timer = TURN_TIME
			Mode.TURN:
				if not _is_prey(f.target):
					f.target = null
					f.mode = Mode.CRUISE
				else:
					# It stops, turns towards the hatchling and gathers itself.
					var to := f.target.pos - f.mouth()
					f.heading = lerp_angle(f.heading, Hatchling.heading_towards(to), 1.0 - exp(-7.0 * delta))
					f.speed = lerpf(f.speed, 0.05, 1.0 - exp(-6.0 * delta))
					f.pos += f.forward() * f.speed * delta
					f.timer -= delta
					if f.timer <= 0.0:
						_lunge(f)
			Mode.CHARGE:
				f.speed = f.charge_speed
				f.pos += f.forward() * f.charge_speed * delta
				f.charge_left -= f.charge_speed * delta
				var caught := _in_mouth(f, hatchlings)
				if caught != null:
					caught.take(Hatchling.Cause.FISH)
					f.target = caught
					f.mode = Mode.FEED
					sound.emit(&"fish_strike", Vector3(f.pos.x, Sea.BASE_LEVEL, f.pos.y))
					f.timer = 0.0
				elif f.charge_left <= 0.0:
					f.target = null
					f.mode = Mode.MISSED
					f.timer = MISSED_TIME
			Mode.MISSED:
				_cruise(f, delta, CRUISE_SPEED * 0.6)
				f.timer -= delta
				if f.timer <= 0.0:
					f.mode = Mode.CRUISE
			Mode.FEED:
				_feed(f, delta)
			Mode.DEEP:
				f.timer -= delta
				if f.timer <= 0.0:
					f.pos = Vector2(f.home_x + _rng.randf_range(-ROAM, ROAM), _band_middle(f.home_x))
					f.goal = _pick_goal(f)
					f.mode = Mode.CRUISE
		var rising := f.mode != Mode.FEED and f.mode != Mode.DEEP
		f.shown = move_toward(f.shown, 1.0 if rising else 0.0, delta / FADE)
		f.beat = fposmod(f.beat + delta * (0.8 + f.speed * 2.5), 1.0)


## Where the fish after [param h] is, or Vector2.INF if none is.
func threat_to(h: Hatchling) -> Vector2:
	for f in fish:
		if f.target == h and (f.mode == Mode.TURN or f.mode == Mode.CHARGE):
			return f.mouth()
	return Vector2.INF


## True while the fish after [param h] is lunging (not just turning towards it).
func is_charging(h: Hatchling) -> bool:
	for f in fish:
		if f.target == h and f.mode == Mode.CHARGE:
			return true
	return false


## The lunge at [param h]: where the fish's mouth is, which way it is going
## (unit), and (in x) how much further it will go; or an empty array if no fish
## is lunging at it.
func lunge_at(h: Hatchling) -> Array[Vector2]:
	for f in fish:
		if f.target == h and f.mode == Mode.CHARGE:
			return [f.mouth(), f.forward(), Vector2(f.charge_left, 0.0)]
	return []


## True if a fish near the surface is within [param reach] of [param p].
func any_near(p: Vector2, reach: float) -> bool:
	for f in fish:
		if f.shown > 0.5 and f.pos.distance_squared_to(p) < reach * reach:
			return true
	return false


## The fish near the surface, as (x, z, radius) spots to keep away from.
func spots() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for f in fish:
		if f.shown > 0.5 and f.mode != Mode.FEED:
			result.append(Vector3(f.pos.x, f.pos.y, LENGTH * 0.5))
	return result


func _band_middle(x: float) -> float:
	return (Sea.break_line(x) + BAND_INSIDE + Sea.safe_line(x) + BAND_OUTSIDE) * 0.5


func _pick_goal(f: Fish) -> Vector2:
	var x := clampf(f.home_x + _rng.randf_range(-ROAM, ROAM), Beach.PLAY_X_MIN, Beach.PLAY_X_MAX)
	var z := _rng.randf_range(Sea.safe_line(x) + BAND_OUTSIDE, Sea.break_line(x) + BAND_INSIDE)
	return Vector2(x, z)


## Lunges in a straight line at where its prey will be when the fish gets there.
func _lunge(f: Fish) -> void:
	var h := f.target
	f.charge_speed = CHARGE_SPEED * h.chase_factor
	var aim := h.pos
	for k in 2:
		var eta := aim.distance_to(f.mouth()) / f.charge_speed
		aim = h.pos + h.velocity() * eta
	var to := aim - f.mouth()
	f.heading = Hatchling.heading_towards(to)
	f.charge_left = to.length() + CHARGE_EXTRA
	f.mode = Mode.CHARGE
	sound.emit(&"fish_lunge", Vector3(f.pos.x, Sea.BASE_LEVEL, f.pos.y))


## Cruises towards its current goal, picking a new one on arrival.
func _cruise(f: Fish, delta: float, speed: float) -> void:
	var to := f.goal - f.pos
	if to.length() < 0.4:
		f.goal = _pick_goal(f)
		to = f.goal - f.pos
	var error := wrapf(Hatchling.heading_towards(to) - f.heading, -PI, PI)
	f.heading += clampf(error, -CRUISE_TURN * delta, CRUISE_TURN * delta)
	f.speed = lerpf(f.speed, speed, 1.0 - exp(-2.0 * delta))
	f.pos += f.forward() * f.speed * delta


## A hatchling in the water in front of the fish's band that it can go for.
func _is_prey(h: Hatchling) -> bool:
	return h != null and h.state == Hatchling.State.SWIMMING \
			and h.pos.y < Sea.break_line(h.pos.x) + BAND_INSIDE + 0.5


func _prey_near(f: Fish, hatchlings: Array[Hatchling]) -> Hatchling:
	var best: Hatchling = null
	var best_d := NOTICE * NOTICE
	var mouth := f.mouth()
	for h in hatchlings:
		if not _is_prey(h) or _hunted_by_other(h, f):
			continue
		var d := h.pos.distance_squared_to(mouth)
		if d < best_d:
			best_d = d
			best = h
	return best


func _hunted_by_other(h: Hatchling, me: Fish) -> bool:
	for f in fish:
		if f != me and f.target == h:
			return true
	return false


## Any swimming hatchling the charging fish's mouth has reached.
func _in_mouth(f: Fish, hatchlings: Array[Hatchling]) -> Hatchling:
	var mouth := f.mouth()
	var reach := GRAB + Hatchling.RADIUS
	if f.target != null and f.target.state == Hatchling.State.SWIMMING \
			and f.target.pos.distance_squared_to(mouth) < reach * reach:
		return f.target
	for h in hatchlings:
		if h.state == Hatchling.State.SWIMMING and h.pos.distance_squared_to(mouth) < reach * reach:
			return h
	return null


## Swims off and down with its catch.
func _feed(f: Fish, delta: float) -> void:
	f.timer += delta
	f.heading = lerp_angle(f.heading, 0.0, 1.0 - exp(-1.5 * delta))
	f.speed = lerpf(f.speed, 0.5, 1.0 - exp(-3.0 * delta))
	f.pos += f.forward() * f.speed * delta
	var h := f.target
	if h != null:
		var t := minf(1.0, f.timer / FEED_TIME)
		h.pos = f.mouth()
		h.heading = f.heading + PI * 0.5
		h.height = sea.surface_at(h.pos.x, h.pos.y) - 0.02 - 0.2 * t
		h.up = Vector3.UP
		h.effort = 1.0
		h.swim_phase += delta * 4.0
		if f.timer >= FEED_TIME:
			h.vanish()
			f.target = null
	if f.timer >= FEED_TIME:
		f.mode = Mode.DEEP
		f.timer = FED_DEEP


# --- Drawing -------------------------------------------------------------------

func _process(_delta: float) -> void:
	if sea == null:
		return
	var poses := PackedVector4Array()
	var looks := PackedVector4Array()
	for k in 4:
		if k < fish.size():
			var f := fish[k]
			poses.append(Vector4(f.pos.x, f.pos.y, f.heading, LENGTH))
			looks.append(Vector4(f.shown, clampf(f.speed / CHARGE_SPEED, 0.0, 1.0), f.beat, 0.0))
			var at := f.pos - f.forward() * LENGTH * 0.05
			f.fin.visible = f.shown > 0.02
			f.fin.transform = Transform3D(Basis(Vector3.UP, f.heading).scaled(Vector3(1.0, f.shown, 1.0)),
					Vector3(at.x, sea.surface_at(at.x, at.y) - 0.012, at.y))
		else:
			poses.append(Vector4.ZERO)
			looks.append(Vector4.ZERO)
	if sea.water_material != null:
		sea.water_material.set_shader_parameter("fish_pose", poses)
		sea.water_material.set_shader_parameter("fish_look", looks)


## A dorsal fin: a swept-back blade, about 6 cm tall.
static func _fin_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_front := Vector3(0.0, 0.0, -0.05)
	var base_back := Vector3(0.0, 0.0, 0.06)
	var tip := Vector3(0.0, 0.07, 0.05)
	var curve := Vector3(0.0, 0.045, -0.005)
	for tri: Array in [[base_front, curve, base_back], [curve, tip, base_back]]:
		for v: Vector3 in tri:
			st.set_normal(Vector3.RIGHT)
			st.add_vertex(v)
	return st.commit()
