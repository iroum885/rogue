class_name InputRouter
extends Node2D

## Converts Godot InputMap actions into device-independent gameplay intent.
## This node is scene-local for the first prototype; it is not an Autoload.

signal active_device_changed(device: DeviceType)

enum DeviceType {
	KEYBOARD_MOUSE,
	GAMEPAD,
}

const GAMEPAD_DEADZONE: float = 0.22
const AIM_EPSILON: float = 0.12

var active_device: DeviceType = DeviceType.KEYBOARD_MOUSE
var active_gamepad_id: int = -1
var _last_aim_vector: Vector2 = Vector2.RIGHT
var _window_has_focus: bool = true


func _ready() -> void:
	var window := get_window()
	if window != null:
		window.focus_entered.connect(_on_focus_entered)
		window.focus_exited.connect(_on_focus_exited)
		_window_has_focus = window.has_focus()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_refresh_gamepad_id()


func _input(event: InputEvent) -> void:
	if not _window_has_focus:
		return

	if event is InputEventKey or event is InputEventMouse:
		if _event_is_pressed(event):
			_set_active_device(DeviceType.KEYBOARD_MOUSE)
	elif event is InputEventJoypadButton:
		if _event_is_pressed(event):
			active_gamepad_id = event.device
			_set_active_device(DeviceType.GAMEPAD)
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) > GAMEPAD_DEADZONE:
			active_gamepad_id = event.device
			_set_active_device(DeviceType.GAMEPAD)


func get_move_vector() -> Vector2:
	if not _window_has_focus:
		return Vector2.ZERO

	var gamepad_vector := Vector2.ZERO
	if active_gamepad_id >= 0:
		gamepad_vector = _get_stick_vector(
			JOY_AXIS_LEFT_X,
			JOY_AXIS_LEFT_Y,
			GAMEPAD_DEADZONE
		)
	if gamepad_vector.length_squared() > 0.0:
		return gamepad_vector

	# The InputMap binds the keyboard keys and the analog stick to the very
	# same actions, so this fallback also carries whatever a resting
	# controller reports.  Reading the raw axis values would leak that drift
	# straight into the movement intent and make the body creep across the
	# floor with no input at all.  The action strengths already pass through
	# the action dead zone, and the router dead zone on top of it keeps a
	# stick that rests inside the dead zone completely silent.
	var keyboard_vector := Vector2(
		Input.get_action_strength(&"move_right") - Input.get_action_strength(&"move_left"),
		Input.get_action_strength(&"move_down") - Input.get_action_strength(&"move_up")
	)
	return _apply_deadzone(keyboard_vector, GAMEPAD_DEADZONE)


func get_aim_vector(origin_world_position: Vector2) -> Vector2:
	if not _window_has_focus:
		return Vector2.ZERO

	var gamepad_aim := Vector2.ZERO
	if active_gamepad_id >= 0:
		gamepad_aim = _get_stick_vector(
			JOY_AXIS_RIGHT_X,
			JOY_AXIS_RIGHT_Y,
			GAMEPAD_DEADZONE
		)
	if gamepad_aim.length_squared() > 0.0:
		_last_aim_vector = gamepad_aim.normalized()
		return _last_aim_vector

	if active_device == DeviceType.GAMEPAD:
		return _last_aim_vector

	var mouse_aim := get_global_mouse_position() - origin_world_position
	if mouse_aim.length_squared() > AIM_EPSILON * AIM_EPSILON:
		_last_aim_vector = mouse_aim.normalized()
	return _last_aim_vector


func get_debug_snapshot(origin_world_position: Vector2 = Vector2.ZERO) -> Array[String]:
	## Read-only diagnostics. Call only while the project debug HUD is open.
	var move_vector := get_move_vector()
	var aim_vector := get_aim_vector(origin_world_position)
	var left_raw := Vector2.ZERO
	var right_raw := Vector2.ZERO
	if active_gamepad_id >= 0:
		left_raw = Vector2(
			Input.get_joy_axis(active_gamepad_id, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(active_gamepad_id, JOY_AXIS_LEFT_Y)
		)
		right_raw = Vector2(
			Input.get_joy_axis(active_gamepad_id, JOY_AXIS_RIGHT_X),
			Input.get_joy_axis(active_gamepad_id, JOY_AXIS_RIGHT_Y)
		)
	var actions: Array[String] = []
	for action_name in [
		&"move_left", &"move_right", &"move_up", &"move_down",
		&"primary_attack", &"attack_alt", &"jump", &"dash", &"pause", &"pickup",
	]:
		if InputMap.has_action(action_name):
			actions.append("%s=%s" % [String(action_name), is_action_pressed(action_name)])
	return [
		"Device: %s | ID: %d | Focus: %s" % [
			get_device_name(), active_gamepad_id,
			"yes" if _window_has_focus and DisplayServer.window_is_focused() else "no",
		],
		"Move logical: (%.2f, %.2f)" % [move_vector.x, move_vector.y],
		"Aim logical:  (%.2f, %.2f)" % [aim_vector.x, aim_vector.y],
		"Left stick raw: (%.2f, %.2f) | Right stick raw: (%.2f, %.2f) | Deadzone: %.2f" % [
			left_raw.x, left_raw.y, right_raw.x, right_raw.y, GAMEPAD_DEADZONE,
		],
		"Actions down: %s" % ", ".join(actions),
	]


func is_action_pressed(action_name: StringName) -> bool:
	return _window_has_focus and Input.is_action_pressed(action_name)


func is_action_just_pressed(action_name: StringName) -> bool:
	return _window_has_focus and Input.is_action_just_pressed(action_name)


func is_action_just_released(action_name: StringName) -> bool:
	return _window_has_focus and Input.is_action_just_released(action_name)


func get_device_name() -> String:
	match active_device:
		DeviceType.KEYBOARD_MOUSE:
			return "Keyboard / Mouse"
		DeviceType.GAMEPAD:
			return "Gamepad"
	return "Unknown"


func _get_stick_vector(axis_x: JoyAxis, axis_y: JoyAxis, deadzone: float) -> Vector2:
	var raw := Vector2(
		Input.get_joy_axis(active_gamepad_id, axis_x),
		Input.get_joy_axis(active_gamepad_id, axis_y)
	)
	return _apply_deadzone(raw, deadzone)


## Drops a vector that stays inside the dead zone and rescales the rest, so
## the usable range of an analog axis keeps its fine control near the center.
func _apply_deadzone(vector: Vector2, deadzone: float) -> Vector2:
	var magnitude := vector.length()
	if magnitude <= deadzone:
		return Vector2.ZERO
	var scaled_magnitude := minf((magnitude - deadzone) / (1.0 - deadzone), 1.0)
	return vector.normalized() * scaled_magnitude


func _event_is_pressed(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo
	if event is InputEventMouseButton:
		return event.pressed
	if event is InputEventMouseMotion:
		return event.relative.length_squared() > 0.0
	if event is InputEventJoypadButton:
		return event.pressed
	return false


func _set_active_device(device: DeviceType) -> void:
	if active_device == device:
		return
	active_device = device
	active_device_changed.emit(active_device)


func _on_focus_entered() -> void:
	_window_has_focus = true


func _on_focus_exited() -> void:
	_window_has_focus = false
	_set_active_device(DeviceType.KEYBOARD_MOUSE)


func _refresh_gamepad_id() -> void:
	var connected_devices := Input.get_connected_joypads()
	active_gamepad_id = connected_devices[0] if not connected_devices.is_empty() else -1


func _on_joy_connection_changed(device_id: int, connected: bool) -> void:
	if connected:
		if active_gamepad_id < 0:
			active_gamepad_id = device_id
	else:
		if active_gamepad_id == device_id:
			_refresh_gamepad_id()
			if active_gamepad_id < 0:
				_set_active_device(DeviceType.KEYBOARD_MOUSE)
