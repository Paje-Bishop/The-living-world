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
## Places worth a walk when there is nothing else to do. Part of the island, so not saved.
var landmarks: Array[Dictionary] = []
## Given (from, to), returns points to walk through. Empty means no way there.
var find_path := func(from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([from, to])

## Id of the person a player is walking as. Their own will is set aside; their needs still
## grow. Not saved.
var possessed := ""
## How the last meal or drink taken by hand ended, for the screen to show and clear.
var use_note := ""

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

func add_person(id: String, person_name: String, birth_day: int, position: Vector2, thirst: int, hunger := 0, tiredness := 0) -> Dictionary:
	var p := {"id": id, "name": person_name, "birth_day": birth_day, "position": position, "thirst": thirst,
		"hunger": hunger, "tiredness": tiredness, "slept_from": 0, "why": "", "activity": "idle", "need": "", "target": "", "path": PackedVector2Array(), "timer": 0, "home": position}
	people.append(p)
	return p

func add_source(id: String, position: Vector2, place := "water") -> Dictionary:
	var s := {"id": id, "position": position, "available": true, "place": place}
	# Only food runs out. "regrow_at" is the minute the next serving ripens, 0 when full.
	if place == "food":
		s.merge({"capacity": Tuning.BERRY_STOCK, "stock": Tuning.BERRY_STOCK, "regrow_at": 0})
	sources.append(s)
	return s

func add_landmark(id: String, position: Vector2, going: String, doing: String) -> void:
	landmarks.append({"id": id, "position": position, "going": going, "doing": doing})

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
	for s in sources:
		if s.has("stock") and s.regrow_at > 0 and minute >= s.regrow_at:
			s.stock += 1
			s.regrow_at = minute + Tuning.BERRY_REGROW if s.stock < s.capacity else 0
	for p in people:
		var asleep: bool = p.activity == "sleeping"
		for key in NEEDS:
			if minute % (int(NEEDS[key].every) * (Tuning.SLEEP_NEED_SLOWDOWN if asleep else 1)) == 0:
				p[key] = mini(100, p[key] + 1)
		if asleep:
			if minute % Tuning.SLEEP_EVERY == 0:
				p.tiredness = maxi(0, p.tiredness - 1)
		elif minute % Tuning.TIRE_EVERY == 0:
			p.tiredness = mini(100, p.tiredness + 1)
		_live(p)

## Why this person cannot be taken over right now; empty if they can.
func cannot_possess(p: Dictionary) -> String:
	if p.activity == "sleeping":
		return "sleeping"
	for key in NEEDS:
		if p.activity == NEEDS[key].doing:
			return NEEDS[key].doing
	return ""

## An errand they were on the way to is dropped; nothing has been used yet.
func possess(id: String) -> bool:
	for p in people:
		if p.id == id and possessed == "" and cannot_possess(p) == "":
			_set_idle(p)
			p.activity = "led by you"
			possessed = id
			use_note = ""
			return true
	return false

## They stay where they are and decide for themselves from the next minute.
func release() -> void:
	for p in people:
		if p.id == possessed:
			_set_idle(p)
	possessed = ""

## What the person being led could drink or eat from where they stand: {source, need, ok, text}.
## A usable place wins over a nearer one that is not. Empty when nothing is in reach.
func use_offer() -> Dictionary:
	var p := _led()
	if p.is_empty() or using() != "":
		return {}
	var best := {}
	var best_gap := INF
	for s in sources:
		var gap: float = p.position.distance_to(s.position)
		if gap > REACH or not _open_between(p.position, s.position):
			continue
		var offer := _offer(p, s)
		if not best.is_empty():
			if best.ok and not offer.ok:
				continue
			if best.ok == offer.ok and (gap > best_gap or (is_equal_approx(gap, best_gap) and s.id > best.source)):
				continue
		best = offer
		best_gap = gap
	return best

func _offer(p: Dictionary, s: Dictionary) -> Dictionary:
	var water: bool = s.place == "water"
	var key := "thirst" if water else "hunger"
	var offer := {"source": s.id, "need": key, "ok": false, "text": ""}
	if not _has_serving(s):
		offer.text = "Nothing here right now"
		if s.get("regrow_at", 0) > 0:
			offer.text = "Picked bare. Next ripens " + time_text(s.regrow_at)
	elif p[key] <= 0:
		offer.text = "Not thirsty" if water else "Not hungry"
	else:
		offer.ok = true
		offer.text = "Drink from the spring" if water else "Eat berries (%d of %d ripe)" % [s.stock, s.capacity]
	return offer

## No reaching across water, a cliff or a tree trunk.
func _open_between(from: Vector2, to: Vector2) -> bool:
	var path: PackedVector2Array = find_path.call(from, to)
	var length := 0.0
	var at := from
	for point in path:
		length += at.distance_to(point)
		at = point
	return not path.is_empty() and length <= REACH * 2.0

## The person being led starts on what is offered. It takes as long as it does for anyone.
func begin_use() -> bool:
	var offer := use_offer()
	if offer.is_empty() or not offer.ok:
		return false
	var p := _led()
	var need: Dictionary = NEEDS[offer.need]
	p.need = offer.need
	p.target = offer.source
	p.activity = need.doing
	p.timer = need.minutes
	use_note = ""
	return true

## "drinking" or "eating" while the person being led is at it, otherwise empty.
func using() -> String:
	var p := _led()
	if p.is_empty() or not NEEDS.has(p.need) or p.activity != NEEDS[p.need].doing:
		return ""
	return p.activity

## How far through it they are, 0 to 1.
func use_progress() -> float:
	if using() == "":
		return 0.0
	var p := _led()
	var total := float(NEEDS[p.need].minutes)
	return clampf((total - p.timer + _leftover) / total, 0.0, 1.0)

func _led() -> Dictionary:
	for p in people:
		if p.id == possessed:
			return p
	return {}

## One minute of a drink or meal taken by hand. They stay led when it ends.
func _use_by_hand(p: Dictionary) -> void:
	if using() == "":
		return
	var need: Dictionary = NEEDS[p.need]
	if not _can_use(p):
		var s := _source(p.target)
		use_note = "Someone else finished the berries" if not s.is_empty() and s.has("stock") and s.stock == 0 else "It is no longer there"
	else:
		p.timer -= 1
		if p.timer > 0:
			return
		use_note = "You %s" % need.done
		_consume(p, {"led": true})
	_set_idle(p)
	p.activity = "led by you"

func _set_idle(p: Dictionary) -> void:
	p.activity = "idle"
	p.need = ""
	p.target = ""
	p.why = ""
	p.timer = 0
	p.path = PackedVector2Array()

func is_night() -> bool:
	var hour := (minute % MINUTES_PER_DAY) / 60.0
	return hour >= Tuning.BEDTIME or hour < Tuning.SUNRISE

func _wants_sleep(p: Dictionary) -> bool:
	return p.tiredness >= Tuning.EXHAUSTED or (is_night() and p.tiredness >= Tuning.BED_TIRED)

func _live(p: Dictionary) -> void:
	if p.id == possessed:
		_use_by_hand(p)
		return
	if p.activity == "sleeping":
		_sleep(p)
	elif NEEDS.has(p.need) and p.activity == NEEDS[p.need].doing:
		p.timer -= 1
		if p.timer <= 0:
			_finish(p)
	elif NEEDS.has(p.need) and p.activity == NEEDS[p.need].going:
		_walk(p)
	else:
		var unmet := ""
		for key in NEEDS:
			if p[key] >= NEEDS[key].at:
				if _seek(p, key):
					return
				if unmet == "":
					unmet = key
		if p.need == "rest":
			_walk(p)
		elif _wants_sleep(p):
			_go_to_bed(p)
		elif p.activity == "going home":
			_walk(p)
		elif unmet != "":
			_wait(p, unmet)
		else:
			_pass_time(p)

## Nothing pressing. Carry on with the current spell, or pick the next one. Anything above
## in _live (a need, bedtime) takes over on the very next minute.
func _pass_time(p: Dictionary) -> void:
	var spot := _landmark(p.target)
	if not spot.is_empty() and p.activity == spot.going:
		_walk(p)
	elif p.timer > 0 and is_idling(p):
		p.timer -= 1
		if p.timer <= 0:
			p.activity = "idle"
			p.target = ""
	else:
		_choose_idle(p)

## Sitting, looking around, or stopped at a landmark.
func is_idling(p: Dictionary) -> bool:
	if p.activity in ["sitting", "looking around"]:
		return true
	return landmarks.any(func(l): return l.id == p.target and l.doing == p.activity)

## The choice comes only from who they are and the minute, so a reload changes nothing.
func _choose_idle(p: Dictionary) -> void:
	p.target = ""
	p.timer = 0
	if not _at_home(p):
		var back: PackedVector2Array = find_path.call(p.position, p.home)
		if not back.is_empty():
			p.path = back
			p.activity = "going home"
			_walk(p)
			return
	var roll: int = rand_from_seed(hash("%s:%d" % [p.id, minute]))[0]
	var length := Tuning.IDLE_MIN + (roll / 97) % (Tuning.IDLE_MAX - Tuning.IDLE_MIN + 1)
	if _at_home(p) and not is_night() and not landmarks.is_empty() and roll % Tuning.STROLL_ONE_IN == 0:
		var spot: Dictionary = landmarks[(roll / 7) % landmarks.size()]
		var way: PackedVector2Array = find_path.call(p.position, spot.position)
		if not way.is_empty():
			p.path = way
			p.target = spot.id
			p.activity = spot.going
			p.timer = length  # counts down once they are there
			return
	p.activity = "sitting" if (roll / 11) % 2 == 0 else "looking around"
	p.timer = length

func _landmark(id: String) -> Dictionary:
	for l in landmarks:
		if l.id == id:
			return l
	return {}

## Nothing to be had. They go home and try again each minute, rather than stand where they stopped.
func _wait(p: Dictionary, key: String) -> void:
	p.need = ""
	p.target = ""
	if not _at_home(p):
		p.path = find_path.call(p.position, p.home)
		if not p.path.is_empty():
			p.activity = "going home"
			_walk(p)
			return
	p.activity = NEEDS[key].searching

## Home to sleep. With no way there they lie down where they are; nobody is moved by magic.
func _go_to_bed(p: Dictionary) -> void:
	p.need = "rest"
	p.target = "home"
	p.why = "exhausted" if p.tiredness >= Tuning.EXHAUSTED else "night"
	p.path = PackedVector2Array() if _at_home(p) else find_path.call(p.position, p.home)
	if p.path.is_empty():
		_lie_down(p)
	else:
		p.activity = "walking home to sleep"

func _at_home(p: Dictionary) -> bool:
	return p.position.distance_to(p.home) <= REACH

func _lie_down(p: Dictionary) -> void:
	p.path = PackedVector2Array()
	p.target = "home" if _at_home(p) else "ground"
	p.activity = "sleeping"
	p.slept_from = p.tiredness

## They wake rested in daylight, or for a strong need they can actually do something about.
func _sleep(p: Dictionary) -> void:
	for key in NEEDS:
		if p[key] >= Tuning.WAKE_NEED and not _best_source(p, key).is_empty():
			_wake(p, key)
			_seek(p, key)
			return
	if not is_night() and p.tiredness <= Tuning.WAKE_TIRED:
		_wake(p, "rested")

## One record per sleep, written when they get up.
func _wake(p: Dictionary, woke: String) -> void:
	if p.tiredness < p.slept_from:
		_record(p, "slept", p.target, p.slept_from, p.tiredness, p.why, {"woke": woke})
	p.need = ""
	p.target = ""
	p.why = ""
	p.activity = "idle"

func _record(p: Dictionary, type: String, source: String, before: int, after: int, cause: String, more := {}) -> void:
	var event := {"minute": minute, "person": p.id, "type": type, "source": source, "before": before, "after": after,
		"cause": cause, "x": snappedf(p.position.x, 0.01), "z": snappedf(p.position.y, 0.01)}
	event.merge(more)
	events.append(event)
	if events.size() > MAX_EVENTS:
		events.remove_at(0)

func _source(id: String) -> Dictionary:
	for s in sources:
		if s.id == id:
			return s
	return {}

func _has_serving(s: Dictionary) -> bool:
	return s.available and int(s.get("stock", 1)) > 0

## The thing being used must be the one they set out for: still stocked and in reach.
func _can_use(p: Dictionary) -> bool:
	var s := _source(p.target)
	return not s.is_empty() and _has_serving(s) and p.position.distance_to(s.position) <= REACH

## The usable source with the shortest way to it, as {id, path}. Empty if there is none.
func _best_source(p: Dictionary, key: String) -> Dictionary:
	var best := {}
	var best_length := INF
	for s in sources:
		if not _has_serving(s) or s.place != NEEDS[key].place:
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
		if length < best_length or (is_equal_approx(length, best_length) and s.id < best.id):
			best = {"id": s.id, "path": path}
			best_length = length
	return best

func _seek(p: Dictionary, key: String) -> bool:
	var best := _best_source(p, key)
	if best.is_empty():
		return false
	p.path = best.path
	p.need = key
	p.target = best.id
	p.why = key
	p.activity = NEEDS[key].going
	return true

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
	if p.need == "rest":
		if _at_home(p) or path.is_empty():
			_lie_down(p)
		return
	if p.need == "":
		if path.is_empty():
			var spot := _landmark(p.target)
			p.activity = spot.doing if not spot.is_empty() and p.activity == spot.going else "idle"
		return
	var need: Dictionary = NEEDS[p.need]
	var s := _source(p.target)
	if _can_use(p):
		p.path = PackedVector2Array()
		p.activity = need.doing
		p.timer = need.minutes
	elif s.is_empty() or not _has_serving(s) or path.is_empty():
		p.path = PackedVector2Array()
		p.activity = need.searching
		p.need = ""
		p.target = ""

func _finish(p: Dictionary) -> void:
	var need: Dictionary = NEEDS[p.need]
	var usable := _can_use(p)
	if usable:
		_consume(p)
	p.need = ""
	p.target = ""
	if not usable:
		p.activity = need.searching
		return
	p.why = ""
	p.path = find_path.call(p.position, p.home)
	p.activity = "going home" if not p.path.is_empty() else "idle"

## One drink or meal, for anyone. The serving is taken now, not when they set out: whoever
## finishes first gets the last one.
func _consume(p: Dictionary, more := {}) -> void:
	var key: String = p.need
	var need: Dictionary = NEEDS[key]
	var s := _source(p.target)
	if s.has("stock"):
		s.stock -= 1
		if s.regrow_at == 0:
			s.regrow_at = minute + Tuning.BERRY_REGROW
	var before: int = p[key]
	p[key] = maxi(0, before - int(need.relief))
	_record(p, need.done, p.target, before, p[key], key, more)

func need_text(p: Dictionary) -> String:
	var parts: Array[String] = []
	parts.append("Thirsty" if p.thirst >= 60 else ("A little dry" if p.thirst >= 40 else "Not thirsty"))
	parts.append("Hungry" if p.hunger >= 60 else ("Peckish" if p.hunger >= 40 else "Well fed"))
	parts.append("Exhausted" if p.tiredness >= Tuning.EXHAUSTED else ("Tired" if p.tiredness >= 65 else ("A bit tired" if p.tiredness >= Tuning.BED_TIRED else "Rested")))
	return ", ".join(parts)

## Why they are doing what they are doing, in plain words. Empty when there is nothing to explain.
func why_text(p: Dictionary) -> String:
	if p.need == "rest" or p.activity == "sleeping":
		return "Because they are worn out" if p.why == "exhausted" else "Because it is night and they are tired"
	if NEEDS.has(p.need):
		return "Because of " + String(p.need)
	for key in NEEDS:
		if p[key] >= NEEDS[key].at:
			var place: String = NEEDS[key].place
			if not sources.any(func(src): return src.place == place and _has_serving(src)):
				return "Wants %s, but %s" % [place, "none is ripe" if place == "food" else "there is none to be had"]
			# There is some, yet they are not on their way to it: no route.
			if p.activity == NEEDS[key].searching or p.activity == "going home":
				return "Wants %s, but cannot reach any" % place
	if is_idling(p):
		return "Nothing needs doing right now"
	return ""

## Plain facts about one spring or bush. Empty for an unknown id.
func place_lines(id: String) -> Array[String]:
	var lines: Array[String] = []
	var s := _source(id)
	if s.is_empty():
		return lines
	var water: bool = s.place == "water"
	lines.append("Spring" if water else "Berry bush")
	lines.append("Water to drink" if water else "Berries to eat")
	if not s.available:
		lines.append("Nothing here right now")
	elif not s.has("stock"):
		lines.append("Never runs out")
	else:
		lines.append("%d of %d servings ripe" % [s.stock, s.capacity] if s.stock > 0 else "Picked bare")
		if s.regrow_at > 0:
			lines.append("Next ripens: " + time_text(s.regrow_at))
	var users := 0
	for p in people:
		if p.target != id or not NEEDS.has(p.need):
			continue
		var doing: String = NEEDS[p.need].doing
		if p.activity == doing:
			lines.append("%s is %s here, because of %s" % [p.name, doing, p.need])
		else:
			lines.append("%s is on the way, because of %s" % [p.name, p.need])
		users += 1
	if users == 0:
		lines.append("Nobody is heading here")
	var shown := 0
	for i in range(events.size() - 1, -1, -1):
		var e: Dictionary = events[i]
		if e.source == id:
			lines.append("%s %s: %s" % [_name_of(e.person), e.type, time_text(e.minute)])
			shown += 1
			if shown == 3:
				break
	return lines

func _name_of(id: String) -> String:
	for p in people:
		if p.id == id:
			return p.name
	return "Someone"

# ---- Saving -----------------------------------------------------------------

func to_dict() -> Dictionary:
	var saved_people := []
	for p in people:
		saved_people.append({"id": p.id, "name": p.name, "birth_day": p.birth_day, "thirst": p.thirst, "hunger": p.hunger,
			"tiredness": p.tiredness, "slept_from": p.slept_from, "why": p.why, "activity": p.activity, "need": p.need,
			"target": p.target, "timer": p.timer, "x": p.position.x, "z": p.position.y, "home_x": p.home.x, "home_z": p.home.y,
			"path": Array(p.path).map(func(v: Vector2): return [v.x, v.y])})
		if p.id == possessed:
			# Neither who was leading them nor a half-finished meal is kept.
			saved_people[-1].merge({"activity": "idle", "need": "", "target": "", "why": "", "timer": 0}, true)
	var saved_sources := []
	for s in sources:
		if s.has("stock"):
			saved_sources.append({"id": s.id, "stock": s.stock, "regrow_at": s.regrow_at})
	return {"version": SAVE_VERSION, "minute": minute, "people": saved_people, "sources": saved_sources,
		"events": events.duplicate(true)}

## Applies a save on top of a freshly set up world. Returns false, changing nothing, if it is not usable.
## What someone was doing carries on, along the same route if the save has one. Saves from
## before activities were kept still load: those people simply decide again.
func apply_dict(data: Variant) -> bool:
	if not _is_usable(data):
		return false
	possessed = ""
	minute = int(data.get("minute", START_MINUTE))
	_restock(data.get("sources", []))
	for entry in data.people:
		for p in people:
			if p.id != entry.id:
				continue
			for key in ["birth_day", "thirst", "hunger", "tiredness", "slept_from"]:
				p[key] = int(entry.get(key, p[key]))
			p.position = Vector2(entry.x, entry.z)
			p.home = Vector2(entry.get("home_x", p.home.x), entry.get("home_z", p.home.y))
			_resume(p, entry)
	events.clear()
	for e in data.get("events", []):
		for key in ["minute", "before", "after"]:
			e[key] = int(e[key])
		events.append(e)
	return true

static func _is_number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(v)

## Each named field, where present, is a number (or text).
static func _all_numbers(entry: Dictionary, keys: Array) -> bool:
	return keys.all(func(k): return not entry.has(k) or _is_number(entry[k]))

static func _all_text(entry: Dictionary, keys: Array) -> bool:
	return keys.all(func(k): return not entry.has(k) or entry[k] is String)

## A list of records, each with the required keys and an id nobody else in the list has.
static func _records(list: Variant, required: Array) -> bool:
	if not list is Array:
		return false
	var seen := {}
	for entry in list:
		if not entry is Dictionary or not entry.has_all(required) or not entry.id is String or seen.has(entry.id):
			return false
		seen[entry.id] = true
	return true

func _is_usable(data: Variant) -> bool:
	if not data is Dictionary or not _is_number(data.get("version")) or int(data.version) != SAVE_VERSION:
		return false
	if not _all_numbers(data, ["minute"]) or data.get("minute", 0) < 0:
		return false
	if not _records(data.get("people"), ["id", "x", "z"]) or not _records(data.get("sources", []), ["id", "stock", "regrow_at"]):
		return false
	for entry in data.people:
		if not _all_numbers(entry, ["x", "z", "home_x", "home_z", "birth_day", "thirst", "hunger", "tiredness", "slept_from", "timer"]):
			return false
		if entry.get("timer", 0) < 0 or not _all_text(entry, ["activity", "need", "target", "why"]) or not entry.get("path", []) is Array:
			return false
		for point in entry.get("path", []):
			if not point is Array or point.size() != 2 or not point.all(_is_number):
				return false
	for entry in data.get("sources", []):
		if not _all_numbers(entry, ["stock", "regrow_at"]) or entry.regrow_at < 0:
			return false
	if not data.get("events", []) is Array:
		return false
	for e in data.get("events", []):
		if not e is Dictionary or not e.has_all(["minute", "before", "after", "person", "type", "source"]):
			return false
		if not _all_numbers(e, ["minute", "before", "after"]) or not _all_text(e, ["person", "type", "source"]):
			return false
	return true

## Saves from before berries ran out have no stock: those bushes start full.
func _restock(saved: Array) -> void:
	for s in sources:
		if not s.has("stock"):
			continue
		s.stock = s.capacity
		s.regrow_at = 0
		for entry in saved:
			if entry.id == s.id:
				s.stock = clampi(int(entry.stock), 0, s.capacity)
				if s.stock < s.capacity:
					# Never longer than one regrowth away, whatever the file says.
					var due := int(entry.regrow_at) if int(entry.regrow_at) > 0 else minute + Tuning.BERRY_REGROW
					s.regrow_at = mini(due, minute + Tuning.BERRY_REGROW)

func _resume(p: Dictionary, entry: Dictionary) -> void:
	p.activity = String(entry.get("activity", "idle"))
	p.need = String(entry.get("need", ""))
	p.target = String(entry.get("target", ""))
	p.why = String(entry.get("why", ""))
	p.timer = int(entry.get("timer", 0))
	p.path = PackedVector2Array()
	var goal: Variant = null
	if p.need == "rest" and p.activity != "sleeping":
		goal = p.home
	elif NEEDS.has(p.need) and p.activity == NEEDS[p.need].going:
		var s := _source(p.target)
		if not s.is_empty():
			goal = s.position
	elif p.activity == "going home":
		goal = p.home
	elif p.activity.begins_with("walking to the "):
		var spot := _landmark(p.target)
		if not spot.is_empty() and spot.going == p.activity:
			goal = spot.position
		else:
			p.activity = "idle"
			p.target = ""
	if goal != null:
		p.path = find_path.call(p.position, goal)
		# Keep the saved route, as long as there is still a way and it ends at the same place.
		var kept := PackedVector2Array()
		for point in entry.get("path", []):
			kept.append(Vector2(point[0], point[1]))
		if not p.path.is_empty() and not kept.is_empty() and kept[-1].distance_to(goal) < 0.01:
			p.path = kept
		# No way there any more: stop and decide again.
		if p.path.is_empty():
			p.activity = "idle"
			p.need = ""
			p.target = ""
