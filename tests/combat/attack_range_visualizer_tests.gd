extends SceneTree

## Headless assertions for the attack range visualizer.
##
## The drawn shape must be the hitbox of the current move, the colour must
## follow the phase of the attack state machine, and the range must disappear
## when the attack ends or is interrupted.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/combat/attack_range_visualizer_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player/player_character.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/characters/enemies/grunt_enemy.tscn")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)


func _run() -> void:
	await _test_phase_colours_follow_the_attack()
	await _test_range_matches_the_hitbox_of_the_move()
	await _test_facing_mirrors_the_range()
	await _test_range_hidden_when_the_attack_ends()
	await _test_range_hidden_when_the_attack_is_interrupted()
	await _test_label_names_the_phase()
	await _test_scene_wiring()

	if _failures == 0:
		print("attack range visualizer tests: %d checks passed" % _checks)
		quit(0)
		return
	printerr("attack range visualizer tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


# --- Fixtures --------------------------------------------------------------

## Builds a character with an attack state machine and a visualizer that
## follows it. The nodes are put into the tree so the components run their
## ready handlers and connect to each other.
func _make_character(move: AttackMoveDefinition) -> Dictionary:
	var character := Node2D.new()
	character.name = "Character"

	var state := StateComponent.new()
	state.name = "StateComponent"
	state.auto_advance = false
	character.add_child(state)

	var moves: Array[AttackMoveDefinition] = [move]
	var weapon := WeaponDefinition.new()
	weapon.id = &"weapon.test"
	weapon.attack_moves = moves

	var attack := AttackComponent.new()
	attack.name = "AttackComponent"
	attack.auto_advance = false
	attack.weapon = weapon
	character.add_child(attack)

	var visualizer := AttackRangeVisualizer.new()
	visualizer.name = "AttackRangeVisualizer"
	character.add_child(visualizer)

	root.add_child(character)
	return {
		"character": character,
		"state": state,
		"attack": attack,
		"visualizer": visualizer,
	}


## The components become ready on the frame after they enter the tree, so the
## tests have to let a frame pass before they can talk to them.
func _settle() -> void:
	await process_frame
	await process_frame


func _make_move() -> AttackMoveDefinition:
	var move := AttackMoveDefinition.new()
	move.id = &"move.test"
	move.windup_sec = 0.10
	move.active_sec = 0.10
	move.recovery_sec = 0.20
	move.hitbox_offset = Vector2(40.0, -9.0)
	move.hitbox_size = Vector2(62.0, 52.0)
	move.next_move_index = -1
	return move


# --- Checks -----------------------------------------------------------------

func _test_phase_colours_follow_the_attack() -> void:
	var move := _make_move()
	var fixture := _make_character(move)
	await _settle()
	var attack: AttackComponent = fixture["attack"]
	var visualizer: AttackRangeVisualizer = fixture["visualizer"]
	var visual: Polygon2D = visualizer.get_range_visual()

	_check(not visual.visible, "the range starts hidden")
	attack.start(1.0)
	_check(visual.visible, "the range is shown during the wind-up")
	_check(
		visual.color.is_equal_approx(visualizer.windup_color),
		"the wind-up is drawn in the wind-up colour"
	)

	attack.advance(move.windup_sec)
	_check(attack.phase == AttackComponent.Phase.ACTIVE, "the attack reaches the active phase")
	_check(
		visual.color.is_equal_approx(visualizer.active_color),
		"the active phase is drawn in the active colour"
	)

	attack.advance(move.active_sec)
	_check(attack.phase == AttackComponent.Phase.RECOVERY, "the attack reaches the recovery phase")
	_check(
		visual.color.is_equal_approx(visualizer.recovery_color),
		"the recovery is drawn in the recovery colour"
	)


func _test_range_matches_the_hitbox_of_the_move() -> void:
	var move := _make_move()
	var fixture := _make_character(move)
	await _settle()
	var attack: AttackComponent = fixture["attack"]
	var visual: Polygon2D = (fixture["visualizer"] as AttackRangeVisualizer).get_range_visual()

	attack.start(1.0)
	var bounds := _polygon_bounds(visual.polygon)
	_check(
		is_equal_approx(bounds.size.x, move.hitbox_size.x),
		"the drawn range is as wide as the hitbox"
	)
	_check(
		is_equal_approx(bounds.size.y, move.hitbox_size.y),
		"the drawn range is as tall as the hitbox"
	)
	_check(
		is_equal_approx(visual.position.x, move.hitbox_offset.x),
		"the range sits at the hitbox offset"
	)
	_check(
		is_equal_approx(visual.position.y, move.hitbox_offset.y),
		"the range sits at the hitbox height"
	)


func _test_facing_mirrors_the_range() -> void:
	var move := _make_move()
	var fixture := _make_character(move)
	await _settle()
	var attack: AttackComponent = fixture["attack"]
	var visual: Polygon2D = (fixture["visualizer"] as AttackRangeVisualizer).get_range_visual()

	attack.start(-1.0)
	_check(
		is_equal_approx(visual.position.x, -move.hitbox_offset.x),
		"a left facing attack mirrors the range to the other side"
	)
	_check(
		is_equal_approx(visual.scale.x, -1.0),
		"a left facing attack mirrors the range shape"
	)


func _test_range_hidden_when_the_attack_ends() -> void:
	var move := _make_move()
	var fixture := _make_character(move)
	await _settle()
	var attack: AttackComponent = fixture["attack"]
	var visual: Polygon2D = (fixture["visualizer"] as AttackRangeVisualizer).get_range_visual()

	attack.start(1.0)
	attack.advance(move.windup_sec)
	attack.advance(move.active_sec)
	attack.advance(move.recovery_sec)
	_check(attack.phase == AttackComponent.Phase.IDLE, "the attack finished")
	_check(not visual.visible, "the range is hidden after the attack finished")


func _test_range_hidden_when_the_attack_is_interrupted() -> void:
	var move := _make_move()
	var fixture := _make_character(move)
	await _settle()
	var attack: AttackComponent = fixture["attack"]
	var state: StateComponent = fixture["state"]
	var visual: Polygon2D = (fixture["visualizer"] as AttackRangeVisualizer).get_range_visual()

	attack.start(1.0)
	_check(visual.visible, "the range is shown while the attack runs")
	state.change(BehaviorState.Kind.HIT)
	_check(attack.phase == AttackComponent.Phase.IDLE, "the attack was interrupted")
	_check(not visual.visible, "the range is hidden when the attack was interrupted")


func _test_label_names_the_phase() -> void:
	var move := _make_move()
	var fixture := _make_character(move)
	await _settle()
	var attack: AttackComponent = fixture["attack"]
	var label: Label = (fixture["visualizer"] as AttackRangeVisualizer).get_state_label()

	_check(label != null, "the visualizer has a state label")
	if label == null:
		return
	attack.start(1.0)
	_check(label.visible, "the state label is shown during the attack")
	_check(label.text.begins_with("前摇"), "the state label names the wind-up")
	attack.advance(move.windup_sec)
	_check(label.text.begins_with("生效"), "the state label names the active phase")
	attack.advance(move.active_sec)
	_check(label.text.begins_with("后摇"), "the state label names the recovery")


## The real scenes must carry the visualizer and it must follow the attack of
## that character.
func _test_scene_wiring() -> void:
	var player := PLAYER_SCENE.instantiate()
	var enemy := ENEMY_SCENE.instantiate()
	root.add_child(player)
	root.add_child(enemy)
	await _settle()

	var player_visualizer: AttackRangeVisualizer = player.get_node_or_null("AttackRangeVisualizer")
	var enemy_visualizer: AttackRangeVisualizer = enemy.get_node_or_null("AttackRangeVisualizer")
	_check(player_visualizer != null, "the player has an attack range visualizer")
	_check(enemy_visualizer != null, "the enemy has an attack range visualizer")
	if player_visualizer == null or enemy_visualizer == null:
		return

	_check(
		player_visualizer.attack_component == player.get_node("AttackComponent"),
		"the player visualizer follows the player attack"
	)
	_check(
		enemy_visualizer.attack_component == enemy.get_node("AttackComponent"),
		"the enemy visualizer follows the enemy attack"
	)

	# The drawn range must be the range of the weapon the character really
	# fights with, not a fixed placeholder shape.
	var attack: AttackComponent = player.get_node("AttackComponent")
	var visual: Polygon2D = player_visualizer.get_range_visual()
	_check(attack.start(1.0), "the player can start an attack")
	var move := attack.get_current_move()
	_check(move != null, "the player attack has a move")
	if move == null:
		return
	var bounds := _polygon_bounds(visual.polygon)
	_check(
		is_equal_approx(bounds.size.x, move.hitbox_size.x),
		"the drawn range is as wide as the weapon hitbox"
	)
	_check(
		is_equal_approx(bounds.size.y, move.hitbox_size.y),
		"the drawn range is as tall as the weapon hitbox"
	)


func _polygon_bounds(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var minimum := points[0]
	var maximum := points[0]
	for point in points:
		minimum.x = minf(minimum.x, point.x)
		minimum.y = minf(minimum.y, point.y)
		maximum.x = maxf(maximum.x, point.x)
		maximum.y = maxf(maximum.y, point.y)
	return Rect2(minimum, maximum - minimum)
