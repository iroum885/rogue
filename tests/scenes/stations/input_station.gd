class_name InputSequenceStation
extends LabStation

## Workbench for the input sequence.
##
## The station records the last ten presses: which key or button was hit, which
## gameplay action it triggered and how long the player waited since the press
## before it.
##
## The gaps are measured in game time, the same clock the input buffer and the
## attack phases use, so a gap can be compared with the buffer window directly.
## Slow motion shortens the reported gaps exactly as it shortens the window the
## gameplay really gives to the player.
##
## Only discrete presses count as an input: keyboard keys, mouse buttons,
## gamepad buttons and the analog triggers once they cross their threshold.
## The thumbstick is continuous positioning rather than a press, so it is not
## recorded.

## How many presses the station keeps.
const MAX_ENTRIES: int = 10
## Key that clears the record. It is not part of the game input map, so it
## never reaches the gameplay.
const CLEAR_KEY: Key = KEY_BACKSPACE
## Analog axis that counts as a press once it passes this magnitude.
const AXIS_PRESS_THRESHOLD: float = 0.5
## The analog axes that count as a press: the two shoulder triggers.
const TRIGGER_AXES: Array[int] = [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
## Short names of the gamepad buttons, so the record reads like the device
## instead of like an event dump.
const JOY_BUTTON_LABELS: Dictionary = {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "左摇杆键",
	JOY_BUTTON_RIGHT_STICK: "右摇杆键",
	JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "方向键上",
	JOY_BUTTON_DPAD_DOWN: "方向键下",
	JOY_BUTTON_DPAD_LEFT: "方向键左",
	JOY_BUTTON_DPAD_RIGHT: "方向键右",
}
## Gameplay actions a press is matched against, in the order they are shown.
const TRACKED_ACTIONS: Array[StringName] = [
	&"primary_attack",
	&"secondary_attack",
	&"attack_alt",
	&"jump",
	&"dash",
	&"pickup",
	&"interact",
	&"move_left",
	&"move_right",
	&"move_up",
	&"move_down",
	&"use_item_1",
	&"use_item_2",
	&"use_item_3",
	&"pause",
]
## Display names of the tracked actions.
const ACTION_LABELS: Dictionary = {
	&"primary_attack": "主攻击",
	&"secondary_attack": "副攻击",
	&"attack_alt": "副攻击",
	&"jump": "跳跃",
	&"dash": "闪避",
	&"pickup": "拾取",
	&"interact": "交互",
	&"move_left": "移动左",
	&"move_right": "移动右",
	&"move_up": "移动上",
	&"move_down": "移动下",
	&"use_item_1": "槽位1",
	&"use_item_2": "槽位2",
	&"use_item_3": "槽位3",
	&"pause": "暂停",
}
## The analog axes that already reported a press and wait for the release.
var _armed_axes: Dictionary = {}
## The recorded presses, newest first.
var _records: Array[InputRecord] = []
## Seconds of game time since the station started counting.
var _game_time: float = 0.0
## Game time of the last recorded press, -1 when nothing was pressed yet.
var _last_stamp: float = -1.0


## One recorded press.
class InputRecord:
	extends RefCounted
	## The key or button that was pressed.
	var key_label: String = ""
	## The gameplay action the press triggered, empty when it triggered none.
	var action_label: String = ""
	## Seconds since the press before this one, -1 for the first press.
	var gap_sec: float = -1.0
	## Game time of the press.
	var stamp: float = 0.0


func _physics_process(delta: float) -> void:
	# The game clock of the bench. The attack buffer counts with the same
	# delta, so the gaps reported here can be compared with its window.
	_game_time += delta


func _input(event: InputEvent) -> void:
	if not is_active():
		return
	# A focused control owns the keyboard. The debug console would otherwise
	# type its commands into the record.
	if get_viewport().gui_get_focus_owner() != null:
		return

	if event is InputEventKey:
		_handle_key(event as InputEventKey)
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
		return
	if event is InputEventJoypadButton:
		_handle_joy_button(event as InputEventJoypadButton)
		return
	if event is InputEventJoypadMotion:
		_handle_joy_motion(event as InputEventJoypadMotion)


func _handle_key(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	if event.physical_keycode == CLEAR_KEY or event.keycode == CLEAR_KEY:
		clear_records()
		return
	_record(_describe_key(event), _match_action(event))


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if not event.pressed:
		return
	_record(_describe_mouse_button(event), _match_action(event))


func _handle_joy_button(event: InputEventJoypadButton) -> void:
	if not event.pressed:
		return
	_record(_describe_joy_button(event), _match_action(event))


## A trigger is an analog axis, but the game treats it as a button. It counts
## as a press when it passes the threshold and as a release when it falls back
## below it, so one pull of the trigger is one entry.
func _handle_joy_motion(event: InputEventJoypadMotion) -> void:
	if not TRIGGER_AXES.has(event.axis):
		return
	var armed: bool = bool(_armed_axes.get(event.axis, false))
	var magnitude := absf(event.axis_value)
	if magnitude >= AXIS_PRESS_THRESHOLD and not armed:
		_armed_axes[event.axis] = true
		_record(_describe_trigger(event.axis), _match_action(event))
		return
	if armed and magnitude < AXIS_PRESS_THRESHOLD * 0.6:
		_armed_axes[event.axis] = false


## Records one press and keeps the list at its maximum length.
func _record(key_label: String, action_label: String) -> void:
	var record := InputRecord.new()
	record.key_label = key_label
	record.action_label = action_label
	record.stamp = _game_time
	record.gap_sec = -1.0 if _last_stamp < 0.0 else _game_time - _last_stamp
	_last_stamp = _game_time
	_records.push_front(record)
	while _records.size() > MAX_ENTRIES:
		_records.pop_back()


## Removes every recorded press.
func clear_records() -> void:
	_records.clear()
	_last_stamp = -1.0
	_armed_axes.clear()


## The recorded presses, newest first.
func get_records() -> Array[InputRecord]:
	return _records.duplicate()


## How many presses are recorded.
func get_record_count() -> int:
	return _records.size()


## The gameplay action a press triggered, empty when it triggered none.
func _match_action(event: InputEvent) -> String:
	for action in TRACKED_ACTIONS:
		if not InputMap.has_action(action):
			continue
		if event.is_action_pressed(action):
			return String(ACTION_LABELS.get(action, action))
	return ""


func _describe_key(event: InputEventKey) -> String:
	var code := event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var text := OS.get_keycode_string(code)
	if text.is_empty():
		text = event.as_text()
	return text


func _describe_mouse_button(event: InputEventMouseButton) -> String:
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			return "鼠标左键"
		MOUSE_BUTTON_RIGHT:
			return "鼠标右键"
		MOUSE_BUTTON_MIDDLE:
			return "鼠标中键"
	return "鼠标键 %d" % event.button_index


func _describe_joy_button(event: InputEventJoypadButton) -> String:
	if JOY_BUTTON_LABELS.has(event.button_index):
		return "手柄 %s" % String(JOY_BUTTON_LABELS[event.button_index])
	return "手柄按钮 %d" % event.button_index


func _describe_trigger(axis: JoyAxis) -> String:
	if axis == JOY_AXIS_TRIGGER_LEFT:
		return "左扳机 LT"
	return "右扳机 RT"


func _format_gap(gap_sec: float) -> String:
	if gap_sec < 0.0:
		return "—"
	return "%.3fs" % gap_sec


func on_reset() -> void:
	clear_records()


func handle_command(args: PackedStringArray) -> String:
	if args.is_empty():
		return ""
	if args[0] == "input":
		if args.size() >= 2 and args[1] == "clear":
			clear_records()
			return "[lab] 输入记录已清空（%d 条）" % _records.size()
		return "[error] 用法：lab input clear"
	return super.handle_command(args)


## The recorded presses as a queue, newest first.
##
## The queue is the whole record: every press that is still in it is listed,
## so the sequence can be read as it happened instead of only the last press.
## The newest press is number one and the oldest one is the last number.
func _queue_lines() -> Array[String]:
	var lines: Array[String] = []
	for index in _records.size():
		var record := _records[index]
		lines.append("%d. %s · %s · 间隔 %s" % [
			index + 1,
			record.key_label,
			record.action_label if not record.action_label.is_empty() else "无动作",
			_format_gap(record.gap_sec),
		])
	return lines


func get_debug_lines() -> Array[String]:
	var lines: Array[String] = super.get_debug_lines()
	lines.append("输入记录 %d / %d 条 | Backspace 或 lab input clear 清除" % [
		_records.size(), MAX_ENTRIES,
	])
	var queue := _queue_lines()
	if queue.is_empty():
		lines.append("队列：— 还没有记录 —")
		return lines
	# The whole queue is shown here, so the ten presses are readable without
	# opening the side panel.
	lines.append_array(queue)
	return lines


## The full sequence, shown on the side of the bench.
func get_side_panel_text() -> String:
	var lines: Array[String] = ["输入序列（最近在上）"]
	var queue := _queue_lines()
	if queue.is_empty():
		lines.append("— 还没有记录 —")
		return "\n".join(lines)
	lines.append_array(queue)
	return "\n".join(lines)
