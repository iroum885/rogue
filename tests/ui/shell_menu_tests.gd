extends SceneTree

## Integration check for the attribute menu inside the project shell.
##
## The shell renders the game inside a SubViewport. A viewport that does not
## handle input locally stops receiving events while the tree is paused, so
## a panel inside the game could neither be closed nor used: the game stayed
## stuck in the pause. These checks run against the real shell structure so
## that regression cannot come back unnoticed.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/ui/shell_menu_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const SHELL_SCENE: PackedScene = preload("res://scenes/boot/debuggable_game.tscn")
const IRON_SWORD: WeaponDefinition = preload("res://data/weapons/iron_sword.tres")
const BARE_FISTS: WeaponDefinition = preload("res://data/weapons/bare_fists.tres")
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
		print("shell menu tests: %d checks passed after %d frames" % [_checks, _frames])
		quit(0)
		return
	printerr("shell menu tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


## Presses a logical action the way a key press would and waits until the
## panel has processed it.
##
## The press has to happen right after a process frame boundary. The action
## is stamped with the current process frame and the panel reads it in that
## same frame.
func _press(action: StringName) -> void:
	await process_frame
	Input.action_press(action)
	await process_frame
	Input.action_release(action)
	await process_frame


## How many iron swords lie on the ground of the game world.
func _count_swords(items: Node2D) -> int:
	var count := 0
	for child in items.get_children():
		if child is PickupItem and (child as PickupItem).definition == IRON_SWORD:
			count += 1
	return count


func _run() -> void:
	var shell := SHELL_SCENE.instantiate()
	root.add_child(shell)
	await process_frame
	await process_frame
	_tick()

	var viewport := shell.get_node("Shell/Columns/GameArea/GameHost/GameViewport")
	var game := viewport.get_node("GameScene")
	var player := game.get_node("Player") as PlayerCharacter
	var menu := game.get_node("CanvasLayer/EquipmentMenu") as EquipmentMenu
	var items := game.get_node("Items") as Node2D

	_check(menu != null, "the shell hosts the attribute menu")
	_check(
		menu.get_viewport() == viewport,
		"the panel lives in the game viewport, not in the root window"
	)

	player.inventory.add(IRON_SWORD)
	await process_frame
	_tick()

	# The room starts with a sword lying on the ground, so the drop is
	# measured as the change, not as the total count.
	var swords_before := _count_swords(items)

	# --- The panel opens inside the paused game viewport -------------------
	await _press(&"pause")
	_tick()
	_check(menu.is_open(), "the panel opens while the game runs in a subviewport")
	_check(paused, "the panel pauses the game behind it")

	# --- The panel still works while it is open ---------------------------
	await _press(&"ui_accept")
	_tick()
	_check(
		player.inventory.get_equipped_weapon() == BARE_FISTS,
		"the panel drops the weapon while it is open"
	)
	_check(
		_count_swords(items) == swords_before + 1,
		"the dropped weapon is on the ground of the game world"
	)

	# --- And it closes again ----------------------------------------------
	await _press(&"pause")
	_tick()
	_check(not menu.is_open(), "the panel closes again inside the subviewport")
	_check(not paused, "closing the panel unpauses the game")

	_finish()
