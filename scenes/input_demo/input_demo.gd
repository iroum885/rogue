extends Node2D

const MOVE_SPEED: float = 260.0

@onready var player_marker: Polygon2D = $PlayerMarker
@onready var initial_player_position: Vector2 = player_marker.position
@onready var input_router: InputRouter = $InputRouter
@onready var status_label: Label = $CanvasLayer/StatusLabel
@onready var hint_label: Label = $CanvasLayer/HintLabel
@onready var debug_panel: PanelContainer = $CanvasLayer/InputDebugPanel
@onready var debug_text: RichTextLabel = $CanvasLayer/InputDebugPanel/DebugMargin/DebugText

const DEBUG_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_up", &"move_down",
	&"aim_left", &"aim_right", &"aim_up", &"aim_down",
	&"primary_attack", &"secondary_attack", &"dash", &"interact", &"pause",
	&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right",
]

var _aim_direction: Vector2 = Vector2.RIGHT
var _is_paused: bool = false
var _debug_enabled: bool = false


func _ready() -> void:
	input_router.active_device_changed.connect(_on_active_device_changed)
	_debug_enabled = OS.get_cmdline_user_args().has("--input-debug")
	debug_panel.visible = _debug_enabled
	_refresh_hints()
	_refresh_debug_hud()


func _process(_delta: float) -> void:
	if not _is_paused:
		_aim_direction = input_router.get_aim_vector(initial_player_position)
		player_marker.rotation = _aim_direction.angle()
		_refresh_status()
	if _debug_enabled:
		_refresh_debug_hud()


func _physics_process(delta: float) -> void:
	if _is_paused:
		return
	var move_vector := input_router.get_move_vector()
	player_marker.position += move_vector * MOVE_SPEED * delta
	var screen_size := get_viewport_rect().size
	player_marker.position.x = clampf(player_marker.position.x, 28.0, screen_size.x - 28.0)
	player_marker.position.y = clampf(player_marker.position.y, 28.0, screen_size.y - 28.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_debug_enabled = not _debug_enabled
		debug_panel.visible = _debug_enabled
		_refresh_debug_hud()
		return

	if input_router.is_action_just_pressed(&"pause"):
		_is_paused = not _is_paused
		_refresh_status()
	elif input_router.is_action_just_pressed(&"primary_attack"):
		status_label.text = "主攻击已触发 | Device: %s" % input_router.get_device_name()
	elif input_router.is_action_just_pressed(&"secondary_attack"):
		status_label.text = "副技能已触发 | Device: %s" % input_router.get_device_name()
	elif input_router.is_action_just_pressed(&"dash"):
		status_label.text = "闪避已触发 | Device: %s" % input_router.get_device_name()
	elif input_router.is_action_just_pressed(&"interact"):
		status_label.text = "交互已触发 | Device: %s" % input_router.get_device_name()


func _on_active_device_changed(_device: InputRouter.DeviceType) -> void:
	_refresh_hints()


func _refresh_hints() -> void:
	var device_name := input_router.get_device_name()
	if input_router.active_device == InputRouter.DeviceType.GAMEPAD:
		hint_label.text = "左摇杆移动 | 右摇杆瞄准 | RT攻击 | LT技能 | RB闪避 | A交互 | Menu暂停"
	else:
		hint_label.text = "WASD移动 | 鼠标瞄准 | 左键攻击 | 右键技能 | Space闪避 | E交互 | Esc暂停"
	status_label.text = "输入设备：%s" % device_name


func _refresh_status() -> void:
	if _is_paused:
		status_label.text = "已暂停 | 按 Esc / Menu 继续"
	else:
		status_label.text = "运行中 | Device: %s" % input_router.get_device_name()


func _refresh_debug_hud() -> void:
	if not _debug_enabled:
		return

	var move_vector := input_router.get_move_vector()
	var aim_vector := input_router.get_aim_vector(initial_player_position)
	var lines: Array[String] = [
		"[b]INPUT DEBUG[/b]  F3: toggle",
		"Device: %s | Focus: %s | Paused: %s" % [
			input_router.get_device_name(),
			"yes" if DisplayServer.window_is_focused() else "no",
			"yes" if _is_paused else "no",
		],
		"Move:  (%.2f, %.2f)" % [move_vector.x, move_vector.y],
		"Aim:   (%.2f, %.2f)" % [aim_vector.x, aim_vector.y],
		"Detected actions (down / just pressed / just released):",
	]

	for action_name in DEBUG_ACTIONS:
		var is_down := input_router.is_action_pressed(action_name)
		var just_pressed := input_router.is_action_just_pressed(action_name)
		var just_released := input_router.is_action_just_released(action_name)
		if is_down or just_pressed or just_released:
			lines.append("  %s  down=%s  pressed=%s  released=%s" % [
				String(action_name), is_down, just_pressed, just_released,
			])

	if lines.size() == 5:
		lines.append("  <no active InputMap action>")

	debug_text.text = "\n".join(lines)
