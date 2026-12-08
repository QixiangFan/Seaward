class_name Hud
extends CanvasLayer
## Everything drawn over the 3D view: the title, hints, stamina, the pause menu
## and the end panel. Text uses translation keys from i18n/strings.csv.

signal restart_requested
signal resume_requested

const TEXT := Color(0.93, 0.95, 1.0)
const DIM := Color(0.78, 0.83, 0.94, 0.82)
const PANEL := Color(0.02, 0.04, 0.09, 0.66)
const STAMINA_OK := Color(0.62, 0.88, 0.78)
const STAMINA_LOW := Color(0.98, 0.55, 0.42)
const BOLD := preload("res://fonts/NotoSansSC-Bold.subset.otf")

var _title: VBoxContainer
var _press: Label
var _hint: PanelContainer
var _hint_label: Label
var _controls: Label
var _stamina_box: VBoxContainer
var _stamina_label: Label
var _stamina_bar: StaminaBar
var _end: PanelContainer
var _end_time: Label
var _end_rests: Label
var _end_button: Button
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

	_title = VBoxContainer.new()
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.position.y = 150.0
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.alignment = BoxContainer.ALIGNMENT_CENTER
	_title.add_theme_constant_override("separation", 6)
	root.add_child(_title)
	_title.add_child(_label("Seaward", 88, TEXT, true))
	_title.add_child(_label("SUBTITLE", 26, DIM))
	var gap := Control.new()
	gap.custom_minimum_size.y = 120.0
	_title.add_child(gap)
	_press = _label("PRESS_START", 18, DIM)
	_title.add_child(_press)

	_hint = _panel()
	# Low on the screen, so it never hides the moon the player steers by.
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position.y -= 150.0
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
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

	_end = _panel(36)
	_end.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_end.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end.grow_vertical = Control.GROW_DIRECTION_BOTH
	var end_box := VBoxContainer.new()
	end_box.add_theme_constant_override("separation", 12)
	_end.add_child(end_box)
	end_box.add_child(_label("WON_TITLE", 40, TEXT, true))
	_end_time = _label("", 19, TEXT)
	end_box.add_child(_end_time)
	_end_rests = _label("", 19, TEXT)
	end_box.add_child(_end_rests)
	var fact := _label("FACT_HORIZON", 16, DIM)
	fact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fact.custom_minimum_size.x = 520.0
	end_box.add_child(_spacer(6))
	end_box.add_child(fact)
	end_box.add_child(_spacer(10))
	_end_button = _button("PLAY_AGAIN", restart_requested.emit)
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
	pause_box.add_child(_button("RESTART", restart_requested.emit))
	root.add_child(_pause)

	_title.visible = false
	_controls.visible = false
	_stamina_box.visible = false
	_end.visible = false
	_pause.visible = false


func _process(delta: float) -> void:
	_clock += delta
	if _title.visible:
		_press.modulate.a = 0.55 + 0.45 * sin(_clock * 2.4)
	if _hint_left > 0.0:
		_hint_left -= delta
		_hint.modulate.a = clampf(minf(_hint_left / 0.8, (_clock - _hint_shown_at) / 0.6), 0.0, 1.0)



func show_title(on: bool) -> void:
	_title.visible = on


func show_hint(key: String, seconds: float) -> void:
	_hint_label.text = key
	_hint_left = seconds
	_hint_shown_at = _clock


func show_play_ui(on: bool) -> void:
	_controls.visible = on
	_stamina_box.visible = on


func set_stamina(value: float, tired: bool) -> void:
	_stamina_bar.value = value
	_stamina_bar.tired = tired
	_stamina_bar.queue_redraw()
	_stamina_label.text = "TIRED" if tired else "STAMINA"


func show_end(seconds: float, rests: int) -> void:
	show_play_ui(false)
	_end_time.text = tr("WON_TIME") % ("%d:%02d" % [int(seconds) / 60, int(seconds) % 60])
	_end_rests.text = tr("WON_RESTS") % rests
	_end.visible = true
	_end.modulate.a = 0.0
	create_tween().tween_property(_end, "modulate:a", 1.0, 1.2)
	_end_button.grab_focus()


func show_pause(on: bool) -> void:
	_pause.visible = on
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
	button.pressed.connect(on_pressed)
	return button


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
	return theme
