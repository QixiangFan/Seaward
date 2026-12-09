class_name Night
extends Node
## The night's clock. It starts when the player's hatchling leaves the nest. The
## sky begins to pale at DAWN_START and the sun is up at SUNRISE; on the way the
## sand warms (crawling tires a hatchling faster) and the gulls come. At sunrise
## every hatchling still on the beach is lost. The clutch advances the clock, so a
## time-lapse brings the dawn on faster too.

const DAWN_START := 60.0
const SUNRISE := 180.0
## How much more stamina crawling costs at sunrise than in the cool of the night.
const SUNRISE_HEAT := 1.9
## Hatchlings steer by the brightest horizon; as the sky over the sea pales it
## outshines the lights on land more and more.
const DAWN_SEA_BOOST := 2.0

## Set by the game; without them (in tests) the clock still runs.
var environment: Environment
var sky_material: ShaderMaterial
var light: DirectionalLight3D
var lights: ShoreLights

## Seconds since the player's hatchling left the nest.
var time := 0.0
## Stretches (or shortens) the night: the difficulty sets it.
var length_scale := 1.0

var _base := {}


func advance(delta: float) -> void:
	time += delta
	if lights != null:
		lights.sea_boost = 1.0 + DAWN_SEA_BOOST * dawn()


## How far the dawn has come: 0 until DAWN_START, 1 at sunrise.
func dawn() -> float:
	return clampf((time - dawn_start()) / (sunrise() - dawn_start()), 0.0, 1.0)


## How much of the night has gone (1 at sunrise), for the countdown.
func progress() -> float:
	return clampf(time / sunrise(), 0.0, 1.0)


## Multiplies the stamina a crawling hatchling spends.
func heat() -> float:
	return lerpf(1.0, SUNRISE_HEAT, pow(dawn(), 1.5))


func has_begun_dawn() -> bool:
	return time >= dawn_start()


func has_risen() -> bool:
	return time >= sunrise()


## When the sky begins to pale, and when the sun is up, tonight (s).
func dawn_start() -> float:
	return DAWN_START * length_scale


func sunrise() -> float:
	return SUNRISE * length_scale


func _process(_delta: float) -> void:
	if environment == null or light == null:
		return
	if _base.is_empty():
		_base = {
			"ambient": environment.ambient_light_color,
			"ambient_energy": environment.ambient_light_energy,
			"fog": environment.fog_light_color,
			"light": light.light_color,
			"light_energy": light.light_energy,
		}
	var d := smoothstep(0.0, 1.0, dawn())
	environment.ambient_light_color = (_base["ambient"] as Color).lerp(Color(0.6, 0.58, 0.66), d)
	environment.ambient_light_energy = lerpf(_base["ambient_energy"], 0.8, d)
	environment.fog_light_color = (_base["fog"] as Color).lerp(Color(0.4, 0.4, 0.5), d)
	light.light_color = (_base["light"] as Color).lerp(Color(1.0, 0.82, 0.7), d)
	light.light_energy = lerpf(_base["light_energy"], 0.85, d)
	if sky_material != null:
		sky_material.set_shader_parameter("dawn", d)
