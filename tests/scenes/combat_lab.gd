class_name CombatLab
extends Node2D

## One map with three workbenches for the combat systems.
##
## The map owns the player, the debug module and the switching between the
## stations. Each station owns its own target and its own numbers. The debug
## module stays free of any knowledge about the lab: the lab registers a
## diagnostics section and a `lab` command, and the module only forwards them.
##
## The lab is a test bench, not a game level. It has no win condition, no
## economy and no progression; it exists so a designer can change one number
## and watch what it does.

const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player/player_character.tscn")
## Weapons the bench can hand to the player, keyed by the name used in the command.
const WEAPONS: Dictionary = {
	"fists": preload("res://data/weapons/bare_fists.tres"),
	"sword": preload("res://data/weapons/iron_sword.tres"),
	"claw": preload("res://data/weapons/grunt_claw.tres"),
}
## Seed the bench starts with, so a critical roll is reproducible.
const DEFAULT_SEED: int = 20261210
## User argument that picks the bench the lab opens at.
const START_STATION_ARG: String = "--lab-station="
## Seconds between two diagnostics refreshes.
const SNAPSHOT_INTERVAL_SEC: float = 0.20

@onready var camera: Camera2D = $World/Camera
@onready var stations_root: Node2D = $World/Stations
@onready var player_host: Node2D = $World/PlayerHost
@onready var weapon_config: WeaponConfig = $WeaponConfig
@onready var station_label: Label = $CanvasLayer/HUD/StationLabel
@onready var detail_label: Label = $CanvasLayer/HUD/DetailLabel
@onready var player_label: Label = $CanvasLayer/HUD/PlayerLabel
@onready var side_panel_label: Label = $CanvasLayer/HUD/SidePanelLabel

## The character that works at the benches. The lab owns it instead of the
## scene file, because a defeated character is replaced rather than revived.
var player: PlayerCharacter = null
var _stations: Array[LabStation] = []
var _active_station: LabStation = null
var _debug_module: DebugModule = null
var _rng: RandomNumberGenerator = null
var _snapshot_elapsed: float = 0.0


func _ready() -> void:
	# The bench runs as its own window. The project has no global stretch mode,
	# so a window smaller than the design size would crop the 1280x720 viewport
	# instead of scaling it. The bench asks for the canvas items mode, which
	# keeps the whole layout visible at any window size.
	var window := get_window()
	if window != null:
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		window.content_scale_size = Vector2i(1280, 720)
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	# A reload keeps the paused flag of the tree. A fresh lab always runs.
	get_tree().paused = false
	_collect_stations()
	_rng = RandomNumberGenerator.new()
	_rng.seed = DEFAULT_SEED
	_setup_debug_module()
	var start_station := _start_station()
	if start_station == null and not _stations.is_empty():
		start_station = _stations[0]
	_spawn_player(start_station)
	if start_station != null:
		_activate_station(start_station)


## The bench the lab opens at. The `-- --lab-station=<id>` user argument picks
## another one, so a designer can start straight at the bench they work on
## instead of walking there first.
func _start_station() -> LabStation:
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with(START_STATION_ARG):
			continue
		var id := argument.trim_prefix(START_STATION_ARG).to_lower()
		for station in _stations:
			if String(station.get_station_id()) == id:
				return station
	return null


func _process(delta: float) -> void:
	_follow_player_with_camera()
	_update_station_by_position()
	_update_hud()
	_refresh_debug_snapshot(delta)


## The camera is a free node that the map moves, not a child of the player.
## A camera parented to a moving character smooths its own motion twice: once
## through the parent transform and once through its own smoothing, which
## leaves it permanently offset from the character it should follow.
func _follow_player_with_camera() -> void:
	if camera == null or player == null:
		return
	camera.global_position = player.global_position


# --- Setup ------------------------------------------------------------------

func _collect_stations() -> void:
	for child in stations_root.get_children():
		if child is LabStation:
			_stations.append(child as LabStation)


func _setup_player() -> void:
	# The random source outlives the character, so a seed chosen with
	# `lab seed` survives a replacement.
	player.attack_component.set_rng(_rng)
	player.health_component.reset()


## Puts a fresh character on the bench. The lab spawns the player instead of
## shipping it in the scene file, because a defeated character carries its own
## death flag and cannot be revived from the outside.
func _spawn_player(station: LabStation) -> void:
	var instance := PLAYER_SCENE.instantiate() as PlayerCharacter
	if instance == null:
		return
	player_host.add_child(instance)
	player = instance
	_setup_player()
	_connect_player_signals()
	player.died.connect(_on_player_died)
	if station != null:
		player.global_position = station.get_stance_position()


## Replaces a defeated character with a fresh one so the bench stays usable.
func _revive_player(station: LabStation) -> void:
	if player != null:
		if player.died.is_connected(_on_player_died):
			player.died.disconnect(_on_player_died)
		player.queue_free()
		player = null
	_spawn_player(station)
	# The bench keeps its own reference to the character, so the replacement
	# has to be handed over as well.
	if station != null:
		station.set_player(player)
		_snap_player_to_stance(station)


func _on_player_died() -> void:
	if _debug_module != null:
		_debug_module.record_event("PLAYER died — the bench replaces the character")
	_revive_player(_active_station)


func _setup_debug_module() -> void:
	_debug_module = DebugModule.find_in_tree(get_tree())
	if _debug_module == null:
		_debug_module = DebugModule.new()
		_debug_module.name = "DebugModule"
		add_child(_debug_module)
		_debug_module.ensure_overlay_sidebar()
	# The module stays generic: it only knows that a section and a command
	# exist. Everything behind them belongs to this scene.
	_debug_module.register_section(&"lab", "LAB / 战斗实验室")
	_debug_module.register_command(
		&"lab",
		_on_lab_command,
		"goto/reset/weapon/policy/buffer/hitconfirm/def/hp/armor/seed/config"
	)
	_debug_module.record_event("Combat lab ready")
	if weapon_config != null:
		weapon_config.configuration_applied.connect(_on_config_applied)
		weapon_config.configuration_failed.connect(_on_config_failed)
		weapon_config.configuration_warning.connect(_on_config_warning)
		# The loader runs before this scene, so the first application is already
		# done. The state is reported here instead, or the bench would start
		# without saying what the configuration currently overrides.
		_debug_module.record_event("武器配置已加载：%d 把武器 / %d 段招式被覆盖" % [
			weapon_config.get_overridden_weapon_ids().size(),
			weapon_config.get_overridden_move_ids().size(),
		])


## The configuration file was applied, so the weapon data in the running game
## now follows it.
func _on_config_applied(changed_weapons: int, changed_moves: int) -> void:
	if _debug_module == null:
		return
	_debug_module.record_event("配置已应用：%d 把武器 / %d 段招式" % [
		changed_weapons, changed_moves,
	])


func _on_config_failed(message: String) -> void:
	if _debug_module == null:
		return
	_debug_module.record_event("配置 %s" % message)


func _on_config_warning(message: String) -> void:
	if _debug_module == null:
		return
	_debug_module.record_event("配置 %s" % message)


func _connect_player_signals() -> void:
	player.attack_component.attack_started.connect(_on_player_attack_started)
	player.attack_component.hit_landed.connect(_on_player_hit_landed)
	player.hit_component.hit_received.connect(_on_player_hit_received)


# --- Station switching ------------------------------------------------------

## The station the player currently works at, or null in the corridor.
func get_active_station() -> LabStation:
	return _active_station


## All stations of the map, in scene order.
func get_stations() -> Array[LabStation]:
	return _stations.duplicate()


## Moves the player onto a station and makes it the active one.
func goto_station(station: LabStation) -> void:
	_activate_station(station)


func _activate_station(station: LabStation) -> void:
	if _active_station == station:
		return
	if _active_station != null:
		_leave_station()
	_active_station = station
	station.set_player(player)
	station.activate()
	_snap_player_to_stance(station)
	_update_hud()


## Leaving a bench restores it, so the next visit starts from the same state.
func _leave_station() -> void:
	if _active_station == null:
		return
	var lines := _active_station.get_debug_lines()
	if _debug_module != null:
		_debug_module.record_event("%s 离开工位：%s" % [
			_active_station.get_display_title(), " / ".join(lines),
		])
	_active_station.deactivate()
	_active_station.reset()
	_active_station = null


## The station that owns the given world x, or null when the player is in the
## corridor between two benches.
func _station_at_x(world_x: float) -> LabStation:
	for station in _stations:
		if station.contains_x(world_x):
			return station
	return null


func _update_station_by_position() -> void:
	if player == null:
		return
	var found := _station_at_x(player.global_position.x)
	if found == _active_station:
		return
	if found != null:
		_activate_station(found)
		return
	if _active_station != null:
		_leave_station()
		_update_hud()


## Puts the player on the working spot of the bench and turns them towards the
## target, so a bench is ready to use the moment the player arrives.
func _snap_player_to_stance(station: LabStation) -> void:
	if player == null:
		return
	player.global_position = station.get_stance_position()
	player.velocity = Vector2.ZERO
	player.facing = station.get_stance_facing()
	player.body_shape.scale.x = player.facing


# --- Player signal forwarding -----------------------------------------------

func _on_player_attack_started(move: AttackMoveDefinition, index: int) -> void:
	if _active_station != null:
		_active_station.on_player_attack_started(move, index)


func _on_player_hit_landed(outcome: HitOutcome) -> void:
	if _active_station != null:
		_active_station.on_player_hit_landed(outcome)


func _on_player_hit_received(outcome: HitOutcome) -> void:
	if _active_station != null:
		_active_station.on_player_hit_received(outcome)


# --- HUD --------------------------------------------------------------------

func _update_hud() -> void:
	if player != null:
		player_label.text = "生命：%d / %d\n武器：%s" % [
			player.current_health, player.max_health, _current_weapon_name(),
		]
	var side_text := ""
	if _active_station == null:
		station_label.text = "走廊 · 未进入工位"
		detail_label.text = "向右走进入下一个工位，或用调试栏输入 lab goto <工位> 直接切换。"
	else:
		station_label.text = _active_station.get_display_title()
		var lines: Array[String] = []
		lines.append_array(_config_lines())
		lines.append_array(_active_station.get_debug_lines())
		detail_label.text = "\n".join(lines)
		side_text = _active_station.get_side_panel_text()
	side_panel_label.text = side_text
	side_panel_label.visible = not side_text.is_empty()


func _refresh_debug_snapshot(delta: float) -> void:
	if _debug_module == null or not _debug_module.is_visible():
		return
	_snapshot_elapsed += delta
	if _snapshot_elapsed < SNAPSHOT_INTERVAL_SEC:
		return
	_snapshot_elapsed = 0.0
	var lines: Array[String] = []
	lines.append("工位：%s" % (
		"走廊" if _active_station == null else _active_station.get_display_title()
	))
	lines.append("武器：%s | 输入缓冲 %.2fs | 连段命中确认 %s" % [
		_current_weapon_name(),
		player.attack_component.input_buffer_sec,
		"开" if player.attack_component.require_hit_confirm else "关",
	])
	lines.append("玩家 HP %d/%d | 位置 x=%.0f" % [
		player.current_health, player.max_health, player.global_position.x,
	])
	lines.append_array(_config_lines())
	if _active_station != null:
		lines.append_array(_active_station.get_debug_lines())
		# The side panel holds a station that shows a sequence, so the
		# diagnostics show it as well instead of only the summary.
		var side_text := _active_station.get_side_panel_text()
		if not side_text.is_empty():
			lines.append(side_text)
	_debug_module.set_snapshot(&"lab", lines)


## The effective values of the current weapon, refreshed every frame. A
## designer who edits the configuration file sees the new numbers here
## without typing a command, which is what makes the tuning loop usable:
## change the file, watch the line, swing the weapon.
##
## A weapon or move the configuration overrides is marked with a star, so the
## difference between "this is the value from the data file" and "this is the
## value from my tuning file" stays visible.
func _config_lines() -> Array[String]:
	var definition := player.attack_component.get_weapon_definition()
	if definition == null:
		return []
	var source := "config/weapons.json"
	if weapon_config != null:
		source = weapon_config.config_path
	var lines: Array[String] = ["武器配置（%s，* ＝ 配置覆盖）" % source]
	var weapon_marker := "*" if weapon_config != null and weapon_config.is_overridden(definition.id) else " "
	lines.append("%s %s | 基础伤害 %.2f / 暴击 %.2f" % [
		weapon_marker, definition.id, definition.base_damage, definition.crit_chance,
	])
	for move in definition.attack_moves:
		var marker := "*" if weapon_config != null and weapon_config.is_overridden(move.id) else " "
		lines.append("%s %s | 前摇 %.3f / 生效 %.3f / 后摇 %.3f" % [
			marker, move.id,
			move.windup_sec, move.active_sec, move.recovery_sec,
		])
	return lines


func _current_weapon_name() -> String:
	var weapon := player.inventory.get_equipped_weapon()
	if weapon == null:
		return "无"
	return weapon.display_name


# --- `lab` command ----------------------------------------------------------

## Handles the whole `lab ...` command line. The debug module hands over the
## complete line, so the first word is always the command name itself.
func _on_lab_command(line: String) -> String:
	var tokens := line.split(" ", false)
	if tokens.size() <= 1:
		return _usage()
	var args := PackedStringArray()
	for index in range(1, tokens.size()):
		args.append(tokens[index].to_lower())
	match args[0]:
		"help":
			return _usage()
		"goto":
			return _command_goto(args)
		"reset":
			return _command_reset(args)
		"weapon":
			return _command_weapon(args)
		"policy":
			return _command_policy(args)
		"config":
			return _command_config(args)
		"buffer":
			return _command_buffer(args)
		"hitconfirm":
			return _command_hit_confirm(args)
		"seed":
			return _command_seed(args)
		"stations":
			return _command_stations()
	if _active_station != null:
		var response := _active_station.handle_command(args)
		if not response.is_empty():
			return response
	return "[error] 未知命令：lab %s（输入 lab help 查看白名单）" % args[0]


func _command_goto(args: PackedStringArray) -> String:
	if args.size() < 2:
		return "[error] 用法：lab goto <%s>" % " / ".join(_station_ids())
	for station in _stations:
		if String(station.get_station_id()) == args[1]:
			_activate_station(station)
			return "[lab] 已切换到 %s" % station.get_display_title()
	return "[error] 没有名为 %s 的工位（可用：%s）" % [args[1], " / ".join(_station_ids())]


func _command_reset(args: PackedStringArray) -> String:
	if args.size() >= 2 and args[1] == "all":
		for station in _stations:
			station.reset()
		player.health_component.reset()
		return "[lab] 全部工位与玩家生命已重置"
	if _active_station == null:
		return "[error] 当前不在工位上，没有可重置的对象"
	_active_station.reset()
	player.health_component.reset()
	return "[lab] %s 已重置" % _active_station.get_display_title()


func _command_weapon(args: PackedStringArray) -> String:
	if args.size() < 2:
		return "[error] 用法：lab weapon <fists|sword|claw>"
	if not WEAPONS.has(args[1]):
		return "[error] 没有 %s 这把武器（可用：fists / sword / claw）" % args[1]
	var definition := WEAPONS[args[1]] as WeaponDefinition
	# The inventory is the normal path for a weapon change, so the bench does
	# not have to keep the attack component in sync on its own.
	player.inventory.add(definition)
	return "[lab] 武器切换为 %s" % definition.display_name


func _command_policy(args: PackedStringArray) -> String:
	if args.size() < 2 or (args[1] != "lock" and args[1] != "cancel"):
		return "[error] 用法：lab policy <lock|cancel>"
	var definition := player.attack_component.get_weapon_definition()
	if definition == null:
		return "[error] 当前没有武器，无法调整招式策略"
	var policy := AttackMoveDefinition.MovementPolicy.LOCK
	if args[1] == "cancel":
		policy = AttackMoveDefinition.MovementPolicy.CANCEL
	for move in definition.attack_moves:
		move.movement_policy = policy
	return "[lab] %s 的 %d 段招式移动策略 → %s" % [
		definition.display_name,
		definition.attack_moves.size(),
		"锁定身体" if policy == AttackMoveDefinition.MovementPolicy.LOCK else "可被移动取消",
	]


## The weapon data comes from the configuration file, not from a command: the
## file is the single source of truth, so the running game and the file can
## never disagree. The commands here only look at it and control it.
func _command_config(args: PackedStringArray) -> String:
	if args.size() < 2:
		return "[error] 用法：lab config <show|reload|reset>"
	match args[1]:
		"show":
			return _config_show()
		"reload":
			return _config_reload()
		"reset":
			return _config_reset()
	return "[error] 用法：lab config <show|reload|reset>"


## Lists the effective values of the current weapon and marks what the
## configuration overrides.
func _config_show() -> String:
	var definition := player.attack_component.get_weapon_definition()
	if definition == null:
		return "[error] 当前没有武器"
	var lines: Array[String] = []
	var weapon_source := ""
	if weapon_config != null and weapon_config.is_overridden(definition.id):
		weapon_source = "（配置覆盖）"
	lines.append("%s%s | 基础伤害 %.2f / 暴击 %.2f / 伤害类型 %s" % [
		definition.id, weapon_source,
		definition.base_damage, definition.crit_chance, definition.damage_type,
	])
	for index in definition.attack_moves.size():
		var move := definition.attack_moves[index]
		var source := ""
		if weapon_config != null and weapon_config.is_overridden(move.id):
			source = "（配置覆盖）"
		lines.append("第%d段 %s%s | 前摇 %.3fs / 生效 %.3fs / 后摇 %.3fs" % [
			index + 1, move.id, source,
			move.windup_sec, move.active_sec, move.recovery_sec,
		])
	return "[lab] %s 的武器数据：\n%s" % [definition.display_name, "\n".join(lines)]


func _config_reload() -> String:
	if weapon_config == null:
		return "[error] 实验室没有加载武器配置"
	if weapon_config.reload():
		return "[lab] 已重载 %s" % weapon_config.config_path
	return "[error] 重载失败，保留上一次的配置"


func _config_reset() -> String:
	if weapon_config == null:
		return "[error] 实验室没有加载武器配置"
	var count := weapon_config.reset()
	return "[lab] 已恢复 %d 项数据文件默认值（配置不再生效，直到文件改动或 lab config reload）" % count


func _command_buffer(args: PackedStringArray) -> String:
	if args.size() < 2 or not args[1].is_valid_float():
		return "[error] 用法：lab buffer <秒>，例如 lab buffer 0.18"
	player.attack_component.input_buffer_sec = maxf(args[1].to_float(), 0.0)
	return "[lab] 输入缓冲 %.2fs" % player.attack_component.input_buffer_sec


func _command_hit_confirm(args: PackedStringArray) -> String:
	if args.size() < 2 or (args[1] != "on" and args[1] != "off"):
		return "[error] 用法：lab hitconfirm <on|off>"
	player.attack_component.require_hit_confirm = args[1] == "on"
	return "[lab] 连段命中确认 %s" % (
		"开" if player.attack_component.require_hit_confirm else "关"
	)


func _command_seed(args: PackedStringArray) -> String:
	if args.size() < 2 or not args[1].is_valid_int():
		return "[error] 用法：lab seed <整数>"
	_rng.seed = args[1].to_int()
	return "[lab] 随机种子 %d（暴击判定随之固定）" % _rng.seed


func _command_stations() -> String:
	return "[lab] 工位：%s" % ", ".join(_station_ids())


## The ids of the benches of this map, so the command messages never list a
## station that does not exist.
func _station_ids() -> Array[String]:
	var names: Array[String] = []
	for station in _stations:
		names.append(String(station.get_station_id()))
	return names


func _usage() -> String:
	return "[lab] 白名单命令：\n" \
		+ "  lab goto <input|attack|damage|duel>  切换工位\n" \
		+ "  lab reset [all]                重置当前工位（all ＝ 全部工位）\n" \
		+ "  lab weapon <fists|sword|claw>   切换武器\n" \
		+ "  lab policy <lock|cancel>        招式移动策略\n" \
		+ "  lab buffer <秒>                 输入缓冲时长\n" \
		+ "  lab hitconfirm <on|off>         连段需命中才续接\n" \
		+ "  lab def <百分比>                目标防御（lab def 25 ＝ +25%）\n" \
		+ "  lab hp <生命值>                 目标生命上限\n" \
		+ "  lab armor <on|off>              目标霸体\n" \
		+ "  lab seed <整数>                 固定随机种子\n" \
		+ "  lab config <show|reload|reset>   武器属性配置（config/weapons.json）\n" \
		+ "  lab stations                    列出工位"
