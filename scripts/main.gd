extends Node
## Puts the world together and switches between title, walking, God view and pause.

enum Mode { TITLE, WALK, GOD, PAUSED }
const WORLD_SEED := 20261231

var mode := Mode.TITLE
var paused_from := Mode.WALK
var settings := Settings.new()
var terrain: WorldTerrain
var scenery: Scenery
var player: Player
var god: GodCamera
var ui: GameUI
var sun: DirectionalLight3D
var environment: Environment
var avatar: MeshInstance3D

func _ready() -> void:
	var testing := "--selftest" in OS.get_cmdline_user_args()
	if testing:
		settings.path = "user://selftest_settings.cfg"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.path))
	settings.load_file()
	_make_inputs()
	_make_sky_and_light()
	terrain = WorldTerrain.new()
	add_child(terrain)
	terrain.build(WORLD_SEED)
	_make_water()
	scenery = Scenery.new()
	add_child(scenery)
	scenery.build(terrain, WORLD_SEED)
	player = Player.new()
	add_child(player)
	player.setup(terrain)
	god = GodCamera.new()
	add_child(god)
	god.setup(terrain)
	_make_avatar()
	ui = GameUI.new()
	add_child(ui)
	ui.setup(settings)
	ui.incarnate.connect(set_mode.bind(Mode.WALK))
	ui.god_view.connect(set_mode.bind(Mode.GOD))
	ui.resume.connect(func(): set_mode(paused_from))
	ui.to_title.connect(set_mode.bind(Mode.TITLE))
	ui.settings_changed.connect(apply_settings)
	apply_settings(false)
	set_mode(Mode.TITLE)
	if testing:
		add_child(load("res://tests/selftest.gd").new())

func _make_inputs() -> void:
	var keys := {
		"forward": [KEY_W], "back": [KEY_S], "left": [KEY_A], "right": [KEY_D],
		"look_left": [KEY_LEFT], "look_right": [KEY_RIGHT], "look_up": [KEY_UP], "look_down": [KEY_DOWN],
		"run": [KEY_SHIFT], "jump": [KEY_SPACE], "switch_view": [KEY_TAB, KEY_G], "pause": [KEY_ESCAPE],
		"zoom_in": [KEY_E, KEY_EQUAL], "zoom_out": [KEY_Q, KEY_MINUS],
	}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for key in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = key
			InputMap.action_add_event(action, e)

func _make_sky_and_light() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	var env := Environment.new()
	environment = env
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.60, 0.70, 0.85)
	env.ambient_light_energy = 1.05
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.81, 0.88)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, 38, 0)
	sun.light_color = Color(1.0, 0.91, 0.76)
	sun.light_energy = 1.45
	sun.shadow_opacity = 0.82
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)

func _make_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(700, 700)
	plane.subdivide_width = 140
	plane.subdivide_depth = 140
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	mat.set_shader_parameter("ground_height", terrain.height_texture())
	var water := MeshInstance3D.new()
	water.mesh = plane
	water.material_override = mat
	water.position.y = WorldTerrain.WATER_LEVEL
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

func _make_avatar() -> void:
	# A marker so you can find your body from above.
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.55, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.3, 0.05)
	avatar = MeshInstance3D.new()
	avatar.mesh = capsule
	avatar.material_override = mat
	avatar.position.y = 0.85
	player.add_child(avatar)

func apply_settings(save := true) -> void:
	player.sensitivity = settings.sensitivity
	player.camera.fov = settings.field_of_view
	var q := settings.quality
	get_viewport().scaling_3d_scale = [0.65, 0.85, 1.0][q]
	get_viewport().msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	sun.shadow_enabled = q > 0
	sun.directional_shadow_max_distance = 45.0 if q == 1 else 80.0
	for g in scenery.grass_nodes:
		g.visibility_range_end = [28.0, 45.0, 65.0][q]
	if save:
		settings.save_file()

func set_mode(next: Mode) -> void:
	mode = next
	get_tree().paused = false
	player.active = mode == Mode.WALK
	god.active = mode == Mode.GOD
	var from_above := mode == Mode.GOD or mode == Mode.TITLE or (mode == Mode.PAUSED and paused_from == Mode.GOD)
	if from_above:
		god.camera.make_current()
	else:
		player.camera.make_current()
	avatar.visible = from_above
	# Haze is lovely on foot but washes the island out from high up.
	environment.fog_density = 0.0008 if from_above else 0.0035
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mode == Mode.WALK else Input.MOUSE_MODE_VISIBLE
	match mode:
		Mode.TITLE:
			ui.show_only(ui.title_panel)
			ui.hint.text = "version " + str(ProjectSettings.get_setting("application/config/version"))
		Mode.PAUSED:
			ui.show_only(ui.pause_panel)
			ui.hint.text = ""
		Mode.WALK:
			ui.show_only(null)
			ui.hint.text = "WASD walk  ·  mouse or arrows look  ·  Shift run  ·  Space jump  ·  Tab God View  ·  Esc pause"
		Mode.GOD:
			ui.show_only(null)
			ui.hint.text = "WASD move  ·  drag or arrows turn  ·  scroll or Q/E zoom  ·  Tab return to body  ·  Esc pause"
	ui.crosshair.visible = mode == Mode.WALK

func _process(delta: float) -> void:
	if mode == Mode.TITLE:
		god.yaw += delta * 0.04

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if mode == Mode.WALK or mode == Mode.GOD:
			paused_from = mode
			set_mode(Mode.PAUSED)
		elif mode == Mode.PAUSED:
			set_mode(paused_from)
	elif event.is_action_pressed("switch_view") and (mode == Mode.WALK or mode == Mode.GOD):
		if mode == Mode.WALK:
			god.focus = player.position
			set_mode(Mode.GOD)
		else:
			set_mode(Mode.WALK)
	elif mode == Mode.WALK and event is InputEventMouseMotion:
		player.look(event.relative)
	elif mode == Mode.GOD:
		if event is InputEventMouseMotion and event.button_mask != 0:
			god.turn(event.relative)
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				god.zoom(-0.08)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				god.zoom(0.08)
		elif event is InputEventPanGesture:
			god.zoom(event.delta.y * 0.02)
		elif event is InputEventMagnifyGesture:
			god.zoom(1.0 - event.factor)
