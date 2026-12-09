class_name DeepSea
extends SubViewportContainer
## The last scene of the night: a hatchling swimming away into open water, seen
## from under the surface in the morning light, until it is lost in the blue.
## It has its own small 3D world in a SubViewport, so it can be shown over the
## night beach without touching it. Sizes are in metres with the hatchling drawn
## ten times life size, so the water looks as big as it is to it.

const DEEP_WATER := preload("res://shaders/deep_water.gdshader")
const LIGHT_SHAFT := preload("res://shaders/light_shaft.gdshader")
const SURFACE_BELOW := preload("res://shaders/surface_below.gdshader")

const TURTLE_SCALE := 10.0
const TURTLE_START := Vector3(0.35, -0.35, -2.4)
const SWIM_SPEED := 0.95
const SINK_SPEED := 0.22
const CAMERA_DRIFT := 0.3
const SURFACE_Y := 4.5
const SHAFTS := 10
## Specks drifting in the water (marine snow), in a box that moves with the camera.
const SNOW_COUNT := 240
const SNOW_BOX := Vector3(16.0, 10.0, 22.0)

var _viewport: SubViewport
var _camera: Camera3D
var _turtle: TurtleModel
var _shafts: Array[MeshInstance3D] = []
var _snow: MultiMesh
var _snow_at := PackedVector3Array()
var _time := 0.0
var _swim := 0.0


func _ready() -> void:
	stretch = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Starts the scene from the beginning and shows it.
func start() -> void:
	if _viewport == null:
		_build()
	_time = 0.0
	_swim = 0.0
	_camera.position = Vector3.ZERO
	visible = true
	_update(0.0)


func _process(delta: float) -> void:
	if visible and _viewport != null:
		_update(delta)


func _update(delta: float) -> void:
	_time += delta
	# The hatchling swims away and a little down, weaving slightly.
	var t := _time
	var at := TURTLE_START + Vector3(sin(t * 0.45) * 0.35, -SINK_SPEED * t, -SWIM_SPEED * t)
	var velocity := Vector3(cos(t * 0.45) * 0.16, -SINK_SPEED, -SWIM_SPEED)
	_turtle.transform = Transform3D(Basis.looking_at(velocity, Vector3.UP) * Basis.from_scale(Vector3.ONE * TURTLE_SCALE), at)
	_swim += delta * 1.3
	_turtle.animate(TurtleModel.Mode.SWIM, 0.0, 1.0, _swim)
	# The camera drifts after it, aimed a little below it so the hatchling sits
	# in the upper half of the frame, above the words.
	_camera.position = Vector3(0.0, -0.05 * t, -CAMERA_DRIFT * t)
	var look := _camera.position.lerp(at, 0.85) + Vector3(0.0, -0.3, 0.0)
	_camera.look_at(look, Vector3.UP)
	for shaft in _shafts:
		var to_camera := _camera.position - shaft.position
		shaft.rotation.y = atan2(to_camera.x, to_camera.z)
	var transforms := PackedFloat32Array()
	transforms.resize(SNOW_COUNT * 12)
	var half := SNOW_BOX * 0.5
	for i in SNOW_COUNT:
		var p := _snow_at[i] + Vector3(sin(_time * 0.3 + i) * 0.02, -0.06, 0.0) * delta
		_snow_at[i] = p
		var rel := p - _camera.position
		rel = Vector3(wrapf(rel.x, -half.x, half.x), wrapf(rel.y, -half.y, half.y), wrapf(rel.z, -SNOW_BOX.z, 2.0))
		var q := _camera.position + rel
		var o := i * 12
		transforms[o] = 1.0
		transforms[o + 3] = q.x
		transforms[o + 5] = 1.0
		transforms[o + 7] = q.y
		transforms[o + 10] = 1.0
		transforms[o + 11] = q.z
	_snow.buffer = transforms


func _build() -> void:
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	add_child(_viewport)
	var world := Node3D.new()
	_viewport.add_child(world)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = DEEP_WATER
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.3, 0.55, 0.7)
	environment.ambient_light_energy = 0.9
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.03, 0.2, 0.34)
	environment.fog_density = 0.07
	environment.fog_sky_affect = 0.0
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	world.add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.75, 0.92, 1.0)
	sun.light_energy = 1.3
	sun.rotation_degrees = Vector3(-72.0, 15.0, 0.0)
	world.add_child(sun)

	_camera = Camera3D.new()
	_camera.fov = 62.0
	_camera.far = 120.0
	world.add_child(_camera)
	_camera.make_current()

	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(240.0, 240.0)
	surface.mesh = plane
	var surface_material := ShaderMaterial.new()
	surface_material.shader = SURFACE_BELOW
	surface.material_override = surface_material
	surface.position = Vector3(0.0, SURFACE_Y, -40.0)
	world.add_child(surface)

	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for k in SHAFTS:
		var shaft := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(rng.randf_range(1.2, 3.0), 26.0)
		# Hang from the surface.
		quad.center_offset = Vector3(0.0, -13.0, 0.0)
		shaft.mesh = quad
		var material := ShaderMaterial.new()
		material.shader = LIGHT_SHAFT
		material.set_shader_parameter("strength", rng.randf_range(0.12, 0.3))
		material.set_shader_parameter("seed", float(k))
		shaft.material_override = material
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.position = Vector3(rng.randf_range(-14.0, 14.0), SURFACE_Y, rng.randf_range(-36.0, -4.0))
		world.add_child(shaft)
		_shafts.append(shaft)

	_turtle = TurtleModel.new()
	world.add_child(_turtle)

	_snow = MultiMesh.new()
	_snow.transform_format = MultiMesh.TRANSFORM_3D
	var speck := QuadMesh.new()
	speck.size = Vector2(0.06, 0.06)
	_snow.mesh = speck
	_snow.instance_count = SNOW_COUNT
	var dot := GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	dot.gradient = Gradient.new()
	dot.gradient.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	dot.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var snow_material := StandardMaterial3D.new()
	snow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	snow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	snow_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	snow_material.albedo_color = Color(0.8, 0.95, 1.0, 0.5)
	snow_material.albedo_texture = dot
	# Specks right in front of the lens would be big blurred squares: fade them.
	snow_material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	snow_material.distance_fade_min_distance = 0.4
	snow_material.distance_fade_max_distance = 1.6
	var snow_node := MultiMeshInstance3D.new()
	snow_node.multimesh = _snow
	snow_node.material_override = snow_material
	snow_node.custom_aabb = AABB(Vector3(-60.0, -40.0, -80.0), Vector3(120.0, 80.0, 120.0))
	world.add_child(snow_node)
	_snow_at.resize(SNOW_COUNT)
	for i in SNOW_COUNT:
		_snow_at[i] = Vector3(rng.randf_range(-0.5, 0.5) * SNOW_BOX.x, rng.randf_range(-0.5, 0.5) * SNOW_BOX.y,
				rng.randf_range(-SNOW_BOX.z, 2.0))
