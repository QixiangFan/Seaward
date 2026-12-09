class_name Hud
extends CanvasLayer
## Everything drawn over the 3D view: the title and its menu, settings, the
## choice of protections for protector mode, hints, stamina, the instinct dial,
## the clutch counter, the time left until sunrise, the card shown when a
## hatchling is lost, the pause menu, and the ending: the night's numbers, the
## deep sea, and four things anyone can do. Text uses translation keys from
## i18n/strings.csv.

## Begin the night on the title screen.
signal start_requested
## Another night on the same beach with these protections.
signal protect_requested(lights_off: bool, flat: bool, clean: bool, careful: bool)
## A new night on a new beach.
signal new_night_requested
## This night again from the start (pause menu).
signal restart_requested
signal title_requested
signal resume_requested
signal continue_requested
## The ending has moved on to the deep sea; the beach is no longer seen.
signal deep_sea_started

const TEXT := Color(0.93, 0.95, 1.0)
const DIM := Color(0.78, 0.83, 0.94, 0.82)
const PANEL := Color(0.02, 0.04, 0.09, 0.66)
const STAMINA_OK := Color(0.62, 0.88, 0.78)
const STAMINA_LOW := Color(0.98, 0.55, 0.42)
## Instinct colours: the moonlit sea, and artificial light. A fish coming for
## the player glows like the plankton it stirs up.
const MOONLIGHT := Color(0.72, 0.84, 1.0)
const LAMPLIGHT := Color(1.0, 0.62, 0.3)
const FISH_GLOW := Color(0.35, 0.95, 0.85)
## The countdown bar fills from night blue to sunrise orange.
const NIGHT_BLUE := Color(0.45, 0.55, 0.85)
const SUNRISE := Color(1.0, 0.66, 0.38)
## A soft tick on every button, and a chime as a lost card appears.
const CLICK := preload("res://audio/click.res")
const CHIME_CARD := preload("res://audio/chime_card.res")
## How each cause is listed on the end panel.
const CAUSE_KEYS := {
	Hatchling.Cause.LIGHTS: "END_CAUSE_LIGHTS",
	Hatchling.Cause.CRAB: "END_CAUSE_CRAB",
	Hatchling.Cause.BIRD: "END_CAUSE_BIRD",
	Hatchling.Cause.TRAPPED: "END_CAUSE_TRAPPED",
	Hatchling.Cause.TANGLED: "END_CAUSE_TANGLED",
	Hatchling.Cause.SUN: "END_CAUSE_SUN",
	Hatchling.Cause.FISH: "END_CAUSE_FISH",
	Hatchling.Cause.TRAMPLED: "END_CAUSE_TRAMPLED",
}
## The four things anyone can do: title, what to do.
const ACTIONS := [
	["ACTION_LIGHTS_TITLE", "ACTION_LIGHTS"],
	["ACTION_HOLES_TITLE", "ACTION_HOLES"],
	["ACTION_LITTER_TITLE", "ACTION_LITTER"],
	["ACTION_HANDS_TITLE", "ACTION_HANDS"],
]
## What each of them means on the beach in protector mode.
const PROTECT_SUBS := ["PROTECT_LIGHTS", "PROTECT_HOLES", "PROTECT_LITTER", "PROTECT_HANDS"]
const BOLD := preload("res://fonts/NotoSansSC-Bold.subset.otf")
const EDGE_GLOW := preload("res://shaders/edge_glow.gdshader")

var _ui_sound: AudioStreamPlayer
var _title: VBoxContainer
var _menu: VBoxContainer
var _begin_button: Button
var _title_protect_button: Button
var _difficulty_buttons: Array[Button] = []
var _settings: PanelContainer
var _volume: HSlider
var _volume_label: Label
var _language_buttons: Array[Button] = []
var _fullscreen: CheckButton
var _protect: PanelContainer
var _protect_boxes: Array[CheckBox] = []
var _protect_start: Button
## What to show again when the settings or protections panel closes.
var _back_to: Control
var _back_focus: Control
var _end_compare: Label
var _hint: PanelContainer
var _hint_label: Label
var _controls: Label
var _counts: Label
var _stamina_box: VBoxContainer
var _stamina_label: Label
var _stamina_bar: StaminaBar
var _dial_box: VBoxContainer
var _dial: InstinctDial
var _dawn_box: VBoxContainer
var _dawn_bar: DawnBar
var _edge: ColorRect
var _threat: ColorRect
var _fade: ColorRect
var _card: PanelContainer
var _card_title: Label
var _card_text: Label
var _card_button: Button
var _end: PanelContainer
var _end_heading: Label
var _end_clutch: Label
var _end_lost: Label
var _end_you: Label
var _end_button: Button
var _deep: DeepSea
var _deep_box: VBoxContainer
var _deep_lines: Array[Label] = []
var _deep_button: Button
var _actions: PanelContainer
var _actions_button: Button
var _reached := 0
var _pause: PanelContainer
var _resume_button: Button
var _clock := 0.0
var _hint_left := 0.0
var _hint_shown_at := 0.0


## A rounded bar that turns warm when the hatchling is out of breath.
class StaminaBar:
	extends Control

	var value := 1.0
	var tired := false

	func _draw() -> void:
		var radius := int(size.y * 0.5)
		draw_style_box(Hud.rounded(Color(1, 1, 1, 0.14), radius), Rect2(Vector2.ZERO, size))
		if value > 0.01:
			var fill := Hud.STAMINA_LOW if tired or value < 0.25 else Hud.STAMINA_OK
			draw_style_box(Hud.rounded(fill, radius), Rect2(Vector2.ZERO, Vector2(maxf(size.y, size.x * value), size.y)))


## How much of the night has gone; it warms in colour as the sky pales.
class DawnBar:
	extends Control

	var value := 0.0
	var dawn := 0.0

	func _draw() -> void:
		var radius := int(size.y * 0.5)
		draw_style_box(Hud.rounded(Color(1, 1, 1, 0.12), radius), Rect2(Vector2.ZERO, size))
		if value > 0.01:
			var fill := Hud.NIGHT_BLUE.lerp(Hud.SUNRISE, dawn)
			draw_style_box(Hud.rounded(fill, radius), Rect2(Vector2.ZERO, Vector2(maxf(size.y, size.x * value), size.y)))
		# The sun, waiting at the end of the bar.
		draw_circle(Vector2(size.x + 9.0, size.y * 0.5), 4.0, Color(Hud.SUNRISE, 0.4 + 0.6 * dawn))


## Where instinct pulls the hatchling, relative to where it faces (top = ahead).
## The dot is pale like moonlight when the pull comes from the sea and turns
## orange when artificial light is doing the pulling.
class InstinctDial:
	extends Control

	var angle := 0.0       # radians, positive to the right
	var clarity := 1.0
	var artificial := 0.0

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 8.0
		draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.22), 2.0, true)
		# Which way the hatchling faces.
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r - 7), c + Vector2(-5, -r + 2),
				c + Vector2(5, -r + 2)]), Color(1, 1, 1, 0.55))
		var color := Hud.MOONLIGHT.lerp(Hud.LAMPLIGHT, smoothstep(0.3, 0.48, artificial))
		var tip := c + Vector2(sin(angle), -cos(angle)) * r
		var strength := clampf(0.35 + clarity, 0.35, 1.0)
		draw_line(c, tip, Color(color, 0.5 * strength), 2.0, true)
		draw_circle(tip, 11.0, Color(color, 0.18 * strength))
		draw_circle(tip, 5.0 + 2.0 * clarity, Color(color, strength))
		draw_circle(c, 3.0, Color(1, 1, 1, 0.5))


static func rounded(color: Color, radius: int, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(1)
	return box


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)
	_ui_sound = AudioStreamPlayer.new()
	_ui_sound.bus = SoundScape.UI_BUS
	add_child(_ui_sound)

	# Glow at the screen edge on the side the lights are pulling from.
	_edge = ColorRect.new()
	_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge_material := ShaderMaterial.new()
	edge_material.shader = EDGE_GLOW
	_edge.material = edge_material
	root.add_child(_edge)
	# The same glow, in the fish's colour, on the side a fish is coming from.
	_threat = ColorRect.new()
	_threat.set_anchors_preset(Control.PRESET_FULL_RECT)
	_threat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var threat_material := ShaderMaterial.new()
	threat_material.shader = EDGE_GLOW
	threat_material.set_shader_parameter("color", FISH_GLOW)
	_threat.material = threat_material
	root.add_child(_threat)

	_title = VBoxContainer.new()
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.position.y = 126.0
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.alignment = BoxContainer.ALIGNMENT_CENTER
	_title.add_theme_constant_override("separation", 6)
	root.add_child(_title)
	var game_name := _label("Seaward", 88, TEXT, true)
	game_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title.add_child(game_name)
	_title.add_child(_label("SUBTITLE", 26, DIM))
	_title.add_child(_spacer(44.0))
	_menu = VBoxContainer.new()
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_theme_constant_override("separation", 12)
	_title.add_child(_menu)
	_begin_button = _button("BEGIN", start_requested.emit)
	_menu.add_child(_begin_button)
	_title_protect_button = _button("PROTECT_BEACH", _open_protect.bind(null))
	_menu.add_child(_title_protect_button)
	_menu.add_child(_button("SETTINGS", _open_settings.bind(null)))
	_menu.add_child(_spacer(10.0))
	var difficulty_row := HBoxContainer.new()
	difficulty_row.alignment = BoxContainer.ALIGNMENT_CENTER
	difficulty_row.add_theme_constant_override("separation", 8)
	var difficulty_label := _label("DIFFICULTY", 16, DIM)
	difficulty_label.custom_minimum_size.x = 64.0
	difficulty_row.add_child(difficulty_label)
	var difficulty_group := ButtonGroup.new()
	for level in Difficulty.Level.size():
		var choice := _button(Difficulty.NAMES[level], _choose_difficulty.bind(level))
		choice.custom_minimum_size = Vector2(96.0, 40.0)
		choice.toggle_mode = true
		choice.button_group = difficulty_group
		difficulty_row.add_child(choice)
		_difficulty_buttons.append(choice)
	_menu.add_child(difficulty_row)
	var difficulty_note := _wrapped("DIFFICULTY_NOTE", 14, DIM, 480.0)
	_menu.add_child(difficulty_note)

	_counts = _label("", 16, DIM)
	_counts.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_counts.position = Vector2(28.0, 22.0)
	root.add_child(_counts)

	_dawn_box = VBoxContainer.new()
	_dawn_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_dawn_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dawn_box.position += Vector2(-46.0, 20.0)
	_dawn_box.add_theme_constant_override("separation", 6)
	var dawn_label := _label("SUNRISE", 15, DIM)
	dawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dawn_box.add_child(dawn_label)
	_dawn_bar = DawnBar.new()
	_dawn_bar.custom_minimum_size = Vector2(170.0, 6.0)
	_dawn_box.add_child(_dawn_bar)
	root.add_child(_dawn_box)

	_hint = _panel()
	# Low on the screen, so it never hides the moon the player steers by.
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position.y -= 150.0
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label = _label("", 19, TEXT)
	_hint.add_child(_hint_label)
	_hint.modulate.a = 0.0
	root.add_child(_hint)

	_controls = _label("CONTROLS_HINT", 15, DIM)
	_controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_controls.position += Vector2(28.0, -44.0)
	root.add_child(_controls)

	_stamina_box = VBoxContainer.new()
	_stamina_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_stamina_box.position.y -= 70.0
	_stamina_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_stamina_box.add_theme_constant_override("separation", 8)
	_stamina_label = _label("STAMINA", 15, DIM)
	_stamina_box.add_child(_stamina_label)
	_stamina_bar = StaminaBar.new()
	_stamina_bar.custom_minimum_size = Vector2(260.0, 8.0)
	_stamina_box.add_child(_stamina_bar)
	root.add_child(_stamina_box)

	_dial_box = VBoxContainer.new()
	_dial_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_dial_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dial_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dial_box.position += Vector2(-40.0, -30.0)
	_dial_box.add_theme_constant_override("separation", 2)
	_dial = InstinctDial.new()
	_dial.custom_minimum_size = Vector2(96.0, 96.0)
	_dial_box.add_child(_dial)
	_dial_box.add_child(_label("INSTINCT", 15, DIM))
	root.add_child(_dial_box)

	_deep = DeepSea.new()
	root.add_child(_deep)
	_build_deep_text(root)
	_build_actions(root)

	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0.0, 0.0, 0.02)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	root.add_child(_fade)

	_card = _panel(36)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var card_box := VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 14)
	_card.add_child(card_box)
	_card_title = _label("", 34, TEXT, true)
	card_box.add_child(_card_title)
	_card_text = _wrapped("", 17, DIM, 560.0)
	card_box.add_child(_card_text)
	card_box.add_child(_spacer(6))
	_card_button = _button("", continue_requested.emit)
	_card_button.custom_minimum_size.x = 300.0
	card_box.add_child(_card_button)
	root.add_child(_card)

	_end = _panel(36)
	_end.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_end.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end.grow_vertical = Control.GROW_DIRECTION_BOTH
	var end_box := VBoxContainer.new()
	end_box.add_theme_constant_override("separation", 10)
	_end.add_child(end_box)
	_end_heading = _label("", 36, TEXT, true)
	end_box.add_child(_end_heading)
	_end_clutch = _label("", 20, TEXT)
	end_box.add_child(_end_clutch)
	_end_lost = _wrapped("", 18, LAMPLIGHT, 640.0)
	end_box.add_child(_end_lost)
	_end_compare = _wrapped("", 18, MOONLIGHT, 640.0)
	end_box.add_child(_end_compare)
	_end_you = _label("", 17, DIM)
	end_box.add_child(_end_you)
	end_box.add_child(_spacer(6))
	end_box.add_child(_wrapped("FACT_ONE_IN_THOUSAND", 16, DIM, 600.0))
	end_box.add_child(_spacer(8))
	_end_button = _button("CONTINUE", _on_end_continue)
	end_box.add_child(_end_button)
	root.add_child(_end)

	_pause = _panel(32)
	_pause.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pause.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause.grow_vertical = Control.GROW_DIRECTION_BOTH
	var pause_box := VBoxContainer.new()
	pause_box.add_theme_constant_override("separation", 12)
	_pause.add_child(pause_box)
	pause_box.add_child(_label("PAUSED", 34, TEXT, true))
	pause_box.add_child(_spacer(4))
	_resume_button = _button("RESUME", resume_requested.emit)
	pause_box.add_child(_resume_button)
	pause_box.add_child(_button("SETTINGS", _open_settings.bind(_pause)))
	pause_box.add_child(_button("RESTART", restart_requested.emit))
	pause_box.add_child(_button("TITLE_SCREEN", title_requested.emit))
	root.add_child(_pause)
	_build_settings(root)
	_build_protect(root)

	_title.visible = false
	_counts.visible = false
	_dawn_box.visible = false
	show_play_ui(false)
	_card.visible = false
	_end.visible = false
	_pause.visible = false
	_settings.visible = false
	_protect.visible = false
	_deep_box.visible = false
	_actions.visible = false


## The lines over the deep sea, and the button to go on.
func _build_deep_text(root: Control) -> void:
	# Low on the screen, over the dark water below the swimming hatchling.
	_deep_box = VBoxContainer.new()
	_deep_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_deep_box.position.y -= 56.0
	_deep_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_deep_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_deep_box.add_theme_constant_override("separation", 18)
	root.add_child(_deep_box)
	_deep_lines.append(_wrapped("", 28, TEXT, 820.0))
	_deep_lines.append(_wrapped("", 22, TEXT, 760.0))
	_deep_lines.append(_wrapped("", 30, TEXT, 760.0))
	_deep_lines[2].add_theme_font_override("font", BOLD)
	for line in _deep_lines:
		_deep_box.add_child(line)
	_deep_box.add_child(_spacer(24))
	_deep_button = _button("CONTINUE", _on_deep_continue)
	_deep_box.add_child(_deep_button)


## Four things anyone can do, numbered, and the way back to the beach.
func _build_actions(root: Control) -> void:
	_actions = _panel(40)
	_actions.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_actions.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_actions.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_actions.add_child(box)
	box.add_child(_label("ACTIONS_TITLE", 32, TEXT, true))
	box.add_child(_spacer(2))
	for k in ACTIONS.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var number := _label(str(k + 1), 34, MOONLIGHT, true)
		number.custom_minimum_size.x = 34.0
		number.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		row.add_child(number)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 2)
		var title := _label(ACTIONS[k][0], 20, TEXT, true)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		words.add_child(title)
		var body := _wrapped(ACTIONS[k][1], 16, DIM, 560.0)
		body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		words.add_child(body)
		row.add_child(words)
		box.add_child(row)
	box.add_child(_spacer(8))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	_actions_button = _button("PROTECT_BEACH", _open_protect.bind(_actions))
	buttons.add_child(_actions_button)
	buttons.add_child(_button("PLAY_AGAIN", new_night_requested.emit))
	box.add_child(buttons)
	root.add_child(_actions)


## Volume, language and full screen; opened from the title or the pause menu.
func _build_settings(root: Control) -> void:
	_settings = _centred_panel(36)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	_settings.add_child(box)
	box.add_child(_label("SETTINGS", 30, TEXT, true))

	var volume_row := _setting_row(box, "VOLUME")
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 100.0
	_volume.step = 5.0
	_volume.custom_minimum_size = Vector2(240.0, 24.0)
	_volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume.value_changed.connect(_on_volume)
	volume_row.add_child(_volume)
	_volume_label = _label("", 16, DIM)
	_volume_label.custom_minimum_size.x = 52.0
	_volume_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	volume_row.add_child(_volume_label)

	var language_row := _setting_row(box, "LANGUAGE")
	var language_group := ButtonGroup.new()
	for code in Settings.LANGUAGES:
		# Each language is named in itself, so it can be found in either.
		var choice := _button("中文" if code == "zh_CN" else "English", _choose_language.bind(code))
		choice.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		choice.custom_minimum_size = Vector2(118.0, 40.0)
		choice.toggle_mode = true
		choice.button_group = language_group
		language_row.add_child(choice)
		_language_buttons.append(choice)

	var screen_row := _setting_row(box, "FULLSCREEN")
	_fullscreen = CheckButton.new()
	_fullscreen.toggled.connect(_on_fullscreen)
	screen_row.add_child(_fullscreen)

	box.add_child(_spacer(4))
	box.add_child(_button("BACK", _close_panel))
	root.add_child(_settings)


func _setting_row(box: VBoxContainer, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var name_label := _label(key, 18, TEXT)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.custom_minimum_size.x = 120.0
	row.add_child(name_label)
	box.add_child(row)
	return row


## Protector mode: which of the four things people do on the next night.
func _build_protect(root: Control) -> void:
	_protect = _centred_panel(36)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_protect.add_child(box)
	box.add_child(_label("PROTECT_TITLE", 30, TEXT, true))
	box.add_child(_wrapped("PROTECT_INTRO", 16, DIM, 560.0))
	box.add_child(_spacer(2))
	for k in ACTIONS.size():
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		var check := CheckBox.new()
		check.text = ACTIONS[k][0]
		check.add_theme_font_override("font", BOLD)
		check.add_theme_font_size_override("font_size", 19)
		check.button_pressed = true
		check.toggled.connect(func(_on: bool) -> void: _update_protect_start())
		check.pressed.connect(_play.bind(CLICK, -14.0))
		row.add_child(check)
		var what := _wrapped(PROTECT_SUBS[k], 15, DIM, 520.0)
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var indent := MarginContainer.new()
		indent.add_theme_constant_override("margin_left", 32)
		indent.add_child(what)
		row.add_child(indent)
		box.add_child(row)
		_protect_boxes.append(check)
	box.add_child(_wrapped("PROTECT_NATURE", 15, MOONLIGHT, 560.0))
	box.add_child(_spacer(4))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	_protect_start = _button("START_NIGHT", func() -> void:
		protect_requested.emit(_protect_boxes[0].button_pressed, _protect_boxes[1].button_pressed,
				_protect_boxes[2].button_pressed, _protect_boxes[3].button_pressed))
	buttons.add_child(_protect_start)
	buttons.add_child(_button("BACK", _close_panel))
	box.add_child(buttons)
	root.add_child(_protect)


func _centred_panel(padding: int) -> PanelContainer:
	var panel := _panel(padding)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	return panel


## Opens the settings over [param back] (or the title menu), which comes back
## when they close.
func _open_settings(back: Control) -> void:
	_volume.set_value_no_signal(Settings.volume * 100.0)
	_volume_label.text = "%d%%" % roundi(Settings.volume * 100.0)
	_language_buttons[Settings.LANGUAGES.find(Settings.current_language())].set_pressed_no_signal(true)
	_fullscreen.set_pressed_no_signal(_is_fullscreen())
	_open_panel(_settings, back, _volume)


## For screenshots: opens the "settings" or "protect" panel over the title.
func open_panel_named(panel_name: String) -> void:
	if panel_name == "settings":
		_open_settings(null)
	elif panel_name == "protect":
		_open_protect(null)


func _open_protect(back: Control) -> void:
	_update_protect_start()
	_open_panel(_protect, back, _protect_start)


func _open_panel(panel: Control, back: Control, focus: Control) -> void:
	_back_to = back if back != null else _title
	_back_focus = get_viewport().gui_get_focus_owner()
	_back_to.visible = false
	panel.visible = true
	focus.grab_focus()


func _close_panel() -> void:
	_settings.visible = false
	_protect.visible = false
	if _back_to != null:
		_back_to.visible = true
		if is_instance_valid(_back_focus) and _back_focus.is_visible_in_tree():
			_back_focus.grab_focus()


func _update_protect_start() -> void:
	_protect_start.disabled = _protect_boxes.all(func(c: CheckBox) -> bool: return not c.button_pressed)


func _choose_difficulty(level: int) -> void:
	Settings.difficulty = level
	Settings.save()


func _choose_language(code: String) -> void:
	Settings.language = code
	TranslationServer.set_locale(code)
	Settings.save()


func _on_volume(value: float) -> void:
	Settings.volume = value / 100.0
	_volume_label.text = "%d%%" % roundi(value)
	Settings.apply_volume()
	Settings.save()


func _on_fullscreen(on: bool) -> void:
	Settings.fullscreen = on
	Settings.apply_fullscreen()
	Settings.save()


static func _is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and (_settings.visible or _protect.visible):
		get_viewport().set_input_as_handled()
		_close_panel()


func _process(delta: float) -> void:
	_clock += delta
	if _hint_left > 0.0:
		_hint_left -= delta
		_hint.modulate.a = clampf(minf(_hint_left / 0.8, (_clock - _hint_shown_at) / 0.6), 0.0, 1.0)


func show_title(on: bool) -> void:
	_title.visible = on
	if on:
		_title_protect_button.visible = not Settings.first_night.is_empty()
		_difficulty_buttons[Settings.difficulty].button_pressed = true
		_begin_button.grab_focus()
	else:
		_settings.visible = false
		_protect.visible = false


func show_hint(key: String, seconds: float) -> void:
	_hint_label.text = key
	_hint_left = seconds
	_hint_shown_at = _clock


func hide_hint() -> void:
	_hint_left = minf(_hint_left, 0.8)


## True while a hint is still being read.
func is_hint_showing() -> bool:
	return _hint_left > 0.8


## Shows the swimming controls (or the crawling ones) at the bottom left.
func set_swimming(on: bool) -> void:
	_controls.text = "CONTROLS_SWIM" if on else "CONTROLS_HINT"


func show_play_ui(on: bool) -> void:
	_controls.visible = on
	_stamina_box.visible = on
	_dial_box.visible = on
	_edge.visible = on
	_threat.visible = on
	if not on:
		set_pull(0.0, 0.0)
		set_threat(0.0, 0.0)


func set_stamina(value: float, tired: bool) -> void:
	_stamina_bar.value = value
	_stamina_bar.tired = tired
	_stamina_bar.queue_redraw()
	_stamina_label.text = "TIRED" if tired else "STAMINA"


func set_counts(reached: int, lost: int, remaining: int) -> void:
	_counts.visible = true
	_counts.text = tr("CLUTCH_COUNTS") % [reached, lost, remaining]


## [param progress]: how much of the night has gone; [param dawn]: how far the
## sky has paled (both 0..1).
func set_dawn(progress: float, dawn: float) -> void:
	_dawn_box.visible = not _end.visible
	_dawn_bar.value = progress
	_dawn_bar.dawn = dawn
	_dawn_bar.queue_redraw()


## Updates the instinct dial: [param angle] is where instinct pulls, relative to
## the hatchling's heading (radians, positive to the right).
func set_instinct(angle: float, clarity: float, artificial: float) -> void:
	_dial.angle = angle
	_dial.clarity = clarity
	_dial.artificial = artificial
	_dial.queue_redraw()
	# The edge glow only matters when the pull comes from off screen.
	var off_screen := smoothstep(0.5, 1.4, absf(angle))
	set_pull(angle, smoothstep(0.4, 0.7, artificial) * off_screen * clampf(clarity * 1.6, 0.0, 1.0))


func set_pull(angle: float, strength: float) -> void:
	var material := _edge.material as ShaderMaterial
	material.set_shader_parameter("dir", Vector2(sin(angle), -cos(angle)))
	material.set_shader_parameter("strength", strength)
	material.set_shader_parameter("aspect", _edge.size.x / maxf(_edge.size.y, 1.0))


## Glows at the screen edge towards a fish coming for the player: [param angle]
## is its direction from the view (radians, positive to the right, 0 ahead).
func set_threat(angle: float, strength: float) -> void:
	var material := _threat.material as ShaderMaterial
	material.set_shader_parameter("dir", Vector2(sin(angle), -cos(angle)))
	material.set_shader_parameter("strength", strength)
	material.set_shader_parameter("aspect", _threat.size.x / maxf(_threat.size.y, 1.0))


## Fades the screen to [param alpha] black over [param seconds].
func fade_to(alpha: float, seconds: float) -> Tween:
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", alpha, seconds)
	return tween


func fade_from_black(seconds: float) -> Tween:
	_fade.modulate.a = 1.0
	return fade_to(0.0, seconds)


## The card shown when the player's hatchling is lost.
func show_lost_card(title_key: String, fact_key: String, can_continue: bool) -> void:
	_card_title.text = title_key
	_card_text.text = fact_key
	_card_button.text = "CARRY_ON" if can_continue else "SEE_RESULTS"
	_card.visible = true
	_card.modulate.a = 0.0
	_play(CHIME_CARD, -12.0)
	create_tween().tween_property(_card, "modulate:a", 1.0, 0.8)
	_card_button.grab_focus()


func hide_lost_card() -> void:
	_card.visible = false


## [param lost_by] counts the hatchlings lost to each [enum Hatchling.Cause].
## After a protected night, [param first_night] is the unprotected night on the
## same beach (Settings.first_night), to compare with.
func show_end(made_it: bool, total: int, reached: int, lost_by: Dictionary, still_out: int, played: int,
		first_night := {}) -> void:
	show_play_ui(false)
	hide_hint()
	_dawn_box.visible = false
	_reached = reached
	_end_heading.text = "WON_TITLE" if made_it else "NIGHT_OVER"
	_end_clutch.text = tr("END_CLUTCH") % [total, reached]
	var causes: Array = lost_by.keys().filter(func(c: Hatchling.Cause) -> bool: return lost_by[c] > 0)
	causes.sort_custom(func(a: Hatchling.Cause, b: Hatchling.Cause) -> bool: return lost_by[a] > lost_by[b])
	var parts := PackedStringArray()
	for cause: Hatchling.Cause in causes:
		parts.append(tr(CAUSE_KEYS[cause]) % lost_by[cause])
	if still_out > 0:
		parts.append(tr("END_STILL_OUT") % still_out)
	_end_lost.text = "　·　".join(parts)
	_end_lost.visible = not parts.is_empty()
	_end_compare.visible = not first_night.is_empty()
	if _end_compare.visible:
		_end_compare.text = tr("END_COMPARE") % [first_night.get("reached", 0), first_night.get("total", total), reached]
	if played == 1 and made_it:
		_end_you.text = "END_FIRST_TRY"
	else:
		_end_you.text = tr("END_YOU_WERE") % played
	_end.visible = true
	_end.modulate.a = 0.0
	_end_button.disabled = false
	create_tween().tween_property(_end, "modulate:a", 1.0, 1.2)
	_end_button.grab_focus()


## True once the ending has reached the deep sea or the page after it.
func is_past_numbers() -> bool:
	return _deep.visible


## From the night's numbers to the deep sea: the hatchlings that made it swim
## off, and what their future depends on.
func _on_end_continue() -> void:
	_end_button.disabled = true
	await fade_to(1.0, 1.0).finished
	_end.visible = false
	_counts.visible = false
	_dawn_box.visible = false
	deep_sea_started.emit()
	_deep.start()
	if _reached > 0:
		_deep_lines[0].text = tr("DEEP_REACHED") % _reached
		_deep_lines[1].text = "DEEP_FUTURE"
	else:
		_deep_lines[0].text = "DEEP_NONE"
		_deep_lines[1].text = "DEEP_NONE_FUTURE"
	_deep_lines[2].text = "DEEP_IF_BEACH"
	for line in _deep_lines:
		line.modulate.a = 0.0
	_deep_button.modulate.a = 0.0
	_deep_button.disabled = true
	_deep_box.modulate.a = 1.0
	_deep_box.visible = true
	fade_to(0.0, 2.0)
	var tween := create_tween()
	tween.tween_interval(1.6)
	tween.tween_property(_deep_lines[0], "modulate:a", 1.0, 1.4)
	tween.tween_interval(1.4)
	tween.tween_property(_deep_lines[1], "modulate:a", 1.0, 1.8)
	tween.tween_interval(1.6)
	tween.tween_property(_deep_lines[2], "modulate:a", 1.0, 2.0)
	tween.tween_interval(1.0)
	tween.tween_property(_deep_button, "modulate:a", 1.0, 0.8)
	tween.tween_callback(func() -> void:
		_deep_button.disabled = false
		_deep_button.grab_focus())


## Over the deep sea, the four things anyone can do.
func _on_deep_continue() -> void:
	_deep_button.disabled = true
	var tween := create_tween()
	tween.tween_property(_deep_box, "modulate:a", 0.0, 0.6)
	tween.tween_callback(func() -> void:
		_deep_box.visible = false
		_actions.visible = true
		_actions.modulate.a = 0.0
		_actions_button.grab_focus())
	tween.tween_property(_actions, "modulate:a", 1.0, 1.0)


## Jumps straight to a page of the ending (for screenshots): "deep" or "actions".
func skip_to(page: String) -> void:
	_end.visible = false
	_on_end_continue()
	if page == "actions":
		await get_tree().create_timer(3.0).timeout
		_deep_button.disabled = false
		_on_deep_continue()


func show_pause(on: bool) -> void:
	_pause.visible = on
	if not on:
		_settings.visible = false
	if on:
		_resume_button.grab_focus()


func _label(text: String, font_size: int, color: Color, bold := false) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if bold:
		label.add_theme_font_override("font", BOLD)
	return label


func _wrapped(text: String, font_size: int, color: Color, width: float) -> Label:
	var label := _label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = width
	return label


func _panel(padding := 18) -> PanelContainer:
	var panel := PanelContainer.new()
	var box := rounded(PANEL, 14, Color(1, 1, 1, 0.08))
	box.set_content_margin_all(padding)
	box.content_margin_top = padding * 0.7
	box.content_margin_bottom = padding * 0.7
	panel.add_theme_stylebox_override("panel", box)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	return panel


func _button(key: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size = Vector2(220.0, 46.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(_play.bind(CLICK, -14.0))
	button.pressed.connect(on_pressed)
	return button


func _play(stream: AudioStream, volume_db: float) -> void:
	_ui_sound.stream = stream
	_ui_sound.volume_db = volume_db
	_ui_sound.play()


func _spacer(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	return gap


func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 18
	theme.set_color("font_shadow_color", "Label", Color(0.0, 0.01, 0.04, 0.55))
	theme.set_constant("shadow_outline_size", "Label", 6)
	theme.set_constant("shadow_offset_x", "Label", 0)
	theme.set_constant("shadow_offset_y", "Label", 1)
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", TEXT)
	theme.set_color("font_pressed_color", "Button", TEXT)
	theme.set_color("font_focus_color", "Button", TEXT)
	var normal := rounded(Color(1, 1, 1, 0.08), 10, Color(1, 1, 1, 0.22))
	normal.set_content_margin_all(10)
	var hover := rounded(Color(1, 1, 1, 0.16), 10, Color(1, 1, 1, 0.35))
	hover.set_content_margin_all(10)
	var pressed := rounded(Color(1, 1, 1, 0.24), 10, Color(1, 1, 1, 0.4))
	pressed.set_content_margin_all(10)
	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("focus", "Button", rounded(Color.TRANSPARENT, 10, Color(0.62, 0.88, 0.95, 0.7)))
	for type in ["CheckBox", "CheckButton"]:
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			theme.set_color(state, type, TEXT)
		var plain := StyleBoxEmpty.new()
		plain.set_content_margin_all(4)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			theme.set_stylebox(state, type, plain)
		theme.set_stylebox("focus", type, rounded(Color.TRANSPARENT, 8, Color(0.62, 0.88, 0.95, 0.7)))
	var track := rounded(Color(1, 1, 1, 0.16), 3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", rounded(Color(MOONLIGHT, 0.75), 3))
	theme.set_stylebox("grabber_area_highlight", "HSlider", rounded(MOONLIGHT, 3))
	return theme
