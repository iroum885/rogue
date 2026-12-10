class_name WeaponConfig
extends Node

## Development-time override layer for the weapon data.
##
## The data files under `res://data/weapons/` keep the shipped defaults. This
## node reads `config/weapons.json` and writes the values from that file onto
## the definitions that are already loaded, so a designer can retune a weapon
## while the game is running: edit the file, save it, the next poll applies
## it.
##
## The file is a flat override list. It names a weapon or a move by its id and
## lists only the fields that differ from the data file:
##
## ```json
## {
## 	"weapons": { "weapon.sword.iron": { "base_damage": 2.4 } },
## 	"moves": { "move.sword.slash_1": { "windup_sec": 0.2 } }
## }
## ```
##
## A field that is not mentioned keeps the value from the data file, and
## removing a key restores that value again. Only the values in memory
## change; the `.tres` files are never written back.
##
## The override reaches the running game because the definitions are shared
## resources: the scene, the inventory and this node all hold the same
## instance, so writing to it here is visible everywhere at once.
##
## The file is read from `res://`, which is read only in an exported build.
## An exported build therefore keeps whatever the file says, but a designer
## cannot change it in place.

## Path of the configuration file.
@export var config_path: String = "res://config/weapons.json"
## Seconds between two checks of the file.
@export var poll_interval_sec: float = 0.5
## Emitted after the file was applied, with the number of overridden weapons
## and the number of overridden moves.
signal configuration_applied(changed_weapons: int, changed_moves: int)
## Emitted when the file is missing or cannot be parsed.
signal configuration_failed(message: String)
## Emitted when the file was applied but some of its entries were skipped.
signal configuration_warning(message: String)

var _poll_elapsed: float = 0.0
## Content digest of the file the last time it was applied. A digest is used
## instead of the modification time, because two saves inside the same second
## would otherwise go unnoticed.
var _last_digest: String = ""
## Applied overrides, keyed by "<id>:<property>". The id of a weapon and the id
## of a move never collide, so the id alone is enough to find the target.
var _applied: Dictionary = {}
## weapon id -> WeaponDefinition, collected from the weapon data.
var _weapons_by_id: Dictionary = {}
## move id -> AttackMoveDefinition, collected from the weapon data.
var _moves_by_id: Dictionary = {}
## Problems found while applying the file, reported in the debug log.
var _warnings: Array[String] = []


func _ready() -> void:
	_collect_definitions()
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
	var counts := _apply(parsed as Dictionary)
	for warning in _warnings:
		configuration_warning.emit(warning)
	_warnings.clear()
	configuration_applied.emit(counts["weapons"], counts["moves"])
	return true


## Restores every definition to the values in the data files and drops the
## configuration. The file is not applied again until it changes or reload()
## is called.
func reset() -> int:
	var count := _applied.size()
	_revert()
	return count


## True when the configuration currently overrides this weapon or move.
func is_overridden(target_id: StringName) -> bool:
	var prefix := String(target_id) + ":"
	for key in _applied.keys():
		if String(key).begins_with(prefix):
			return true
	return false


## The ids of the weapons the configuration overrides.
func get_overridden_weapon_ids() -> Array[StringName]:
	return _overridden_ids(_weapons_by_id)


## The ids of the moves the configuration overrides.
func get_overridden_move_ids() -> Array[StringName]:
	return _overridden_ids(_moves_by_id)


## Every weapon the configuration knows about, keyed by weapon id.
func get_known_weapons() -> Dictionary:
	return _weapons_by_id.duplicate()


## Every move the configuration knows about, keyed by move id.
func get_known_moves() -> Dictionary:
	return _moves_by_id.duplicate()


# --- Internals ---------------------------------------------------------------

func _overridden_ids(source: Dictionary) -> Array[StringName]:
	var ids: Array[StringName] = []
	for target_id in source.keys():
		if is_overridden(target_id):
			ids.append(StringName(target_id))
	return ids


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


## Builds the id to definition maps from the weapon data. The maps are built
## once, because the definitions are the same objects the game uses: changing
## them here changes the running game.
func _collect_definitions() -> void:
	_weapons_by_id.clear()
	_moves_by_id.clear()
	for path in _weapon_resource_paths():
		var weapon := load(path) as WeaponDefinition
		if weapon == null:
			continue
		_weapons_by_id[String(weapon.id)] = weapon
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


## Writes the values from the file onto the definitions. Returns how many
## weapons and moves were overridden.
func _apply(data: Dictionary) -> Dictionary:
	var changed_weapons := 0
	var changed_moves := 0
	var weapons: Variant = data.get("weapons", {})
	if typeof(weapons) == TYPE_DICTIONARY:
		for weapon_id in (weapons as Dictionary).keys():
			var weapon: Variant = _weapons_by_id.get(String(weapon_id), null)
			if weapon == null:
				_warnings.append("配置里有未知武器 id：%s" % weapon_id)
				continue
			var fields: Variant = (weapons as Dictionary)[weapon_id]
			if typeof(fields) != TYPE_DICTIONARY:
				_warnings.append("武器 %s 的配置不是对象" % weapon_id)
				continue
			var applied := _apply_weapon_fields(weapon as WeaponDefinition, fields as Dictionary)
			if applied > 0:
				changed_weapons += 1
	var moves: Variant = data.get("moves", {})
	if typeof(moves) == TYPE_DICTIONARY:
		for move_id in (moves as Dictionary).keys():
			var move: Variant = _moves_by_id.get(String(move_id), null)
			if move == null:
				_warnings.append("配置里有未知招式 id：%s" % move_id)
				continue
			var fields: Variant = (moves as Dictionary)[move_id]
			if typeof(fields) != TYPE_DICTIONARY:
				_warnings.append("招式 %s 的配置不是对象" % move_id)
				continue
			var applied := _apply_move_fields(move as AttackMoveDefinition, fields as Dictionary)
			if applied > 0:
				changed_moves += 1
	return {"weapons": changed_weapons, "moves": changed_moves}


func _apply_weapon_fields(weapon: WeaponDefinition, fields: Dictionary) -> int:
	var applied := 0
	for property in fields.keys():
		var name := String(property)
		var converted := _convert_weapon_field(name, fields[property])
		if not converted["ok"]:
			_warnings.append("武器 %s 的字段 %s：%s" % [weapon.id, name, converted["error"]])
			continue
		_set_field(weapon, weapon.id, name, converted["value"])
		applied += 1
	return applied


func _apply_move_fields(move: AttackMoveDefinition, fields: Dictionary) -> int:
	var applied := 0
	for property in fields.keys():
		var name := String(property)
		var converted := _convert_move_field(name, fields[property])
		if not converted["ok"]:
			_warnings.append("招式 %s 的字段 %s：%s" % [move.id, name, converted["error"]])
			continue
		_set_field(move, move.id, name, converted["value"])
		applied += 1
	return applied


## Writes one field and remembers the value it had before, so the override
## can be taken back again.
func _set_field(
	target: Object, target_id: StringName, property: String, value: Variant
) -> void:
	var key := "%s:%s" % [target_id, property]
	if not _applied.has(key):
		_applied[key] = {
			"target": target,
			"property": property,
			"value": target.get(property),
		}
	target.set(property, value)


## Restores every field the configuration touched.
func _revert() -> void:
	for entry in _applied.values():
		var target: Object = entry["target"]
		target.set(String(entry["property"]), entry["value"])
	_applied.clear()


# --- Value conversion --------------------------------------------------------

## The id is the key of the override, so it cannot be overridden itself.
func _convert_weapon_field(property: String, raw: Variant) -> Dictionary:
	match property:
		"display_name":
			return _as_string(raw)
		"description":
			return _as_string(raw)
		"base_damage":
			return _as_float(raw)
		"crit_chance":
			return _as_float(raw)
		"damage_type":
			return _as_string_name(raw)
		"stack_max":
			return _as_int(raw)
		"tags":
			return _as_string_names(raw)
		"special_skills":
			return _as_string_names(raw)
		"visual_scene":
			return _as_scene(raw)
	return {"ok": false, "error": "不可覆盖的字段"}


func _convert_move_field(property: String, raw: Variant) -> Dictionary:
	match property:
		"windup_sec", "active_sec", "recovery_sec":
			return _as_float(raw)
		"hit_interval_sec", "hit_stop_sec", "hit_stun_sec":
			return _as_float(raw)
		"damage_multiplier", "base_damage", "shake_strength":
			return _as_float(raw)
		"max_targets", "next_move_index":
			return _as_int(raw)
		"can_crit":
			return _as_bool(raw)
		"vfx_id":
			return _as_string_name(raw)
		"hitbox_offset", "hitbox_size", "knockback", "self_impulse":
			return _as_vector2(raw)
		"movement_policy":
			return _as_enum(AttackMoveDefinition.MovementPolicy, raw)
		"forced_behavior":
			return _as_enum(BehaviorState.Kind, raw)
		"effects":
			return _as_effects(raw)
	return {"ok": false, "error": "不可覆盖的字段"}


func _as_string(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_STRING:
		return {"ok": false, "error": "应该是字符串"}
	return {"ok": true, "value": String(raw)}


func _as_string_name(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_STRING:
		return {"ok": false, "error": "应该是字符串"}
	return {"ok": true, "value": StringName(raw)}


func _as_float(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return {"ok": false, "error": "应该是数字"}
	return {"ok": true, "value": float(raw)}


func _as_int(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return {"ok": false, "error": "应该是数字"}
	return {"ok": true, "value": int(raw)}


func _as_bool(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_BOOL:
		return {"ok": false, "error": "应该是布尔值"}
	return {"ok": true, "value": bool(raw)}


## A vector is written as an object with x and y, or as a two element array.
func _as_vector2(raw: Variant) -> Dictionary:
	if typeof(raw) == TYPE_ARRAY:
		var array := raw as Array
		if array.size() != 2:
			return {"ok": false, "error": "数组形式的向量需要两个数字"}
		return _as_vector2_object({"x": array[0], "y": array[1]})
	if typeof(raw) == TYPE_DICTIONARY:
		return _as_vector2_object(raw as Dictionary)
	return {"ok": false, "error": "应该是 {x, y} 或 [x, y]"}


func _as_vector2_object(raw: Dictionary) -> Dictionary:
	if not raw.has("x") or not raw.has("y"):
		return {"ok": false, "error": "向量需要 x 与 y"}
	var x := _as_float(raw["x"])
	var y := _as_float(raw["y"])
	if not x["ok"] or not y["ok"]:
		return {"ok": false, "error": "向量的 x 与 y 应该是数字"}
	return {"ok": true, "value": Vector2(x["value"], y["value"])}


func _as_string_names(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_ARRAY:
		return {"ok": false, "error": "应该是字符串数组"}
	var names: Array[StringName] = []
	for entry in raw as Array:
		if typeof(entry) != TYPE_STRING:
			return {"ok": false, "error": "数组里应该是字符串"}
		names.append(StringName(entry))
	return {"ok": true, "value": names}


## A scene is written as its resource path. An empty path means no scene.
func _as_scene(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_STRING:
		return {"ok": false, "error": "应该是场景路径字符串"}
	var path := String(raw)
	if path.is_empty():
		return {"ok": true, "value": null}
	if not ResourceLoader.exists(path):
		return {"ok": false, "error": "找不到场景：%s" % path}
	var scene := load(path) as PackedScene
	if scene == null:
		return {"ok": false, "error": "不是场景：%s" % path}
	return {"ok": true, "value": scene}


## An enum is written by name. The integer value is accepted as well, because
## that is how the data files spell it.
func _as_enum(enum_values: Dictionary, raw: Variant) -> Dictionary:
	if typeof(raw) == TYPE_INT:
		return {"ok": true, "value": int(raw)}
	if typeof(raw) != TYPE_STRING:
		return {"ok": false, "error": "应该是枚举名字"}
	var wanted := String(raw).to_lower()
	for name in enum_values.keys():
		if String(name).to_lower() == wanted:
			return {"ok": true, "value": enum_values[name]}
	return {"ok": false, "error": "未知的枚举值：%s" % raw}


## Skill states applied by a hit.
func _as_effects(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_ARRAY:
		return {"ok": false, "error": "应该是数组"}
	var effects: Array[HitEffect] = []
	for entry in raw as Array:
		if typeof(entry) != TYPE_DICTIONARY:
			return {"ok": false, "error": "效果应该是对象"}
		var fields := entry as Dictionary
		var effect := HitEffect.new()
		if fields.has("kind"):
			var kind := _as_enum(SkillState.Kind, fields["kind"])
			if not kind["ok"]:
				return {"ok": false, "error": kind["error"]}
			effect.kind = kind["value"]
		if fields.has("duration_sec"):
			var duration := _as_float(fields["duration_sec"])
			if not duration["ok"]:
				return {"ok": false, "error": duration["error"]}
			effect.duration_sec = duration["value"]
		if fields.has("bleed_ratio_per_sec"):
			var ratio := _as_float(fields["bleed_ratio_per_sec"])
			if not ratio["ok"]:
				return {"ok": false, "error": ratio["error"]}
			effect.bleed_ratio_per_sec = ratio["value"]
		effects.append(effect)
	return {"ok": true, "value": effects}
