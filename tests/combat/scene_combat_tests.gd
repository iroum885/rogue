extends SceneTree

## Integration check for the scene level combat pipeline.
##
## Instantiates the real player and enemy scenes and verifies that the Area2D
## detection path works: an attack's hitbox finds the other character's
## hurtbox, the hit goes through the shared damage entry point, and the
## behaviour state reacts through the state module.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/combat/scene_combat_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player/player_character.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/characters/enemies/grunt_enemy.tscn")
## Hard frame budget so a broken pipeline fails instead of hanging.
const MAX_FRAMES: int = 600

var _failures: int = 0
var _checks: int = 0
var _frames: int = 0
## Captured by the signal lambdas. GDScript lambdas capture locals by value,
## so the outcome has to live on the script instance to be observable.
var _enemy_outcome: HitOutcome = null
var _player_outcome: HitOutcome = null
## Behaviour state of the player at the moment the hit landed.
var _player_state_at_hit: BehaviorState.Kind = BehaviorState.Kind.IDLE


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
		print("scene combat tests: %d checks passed after %d frames" % [_checks, _frames])
		quit(0)
		return
	printerr("scene combat tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _run() -> void:
	var player := PLAYER_SCENE.instantiate() as PlayerCharacter
	var enemy := ENEMY_SCENE.instantiate() as GruntEnemy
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
	root.add_child(player)
	root.add_child(enemy)

	# Nodes must be inside the tree before their @onready references exist.
	await process_frame
	await process_frame
	_tick()

	player.position = Vector2(200.0, 250.0)
	enemy.position = Vector2(238.0, 250.0)
	enemy.setup(player, 1)
	await process_frame
	_tick()

	var player_hit: HitComponent = player.get_node_or_null("HitComponent")
	var enemy_hit: HitComponent = enemy.get_node_or_null("HitComponent")
	var player_state: StateComponent = player.get_node_or_null("StateComponent")
	var player_health: HealthComponent = player.get_node_or_null("HealthComponent")
	var enemy_health: HealthComponent = enemy.get_node_or_null("HealthComponent")
	var attack: AttackComponent = player.get_node_or_null("AttackComponent")

	_check(player_hit != null, "the player has a hit component")
	_check(enemy_hit != null, "the enemy has a hit component")
	_check(player.get_node_or_null("Hurtbox") is Hurtbox, "the player publishes a hurtbox")
	_check(enemy.get_node_or_null("Hurtbox") is Hurtbox, "the enemy publishes a hurtbox")
	_check(player_state != null, "the player has a state component")
	_check(attack != null, "the player has an attack component")
	if player_hit == null or enemy_hit == null or player_state == null:
		_finish()
		return
	_check(attack.weapon != null, "the player has a weapon")
	_check(
		attack.weapon != null and attack.weapon.get_move_count() == 3,
		"the player weapon has three combo segments"
	)

	# --- Enemy attacks the player through the real Area2D path -------------
	_enemy_outcome = null
	enemy_hit.hit_landed.connect(func(outcome: HitOutcome) -> void:
		_enemy_outcome = outcome
		# The 受击 state expires on its own, so it has to be sampled the
		# moment the hit lands.
		_player_state_at_hit = player_state.get_behavior_kind()
	)
	var player_health_before := player_health.current_health
	var wait_frames := 0
	while _enemy_outcome == null and wait_frames < 300:
		await physics_frame
		_tick()
		wait_frames += 1
		if _frames > MAX_FRAMES:
			_finish()
			return

	_check(_enemy_outcome != null, "the enemy attack reached the player through Area2D")
	if _enemy_outcome != null:
		_check(_enemy_outcome.final_damage > 0, "the hit dealt damage")
		_check(
			_enemy_outcome.attributes != null,
			"the hit returned the player attribute snapshot"
		)
		if _enemy_outcome.attributes != null:
			_check(
				_enemy_outcome.attributes.faction == &"player",
				"the snapshot reports the target faction"
			)
	_check(
		player_health.current_health < player_health_before,
		"the player lost health"
	)
	_check(
		_player_state_at_hit == BehaviorState.Kind.HIT,
		"the player entered the 受击 (HIT) behaviour state"
	)
	_check(
		_enemy_outcome != null and _enemy_outcome.behavior_interrupted,
		"the hit reports that it displaced the target behaviour state"
	)

	# --- Player attacks the enemy through the same path --------------------
	_player_outcome = null
	player_hit.hit_landed.connect(func(outcome: HitOutcome) -> void:
		_player_outcome = outcome
	)
	var enemy_health_before := enemy_health.current_health
	wait_frames = 0
	while _player_outcome == null and wait_frames < 300:
		await physics_frame
		_tick()
		wait_frames += 1
		if attack.phase == AttackComponent.Phase.IDLE:
			attack.request_attack(1.0)
		if _frames > MAX_FRAMES:
			_finish()
			return

	_check(_player_outcome != null, "the player attack reached the enemy through Area2D")
	if _player_outcome != null:
		_check(_player_outcome.final_damage > 0, "the enemy took damage")
		_check(
			_player_outcome.attributes != null
				and _player_outcome.attributes.faction == &"enemy",
			"the snapshot reports the enemy faction"
		)
	_check(
		enemy_health.current_health < enemy_health_before,
		"the enemy lost health"
	)

	_finish()
