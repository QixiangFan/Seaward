class_name TurtleControllers
extends RefCounted
## Things that steer a [Turtle]: the player's keys, or a simple autopilot used by
## automated checks (and later by the hatchling's brothers and sisters).


## Reads the input actions set up by [InputSetup].
class Player:
	extends RefCounted

	var turtle: Turtle

	func _init(p_turtle: Turtle) -> void:
		turtle = p_turtle

	func update(_delta: float) -> void:
		turtle.throttle = Input.get_action_strength(&"crawl")
		turtle.steer = Input.get_action_strength(&"turn_right") - Input.get_action_strength(&"turn_left")
		turtle.sprint = Input.is_action_pressed(&"sprint")


## Heads for the sea, steering round driftwood and rocks, and sprints while it has
## breath to spare.
class Autopilot:
	extends RefCounted

	var turtle: Turtle
	var beach: Beach
	var goal := Vector2(0.0, -1.0)

	func _init(p_turtle: Turtle, p_beach: Beach) -> void:
		turtle = p_turtle
		beach = p_beach

	func update(_delta: float) -> void:
		var forward := turtle.forward_2d()
		var ahead := turtle.pos + forward * 0.4
		var wanted := goal + beach.avoidance(ahead, 0.45) * 1.6 + beach.avoidance(turtle.pos, 0.2)
		if wanted.length_squared() < 1e-6:
			wanted = goal
		var target_heading := atan2(-wanted.x, -wanted.y)
		var error := wrapf(target_heading - turtle.heading, -PI, PI)
		turtle.steer = clampf(-error * 2.5, -1.0, 1.0)
		turtle.throttle = 1.0
		turtle.sprint = turtle.stamina > 0.6
