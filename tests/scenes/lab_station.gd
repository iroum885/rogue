class_name LabStation
extends Node2D

## Base class of the combat lab workbenches.
##
## A station owns the part of the bench that belongs to it: its target, the
## numbers it collects and the commands it understands. The lab map owns the
## player, the debug module and the switching between stations, so a station
## never needs to know about the map it sits in.

## Stable id used by the `lab goto` command.
@export var station_id: StringName = &"lab.station"
## Title shown in the lab HUD and in the diagnostics.
@export var display_title: String = ""
## Half width of the region that belongs to this station.
@export var activation_radius: float = 230.0
## Offset from the station origin to the place where the player works.
@export var stance_offset: Vector2 = Vector2.ZERO

## The character that works at this station. The map assigns it when the
## station becomes active, because only the active station observes the player.
var player: PlayerCharacter = null

var _is_active: bool = false


func get_station_id() -> StringName:
	return station_id


func get_display_title() -> String:
	return display_title


func is_active() -> bool:
	return _is_active


## True when the given world x belongs to this station.
func contains_x(world_x: float) -> bool:
	return absf(world_x - global_position.x) <= activation_radius


## The world position where the player stands to work at this station.
func get_stance_position() -> Vector2:
	return global_position + stance_offset


## The direction the player faces while working at this station.
func get_stance_facing() -> float:
	return 1.0


## Assigns the character that works at this station.
func set_player(value: PlayerCharacter) -> void:
	player = value


func activate() -> void:
	_is_active = true
	on_activate()


func deactivate() -> void:
	_is_active = false
	on_deactivate()


## Puts the station back into its starting condition.
func reset() -> void:
	on_reset()


## The lines this station contributes to the lab diagnostics.
func get_debug_lines() -> Array[String]:
	return ["%s | %s" % [station_id, display_title]]


## Text this station wants on the side panel of the bench, or an empty string
## when it has nothing to show there. The panel is the wide area next to the
## player, which suits a station that lists a sequence instead of a few
## numbers.
func get_side_panel_text() -> String:
	return ""


## Handles a station level `lab` sub command. Returns an empty string when the
## station does not know the sub command, so the map can try the next handler.
func handle_command(args: PackedStringArray) -> String:
	if args.is_empty():
		return ""
	match args[0]:
		"def":
			return _handle_defense(args)
		"hp":
			return _handle_health(args)
		"armor":
			return _handle_armor(args)
	return ""


## The dummy this station can tune, or null when it has none.
func get_tunable_target() -> LabDummy:
	return null


# --- Hooks for the concrete stations ---------------------------------------

## Called when the player enters this station.
func on_activate() -> void:
	pass


## Called when the player leaves this station.
func on_deactivate() -> void:
	pass


## Called when the station is reset, either by leaving it or by `lab reset`.
func on_reset() -> void:
	pass


## Called when the player starts an attack move.
func on_player_attack_started(_move: AttackMoveDefinition, _index: int) -> void:
	pass


## Called when one of the player's attacks lands on a target.
func on_player_hit_landed(_outcome: HitOutcome) -> void:
	pass


## Called when the player receives a hit.
func on_player_hit_received(_outcome: HitOutcome) -> void:
	pass


# --- Shared command handlers ------------------------------------------------

func _handle_defense(args: PackedStringArray) -> String:
	var target := get_tunable_target()
	if target == null:
		return "[error] 本工位没有可标定的木桩，def 不可用"
	if args.size() < 2 or not args[1].is_valid_float():
		return "[error] 用法：lab def <百分比>，例如 lab def 25 表示 +25% 防御"
	var percent := args[1].to_float() / 100.0
	target.set_defense_percent(percent)
	return "[lab] 木桩防御 %+0.0f%%（受伤倍率 %.2f）" % [
		percent * 100.0,
		target.attributes.get_damage_taken_multiplier(),
	]


func _handle_health(args: PackedStringArray) -> String:
	var target := get_tunable_target()
	if target == null:
		return "[error] 本工位没有可标定的木桩，hp 不可用"
	if args.size() < 2 or not args[1].is_valid_float():
		return "[error] 用法：lab hp <生命值>，例如 lab hp 30"
	var value := args[1].to_float()
	target.set_max_health(int(value))
	return "[lab] 木桩生命上限 %d" % target.get_max_health()


func _handle_armor(args: PackedStringArray) -> String:
	var target := get_tunable_target()
	if target == null:
		return "[error] 本工位没有可标定的木桩，armor 不可用"
	if args.size() < 2 or (args[1] != "on" and args[1] != "off"):
		return "[error] 用法：lab armor <on|off>"
	var enabled := args[1] == "on"
	target.set_super_armor(enabled)
	return "[lab] 木桩霸体 %s" % ("开" if enabled else "关")
