extends Node2D

const MOVE_SPEED: float = 260.0
const INPUT_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_up", &"move_down",
	&"aim_left", &"aim_right", &"aim_up", &"aim_down",
	&"primary_attack", &"secondary_attack", &"dash", &"interact", &"pause",
	&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right",
]

@onready var player_marker: Polygon2D = $PlayerMarker
@onready var initial_player_position: Vector2 = player_marker.position
@onready var input_router: InputRouter = $InputRouter
@onready var status_label: Label = $CanvasLayer/StatusLabel
@onready var hint_label: Label = $CanvasLayer/HintLabel

var _aim_direction: Vector2 = Vector2.RIGHT
var _is_paused: bool = false
var _debug_module: DebugModule
var _debug_sample_elapsed: float = 0.0


func _ready() -> void:
	input_router.active_device_changed.connect(_on_active_device_changed)
	_debug_module = DebugModule.find_in_tree(get_tree())
	if _debug_module == null:
		_debug_module = DebugModule.new()
		_debug_module.name = "DebugModule"
		add_child(_debug_module)
		_debug_module.ensure_overlay_sidebar()
	_refresh_hints()


func _process(delta: float) -> void:
	if not _is_paused:
		_aim_direction = input_router.get_aim_vector(initial_player_position)
		player_marker.rotation = _aim_direction.angle()
		_refresh_status()
	if _debug_module.is_visible():
		_debug_sample_elapsed += delta
		if _debug_sample_elapsed >= 0.20:
			_debug_sample_elapsed = 0.0
			var lines := input_router.get_debug_snapshot(initial_player_position)
			lines.append("Demo paused: %s | Aim: (%.2f, %.2f)" % [
				_is_paused, _aim_direction.x, _aim_direction.y,
			])
			_debug_module.set_snapshot(&"input", lines)


func _physics_process(delta: float) -> void:
	if _is_paused:
		return
	var move_vector := input_router.get_move_vector()
	player_marker.position += move_vector * MOVE_SPEED * delta
	var screen_size := get_viewport_rect().size
	player_marker.position.x = clampf(player_marker.position.x, 28.0, screen_size.x - 28.0)
	player_marker.position.y = clampf(player_marker.position.y, 28.0, screen_size.y - 28.0)


func _unhandled_input(_event: InputEvent) -> void:
	# DebugModule owns F9 globally. The demo only handles its gameplay actions.
	if input_router.is_action_just_pressed(&"pause"):
		_is_paused = not _is_paused
		_refresh_status()
	elif input_router.is_action_just_pressed(&"primary_attack"):
		status_label.text = "主攻击已触发 | Device: %s" % input_router.get_device_name()
		_debug_module.record_event("Input demo: primary attack pressed")
	elif input_router.is_action_just_pressed(&"secondary_attack"):
		status_label.text = "副技能已触发 | Device: %s" % input_router.get_device_name()
		_debug_module.record_event("Input demo: secondary attack pressed")
	elif input_router.is_action_just_pressed(&"dash"):
		status_label.text = "闪避已触发 | Device: %s" % input_router.get_device_name()
		_debug_module.record_event("Input demo: dash pressed")
	elif input_router.is_action_just_pressed(&"interact"):
		status_label.text = "交互已触发 | Device: %s" % input_router.get_device_name()
		_debug_module.record_event("Input demo: interact pressed")


func _on_active_device_changed(_device: InputRouter.DeviceType) -> void:
	_refresh_hints()


func _refresh_hints() -> void:
	if input_router.active_device == InputRouter.DeviceType.GAMEPAD:
		hint_label.text = "左摇杆移动 | 右摇杆瞄准 | RT攻击 | LT技能 | RB闪避 | A交互 | Menu暂停"
	else:
		hint_label.text = "WASD移动 | 鼠标瞄准 | 左键攻击 | 右键技能 | Space闪避 | E交互 | Esc暂停"
	status_label.text = "输入设备：%s" % input_router.get_device_name()


func _refresh_status() -> void:
	if _is_paused:
		status_label.text = "已暂停 | 按 Esc / Menu 继续"
	else:
		status_label.text = "运行中 | Device: %s" % input_router.get_device_name()
