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
const HITSTOP_DURATION: float = 0.045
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


func _ready() -> void:
	player.position = PLAYER_START
	player.died.connect(_on_player_died)
	player.health_changed.connect(_on_player_health_changed)
	player.attack_requested.connect(_on_player_attack_requested)
	player.dash_started.connect(_on_player_dash_started)
	controls_label.text = _controls_for_device()
	_pause_overlay = $CanvasLayer/PauseOverlay
	get_tree().paused = false
	_update_hud()
	_spawn_wave()


func _process(_delta: float) -> void:
	controls_label.text = _controls_for_device()
	_pause_text_for_device()
	_update_gamepad_status()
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
	_update_hud()


func _on_player_attack_requested(attack_origin: Vector2, facing: float) -> void:
	var hit_count := 0
	for enemy_node in enemy_container.get_children():
		var enemy := enemy_node as GruntEnemy
		if enemy == null or not enemy.is_alive:
			continue
		var offset := enemy.global_position - attack_origin
		var forward_distance := offset.x * facing
		var in_front := forward_distance >= 0.0
		var in_reach := forward_distance <= PlayerCharacter.ATTACK_RANGE_X
		var within_height := absf(offset.y) <= PlayerCharacter.ATTACK_HALF_HEIGHT
		if in_front and in_reach and within_height:
			enemy.take_damage(2, facing)
			hit_count += 1
	if hit_count > 0:
		Engine.time_scale = HITSTOP_SLOWDOWN
		_hitstop_timer = get_tree().create_timer(HITSTOP_DURATION, true, false, true)
		_hitstop_timer.timeout.connect(_on_hitstop_finished)
	message_label.text = "重击命中！%d 个敌人被击退" % hit_count if hit_count > 0 else "挥击落空"


func _on_player_dash_started() -> void:
	message_label.text = "闪避！短暂无敌"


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
	var devices := Input.get_connected_joypads()
	if devices.is_empty():
		gamepad_status_label.text = "手柄：未检测到（请确认USB/蓝牙已连接并唤醒）"
		return

	var device_id := devices[0]
	var device_name := Input.get_joy_name(device_id)
	var active_actions: Array[String] = []
	for action_name in MOVE_ACTIONS + [JUMP_ACTION, ATTACK_ACTION, ATTACK_ALT_ACTION, DASH_ACTION, PAUSE_ACTION]:
		if Input.is_action_pressed(action_name):
			active_actions.append(String(action_name))
	if active_actions.is_empty():
		gamepad_status_label.text = "手柄：%s（ID %d）| 等待按键" % [device_name, device_id]
	else:
		gamepad_status_label.text = "手柄：%s（ID %d）| 输入：%s" % [
			device_name, device_id, ", ".join(active_actions),
		]
