class_name InputSetup
extends RefCounted
## Creates the game's input actions in code (keyboard and gamepad), which keeps
## project.godot readable.

const ACTIONS := {
	&"crawl": [KEY_W, KEY_UP],
	&"turn_left": [KEY_A, KEY_LEFT],
	&"turn_right": [KEY_D, KEY_RIGHT],
	&"sprint": [KEY_SHIFT],
	&"pause": [KEY_ESCAPE, KEY_P],
	&"confirm": [KEY_SPACE, KEY_ENTER],
}


static func ensure_actions() -> void:
	if InputMap.has_action(&"crawl"):
		return  # already set up (the scene was reloaded)
	for action: StringName in ACTIONS:
		InputMap.add_action(action, 0.2)
		for keycode: Key in ACTIONS[action]:
			var key := InputEventKey.new()
			key.physical_keycode = keycode
			InputMap.action_add_event(action, key)
	_add_axis(&"crawl", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis(&"turn_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis(&"turn_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis(&"sprint", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_button(&"crawl", JOY_BUTTON_A)
	_add_button(&"pause", JOY_BUTTON_START)
	_add_button(&"confirm", JOY_BUTTON_A)


static func _add_axis(action: StringName, axis: JoyAxis, direction: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = direction
	InputMap.action_add_event(action, motion)


static func _add_button(action: StringName, button: JoyButton) -> void:
	var press := InputEventJoypadButton.new()
	press.button_index = button
	InputMap.action_add_event(action, press)
