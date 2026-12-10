extends Node2D

const ENEMY_SCENE: PackedScene = preload("res://scenes/characters/enemies/grunt_enemy.tscn")
const ROOM_LEFT: float = 72.0
const ROOM_RIGHT: float = 1208.0
const FLOOR_Y: float = 612.0
const WAVE_SPAWN_COUNT: int = 3
const MOVE_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]
const ACCEPT_ACTION: StringName = &"ui_accept"
const INTERACT_ACTION: StringName = &"interact"
const JUMP_ACTION: StringName = &"jump"
const ATTACK_ACTION: StringName = &"primary_attack"
const ATTACK_ALT_ACTION: StringName = &"attack_alt"
const DASH_ACTION: StringName = &"dash"
const PAUSE_ACTION: StringName = &"pause"
const HITSTOP_SLOWDOWN: float = 0.18
const PLAYER_START: Vector2 = Vector2(640.0, FLOOR_Y - 52.0)

@onready var player: PlayerCharacter = $Player
@onready var pause_text: Label = $CanvasLayer/PauseOverlay/PauseText
@onready var enemy_container: Node2D = $Enemies
@onready var wave_label: Label = $CanvasLayer/HUD/WaveLabel
@onready var health_label: Label = $CanvasLayer/HUD/HealthLabel
@onready var message_label: Label = $CanvasLayer/HUD/MessageLabel
@onready var controls_label: Label = $CanvasLayer/HUD/ControlsLabel
@onready var gamepad_status_label: Label = $CanvasLayer/HUD/GamepadStatusLabel

var _wave: int = 1
var _run_over: bool = false
var _wave_transition_pending: bool = false
var _pause_overlay: ColorRect
var _hitstop_timer: SceneTreeTimer
var _debug_module: DebugModule
var _debug_sample_elapsed: float = 0.0


## Receives the debug module owned by the application shell. Called before
## this scene enters the tree so the scene never creates a second module.
func set_debug_module(module: DebugModule) -> void:
	_debug_module = module


func _ready() -> void:
	player.position = PLAYER_START
	player.died.connect(_on_player_died)
	player.health_changed.connect(_on_player_health_changed)
	player.hit_landed.connect(_on_player_hit_landed)
	player.dash_started.connect(_on_player_dash_started)
	controls_label.text = _controls_for_device()
	gamepad_status_label.text = "调试诊断：按 F9 打开 / 关闭"
	_pause_overlay = $CanvasLayer/PauseOverlay
	get_tree().paused = false
	if _debug_module == null:
		_debug_module = DebugModule.find_in_tree(get_tree())
	if _debug_module == null:
		_debug_module = DebugModule.new()
		_debug_module.name = "DebugModule"
		add_child(_debug_module)
		_debug_module.ensure_overlay_sidebar()
	_debug_module.record_event("Combat scene ready")
	player.input_router.active_device_changed.connect(_on_debug_device_changed)
	player.hit_component.hit_received.connect(_on_player_hit_received)
	player.state_component.behavior_changed.connect(_on_player_behavior_changed)
	player.attack_component.attack_started.connect(_on_player_attack_started)
	player.attack_component.attack_interrupted.connect(_on_player_attack_interrupted)
	player.attack_component.attack_finished.connect(_on_player_attack_finished)
	_update_hud()
	_spawn_wave()


func _process(_delta: float) -> void:
	controls_label.text = _controls_for_device()
	_pause_text_for_device()
	_update_gamepad_status()
	if _debug_module != null and _debug_module.is_visible():
		_debug_sample_elapsed += _delta
		if _debug_sample_elapsed >= 0.20:
			_debug_sample_elapsed = 0.0
			_refresh_debug_snapshots()
	if not _run_over and Input.is_action_just_pressed(PAUSE_ACTION):
		get_tree().paused = not get_tree().paused
	_pause_overlay.visible = get_tree().paused
	if _run_over and (Input.is_action_just_pressed(INTERACT_ACTION) or Input.is_action_just_pressed(ACCEPT_ACTION)):
		get_tree().reload_current_scene()
		return
	if _wave_transition_pending and not _run_over:
		_wave_transition_pending = false
		_wave += 1
		_spawn_wave()


func _physics_process(_delta: float) -> void:
	if _run_over:
		return
	if enemy_container.get_child_count() == 0 and not _wave_transition_pending:
		_wave_transition_pending = true
		message_label.text = "区域已清理！准备迎接下一波……"


func _spawn_wave() -> void:
	message_label.text = "第 %d 波：击败所有敌人" % _wave
	for index in range(WAVE_SPAWN_COUNT + mini(_wave - 1, 2)):
		var enemy := ENEMY_SCENE.instantiate() as GruntEnemy
		enemy_container.add_child(enemy)
		var spawn_side := -1.0 if index % 2 == 0 else 1.0
		enemy.position = Vector2(
			ROOM_RIGHT - 150.0 if spawn_side > 0.0 else ROOM_LEFT + 150.0,
			FLOOR_Y - 28.0
		)
		enemy.setup(player, _wave)
		enemy.died.connect(_on_enemy_died)
		enemy.hit_component.hit_landed.connect(_on_enemy_hit_landed.bind(enemy))
		enemy.state_component.behavior_changed.connect(_on_enemy_behavior_changed.bind(enemy))
		enemy.attack_component.attack_started.connect(_on_enemy_attack_started.bind(enemy))
		enemy.attack_component.attack_interrupted.connect(_on_enemy_attack_interrupted.bind(enemy))
	_update_hud()


func _on_player_hit_landed(outcome: HitOutcome) -> void:
	# Combat pause and the message text are presentation only; damage, state
	# and death were already resolved by the combat components.
	if outcome.hit_stop_sec > 0.0:
		Engine.time_scale = HITSTOP_SLOWDOWN
		_hitstop_timer = get_tree().create_timer(outcome.hit_stop_sec, true, false, true)
		_hitstop_timer.timeout.connect(_on_hitstop_finished)
	if _debug_module != null:
		_debug_module.record_event("PLAYER hit %s for %d%s" % [
			_describe_target(outcome.target), outcome.final_damage,
			" (crit)" if outcome.is_crit else "",
		])
	if outcome.killed:
		message_label.text = "击杀！"
	else:
		message_label.text = "命中 %d 点伤害" % outcome.final_damage


func _on_enemy_hit_landed(outcome: HitOutcome, enemy: GruntEnemy) -> void:
	if _debug_module != null:
		_debug_module.record_event("ENEMY %s hit %s for %d%s" % [
			enemy.name, _describe_target(outcome.target), outcome.final_damage,
			" (crit)" if outcome.is_crit else "",
		])


func _on_player_hit_received(outcome: HitOutcome) -> void:
	if _debug_module != null and outcome.final_damage > 0:
		_debug_module.record_event("PLAYER received %d damage%s" % [
			outcome.final_damage,
			"; behavior interrupted" if outcome.behavior_interrupted else "",
		])


func _on_player_behavior_changed(previous: BehaviorState, current: BehaviorState) -> void:
	if _debug_module != null:
		_debug_module.record_event("PLAYER state %s -> %s" % [
			_behavior_name(previous.kind), _behavior_name(current.kind),
		])


func _on_enemy_behavior_changed(
	previous: BehaviorState, current: BehaviorState, enemy: GruntEnemy
) -> void:
	if _debug_module != null:
		_debug_module.record_event("%s state %s -> %s" % [
			enemy.name, _behavior_name(previous.kind), _behavior_name(current.kind),
		])


func _on_player_attack_started(move: AttackMoveDefinition, index: int) -> void:
	if _debug_module != null:
		_debug_module.record_event("PLAYER attack[%d] %s started" % [index + 1, move.id])


func _on_enemy_attack_started(move: AttackMoveDefinition, index: int, enemy: GruntEnemy) -> void:
	if _debug_module != null:
		_debug_module.record_event("%s attack[%d] %s started" % [enemy.name, index + 1, move.id])


func _on_player_attack_interrupted(kind: BehaviorState.Kind) -> void:
	if _debug_module != null:
		_debug_module.record_event("PLAYER attack interrupted by %s" % _behavior_name(kind))


func _on_enemy_attack_interrupted(kind: BehaviorState.Kind, enemy: GruntEnemy) -> void:
	if _debug_module != null:
		_debug_module.record_event("%s attack interrupted by %s" % [enemy.name, _behavior_name(kind)])


func _on_player_attack_finished() -> void:
	if _debug_module != null:
		_debug_module.record_event("PLAYER combo finished")


func _on_debug_device_changed(device: InputRouter.DeviceType) -> void:
	if _debug_module == null:
		return
	_debug_module.record_event("Input device changed: %s" % ["Keyboard / Mouse" if device == InputRouter.DeviceType.KEYBOARD_MOUSE else "Gamepad"])


func _refresh_debug_snapshots() -> void:
	if _debug_module == null or not _debug_module.is_visible():
		return
	_debug_module.set_snapshot(&"input", player.input_router.get_debug_snapshot(player.global_position))
	var combat_lines: Array[String] = []
	combat_lines.append("Wave: %d | Enemies alive: %d" % [_wave, enemy_container.get_child_count()])
	combat_lines.append(_character_debug_line("PLAYER", player.state_component, player.attack_component, player.health_component))
	for child in enemy_container.get_children():
		if child is GruntEnemy:
			var enemy := child as GruntEnemy
			combat_lines.append(_character_debug_line(enemy.name, enemy.state_component, enemy.attack_component, enemy.health_component))
	_debug_module.set_snapshot(&"combat", combat_lines)


func _character_debug_line(
	label: String, state: StateComponent, attack: AttackComponent, health: HealthComponent
) -> String:
	var move_name := "none"
	var move := attack.get_current_move()
	if move != null:
		move_name = String(move.id)
	return "%s | HP %d/%d | state %s | attack %s / %s | hitbox %s" % [
		label,
		health.current_health,
		health.get_max_health(),
		_behavior_name(state.get_behavior_kind()),
		_attack_phase_name(attack.phase),
		move_name,
		"ON" if attack.hit_component != null and attack.hit_component.is_hitbox_open() else "off",
	]


func _behavior_name(kind: BehaviorState.Kind) -> String:
	match kind:
		BehaviorState.Kind.IDLE: return "IDLE"
		BehaviorState.Kind.READY: return "READY"
		BehaviorState.Kind.MOVE: return "MOVE"
		BehaviorState.Kind.JUMP: return "JUMP"
		BehaviorState.Kind.ATTACK: return "ATTACK"
		BehaviorState.Kind.HIT: return "HIT"
		BehaviorState.Kind.KNOCKDOWN: return "KNOCKDOWN"
		BehaviorState.Kind.LAUNCH: return "LAUNCH"
		BehaviorState.Kind.KNOCKBACK: return "KNOCKBACK"
	return "UNKNOWN"


func _attack_phase_name(phase: AttackComponent.Phase) -> String:
	match phase:
		AttackComponent.Phase.IDLE: return "IDLE"
		AttackComponent.Phase.WINDUP: return "WINDUP"
		AttackComponent.Phase.ACTIVE: return "ACTIVE"
		AttackComponent.Phase.RECOVERY: return "RECOVERY"
	return "UNKNOWN"


func _describe_target(target: Node) -> String:
	if target == null:
		return "unknown"
	return String(target.name)


func _on_player_dash_started() -> void:
	message_label.text = "闪避！短暂无敌"
	if _debug_module != null:
		_debug_module.record_event("PLAYER dash started")


func _on_hitstop_finished() -> void:
	Engine.time_scale = 1.0


func _on_player_health_changed(_current: int, _maximum: int) -> void:
	_update_hud()


func _on_player_died() -> void:
	_run_over = true
	message_label.text = "你倒下了！按 E / A 重新开始"
	_update_hud()


func _on_enemy_died() -> void:
	_update_hud()


func _update_hud() -> void:
	wave_label.text = "第 %d 波" % _wave
	health_label.text = "生命：%d / %d" % [player.current_health, player.max_health]


func _controls_for_device() -> String:
	if player.input_router.active_device == InputRouter.DeviceType.GAMEPAD:
		return "左摇杆移动 / A跳跃（二段跳） / RT或X攻击 / RB闪避 / Menu暂停 / 倒下后A重开"
	return "A/D移动 / Space跳跃（二段跳） / J或左键攻击 / Shift闪避 / E重开（倒下后） / Esc暂停"


func _pause_text_for_device() -> void:
	if player.input_router.active_device == InputRouter.DeviceType.GAMEPAD:
		pause_text.text = "暂停中  |  Menu 继续"
	else:
		pause_text.text = "暂停中  |  Esc 继续"


func _update_gamepad_status() -> void:
	# Live device/action diagnostics belong only in the project DebugModule.
	# Keep the normal HUD as a discoverable hint instead of exposing debug data.
	gamepad_status_label.text = "输入/战斗诊断：按 F9 打开调试窗口"
