@tool
class_name Sea
extends Node3D
## The sea and its waves. One clock drives the visible swell, the water running up
## and down the beach, the wet-sand look and the surf sound, so they stay in step.
##
## Each wave cycle lasts [constant PERIOD] seconds. The swell breaks at
## [constant BREAK_PHASE] of the cycle; the broken wave then runs up the beach
## (the water level rises) until [constant RUNUP_END] and drains back by
## [constant BACKWASH_END].
##
## For a swimming hatchling the surf zone, between the break line and the beach,
## is where the work is. The breaking wave knocks over anything near the break
## line that is not diving under it; the broken wave then pushes everything
## towards the beach, and the backwash carries it out again. Past the break line
## ([method safe_line]) it has made it to sea.

const PERIOD := 8.0
const BREAK_PHASE := 0.3
const RUNUP_END := 0.45
const BACKWASH_END := 0.95
const BASE_LEVEL := -0.02
const RUNUP := 0.2
const BREAK_Z := -33.0
const SHORE_Z := -26.0
## A swimmer this far seaward of the break line is clear of the surf.
const PAST_BREAK := 3.0
## While the phase is in this window the breaking wave comes down: a swimmer in
## its way is knocked over unless it dives under at some moment in the window.
const HIT_START := 0.28
const HIT_END := 0.33
## The hit reaches this far seaward of the break line, and landward it fades
## out over HIT_AHEAD metres.
const HIT_BEHIND := 1.5
const HIT_AHEAD := 5.0
## Speeds (m/s) of the broken wave running in, and of the backwash running out,
## at their strongest, inside the surf zone.
const UPRUSH_FLOW := 0.9
const BACKWASH_FLOW := 0.35

const WATER_SHADER := preload("res://shaders/water.gdshader")

@export var beach: Beach

## Seconds since the sea started.
var time := 0.0
var water_material: ShaderMaterial


func _ready() -> void:
	water_material = ShaderMaterial.new()
	water_material.shader = WATER_SHADER
	water_material.set_shader_parameter("break_phase", BREAK_PHASE)
	water_material.set_shader_parameter("break_z", BREAK_Z)
	water_material.set_shader_parameter("shore_z", SHORE_Z)
	water_material.set_shader_parameter("wave_period", PERIOD)
	_build_water()
	if beach != null:
		var uniforms := beach.heightmap_uniforms()
		for key: String in uniforms:
			water_material.set_shader_parameter(key, uniforms[key])
	_update_uniforms()


func _process(delta: float) -> void:
	if not Engine.is_editor_hint():
		time += delta
	_update_uniforms()


## Position in the current wave cycle, 0–1.
func phase() -> float:
	return fposmod(time, PERIOD) / PERIOD


## How far up the beach the swash is, 0 (low) – 1 (highest run-up), for a phase.
static func swash(p: float) -> float:
	if p < BREAK_PHASE:
		return 0.0
	if p < RUNUP_END:
		var u := (p - BREAK_PHASE) / (RUNUP_END - BREAK_PHASE)
		return 1.0 - (1.0 - u) * (1.0 - u)
	if p < BACKWASH_END:
		return 1.0 - smoothstep(0.0, 1.0, (p - RUNUP_END) / (BACKWASH_END - RUNUP_END))
	return 0.0


## Water surface height over the beach right now.
func level() -> float:
	return BASE_LEVEL + RUNUP * swash(phase())


## The highest the water ever gets; sand below this is firm and damp.
static func max_level() -> float:
	return BASE_LEVEL + RUNUP


## Which wave this is: goes up by one every cycle.
func wave_index() -> int:
	return floori(time / PERIOD)


## Where the swell breaks (z) along the beach at [param x]; it wanders a little.
## Same as break_line() in shaders/waves.gdshaderinc.
static func break_line(x: float) -> float:
	return BREAK_Z + sin(x * 0.07) * 1.5 + sin(x * 0.19 + 1.3) * 0.5


## Past this z, a swimming hatchling has left the surf behind.
static func safe_line(x: float) -> float:
	return break_line(x) - PAST_BREAK


## Height of the swell at (x, z) at phase [param p], as in the water shader:
## each swell rolls in at SWELL_SPEED for the last APPROACH seconds before it
## breaks, growing as it comes, then collapses.
static func swell_at(x: float, z: float, p: float) -> float:
	const APPROACH := 6.0
	const SWELL_SPEED := 6.0
	const SWELL_HEIGHT := 0.45
	const COLLAPSE := 0.07
	var line := break_line(x)
	var since := p - BREAK_PHASE
	var centre: float
	var amp: float
	if since >= 0.0 and since < COLLAPSE:
		var u := since / COLLAPSE
		centre = line + 2.0 * u
		amp = SWELL_HEIGHT * (1.0 - u)
	else:
		var until := fposmod(BREAK_PHASE - p, 1.0) * PERIOD
		if until > APPROACH:
			return 0.0
		centre = line - SWELL_SPEED * until
		amp = SWELL_HEIGHT * pow(1.0 - until / APPROACH, 1.5)
	var d := z - centre
	var width := 1.4 if d > 0.0 else 5.0
	return amp * exp(-d * d / (width * width)) * (1.0 - smoothstep(BREAK_Z + 2.0, SHORE_Z - 2.0, z))


## Small ripples at (x, z) at time [param t], as in the water shader.
static func chop_at(x: float, z: float, t: float) -> float:
	return 0.012 * sin(x * 1.1 + t * 1.6) * sin(z * 0.9 - t * 1.2) \
			+ 0.008 * sin(x * 2.3 - z * 1.7 + t * 2.1)


## Height of the water surface at (x, z) right now, waves included.
func surface_at(x: float, z: float) -> float:
	return level() + swell_at(x, z, phase()) + chop_at(x, z, time)


## Which way is up on the water surface at (x, z).
func surface_normal(x: float, z: float) -> Vector3:
	const E := 0.1
	var h := surface_at(x, z)
	return Vector3(h - surface_at(x + E, z), E, h - surface_at(x, z + E)).normalized()


## True while a breaking wave is coming down (see [constant HIT_START]).
func is_breaking() -> bool:
	var p := phase()
	return p >= HIT_START and p < HIT_END


## How hard the breaking wave hits at (x, z): 1 at the break line, fading towards
## the beach, 0 where it does not reach.
static func hit_strength(x: float, z: float) -> float:
	var from_line := z - break_line(x)
	if from_line < -HIT_BEHIND or from_line > HIT_AHEAD:
		return 0.0
	return 1.0 - 0.6 * smoothstep(0.5, HIT_AHEAD, from_line)


## How fast the water runs at (x, z) (m/s, positive towards the beach): in with
## the broken wave, then out with the backwash. Nothing seaward of the break line.
func flow_at(x: float, z: float) -> float:
	var inside := smoothstep(-1.0, 0.5, z - break_line(x))
	if inside <= 0.0:
		return 0.0
	var p := phase()
	if p >= BREAK_PHASE and p < RUNUP_END:
		return UPRUSH_FLOW * inside * (1.0 - (p - BREAK_PHASE) / (RUNUP_END - BREAK_PHASE))
	if p >= RUNUP_END and p < BACKWASH_END:
		return -BACKWASH_FLOW * inside * sin(PI * (p - RUNUP_END) / (BACKWASH_END - RUNUP_END))
	return 0.0


## Water depth over the sand at (x, z); negative where the sand is dry.
func depth_at(x: float, z: float) -> float:
	return level() - beach.height_at(x, z)


## True while the water is running back down the beach.
func is_backwash() -> bool:
	var p := phase()
	return p > RUNUP_END and p < BACKWASH_END


func _update_uniforms() -> void:
	var p := phase()
	if water_material != null:
		water_material.set_shader_parameter("wave_time", time)
		water_material.set_shader_parameter("wave_phase", p)
		water_material.set_shader_parameter("water_level", level())
	if beach != null and beach.sand_material != null:
		# The sand stays glossy below the highest point this wave reached, then drains.
		var high := swash(minf(p, RUNUP_END)) if p >= BREAK_PHASE else 0.0
		var drain := smoothstep(RUNUP_END, 1.0, p) if p >= BREAK_PHASE else 1.0
		beach.sand_material.set_shader_parameter("cycle_high", BASE_LEVEL + RUNUP * high)
		beach.sand_material.set_shader_parameter("drain", drain)
		beach.sand_material.set_shader_parameter("runup_top", max_level())


## A fine grid over the surf zone, so the drawn waves match the ones hatchlings
## ride (see [method surface_at]); a medium grid further out, where the swell
## builds; and a coarse sheet beyond.
func _build_water() -> void:
	for child in get_children():
		child.free()
	_add_sheet("SurfWater", Rect2(-60.0, -42.0, 120.0, 21.0), Vector2(0.5, 0.25))
	_add_sheet("NearWater", Rect2(-60.0, -90.0, 120.0, 48.0), Vector2(1.0, 0.75))
	_add_sheet("FarWater", Rect2(-600.0, -700.0, 1200.0, 610.0), Vector2(50.0, 50.0))
	# Side sheets so the far sea also reaches the horizon left and right.
	_add_sheet("LeftWater", Rect2(-600.0, -90.0, 540.0, 69.0), Vector2(30.0, 23.0))
	_add_sheet("RightWater", Rect2(60.0, -90.0, 540.0, 69.0), Vector2(30.0, 23.0))


func _add_sheet(sheet_name: String, rect: Rect2, cell: Vector2) -> void:
	var nx := maxi(1, int(round(rect.size.x / cell.x)))
	var nz := maxi(1, int(round(rect.size.y / cell.y)))
	var verts := PackedVector3Array()
	var index := PackedInt32Array()
	for j in nz + 1:
		for i in nx + 1:
			verts.append(Vector3(rect.position.x + rect.size.x * i / nx, 0.0,
					rect.position.y + rect.size.y * j / nz))
	for j in nz:
		for i in nx:
			var k := j * (nx + 1) + i
			index.append_array(PackedInt32Array([k, k + 1, k + nx + 1, k + 1, k + nx + 2, k + nx + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# The shader moves vertices up and down; keep the sheet from being culled.
	mesh.custom_aabb = AABB(Vector3(rect.position.x, -3.0, rect.position.y),
			Vector3(rect.size.x, 6.0, rect.size.y))
	var node := MeshInstance3D.new()
	node.name = sheet_name
	node.mesh = mesh
	node.material_override = water_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
