class_name Life
extends Node3D
## Joins the world state to the scene: runs time and draws the people and the spring.

const SPEEDS := Tuning.SPEEDS

var state := WorldState.new()
var views: Array[PersonView] = []
var navigation := Navigation.new()
var running := true
## True on the title screen: the world waits until you are in it.
var held := false
var speed_index := 0
var selected: PersonView
## The spring or bush being looked at, by id. Empty when none. Never set together with a person.
var selected_place := ""
var marker: MeshInstance3D
## A faint ring round the cover of whoever is selected.
var cover_ring: MeshInstance3D
## True while the world is being seen from above.
var from_above := false
## The loose things, drawn where they lie, by id.
var piece_nodes := {}
## What you would wedge up if you pressed R now, drawn faintly where it would go.
var ghost: MeshInstance3D
## A small ring under the thing R would pick up.
var reach_ring: MeshInstance3D
## Drawn over a roof being looked at, so the leaves above do not hide it.
var _shows_through: StandardMaterial3D
var _library: ModelLibrary
var _terrain: WorldTerrain
## Food bushes that can be drawn picked bare, by source id.
var bushes := {}
var following := false
var saves := SaveGame.new()
var _since_save := 0.0
## Name of a save that could not be used and was set aside. Empty normally.
var refused := ""

func setup(terrain: WorldTerrain, scenery: Scenery, world_seed: int) -> void:
	_terrain = terrain
	_library = scenery.library
	_make_marker()
	navigation.build(terrain, scenery.tree_positions)
	state.find_path = navigation.path
	for t in scenery.tree_positions:
		var small: bool = scenery.tree_sizes.get(t, 1.0) < 1.0
		state.add_tree(Vector2(t.x, t.z), Tuning.CANOPY_SMALL if small else Tuning.CANOPY)
	var spring := _open_spot(terrain, Vector2(-7, -5))
	var camp := _open_spot(terrain, Vector2(8, 3))
	state.add_source("spring-1", spring)
	var berries := _open_spot(terrain, Vector2(10, -6))
	# Born so that she turns 25 on the second day.
	state.add_person("person-1", "Mara", -9124, camp, 58, 30, 10)
	state.add_person("person-2", "Ivo", -11415, _open_spot(terrain, Vector2(-9, 7)), 20, 57, 30)
	state.add_source("berries-1", berries, "food")
	_add_landmarks(terrain, scenery, camp)
	_add_pieces(terrain, scenery, camp)
	state.seed_value = world_seed
	state.world_id = "%x-%08x" % [int(Time.get_unix_time_from_system()), randi()]
	var mesh := MeshInstance3D.new()
	mesh.mesh = scenery.library.mesh("spring")
	mesh.position = Vector3(spring.x, terrain.height_at(spring.x, spring.y), spring.y)
	add_child(mesh)
	var bush := MeshInstance3D.new()
	bush.mesh = scenery.library.mesh("berries")
	bush.position = Vector3(berries.x, terrain.height_at(berries.x, berries.y), berries.y)
	add_child(bush)
	# A borrowed bush model is left as it is; only ours knows which part is the berries.
	if not scenery.library.has_override("berries"):
		bushes["berries-1"] = {"node": bush, "ripe": bush.mesh, "bare": _without_last_surface(bush.mesh)}
	for p in state.people:
		var view := PersonView.new()
		add_child(view)
		view.setup(p, terrain, scenery.library)
		# Names sit a line apart, so two people in one spot can both be read.
		view.label.offset = Vector2(0, 40 * views.size())
		views.append(view)

## Two places to walk to from camp: the water's edge and the nearest trees.
func _add_landmarks(terrain: WorldTerrain, scenery: Scenery, camp: Vector2) -> void:
	var toward := (WorldTerrain.LAKE - camp).normalized()
	var shore := camp
	for r in range(1, 30):
		var at := (camp + toward * r).round()
		if terrain.height_at(at.x, at.y) < 0.35:
			break
		# The bank slopes, so this allows more than _open_spot does.
		if not navigation.grid.is_point_solid(Vector2i(at)) and terrain.steepness_at(at.x, at.y) < 0.6:
			shore = at
	if shore != camp and not navigation.path(camp, shore).is_empty():
		state.add_landmark("shore", shore, "walking to the water's edge", "watching the water")
	var nearest := Vector2.INF
	for t in scenery.tree_positions:
		if camp.distance_to(Vector2(t.x, t.z)) < camp.distance_to(nearest):
			nearest = Vector2(t.x, t.z)
	if nearest != Vector2.INF:
		var edge := _open_spot(terrain, nearest.move_toward(camp, 3.0))
		if not navigation.path(camp, edge).is_empty():
			state.add_landmark("trees", edge, "walking to the trees", "looking at the trees")

## Things to pick up: one of each kind near camp and the rest under the closest trees, in
## the same places every time.
func _add_pieces(terrain: WorldTerrain, scenery: Scenery, camp: Vector2) -> void:
	var trunks: Array = scenery.tree_positions.map(func(t): return Vector2(t.x, t.z))
	trunks.sort_custom(func(a, b): return camp.distance_squared_to(a) < camp.distance_squared_to(b))
	var counts := {}
	var order := ["branch", "leaf", "bark", "branch", "leaf", "bark", "branch", "leaf", "bark", "branch", "leaf"]
	for n in order.size():
		var kind: String = order[n]
		counts[kind] = counts.get(kind, 0) + 1
		var anchor: Vector2 = camp if n < 3 else trunks[(n - 3) % 4]
		var at := _loose_spot(terrain, anchor, camp, n)
		if at != Vector2.INF:
			state.add_piece("%s-%d" % [kind, counts[kind]], kind, at)

## Open, fairly flat ground a few metres from "anchor" that can be walked to from camp,
## clear of other loose things and of the spring and bush. INF if there is none.
func _loose_spot(terrain: WorldTerrain, anchor: Vector2, camp: Vector2, n: int) -> Vector2:
	for attempt in 64:
		var at := anchor + Vector2.from_angle(n * 2.4 + attempt * 0.9) * (2.2 + (attempt % 5) * 0.6)
		var cell := Vector2i(at.round())
		if navigation.grid.is_point_solid(cell) or terrain.steepness_at(at.x, at.y) > 0.3 or terrain.height_at(at.x, at.y) < 0.35:
			continue
		if state.pieces.any(func(o): return o.position.distance_to(at) < 1.6):
			continue
		if state.sources.any(func(s): return s.position.distance_to(at) < 2.5):
			continue
		if not navigation.path(camp, at).is_empty():
			return at
	return Vector2.INF

## The mesh for one kind of loose thing.
func piece_mesh(kind: String) -> Mesh:
	return _library.mesh(kind)

## Where a thing is drawn: on the ground, in someone's arms, or up in a tree.
func _piece_position(thing: Dictionary) -> Vector3:
	if thing.slot >= 0:
		return roof_transform(thing.kind, thing.trunk, thing.slot).origin
	var at: Vector2 = thing.position
	if thing.holder != "":
		at = state._person(thing.holder).get("position", at)
	return Vector3(at.x, _terrain.height_at(at.x, at.y), at.y)

## Something wedged into a trunk: its length runs out from the tree, level with a slight
## fall, above head height. Leaf and slab are stretched to cover the patch that stays dry,
## so what you see is what the rule does.
func roof_transform(kind: String, trunk: Vector2, slot: int) -> Transform3D:
	var box := piece_mesh(kind).get_aabb()
	var out := WorldState.slot_dir(slot)
	var along := Vector3(out.x, 0, out.y)
	var across := along.cross(Vector3.UP)
	var branch := kind == "branch"
	var length := 1.75 if branch else Tuning.ROOF_DRY * 2.0
	var width := box.size.z if branch else Tuning.ROOF_DRY * 2.0
	var basis := Basis(across, -0.12) * Basis(along, Vector3.UP, across)
	basis = basis * Basis.from_scale(Vector3(length / box.size.x, 1.0, width / box.size.z))
	var middle := trunk + out * (1.05 if branch else Tuning.ROOF_OUT)
	var floor_at := WorldState.slot_point(trunk, slot)
	var height: float = {"branch": 2.0, "leaf": 2.1, "bark": 2.05}.get(kind, 2.05)
	var origin := Vector3(middle.x, _terrain.height_at(floor_at.x, floor_at.y) + height, middle.y)
	return Transform3D(basis, origin - basis * Vector3(box.get_center().x, 0, box.get_center().z))

## Loose things lie where the world says; carried ones are drawn by whoever has them.
func _show_pieces() -> void:
	# A thing that is no longer in the world is no longer drawn.
	for id in piece_nodes.keys():
		if state.piece(id).is_empty():
			piece_nodes[id].queue_free()
			piece_nodes.erase(id)
	for thing in state.pieces:
		if not piece_nodes.has(thing.id):
			var made := MeshInstance3D.new()
			add_child(made)
			piece_nodes[thing.id] = made
		var node: MeshInstance3D = piece_nodes[thing.id]
		node.mesh = piece_mesh(thing.kind)
		node.visible = thing.holder == ""
		if thing.slot >= 0:
			node.transform = roof_transform(thing.kind, thing.trunk, thing.slot)
		else:
			node.transform = Transform3D(Basis(Vector3.UP, fposmod(hash(thing.id), TAU)), _piece_position(thing))
	for v in views:
		var held := state.held_by(v.person.id)
		v.hold(held.get("kind", ""), null if held.is_empty() else piece_mesh(held.kind))

## Show what R would do, from the offer the world makes: a faint copy of what would go up,
## or a ring under what would be picked up. An empty offer shows neither.
func preview(offer: Dictionary) -> void:
	var verb: String = offer.get("verb", "")
	ghost.visible = verb == "wedge"
	reach_ring.visible = verb == "pick up"
	if ghost.visible:
		var kind: String = state.piece(offer.piece).kind
		ghost.mesh = piece_mesh(kind)
		ghost.transform = roof_transform(kind, offer.trunk, offer.slot)
	if reach_ring.visible:
		var thing := state.piece(offer.piece)
		var at: Vector2 = thing.position
		reach_ring.position = Vector3(at.x, _terrain.height_at(at.x, at.y) + 0.12, at.y)

## The dry ground under the roof you are looking at, or under what the selected person is
## standing under or heading for.
func _show_cover_ring() -> void:
	cover_ring.visible = false
	for node: MeshInstance3D in piece_nodes.values():
		node.material_overlay = null
	if not from_above:
		return
	var at := Vector2.INF
	var dry := Tuning.ROOF_DRY
	var looked_at := state.piece(selected_place)
	if not looked_at.is_empty() and state.is_roof(looked_at):
		at = looked_at.position
	elif selected != null and selected.person.need == "shelter":
		var spot: Vector2 = selected.person.spot
		var roof := state.roof_over(spot)
		if selected.person.target == "roof" and not roof.is_empty():
			at = roof.position
		else:
			for tree in state.trees:
				if tree.distance_to(spot) <= state.dry_round(tree):
					at = tree
					dry = state.dry_round(tree)
					break
	if at == Vector2.INF:
		return
	var roofed := state.roof_over(at)
	if not roofed.is_empty() and piece_nodes.has(roofed.id):
		piece_nodes[roofed.id].material_overlay = _shows_through
	cover_ring.position = Vector3(at.x, _terrain.height_at(at.x, at.y) + 0.15, at.y)
	cover_ring.scale = Vector3(dry / Tuning.CANOPY, 1.0, dry / Tuning.CANOPY)
	cover_ring.visible = true

func _without_last_surface(full: Mesh) -> ArrayMesh:
	var bare := ArrayMesh.new()
	for i in full.get_surface_count() - 1:
		bare.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, full.surface_get_arrays(i))
		bare.surface_set_material(i, full.surface_get_material(i))
	return bare

## Berries show while there are any to pick.
func _show_stock() -> void:
	for s in state.sources:
		if bushes.has(s.id):
			var b: Dictionary = bushes[s.id]
			b.node.mesh = b.ripe if s.stock > 0 else b.bare

func _open_spot(terrain: WorldTerrain, near: Vector2) -> Vector2:
	for r in 20:
		for i in 16:
			var at := (near + Vector2.from_angle(TAU * i / 16.0) * r).round()
			if not navigation.grid.is_point_solid(Vector2i(at)) and terrain.steepness_at(at.x, at.y) < 0.25:
				return at
	return near

## Loads the newest save that works and returns it; empty if none did. A file that cannot be
## used is kept under another name.
func load_saved() -> Dictionary:
	for candidate in [saves.path, saves.path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var data := saves.parse(candidate)
		if not data.is_empty() and state.apply_dict(data):
			for v in views:
				v.snap()
			return data
		var kept := saves.set_aside(candidate)
		if kept != "":
			refused = kept.get_file()
			push_warning("Save could not be used; kept as " + refused)
	return {}

func save(extra := {}) -> void:
	var data := state.to_dict()
	data.merge(extra)
	saves.write(data)
	_since_save = 0.0

## Autosave is due.
func wants_save() -> bool:
	return _since_save > Tuning.AUTOSAVE_SECONDS

func speed() -> float:
	return SPEEDS[speed_index] if running else 0.0

func _process(delta: float) -> void:
	var pace := 0.0 if held else speed()
	state.advance(delta * pace * Tuning.MINUTES_PER_SECOND)
	_since_save += delta
	_show_stock()
	_show_pieces()
	_show_cover_ring()
	if state.piece(selected_place) != {}:
		marker.position = _piece_position(state.piece(selected_place)) + Vector3(0, 0.25, 0)
	for v in views:
		v.picked = from_above and v == selected
		v.other = null
		var facing: String = v.person.hail_to if v.person.hail_left > 0 else v.person.target
		for o in views:
			if o != v and o.person.id == facing:
				v.other = o
		v.refresh(delta * maxf(1.0, pace), running and not held)

func _make_marker() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 1.5
	ring.outer_radius = 1.75
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.55)
	marker = MeshInstance3D.new()
	marker.mesh = ring
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	add_child(marker)
	var wide := TorusMesh.new()
	wide.inner_radius = Tuning.CANOPY - 0.08
	wide.outer_radius = Tuning.CANOPY
	var faint: StandardMaterial3D = mat.duplicate()
	faint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	faint.albedo_color.a = 0.45
	faint.no_depth_test = true
	cover_ring = MeshInstance3D.new()
	cover_ring.mesh = wide
	cover_ring.material_override = faint
	cover_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cover_ring.visible = false
	add_child(cover_ring)
	var see_through: StandardMaterial3D = faint.duplicate()
	see_through.no_depth_test = false
	see_through.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shows_through = see_through.duplicate()
	_shows_through.no_depth_test = true
	_shows_through.albedo_color.a = 0.6
	see_through.albedo_color.a = 0.28
	ghost = MeshInstance3D.new()
	ghost.material_override = see_through
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.visible = false
	add_child(ghost)
	var small := TorusMesh.new()
	small.inner_radius = 0.6
	small.outer_radius = 0.7
	reach_ring = MeshInstance3D.new()
	reach_ring.mesh = small
	reach_ring.material_override = faint
	reach_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reach_ring.visible = false
	add_child(reach_ring)

func place_position(source: Dictionary) -> Vector3:
	var at: Vector2 = source.position
	return Vector3(at.x, _terrain.height_at(at.x, at.y), at.y)

## An id that is not there leaves nothing selected.
func select_place(id: String) -> void:
	selected = null
	following = false
	selected_place = ""
	marker.scale = Vector3.ONE
	for s in state.sources:
		if s.id == id:
			selected_place = id
			marker.position = place_position(s) + Vector3(0, 0.25, 0)
	var thing := state.piece(id)
	if not thing.is_empty():
		selected_place = id
		marker.scale = Vector3.ONE * 0.6
		marker.position = _piece_position(thing) + Vector3(0, 0.25, 0)

## The next spring or bush, as a position to look at. Null when there are none.
func next_place() -> Variant:
	if state.sources.is_empty():
		selected_place = ""
		return null
	var i := -1
	for k in state.sources.size():
		if state.sources[k].id == selected_place:
			i = k
	var s: Dictionary = state.sources[(i + 1) % state.sources.size()]
	select_place(s.id)
	return place_position(s)

func clear_selection() -> void:
	selected = null
	selected_place = ""
	following = false

func select_next() -> void:
	selected_place = ""
	var i := views.find(selected)
	selected = views[(i + 1) % views.size()]
	following = true

func describe(v: PersonView) -> String:
	var p := v.person
	var doing := String(p.activity)
	for o in views:
		if p.hail_left > 0 and o.person.id == p.hail_to:
			doing = "waving to " + String(o.person.name)
	var lines := ["%s, %d" % [p.name, state.age(p)], doing.left(1).to_upper() + doing.substr(1)]
	var why := state.why_text(p)
	if why != "":
		lines.append(why)
	lines.append(state.need_text(p))
	var held := state.held_by(p.id)
	if not held.is_empty():
		lines.append("Carrying a " + state.piece_name(held.kind))
	lines.append_array(state.recent_lines(p.id))
	lines.append("N  next person   Esc  close")
	return "\n".join(lines)

## What a spring or bush is, who wants it and who used it last; or what a loose thing is.
func describe_place(id: String) -> String:
	var keys := "B  next place   Esc  close" if state.piece(id).is_empty() else "Esc  close"
	return "\n".join(state.place_lines(id) + [keys])
