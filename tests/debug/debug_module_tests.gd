extends SceneTree

## Headless tests for the project DebugModule shell.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/debug/debug_module_tests.gd

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var module := DebugModule.new()
	root.add_child(module)
	await process_frame

	var panel := module.get_node("DebugCanvasLayer/DebugWindow") as PanelContainer
	_check(not module.is_visible(), "debug window starts hidden")
	_check(not panel.visible, "hidden state is reflected by the panel")
	_check(
		panel.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"debug panel does not consume mouse input"
	)
	_check(not root.get_tree().paused, "debug module does not pause the game")

	var toggle_event := InputEventKey.new()
	toggle_event.keycode = KEY_F9
	toggle_event.pressed = true
	module._unhandled_input(toggle_event)
	_check(module.is_visible(), "F9 opens the debug window")
	_check(panel.visible, "opening makes the panel visible")

	module._unhandled_input(toggle_event)
	_check(not module.is_visible(), "a second F9 closes the debug window")

	module.set_open(true)
	var input_lines: Array[String] = ["Device: keyboard_mouse", "Move: (0.00, 0.00)"]
	module.set_snapshot(&"input", input_lines)
	# Mutating the caller's array must not mutate the registered snapshot.
	input_lines.append("mutated after registration")
	_check(
		module._join_section(&"input", "empty") == "Device: keyboard_mouse\nMove: (0.00, 0.00)",
		"snapshot input is copied on registration"
	)

	for index in 100:
		module.record_event("event %d" % index)
	_check(module._events.size() == DebugModule.MAX_EVENTS, "event buffer has a fixed capacity")
	_check(
		module._events[0].ends_with("event 20"),
		"event buffer drops oldest entries when full"
	)
	_check(not root.get_tree().paused, "opening and closing debug never changes pause")

	module.queue_free()
	await process_frame
	if _failures == 0:
		print("debug module tests: %d checks passed" % _checks)
		quit(0)
		return
	printerr("debug module tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)
