extends SceneTree

## Regression checks for the movement cancel of an attack.
##
## The behaviour state table always allowed 移动 to displace 准备, but the
## character controller never asked for it: it returned early while an
## attack was running, so no MOVE request was ever made and every attack
## ran to its end.  On top of that all moves used the LOCK policy, which
## zeroes the movement intent before it can become a request at all.
##
## The checks below drive the real player scene through the real input path
## and pin down the contract:
## - a held movement direction cancels an attack in the wind-up and in the
##   recovery, because both phases sit in 准备 and 移动 outranks 准备;
## - the active phase stays uncancellable, because 攻击 outranks 移动;
## - an attack that starts while the player already holds a direction is
##   cancelled right away, so the wind-up never runs;
## - the LOCK policy still keeps the attack in charge of the body.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/combat/movement_cancel_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player/player_character.tscn")
## Long phases, so the test can act inside a known one without racing it.
const WINDUP_SEC: float = 0.35
const ACTIVE_SEC: float = 0.35
const RECOVERY_SEC: float = 0.35
## Hard frame budget so a broken scene fails instead of hanging.
const MAX_FRAMES: int = 3000
## Frames the phase search waits before it gives up.
const PHASE_WAIT_FRAMES: int = 180

var _failures: int = 0
var _checks: int = 0
var _frames: int = 0
var _player: PlayerCharacter = null
var _attack: AttackComponent = null
var _state: StateComponent = null
var _move: AttackMoveDefinition = null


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
	_release_move()
	if _failures == 0:
		print("movement cancel tests: %d checks passed after %d frames" % [_checks, _frames])
		quit(0)
		return
	printerr("movement cancel tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


# --- Input helpers --------------------------------------------------------

## Presses the attack button the way the player does.
func _press_attack() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	Input.parse_input_event(event)


## Releases the attack button again.
func _release_attack() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	Input.parse_input_event(event)


## Presses the attack button, lets the frame that starts the attack pass and
## releases the button again.  The button has to be released, because a
## button that stays down cannot produce a second "just pressed" edge.
func _start_attack() -> void:
	_press_attack()
	await _wait_frames(1)
	_release_attack()


## Holds the movement direction to the right.
func _press_move() -> void:
	Input.action_press(&"move_right")


func _release_move() -> void:
	Input.action_release(&"move_right")


# --- Waiting helpers ------------------------------------------------------

func _wait_frames(count: int) -> void:
	for _index in count:
		await physics_frame
		_tick()


## Waits until the attack reaches the given phase.  Returns false on timeout.
func _wait_for_phase(phase: AttackComponent.Phase) -> bool:
	for _index in PHASE_WAIT_FRAMES:
		if _attack.phase == phase:
			return true
		await physics_frame
		_tick()
	return _attack.phase == phase


## Ends a running attack and lets the body settle back to idle.
func _reset_attack() -> void:
	if _attack.is_attacking():
		_attack.cancel()
	await _wait_frames(2)


func _run() -> void:
	_move = AttackMoveDefinition.new()
	_move.id = &"move.test.cancel"
	_move.windup_sec = WINDUP_SEC
	_move.active_sec = ACTIVE_SEC
	_move.recovery_sec = RECOVERY_SEC
	_move.next_move_index = -1
	_move.movement_policy = AttackMoveDefinition.MovementPolicy.CANCEL

	var moves: Array[AttackMoveDefinition] = [_move]
	var weapon := WeaponDefinition.new()
	weapon.id = &"weapon.test.cancel"
	weapon.display_name = "Test"
	weapon.attack_moves = moves

	var floor := StaticBody2D.new()
	floor.name = "Floor"
	floor.collision_layer = CombatLayers.WORLD
	floor.collision_mask = 0
	var floor_shape := CollisionShape2D.new()
	var floor_rect := RectangleShape2D.new()
	floor_rect.size = Vector2(1280.0, 40.0)
	floor_shape.shape = floor_rect
	floor.add_child(floor_shape)
	floor.position = Vector2(640.0, 300.0)
	root.add_child(floor)

	_player = PLAYER_SCENE.instantiate() as PlayerCharacter
	root.add_child(_player)
	await process_frame
	await process_frame
	_player.position = Vector2(200.0, 250.0)
	_attack = _player.get_node("AttackComponent")
	_state = _player.get_node("StateComponent")
	# The scene ships the bare fists, so the test weapon is installed after
	# the player wired its inventory to the attack component.
	_attack.weapon = weapon

	for _index in 20:
		await physics_frame
		_tick()
	_check(_player.is_on_floor(), "the player rests on the floor")
	_check(_attack.get_weapon_definition() == weapon, "the test weapon drives the attack")

	await _test_windup_cancel()
	await _test_recovery_cancel()
	await _test_active_phase_keeps_the_attack()
	await _test_attack_started_while_holding_a_direction()
	await _test_held_direction_cancels_the_recovery()
	await _test_recovery_runs_on_without_a_direction()
	await _test_lock_policy_keeps_the_attack()
	await _test_body_ownership_per_phase()
	await _test_held_direction_ends_the_windup()

	_finish()


## A new movement intent ends an attack in the wind-up.
func _test_windup_cancel() -> void:
	await _reset_attack()
	await _start_attack()
	await _wait_frames(2)
	_check(_attack.phase == AttackComponent.Phase.WINDUP, "the attack entered the wind-up")
	_check(_attack.is_cancellable(), "the wind-up of a CANCEL move can be displaced")
	_check(not _attack.is_locking_movement(), "the CANCEL wind-up leaves the body to the player")
	_press_move()
	await _wait_frames(2)
	_check(
		_attack.phase == AttackComponent.Phase.IDLE,
		"moving during the wind-up cancels the attack"
	)
	_check(
		_state.get_behavior_kind() == BehaviorState.Kind.MOVE,
		"the movement state survives the cancelled attack"
	)
	_release_move()
	await _wait_frames(2)


## A new movement intent ends an attack in the recovery.
func _test_recovery_cancel() -> void:
	await _reset_attack()
	await _start_attack()
	await _wait_frames(1)
	_check(
		await _wait_for_phase(AttackComponent.Phase.RECOVERY),
		"the attack reached the recovery"
	)
	_check(_attack.is_cancellable(), "the recovery of a CANCEL move can be displaced")
	_press_move()
	await _wait_frames(2)
	_check(
		_attack.phase == AttackComponent.Phase.IDLE,
		"moving during the recovery cancels the attack"
	)
	_check(
		_state.get_behavior_kind() == BehaviorState.Kind.MOVE,
		"the movement state survives the cancelled attack"
	)
	_release_move()
	await _wait_frames(2)


## The active phase owns the body, so movement cannot end the attack.
func _test_active_phase_keeps_the_attack() -> void:
	await _reset_attack()
	await _start_attack()
	await _wait_frames(1)
	_check(
		await _wait_for_phase(AttackComponent.Phase.ACTIVE),
		"the attack reached the active phase"
	)
	_check(not _attack.is_cancellable(), "the active phase cannot be displaced")
	var active_x := _player.global_position.x
	_press_move()
	await _wait_frames(3)
	_check(
		_attack.phase == AttackComponent.Phase.ACTIVE,
		"moving during the active phase does not cancel the attack"
	)
	_check(
		_state.get_behavior_kind() == BehaviorState.Kind.ATTACK,
		"the active phase keeps the behaviour state"
	)
	_check(
		absf(_player.global_position.x - active_x) < 1.0,
		"the active phase roots the body even while a direction is held"
	)
	_release_move()
	await _wait_frames(2)


## An attack that starts while the player holds a direction is cancelled at
## once.
##
## The wind-up sits in 准备, and a direction that is held down means the
## player is asking to move, so the attack hands the body back immediately
## instead of running a wind-up the player did not ask for.
func _test_attack_started_while_holding_a_direction() -> void:
	await _reset_attack()
	_press_move()
	await _wait_frames(3)
	_check(
		_state.get_behavior_kind() == BehaviorState.Kind.MOVE,
		"the player walks before the attack"
	)
	await _start_attack()
	await _wait_frames(2)
	_check(
		_attack.phase == AttackComponent.Phase.IDLE,
		"an attack that starts while a direction is held is cancelled at once"
	)
	_check(
		_state.get_behavior_kind() == BehaviorState.Kind.MOVE,
		"the movement state survives the cancelled attack"
	)
	_release_move()
	await _wait_frames(2)


## A direction that is held through the active phase cancels the recovery as
## soon as the recovery begins.
##
## The active phase roots the character, so a held direction cannot become a
## movement request while it runs.  When the recovery starts the player is
## still asking to move, so the attack has to give the body back right away
## instead of keeping it for the whole recovery.
func _test_held_direction_cancels_the_recovery() -> void:
	await _reset_attack()
	await _start_attack()
	_check(
		await _wait_for_phase(AttackComponent.Phase.ACTIVE),
		"the attack reached the active phase"
	)
	# The direction is pressed while the active phase owns the body, so the
	# attack itself survives it.
	_press_move()
	await _wait_frames(3)
	_check(
		_attack.phase == AttackComponent.Phase.ACTIVE,
		"the active phase keeps the attack while a direction is held"
	)
	var frames := 0
	while _attack.phase == AttackComponent.Phase.ACTIVE and frames < 120:
		await physics_frame
		_tick()
		frames += 1
	# The recovery is 准备 as well, so it has to end in the very frame it
	# starts instead of running out its full length.
	var recovery_frames := 0
	while _attack.phase == AttackComponent.Phase.RECOVERY and recovery_frames < 120:
		await physics_frame
		_tick()
		recovery_frames += 1
	_check(
		_attack.phase == AttackComponent.Phase.IDLE,
		"a held direction cancels the recovery as soon as it begins"
	)
	_check(
		recovery_frames <= 1,
		"the recovery did not run its full length"
	)
	_check(
		_state.get_behavior_kind() == BehaviorState.Kind.MOVE,
		"the player is walking again after the cancelled recovery"
	)
	_release_move()
	await _wait_frames(2)


## Without a direction the recovery keeps the body until it ends.
func _test_recovery_runs_on_without_a_direction() -> void:
	await _reset_attack()
	await _start_attack()
	_check(
		await _wait_for_phase(AttackComponent.Phase.RECOVERY),
		"the attack reached the recovery"
	)
	await _wait_frames(4)
	_check(
		_attack.phase == AttackComponent.Phase.RECOVERY,
		"the recovery runs on when no direction is held"
	)


## The LOCK policy keeps the attack in charge of the body.
func _test_lock_policy_keeps_the_attack() -> void:
	await _reset_attack()
	_move.movement_policy = AttackMoveDefinition.MovementPolicy.LOCK
	await _start_attack()
	await _wait_frames(2)
	_check(_attack.phase == AttackComponent.Phase.WINDUP, "the LOCK attack entered the wind-up")
	_check(_attack.is_locking_movement(), "the LOCK policy owns the body")
	_check(not _attack.is_cancellable(), "the LOCK wind-up cannot be displaced")
	_press_move()
	await _wait_frames(3)
	_check(
		_attack.phase == AttackComponent.Phase.WINDUP,
		"moving does not cancel a LOCK attack"
	)
	_move.movement_policy = AttackMoveDefinition.MovementPolicy.CANCEL
	_release_move()
	await _wait_frames(2)


## Which phase owns the body, per policy.
func _test_body_ownership_per_phase() -> void:
	await _reset_attack()
	await _start_attack()
	await _wait_frames(2)
	_check(
		not _attack.is_locking_movement(),
		"the CANCEL wind-up leaves the body to the player"
	)
	_check(
		await _wait_for_phase(AttackComponent.Phase.ACTIVE),
		"the attack reached the active phase"
	)
	_check(_attack.is_locking_movement(), "the active phase owns the body")
	_check(
		await _wait_for_phase(AttackComponent.Phase.RECOVERY),
		"the attack reached the recovery"
	)
	_check(
		not _attack.is_locking_movement(),
		"the CANCEL recovery leaves the body to the player"
	)
	await _reset_attack()


## The body keeps walking after a wind-up that a held direction ended, and
## the wind-up itself never gets to run.
func _test_held_direction_ends_the_windup() -> void:
	await _reset_attack()
	_press_move()
	await _wait_frames(3)
	var start_x := _player.global_position.x
	await _start_attack()
	await _wait_frames(3)
	_check(
		_attack.phase == AttackComponent.Phase.IDLE,
		"a held direction ends the wind-up"
	)
	_check(
		_player.global_position.x > start_x + 1.0,
		"the body keeps walking after the cancelled wind-up"
	)
	_check(
		_state.get_behavior_kind() == BehaviorState.Kind.MOVE,
		"the movement state survives the cancelled wind-up"
	)
	_release_move()
	await _wait_frames(2)
