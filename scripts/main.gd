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
var life: Life
var sky_material: ShaderMaterial
var water_material: ShaderMaterial
var _press_at := Vector2.ZERO
## The person you are walking as, or null. Never saved: a reload hands them back.
var possessed: PersonView
var _own_body := {}
## Seconds the last "you drank" or similar stays on screen.
var _note_left := 0.0
## The newest meeting already looked at, and how much longer it stays on screen.
var _seen_event := 0
var _news_left := 0.0
var rain: RainView
var _was_raining := false
## What you are carrying as someone else, drawn at the lower right of your view.
var in_hand: MeshInstance3D

func _ready() -> void:
	# Menus keep working while the world is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var testing := "--selftest" in OS.get_cmdline_user_args()
	if testing:
		settings.path = "user://selftest_settings.cfg"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.path))
		for suffix in ["", ".bak", ".old", ".tmp"]:
			DirAccess.remove_absolute("user://selftest_world.json" + suffix)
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
	rain = RainView.new()
	add_child(rain)
	life = Life.new()
	add_child(life)
	life.setup(terrain, scenery, WORLD_SEED)
	if testing:
		life.saves.path = "user://selftest_world.json"
	in_hand = MeshInstance3D.new()
	in_hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	in_hand.visible = false
	player.camera.add_child(in_hand)
	load_world()
	_seen_event = life.state.next_event - 1
	_was_raining = life.state.is_raining()
	for part in [terrain, scenery, player, god, life]:
		part.process_mode = Node.PROCESS_MODE_PAUSABLE
	ui = GameUI.new()
	add_child(ui)
	ui.setup(settings)
	ui.incarnate.connect(set_mode.bind(Mode.WALK))
	ui.god_view.connect(set_mode.bind(Mode.GOD))
	ui.resume.connect(func(): set_mode(paused_from))
	ui.to_title.connect(set_mode.bind(Mode.TITLE))
	ui.settings_changed.connect(apply_settings)
	ui.new_world.connect(start_over)
	ui.time_toggle.connect(toggle_time)
	ui.time_step.connect(step_time)
	ui.time_speed.connect(change_speed)
	ui.follow.connect(toggle_follow)
	ui.close_person.connect(func(): life.clear_selection())
	ui.possess.connect(possess)
	player.walked.connect(_carry_person)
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
		"time_stop": [KEY_T], "time_step": [KEY_Y], "time_slower": [KEY_BRACKETLEFT], "time_faster": [KEY_BRACKETRIGHT], "follow": [KEY_F], "next_person": [KEY_N], "next_place": [KEY_B], "possess": [KEY_P], "use": [KEY_E], "hands": [KEY_R],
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
	sky_material = sky_mat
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
	plane.size = Vector2(4000, 4000)
	plane.subdivide_width = 200
	plane.subdivide_depth = 200
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	mat.set_shader_parameter("ground_height", terrain.height_texture())
	water_material = mat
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
	get_viewport().scaling_3d_scale = Tuning.RENDER_SCALE[q]
	get_viewport().msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	sun.shadow_enabled = q > 0
	sun.directional_shadow_max_distance = 45.0 if q == 1 else 80.0
	scenery.set_quality(q)
	if save:
		settings.save_file()

func load_world() -> void:
	release()
	var data := life.load_saved()
	var you: Variant = data.get("player")
	if you is Dictionary and ["x", "y", "z", "yaw", "pitch"].all(func(k): return you.get(k) is float and is_finite(you[k])):
		if absf(you.x) <= WorldTerrain.HALF and absf(you.z) <= WorldTerrain.HALF:
			player.place(Vector3(you.x, you.y, you.z), you.yaw, you.pitch)

func save_world() -> void:
	_carry_person()
	# While you are someone else, your own body is still where you left it.
	var at: Vector3 = _own_body.position if possessed != null else player.position
	var yaw: float = _own_body.yaw if possessed != null else player.yaw
	var pitch: float = _own_body.pitch if possessed != null else player.pitch
	life.save({"player": {"x": at.x, "y": at.y, "z": at.z, "yaw": yaw, "pitch": pitch}})

func start_over() -> void:
	if life.saves.retire():
		get_tree().reload_current_scene()
	else:
		ui.hint.text = "Could not put the old world away. You are still in it."

## Step into the selected person: you walk as them until you let go.
func possess() -> void:
	if mode != Mode.GOD or life.selected == null:
		return
	var view := life.selected
	if not life.state.possess(view.person.id):
		return
	_own_body = {"position": player.position, "yaw": player.yaw, "pitch": player.pitch}
	possessed = view
	var at: Vector2 = view.person.position
	player.place(Vector3(at.x, terrain.height_at(at.x, at.y) + 0.1, at.y), view.body.rotation.y, -0.05)
	player.may_stand = life.navigation.may_step
	player.can_jump = false
	_note_left = 0.0
	view.visible = false
	life.clear_selection()
	set_mode(Mode.WALK)

## Hand them back where they stand, and put your own body back where you left it.
func release() -> void:
	if possessed == null:
		return
	_carry_person()
	var view := possessed
	possessed = null
	life.state.release()
	view.body.rotation.y = player.yaw
	view.snap()
	view.visible = true
	player.may_stand = Callable()
	player.frozen = false
	player.can_jump = true
	player.place(_own_body.position, _own_body.yaw, _own_body.pitch)

func let_go() -> void:
	var view := possessed
	god.focus = player.position
	set_mode(Mode.GOD)
	life.selected = view
	life.following = true

## The walking body is the controller; the person in the world goes where it goes.
func _carry_person() -> void:
	if possessed != null:
		possessed.person.position = Vector2(player.position.x, player.position.z)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and life != null:
		save_world()

func set_mode(next: Mode) -> void:
	# Leaving play is a good moment to save.
	if (mode == Mode.WALK or mode == Mode.GOD) and next != Mode.WALK and next != Mode.GOD:
		save_world()
	# Going above or to the title hands them back. Pausing does not.
	if next == Mode.GOD or next == Mode.TITLE:
		release()
	mode = next
	get_tree().paused = mode == Mode.PAUSED
	life.held = mode == Mode.TITLE
	if mode == Mode.WALK:
		life.following = false
	player.active = mode == Mode.WALK
	god.active = mode == Mode.GOD
	var from_above := mode == Mode.GOD or mode == Mode.TITLE or (mode == Mode.PAUSED and paused_from == Mode.GOD)
	if from_above:
		god.camera.make_current()
	else:
		player.camera.make_current()
	avatar.visible = from_above
	life.from_above = from_above
	# Haze is lovely on foot but washes the island out from high up.
	environment.fog_density = 0.0008 if from_above else 0.0035
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mode == Mode.WALK else Input.MOUSE_MODE_VISIBLE
	match mode:
		Mode.TITLE:
			ui.show_only(ui.title_panel)
			ui.hint.text = "version " + str(ProjectSettings.get_setting("application/config/version"))
			if life.saves.blocked != "":
				ui.hint.text += "  ·  " + life.saves.blocked + " is damaged and could not be moved: nothing will be saved"
			elif life.refused != "":
				ui.hint.text += "  ·  a save could not be read and was kept as " + life.refused
		Mode.PAUSED:
			ui.show_only(ui.pause_panel)
			ui.hint.text = ""
		Mode.WALK:
			ui.show_only(null)
			ui.hint.text = "WASD walk  ·  mouse or arrows look  ·  Shift run  ·  Space jump  ·  Tab God View  ·  T stop time  ·  [ ] time speed  ·  Esc pause"
			if possessed != null:
				ui.hint.text = "WASD walk  ·  mouse or arrows look  ·  Shift run  ·  E drink or eat  ·  R pick up, drop or wedge  ·  P or Tab let go  ·  T stop time  ·  [ ] time speed  ·  Esc pause"
		Mode.GOD:
			ui.show_only(null)
			ui.hint.text = "WASD move  ·  drag or arrows turn  ·  scroll or Q/E zoom  ·  click people and things  ·  B places  ·  F follow  ·  T stop time  ·  [ ] speed  ·  Tab return  ·  Esc pause"
	ui.crosshair.visible = mode == Mode.WALK

## Drink or eat, as the person you are walking as.
func use() -> void:
	if possessed != null and life.running:
		_carry_person()
		if life.state.begin_use():
			player.frozen = true

## Pick up what is at your feet, or put down what you carry just ahead of you.
func hands() -> void:
	if possessed == null or not life.running:
		return
	_carry_person()
	var ahead := Vector2(player.position.x, player.position.z) + Vector2(-sin(player.yaw), -cos(player.yaw)) * 1.2
	life.state.use_hands(ahead)

## A long thing is held so it points away to one side, not across your eyes.
func _show_hands() -> void:
	var held := {}
	if possessed != null and mode != Mode.GOD:
		held = life.state.held_by(possessed.person.id)
	in_hand.visible = not held.is_empty()
	if held.is_empty():
		return
	in_hand.mesh = life.piece_mesh(held.kind)
	in_hand.position = Vector3(0.42, -0.46, -0.85)
	in_hand.rotation = Vector3(0.5, 1.15, 0.15)
	in_hand.scale = Vector3.ONE * 0.4

## The line under the crosshair: what you can do here, how far along it is, or how it ended.
func _show_prompt(delta: float) -> void:
	_note_left = maxf(0.0, _note_left - delta)
	if life.state.use_note != "":
		ui.note = life.state.use_note
		life.state.use_note = ""
		_note_left = 4.0
	var text := ""
	var handy := {}
	if possessed != null and mode == Mode.WALK:
		var doing := life.state.using()
		if doing != "":
			var done := roundi(life.state.use_progress() * 10.0)
			text = "%s  %s%s" % [doing.capitalize(), "■".repeat(done), "□".repeat(10 - done)]
		else:
			var lines: Array[String] = []
			var offer := life.state.use_offer()
			if not offer.is_empty():
				lines.append(("E  ·  " if offer.ok and life.running else "") + offer.text)
			var hands_do := life.state.hands_offer()
			handy = hands_do
			if not hands_do.is_empty():
				lines.append(("R  ·  " if life.running else "") + hands_do.text)
			if not life.running and (offer.get("ok", false) or not hands_do.is_empty()):
				lines.append("T to start time first")
			text = "\n".join(lines)
			if _note_left > 0.0:
				text = ui.note + ("\n" + text if text != "" else "")
	ui.prompt.text = text
	life.preview(handy)

## People noticing each other is said out loud for a few seconds, so it is not missed.
## While you walk as someone you get no report of what happens elsewhere.
func _show_news(delta: float) -> void:
	_news_left = maxf(0.0, _news_left - delta)
	var events := life.state.events
	for i in range(events.size() - 1, -1, -1):
		if events[i].id <= _seen_event:
			break
		if events[i].type in ["greeted", "acknowledged", "hailed"]:
			ui.news.text = life.state.event_text(events[i])
			_news_left = 7.0
			break
	_seen_event = life.state.next_event - 1
	var raining := life.state.is_raining()
	if raining != _was_raining:
		_was_raining = raining
		ui.news.text = "It is starting to rain" if raining else "The rain has stopped"
		_news_left = 7.0
	ui.news.visible = _news_left > 0.0 and possessed == null and (mode == Mode.WALK or mode == Mode.GOD)

func _process(delta: float) -> void:
	if mode == Mode.TITLE:
		god.yaw += delta * 0.04
	# Moving the camera yourself lets go of whoever you were following.
	if mode == Mode.GOD and Input.get_vector("left", "right", "forward", "back") != Vector2.ZERO:
		life.following = false
	if life.following and life.selected != null and mode == Mode.GOD:
		god.focus = life.selected.position
		god.pitch = maxf(god.pitch, Tuning.FOLLOW_PITCH)  # look down over the treetops
	_light_for_time()
	_show_rain()
	_show_status()
	_show_prompt(delta)
	_show_hands()
	_show_news(delta)
	if (mode == Mode.WALK or mode == Mode.GOD) and life.wants_save():
		save_world()

func _light_for_time() -> void:
	var hour := fmod(life.state.minute + life.state.partial(), 1440.0) / 60.0
	var height := sin((hour - Tuning.SUNRISE) / (Tuning.SUNSET - Tuning.SUNRISE) * PI)
	var daylight := smoothstep(-0.25, 0.25, height)
	var up := clampf(height, 0.0, 1.0)
	# At night the same light stands in for the moon.
	sun.rotation_degrees = Vector3(-lerpf(12.0, 55.0, up) if height > -0.1 else -40.0, 38.0 + (hour - 9.0) * 8.0, 0)
	sun.light_color = Color(0.55, 0.65, 0.95).lerp(Color(1.0, 0.62, 0.38).lerp(Color(1.0, 0.91, 0.76), smoothstep(0.0, 0.45, height)), daylight)
	sun.light_energy = lerpf(Tuning.NIGHT_LIGHT, Tuning.DAY_LIGHT, daylight)
	environment.ambient_light_color = Color(0.34, 0.44, 0.75).lerp(Color(0.60, 0.70, 0.85), daylight)
	environment.ambient_light_energy = lerpf(Tuning.NIGHT_AMBIENT, Tuning.DAY_AMBIENT, daylight)
	environment.fog_light_color = Color(0.05, 0.08, 0.15).lerp(Color(0.72, 0.81, 0.88), daylight)
	sky_material.set_shader_parameter("daylight", daylight)
	water_material.set_shader_parameter("daylight", daylight)

func _show_rain() -> void:
	var raining := life.state.is_raining()
	var above := god.camera.current
	var wide := clampf(god.distance * 0.5, 14.0, 40.0) if above else 14.0
	var drops: int = [220, 500, 800][settings.quality]
	rain.show_rain(raining, god.focus if above else player.position, wide, drops, life.speed() > 0.0 and not life.held)
	if raining:
		sun.light_energy *= 0.55
		environment.fog_light_color = environment.fog_light_color.lerp(Color(0.35, 0.4, 0.45), 0.5)

func _show_status() -> void:
	var playing := mode == Mode.WALK or mode == Mode.GOD
	ui.clock.visible = playing
	var pace := "stopped" if not life.running else "x%d" % int(life.speed())
	ui.clock.text = "%s   %s" % [life.state.clock_text(), pace]
	if life.state.is_raining():
		ui.clock.text += "   rain"
	if life.saves.blocked != "":
		ui.clock.text += "   NOT SAVING"
	if possessed != null:
		var who: Dictionary = possessed.person
		ui.clock.text += "\nYou are %s  ·  %s" % [who.name, life.state.need_text(who)]
		if life.state.is_raining():
			ui.clock.text += "  ·  under cover" if life.state.covered(who.position) else "  ·  out in the rain"
		# A stopped world holds the person you are in, too, and so does a meal.
		player.frozen = not life.running or life.state.using() != ""
	# A place that is gone takes its card and ring with it.
	if life.selected_place != "" and life.state.place_lines(life.selected_place).is_empty():
		life.clear_selection()
	ui.person_card.visible = mode == Mode.GOD and (life.selected != null or life.selected_place != "")
	life.marker.visible = mode == Mode.GOD and life.selected_place != ""
	ui.follow_button.visible = life.selected != null
	ui.possess_button.visible = life.selected != null
	if ui.person_card.visible:
		if life.selected == null:
			ui.person_text.text = life.describe_place(life.selected_place)
		else:
			ui.person_text.text = life.describe(life.selected)
		ui.follow_button.text = "Stop following (F)" if life.following else "Follow (F)"
		if life.selected != null:
			var who: Dictionary = life.selected.person
			var why := life.state.cannot_possess(who)
			ui.possess_button.disabled = why != ""
			ui.possess_button.text = "Possess %s (P)" % who.name if why == "" else "Cannot possess: %s is %s" % [who.name, why]
		ui.person_card.reset_size()
	# The mouse is busy looking around on foot, so buttons only appear from above.
	ui.time_bar.visible = mode == Mode.GOD
	ui.play_button.text = "Pause" if life.running else "Play"
	ui.step_button.disabled = life.running
	ui.slower_button.disabled = life.speed_index == 0
	ui.faster_button.disabled = life.speed_index == Life.SPEEDS.size() - 1

func toggle_time() -> void:
	life.running = not life.running

func step_time() -> void:
	if not life.running:
		life.state.step()

func change_speed(by: int) -> void:
	life.speed_index = clampi(life.speed_index + by, 0, Life.SPEEDS.size() - 1)

func toggle_follow() -> void:
	life.selected_place = ""
	if life.selected == null and not life.views.is_empty():
		life.selected = life.views[0]
		life.following = true
	else:
		life.following = not life.following

## The person drawn nearest the clicked point, if any is close.
func person_at(screen: Vector2) -> PersonView:
	for v in life.views:
		var point := v.global_position + Vector3(0, 1.0, 0)
		if not god.camera.is_position_behind(point) and god.camera.unproject_position(point).distance_to(screen) < 45.0:
			return v
	return null

## The spring, bush or loose thing drawn nearest the clicked point, if any is close.
func place_at(screen: Vector2) -> String:
	var best := ""
	var nearest := 45.0
	for s in life.state.sources:
		var point := life.place_position(s) + Vector3(0, 0.4, 0)
		if not god.camera.is_position_behind(point):
			var gap := god.camera.unproject_position(point).distance_to(screen)
			if gap < nearest:
				best = s.id
				nearest = gap
	for thing in life.state.pieces:
		if thing.holder != "":
			continue
		var point := life._piece_position(thing) + Vector3(0, 0.2, 0)
		if not god.camera.is_position_behind(point):
			var gap := god.camera.unproject_position(point).distance_to(screen)
			if gap < nearest:
				best = thing.id
				nearest = gap
	return best

## People come first: someone drinking stands right by the spring.
func select_at(screen: Vector2) -> void:
	var person := person_at(screen)
	var place := "" if person != null else place_at(screen)
	life.clear_selection()
	if place != "":
		life.select_place(place)
	else:
		life.selected = person

func _unhandled_input(event: InputEvent) -> void:
	var playing := mode == Mode.WALK or mode == Mode.GOD
	if playing and event.is_action_pressed("time_stop"):
		toggle_time()
	elif playing and event.is_action_pressed("time_step"):
		step_time()
	elif playing and event.is_action_pressed("time_faster"):
		change_speed(1)
	elif playing and event.is_action_pressed("time_slower"):
		change_speed(-1)
	elif mode == Mode.GOD and event.is_action_pressed("possess"):
		possess()
	elif mode == Mode.WALK and possessed != null and event.is_action_pressed("use"):
		use()
	elif mode == Mode.WALK and possessed != null and event.is_action_pressed("hands"):
		hands()
	elif mode == Mode.WALK and possessed != null and event.is_action_pressed("possess"):
		let_go()
	elif mode == Mode.GOD and event.is_action_pressed("follow"):
		toggle_follow()
	elif mode == Mode.GOD and event.is_action_pressed("next_person"):
		life.select_next()
	elif mode == Mode.GOD and event.is_action_pressed("next_place"):
		var at: Variant = life.next_place()
		if at != null:
			god.focus = at
	elif event.is_action_pressed("pause") and ui.settings_panel.visible:
		ui.close_settings()
	elif mode == Mode.GOD and (life.selected != null or life.selected_place != "") and event.is_action_pressed("pause"):
		# Esc puts the card away first; a second press pauses.
		life.clear_selection()
	elif event.is_action_pressed("pause"):
		if mode == Mode.WALK or mode == Mode.GOD:
			paused_from = mode
			set_mode(Mode.PAUSED)
		elif mode == Mode.PAUSED:
			set_mode(paused_from)
	elif mode == Mode.WALK and possessed != null and event.is_action_pressed("switch_view"):
		let_go()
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
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			# A click selects; a drag turns the camera.
			if event.pressed:
				_press_at = event.position
			elif event.position.distance_to(_press_at) < 8.0:
				select_at(event.position)
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				god.zoom(-0.08)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				god.zoom(0.08)
		elif event is InputEventPanGesture:
			god.zoom(event.delta.y * 0.02)
		elif event is InputEventMagnifyGesture:
			god.zoom(1.0 - event.factor)
