extends SceneTree

## Checks the feedback of a hit: the damage numbers, the sparks, the screen
## shake and the dissolve of a dead enemy.
##
## The shake strength is weapon data, so the checks follow it from the move
## definition through the hit info into the outcome: a value that stops on
## the way would leave the screen without a shake while the data says there
## is one.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/combat/hit_feedback_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const ENEMY_SCENE: PackedScene = preload("res://scenes/characters/enemies/grunt_enemy.tscn")
const IRON_SWORD: WeaponDefinition = preload("res://data/weapons/iron_sword.tres")
## The tuning layer of the repository, not a test copy of it.
const CONFIG_PATH: String = "res://config/weapons.json"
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
		print("hit feedback tests: %d checks passed after %d frames" % [_checks, _frames])
		quit(0)
		return
	printerr("hit feedback tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _run() -> void:
	await _check_shake_data()
	await _check_feedback()
	await _check_shake()
	await _check_dissolve()
	_finish()


# --- The shake strength is weapon data ---------------------------------------

func _check_shake_data() -> void:
	var sword := load("res://data/weapons/iron_sword.tres") as WeaponDefinition
	_check(sword != null, "the sword data is reachable")
	if sword == null:
		return
	var slash := sword.attack_moves[0] as AttackMoveDefinition
	_check(slash != null, "the sword has a first move")
	_check(
		slash != null and slash.shake_strength > 0.0,
		"a heavy attack carries a shake strength"
	)

	# The move hands the strength to the hit info, so the feedback follows
	# the weapon instead of the other way round.
	var info := slash.build_hit_info(null, &"test", &"player", 1.0, 0.0, false)
	_check(
		is_equal_approx(info.shake_strength, slash.shake_strength),
		"the move hands its shake strength to the hit info"
	)

	# The tuning layer may not contradict the data it overrides.
	var config := WeaponConfig.new()
	config.config_path = CONFIG_PATH
	config.poll_interval_sec = 0.0
	root.add_child(config)
	await process_frame
	_tick()
	var tuned := load("res://data/weapons/iron_sword.tres") as WeaponDefinition
	var tuned_slash := tuned.attack_moves[0] as AttackMoveDefinition
	_check(
		tuned_slash != null and is_equal_approx(
			tuned_slash.shake_strength, slash.shake_strength
		),
		"the tuning layer carries the same shake strength as the data"
	)


# --- A hit produces a number and sparks --------------------------------------

func _check_feedback() -> void:
	var enemy := ENEMY_SCENE.instantiate() as GruntEnemy
	root.add_child(enemy)
	await process_frame
	_tick()

	var feedback := enemy.get_node_or_null("HitFeedback") as HitFeedback
	_check(feedback != null, "the enemy carries the hit feedback")
	if feedback == null:
		return
	_check(
		feedback.hit_component == enemy.hit_component,
		"the feedback listens to the hit component of its own character"
	)

	var info := HitInfo.new()
	info.source = enemy
	info.source_id = &"test.move"
	info.faction = &"player"
	info.base_damage = 2.0
	info.damage_multiplier = 1.0
	info.shake_strength = 1.25
	var outcome := enemy.hit_component.receive_hit(info)
	_check(outcome.landed, "the hit landed")
	_check(outcome.final_damage == 2, "the damage was applied")
	_check(
		is_equal_approx(outcome.shake_strength, 1.25),
		"the shake strength reaches the outcome"
	)

	var numbers := _numbers_of(feedback)
	_check(numbers.size() == 1, "a landed hit spawns a damage number")
	if numbers.size() == 1:
		var number := numbers[0]
		_check(number.top_level, "the number stays where the hit happened")
		_check(
			number.position.y < enemy.global_position.y,
			"the number floats above the hit"
		)
	_check(
		feedback.get_child_count() > numbers.size(),
		"a landed hit spawns sparks as well"
	)

	# A hit that is ignored must not show a number.
	var before := _numbers_of(feedback).size()
	var ignored := HitInfo.new()
	ignored.source = enemy
	ignored.faction = &"enemy"
	ignored.base_damage = 2.0
	var ignored_outcome := enemy.hit_component.receive_hit(ignored)
	_check(not ignored_outcome.landed, "a hit of the own faction is ignored")
	_check(
		_numbers_of(feedback).size() == before,
		"an ignored hit spawns no damage number"
	)


# --- The screen shake --------------------------------------------------------

func _check_shake() -> void:
	var shake := ScreenShake.new()
	# The camera must not take over the view of the test.
	shake.enabled = false
	root.add_child(shake)
	await process_frame
	_tick()

	shake.add_shake(1.5)
	_check(
		is_equal_approx(shake.get_shake_strength(), 1.5),
		"a hit starts the screen shake"
	)
	# A weaker shake never replaces a stronger one.
	shake.add_shake(0.5)
	_check(
		is_equal_approx(shake.get_shake_strength(), 1.5),
		"a weaker shake does not weaken the running one"
	)

	var frames := 0
	while shake.get_shake_strength() > 0.0 and frames < 120:
		await process_frame
		frames += 1
		_tick()
	_check(shake.get_shake_strength() <= 0.0, "the shake dies out")
	_check(shake.offset == Vector2.ZERO, "the camera returns to its place")


# --- A dead enemy fades out --------------------------------------------------

func _check_dissolve() -> void:
	var enemy := ENEMY_SCENE.instantiate() as GruntEnemy
	root.add_child(enemy)
	await process_frame
	_tick()

	enemy.health_component.apply_damage(999)
	await process_frame
	_tick()
	_check(is_instance_valid(enemy), "the body is still there right after the death")
	if not is_instance_valid(enemy):
		return
	_check(enemy.health_component.is_dead(), "the enemy is dead")
	_check(not enemy.attack_component.is_attacking(), "the corpse does not keep attacking")

	var frames := 0
	while is_instance_valid(enemy) and frames < 120:
		await process_frame
		frames += 1
		_tick()
	_check(not is_instance_valid(enemy), "the body is gone after the dissolve")


# --- Helpers -----------------------------------------------------------------

## The damage numbers that the feedback spawned.
func _numbers_of(feedback: Node) -> Array[DamageNumber]:
	var found: Array[DamageNumber] = []
	for child in feedback.get_children():
		if child is DamageNumber:
			found.append(child as DamageNumber)
	return found
