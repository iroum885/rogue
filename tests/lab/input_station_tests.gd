extends SceneTree

## Headless tests for the input sequence workbench of the combat lab.
##
## The station keeps the last ten presses with the gap to the press before
## them, and it can be cleared with a single key.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/lab/input_station_tests.gd

const LAB_SCENE: PackedScene = preload("res://tests/scenes/combat_lab.tscn")
## The maximum number of presses the station keeps.
const MAX_ENTRIES: int = 10

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var lab := LAB_SCENE.instantiate() as CombatLab
	root.add_child(lab)
	await process_frame
	await process_frame

	# --- The bench has a fourth workbench ---------------------------------
	var stations := lab.get_stations()
	_check(stations.size() == 4, "the lab has four workbenches")
	_check(
		stations[0].get_station_id() == &"input",
		"the input bench is the first one on the map"
	)
	var left_to_right := true
	for index in stations.size() - 1:
		if stations[index].global_position.x >= stations[index + 1].global_position.x:
			left_to_right = false
	_check(left_to_right, "the benches stand in the order they are listed")
	var station := _station(lab, &"input") as InputSequenceStation
	_check(station != null, "the input bench exists")
	if station == null:
		_finish()
		return

	var module := DebugModule.find_in_tree(self)
	_check(module != null, "the lab provides a debug module")
	if module == null:
		_finish()
		return
	var goto_response := module._execute_command("lab goto input")
	_check(
		goto_response.contains("输入序列台"),
		"the command answers which bench was entered"
	)
	_check(lab.get_active_station() == station, "the input bench becomes the active bench")
	_check(station.get_record_count() == 0, "the input bench starts empty")

	# --- A press is recorded with its key and its action -------------------
	await _press_key(KEY_SPACE)
	_check(station.get_record_count() == 1, "the press is recorded")
	var records := station.get_records()
	if records.is_empty():
		_finish()
		return
	_check(records[0].key_label == "Space", "the record names the key")
	_check(records[0].action_label == "跳跃", "the record names the action of the press")
	_check(records[0].gap_sec < 0.0, "the first press has no gap to a previous one")

	# --- The gap to the press before is measured ---------------------------
	for _frame in 10:
		await physics_frame
	await _press_key(KEY_D)
	records = station.get_records()
	_check(station.get_record_count() == 2, "the second press is recorded")
	if records.size() >= 2:
		_check(records[0].key_label == "D", "the newest press is first in the list")
		_check(records[0].action_label == "移动右", "the movement key names its action")
		_check(
			records[0].gap_sec > 0.05 and records[0].gap_sec < 1.0,
			"the gap to the press before is measured"
		)
		_check(records[1].gap_sec < 0.0, "the older press keeps its own empty gap")

	# --- A press without a gameplay action is recorded as well -------------
	await _press_key(KEY_F1)
	records = station.get_records()
	_check(station.get_record_count() == 3, "a key without an action is recorded")
	if not records.is_empty():
		_check(records[0].action_label.is_empty(), "the record names no action")

	# --- A mouse button counts as a press ----------------------------------
	await _press_mouse(MOUSE_BUTTON_LEFT)
	records = station.get_records()
	_check(station.get_record_count() == 4, "the mouse button is recorded")
	if not records.is_empty():
		_check(records[0].key_label == "鼠标左键", "the record names the mouse button")
		_check(records[0].action_label == "主攻击", "the mouse button names its action")

	# --- A trigger pull counts as one press --------------------------------
	await _press_trigger(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	records = station.get_records()
	_check(station.get_record_count() == 5, "the trigger pull is recorded")
	if not records.is_empty():
		_check(records[0].key_label == "右扳机 RT", "the record names the trigger")

	# --- The list keeps at most ten presses --------------------------------
	station.clear_records()
	for index in 12:
		await _press_key(KEY_A)
	_check(
		station.get_record_count() == MAX_ENTRIES,
		"the list keeps at most ten presses"
	)
	records = station.get_records()
	if records.size() == MAX_ENTRIES:
		_check(
			records[MAX_ENTRIES - 1].gap_sec >= 0.0,
			"the oldest presses are dropped instead of the newest"
		)

	# --- The whole queue is shown -------------------------------------------
	var debug_text := "\n".join(station.get_debug_lines())
	_check(
		debug_text.contains("1. A · 移动左"),
		"the newest press is the first line of the shown queue"
	)
	_check(
		debug_text.contains("%d. A · 移动左" % MAX_ENTRIES),
		"the oldest press of the queue is the last line"
	)
	var shown := 0
	for index in MAX_ENTRIES:
		if debug_text.contains("%d. A · 移动左" % (index + 1)):
			shown += 1
	_check(shown == MAX_ENTRIES, "all ten presses of the queue are shown")
	station.clear_records()
	_check(
		"\n".join(station.get_debug_lines()).contains("还没有记录"),
		"an empty queue says so"
	)

	# --- One key clears the record -----------------------------------------
	await _press_key(KEY_BACKSPACE)
	_check(station.get_record_count() == 0, "the clear key empties the record")
	_check(
		not station.get_side_panel_text().contains("A"),
		"the clear key is not recorded itself"
	)

	# --- The command clears the record as well -----------------------------
	await _press_key(KEY_SPACE)
	var clear_response := module._execute_command("lab input clear")
	_check(clear_response.contains("[lab]"), "the clear command answers")
	_check(station.get_record_count() == 0, "the clear command empties the record")
	_check(
		module._execute_command("lab input bogus").contains("[error]"),
		"an unknown input command is refused"
	)

	# --- The side panel shows the sequence ---------------------------------
	await _press_key(KEY_SPACE)
	var side_text := station.get_side_panel_text()
	_check(side_text.contains("Space"), "the side panel names the pressed key")
	_check(side_text.contains("跳跃"), "the side panel names the action")

	# --- Leaving the bench resets the record -------------------------------
	module._execute_command("lab goto attack")
	_check(station.get_record_count() == 0, "leaving the bench resets the record")

	_finish()


## Presses and releases a key the way the keyboard does.
func _press_key(keycode: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = keycode
	press.physical_keycode = keycode
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	await physics_frame
	var release := InputEventKey.new()
	release.keycode = keycode
	release.physical_keycode = keycode
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame


## Presses and releases a mouse button.
func _press_mouse(button_index: MouseButton) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = button_index
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	await physics_frame
	var release := InputEventMouseButton.new()
	release.button_index = button_index
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame


## Pushes an analog trigger past its threshold and lets it fall back.
func _press_trigger(axis: JoyAxis, value: float) -> void:
	var press := InputEventJoypadMotion.new()
	press.axis = axis
	press.axis_value = value
	press.device = 0
	Input.parse_input_event(press)
	await process_frame
	await physics_frame
	var release := InputEventJoypadMotion.new()
	release.axis = axis
	release.axis_value = 0.0
	release.device = 0
	Input.parse_input_event(release)
	await process_frame


func _station(lab: CombatLab, id: StringName) -> LabStation:
	for station in lab.get_stations():
		if station.get_station_id() == id:
			return station
	return null


func _finish() -> void:
	if _failures == 0:
		print("input station tests: %d checks passed" % _checks)
		quit(0)
		return
	printerr("input station tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)
