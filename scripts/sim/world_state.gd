class_name WorldState
extends RefCounted
## The truth about the world: time, people, places to drink and eat, what happened.
## No nodes, meshes or cameras in here, so graphics can be replaced without touching it.

const SAVE_VERSION := 1
const START_MINUTE := Tuning.START_MINUTE
const MINUTES_PER_DAY := 1440
const DAYS_PER_YEAR := 365
const REACH := Tuning.REACH
const WALK_SPEED := Tuning.WALK_SPEED
const MAX_EVENTS := 500
const NEEDS := Tuning.NEEDS

var minute := START_MINUTE
var people: Array[Dictionary] = []
var sources: Array[Dictionary] = []
var events: Array[Dictionary] = []
## Given (from, to), returns points to walk through. Empty means no way there.
var find_path := func(from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([from, to])

var _leftover := 0.0

func day() -> int:
	return minute / MINUTES_PER_DAY

static func time_text(at_minute: int) -> String:
	var m := at_minute % MINUTES_PER_DAY
	return "Day %d  %02d:%02d" % [at_minute / MINUTES_PER_DAY + 1, m / 60, m % 60]

func clock_text() -> String:
	return time_text(minute)

func age(person: Dictionary) -> int:
	return maxi(0, floori(float(day() - int(person.birth_day)) / DAYS_PER_YEAR))

func add_person(id: String, person_name: String, birth_day: int, position: Vector2, thirst: int, hunger := 0) -> Dictionary:
	var p := {"id": id, "name": person_name, "birth_day": birth_day, "position": position, "thirst": thirst,
		"hunger": hunger, "activity": "idle", "need": "", "target": "", "path": PackedVector2Array(), "timer": 0, "home": position}
	people.append(p)
	return p

func add_source(id: String, position: Vector2, place := "water") -> Dictionary:
	var s := {"id": id, "position": position, "available": true, "place": place}
	sources.append(s)
	return s

## Move time forward. Whole minutes are processed one at a time so nothing is skipped.
func advance(game_minutes: float) -> void:
	_leftover += game_minutes
	while _leftover >= 1.0:
		_leftover -= 1.0
		step()

## How far into the next minute we are, for smooth drawing.
func partial() -> float:
	return _leftover

func step() -> void:
	minute += 1
	for p in people:
		for key in NEEDS:
			if minute % int(NEEDS[key].every) == 0:
				p[key] = mini(100, p[key] + 1)
		_live(p)

func _live(p: Dictionary) -> void:
	if p.need != "" and p.activity == NEEDS[p.need].doing:
		p.timer -= 1
		if p.timer <= 0:
			_finish(p)
	elif p.need != "" and p.activity == NEEDS[p.need].going:
		_walk(p)
	else:
		for key in NEEDS:
			if p[key] >= NEEDS[key].at and _seek(p, key):
				return
		if p.activity == "going home":
			_walk(p)

func _source(id: String) -> Dictionary:
	for s in sources:
		if s.id == id:
			return s
	return {}

## The thing being used must be the one they set out for: still there and in reach.
func _can_use(p: Dictionary) -> bool:
	var s := _source(p.target)
	return not s.is_empty() and s.available and p.position.distance_to(s.position) <= REACH

## Head for the source with the shortest way to it. Ones with no way there are passed over.
func _seek(p: Dictionary, key: String) -> bool:
	var best_path := PackedVector2Array()
	var best_length := INF
	var best_id := ""
	for s in sources:
		if not s.available or s.place != NEEDS[key].place:
			continue
		var path: PackedVector2Array = find_path.call(p.position, s.position)
		if path.is_empty():
			continue
		var length := 0.0
		var from: Vector2 = p.position
		for point in path:
			length += from.distance_to(point)
			from = point
		# Equal distances go to the lower id, so the same world always plays the same way.
		if length < best_length or (is_equal_approx(length, best_length) and s.id < best_id):
			best_path = path
			best_length = length
			best_id = s.id
	if best_id != "":
		p.path = best_path
		p.need = key
		p.target = best_id
		p.activity = NEEDS[key].going
		return true
	p.need = ""
	p.target = ""
	p.activity = NEEDS[key].searching
	return false

func _walk(p: Dictionary) -> void:
	var left := WALK_SPEED
	var path: PackedVector2Array = p.path
	while left > 0.0 and not path.is_empty():
		var gap: float = p.position.distance_to(path[0])
		p.position = p.position.move_toward(path[0], left)
		left -= gap
		if left >= 0.0:
			path.remove_at(0)
	p.path = path
	if p.need == "":
		if path.is_empty():
			p.activity = "idle"
		return
	var need: Dictionary = NEEDS[p.need]
	var s := _source(p.target)
	if _can_use(p):
		p.path = PackedVector2Array()
		p.activity = need.doing
		p.timer = need.minutes
	elif s.is_empty() or not s.available or path.is_empty():
		p.path = PackedVector2Array()
		p.activity = need.searching
		p.need = ""
		p.target = ""

func _finish(p: Dictionary) -> void:
	var key: String = p.need
	var need: Dictionary = NEEDS[key]
	var usable := _can_use(p)
	var source_id: String = p.target
	p.need = ""
	p.target = ""
	if not usable:
		p.activity = need.searching
		return
	var before: int = p[key]
	p[key] = maxi(0, before - int(need.relief))
	events.append({"minute": minute, "person": p.id, "type": need.done, "source": source_id, "before": before, "after": p[key]})
	if events.size() > MAX_EVENTS:
		events.remove_at(0)
	p.path = find_path.call(p.position, p.home)
	p.activity = "going home" if not p.path.is_empty() else "idle"

func need_text(p: Dictionary) -> String:
	var parts: Array[String] = []
	parts.append("Thirsty" if p.thirst >= 60 else ("A little dry" if p.thirst >= 40 else "Not thirsty"))
	parts.append("Hungry" if p.hunger >= 60 else ("Peckish" if p.hunger >= 40 else "Well fed"))
	return ", ".join(parts)

# ---- Saving -----------------------------------------------------------------

func to_dict() -> Dictionary:
	var saved_people := []
	for p in people:
		saved_people.append({"id": p.id, "name": p.name, "birth_day": p.birth_day, "thirst": p.thirst, "hunger": p.hunger,
			"x": p.position.x, "z": p.position.y, "home_x": p.home.x, "home_z": p.home.y})
	return {"version": SAVE_VERSION, "minute": minute, "people": saved_people, "events": events.duplicate(true)}

## Applies a save on top of a freshly set up world. Returns false, changing nothing, if it is not usable.
## Half-finished walks and drinks are not saved; people simply decide again.
func apply_dict(data: Variant) -> bool:
	if not data is Dictionary or int(data.get("version", 0)) != SAVE_VERSION or not data.get("people") is Array:
		return false
	for entry in data.people:
		if not entry is Dictionary or not entry.has_all(["id", "x", "z"]):
			return false
	minute = int(data.get("minute", START_MINUTE))
	for entry in data.people:
		for p in people:
			if p.id != entry.id:
				continue
			for key in ["birth_day", "thirst", "hunger"]:
				p[key] = int(entry.get(key, p[key]))
			p.position = Vector2(entry.x, entry.z)
			p.home = Vector2(entry.get("home_x", p.home.x), entry.get("home_z", p.home.y))
			p.activity = "idle"
			p.need = ""
			p.target = ""
			p.path = PackedVector2Array()
	events.clear()
	for e in data.get("events", []):
		for key in ["minute", "before", "after"]:
			e[key] = int(e[key])
		events.append(e)
	return true
