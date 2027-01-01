class_name GameUI
extends CanvasLayer
## Title screen, pause menu, settings and the on-screen hints.

signal incarnate
signal new_world
signal god_view
signal resume
signal to_title
signal settings_changed
signal time_toggle
signal time_step
signal time_speed(by: int)
signal follow
signal close_person
signal possess

var settings: Settings
var title_panel: Control
var pause_panel: Control
var settings_panel: Control
var hint: Label
var fps: Label
var crosshair: Label
## What you can do where you stand, below the crosshair.
var prompt: Label
var note := ""
var clock: Label
## Something that just happened in the world.
var news: Label
var person_card: PanelContainer
var person_text: Label
var first_button := {}
var time_bar: HBoxContainer
var play_button: Button
var step_button: Button
var slower_button: Button
var faster_button: Button
var follow_button: Button
var possess_button: Button
var close_button: Button
var _return_to: Control
var _confirm_new := false

func setup(s: Settings) -> void:
	settings = s
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	title_panel = _panel(root, "The Living World", [
		["Incarnate", func(): incarnate.emit()],
		["God View", func(): god_view.emit()],
		["Settings", func(): open_settings(title_panel)],
		["New World", _ask_new_world],
		["Quit", func(): get_tree().quit()],
	])
	pause_panel = _panel(root, "Paused", [
		["Keep Playing", func(): resume.emit()],
		["Settings", func(): open_settings(pause_panel)],
		["Title Screen", func(): to_title.emit()],
		["Quit", func(): get_tree().quit()],
	])
	settings_panel = _settings_panel(root)
	hint = _corner(root, Control.PRESET_BOTTOM_LEFT)
	fps = _corner(root, Control.PRESET_TOP_RIGHT)
	clock = _corner(root, Control.PRESET_TOP_LEFT)
	news = _corner(root, Control.PRESET_CENTER_TOP)
	news.grow_horizontal = Control.GROW_DIRECTION_BOTH
	news.offset_top = 66
	news.visible = false
	person_card = PanelContainer.new()
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.04, 0.08, 0.09, 0.7)
	back.set_corner_radius_all(12)
	back.set_content_margin_all(16)
	person_card.add_theme_stylebox_override("panel", back)
	person_card.position = Vector2(14, 48)
	person_card.visible = false
	root.add_child(person_card)
	var card := VBoxContainer.new()
	person_card.add_child(card)
	person_text = Label.new()
	card.add_child(person_text)
	follow_button = _mouse_button(card, "Follow (F)", func(): follow.emit())
	possess_button = _mouse_button(card, "Possess (P)", func(): possess.emit())
	close_button = _mouse_button(card, "Close", func(): close_person.emit())
	time_bar = HBoxContainer.new()
	time_bar.add_theme_constant_override("separation", 8)
	time_bar.visible = false
	root.add_child(time_bar)
	play_button = _mouse_button(time_bar, "Pause", func(): time_toggle.emit())
	play_button.custom_minimum_size.x = 90
	step_button = _mouse_button(time_bar, "Step", func(): time_step.emit())
	slower_button = _mouse_button(time_bar, "Slower", func(): time_speed.emit(-1))
	faster_button = _mouse_button(time_bar, "Faster", func(): time_speed.emit(1))
	time_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 10)
	time_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	crosshair = Label.new()
	crosshair.text = "•"
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	root.add_child(crosshair)
	prompt = _corner(root, Control.PRESET_CENTER)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt.add_theme_font_size_override("font_size", 20)
	prompt.offset_top = 70

## For controls used during play: they never take the keyboard, so Space and arrows still play.
func _mouse_button(parent: Control, text: String, action: Callable) -> Button:
	var b := _button(parent, text, action)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	return b

## Two presses, so nobody loses a world by accident.
func _ask_new_world() -> void:
	var button := get_viewport().gui_get_focus_owner() as Button
	if _confirm_new or button == null:
		new_world.emit()
		return
	_confirm_new = true
	button.text = "Press again to start over"
	button.focus_exited.connect(func():
		button.text = "New World"
		_confirm_new = false, CONNECT_ONE_SHOT)

func _theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	for state in [["normal", 0.55], ["hover", 0.75], ["pressed", 0.85], ["focus", 0.0]]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.06, 0.12, 0.10, state[1])
		box.set_corner_radius_all(10)
		box.set_content_margin_all(10)
		if state[0] == "focus":
			box.set_border_width_all(2)
			box.border_color = Color(1.0, 0.85, 0.55)
		t.set_stylebox(state[0], "Button", box)
	return t

func _box(root: Control, heading: String) -> Array:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var panel := PanelContainer.new()
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.04, 0.08, 0.09, 0.62)
	back.set_corner_radius_all(18)
	back.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", back)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 340
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var label := Label.new()
	label.text = heading
	label.add_theme_font_size_override("font_size", 40)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(label)
	return [center, v]

func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _panel(root: Control, heading: String, buttons: Array) -> Control:
	var made := _box(root, heading)
	for entry in buttons:
		var b := _button(made[1], entry[0], entry[1])
		if not first_button.has(made[0]):
			first_button[made[0]] = b
	return made[0]

func _slider(parent: Control, text: String, low: float, high: float, step: float, value: float, changed: Callable) -> void:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = value
	s.value_changed.connect(func(v: float):
		changed.call(v)
		settings_changed.emit())
	parent.add_child(s)

func _settings_panel(root: Control) -> Control:
	var made := _box(root, "Settings")
	var v: VBoxContainer = made[1]
	_slider(v, "Look speed", 0.2, 3.0, 0.1, settings.sensitivity, func(x): settings.sensitivity = x)
	_slider(v, "Field of view", 55, 95, 1, settings.field_of_view, func(x): settings.field_of_view = x)
	var label := Label.new()
	label.text = "Graphics quality"
	v.add_child(label)
	var q := OptionButton.new()
	for n in ["Low", "Medium", "High"]:
		q.add_item(n)
	q.selected = settings.quality
	q.item_selected.connect(func(i: int):
		settings.quality = i
		settings_changed.emit())
	v.add_child(q)
	first_button[made[0]] = q
	var check := CheckButton.new()
	check.text = "Show frame rate"
	check.button_pressed = settings.show_fps
	check.toggled.connect(func(on: bool):
		settings.show_fps = on
		settings_changed.emit())
	v.add_child(check)
	_button(v, "Done", close_settings)
	return made[0]

func _corner(root: Control, preset: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	root.add_child(l)
	l.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 14)
	if preset == Control.PRESET_TOP_RIGHT:
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	elif preset == Control.PRESET_BOTTOM_LEFT:
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return l

func open_settings(from: Control) -> void:
	_return_to = from
	show_only(settings_panel)

func close_settings() -> void:
	show_only(_return_to)

func show_only(panel: Control) -> void:
	for p in [title_panel, pause_panel, settings_panel]:
		p.visible = p == panel
	if panel != null:
		first_button[panel].grab_focus.call_deferred()

func _process(_delta: float) -> void:
	fps.visible = settings.show_fps
	fps.text = "%d fps" % Engine.get_frames_per_second()
