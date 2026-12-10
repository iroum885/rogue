extends SceneTree

## Integration check for the pause behind the attribute menu.
##
## The attribute menu replaces the plain pause overlay of the demo scene.
## The panel pauses the game tree, so the enemies have to stop as well:
## a panel that only pauses the player would let the room keep beating.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/ui/demo_pause_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const DEMO_SCENE: PackedScene = preload("res://scenes/combat/side_scroller_demo.tscn")
## Hard frame budget so a broken scene fails instead of hanging.
const MAX_FRAMES: int = 900

var _failures: int = 0
var _checks: int = 0
var _frames: int = 0


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)


func _tick() -> void:
	_frames += 1
	if _frames > MAX_FRAMES:
		printerr("FAIL: exceeded the %d frame budget" % MAX_FRAMES)
		_finish()


func _finish() -> void:
	if _failures == 0:
		print("demo pause tests: %d checks passed after %d frames" % [_checks, _frames])
		quit(0)
		return
	printerr("demo pause tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


## Presses a logical action the way a key press would and waits until the
## panel has processed it.
##
## The press has to happen right after a process frame boundary. The action
## is stamped with the current process frame and the panel reads it in that
## same frame, so a press made in the middle of a physics frame would be
## missed by the panel.
func _press(action: StringName) -> void:
	await process_frame
	Input.action_press(action)
	await process_frame
	Input.action_release(action)
	await process_frame


func _run() -> void:
	var demo := DEMO_SCENE.instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	_tick()

	var menu := demo.get_node("CanvasLayer/EquipmentMenu") as EquipmentMenu
	_check(menu != null, "the demo scene carries the attribute menu")
	var enemies := demo.get_node("Enemies") as Node2D
	_check(
		enemies != null and enemies.process_mode == Node.PROCESS_MODE_PAUSABLE,
		"the enemy container is pausable, so the room stops with the player"
	)

	# Wait for the first wave to show up.
	var wait_frames := 0
	while enemies.get_child_count() == 0 and wait_frames < 120:
		await physics_frame
		_tick()
		wait_frames += 1
	_check(enemies.get_child_count() > 0, "the first wave spawned an enemy")
	if enemies.get_child_count() == 0:
		_finish()
		return

	var enemy := enemies.get_child(0) as Node2D
	await _press(&"pause")
	_tick()
	_check(menu.is_open(), "the escape key opens the attribute menu")
	_check(paused, "the attribute menu pauses the game tree")

	var position_while_paused := enemy.global_position
	for index in 30:
		await physics_frame
		_tick()
	_check(
		enemy.global_position == position_while_paused,
		"the enemy does not move while the attribute menu is open"
	)

	await _press(&"pause")
	_tick()
	_check(not menu.is_open(), "the escape key closes the attribute menu again")
	_check(not paused, "closing the attribute menu resumes the game")
	for index in 30:
		await physics_frame
		_tick()
	_check(
		enemy.global_position != position_while_paused,
		"the enemy moves again after the attribute menu is closed"
	)

	_finish()
