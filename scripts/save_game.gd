class_name SaveGame
extends RefCounted
## One world, saved on this computer. Writes are all-or-nothing and the last good copy is kept.

var path := "user://world.json"
## Name of a damaged file that could not be moved out of the way. While set, nothing is
## written, so neither it nor the backup can be lost.
var blocked := ""
## How a file is moved aside. Tests replace it to make the move fail.
var move := func(from: String, to: String) -> int: return DirAccess.rename_absolute(from, to)

func write(data: Dictionary) -> bool:
	if blocked != "":
		return false
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	if FileAccess.file_exists(path):
		# A world saved before events had numbers is copied once, as it was, since an older
		# build cannot read what this one writes.
		var before := path + ".before-13"
		var old := parse(path)
		if not old.is_empty() and not old.has("next_event") and data.has("next_event") and not FileAccess.file_exists(before):
			if DirAccess.copy_absolute(path, before) != OK:
				return false
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

## Moves a file the game could not use out of the way, where no later save can overwrite it.
func set_aside(file_path: String) -> String:
	var n := 1
	while FileAccess.file_exists("%s.refused-%d" % [path, n]):
		n += 1
	var kept := "%s.refused-%d" % [path, n]
	if move.call(file_path, kept) == OK:
		return kept
	blocked = file_path.get_file()
	return ""

## The newest readable save, or an empty dictionary.
func read() -> Dictionary:
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var data := parse(candidate)
		if not data.is_empty():
			return data
	return {}

## One file as a dictionary; empty if it cannot be read as one.
func parse(file_path: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file_path)) == OK and json.data is Dictionary:
		return json.data
	return {}

## Starting over keeps the old world in a file, in case that was a mistake. Nothing is
## removed unless it has been kept. Returns false if the world could not be put away.
func retire() -> bool:
	if blocked != "":
		return false
	var newest := path if FileAccess.file_exists(path) else path + ".bak"
	# Every world put away keeps its own file: .old, then .old-2 and so on.
	var kept := path + ".old"
	var n := 2
	while FileAccess.file_exists(kept):
		kept = "%s.old-%d" % [path, n]
		n += 1
	if FileAccess.file_exists(newest) and move.call(newest, kept) != OK:
		return false
	# The backup goes with it, so the new world never falls back to the old one.
	if FileAccess.file_exists(path + ".bak") and move.call(path + ".bak", kept + ".bak") != OK:
		return false
	return true
