@tool
class_name ShoreLights
extends Node3D
## Artificial light behind and beside the beach: a hotel beyond the dunes, street
## lamps along the promenade on the dune crest, and a lit boardwalk down to the
## sand on the right.
##
## Hatchlings find the sea by crawling towards the brightest part of the horizon.
## On a natural beach that is the open sky over the water; here the lights can be
## brighter. [method sense] answers "which way looks brightest from here?".

## The glow of the night sky over the sea, seen from the beach, and its direction
## (towards the moon, a little left of straight out to sea).
const SEA_GLOW := 1.0
const SEA_DIR := Vector2(-0.24, -0.97)

## Light sources as hatchlings see them: x, z, height above the beach, brightness.
## Brightness falls off with the square of the distance.
const HOTEL_SOURCES: Array[Vector3] = [Vector3(13.0, 18.0, 8.0), Vector3(19.0, 18.0, 8.0), Vector3(25.0, 18.0, 8.0)]
const PROMENADE_X: Array[float] = [-3.0, 4.0, 11.0, 18.0]
const PROMENADE_Z := 9.6
const PROMENADE_POLE := 4.0
const BOARDWALK_X := 13.6
const BOARDWALK_TOP := 9.6
const BOARDWALK_END := -3.4
const BOARDWALK_LAMP_Z: Array[float] = [6.0, 1.5, -3.0]
const BOARDWALK_POLE := 2.4

const LAMP_COLOR := Color(1.0, 0.9, 0.72)
## Torches and phone lights carried on the beach (see [Visitors]): brightness
## in the middle of the beam, the cosines of the angles off its middle where it
## starts to fade and where it ends, and how much light still spills elsewhere.
const BEAM_POWER := 30.0
const BEAM_INNER := 0.98   # cos 0.2 rad
const BEAM_OUTER := 0.9    # cos 0.45 rad
const BEAM_SPILL := 0.04


## A torch someone on the beach is holding: where (x, z), how high, the way its
## beam points across the sand (unit x, z), how strong it is, and whether it is on.
class Beam:
	var pos := Vector2.ZERO
	var height := 1.0
	var dir := Vector2(0.0, -1.0)
	var power := 1.0
	var on := false
const WINDOW_SHADER := preload("res://shaders/windows.gdshader")
const HALO_SHADER := preload("res://shaders/halo.gdshader")

@export var beach: Beach
## Sky material of the environment, for the glow of the town over the dunes.
@export var sky_material: ShaderMaterial
## Tuned with tools/sim_clutch.gd so that, with the lights on, about half of a
## clutch following instinct alone reaches the sea (with them off, all do).
@export var hotel_brightness := 80.0
@export var promenade_brightness := 20.0
@export var boardwalk_brightness := 24.0
@export var lights_on := true:
	set(value):
		lights_on = value
		_apply_lights_on()

## Multiplies the glow over the sea; it grows as the dawn comes (set by Night).
var sea_boost := 1.0
## Torches on the beach; they shine whether or not the lights on land are on.
var beams: Array[Beam] = []

var _sources: Array[Vector4] = []
var _generated: Node3D
var _window_material: ShaderMaterial
var _glowing: Array[Node3D] = []


func _ready() -> void:
	if beach == null:
		return
	if not beach.is_node_ready():
		await beach.ready
	build()


## Which way looks brightest from [param p] (x, z). Returns the direction as
## (x, y) = (x, z), then how much of the brightness is artificial (0–1), then how
## clear the direction is (0 when lights and sea cancel out, 1 when they agree).
func sense(p: Vector2) -> Vector4:
	var art := Vector2.ZERO
	var art_sum := 0.0
	if lights_on:
		for s in _sources:
			var d := Vector2(s.x - p.x, s.y - p.y)
			var brightness := s.w / (d.length_squared() + s.z * s.z)
			art += d.normalized() * brightness
			art_sum += brightness
	for b in beams:
		if not b.on:
			continue
		var d := b.pos - p
		# Brightest in the beam; a torch pointed elsewhere still spills a little.
		var aim := smoothstep(BEAM_OUTER, BEAM_INNER, (-d).normalized().dot(b.dir))
		var brightness := BEAM_POWER * b.power * lerpf(BEAM_SPILL, 1.0, aim) / (d.length_squared() + b.height * b.height)
		art += d.normalized() * brightness
		art_sum += brightness
	var sea := SEA_GLOW * sea_boost
	var total := art + SEA_DIR.normalized() * sea
	var art_len := art.length()
	return Vector4(total.normalized().x, total.normalized().y,
			art_len / (art_len + sea), total.length() / (art_sum + sea))


func build() -> void:
	_sources.clear()
	for s in HOTEL_SOURCES:
		_sources.append(Vector4(s.x, s.y, s.z, hotel_brightness))
	for x in PROMENADE_X:
		_sources.append(Vector4(x, PROMENADE_Z, PROMENADE_POLE + 1.0, promenade_brightness))
	for z in BOARDWALK_LAMP_Z:
		_sources.append(Vector4(BOARDWALK_X + 0.9, z, BOARDWALK_POLE + 1.0, boardwalk_brightness))

	if is_instance_valid(_generated):
		_generated.free()
	_glowing.clear()
	_generated = Node3D.new()
	_generated.name = "Generated"
	add_child(_generated)
	_build_hotel()
	_build_promenade()
	_build_boardwalk()
	_apply_lights_on()


# --- Visuals -------------------------------------------------------------------

func _build_hotel() -> void:
	_window_material = ShaderMaterial.new()
	_window_material.shader = WINDOW_SHADER
	# Two blocks behind the dune crest; their feet are hidden by the dunes.
	for block in [[Vector3(19.0, 6.5, 20.0), Vector3(15.0, 15.0, 8.0)],
			[Vector3(29.0, 4.5, 17.0), Vector3(8.0, 11.0, 9.0)]]:
		var box := BoxMesh.new()
		box.size = block[1]
		var node := MeshInstance3D.new()
		node.mesh = box
		node.material_override = _window_material
		node.position = block[0]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_generated.add_child(node)
	var glow := OmniLight3D.new()
	glow.name = "HotelGlow"
	glow.position = Vector3(18.0, 9.0, 13.0)
	glow.light_color = Color(1.0, 0.76, 0.5)
	glow.light_energy = 1.1
	glow.omni_range = 48.0
	glow.omni_attenuation = 1.2
	_generated.add_child(glow)
	_glowing.append(glow)


func _build_promenade() -> void:
	for x in PROMENADE_X:
		_lamp(Vector3(x, beach.height_at(x, PROMENADE_Z), PROMENADE_Z), PROMENADE_POLE, 1.6)


func _build_boardwalk() -> void:
	var wood := StandardMaterial3D.new()
	wood.vertex_color_use_as_albedo = true
	wood.roughness = 0.9
	var b := LowPoly.Builder.new()
	var plank := BoxMesh.new()
	var post := BoxMesh.new()
	var z := BOARDWALK_TOP
	while z > BOARDWALK_END:
		var ground := beach.height_at(BOARDWALK_X, z)
		var y := ground + 0.3
		b.add_mesh(plank, Transform3D(Basis.from_scale(Vector3(1.4, 0.05, 0.22)),
				Vector3(BOARDWALK_X, y, z)), Color(0.36, 0.3, 0.24))
		if fmod(absf(z - BOARDWALK_TOP), 1.5) < 0.2:
			for side in [-0.65, 0.65]:
				b.add_mesh(post, Transform3D(Basis.from_scale(Vector3(0.08, 0.4, 0.08)),
						Vector3(BOARDWALK_X + side, ground + 0.12, z)), Color(0.28, 0.23, 0.19))
		z -= 0.26
	var walk := MeshInstance3D.new()
	walk.mesh = b.commit()
	walk.material_override = wood
	_generated.add_child(walk)
	for lamp_z in BOARDWALK_LAMP_Z:
		var x := BOARDWALK_X + 0.9
		_lamp(Vector3(x, beach.height_at(x, lamp_z), lamp_z), BOARDWALK_POLE, 1.1)
	var glow := OmniLight3D.new()
	glow.name = "BoardwalkGlow"
	glow.position = Vector3(BOARDWALK_X + 0.5, beach.height_at(BOARDWALK_X, 1.5) + 2.0, 1.5)
	glow.light_color = LAMP_COLOR
	glow.light_energy = 1.4
	glow.omni_range = 11.0
	glow.omni_attenuation = 1.4
	_generated.add_child(glow)
	_glowing.append(glow)


## A lamp post with its head at [param pole] metres above [param foot].
func _lamp(foot: Vector3, pole: float, halo_size: float) -> void:
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.roughness = 0.6
	var b := LowPoly.Builder.new()
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 6
	cylinder.rings = 1
	b.add_mesh(cylinder, Transform3D(Basis.from_scale(Vector3(0.07, pole * 0.5, 0.07)),
			Vector3(0.0, pole * 0.5, 0.0)), Color(0.16, 0.17, 0.19))
	b.add_mesh(BoxMesh.new(), Transform3D(Basis.from_scale(Vector3(0.32, 0.1, 0.22)),
			Vector3(0.0, pole + 0.02, 0.0)), Color(0.16, 0.17, 0.19))
	var post := MeshInstance3D.new()
	post.mesh = b.commit()
	post.material_override = metal
	post.position = foot
	_generated.add_child(post)

	var bulb_material := StandardMaterial3D.new()
	bulb_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_material.albedo_color = LAMP_COLOR * 1.6
	var bulb := MeshInstance3D.new()
	bulb.mesh = LowPoly.ellipsoid(Vector3(0.2, 0.06, 0.14), Color.WHITE, 6, 2)
	bulb.material_override = bulb_material
	bulb.position = foot + Vector3(0.0, pole - 0.04, 0.0)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_generated.add_child(bulb)
	_glowing.append(bulb)

	var halo := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * halo_size
	halo.mesh = quad
	var halo_material := ShaderMaterial.new()
	halo_material.shader = HALO_SHADER
	halo_material.set_shader_parameter("color", LAMP_COLOR)
	halo.material_override = halo_material
	halo.position = foot + Vector3(0.0, pole - 0.1, 0.0)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_generated.add_child(halo)
	_glowing.append(halo)


func _apply_lights_on() -> void:
	if _window_material != null:
		_window_material.set_shader_parameter("lit", 1.0 if lights_on else 0.0)
	for node in _glowing:
		node.visible = lights_on
	if sky_material != null:
		var toward := Vector3(19.0, 0.0, 18.0).normalized()
		sky_material.set_shader_parameter("town_dir", toward)
		sky_material.set_shader_parameter("town_glow", 1.0 if lights_on else 0.0)
