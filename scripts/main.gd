extends Node3D
## Stage 0 toolchain check: a static night beach seen from hatchling height.
## Replaced by the real level in stage 1.

## Direction from the beach towards the moon, low over the sea (the sea lies towards -Z).
const MOON_DIRECTION := Vector3(0.35, 0.3, -1.0)
const LOOK_TARGET := Vector3(0.0, 0.0, -30.0)

@onready var _moon: DirectionalLight3D = $Moon
@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	# A directional light shines along its -Z axis, so aim it from the moon at the beach.
	_moon.look_at_from_position(MOON_DIRECTION.normalized() * 10.0, Vector3.ZERO, Vector3.UP)
	_camera.look_at(LOOK_TARGET, Vector3.UP)
