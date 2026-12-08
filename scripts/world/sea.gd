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

const PERIOD := 8.0
const BREAK_PHASE := 0.3
const RUNUP_END := 0.45
const BACKWASH_END := 0.95
const BASE_LEVEL := -0.02
const RUNUP := 0.2
const BREAK_Z := -33.0
const SHORE_Z := -26.0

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


## A fine grid near the shore (for the breaking swell) and a coarse sheet beyond.
func _build_water() -> void:
	for child in get_children():
		child.free()
	_add_sheet("NearWater", Rect2(-60.0, -90.0, 120.0, 69.0), Vector2(1.0, 0.75))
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
