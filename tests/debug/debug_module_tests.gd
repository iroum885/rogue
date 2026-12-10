extends SceneTree

## Headless tests for the project debug sidebar and its in-window layout.
## Run from the repository root:
##   godot --headless --path . --script res://tests/debug/debug_module_tests.gd

const DEBUGGABLE_GAME_SCENE: PackedScene = preload("res://scenes/boot/debuggable_game.tscn")
const DESIGN_SIZE: Vector2i = Vector2i(1280, 720)
const HOST_SIZE: Vector2 = Vector2(1600, 900)

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var host := Control.new()
	host.size = HOST_SIZE
	root.add_child(host)
	var shell := DEBUGGABLE_GAME_SCENE.instantiate() as Control
	host.add_child(shell)
	await process_frame
	await process_frame

	var sidebar := shell.get_node("Shell/Columns/DebugSidebarHost") as Control
	var module := shell.get_node("DebugModule") as DebugModule
	var panel := sidebar.get_node("DebugSidebar") as PanelContainer
	var game_area := shell.get_node("Shell/Columns/GameArea") as Control
	var viewport := shell.get_node("Shell/Columns/GameArea/GameHost/GameViewport") as SubViewport
	_check(not shell.has_node("DebugConsoleWindow"), "debug console is part of the main window, not a second OS window")
	_check(sidebar.get_child_count() == 1, "main window owns one embedded debug sidebar")
	_check(not module.is_visible(), "debug sidebar starts hidden")
	_check(not panel.visible, "hidden state is reflected by the in-window sidebar")
	_check(not root.get_tree().paused, "debug module does not pause the game")

	# Hidden sidebar must hand its whole width back to the game area.
	_check(not sidebar.visible, "hidden sidebar releases its host from the column layout")
	_check(
		is_equal_approx(game_area.size.x, HOST_SIZE.x),
		"hidden sidebar lets the game area fill the whole window width"
	)
	_check(
		is_equal_approx(game_area.size.y, HOST_SIZE.y),
		"hidden sidebar lets the game area fill the whole window height"
	)

	var toggle_event := InputEventKey.new()
	toggle_event.keycode = KEY_F9
	toggle_event.pressed = true
	module._unhandled_input(toggle_event)
	await process_frame
	await process_frame
	_check(module.is_visible(), "F9 opens the debug sidebar")
	_check(panel.visible, "opening makes the in-window sidebar visible")
	_check(sidebar.visible, "opening shows the sidebar host so it reserves width")
	_check(
		is_equal_approx(sidebar.size.x, DebugModule.SIDEBAR_WIDTH),
		"open sidebar reserves its designed width"
	)
	_check(
		is_equal_approx(game_area.size.x + sidebar.size.x, HOST_SIZE.x),
		"open sidebar splits the window between game area and sidebar"
	)
	_check(
		viewport.size.x < DESIGN_SIZE.x,
		"game viewport follows the game area instead of staying at design size"
	)
	_check(
		viewport.size_2d_override == DESIGN_SIZE,
		"game keeps its design canvas and is scaled into the available area"
	)

	module._unhandled_input(toggle_event)
	await process_frame
	await process_frame
	_check(not module.is_visible(), "a second F9 hides the debug sidebar")
	_check(not panel.visible, "closing hides the in-window sidebar")
	_check(
		is_equal_approx(game_area.size.x, HOST_SIZE.x),
		"closing the sidebar restores the full-width game area"
	)

	module.set_open(true)
	var input_lines: Array[String] = ["Device: keyboard_mouse", "Move: (0.00, 0.00)"]
	module.set_snapshot(&"input", input_lines)
	input_lines.append("mutated after registration")
	_check(
		module._join_section(&"input", "empty") == "Device: keyboard_mouse\nMove: (0.00, 0.00)",
		"snapshot input is copied on registration"
	)
	_check(
		module._execute_command("input").contains("Device: keyboard_mouse"),
		"input command prints its snapshot"
	)
	_check(module._execute_command("help").contains("clear"), "help lists supported commands")
	_check(
		module._execute_command("help && quit").begins_with("[error]"),
		"unknown commands are rejected"
	)
	_check(module._execute_command("clear").contains("cleared"), "clear command reports completion")
	_check(module._events.is_empty(), "clear command empties the terminal buffer")

	for index in 150:
		module.record_event("event %d" % index)
	_check(module._events.size() == DebugModule.MAX_EVENTS, "event buffer has a fixed capacity")
	_check(
		module._events[0].ends_with("event 30"),
		"event buffer drops oldest entries when full"
	)
	_check(not root.get_tree().paused, "opening and closing debug never changes pause")

	host.queue_free()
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
