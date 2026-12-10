extends SceneTree

## Headless assertions for the combat pipeline: attack state machine, hit
## component, attribute snapshot and combo chaining.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/combat/combat_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_test_attack_phase_writes_behaviour_state()
	_test_attack_interrupted_by_hit()
	_test_attack_interrupted_keeps_hit_state()
	_test_attack_cancel_policy_locks_movement()
	_test_attack_cancel_policy_allows_movement()
	_test_super_armor_keeps_attack_alive()
	_test_attack_cannot_start_while_hit()
	_test_cancel_does_not_overwrite_foreign_state()
	_test_combo_advances_on_buffered_input()
	_test_combo_ends_after_last_move()
	_test_combo_buffer_expires()
	_test_hitbox_opens_only_during_active()
	_test_hit_resolves_once_per_target()
	_test_multi_hit_repeats()
	_test_multi_target_outcomes()
	_test_hit_ignored_for_invulnerable_and_same_faction()
	_test_hit_ignored_for_dead_target()
	_test_holy_target_refuses_negative_effect()
	_test_snapshot_is_frozen()
	_test_lifesteal_heals_attacker()
	_test_weapon_definitions_load()

	if _failures == 0:
		print("combat tests: %d checks passed" % _checks)
		quit(0)
		return
	printerr("combat tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)


# --- Fixtures --------------------------------------------------------------

## Builds a character with the full component set, without touching the
## scene tree so the tests stay fast and deterministic.
func _make_character(faction: StringName, max_health: int = 10) -> Node2D:
	var root := Node2D.new()
	root.name = "Character"

	var state := StateComponent.new()
	state.name = "StateComponent"
	state.auto_advance = false
	root.add_child(state)

	var definition := CharacterDefinition.new()
	definition.id = &"character.test"
	definition.faction = faction
	definition.max_health = max_health
	definition.attack_power = 1.0
	definition.crit_chance = 0.0
	definition.crit_damage = 1.5

	var attributes := AttributesComponent.new()
	attributes.name = "AttributesComponent"
	attributes.definition = definition
	attributes.state_component = state
	root.add_child(attributes)

	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.attributes = attributes
	health.max_health_override = max_health
	health.current_health = max_health
	root.add_child(health)

	var hit := HitComponent.new()
	hit.name = "HitComponent"
	hit.faction = faction
	hit.state_component = state
	hit.attributes = attributes
	hit.health = health
	root.add_child(hit)

	return root


func _make_move(
	move_id: StringName,
	windup: float,
	active: float,
	recovery: float,
	next_index: int = -1,
	policy: int = AttackMoveDefinition.MovementPolicy.LOCK
) -> AttackMoveDefinition:
	var move := AttackMoveDefinition.new()
	move.id = move_id
	move.windup_sec = windup
	move.active_sec = active
	move.recovery_sec = recovery
	move.next_move_index = next_index
	move.movement_policy = policy
	move.base_damage = 2.0
	move.damage_multiplier = 1.0
	move.hit_stun_sec = 0.2
	move.forced_behavior = BehaviorState.Kind.HIT
	return move


func _make_weapon(moves: Array[AttackMoveDefinition]) -> WeaponDefinition:
	var weapon := WeaponDefinition.new()
	weapon.id = &"weapon.test"
	weapon.attack_moves = moves
	return weapon


func _make_attacker(
	weapon: WeaponDefinition, faction: StringName = &"player"
) -> Dictionary:
	var root := _make_character(faction)
	var attack := AttackComponent.new()
	attack.name = "AttackComponent"
	attack.weapon = weapon
	attack.auto_advance = false
	attack.state_component = root.get_node("StateComponent")
	attack.hit_component = root.get_node("HitComponent")
	attack.attributes = root.get_node("AttributesComponent")
	attack.health = root.get_node("HealthComponent")
	root.add_child(attack)
	return {
		"root": root,
		"attack": attack,
		"state": root.get_node("StateComponent"),
		"attributes": root.get_node("AttributesComponent"),
		"health": root.get_node("HealthComponent"),
		"hit": root.get_node("HitComponent"),
	}


func _free_character(character: Dictionary) -> void:
	var root: Node2D = character["root"]
	root.free()


# --- Attack state machine --------------------------------------------------

func _test_attack_phase_writes_behaviour_state() -> void:
	var move := _make_move(&"move.test", 0.1, 0.1, 0.1)
	var attacker := _make_attacker(_make_weapon([move]))
	var attack: AttackComponent = attacker["attack"]
	var state: StateComponent = attacker["state"]

	_check(attack.phase == AttackComponent.Phase.IDLE, "attack starts idle")
	_check(attack.start(1.0), "attack starts")
	_check(attack.phase == AttackComponent.Phase.WINDUP, "attack enters wind-up")
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.READY,
		"wind-up writes 准备 (READY)"
	)

	attack.advance(0.1)
	_check(attack.phase == AttackComponent.Phase.ACTIVE, "attack enters active phase")
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.ATTACK,
		"active phase writes 攻击 (ATTACK)"
	)

	attack.advance(0.1)
	_check(attack.phase == AttackComponent.Phase.RECOVERY, "attack enters recovery")
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.READY,
		"recovery writes 准备 (READY) again"
	)

	attack.advance(0.1)
	_check(attack.phase == AttackComponent.Phase.IDLE, "attack returns to idle")
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.IDLE,
		"finishing the attack writes 待机 (IDLE)"
	)
	_free_character(attacker)


func _test_attack_interrupted_by_hit() -> void:
	var move := _make_move(&"move.test", 0.1, 0.5, 0.1)
	var attacker := _make_attacker(_make_weapon([move]))
	var attack: AttackComponent = attacker["attack"]
	var state: StateComponent = attacker["state"]

	var interrupted_kinds: Array[BehaviorState.Kind] = []
	attack.attack_interrupted.connect(func(kind: BehaviorState.Kind) -> void:
		interrupted_kinds.append(kind)
	)

	attack.start(1.0)
	attack.advance(0.1)
	_check(attack.phase == AttackComponent.Phase.ACTIVE, "attack is active")
	_check(state.interrupt(BehaviorState.Kind.HIT, 0.2), "hit interrupts the attack")
	_check(attack.phase == AttackComponent.Phase.IDLE, "interrupted attack exits")
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.HIT,
		"interrupted attack does not overwrite the hit state"
	)
	_check(interrupted_kinds.size() == 1, "interrupt signal is emitted once")
	_check(
		interrupted_kinds[0] == BehaviorState.Kind.HIT,
		"interrupt signal reports the hit kind"
	)
	_free_character(attacker)


func _test_attack_interrupted_keeps_hit_state() -> void:
	var move := _make_move(&"move.test", 0.1, 0.5, 0.1)
	var attacker := _make_attacker(_make_weapon([move]))
	var attack: AttackComponent = attacker["attack"]
	var state: StateComponent = attacker["state"]

	attack.start(1.0)
	attack.advance(0.1)
	state.interrupt(BehaviorState.Kind.KNOCKDOWN, 0.5)
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.KNOCKDOWN,
		"knockdown survives the interrupted attack"
	)
	_check(attack.phase == AttackComponent.Phase.IDLE, "attack exits on knockdown")
	_free_character(attacker)


func _test_attack_cancel_policy_locks_movement() -> void:
	var move := _make_move(&"move.test", 0.2, 0.1, 0.1, -1, AttackMoveDefinition.MovementPolicy.LOCK)
	var attacker := _make_attacker(_make_weapon([move]))
	var attack: AttackComponent = attacker["attack"]

	attack.start(1.0)
	_check(attack.is_locking_movement(), "LOCK policy locks movement")
	attack.advance(0.2)
	attack.advance(0.1)
	attack.advance(0.1)
	_check(attack.phase == AttackComponent.Phase.IDLE, "the attack finished")
	_check(not attack.is_locking_movement(), "movement unlocks after the attack")
	_free_character(attacker)


func _test_attack_cancel_policy_allows_movement() -> void:
	var move := _make_move(&"move.test", 0.2, 0.1, 0.1, -1, AttackMoveDefinition.MovementPolicy.CANCEL)
	var attacker := _make_attacker(_make_weapon([move]))
	var attack: AttackComponent = attacker["attack"]
	var state: StateComponent = attacker["state"]

	attack.start(1.0)
	_check(not attack.is_locking_movement(), "CANCEL policy does not lock movement")
	# The character controller issues the move request; 移动 outranks 准备.
	state.interrupt(BehaviorState.Kind.MOVE)
	_check(attack.phase == AttackComponent.Phase.IDLE, "movement cancels the attack")
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.MOVE,
		"the movement state survives the cancelled attack"
	)
	_free_character(attacker)


func _test_super_armor_keeps_attack_alive() -> void:
	var move := _make_move(&"move.test", 0.1, 0.4, 0.1)
	var attacker := _make_attacker(_make_weapon([move]))
	var attack: AttackComponent = attacker["attack"]
	var state: StateComponent = attacker["state"]

	state.apply_skill(SkillState.Kind.SUPER_ARMOR)
	attack.start(1.0)
	attack.advance(0.1)
	_check(attack.phase == AttackComponent.Phase.ACTIVE, "attack is active")
	_check(not state.interrupt(BehaviorState.Kind.HIT, 0.2), "super armor refuses the hit")
	_check(
		attack.phase == AttackComponent.Phase.ACTIVE,
		"the attack continues under super armor"
	)
	_free_character(attacker)


func _test_attack_cannot_start_while_hit() -> void:
	var move := _make_move(&"move.test", 0.1, 0.1, 0.1)
	var attacker := _make_attacker(_make_weapon([move]))
	var attack: AttackComponent = attacker["attack"]
	var state: StateComponent = attacker["state"]

	state.interrupt(BehaviorState.Kind.HIT, 0.5)
	_check(not attack.can_start(), "an attack cannot start while hit")
	_check(not attack.start(1.0), "start is refused while hit")
	_free_character(attacker)


func _test_cancel_does_not_overwrite_foreign_state() -> void:
	var move := _make_move(&"move.test", 0.1, 0.4, 0.1)
	var attacker := _make_attacker(_make_weapon([move]))
	var attack: AttackComponent = attacker["attack"]
	var state: StateComponent = attacker["state"]

	attack.start(1.0)
	attack.advance(0.1)
	_check(attack.phase == AttackComponent.Phase.ACTIVE, "attack is active")
	# An external system claims the body, then the attack is cancelled.
	state.change(BehaviorState.Kind.HIT)
	attack.cancel()
	_check(attack.phase == AttackComponent.Phase.IDLE, "the cancelled attack exits")
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.HIT,
		"cancelling does not overwrite a foreign behaviour state"
	)
	_free_character(attacker)


func _test_combo_advances_on_buffered_input() -> void:
	var first := _make_move(&"move.first", 0.1, 0.1, 0.2, 1)
	var second := _make_move(&"move.second", 0.1, 0.1, 0.2, -1)
	var attacker := _make_attacker(_make_weapon([first, second]))
	var attack: AttackComponent = attacker["attack"]
	var state: StateComponent = attacker["state"]

	var started_ids: Array[StringName] = []
	attack.attack_started.connect(func(move: AttackMoveDefinition, _index: int) -> void:
		started_ids.append(move.id)
	)

	attack.start(1.0)
	attack.advance(0.1)
	attack.advance(0.1)
	_check(attack.phase == AttackComponent.Phase.RECOVERY, "attack is in recovery")
	# Pressing again during the recovery phase chains into the next move.
	attack.request_attack(1.0)
	attack.advance(0.0)
	_check(attack.phase == AttackComponent.Phase.WINDUP, "the combo chains into wind-up")
	_check(started_ids.size() == 2, "a second move started")
	_check(started_ids[1] == &"move.second", "the next move is the second one")
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.READY,
		"the chained move writes 准备 (READY)"
	)
	_free_character(attacker)


func _test_combo_ends_after_last_move() -> void:
	var only := _make_move(&"move.only", 0.1, 0.1, 0.1, -1)
	var attacker := _make_attacker(_make_weapon([only]))
	var attack: AttackComponent = attacker["attack"]
	var state: StateComponent = attacker["state"]

	attack.start(1.0)
	attack.advance(0.1)
	attack.advance(0.1)
	attack.advance(0.1)
	_check(attack.phase == AttackComponent.Phase.IDLE, "the combo ends after the last move")
	_check(
		state.get_behavior_kind() == BehaviorState.Kind.IDLE,
		"the finished combo writes 待机 (IDLE)"
	)
	_free_character(attacker)


func _test_combo_buffer_expires() -> void:
	var first := _make_move(&"move.first", 0.1, 0.1, 0.2, 1)
	var second := _make_move(&"move.second", 0.1, 0.1, 0.1, -1)
	var attacker := _make_attacker(_make_weapon([first, second]))
	var attack: AttackComponent = attacker["attack"]
	attack.input_buffer_sec = 0.05

	attack.start(1.0)
	attack.advance(0.1)
	attack.advance(0.1)
	# The press happens too early to still be valid when the combo is checked.
	attack.request_attack(1.0)
	attack.advance(0.06)
	attack.advance(0.2)
	_check(attack.phase == AttackComponent.Phase.IDLE, "an expired buffer does not chain")
	_free_character(attacker)


func _test_hitbox_opens_only_during_active() -> void:
	var move := _make_move(&"move.test", 0.1, 0.2, 0.1)
	var attacker := _make_attacker(_make_weapon([move]))
	var attack: AttackComponent = attacker["attack"]
	var hit: HitComponent = attacker["hit"]

	attack.start(1.0)
	_check(not hit.is_hitbox_open(), "the hitbox is closed during wind-up")
	attack.advance(0.1)
	_check(hit.is_hitbox_open(), "the hitbox opens during the active phase")
	attack.advance(0.2)
	_check(not hit.is_hitbox_open(), "the hitbox closes again in recovery")
	_free_character(attacker)


# --- Hit resolution --------------------------------------------------------

func _test_hit_resolves_once_per_target() -> void:
	var move := _make_move(&"move.test", 0.0, 0.2, 0.0)
	var attacker := _make_attacker(_make_weapon([move]))
	var target := _make_character(&"enemy")
	var attack: AttackComponent = attacker["attack"]
	var hit: HitComponent = attacker["hit"]
	var target_hit: HitComponent = target.get_node("HitComponent")

	attack.start(1.0)
	_check(hit.is_hitbox_open(), "the hitbox is open")
	_check(hit.resolve_hit(target_hit), "the first hit resolves")
	_check(not hit.resolve_hit(target_hit), "the same target is only hit once")
	_check(
		target_hit.health.current_health == 8,
		"the target only lost health once"
	)
	_free_character(attacker)
	target.free()


func _test_multi_hit_repeats() -> void:
	var move := _make_move(&"move.test", 0.0, 0.3, 0.0)
	move.hit_interval_sec = 0.1
	var attacker := _make_attacker(_make_weapon([move]))
	var target := _make_character(&"enemy")
	var attack: AttackComponent = attacker["attack"]
	var hit: HitComponent = attacker["hit"]
	var target_hit: HitComponent = target.get_node("HitComponent")

	attack.start(1.0)
	hit.resolve_hit(target_hit)
	_check(
		target_hit.health.current_health == 8,
		"the first segment of a multi-hit move lands"
	)
	attack.advance(0.1)
	_check(hit.resolve_hit(target_hit), "the multi-hit move can hit again")
	_check(
		target_hit.health.current_health == 6,
		"the multi-hit move lands twice"
	)
	_free_character(attacker)
	target.free()


func _test_multi_target_outcomes() -> void:
	var move := _make_move(&"move.test", 0.0, 0.2, 0.0)
	var attacker := _make_attacker(_make_weapon([move]))
	var first := _make_character(&"enemy")
	var second := _make_character(&"enemy")
	var attack: AttackComponent = attacker["attack"]
	var hit: HitComponent = attacker["hit"]
	var first_hit: HitComponent = first.get_node("HitComponent")
	var second_hit: HitComponent = second.get_node("HitComponent")

	var outcomes: Array[HitOutcome] = []
	hit.hit_landed.connect(func(outcome: HitOutcome) -> void:
		outcomes.append(outcome)
	)

	attack.start(1.0)
	hit.resolve_hit(first_hit)
	hit.resolve_hit(second_hit)
	_check(outcomes.size() == 2, "each target produces its own outcome")
	_check(
		outcomes[0].attributes != outcomes[1].attributes,
		"each target gets its own attribute snapshot"
	)
	_check(
		first_hit.health.current_health == 8 and second_hit.health.current_health == 8,
		"both targets took damage"
	)
	_free_character(attacker)
	first.free()
	second.free()


func _test_hit_ignored_for_invulnerable_and_same_faction() -> void:
	var move := _make_move(&"move.test", 0.0, 0.2, 0.0)
	var attacker := _make_attacker(_make_weapon([move]))
	var target := _make_character(&"enemy")
	var attack: AttackComponent = attacker["attack"]
	var hit: HitComponent = attacker["hit"]
	var target_hit: HitComponent = target.get_node("HitComponent")
	var target_health: HealthComponent = target.get_node("HealthComponent")

	attack.start(1.0)
	target_health.grant_invulnerability(1.0)
	_check(not hit.resolve_hit(target_hit), "an invulnerable target is not hit")
	_check(target_health.current_health == 10, "an invulnerable target keeps its health")

	target_health.grant_invulnerability(0.0)
	var friendly := _make_character(&"player")
	var friendly_hit: HitComponent = friendly.get_node("HitComponent")
	_check(not hit.resolve_hit(friendly_hit), "a friendly target is not hit")
	_free_character(attacker)
	target.free()
	friendly.free()


func _test_hit_ignored_for_dead_target() -> void:
	var move := _make_move(&"move.test", 0.0, 0.2, 0.0)
	var attacker := _make_attacker(_make_weapon([move]))
	var target := _make_character(&"enemy")
	var attack: AttackComponent = attacker["attack"]
	var hit: HitComponent = attacker["hit"]
	var target_hit: HitComponent = target.get_node("HitComponent")
	var target_health: HealthComponent = target.get_node("HealthComponent")

	attack.start(1.0)
	target_health.apply_damage(100)
	_check(not hit.resolve_hit(target_hit), "a dead target is not hit")
	_free_character(attacker)
	target.free()


func _test_holy_target_refuses_negative_effect() -> void:
	var move := _make_move(&"move.test", 0.0, 0.2, 0.0)
	var bleed := HitEffect.new(SkillState.Kind.BLEED, 0.0, 0.05)
	move.effects = [bleed]
	var attacker := _make_attacker(_make_weapon([move]))
	var target := _make_character(&"enemy")
	var attack: AttackComponent = attacker["attack"]
	var hit: HitComponent = attacker["hit"]
	var target_hit: HitComponent = target.get_node("HitComponent")
	var target_health: HealthComponent = target.get_node("HealthComponent")
	var target_state: StateComponent = target.get_node("StateComponent")

	target_state.apply_skill(SkillState.Kind.HOLY)
	attack.start(1.0)
	var outcome := target_hit.receive_hit(
		move.build_hit_info(null, move.id, &"player", 1.0, 0.0)
	)
	_check(outcome.final_damage == 2, "the damage still lands on a holy target")
	_check(
		not outcome.was_effect_applied(SkillState.Kind.BLEED),
		"the holy target refuses the negative effect"
	)
	_check(
		not target_state.has_skill_state(SkillState.Kind.BLEED),
		"no bleed state was added"
	)
	_check(target_health.current_health == 8, "the holy target lost health")
	_free_character(attacker)
	target.free()


func _test_snapshot_is_frozen() -> void:
	var move := _make_move(&"move.test", 0.0, 0.2, 0.0)
	var attacker := _make_attacker(_make_weapon([move]))
	var target := _make_character(&"enemy")
	var attack: AttackComponent = attacker["attack"]
	var hit: HitComponent = attacker["hit"]
	var target_hit: HitComponent = target.get_node("HitComponent")
	var target_state: StateComponent = target.get_node("StateComponent")

	attack.start(1.0)
	var outcome := target_hit.receive_hit(
		move.build_hit_info(null, move.id, &"player", 1.0, 0.0)
	)
	var snapshot := outcome.attributes
	_check(snapshot != null, "the outcome carries an attribute snapshot")
	_check(snapshot.behavior_kind == BehaviorState.Kind.IDLE, "the snapshot records the state")
	# Changing the target afterwards must not change the frozen snapshot.
	target_state.change(BehaviorState.Kind.MOVE)
	target_state.increase_attribute(AttributeState.Kind.ATTACK, 0.5)
	_check(
		snapshot.behavior_kind == BehaviorState.Kind.IDLE,
		"the snapshot keeps the state from the moment of the hit"
	)
	_check(
		is_equal_approx(snapshot.attribute_percents.get(AttributeState.Kind.ATTACK, 0.0), 0.0),
		"the snapshot keeps the attribute percentages from the moment of the hit"
	)
	_free_character(attacker)
	target.free()


func _test_lifesteal_heals_attacker() -> void:
	var move := _make_move(&"move.test", 0.0, 0.2, 0.0)
	var attacker := _make_attacker(_make_weapon([move]))
	var target := _make_character(&"enemy")
	var attack: AttackComponent = attacker["attack"]
	var hit: HitComponent = attacker["hit"]
	var attacker_health: HealthComponent = attacker["health"]
	var target_hit: HitComponent = target.get_node("HitComponent")

	attacker_health.apply_damage(5)
	_check(attacker_health.current_health == 5, "the attacker starts wounded")
	attack.start(1.0)
	var info := move.build_hit_info(null, move.id, &"player", 1.0, 0.5)
	hit.open_hitbox(info, 0)
	hit.resolve_hit(target_hit)
	_check(
		attacker_health.current_health == 6,
		"lifesteal returns half of the dealt damage"
	)
	_free_character(attacker)
	target.free()


func _test_weapon_definitions_load() -> void:
	var sword: WeaponDefinition = load("res://data/weapons/iron_sword.tres")
	_check(sword != null, "the iron sword definition loads")
	if sword == null:
		return
	_check(sword.get_move_count() == 3, "the iron sword has three segments")
	_check(
		sword.get_next_index(0) == 1 and sword.get_next_index(1) == 2,
		"the iron sword chains in order"
	)
	_check(sword.get_next_index(2) == -1, "the last segment ends the combo")

	var claw: WeaponDefinition = load("res://data/weapons/grunt_claw.tres")
	_check(claw != null, "the grunt claw definition loads")
	if claw != null:
		_check(claw.get_move_count() == 1, "the claw has one segment")

	var player: CharacterDefinition = load("res://data/characters/player.tres")
	_check(player != null, "the player definition loads")
	if player != null:
		_check(player.max_health == 8, "the player has eight health")
		_check(player.faction == &"player", "the player is on the player faction")
