extends Node
## Plays the game like a person would and reports what broke.
## Run: godot --path . -- --selftest [--shots=/some/folder]

var main: Node
var failures := 0
var shots := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	main = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await frames(3)
	key(code, false)
	await frames(3)

func hold(code: Key, n: int) -> void:
	key(code, true)
	await frames(n)
	key(code, false)
	await frames(20)

func shot(label: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(label + ".png"))

## Drop a file in, and the library must use it in place of the built-in model.
func _check_model_swapping() -> void:
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.position.y = 0.5
	var scene := PackedScene.new()
	scene.pack(box)
	box.free()
	DirAccess.make_dir_recursive_absolute("user://swaptest")
	ResourceSaver.save(scene, "user://swaptest/pine.tscn")
	var library := ModelLibrary.new()
	library.folder = "user://swaptest"
	var swapped := library.mesh("pine")
	check(library.has_override("pine") and absf(swapped.get_aabb().position.y) < 0.01 and absf(swapped.get_aabb().size.y - 1.0) < 0.01, "a model file replaces the built-in model")
	check(library.far_mesh("pine") == swapped, "the swapped model is also used in the distance")
	check(library.mesh("oak").get_surface_count() == 2, "models without a file stay built-in")
	DirAccess.remove_absolute("user://swaptest/pine.tscn")

## The three problems ChatGPT found in Build 1.
func _check_review_bugs() -> void:
	var player: Player = main.player
	key(KEY_SPACE, true)
	await frames(10)
	key(KEY_SPACE, false)
	await tap(KEY_ESCAPE)
	var at := player.position
	var time: int = main.life.state.minute
	await frames(90)
	check(player.position.distance_to(at) < 0.001 and main.life.state.minute == time, "pause freezes you and the clock, even mid-jump")
	main.ui.open_settings(main.ui.pause_panel)
	await tap(KEY_ESCAPE)
	check(main.mode == main.Mode.PAUSED and main.ui.pause_panel.visible, "Esc in settings goes back one step")
	await tap(KEY_ESCAPE)
	await frames(60)
	key(KEY_W, true)
	await frames(30)
	key(KEY_TAB, true)
	await frames(2)
	at = player.position
	await frames(30)
	check(Vector2(player.position.x - at.x, player.position.z - at.z).length() < 0.02, "your body does not slide after switching to God View")
	key(KEY_TAB, false)
	key(KEY_W, false)
	await frames(3)
	await tap(KEY_TAB)

## A real mouse click in the middle of an on-screen button.
func click(button: Button) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = button.get_global_rect().get_center()
		e.global_position = e.position
		e.pressed = down
		get_viewport().push_input(e, true)
		await frames(3)

## What ChatGPT found in Build 3, and the on-screen controls.
func _check_build_3_findings() -> void:
	var life: Life = main.life
	# Two springs: the nearer one has no way to it.
	var w := WorldState.new()
	w.add_source("near", Vector2(5, 0))
	w.add_source("far", Vector2(-12, 0))
	w.find_path = func(from: Vector2, to: Vector2) -> PackedVector2Array:
		return PackedVector2Array() if to.x > 0 else PackedVector2Array([from, to])
	w.add_person("p", "Test", 0, Vector2.ZERO, 70)
	w.advance(30)
	check(w.events.size() == 1 and w.events[0].source == "far", "an unreachable spring does not block a reachable one")

	# Both in reach; the one being used disappears mid-drink.
	var d := WorldState.new()
	var first := d.add_source("a", Vector2(0.5, 0))
	d.add_source("b", Vector2(1.5, 0))
	var p := d.add_person("p", "Test", 0, Vector2.ZERO, 70)
	for i in 10:
		d.step()
		if p.activity == "drinking":
			break
	first.available = false
	for i in 3:
		d.step()
	check(p.activity != "drinking" and d.events.is_empty(), "losing the spring mid-drink cancels that drink")
	d.advance(20)
	check(d.events.size() == 1 and d.events[0].source == "b", "they then drink from the other one, as a new action")

	await tap(KEY_TAB)
	await click(main.ui.play_button)
	var minute := life.state.minute
	await frames(90)
	check(not life.running and life.state.minute == minute, "clicking Pause stops time")
	await click(main.ui.step_button)
	check(life.state.minute == minute + 1, "clicking Step moves one minute")
	await click(main.ui.faster_button)
	check(life.speed_index == 1, "clicking Faster speeds up time")
	await click(main.ui.slower_button)
	await click(main.ui.play_button)
	check(life.running and life.speed_index == 0, "clicking Slower and Play restores normal time")

	await tap(KEY_F)
	check(life.following, "F starts following")
	await hold(KEY_D, 30)
	var focus: Vector3 = main.god.focus
	await frames(30)
	check(not life.following and main.god.focus.distance_to(focus) < 0.01 and focus.distance_to(life.selected.position) > 2.0,
		"panning lets go of the person and the camera stays put")
	await click(main.ui.follow_button)
	check(life.following, "clicking Follow follows again")
	await shot("12_controls")
	await click(main.ui.close_button)
	check(life.selected == null and not life.following, "clicking Close puts the card away")
	await tap(KEY_F)
	await tap(KEY_TAB)
	check(not life.following, "going back to your body ends the follow")
	life.selected = null

## Time, age, thirst and drinking.
func _check_life() -> void:
	var w := WorldState.new()
	w.add_source("s", Vector2(10, 0))
	var p := w.add_person("p", "Test", -9124, Vector2.ZERO, 58)
	check(w.age(p) == 24, "age comes from the birth date")
	w.advance(19)
	check(p.thirst == 59 and w.is_idling(p), "thirst builds slowly")
	w.advance(1)
	check(p.thirst == 60 and p.activity == "walking to water", "a thirsty person sets off for water")
	w.advance(20)
	check(w.events.size() == 1 and w.events[0].after == w.events[0].before - 45, "they drink once and feel it")
	w.advance(1440)
	check(w.age(p) == 25, "they are a year older on their birthday")
	var dry := WorldState.new()
	dry.add_source("s", Vector2(3, 0)).available = false
	var q := dry.add_person("q", "Dry", 0, Vector2.ZERO, 70)
	dry.advance(30)
	check(dry.events.is_empty() and q.activity == "looking for water", "no water means no pretend drinking")

	# And the real person in the real world.
	await tap(KEY_TAB)
	var life: Life = main.life
	await tap(KEY_F)
	# Panels update on drawn frames, which lag behind on slow machines.
	await get_tree().process_frame
	await get_tree().process_frame
	check(life.selected != null and main.ui.person_card.visible, "F follows a person and shows who they are")
	var before := life.state.events.size()
	life.state.people[0].thirst = 70
	if life.state.people[0].activity == "going home":
		life.state.people[0].activity = "idle"
	life.speed_index = 1
	var furthest := 0.0
	var from: Vector2 = life.state.people[0].position
	for i in 900:
		await get_tree().process_frame
		furthest = maxf(furthest, from.distance_to(life.state.people[0].position))
		if life.state.events.size() > before:
			break
	check(life.state.events.size() > before and furthest > 3.0, "Mara walks to the spring and drinks (walked %.0f m)" % furthest)
	life.speed_index = 0
	main.god.distance = 10.0
	main.god.pitch = 0.45
	await frames(30)
	await shot("8_mara")
	var view := life.views[0]
	check(main.person_at(main.god.camera.unproject_position(view.global_position + Vector3(0, 1, 0))) == view, "clicking on her selects her")
	await tap(KEY_T)
	var minute := life.state.minute
	await frames(120)
	check(life.state.minute == minute, "T stops time")
	await tap(KEY_Y)
	check(life.state.minute == minute + 1, "Y steps one minute")
	await tap(KEY_T)
	life.state.minute = 18 * 60 + 5
	await frames(10)
	await shot("9_evening")
	life.state.minute = 23 * 60
	await frames(10)
	await shot("10_night")
	life.state.minute = 10 * 60
	life.following = false
	life.selected = null
	await tap(KEY_TAB)

## Hunger, a second person, and a world that survives closing the game.
func _check_food_and_saving() -> void:
	var life: Life = main.life
	check(life.views.size() == 2 and life.state.people[1].name == "Ivo", "two people share the world")
	var w := WorldState.new()
	w.add_source("w", Vector2(5, 0))
	w.add_source("f", Vector2(-5, 0), "food")
	var p := w.add_person("p", "Test", 0, Vector2.ZERO, 65, 70)
	w.advance(60)
	var kinds := w.events.map(func(e): return e.type)
	check(kinds == ["drank", "ate"], "someone thirsty and hungry drinks first, then eats %s" % str(kinds))

	# The real people, left to themselves.
	life.state.people[1].hunger = 80
	var seen := func(): return life.state.events.any(func(e): return e.person == "person-2" and e.type == "ate")
	for i in 120:
		if seen.call():
			break
		life.state.advance(1)
	check(seen.call(), "Ivo finds the berries and eats")

	var copy := WorldState.new()
	copy.add_person("p", "Test", 0, Vector2.ZERO, 0)
	copy.add_source("w", Vector2(5, 0))
	copy.add_source("f", Vector2(-5, 0), "food")
	var text := JSON.stringify(w.to_dict())
	check(copy.apply_dict(JSON.parse_string(text)) and JSON.stringify(copy.to_dict()) == text, "a saved world loads back exactly")
	check(not copy.apply_dict({"version": 99}) and copy.minute == w.minute, "an unknown save is refused, not half-loaded")

	await tap(KEY_ESCAPE)
	var minute: int = life.state.minute
	var spot: Vector3 = main.player.position
	check(life.saves.read().get("minute", 0) == minute, "pausing saves the world")
	life.state.minute += 500
	main.player.position += Vector3(3, 0, 0)
	main.load_world()
	check(life.state.minute == minute and main.player.position.distance_to(spot) < 0.01, "loading restores the time and where you stood")
	main.save_world()
	var broken := FileAccess.open(life.saves.path, FileAccess.WRITE)
	broken.store_string("{ not a save")
	broken.close()
	check(life.saves.read().get("minute", 0) == minute, "a damaged save falls back to the backup")
	await tap(KEY_ESCAPE)

	await tap(KEY_TAB)
	await tap(KEY_N)
	await tap(KEY_N)
	life.speed_index = 0
	main.god.focus = life.views[1].position
	life.following = false
	life.selected = life.views[1]
	main.god.focus = Vector3((life.state.sources[1].position as Vector2).x, 0, (life.state.sources[1].position as Vector2).y)
	main.god.distance = 12.0
	main.god.pitch = 0.95
	life.state.minute = 12 * 60
	await frames(30)
	await shot("11_berries")
	main.god.distance = 45.0
	await tap(KEY_TAB)

## Sleep: bedtime, waking, interruption, saving mid-sleep, and a week left alone.
func _check_rest() -> void:
	var w := WorldState.new()
	w.add_source("w", Vector2(10, 0))
	var early := w.add_person("a", "Early", 0, Vector2.ZERO, 0, 0, 30)
	var late := w.add_person("b", "Late", 0, Vector2.ZERO, 0, 0, 5)
	w.minute = 21 * 60
	early.tiredness = 70
	late.tiredness = 30
	w.step()
	check(early.activity == "sleeping" and late.activity != "sleeping", "at night the tired one sleeps and the rested one stays up")
	var copy := WorldState.new()
	copy.add_person("a", "Early", 0, Vector2.ZERO, 0)
	copy.add_person("b", "Late", 0, Vector2.ZERO, 0)
	w.advance(100)
	var text := JSON.stringify(w.to_dict())
	copy.apply_dict(JSON.parse_string(text))
	check(copy.people[0].activity == "sleeping" and JSON.stringify(copy.to_dict()) == text, "a sleeper is still asleep after saving and loading")
	w.advance(600)
	copy.advance(600)
	var slept := func(world: WorldState): return world.events.filter(func(e): return e.type == "slept" and e.person == "a")
	check(slept.call(w).size() == 1 and JSON.stringify(slept.call(w)) == JSON.stringify(slept.call(copy)),
		"the night passes midnight and records one sleep, the same after reloading")
	check(early.activity != "sleeping" and early.tiredness <= Tuning.WAKE_TIRED + 10, "they get up in the morning, rested")
	var event: Dictionary = slept.call(w)[0]
	check(event.cause == "night" and event.woke == "rested" and event.has_all(["x", "z"]), "the record says why and where")

	var old := WorldState.new()
	old.add_person("p", "Test", 0, Vector2.ZERO, 0, 0, 33)
	check(old.apply_dict({"version": 1, "minute": 600, "people": [{"id": "p", "x": 1.0, "z": 2.0, "thirst": 5}], "events": []})
		and old.people[0].tiredness == 33 and old.people[0].activity == "idle", "a save from the last build still loads")

	# Woken by thirst, drinks, goes back to bed.
	var t := WorldState.new()
	t.add_source("w", Vector2(6, 0))
	var p := t.add_person("p", "Test", 0, Vector2.ZERO, 0, 0, 80)
	t.minute = 22 * 60
	t.advance(60)
	p.thirst = 90
	t.advance(40)
	var kinds := t.events.map(func(e): return e.type)
	check(kinds == ["slept", "drank"] and p.activity == "sleeping" and t.events[0].woke == "thirst",
		"strong thirst wakes them, and they go back to bed %s" % str(kinds))
	t.sources[0].available = false
	p.thirst = 95
	t.advance(60)
	check(p.activity == "sleeping" and t.events.size() == 2, "with no water anywhere they do not keep waking")

	# Home cut off: sleep where they are.
	var cut := WorldState.new()
	cut.find_path = func(_from: Vector2, _to: Vector2) -> PackedVector2Array: return PackedVector2Array()
	var q := cut.add_person("q", "Cut", 0, Vector2.ZERO, 0, 0, 95)
	q.position = Vector2(30, 0)
	cut.step()
	check(q.activity == "sleeping" and q.target == "ground" and q.position == Vector2(30, 0), "with no way home they sleep where they are")

	# The real island, a week unattended.
	var life: Life = main.life
	var real := life.state
	var before := real.events.size()
	var nights := {"person-1": 0, "person-2": 0}
	var worst := 0
	for i in 7 * 1440:
		real.step()
		for person in real.people:
			worst = maxi(worst, maxi(person.thirst, person.hunger))
	for e in real.events.slice(before):
		if e.type == "slept":
			nights[e.person] += 1
	check(nights["person-1"] >= 6 and nights["person-2"] >= 6 and worst < 100,
		"a week alone: both sleep nightly (%s) and nobody is left starving (worst need %d)" % [str(nights), worst])

	# And what you see.
	real.minute = real.day() * 1440 + 23 * 60  # later, never earlier: screenshots show dates
	for person in real.people:
		person.thirst = 0
		person.hunger = 0
		person.tiredness = 80
	real.advance(120)
	await tap(KEY_TAB)
	life.selected = life.views[0]
	life.following = true
	main.god.distance = 11.0
	main.god.pitch = 0.9
	await frames(60)
	check(life.views[0].body.rotation.x < -1.4 and life.views[0].label.text.ends_with("(asleep)"), "a sleeper is seen lying down")
	check("Because it is night" in life.describe(life.selected), "the card says why")
	await shot("13_asleep")
	await tap(KEY_ESCAPE)
	check(main.mode == main.Mode.GOD and life.selected == null, "Esc closes the card without pausing")
	await tap(KEY_ESCAPE)
	check(main.mode == main.Mode.PAUSED, "a second Esc pauses")
	await tap(KEY_ESCAPE)
	await tap(KEY_TAB)
	real.minute = (real.day() + 1) * 1440 + 10 * 60

## Two identical worlds: one carries on, the other is saved and reloaded first.
func _twin(source_of_paths: Callable, spot: Vector2) -> WorldState:
	var w := WorldState.new()
	w.find_path = source_of_paths
	w.add_source("w", spot + Vector2(9, 4))
	w.add_source("f", spot + Vector2(-8, 3), "food")
	var p := w.add_person("a", "A", 0, spot, 0, 0, 80)
	p.position = spot + Vector2(11, 9)
	w.add_person("b", "B", 0, spot, 40, 45, 50)
	w.minute = 21 * 60 - 1
	return w

func _same_after_reload(paths: Callable, spot: Vector2, after: int, thirsty_later: bool) -> Array:
	var on := _twin(paths, spot)
	on.advance(after)
	var back := _twin(paths, spot)
	back.apply_dict(JSON.parse_string(JSON.stringify(on.to_dict())))
	var doing: String = on.people[0].activity
	if thirsty_later:
		on.people[0].thirst = 84
		back.people[0].thirst = 84
	var same := true
	for i in 600:
		on.step()
		back.step()
		if JSON.stringify(on.to_dict()) != JSON.stringify(back.to_dict()):
			same = false
			break
	return [same, doing, on.events]

func _check_continuity() -> void:
	var real: WorldState = main.life.state
	var open := Vector2.ZERO
	var found: Array = main.life.navigation.path(Vector2(8, 3), Vector2(-7, -5))
	check(not found.is_empty(), "the island has a route to test with")
	if not found.is_empty():
		open = found[found.size() / 2].round()
	var straight := func(from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([from, to])
	for paths in [["open ground", straight, Vector2.ZERO], ["the island", real.find_path, open]]:
		var walking := _same_after_reload(paths[1], paths[2], 3, false)
		check(walking[0] and walking[1] == "walking home to sleep", "%s: saved mid-walk, the next ten hours play out the same (%s)" % [paths[0], walking[1]])
		var asleep := _same_after_reload(paths[1], paths[2], 60, true)
		var drank: bool = asleep[2].any(func(e): return e.type == "drank" and e.person == "a")
		check(asleep[0] and asleep[1] == "sleeping" and drank, "%s: saved asleep, then woken by thirst, plays out the same" % paths[0])
	await get_tree().process_frame

## Clicking a spring or bush.
func _check_places() -> void:
	var life: Life = main.life
	var state := life.state
	var mara: Dictionary = state.people[0]
	mara.need = "thirst"
	mara.target = "spring-1"
	mara.activity = "walking to water"
	var said := "\n".join(state.place_lines("spring-1"))
	check(said.begins_with("Spring") and "Mara is on the way, because of thirst" in said and "Never runs out" in said, "the spring says who is coming and why")
	check(state.place_lines("nothing").is_empty(), "an unknown place says nothing")
	mara.need = ""
	mara.target = ""
	mara.activity = "idle"
	life.running = false
	for v in life.views:
		v.snap()
	await tap(KEY_TAB)
	main.god.focus = life.place_position(state.sources[1])
	main.god.distance = 16.0
	main.god.pitch = 1.0
	for p in state.people:
		p.position = (state.sources[1].position as Vector2) + Vector2(25, 25)
	for v in life.views:
		v.snap()
	await frames(20)
	var at: Vector2 = main.god.camera.unproject_position(life.place_position(state.sources[1]) + Vector3(0, 0.4, 0))
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		get_viewport().push_input(e, true)
		await frames(3)
	await get_tree().process_frame
	await get_tree().process_frame
	check(life.selected_place == "berries-1" and main.ui.person_card.visible and "Berry bush" in main.ui.person_text.text
		and not main.ui.follow_button.visible and life.marker.visible, "clicking the bush opens its card and marks it")
	await shot("14_place")
	await tap(KEY_ESCAPE)
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.mode == main.Mode.GOD and life.selected_place == "" and not life.marker.visible, "Esc closes the place card")
	await tap(KEY_B)
	check(life.selected_place == "spring-1" and main.god.focus.distance_to(life.place_position(state.sources[0])) < 1.0, "B looks at the spring")
	await tap(KEY_N)
	check(life.selected != null and life.selected_place == "", "choosing a person puts the place away")
	life.clear_selection()
	life.running = true
	await tap(KEY_TAB)

## Two hungry people standing at a bush with one serving left.
func _last_berry() -> WorldState:
	var w := WorldState.new()
	var bush := w.add_source("f", Vector2(6, 0), "food")
	bush.stock = 1
	bush.regrow_at = w.minute + Tuning.BERRY_REGROW
	w.add_person("a", "A", 0, Vector2.ZERO, 0, 70)
	w.add_person("b", "B", 0, Vector2.ZERO, 0, 70)
	return w

## Berries run out and ripen again.
func _check_berries() -> void:
	var w := _last_berry()
	var bush: Dictionary = w.sources[0]
	var a: Dictionary = w.people[0]
	var b: Dictionary = w.people[1]
	for i in 20:
		w.step()
		if a.activity == "eating":
			break
	check(a.activity == "eating" and b.activity == "eating" and bush.stock == 1, "setting out and starting to eat take nothing yet")
	w.advance(10)
	check(bush.stock == 0 and w.events.size() == 1 and w.events[0].person == "a" and b.hunger >= 70,
		"the last serving feeds one person, once")
	w.advance(10)
	check(b.position.distance_to(b.home) <= Tuning.REACH and b.activity == "looking for food" and bush.stock == 0,
		"the other goes home to wait (%s)" % b.activity)
	check("none is ripe" in w.why_text(b), "their card says why")
	var said := "\n".join(w.place_lines("f"))
	check("Picked bare" in said and "Next ripens: " in said, "a bare bush says so and when it ripens")

	var ripe_at: int = bush.regrow_at
	w.advance(ripe_at - w.minute - 1)
	check(bush.stock == 0 and w.events.size() == 1, "nothing ripens early")
	w.advance(60)
	check(w.events.size() == 2 and w.events[1].person == "b" and w.events[1].after == w.events[1].before - 50, "when one ripens the one who waited eats it")
	w.advance(Tuning.BERRY_REGROW * (Tuning.BERRY_STOCK + 1))
	check(bush.stock <= bush.capacity and bush.stock > 0, "it fills again, never past full")

	# Saved mid-meal, and saved with the bush bare: both carry on like the world never closed.
	for after in [6, 25]:
		var on := _last_berry()
		on.advance(after)
		var back := _last_berry()
		back.apply_dict(JSON.parse_string(JSON.stringify(on.to_dict())))
		var doing: String = "%s/%s, %d left" % [on.people[0].activity, on.people[1].activity, on.sources[0].stock]
		var same := true
		for i in Tuning.BERRY_REGROW + 120:
			on.step()
			back.step()
			if JSON.stringify(on.to_dict()) != JSON.stringify(back.to_dict()):
				same = false
				break
		check(same and on.events.size() >= 2, "reloaded after %d minutes (%s) plays out the same through regrowth" % [after, doing])

	var old := _last_berry()
	check(old.apply_dict({"version": 1, "minute": 600, "people": [], "events": []})
		and old.sources[0].stock == Tuning.BERRY_STOCK and old.sources[0].regrow_at == 0, "an older save loads with a full bush")
	check(not old.apply_dict({"version": 1, "minute": 900, "people": [], "sources": [{"id": "f"}]}) and old.minute == 600,
		"a save with a damaged bush record is refused, not half-loaded")

	# And what you see.
	var life: Life = main.life
	var real := life.state
	var source: Dictionary = real.sources[1]
	var node: MeshInstance3D = life.bushes["berries-1"].node
	life.running = false
	await tap(KEY_TAB)
	source.stock = 0
	source.regrow_at = real.minute + 300
	life.select_place("berries-1")
	main.god.focus = life.place_position(source)
	main.god.distance = 9.0
	main.god.pitch = 0.8
	await frames(20)
	await get_tree().process_frame
	await get_tree().process_frame
	check(node.mesh == life.bushes["berries-1"].bare and "Picked bare" in main.ui.person_text.text, "the picked bush looks bare and its card agrees")
	await shot("15_bare")
	source.stock = source.capacity
	source.regrow_at = 0
	await get_tree().process_frame
	await get_tree().process_frame
	check(node.mesh == life.bushes["berries-1"].ripe and "3 of 3" in main.ui.person_text.text, "the berries come back")
	await shot("16_ripe")

	# Places that are not there.
	life.select_place("gone")
	check(life.selected_place == "", "an unknown place cannot be selected")
	life.selected_place = "gone"
	await get_tree().process_frame
	await get_tree().process_frame
	check(life.selected_place == "" and not main.ui.person_card.visible and not life.marker.visible, "a removed place takes its card and ring with it")
	var kept := real.sources
	var none: Array[Dictionary] = []
	real.sources = none
	await tap(KEY_B)
	check(life.selected_place == "" and life.next_place() == null, "B does nothing when there are no places")
	real.sources = kept
	life.running = true
	await tap(KEY_TAB)

## A person with nothing pressing, in a plain world with two places to walk to.
func _leisure(people := 1) -> WorldState:
	var w := WorldState.new()
	w.add_landmark("shore", Vector2(9, 0), "walking to the water's edge", "watching the water")
	w.add_landmark("trees", Vector2(0, -7), "walking to the trees", "looking at the trees")
	for i in people:
		w.add_person(["a", "b"][i], ["A", "B"][i], 0, Vector2.ZERO, 0)
	return w

## Needs and tiredness held at nothing, so only idle behaviour happens.
func _rested_step(w: WorldState) -> void:
	for p in w.people:
		p.thirst = 0
		p.hunger = 0
		p.tiredness = 0
	w.step()

## What they do between needs.
func _check_idle() -> void:
	var w := _leisure()
	var p: Dictionary = w.people[0]
	var seen := {}
	var lengths: Array[int] = []
	var spell := 0
	var was: String = p.activity
	var furthest_step := 0.0
	var night_walks := 0
	for i in 5 * 1440:
		var from: Vector2 = p.position
		var night_before := w.is_night()
		_rested_step(w)
		furthest_step = maxf(furthest_step, from.distance_to(p.position))
		if p.activity != was:
			if spell > 0 and was in ["sitting", "looking around", "watching the water", "looking at the trees"]:
				lengths.append(spell)
			if night_before and w.is_night() and String(p.activity).begins_with("walking to the "):
				night_walks += 1
			spell = 0
			was = p.activity
		spell += 1
		seen[p.activity] = seen.get(p.activity, 0) + 1
	check(seen.has_all(["sitting", "looking around", "watching the water", "looking at the trees", "walking to the water's edge", "going home"]),
		"with nothing pressing they sit, look around and take walks %s" % str(seen.keys()))
	check(lengths.min() >= Tuning.IDLE_MIN and lengths.max() <= Tuning.IDLE_MAX + 1,
		"each spell is held for a while (%d to %d minutes)" % [lengths.min(), lengths.max()])
	check(furthest_step <= Tuning.WALK_SPEED + 0.01 and night_walks == 0 and w.events.is_empty(), "no jumps, no night walks, no history entries")

	var blocked := _leisure()
	blocked.find_path = func(from: Vector2, to: Vector2) -> PackedVector2Array:
		return PackedVector2Array() if to != Vector2.ZERO else PackedVector2Array([from, to])
	var strayed := false
	for i in 1440:
		_rested_step(blocked)
		strayed = strayed or blocked.people[0].position != Vector2.ZERO
	check(not strayed and blocked.is_idling(blocked.people[0]), "a place they cannot reach is never set out for")

	# Needs and bedtime take over on the next minute.
	var cases := [["thirst", 60, "walking to water"], ["hunger", 60, "walking to food"], ["tiredness", Tuning.EXHAUSTED, "sleeping"]]
	for c in cases:
		for stage in ["sitting", "walking to the water's edge"]:
			var t := _leisure()
			t.add_source("w", Vector2(-9, 0))
			t.add_source("f", Vector2(-9, 3), "food")
			var q: Dictionary = t.people[0]
			for i in 3000:
				_rested_step(t)
				if q.activity == stage:
					break
			var started: bool = q.activity == stage
			q[c[0]] = c[1]
			t.step()
			var got: String = q.activity
			check(started and (got == c[2] or (c[0] == "tiredness" and got == "walking home to sleep")), "%s interrupts %s (%s)" % [c[0], stage, got])

	# One person's choices do not depend on who else is there.
	var alone := _leisure(1)
	var pair := _leisure(2)
	var independent := true
	var differ := false
	for i in 1440:
		_rested_step(alone)
		pair.met["a|b"] = pair.minute + 1  # they have just met, so neither stops for the other
		_rested_step(pair)
		independent = independent and alone.people[0].activity == pair.people[0].activity and alone.people[0].position == pair.people[0].position
		differ = differ or pair.people[0].activity != pair.people[1].activity
	check(independent and differ, "two people pass the time independently")

	for stage in ["sitting", "walking to the water's edge", "watching the water", "going home"]:
		var on := _leisure(2)
		for i in 4000:
			on.step()
			if on.people[0].activity == stage:
				break
		on.step()
		var doing: String = on.people[0].activity
		var back := _leisure(2)
		back.apply_dict(JSON.parse_string(JSON.stringify(on.to_dict())))
		var same := true
		for i in 600:
			on.step()
			back.step()
			if JSON.stringify(on.to_dict()) != JSON.stringify(back.to_dict()):
				same = false
				break
		check(same and doing == stage, "saved while %s plays out the same after reloading" % doing)

	# On the real island.
	var life: Life = main.life
	var real := life.state
	var spots := real.landmarks.map(func(l): return l.id)
	check(spots == ["shore", "trees"], "the island has places to walk to %s" % str(spots))
	var shore: Vector2 = real.landmarks[0].position
	var to_water := shore.direction_to(WorldTerrain.LAKE) * 3.0
	check(main.terrain.height_at(shore.x + to_water.x, shore.y + to_water.y) < WorldTerrain.WATER_LEVEL, "the water's edge is beside the water")
	var mara: Dictionary = real.people[0]
	life.running = false
	await tap(KEY_TAB)
	for pose in [["sitting", mara.home, "17_sitting"], ["watching the water", real.landmarks[0].position, "18_shore"]]:
		mara.position = pose[1]
		mara.activity = pose[0]
		mara.need = ""
		mara.target = "" if pose[0] == "sitting" else "shore"
		mara.timer = 30
		mara.path = PackedVector2Array()
		life.views[0].snap()
		life.selected = life.views[0]
		life.following = true
		main.god.distance = 7.0
		main.god.pitch = 0.6
		var yaw: float = main.god.yaw
		main.god.yaw = life.views[0].body.rotation.y + 1.9  # three-quarter view, so the pose shows
		await frames(60)
		var said := life.describe(life.selected)
		check("Nothing needs doing" in said and (pose[0] as String).substr(1) in said, "the card says they are %s" % pose[0])
		if pose[0] == "sitting":
			check(life.views[0].body.position.y < -0.6, "a sitting person is seen sitting")
		await shot(pose[2])
		main.god.yaw = yaw
	await frames(60)
	check(mara.timer == 30, "a spell does not run down while time is stopped")
	life.clear_selection()
	life.running = true
	await tap(KEY_TAB)

## Damaged saves: refused whole, and never overwritten.
## Two who have met, some hours on, standing apart from the cooldown's point of view.
func _remembering(gap := 3.0) -> WorldState:
	var w := _company()
	for i in Tuning.GREET_MINUTES + 1:
		w.step()
	w.advance(Tuning.HAIL_AFTER + 10)
	w.events.clear()
	for who in w.knows:
		for whom in w.knows[who]:
			w.knows[who][whom].hailed = 0
	var a: Dictionary = w.people[0]
	var b: Dictionary = w.people[1]
	for p in w.people:
		p.thirst = 0
		p.hunger = 0
		p.tiredness = 0
		p.activity = "idle"
		p.timer = 0
	b.position = a.position + Vector2(gap, 0)
	b.home = b.position
	return w

## Remembering someone changes what a person does later.
func _check_memories() -> void:
	# The same moment twice over; only whether they have met differs.
	var known := _remembering()
	var strangers := _remembering()
	strangers.knows.clear()
	known.add_source("w", Vector2(40, 0))
	strangers.add_source("w", Vector2(40, 0))
	for w in [known, strangers]:
		w.knows.erase("b")
		w.people[1].thirst = 70
		w.step()
	var a: Dictionary = known.people[0]
	var b: Dictionary = known.people[1]
	check(a.hail_left > 0 and a.hail_to == "b" and _hails(known).size() == 1, "someone who remembers him stops to wave")
	check(strangers.people[0].hail_left == 0 and strangers.events.is_empty(), "someone who does not just carries on")
	check(b.activity == strangers.people[1].activity and b.position == strangers.people[1].position and b.hail_left == 0,
		"the one waved at is not held up")
	check("remember meeting B" in known.why_text(a), "the card says why: " + known.why_text(a))
	check(known.recent_lines("a")[0].begins_with("Waved to B") and known.recent_lines("b").is_empty(), "only the one who waved records it")
	var saved := JSON.stringify(known.to_dict())
	var again := _company()
	again.add_source("w", Vector2(40, 0))
	check(again.apply_dict(JSON.parse_string(saved)) and again.people[0].hail_left == a.hail_left, "a save made mid-wave loads")
	for w in [known, again]:
		for i in Tuning.HAIL_MINUTES + 2:
			w.step()
	check(a.hail_left == 0 and _hails(known).size() == 1 and _hails(again).size() == 1, "the wave ends, and loading does not repeat it")

	var cut := _remembering()
	cut.step()
	cut.add_source("w", Vector2(40, 0))
	cut.people[0].thirst = 70
	cut.step()
	check(cut.people[0].hail_left == 0 and cut.people[0].need == "thirst", "a need comes before waving")
	var led := _remembering()
	led.possess("a")
	led.step()
	check(_hails(led).filter(func(e): return e.person == "a").is_empty(), "nobody waves on behalf of the person you lead")
	var far := _remembering(Tuning.NOTICE + 2.0)
	far.step()
	var walled := _remembering()
	walled.find_path = func(_from: Vector2, _to: Vector2) -> PackedVector2Array: return PackedVector2Array()
	walled.step()
	check(_hails(far).is_empty() and _hails(walled).is_empty(), "no wave from too far off, or with no way between")

	var old: Dictionary = JSON.parse_string(JSON.stringify(_remembering().to_dict()))
	var first := _company()
	first.step()
	for i in Tuning.GREET_MINUTES:
		first.step()
	var before_memories: Dictionary = JSON.parse_string(JSON.stringify(first.to_dict()))
	before_memories.erase("knows")
	var upgraded := _company()
	check(upgraded.apply_dict(before_memories) and upgraded.knows.a.has("b") and upgraded.knows.b.has("a"),
		"a save from before memories remembers the meetings in its history")
	var emptied := _company()
	old.events = []
	check(emptied.apply_dict(old) and emptied.knows.a.has("b"), "and memories outlast the event history")
	old.knows.a.b.minute = "then"
	check(not _company().apply_dict(old), "a damaged memory refuses the save")

## A failure part way through New World must leave the newest world as the one that loads.
func _check_retire_failures() -> void:
	var saves := SaveGame.new()
	saves.path = "user://selftest_retire.json"
	var names := ["", ".bak", ".tmp", ".old", ".old.bak", ".old-2", ".old-2.bak"]
	var real_copy := saves.copy
	var real_remove := saves.remove
	for broken in ["the first copy", "the second copy", "removing the backup", "removing the save"]:
		for suffix in names:
			DirAccess.remove_absolute(saves.path + suffix)
		saves.write({"world": "older"})
		saves.write({"world": "newer"})
		var count := [0]
		var fail_at := 1 if broken in ["the first copy", "removing the backup"] else 2
		var failing := func(real: Callable) -> Callable:
			return func(a: String, b := "") -> int:
				count[0] += 1
				if count[0] == fail_at:
					return ERR_CANT_CREATE
				return real.call(a) if b == "" else real.call(a, b)
		saves.copy = failing.call(real_copy) if broken.ends_with("copy") else real_copy
		saves.remove = failing.call(real_remove) if broken.begins_with("removing") else real_remove
		check(not saves.retire() and saves.read().get("world") == "newer", "if %s fails, the newest world still loads" % broken)
	saves.copy = real_copy
	saves.remove = real_remove
	for suffix in names:
		DirAccess.remove_absolute(saves.path + suffix)
	# A leftover backup with no partner is not written over.
	var orphan := FileAccess.open(saves.path + ".old.bak", FileAccess.WRITE)
	orphan.store_string("orphan")
	orphan.close()
	saves.write({"world": "mine"})
	check(saves.retire() and FileAccess.get_file_as_string(saves.path + ".old.bak") == "orphan"
		and "mine" in FileAccess.get_file_as_string(saves.path + ".old-2"), "a leftover archive is left alone")
	for suffix in names:
		DirAccess.remove_absolute(saves.path + suffix)

## On the island: she remembers him and waves as he goes by.
func _check_wave_on_screen() -> void:
	var life: Life = main.life
	var island := life.state
	var before := island.to_dict()
	main.set_mode(main.Mode.GOD)
	life.running = false
	var mara: Dictionary = island.people[0]
	var ivo: Dictionary = island.people[1]
	for p in island.people:
		p.thirst = 0
		p.hunger = 0
		p.tiredness = 0
		p.activity = "idle"
		p.need = ""
		p.path = PackedVector2Array()
		p.hail_left = 0
		p.timer = 0
	ivo.position = mara.position + Vector2(2.5, 0)
	island.met = {"person-1|person-2": island.minute}
	island.knows = {"person-1": {"person-2": {"event": 1, "minute": island.minute - 100, "where": "by the berry bush", "hailed": 0}}}
	island.step()
	for v in life.views:
		v.snap()
	life.selected = life.views[0]
	main.god.focus = life.views[0].position
	main.god.distance = 14.0
	life.running = true
	await frames(40)
	life.running = false
	check(mara.hail_left > 0 and ivo.hail_left == 0, "she waves on the island, and he need not answer")
	var facing := -life.views[0].body.global_basis.z
	check(facing.dot((life.views[1].position - life.views[0].position).normalized()) > 0.9, "turned toward him")
	check("Waving to Ivo" in main.ui.person_text.text, "the card says she is waving")
	await shot("23_wave")
	# The gesture itself, close up and without the card.
	life.selected = null
	var distance: float = main.god.distance
	main.god.distance = 7.0
	life.running = true
	await frames(30)
	life.running = false
	await shot("24_wave_close")
	life.selected = life.views[0]
	main.god.distance = distance
	island.apply_dict(JSON.parse_string(JSON.stringify(before)))
	for v in life.views:
		v.snap()
	life.clear_selection()
	main.god.distance = 55.0
	life.running = true
	main.set_mode(main.Mode.WALK)

## One person, needing nothing, a few minutes before the first rain, with a tree to the east.
func _rainy(tree := true) -> WorldState:
	var w := _leisure()
	w.landmarks.clear()
	if tree:
		w.add_tree(Vector2(10, 0))
	w.minute = w.rain_spell(0).x - 1
	return w

func _check_rain() -> void:
	var w := _rainy()
	var spell := w.rain_spell(0)
	var daytime := true
	for d in 400:
		var s := w.rain_spell(d)
		daytime = daytime and s.x >= d * 1440 + 9 * 60 and s.y <= d * 1440 + 19 * 60 and s.y - s.x >= 60
	check(daytime and spell == _rainy().rain_spell(0) and spell.x == Tuning.RAIN_FIRST, "one spell of rain a day, by day, the same every time, the first in late morning")
	var p: Dictionary = w.people[0]
	_rested_step(w)
	check(w.is_raining() and p.wet == Tuning.WET_RATE, "in the open you get wet")
	while p.wet < Tuning.WET_SEEK - Tuning.WET_RATE:
		_rested_step(w)
	check(p.need != "shelter", "a little rain is put up with")
	_rested_step(w)
	check(p.activity == "walking to shelter" and "raining" in w.why_text(p), "wet enough, they make for a tree and say why")
	for i in 12:
		_rested_step(w)
	var arrived: int = p.wet
	_rested_step(w)
	check(p.activity == "sheltering" and w.covered(p.position) and p.wet == arrived - 1, "under the tree they dry while it pours")
	var kept := w.events.filter(func(e): return e.type == "sheltered")
	check(kept.size() == 1 and w.recent_lines("a")[0].begins_with("Took shelter under a tree"), "taking shelter is remembered once")
	while w.is_raining():
		_rested_step(w)
	check(p.need == "" and p.activity != "sheltering", "when it stops they get on with things")

	# Thirst comes before staying dry.
	w = _rainy()
	w.add_source("s", Vector2(-6, 0))
	p = w.people[0]
	for i in 35:
		_rested_step(w)
	check(p.activity == "sheltering", "sheltering")
	p.thirst = 70
	p.tiredness = 0
	w.step()
	check(p.need == "thirst" and p.activity == "walking to water", "thirst takes them out into the rain")

	# Nowhere to go is not a trap.
	w = _rainy(false)
	p = w.people[0]
	_rested_step(w)
	while w.minute < w.rain_spell(0).y - 1:
		_rested_step(w)
	check(p.need != "shelter" and p.wet > Tuning.WET_SEEK, "with no tree they just get wet and carry on")
	_rested_step(w)
	var soaked: int = p.wet
	_rested_step(w)
	check(p.wet == soaked - 1, "and dry once it stops")

	# Reload part way there, and under the tree.
	for after in [20, 40]:
		w = _rainy()
		for i in after:
			w.step()
		var copy := _rainy()
		var loaded := copy.apply_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
		for i in 600:
			w.step()
			copy.step()
		check(loaded and _facts(w) == _facts(copy) and w.people[0].wet == copy.people[0].wet and w.people[0].position.distance_to(copy.people[0].position) < 0.01,
			"a save %d minutes into the rain plays on the same" % after)

	var data := _rainy().to_dict()
	data.people[0].erase("wet")
	data.people[0].erase("spot_x")
	data.people[0].erase("spot_z")
	check(_rainy().apply_dict(data), "a world saved before rain still loads")
	data.people[0].wet = "very"
	check(not _rainy().apply_dict(data), "a damaged wetness is refused")

	# A wave under way is not swallowed by a greeting, and keeps its cause.
	w = _remembering()
	w.met.clear()
	var a: Dictionary = w.people[0]
	var b: Dictionary = w.people[1]
	b.tiredness = 0
	a.hail_to = b.id
	a.hail_left = Tuning.HAIL_MINUTES
	w.step()
	check(a.activity != "greeting" and a.hail_left == Tuning.HAIL_MINUTES - 1, "a wave is finished before anyone stops to greet")
	w = _remembering()
	for i in 3:
		w.step()
	var waves := _hails(w)
	check(not waves.is_empty() and waves[0].cause_event == w.knows[waves[0].person][waves[0].other].event and waves[0].cause_event > 0, "a wave records the meeting that caused it")

## The island's own trees, in its first rain.
func _check_rain_on_island() -> void:
	var life: Life = main.life
	var island := life.state
	var before := island.to_dict()
	main.set_mode(main.Mode.GOD)
	life.running = false
	island.minute = island.rain_spell(0).x - 1
	var mara: Dictionary = island.people[0]
	for p in island.people:
		p.thirst = 0
		p.hunger = 0
		p.tiredness = 0
		p.activity = "idle"
		p.need = ""
		p.position = p.home
		p.path = PackedVector2Array()
		p.hail_left = 0
		p.timer = 0
		p.wet = 0
	var started := island.minute
	while island.minute < started + 60 and not island.people.all(func(p): return p.activity == "sheltering"):
		island.step()
	check(island.people.all(func(p): return p.activity == "sheltering" and island.covered(p.position)), "in the island's first rain both find a tree (%d minutes)" % (island.minute - started))
	for v in life.views:
		v.snap()
	life.selected = life.views[0]
	main.god.focus = life.views[0].position
	main.god.distance = 16.0
	life.running = true
	await frames(40)
	life.running = false
	check(main.rain.visible and "rain" in main.ui.clock.text and "stay dry" in main.ui.person_text.text and life.cover_ring.visible, "rain falls, the clock and card say so, and their tree is ringed")
	await shot("25_shelter")
	island.minute = island.rain_spell(0).y
	for i in 3:
		await get_tree().process_frame
	check(not main.rain.visible, "the rain stops")
	island.apply_dict(JSON.parse_string(JSON.stringify(before)))
	for v in life.views:
		v.snap()
	life.clear_selection()
	main.god.distance = 55.0
	life.running = true
	main.set_mode(main.Mode.WALK)

## What ChatGPT (Dot) asked of shelter after Build 15.
func _check_shelter_guards() -> void:
	# Trees with no way to any of them.
	var w := _rainy(false)
	var trunks: Array[Vector2] = []
	for i in 8:
		trunks.append(Vector2(8 + i, 4))
		w.add_tree(trunks[i])
	var calls := [0]
	w.find_path = func(from: Vector2, to: Vector2) -> PackedVector2Array:
		if w.covered(to):
			calls[0] += 1
			return PackedVector2Array()
		return PackedVector2Array([from, to])
	var p: Dictionary = w.people[0]
	for i in 60:
		_rested_step(w)
	check(w.is_raining() and p.need != "shelter" and calls[0] > 0 and calls[0] <= 48 * 4,
		"with every tree blocked, they look for cover only now and then (%d route searches in an hour)" % calls[0])
	w.add_source("s", Vector2(-6, 0))
	p.thirst = 70
	w.step()
	check(p.activity == "walking to water", "and everything else carries on")
	w.find_path = func(from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([from, to])
	p.thirst = 0
	p.activity = "idle"
	p.need = ""
	p.position = Vector2.ZERO
	w.add_tree(Vector2(-10, 0))
	_rested_step(w)
	check(p.activity == "walking to shelter", "new cover is noticed at once")

	# The cover they chose goes before they get there, and again while they wait.
	w = _rainy()
	p = w.people[0]
	for i in 60:
		_rested_step(w)
		if p.activity == "walking to shelter":
			break
	w.remove_tree(Vector2(10, 0))
	for i in 12:
		_rested_step(w)
	check(p.need != "shelter" and w.events.filter(func(e): return e.type == "sheltered").is_empty(),
		"cover that has gone is not walked to or recorded")
	w.add_tree(Vector2(10, 0))
	for i in 20:
		_rested_step(w)
	check(p.activity == "sheltering" and w.why_text(p) == "Waiting here to stay dry" and "and drying" in w.need_text(p),
		"under cover the card says they are waiting to stay dry, and drying")
	var saved := JSON.parse_string(JSON.stringify(w.to_dict())) as Dictionary
	var bare := _rainy(false)
	check(bare.apply_dict(saved) and bare.people[0].need == "" and bare.people[0].activity == "idle",
		"a saved errand to cover that is not there is dropped, and the save still loads")
	w.remove_tree(Vector2(10, 0))
	w.step()
	check(p.activity != "sheltering", "losing the cover ends the wait")

	# Two people, one tree.
	w = _leisure(2)
	w.landmarks.clear()
	w.add_tree(Vector2(10, 0))
	w.minute = w.rain_spell(0).x - 1
	for i in 40:
		_rested_step(w)
	var a: Dictionary = w.people[0]
	var b: Dictionary = w.people[1]
	check(a.activity == "sheltering" and b.activity == "sheltering" and a.position.distance_to(b.position) >= 0.8,
		"two share one tree without standing in each other")

	# The cause of a wave.
	w = _remembering()
	for i in 3:
		w.step()
	var data := JSON.parse_string(JSON.stringify(w.to_dict())) as Dictionary
	var wave := -1
	for i in data.events.size():
		if data.events[i].type == "hailed":
			wave = i
	var damaged := 0
	for bad in [data.events[wave].id, -1, 0.5, "one"]:
		var broken := data.duplicate(true)
		broken.events[wave].cause_event = bad
		if not _remembering().apply_dict(broken):
			damaged += 1
	var none := data.duplicate(true)
	none.events[wave].cause_event = 0
	var back := _remembering()
	check(wave >= 0 and damaged == 4 and back.apply_dict(none) and not back.events[wave].has("cause_event"),
		"a wave's cause must be an earlier event; none at all is allowed")

## Two led-or-free people and a branch and a leaf within reach of them.
func _handy() -> WorldState:
	var w := _leisure(2)
	w.add_piece("branch-1", "branch", Vector2(1, 0))
	w.add_piece("leaf-1", "leaf", Vector2(-1.5, 0))
	return w

func _check_pieces() -> void:
	var w := _handy()
	var a: Dictionary = w.people[0]
	var b: Dictionary = w.people[1]
	check(w.hands_offer().is_empty() and not w.use_hands(Vector2.ZERO), "nobody led, nothing to pick up")
	w.possess("a")
	check(w.hands_offer().piece == "branch-1" and w.use_hands(Vector2.ZERO) and w.held_by("a").id == "branch-1",
		"the nearest thing is picked up")
	check(not w.pick_up(b, "branch-1") and not w.pick_up(a, "leaf-1") and w.hands_offer().verb == "put down",
		"one thing, one owner, and one thing at a time")
	check(w.recent_lines("a")[0].begins_with("Picked up a fallen branch"), "picking up is remembered")
	check(w.use_hands(Vector2(0, 1.2)) and w.held_by("a").is_empty() and w.piece("branch-1").position == Vector2(0, 1.2) and w.piece("branch-1").by == "a",
		"it is put down where they are facing")
	w.use_hands(Vector2.ZERO)
	var carried := w.held_by("a")
	check(w.put_down(a, Vector2(40, 0)) and carried.position == a.position, "never beyond reach: then at their feet")
	w.use_hands(Vector2.ZERO)
	var straight: Callable = w.find_path
	w.find_path = func(_from: Vector2, _to: Vector2) -> PackedVector2Array: return PackedVector2Array()
	check(not w.use_hands(Vector2(1, 0)) and not w.held_by("a").is_empty() and w.use_note != "",
		"with nowhere to lay it, they keep hold of it")
	w.find_path = straight

	# Saving while carrying.
	carried = w.held_by("a")
	var data := JSON.parse_string(JSON.stringify(w.to_dict())) as Dictionary
	var back := _handy()
	check(back.apply_dict(data) and back.held_by("a").id == carried.id and back.pieces.size() == 2, "a save keeps who is carrying what, once each")
	var bare := _leisure(2)
	check(bare.apply_dict(data) and bare.pieces.size() == 2, "nothing saved is dropped by a world that did not place it")
	var older := data.duplicate(true)
	older.erase("pieces")
	back = _handy()
	check(back.apply_dict(older) and back.pieces.size() == 2 and back.piece("branch-1").holder == "", "a world saved before loose things still loads")
	var refused := 0
	for spoil in [["holder", "nobody"], ["x", "far"], ["kind", 3]]:
		var broken := data.duplicate(true)
		broken.pieces[0][spoil[0]] = spoil[1]
		if not _handy().apply_dict(broken):
			refused += 1
	var twice := data.duplicate(true)
	twice.pieces[0].holder = "a"
	twice.pieces[1].holder = "a"
	var same := data.duplicate(true)
	same.pieces[1].id = same.pieces[0].id
	check(refused == 3 and not _handy().apply_dict(twice) and not _handy().apply_dict(same), "damaged records of things are refused")

	# Hands are needed to drink, eat and sleep.
	w.add_source("w", Vector2(1, 0))
	a.thirst = 70
	check(w.begin_use() and w.held_by("a").is_empty() and w.using() == "drinking", "they put it down to drink")
	w.advance(5)
	w.use_hands(Vector2.ZERO)
	w.release()
	check(not w.held_by("a").is_empty(), "let go, they go on carrying it")
	a.thirst = 70
	for i in 20:
		w.step()
		if a.activity == "drinking":
			break
	check(a.activity == "drinking" and w.held_by("a").is_empty(), "on their own too, they put it down to drink")
	for i in 5:
		w.step()
	w.possess("a")
	a.position = w.piece("branch-1").position
	w.use_hands(Vector2.ZERO)
	w.release()
	a.tiredness = 95
	for i in 40:
		w.step()
		if a.activity == "sleeping":
			break
	var last := w.events.filter(func(e): return e.type == "put_down")
	check(a.activity == "sleeping" and w.held_by("a").is_empty() and last[-1].cause == "hands needed" and w.pieces.size() == 2,
		"and to lie down to sleep")

	# The first save over a world without loose things keeps a copy of it.
	var saves := SaveGame.new()
	saves.path = "user://selftest_pieces.json"
	for suffix in ["", ".bak", ".before-16"]:
		DirAccess.remove_absolute(saves.path + suffix)
	saves.write(older)
	saves.write(data)
	check(not "pieces" in FileAccess.get_file_as_string(saves.path + ".before-16"), "the world from before loose things is kept once")
	for suffix in ["", ".bak", ".before-16"]:
		DirAccess.remove_absolute(saves.path + suffix)

## The real things on the real island, picked up with the real key.
func _check_pieces_on_island() -> void:
	var life: Life = main.life
	var island := life.state
	var before := island.to_dict()
	var kinds := island.pieces.map(func(t): return t.kind)
	var mara: Dictionary = island.people[0]
	check(island.pieces.size() == 11 and kinds.count("branch") == 4 and kinds.count("leaf") == 4 and kinds.count("bark") == 3
		and island.pieces.all(func(t): return not life.navigation.path(mara.home, t.position).is_empty()),
		"the island has branches, leaves and bark, all within walking reach")
	main.set_mode(main.Mode.GOD)
	life.running = false
	island.minute = (island.day() + 1) * 1440 + 13 * 60
	island.minute += 0 if not island.is_raining() else 240
	for p in island.people:
		p.thirst = 0
		p.hunger = 0
		p.tiredness = 0
		p.activity = "idle"
		p.need = ""
		p.target = ""
		p.path = PackedVector2Array()
		p.hail_left = 0
		p.timer = 0
		p.wet = 0
	var branch := island.piece("branch-1")
	var beside := Vector2.INF
	for i in 16:
		var at: Vector2 = branch.position + Vector2.from_angle(TAU * i / 16.0) * 1.3
		if island._open_between(at, branch.position) and island._open_between(at, at):
			beside = at
			break
	mara.position = beside
	life.views[0].snap()
	life.selected = life.views[0]
	await tap(KEY_P)
	var to: Vector2 = branch.position - beside
	main.player.yaw = atan2(-to.x, -to.y)
	main.player.pitch = -0.6
	main.player._apply_look()
	await frames(20)
	await get_tree().process_frame
	check("Pick up the" in main.ui.prompt.text and "T to start time" in main.ui.prompt.text, "with time stopped, the prompt says how to start it")
	await tap(KEY_R)
	check(island.held_by("person-1").is_empty(), "and nothing is picked up")
	life.running = true
	await shot("26_in_reach")
	await tap(KEY_R)
	await get_tree().process_frame
	await get_tree().process_frame
	var held := island.held_by("person-1")
	check(not held.is_empty() and main.in_hand.visible and "Put down the" in main.ui.prompt.text
		and not life.piece_nodes[held.id].visible, "R picks it up, and you see it in your hand")
	main.player.pitch = -0.15
	main.player._apply_look()
	await frames(10)
	await shot("27_in_hand")
	await tap(KEY_P)
	life.running = false
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.mode == main.Mode.GOD and island.held_by("person-1").get("id") == held.get("id")
		and "Carrying a" in main.ui.person_text.text and not main.in_hand.visible, "let go, she keeps it and her card says so")
	main.god.focus = life.views[0].position
	main.god.distance = 10.0
	main.god.pitch = 0.75
	await frames(20)
	await shot("28_carrying")
	await tap(KEY_P)
	life.running = true
	await tap(KEY_R)
	await get_tree().process_frame
	check(island.held_by("person-1").is_empty() and held.position.distance_to(mara.position) <= WorldState.REACH and life.piece_nodes[held.id].visible,
		"R puts it down again")
	await tap(KEY_P)
	life.running = false
	life.clear_selection()
	var leaf := island.piece("leaf-1")
	main.god.focus = life._piece_position(leaf)
	main.god.distance = 12.0
	main.god.pitch = 1.1
	await frames(10)
	var on_screen: Vector2 = main.god.camera.unproject_position(life._piece_position(leaf) + Vector3(0, 0.2, 0))
	main.select_at(on_screen)
	await get_tree().process_frame
	await get_tree().process_frame
	check(life.selected_place == "leaf-1" and "Broad leaf" in main.ui.person_text.text and "Nobody has moved it" in main.ui.person_text.text
		and life.marker.visible, "clicking a thing says what it is and who has handled it")
	await shot("29_thing")
	life.clear_selection()
	main.god.focus = Vector3(mara.home.x, 0, mara.home.y)
	main.god.distance = 22.0
	main.god.pitch = 1.0
	await frames(10)
	await shot("30_camp_things")
	var stood: Vector2 = mara.position
	mara.position = WorldTerrain.LAKE
	island.pick_up(mara, "leaf-1")
	leaf.holder = "person-1"
	check(not island.put_down(mara, WorldTerrain.LAKE) and leaf.holder == "person-1", "nothing is let go in the lake")
	mara.position = stood
	island.apply_dict(JSON.parse_string(JSON.stringify(before)))
	for v in life.views:
		v.snap()
	life.clear_selection()
	main.god.distance = 55.0
	main.god.pitch = 0.85
	life.running = true
	main.set_mode(main.Mode.WALK)

## Someone led, beside a small tree, with a branch, a leaf and a slab to hand. The tree
## is at (10, 0); its east side is the patch at (11.2, 0), outside what it keeps dry itself.
func _builder() -> WorldState:
	var w := _leisure(2)
	w.landmarks.clear()
	w.add_tree(Vector2(10, 0), Tuning.CANOPY_SMALL)
	w.add_piece("branch-1", "branch", Vector2(12, 0))
	w.add_piece("leaf-1", "leaf", Vector2(12.4, 0.8))
	w.add_piece("bark-1", "bark", Vector2(12.4, -0.8))
	w.people[0].position = Vector2(11.8, 0)
	w.people[0].home = w.people[0].position
	w.people[1].position = Vector2(40, 0)
	w.people[1].home = w.people[1].position
	w.possess("a")
	return w

func _check_roofs() -> void:
	var patch := Vector2(11.2, 0)
	var w := _builder()
	var a: Dictionary = w.people[0]
	check(not w.covered(patch) and w.covered(Vector2(10.9, 0)), "a small tree keeps only the ground close to its trunk dry")
	w.use_hands(Vector2.ZERO)
	var offer := w.hands_offer()
	check(offer.verb == "wedge" and offer.text == "Wedge the fallen branch into this small tree" and offer.position.is_equal_approx(patch),
		"with something in your hands by a tree, you are told where it would go")
	check(w.use_hands(Vector2.ZERO) and w.piece("branch-1").slot == 1 and w.held_by("a").is_empty() and not w.covered(patch),
		"a branch stays where it is wedged, and keeps no rain off by itself")
	w.pick_up(a, "leaf-1")
	check(w.hands_offer().text == "Lay the broad leaf on the fallen branch" and w.use_hands(Vector2.ZERO) and w.covered(patch)
		and w.roof_over(patch).id == "leaf-1", "a leaf laid on it keeps the ground under it dry")
	check(w.hands_offer().piece == "leaf-1" and w.hands_offer().text == "Take down the broad leaf", "the one on top comes off first")
	check(w.pick_up(a, "branch-1") and w.piece("leaf-1").slot == -1 and not w.covered(patch)
		and w.events[-1].type == "fell" and w.events[-1].kind == "leaf", "take the branch and the leaf falls with it gone")
	w.put_down(a, Vector2(12, 0))
	w.pick_up(a, "leaf-1")
	check(w.hands_offer().verb == "try" and w.use_hands(Vector2.ZERO) and w.piece("leaf-1").slot == -1 and not w.covered(patch)
		and w.events[-1].type == "slid_off" and "slid off" in w.use_note, "a leaf with nothing under it slides off, and is still there")
	check("nothing under it" in w.recent_lines("a")[0], "and the try is remembered")
	w.pick_up(a, "bark-1")
	check(w.use_hands(Vector2.ZERO) and w.covered(patch), "a stiff slab keeps the same patch dry on its own")
	w.pick_up(a, "branch-1")
	check(w.hands_offer().verb == "put down", "a side already covered takes nothing more")

	# No room: the other side of the slot is water or a cliff.
	var blocked := _builder()
	blocked.use_hands(Vector2.ZERO)
	var straight: Callable = blocked.find_path
	blocked.find_path = func(from: Vector2, to: Vector2) -> PackedVector2Array:
		return PackedVector2Array() if to.is_equal_approx(patch) else straight.call(from, to)
	check(blocked.hands_offer().verb == "put down", "nothing is offered where there is no open ground under it")

	# Someone else finds it in the rain, without being told what it is.
	w = _builder()
	a = w.people[0]
	w.pick_up(a, "bark-1")
	w.wedge(a)
	w.release()
	a.position = Vector2(11.8, 30)
	a.home = a.position
	var b: Dictionary = w.people[1]
	b.position = Vector2(14, 0)
	b.home = b.position
	b.tiredness = 0
	w.minute = w.rain_spell(0).x - 1
	for i in 30:
		b.thirst = 0
		b.hunger = 0
		w.step()
		if b.activity == "sheltering":
			break
	check(b.activity == "sheltering" and b.target == "roof" and not w.roof_over(b.position).is_empty(),
		"in the rain another walks to the roof and stands under it")
	check("roof of leaf or bark" in w.recent_lines("b")[0], "and remembers what kept them dry")
	var damp: int = b.wet
	w.step()
	check(b.wet == damp - 1 and w.covered(b.position) and not w.covered(a.position), "dry under it while it pours")

	# Reload part way there, and under it.
	var saved := JSON.stringify(w.to_dict())
	var again := _builder()
	check(again.apply_dict(JSON.parse_string(saved)) and again.people[1].activity == "sheltering" and again.covered(patch)
		and again.piece("bark-1").slot == 1 and again.piece("bark-1").trunk == Vector2(10, 0), "a save keeps the roof and who is under it")
	again.people[0].position = Vector2(11.8, 0)
	again.possess("a")
	check(again.pick_up(again.people[0], "bark-1") and again.held_by("a").id == "bark-1", "it can be taken back")
	again.step()
	check(again.people[1].activity != "sheltering" and not again.covered(patch), "take the roof away and whoever stood under it moves on")

	var gone := _builder()
	gone.remove_tree(Vector2(10, 0))
	check(gone.apply_dict(JSON.parse_string(saved)) and gone.piece("bark-1").slot == -1 and gone.pieces.size() == 3,
		"a roof whose tree is not there has come down, and is not lost")

	var refused := 0
	for spoil in [["slot", 7], ["slot", 1.5], ["kind", "gold"], ["holder", "a"], ["kind", "leaf"]]:
		var broken: Dictionary = JSON.parse_string(saved)
		for entry in broken.pieces:
			if entry.id == "bark-1":
				entry[spoil[0]] = spoil[1]
		if not _builder().apply_dict(broken):
			refused += 1
	var doubled: Dictionary = JSON.parse_string(saved)
	for entry in doubled.pieces:
		if entry.id == "branch-1":
			entry.merge({"slot": 1, "tx": 10.0, "tz": 0.0}, true)
	var nameless: Dictionary = JSON.parse_string(saved)
	nameless.pieces[0].erase("kind")
	check(refused == 5 and not _builder().apply_dict(doubled) and not _builder().apply_dict(nameless),
		"roofs that could not have been built are refused")

	var saves := SaveGame.new()
	saves.path = "user://selftest_roofs.json"
	for suffix in ["", ".bak", ".before-17"]:
		DirAccess.remove_absolute(saves.path + suffix)
	var before: Dictionary = JSON.parse_string(saved)
	before.erase("roofs")
	saves.write(before)
	saves.write(JSON.parse_string(saved))
	saves.write(JSON.parse_string(saved))
	check(FileAccess.file_exists(saves.path + ".before-17") and not '"roofs"' in FileAccess.get_file_as_string(saves.path + ".before-17"),
		"the world from before roofs is kept once")
	for suffix in ["", ".bak", ".before-17"]:
		DirAccess.remove_absolute(saves.path + suffix)

## What ChatGPT (Dot) asked after Build 16.
func _check_exact_restore_and_hands() -> void:
	var w := _handy()
	var data: Dictionary = JSON.parse_string(JSON.stringify(w.to_dict()))
	var none := data.duplicate(true)
	none.pieces = []
	var back := _handy()
	check(back.apply_dict(none) and back.pieces.is_empty(), "a save with no things in it loads with none")
	var one := data.duplicate(true)
	one.pieces = [one.pieces[1]]
	back = _handy()
	check(back.apply_dict(one) and back.pieces.size() == 1 and back.pieces[0].id == "leaf-1" and back.piece("branch-1").is_empty(),
		"and one with some loads exactly those")

	# No room at their feet: it goes beside them. No room at all: they keep it and drink.
	for nowhere in [false, true]:
		w = _handy()
		var a: Dictionary = w.people[0]
		w.add_source("w", Vector2(0, 1))
		w.possess("a")
		w.use_hands(Vector2.ZERO)
		a.thirst = 70
		var feet: Vector2 = a.position
		w.find_path = func(from: Vector2, to: Vector2) -> PackedVector2Array:
			if to.is_equal_approx(Vector2(0, 1)) or (not nowhere and not to.is_equal_approx(feet)):
				return PackedVector2Array([from, to])
			return PackedVector2Array()
		var drinking := w.begin_use() and w.using() == "drinking"
		if nowhere:
			check(drinking and w.held_by("a").id == "branch-1", "with nowhere at all to set it down they keep hold, and still drink")
		else:
			check(drinking and w.held_by("a").is_empty() and w.piece("branch-1").position.distance_to(feet) > 0.5,
				"with no room at their feet it is set down beside them")

## The real thing on the real island: a slab wedged into a small tree near camp, seen from
## below and above, and used by someone else when it rains.
func _check_roofs_on_island() -> void:
	var life: Life = main.life
	var island := life.state
	var before := island.to_dict()
	var mara: Dictionary = island.people[0]
	var ivo: Dictionary = island.people[1]
	var trunks := island.trees.filter(func(t): return island.dry_round(t) < Tuning.CANOPY)
	trunks.sort_custom(func(x, y): return mara.home.distance_squared_to(x) < mara.home.distance_squared_to(y))
	check(trunks.size() > 100 and trunks.size() < island.trees.size() - 100, "the island has both small and big trees (%d small of %d)" % [trunks.size(), island.trees.size()])
	var trunk := Vector2.INF
	var slot := -1
	var stand := Vector2.INF
	for t: Vector2 in trunks:
		for side in 4:
			var spot := WorldState.slot_point(t, side)
			var at: Vector2 = t + WorldState.slot_dir(side) * 1.9
			if island._open_between(at, spot) and island._open_between(spot, spot) and island._open_between(at, at) and not island.covered(spot):
				trunk = t
				slot = side
				stand = at
				break
		if slot >= 0:
			break
	check(slot >= 0, "a small tree near camp has open ground beside it")
	main.set_mode(main.Mode.GOD)
	life.running = false
	island.minute = (island.day() + 1) * 1440 + 13 * 60
	island.minute += 0 if not island.is_raining() else 240
	for p in island.people:
		p.thirst = 0
		p.hunger = 0
		p.tiredness = 0
		p.activity = "idle"
		p.need = ""
		p.target = ""
		p.path = PackedVector2Array()
		p.hail_left = 0
		p.timer = 0
		p.wet = 0
	mara.position = stand
	ivo.position = ivo.home
	life.views[0].snap()
	life.selected = life.views[0]
	await tap(KEY_P)
	check(island.pick_up(mara, "bark-1") == false, "the slab is not within reach from here")
	var slab := island.piece("bark-1")
	slab.holder = "person-1"
	var to: Vector2 = trunk - stand
	main.player.yaw = atan2(-to.x, -to.y)
	main.player.pitch = 0.25
	main.player._apply_look()
	life.running = true
	await frames(20)
	await get_tree().process_frame
	check("Wedge the slab of bark into this small tree" in main.ui.prompt.text and life.ghost.visible, "you see where it would go before you press R")
	await shot("31_roof_preview")
	await tap(KEY_R)
	await get_tree().process_frame
	await get_tree().process_frame
	check(slab.slot == slot and island.covered(slab.position) and life.piece_nodes["bark-1"].visible and not life.ghost.visible,
		"R wedges it into the tree")
	var node: MeshInstance3D = life.piece_nodes["bark-1"]
	var drawn: AABB = node.transform * node.mesh.get_aabb()
	var ground: float = main.terrain.height_at(slab.position.x, slab.position.y)
	check(drawn.position.y > ground + 1.7 and drawn.size.x > 1.2 and drawn.size.z > 1.2 and drawn.grow(0.1).has_point(Vector3(slab.position.x, node.position.y, slab.position.y)),
		"it is drawn over the patch it keeps dry, above head height (%.2f m)" % (drawn.position.y - ground))
	check(island.hands_offer().get("verb") == "pick up" and life.reach_ring.visible, "and what R would take is ringed")

	# Step back under it, and let it rain.
	var under: Vector2 = slab.position
	main.player.place(Vector3(under.x, main.terrain.height_at(under.x, under.y) + 0.1, under.y), main.player.yaw, 0.6)
	island.minute = island.rain_spell(island.day() + 1).x
	await frames(10)
	await get_tree().process_frame
	check(island.is_raining() and "under cover" in main.ui.clock.text, "standing under it in the rain, you are told you are dry")
	await shot("32_under_roof")

	# You step aside, let go, and the other one comes to it.
	await tap(KEY_P)
	life.running = false
	mara.position = stand + WorldState.slot_dir(slot) * 3.0
	life.views[0].snap()
	ivo.position = under + WorldState.slot_dir(slot) * 2.5
	if not island._open_between(ivo.position, ivo.position):
		ivo.position = stand
	ivo.wet = Tuning.WET_SEEK
	ivo.activity = "idle"
	ivo.need = ""
	ivo.path = PackedVector2Array()
	mara.activity = "sitting"
	mara.timer = 60
	mara.wet = 0
	for i in 15:
		island.step()
		if ivo.activity == "sheltering":
			break
	check(ivo.activity == "sheltering" and not island.roof_over(ivo.position).is_empty(), "the other one walks in under your roof")
	for v in life.views:
		v.snap()
	life.selected = life.views[1]
	main.god.focus = life.views[1].position
	main.god.distance = 10.0
	main.god.pitch = 0.6
	await frames(20)
	await get_tree().process_frame
	check(life.cover_ring.visible and is_equal_approx(life.cover_ring.scale.x, Tuning.ROOF_DRY / Tuning.CANOPY)
		and life.piece_nodes["bark-1"].material_overlay != null, "with them selected, the dry ground is ringed and the roof shows through the leaves")
	await shot("33_shelter_roof")
	life.clear_selection()
	var at_screen: Vector2 = main.god.camera.unproject_position(life._piece_position(slab) + Vector3(0, 0.2, 0))
	life.views[1].visible = false
	ivo.position += Vector2(30, 0)
	life.views[1].snap()
	main.select_at(at_screen)
	await get_tree().process_frame
	await get_tree().process_frame
	check(life.selected_place == "bark-1" and "Wedged into a tree" in main.ui.person_text.text and "A small tree" in main.ui.person_text.text,
		"clicking the roof says what it is doing")
	life.views[1].visible = true
	island.apply_dict(JSON.parse_string(JSON.stringify(before)))
	await get_tree().process_frame
	check(island.piece("bark-1").slot == -1, "put back as it was")
	for v in life.views:
		v.snap()
	life.clear_selection()
	main.god.distance = 55.0
	main.god.pitch = 0.85
	life.running = true
	main.set_mode(main.Mode.WALK)

func _hails(w: WorldState) -> Array:
	return w.events.filter(func(e): return e.type == "hailed")

func _check_save_safety() -> void:
	var good := _last_berry()
	good.advance(40)
	var text := JSON.stringify(good.to_dict())
	var breakers := {
		"a number that is text": func(d): d.people[0].thirst = "lots",
		"a position that is text": func(d): d.people[1].x = "here",
		"two people with one id": func(d): d.people[1].id = d.people[0].id,
		"two bushes with one id": func(d): d.sources.append(d.sources[0].duplicate()),
		"a negative timer": func(d): d.people[1].timer = -4,
		"a negative ripening time": func(d): d.sources[0].regrow_at = -1,
		"a broken route": func(d): d.people[0].path = [[1.0]],
		"a broken event": func(d): d.events = [{"minute": 1}],
		"a stock that is a list": func(d): d.sources[0].stock = [],
	}
	for what in breakers:
		var data: Dictionary = JSON.parse_string(text)
		data.minute = 5
		breakers[what].call(data)
		var target := _last_berry()
		var before := JSON.stringify(target.to_dict())
		check(not target.apply_dict(data) and JSON.stringify(target.to_dict()) == before, "a save with %s is refused, nothing changed" % what)
	var far: Dictionary = JSON.parse_string(text)
	far.sources[0].stock = 0
	far.sources[0].regrow_at = 99999999
	var late := _last_berry()
	check(late.apply_dict(far) and late.sources[0].regrow_at == late.minute + Tuning.BERRY_REGROW, "a ripening time far in the future is brought in range")

	var life: Life = main.life
	var real_path := life.saves.path
	life.saves.path = "user://selftest_world.json"
	main.save_world()
	main.save_world()
	var minute: int = life.state.minute
	var file := FileAccess.open(life.saves.path, FileAccess.WRITE)
	file.store_string('{"version": 99, "people": []}')
	file.close()
	var loaded := life.load_saved()
	check(loaded.get("minute", -1) == minute and life.refused != "", "a refused save falls back to the backup (%s)" % life.refused)
	main.save_world()
	main.save_world()
	var kept := "user://" + life.refused
	check(FileAccess.get_file_as_string(kept).contains("99"), "the refused file survives later saves")
	DirAccess.remove_absolute(kept)
	life.refused = ""
	life.saves.path = real_path
	await get_tree().process_frame

## A damaged file that cannot be moved aside must never be written over.
func _check_save_blocked() -> void:
	var life: Life = main.life
	var path := life.saves.path
	main.save_world()
	main.save_world()
	var minute: int = life.state.minute
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version": 99, "people": []}')
	file.close()
	var backup := FileAccess.get_file_as_string(path + ".bak")
	var real_move := life.saves.move
	life.saves.move = func(_from: String, _to: String) -> int: return ERR_CANT_CREATE
	var loaded := life.load_saved()
	check(loaded.get("minute", -1) == minute and life.saves.blocked != "", "a file that cannot be moved aside still leaves the backup usable")
	life.state.minute += 7
	main.save_world()
	main.save_world()
	check(FileAccess.get_file_as_string(path).contains("99") and FileAccess.get_file_as_string(path + ".bak") == backup,
		"neither the damaged file nor the backup is overwritten")
	check(not life.saves.retire() and FileAccess.get_file_as_string(path + ".bak") == backup, "New World cannot remove them either")
	await tap(KEY_TAB)
	await get_tree().process_frame
	await get_tree().process_frame
	check("NOT SAVING" in main.ui.clock.text, "the screen says nothing is being saved")
	await tap(KEY_TAB)
	main.set_mode(main.Mode.TITLE)
	check("nothing will be saved" in main.ui.hint.text, "and so does the title screen")
	await shot("19_not_saving")
	main.set_mode(main.Mode.WALK)
	life.saves.blocked = ""
	life.saves.move = real_move
	main.save_world()

## Walking as someone, and handing them back.
func _check_possession() -> void:
	var w := _leisure(2)
	w.add_source("f", Vector2(5, 0), "food")
	var p: Dictionary = w.people[0]
	p.hunger = 70
	w.step()
	check(w.possess("a") and p.path.is_empty() and not w.possess("b"), "one person at a time; their errand is dropped")
	var stock: int = w.sources[0].stock
	var hunger: int = p.hunger
	var at: Vector2 = p.position
	var other: Vector2 = w.people[1].position
	var other_did := {}
	for i in 600:
		w.step()
		other_did[w.people[1].activity] = true
	check(p.position == at and p.hunger > hunger and w.sources[0].stock == stock and other_did.size() > 1,
		"their needs grow, nothing is used for them, and the other person carries on %s" % str(other_did.keys()))
	var back := _leisure(2)
	back.add_source("f", Vector2(5, 0), "food")
	back.apply_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
	check(back.possessed == "" and back.people[0].activity == "idle" and back.people[0].hunger == p.hunger,
		"a save keeps their needs but not who was leading them")
	w.release()
	w.step()
	check(w.possessed == "" and p.activity == "walking to food", "let go, they see to their hunger at once")
	for busy in ["sleeping", "eating", "drinking"]:
		p.activity = busy
		check(not w.possess("a") and w.cannot_possess(p) == busy, "nobody is taken over while %s" % busy)

	# On the real island.
	var life: Life = main.life
	var real := life.state
	var mara: Dictionary = real.people[0]
	var ivo: Dictionary = real.people[1]
	life.running = true
	life.speed_index = 0
	real.minute = (real.day() + 1) * 1440 + 10 * 60
	for q in real.people:
		q.thirst = 0
		q.hunger = 0
		q.tiredness = 0
		q.activity = "idle"
		q.need = ""
		q.target = ""
		q.path = PackedVector2Array()
	mara.position = mara.home
	life.views[0].snap()
	var own: Vector3 = main.player.position
	await tap(KEY_TAB)
	life.selected = life.views[0]
	# Time stopped, or a rested sleeper wakes in the daylight mid-check.
	life.running = false
	mara.activity = "sleeping"
	await tap(KEY_P)
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.mode == main.Mode.GOD and main.ui.possess_button.disabled and "sleeping" in main.ui.possess_button.text,
		"a sleeper's card says why they cannot be taken over")
	mara.activity = "idle"
	life.running = true
	await get_tree().process_frame
	await get_tree().process_frame
	await shot("20_card")
	await click(main.ui.possess_button)
	await frames(20)
	check(main.mode == main.Mode.WALK and real.possessed == "person-1" and not life.views[0].visible
		and main.player.camera.current and Vector2(main.player.position.x, main.player.position.z).distance_to(mara.home) < 0.5,
		"Possess puts you behind their eyes, where they stood")
	var ivo_minute: int = real.minute
	var start: Vector2 = mara.position
	await hold(KEY_W, 60)
	check(mara.position.distance_to(start) > 2.0 and Vector2(main.player.position.x, main.player.position.z).distance_to(mara.position) < 0.01,
		"they go where you walk (%.1f m)" % mara.position.distance_to(start))
	await frames(90)
	check(real.minute > ivo_minute and mara.activity == "led by you" and ivo.activity != "", "time runs on while you lead them")
	await get_tree().process_frame
	check("You are Mara" in main.ui.clock.text, "the screen says who you are")
	await shot("21_possessed")
	await tap(KEY_T)
	await get_tree().process_frame
	await get_tree().process_frame
	var held: Vector2 = mara.position
	await hold(KEY_W, 30)
	check(mara.position.distance_to(held) < 0.01, "stopped time holds them still")
	await tap(KEY_T)

	# Every direction at a run: never onto ground nobody can route over.
	var trod_wrong := false
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	Engine.time_scale = 3.0
	for leg in 12:
		main.player.yaw = rng.randf() * TAU
		key(KEY_W, true)
		key(KEY_SHIFT, true)
		for i in 60:
			await frames(1)
			var cell := Vector2i(mara.position.round())
			trod_wrong = trod_wrong or not life.navigation.grid.is_in_boundsv(cell) or life.navigation.grid.is_point_solid(cell)
		key(KEY_W, false)
		key(KEY_SHIFT, false)
	Engine.time_scale = 1.0
	await frames(30)
	check(not trod_wrong and not life.navigation.path(mara.position, mara.home).is_empty(), "walking as them stays on ground they can get home from")

	var left: Vector2 = mara.position
	await tap(KEY_ESCAPE)
	var saved := life.saves.read()
	var kept_body := Vector3(saved.player.x, saved.player.y, saved.player.z)
	check(real.possessed == "person-1" and saved.people[0].activity == "idle" and Vector2(saved.people[0].x, saved.people[0].z).distance_to(left) < 0.01
		and kept_body.distance_to(own) < 0.1, "pausing saves them where they are and your own body where you left it")
	await tap(KEY_ESCAPE)
	check(main.mode == main.Mode.WALK and real.possessed == "person-1", "resuming carries on as them")
	await tap(KEY_T)
	await tap(KEY_P)
	await frames(10)
	check(main.mode == main.Mode.GOD and real.possessed == "" and life.views[0].visible and life.selected == life.views[0] and life.following
		and mara.position.distance_to(left) < 0.01 and main.player.position.distance_to(own) < 0.1,
		"P lets go: they stay where they are and your body is where you left it")
	await tap(KEY_T)
	await frames(90)
	check(mara.activity != "led by you" and mara.position.distance_to(left) > 0.1, "then they carry on by themselves (%s)" % mara.activity)

	# Every other way out hands them back too.
	mara.activity = "idle"
	await tap(KEY_P)
	await tap(KEY_TAB)
	check(main.mode == main.Mode.GOD and real.possessed == "" and life.selected == life.views[0], "Tab lets go")
	mara.activity = "idle"
	life.selected = life.views[0]
	await tap(KEY_P)
	await tap(KEY_ESCAPE)
	main.set_mode(main.Mode.TITLE)
	check(real.possessed == "" and life.views[0].visible, "going to the title lets go")
	main.set_mode(main.Mode.GOD)
	life.selected = life.views[0]
	mara.activity = "idle"
	await tap(KEY_P)
	main.save_world()
	main.load_world()
	check(real.possessed == "" and life.views[0].visible and main.possessed == null, "loading a save lets go")
	life.clear_selection()
	main.set_mode(main.Mode.WALK)

## Drinking and eating as the person you are walking as.
func _check_eating_by_hand() -> void:
	var w := _leisure(2)
	var spring := w.add_source("w", Vector2(1, 0))
	w.add_source("f", Vector2(-30, 0), "food")
	var p: Dictionary = w.people[0]
	p.thirst = 30
	check(w.use_offer().is_empty() and not w.begin_use(), "nobody led, nothing to use")
	w.possess("a")
	var offer := w.use_offer()
	check(offer.source == "w" and offer.ok, "the spring in reach is offered")
	p.position = Vector2(20, 0)
	check(w.use_offer().is_empty() and not w.begin_use(), "out of reach, nothing is offered")
	p.position = Vector2.ZERO
	var straight: Callable = w.find_path
	w.find_path = func(_from: Vector2, _to: Vector2) -> PackedVector2Array: return PackedVector2Array()
	check(w.use_offer().is_empty(), "no reaching where there is no way")
	w.find_path = straight
	p.thirst = 0
	check(not w.use_offer().ok and w.use_offer().text == "Not thirsty" and not w.begin_use(), "no drinking without thirst")
	p.thirst = 70
	check(w.begin_use() and not w.begin_use() and w.using() == "drinking", "one drink at a time")
	w.advance(2)
	check(w.events.is_empty() and p.thirst >= 70, "no relief before it is finished")
	var back := _leisure(2)
	back.add_source("w", Vector2(1, 0))
	back.add_source("f", Vector2(-30, 0), "food")
	back.apply_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
	var reloaded: Dictionary = back.people[0]
	check(back.using() == "" and reloaded.activity == "idle" and reloaded.need == "" and reloaded.timer == 0 and back.events.is_empty()
		and reloaded.thirst == p.thirst, "saved mid-drink, nothing is used and they are not left mid-drink")
	w.advance(1)
	var drinks := w.events.filter(func(e): return e.person == "a")
	check(drinks.size() == 1 and drinks[0].type == "drank" and drinks[0].led and drinks[0].before - drinks[0].after == 45,
		"one drink, one record, the same relief as anyone")
	w.advance(30)
	check(w.possessed == "a" and p.activity == "led by you" and p.position == Vector2.ZERO and w.events.size() == 1,
		"they stay yours afterwards")
	p.thirst = 70
	w.begin_use()
	w.release()
	w.advance(1)
	check(w.using() == "" and w.events.size() == 1 and p.activity != "drinking", "letting go drops the drink unfinished")

	# Both in reach, and the last berry.
	spring.position = Vector2(1.5, 0)
	var bush: Dictionary = w.sources[1]
	bush.position = Vector2(0, 1)
	p.position = Vector2.ZERO
	p.activity = "idle"
	p.need = ""
	w.possess("a")
	p.thirst = 50
	p.hunger = 80
	check(w.use_offer().source == "f", "the nearer of two is offered")
	bush.stock = 0
	bush.regrow_at = w.minute + 100
	check(w.use_offer().source == "w", "a bare bush gives way to the spring")
	spring.position = Vector2(30, 0)
	check(not w.use_offer().ok and "Picked bare" in w.use_offer().text, "a bare bush says so")
	bush.stock = 1
	w.begin_use()
	w.advance(3)
	bush.stock = 0
	w.advance(1)
	check(w.using() == "" and p.hunger >= 80 and bush.stock == 0 and w.use_note == "Someone else finished the berries",
		"losing the last berry costs nothing and says why")
	bush.stock = 1
	var meals := w.events.size()
	w.begin_use()
	w.advance(10)
	check(bush.stock == 0 and w.events.size() == meals + 1 and w.events[-1].type == "ate", "a meal takes one serving once")

	# With the real keys, at the real spring.
	var life: Life = main.life
	var real := life.state
	var mara: Dictionary = real.people[0]
	main.set_mode(main.Mode.GOD)
	life.running = true
	life.speed_index = 0
	real.minute = (real.day() + 1) * 1440 + 10 * 60
	for q in real.people:
		q.thirst = 0
		q.hunger = 0
		q.tiredness = 0
		q.activity = "idle"
		q.need = ""
		q.target = ""
		q.path = PackedVector2Array()
	mara.thirst = 55
	mara.position = real.sources[0].position
	life.views[0].snap()
	life.selected = life.views[0]
	await tap(KEY_P)
	await frames(20)
	await get_tree().process_frame
	await get_tree().process_frame
	check("E  ·  Drink" in main.ui.prompt.text, "the screen offers a drink (%s)" % main.ui.prompt.text)
	await shot("22_offer")
	await tap(KEY_T)
	await tap(KEY_E)
	check(real.using() == "", "nothing starts while time is stopped")
	await tap(KEY_T)
	var count := real.events.size()
	var at: Vector2 = mara.position
	await tap(KEY_E)
	check(real.using() == "drinking", "E starts drinking")
	await get_tree().process_frame
	await shot("23_drinking")
	await hold(KEY_W, 30)
	var jumped: float = main.player.position.y
	key(KEY_SPACE, true)
	await frames(10)
	key(KEY_SPACE, false)
	check(mara.position.distance_to(at) < 0.01 and main.player.position.y - jumped < 0.05, "you stay put while drinking, with no jumping")
	for i in 600:
		if real.using() == "":
			break
		await get_tree().physics_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var mine := real.events.slice(count).filter(func(e): return e.person == "person-1")
	check(mine.size() == 1 and mine[0].type == "drank" and mara.thirst < 20 and "You drank" in main.ui.prompt.text,
		"the drink finishes once and says so (%s)" % main.ui.prompt.text)
	var y: float = main.player.position.y
	key(KEY_SPACE, true)
	await frames(15)
	key(KEY_SPACE, false)
	check(main.player.position.y - y < 0.05, "no jumping while walking as someone")
	await tap(KEY_P)
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.ui.prompt.text == "" and main.player.can_jump, "letting go clears the line and gives your jump back")
	life.clear_selection()
	main.set_mode(main.Mode.WALK)

func _check_old_worlds_and_version() -> void:
	var saves := SaveGame.new()
	saves.path = "user://selftest_old.json"
	var names := ["", ".bak", ".old", ".old-2", ".old.bak", ".old-2.bak"]
	for suffix in names:
		DirAccess.remove_absolute(saves.path + suffix)
	for n in [1, 2]:
		saves.write({"world": n})
		saves.retire()
	check("1" in FileAccess.get_file_as_string(saves.path + ".old") and "2" in FileAccess.get_file_as_string(saves.path + ".old-2"),
		"every world put away by New World is kept")
	for suffix in names:
		DirAccess.remove_absolute(saves.path + suffix)
	# The export settings are not inside the built app, so this runs from the project only.
	if FileAccess.file_exists("res://export_presets.cfg"):
		var version := str(ProjectSettings.get_setting("application/config/version"))
		check('application/short_version="%s"' % version in FileAccess.get_file_as_string("res://export_presets.cfg"),
			"the Mac app carries the same version as the game")

## A borrowed model with walk and idle but nothing for sleeping.
func _check_borrowed_animation() -> void:
	var model := Node3D.new()
	var limb := Node3D.new()
	limb.name = "Limb"
	model.add_child(limb)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	model.add_child(player)
	var clips := AnimationLibrary.new()
	for clip in ["idle", "walk"]:
		var a := Animation.new()
		a.length = 1.0
		a.loop_mode = Animation.LOOP_LINEAR
		var track := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(track, "Limb:position:x")
		a.track_insert_key(track, 0.0, 0.0 if clip == "idle" else 1.0)
		a.track_insert_key(track, 0.5, 0.0 if clip == "idle" else 2.0)
		clips.add_animation(clip, a)
	player.add_animation_library("", clips)
	add_child(model)
	var view := PersonView.new()
	add_child(view)
	var person := {"id": "x", "name": "X", "position": Vector2.ZERO, "activity": "idle"}
	view.setup(person, main.terrain, ModelLibrary.new())
	view.animation = player
	person.activity = "walking to water"
	view.refresh(0.1, true)
	var walked := player.current_animation == "walk" and player.is_playing()
	person.activity = "sleeping"
	view.refresh(0.1, true)
	player.advance(0.3)
	check(walked and not player.is_playing() and limb.position.x == 0.0 and view.body.rotation.x < -1.4,
		"a model with no sleeping animation lies still")
	person.activity = "walking to food"
	view.refresh(0.1, true)
	check(player.current_animation == "walk" and player.is_playing() and view.body.rotation.x == 0.0, "and gets up walking")
	# Left to play by itself: still while time is stopped, moving again after.
	view.refresh(0.1, false)
	await get_tree().process_frame
	var held_at := player.current_animation_position
	await get_tree().create_timer(0.3).timeout
	var stayed := is_equal_approx(player.current_animation_position, held_at)
	view.refresh(0.1, true)
	await get_tree().create_timer(0.3).timeout
	check(stayed and not is_equal_approx(player.current_animation_position, held_at), "its animation stops when time stops, and resumes")
	view.queue_free()
	model.queue_free()

func _check_low_setting() -> void:
	main.set_mode(main.Mode.WALK)
	var low := await _triangles(0)
	var medium := await _triangles(1)
	print("QUALITY triangles in walking view: low %d, medium %d" % [low, medium])
	check(DisplayServer.get_name() == "headless" or low < medium * 0.75, "Low draws much less than Medium")

func _triangles(quality: int) -> int:
	main.settings.quality = quality
	main.apply_settings(false)
	for i in 4:
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)

## Two or more people standing together with nothing pressing.
func _company(count := 2) -> WorldState:
	var w := WorldState.new()
	for i in count:
		w.add_person(["a", "b", "c"][i], ["A", "B", "C"][i], 0, Vector2(i, 0), 0)
		w.people[i].home = w.people[i].position
	return w

func _facts(w: WorldState) -> Array:
	return w.events.filter(func(e): return e.type in ["greeted", "acknowledged"])

## People noticing each other.
func _check_meetings() -> void:
	var w := _company()
	w.step()
	var a: Dictionary = w.people[0]
	var b: Dictionary = w.people[1]
	check(a.activity == "greeting" and b.activity == "greeting" and a.target == "b" and _facts(w).is_empty(),
		"two with nothing pressing stop for each other")
	check("crossed paths with B" in w.why_text(a), "the card says why")
	var saved := JSON.stringify(w.to_dict())
	for i in Tuning.GREET_MINUTES:
		w.step()
	var facts := _facts(w)
	check(facts.size() == 1 and facts[0].person == "a" and facts[0].other == "b" and facts[0].id == 1 and not facts[0].has("before"),
		"a greeting is one record for both, with an id and no needs in it")
	check(w.recent_lines("a")[0].begins_with("Greeted B") and w.recent_lines("b")[0].begins_with("Greeted A"), "each of them remembers it from their side")
	for i in 60:
		w.step()
	check(_facts(w).size() == 1, "and they do not do it again at once")

	var again := _company()
	check(again.apply_dict(JSON.parse_string(saved)), "a save made mid-greeting loads")
	for i in Tuning.GREET_MINUTES:
		again.step()
	check(JSON.stringify(_facts(again)) == JSON.stringify(facts), "and it finishes the same way, once")
	var whole := _company()
	check(whole.apply_dict(JSON.parse_string(JSON.stringify(w.to_dict()))) and _facts(whole).size() == 1 and whole.next_event == w.next_event,
		"a finished greeting loads back and the numbering carries on")

	var urgent := _company()
	urgent.add_source("w", Vector2(8, 0))
	urgent.step()
	urgent.people[1].thirst = 70
	for i in 10:
		urgent.step()
	check(_facts(urgent).is_empty() and urgent.people[0].activity != "greeting", "a need cuts it short for both, with no record")
	var taken := _company()
	taken.step()
	taken.possess("b")
	taken.step()
	check(taken.people[0].activity != "greeting" and _facts(taken).is_empty(), "taking one of them over does the same")
	taken.step()
	check(taken.people[1].activity == "led by you", "nobody greets on behalf of the person you lead")
	var busy := _company()
	busy.people[0].thirst = 70
	busy.add_source("w", Vector2(20, 0))
	busy.step()
	check(busy.met.is_empty(), "someone on an errand does not stop")

	var tired := _company()
	tired.people[1].tiredness = Tuning.BED_TIRED + 5
	tired.step()
	check(_facts(tired).size() == 1 and _facts(tired)[0].type == "acknowledged" and tired.people[1].activity != "greeting",
		"someone tired gets a nod and does not stop")
	check("did not stop" in tired.recent_lines("a")[0] and "nodded" in tired.recent_lines("b")[0], "and the two tell it differently")

	var three := _company(3)
	three.step()
	var greeting := three.people.filter(func(p): return p.activity == "greeting")
	check(greeting.size() == 2 and three.met.size() == 1, "three together: one pair, nobody twice")
	for i in Tuning.GREET_MINUTES + 1:
		three.step()
	check(three.people[2].activity == "greeting", "the third gets a turn afterwards")

	var apart := _company()
	apart.find_path = func(_f: Vector2, _t: Vector2) -> PackedVector2Array: return PackedVector2Array()
	apart.step()
	check(apart.met.is_empty(), "no greeting across something they cannot cross")

	# The last serving, wanted by both in the same minute. The hungrier one is later in the list.
	for led in [false, true]:
		var c := WorldState.new()
		c.add_source("f", Vector2.ZERO, "food")
		c.sources[0].stock = 1
		c.add_person("a", "A", 0, Vector2.ZERO, 0, 65)
		c.add_person("b", "B", 0, Vector2.ZERO, 0, 80)
		for p in c.people:
			p.need = "hunger"
			p.target = "f"
			p.activity = "eating"
			p.timer = 1
		if led:
			c.possessed = "a"
		c.step()
		check(c.sources[0].stock == 0 and c.events.size() == 1 and c.events[0].person == "b",
			"the last serving goes to the hungrier one, not the first in the list" + (" (against you)" if led else ""))
		if led:
			check(c.use_note == "Someone else finished the berries", "and you are told why")

	# Saved by an older build: no numbers, no world id.
	var old := _last_berry()
	old.advance(40)
	var data: Dictionary = JSON.parse_string(JSON.stringify(old.to_dict()))
	for key in ["world_id", "seed", "next_event", "met"]:
		data.erase(key)
	for e in data.events:
		e.erase("id")
	var newer := _last_berry()
	newer.world_id = "new"
	check(newer.apply_dict(data) and newer.events.size() > 0 and newer.events[-1].id == newer.events.size()
		and newer.next_event == newer.events.size() + 1 and newer.world_id == "new", "an older save loads and its history is numbered in order")
	var twice: Dictionary = JSON.parse_string(JSON.stringify(newer.to_dict()))
	twice.events.append(twice.events[-1].duplicate())
	check(not _last_berry().apply_dict(twice), "a save that uses an event number twice is refused")

	var saves := SaveGame.new()
	saves.path = "user://selftest_upgrade.json"
	var names := ["", ".bak", ".tmp", ".before-13", ".old", ".old.bak"]
	for suffix in names:
		DirAccess.remove_absolute(saves.path + suffix)
	saves.write({"world": "old"})
	saves.write({"world": "now", "next_event": 1})
	saves.write({"world": "later", "next_event": 2})
	check("old" in FileAccess.get_file_as_string(saves.path + ".before-13"), "a save from before this build is copied once, as it was")
	check(saves.retire() and "later" in FileAccess.get_file_as_string(saves.path + ".old")
		and "now" in FileAccess.get_file_as_string(saves.path + ".old.bak"), "New World keeps the old world and its backup")
	check(saves.read().is_empty(), "and the new world cannot fall back to either")
	for suffix in names:
		DirAccess.remove_absolute(saves.path + suffix)

	# On the island: how often it happens by itself, and what it looks like.
	var life: Life = main.life
	var island := life.state
	var before := island.to_dict()
	var days := 10
	# Earlier checks leave people wherever they put them: start the count from home.
	island.met.clear()
	for p in island.people:
		p.position = p.home
		p.activity = "idle"
		p.need = ""
		p.target = ""
		p.path = PackedVector2Array()
	var from := island.next_event
	for i in days * 1440:
		island.step()
	var natural := island.events.filter(func(e): return e.id >= from and e.type in ["greeted", "acknowledged"])
	check(natural.size() > 0, "they cross paths on their own: %d times in %d days" % [natural.size(), days])
	var waves := island.events.filter(func(e): return e.id >= from and e.type == "hailed")
	check(waves.size() > 0, "and later wave to each other: %d times" % waves.size())
	for e in waves.slice(0, 6):
		print("WAVE  %s  %s" % [WorldState.time_text(e.minute), island.event_text(e)])
	island.apply_dict(JSON.parse_string(JSON.stringify(before)))
	main.set_mode(main.Mode.GOD)
	var mara: Dictionary = island.people[0]
	var ivo: Dictionary = island.people[1]
	island.met.clear()
	for p in island.people:
		p.thirst = 0
		p.hunger = 0
		p.tiredness = 0
		p.activity = "idle"
		p.need = ""
		p.path = PackedVector2Array()
	ivo.position = mara.position + Vector2(1.6, 0)
	life.running = false
	island.step()
	for v in life.views:
		v.snap()
	life.selected = life.views[0]
	main.god.focus = life.views[0].position
	main.god.distance = 14.0
	life.running = true
	await frames(40)
	life.running = false
	await shot("21_greeting")
	check(mara.activity == "greeting", "they stand and greet on the island")
	var facing := -life.views[0].body.global_basis.z
	check(facing.dot((life.views[1].position - life.views[0].position).normalized()) > 0.9, "facing each other")
	for i in Tuning.GREET_MINUTES:
		island.step()
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.ui.news.visible and "greeted each other" in main.ui.news.text, "and it is said on screen: " + main.ui.news.text)
	check("Greeted Ivo" in main.ui.person_text.text, "the card keeps it")
	await shot("22_greeted")
	life.clear_selection()
	main.god.distance = 55.0
	life.running = true
	main.set_mode(main.Mode.WALK)

func _run() -> void:
	await frames(30)
	var player: Player = main.player
	var terrain: WorldTerrain = main.terrain
	check(main.mode == main.Mode.TITLE and main.ui.title_panel.visible, "title screen shows on launch")
	await shot("1_title")
	var waiting: int = main.life.state.minute
	await frames(150)
	main.ui.open_settings(main.ui.title_panel)
	await frames(150)
	check(main.life.state.minute == waiting, "the world waits while you are on the title screen and its settings")
	main.ui.show_only(main.ui.title_panel)

	main.ui.first_button[main.ui.title_panel].pressed.emit()
	await frames(60)
	check(main.mode == main.Mode.WALK and player.camera.current, "Incarnate puts you in first person")
	check(player.is_on_floor(), "you stand on the ground")
	await shot("2_walk")
	print("WALK VIEW draw calls %d, triangles %d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	main.settings.quality = 0
	main.apply_settings(false)
	await frames(10)
	print("LOW QUALITY WALK VIEW draw calls %d, triangles %d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	main.settings.quality = 1
	main.apply_settings(false)
	_check_model_swapping()
	var home := player.position
	var tree: Vector3 = main.scenery.tree_positions[0]
	for t: Vector3 in main.scenery.tree_positions:
		if t.distance_to(home) < tree.distance_to(home):
			tree = t
	player.position = Vector3(tree.x + 6.0, terrain.height_at(tree.x + 6.0, tree.z + 3.0) + 0.1, tree.z + 3.0)
	player.yaw = atan2(6.0, 3.0)
	player.pitch = 0.1
	player._apply_look()
	await frames(20)
	await shot("2b_close")
	player.respawn()
	await frames(20)

	var start := player.position
	await hold(KEY_W, 90)
	check(player.position.distance_to(start) > 4.0, "W walks forward (moved %.1f m)" % player.position.distance_to(start))
	var yaw := player.yaw
	await hold(KEY_LEFT, 20)
	check(player.yaw > yaw, "left arrow turns left")
	var y := player.position.y
	key(KEY_SPACE, true)
	await frames(15)
	check(player.position.y > y + 0.4, "Space jumps")
	key(KEY_SPACE, false)
	await frames(60)

	var body := player.position
	await tap(KEY_TAB)
	check(main.mode == main.Mode.GOD and main.god.camera.current, "Tab opens God View")
	var focus: Vector3 = main.god.focus
	await hold(KEY_D, 30)
	check(main.god.focus.distance_to(focus) > 3.0, "God View pans")
	check(player.position.distance_to(body) < 0.05, "your body stays put while in God View")
	var dist: float = main.god.distance
	await hold(KEY_Q, 20)
	check(main.god.distance > dist, "Q zooms out")
	await shot("3_god")
	await tap(KEY_TAB)
	check(main.mode == main.Mode.WALK, "Tab returns to your body")

	await tap(KEY_ESCAPE)
	check(main.mode == main.Mode.PAUSED and main.ui.pause_panel.visible, "Esc pauses")
	await shot("4_pause")
	main.ui.open_settings(main.ui.pause_panel)
	await frames(5)
	await shot("5_settings")
	main.settings.quality = 0
	main.ui.settings_changed.emit()
	var saved := Settings.new()
	saved.path = main.settings.path
	saved.load_file()
	check(saved.quality == 0, "settings are saved")
	main.ui.show_only(main.ui.pause_panel)
	await tap(KEY_ESCAPE)
	check(main.mode == main.Mode.WALK, "Esc resumes")
	await _check_review_bugs()
	await _check_life()
	await _check_food_and_saving()
	await _check_build_3_findings()
	await _check_rest()
	await _check_continuity()
	await _check_places()
	await _check_berries()
	await _check_idle()
	await _check_save_safety()
	await _check_possession()
	await _check_save_blocked()
	await _check_eating_by_hand()
	_check_old_worlds_and_version()
	await _check_meetings()
	_check_memories()
	_check_retire_failures()
	await _check_wave_on_screen()
	_check_rain()
	await _check_rain_on_island()
	_check_shelter_guards()
	_check_pieces()
	await _check_pieces_on_island()
	_check_roofs()
	_check_exact_restore_and_hands()
	await _check_roofs_on_island()
	await _check_borrowed_animation()
	await _check_low_setting()
	main.settings.quality = 1
	main.apply_settings(false)

	# Walk into the lake and make sure you neither drown nor fall through.
	player.respawn()
	await frames(10)
	await hold(KEY_W, 480)
	var ground := terrain.height_at(player.position.x, player.position.z)
	check(ground > -1.5 and player.position.y > ground - 0.3, "the lake stops you wading too deep (ground %.2f)" % ground)
	await shot("6_lake")

	# Wander in every direction for a while; nobody should end up under the world.
	var lowest := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	Engine.time_scale = 3.0
	for leg in 24:
		player.yaw = rng.randf() * TAU
		key(KEY_W, true)
		key(KEY_SHIFT, true)
		for i in 60:
			await frames(1)
			lowest = minf(lowest, player.position.y - terrain.height_at(player.position.x, player.position.z))
		key(KEY_W, false)
		key(KEY_SHIFT, false)
	Engine.time_scale = 1.0
	check(lowest > -0.5, "never fell through the ground while wandering (lowest %.2f)" % lowest)

	main.set_mode(main.Mode.GOD)
	main.god.focus = Vector3.ZERO
	main.god.distance = 130.0
	await frames(10)
	await shot("7_island")
	print("DRAW CALLS %d  PRIMITIVES %d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("RESULT: %d failures" % failures)
	get_tree().quit(1 if failures > 0 else 0)
