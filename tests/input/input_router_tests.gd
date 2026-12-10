extends SceneTree

## Regression checks for the movement read of the InputRouter.
##
## The InputMap binds the keyboard keys and the analog stick of the left
## thumbstick to the very same move actions.  The router used to read those
## actions with Input.get_vector(), which returns the raw axis values and
## therefore skips the action dead zone.  A controller that reported a small
## resting deflection pushed the body across the floor at a constant speed
## even though nobody touched a key or a stick: the character crept to the
## right and never stopped.
##
## The checks below pin down both halves of the contract.  A resting stick
## stays silent, and a real key press still drives the body at full speed
## while a controller is attached and drifting.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/input/input_router_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player/player_character.tscn")
## The dead zone the router applies to an analog axis.
const ROUTER_DEADZONE: float = 0.22
## Tolerance for the float comparisons.
const EPSILON: float = 0.001
## How many physics frames the body is watched while the stick drifts.
const SLIDE_WATCH_FRAMES: int = 60
## Hard frame budget so a broken scene fails instead of hanging.
const MAX_FRAMES: int = 3000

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
		print("input router tests: %d checks passed after %d frames" % [_checks, _frames])
		quit(0)
		return
	printerr("input router tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


## Feeds an analog deflection of the left thumbstick.  The event is parsed
## like a real controller event, so the router sees it exactly as it would
## see a resting stick in the hand of a player.
func _emit_stick(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = value
	event.device = 0
	Input.parse_input_event(event)


## Feeds a real key event.  A parsed key keeps its pressed state across
## frames, while an injected action press is rebuilt from the input events
## of that frame and would be wiped by a joystick event.
func _emit_key(keycode: Key, pressed: bool = true) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	Input.parse_input_event(event)


func _run() -> void:
	var router := InputRouter.new()
	root.add_child(router)
	await process_frame
	await process_frame
	_tick()

	# --- the keyboard keeps its full speed --------------------------------
	Input.action_press(&"move_right")
	await process_frame
	_tick()
	var right := router.get_move_vector()
	_check(absf(right.x - 1.0) < EPSILON, "a held key reaches full speed to the right")
	_check(absf(right.y) < EPSILON, "a held key does not drift on the other axis")
	Input.action_release(&"move_right")
	await process_frame
	_tick()
	_check(
		router.get_move_vector().length() < EPSILON,
		"the movement intent returns to zero when the key is released"
	)

	Input.action_press(&"move_left")
	await process_frame
	_tick()
	_check(
		absf(router.get_move_vector().x + 1.0) < EPSILON,
		"a held key reaches full speed to the left"
	)
	Input.action_release(&"move_left")
	await process_frame
	_tick()

	Input.action_press(&"move_right")
	Input.action_press(&"move_down")
	await process_frame
	_tick()
	var diagonal := router.get_move_vector()
	_check(
		absf(diagonal.length() - 1.0) < EPSILON,
		"two held keys stay normalized instead of running faster than one key"
	)
	_check(diagonal.x > 0.0 and diagonal.y > 0.0, "two held keys move in both directions")
	Input.action_release(&"move_right")
	Input.action_release(&"move_down")
	await process_frame
	_tick()

	# --- a resting stick stays silent -------------------------------------
	for value in [0.05, 0.19, 0.21, -0.05, -0.19, -0.21]:
		_emit_stick(value)
		await process_frame
		_tick()
		_check(
			router.get_move_vector().length() < EPSILON,
			"a stick deflection of %+.2f inside the dead zone stays silent" % value
		)
		_emit_stick(0.0)
		await process_frame
		_tick()

	# --- a real stick push still moves the body ---------------------------
	_emit_stick(0.25)
	await process_frame
	_tick()
	var light_push := router.get_move_vector()
	_check(
		absf(light_push.x - _expected_strength(0.25)) < 0.01,
		"a stick push above the dead zone keeps its fine control"
	)
	_emit_stick(0.0)
	await process_frame
	_tick()

	_emit_stick(0.5)
	await process_frame
	_tick()
	var half_push := router.get_move_vector()
	_check(
		absf(half_push.x - _expected_strength(0.5)) < 0.01,
		"a half deflection does not run at full speed"
	)
	_emit_stick(0.0)
	await process_frame
	_tick()

	# --- a real key press still wins over a drifting stick ----------------
	_emit_key(KEY_D)
	_emit_stick(0.05)
	await process_frame
	_tick()
	_check(
		absf(router.get_move_vector().x - 1.0) < EPSILON,
		"a held key still drives the body while a controller drifts"
	)
	_emit_key(KEY_D, false)
	_emit_stick(0.0)
	await process_frame
	_tick()
	_check(
		router.get_move_vector().length() < EPSILON,
		"releasing the key stops the body again"
	)

	# --- and the body itself does not slide -------------------------------
	var player := PLAYER_SCENE.instantiate() as PlayerCharacter
	root.add_child(player)
	await process_frame
	await physics_frame
	_tick()

	var start_x := player.global_position.x
	_emit_stick(0.05)
	for _frame in SLIDE_WATCH_FRAMES:
		await physics_frame
	_tick()
	var end_x := player.global_position.x
	_check(
		absf(end_x - start_x) < 0.5,
		"the player body does not slide on its own while a stick drifts"
	)
	_emit_stick(0.0)

	_finish()


## The strength an analog axis reports after the router dead zone.
func _expected_strength(raw: float) -> float:
	return (raw - ROUTER_DEADZONE) / (1.0 - ROUTER_DEADZONE)
