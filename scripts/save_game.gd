class_name SaveGame
extends RefCounted
## One world, saved on this computer. Writes are all-or-nothing and the last good copy is kept.

var path := "user://world.json"

func write(data: Dictionary) -> bool:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

## Moves a file the game could not use out of the way, where no later save can overwrite it.
func set_aside(file_path: String) -> String:
	var n := 1
	while FileAccess.file_exists("%s.refused-%d" % [path, n]):
		n += 1
	var kept := "%s.refused-%d" % [path, n]
	return kept if DirAccess.rename_absolute(file_path, kept) == OK else ""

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

## Starting over keeps the old world in a file, in case that was a mistake.
func retire() -> void:
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".old")
	DirAccess.remove_absolute(path + ".bak")
