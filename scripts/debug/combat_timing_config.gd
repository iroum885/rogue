class_name CombatTimingConfig
extends Node

## Loads the combat timing configuration and keeps the running game in sync
## with it.
##
## The configuration is a small JSON document that overrides the phase
## durations (前摇/生效/后摇) of attack moves. It exists so a designer can
## tune the feel of a weapon while the game is running: edit the file, save
## it, and the next poll picks the change up.
##
## The configuration never touches the data files. It only changes the values
## of the move resources that are already loaded, and it restores them when
## the file changes again. That is possible because the attack component reads
## the phase durations from the move on every frame, so a changed value is
## already in effect on the next tick.
##
## The file is read from `res://`, which is read only in an exported build.
## The configuration is therefore a development tool; an exported build keeps
## the values that were baked into the data files.

## Path of the configuration file.
@export var config_path: String = "res://config/combat_timing.json"
## Seconds between two checks of the file.
@export var poll_interval_sec: float = 0.5
## Emitted after the file was applied, with the number of changed moves.
signal configuration_applied(changed_moves: int)
## Emitted when the file is missing or cannot be parsed.
signal configuration_failed(message: String)

var _poll_elapsed: float = 0.0
## Content digest of the file the last time it was applied. A digest is used
## instead of the modification time, because two saves inside the same second
## would otherwise go unnoticed.
var _last_digest: String = ""
## move id -> {"move": AttackMoveDefinition, "values": Vector3}
var _applied: Dictionary = {}
## move id -> AttackMoveDefinition, collected from the weapon data.
var _moves_by_id: Dictionary = {}


func _ready() -> void:
	_collect_moves()
	reload()


func _process(delta: float) -> void:
	_poll_elapsed += delta
	if _poll_elapsed < poll_interval_sec:
		return
	_poll_elapsed = 0.0
	var digest := _file_digest()
	if digest == _last_digest:
		return
	reload()


## Reads the file and applies it. Returns false when the file is missing or
## broken; in that case the previously applied values stay in place, so a
## typo in the file never silently changes the feel of the game.
func reload() -> bool:
	# The digest is recorded before the file is read, so a file that stays
	# broken is not read again on every poll.
	_last_digest = _file_digest()
	var text := _read_text()
	if text.is_empty():
		configuration_failed.emit("找不到配置文件：%s" % config_path)
		return false
	# The instance API is used instead of the static helper, because it
	# reports the reason without writing an error into the console.
	var json := JSON.new()
	var parse_error := json.parse(text)
	if parse_error != OK:
		configuration_failed.emit("配置文件不是合法的 JSON：%s（%s）" % [
			config_path, json.get_error_message(),
		])
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		configuration_failed.emit("配置文件不是合法的 JSON 对象：%s" % config_path)
		return false
	# The previous overrides are reverted first, so a key that was removed
	# from the file falls back to the value in the data file.
	_revert()
	var changed := _apply(parsed as Dictionary)
	configuration_applied.emit(changed)
	return true


## Restores every move to the values in the data files and drops the
## configuration. The file is not applied again until it changes or reload()
## is called.
func reset() -> int:
	var count := _applied.size()
	_revert()
	return count


## True when the configuration currently overrides this move.
func is_overridden(move_id: StringName) -> bool:
	return _applied.has(String(move_id))


## The duration the configuration gives this move, or -1 when the move is not
## overridden.
func get_overridden_value(move_id: StringName, phase: StringName) -> float:
	var entry: Dictionary = _applied.get(String(move_id), {})
	var values: Vector3 = entry.get("values", Vector3.ZERO)
	match phase:
		&"windup":
			return values.x
		&"active":
			return values.y
		&"recovery":
			return values.z
	return -1.0


## Every move the configuration knows about, keyed by move id.
func get_known_moves() -> Dictionary:
	return _moves_by_id.duplicate()


# --- Internals ---------------------------------------------------------------

func _read_text() -> String:
	if not FileAccess.file_exists(config_path):
		return ""
	var file := FileAccess.open(config_path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


func _file_digest() -> String:
	if not FileAccess.file_exists(config_path):
		return ""
	return FileAccess.get_sha256(config_path)


## Builds the move id to move resource map from the weapon data. The map is
## built once, because the move resources are the same objects the attack
## component uses: changing them here changes the running game.
func _collect_moves() -> void:
	_moves_by_id.clear()
	for path in _weapon_resource_paths():
		var weapon := load(path) as WeaponDefinition
		if weapon == null:
			continue
		for move in weapon.attack_moves:
			if move == null:
				continue
			_moves_by_id[String(move.id)] = move


func _weapon_resource_paths() -> Array[String]:
	var paths: Array[String] = []
	var directory := DirAccess.open("res://data/weapons")
	if directory == null:
		return paths
	directory.list_dir_begin()
	var entry := directory.get_next()
	while entry != "":
		if not directory.current_is_dir() and entry.ends_with(".tres"):
			paths.append("res://data/weapons/%s" % entry)
		entry = directory.get_next()
	directory.list_dir_end()
	return paths


func _apply(data: Dictionary) -> int:
	var moves: Dictionary = data.get("moves", {})
	if typeof(moves) != TYPE_DICTIONARY:
		return 0
	var changed := 0
	for move_id in moves.keys():
		var move: Variant = _moves_by_id.get(String(move_id), null)
		if move == null:
			continue
		var values: Variant = moves[move_id]
		if typeof(values) != TYPE_DICTIONARY:
			continue
		var target := move as AttackMoveDefinition
		_remember(String(move_id), target)
		var entries := values as Dictionary
		if entries.has("windup"):
			target.windup_sec = maxf(float(entries["windup"]), 0.0)
		if entries.has("active"):
			target.active_sec = maxf(float(entries["active"]), 0.0)
		if entries.has("recovery"):
			target.recovery_sec = maxf(float(entries["recovery"]), 0.0)
		changed += 1
	return changed


## Remembers the values a move had before the configuration touched it.
func _remember(move_id: String, move: AttackMoveDefinition) -> void:
	if _applied.has(move_id):
		return
	_applied[move_id] = {
		"move": move,
		"values": Vector3(move.windup_sec, move.active_sec, move.recovery_sec),
	}


func _revert() -> void:
	for entry in _applied.values():
		var move: AttackMoveDefinition = entry["move"]
		var values: Vector3 = entry["values"]
		move.windup_sec = values.x
		move.active_sec = values.y
		move.recovery_sec = values.z
	_applied.clear()
