extends SceneTree

## Headless assertions for the state module.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/state/state_module_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_test_behavior_priority()
	_test_behavior_change_ignores_priority()
	_test_super_armor_blocks_interrupt()
	_test_super_armor_does_not_block_change()
	_test_hit_stun_is_behavior_duration()
	_test_holy_blocks_filth()
	_test_holy_purges_filth_and_negatives()
	_test_skill_state_queries()
	_test_attribute_stacking()
	_test_attribute_bounds()
	_test_attribute_state_queries()
	_test_bleed_ratio()
	_test_ready_shares_idle_tier()

	if _failures == 0:
		print("state module tests: %d checks passed" % _checks)
		quit(0)
		return
	printerr("state module tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)


func _make_component() -> StateComponent:
	var component := StateComponent.new()
	component.auto_advance = false
	return component


func _test_behavior_priority() -> void:
	var component := _make_component()
	_check(component.get_behavior_kind() == BehaviorState.Kind.IDLE, "starts in IDLE")

	# Same tier interrupts each other.
	_check(component.interrupt(BehaviorState.Kind.MOVE), "MOVE interrupts IDLE")
	_check(component.get_behavior_kind() == BehaviorState.Kind.MOVE, "behaviour is MOVE")
	_check(component.interrupt(BehaviorState.Kind.MOVE), "MOVE interrupts MOVE")

	# Lower priority cannot interrupt a higher one.
	component.change(BehaviorState.Kind.ATTACK)
	_check(not component.interrupt(BehaviorState.Kind.MOVE), "ATTACK cannot be interrupted by MOVE")
	_check(component.get_behavior_kind() == BehaviorState.Kind.ATTACK, "behaviour stays ATTACK")

	# Higher priority interrupts freely.
	_check(component.interrupt(BehaviorState.Kind.HIT), "HIT interrupts ATTACK")
	_check(component.interrupt(BehaviorState.Kind.KNOCKDOWN), "KNOCKDOWN interrupts HIT")

	# 倒地 and 击飞 are two distinct states on the same tier.
	_check(component.interrupt(BehaviorState.Kind.LAUNCH), "LAUNCH interrupts KNOCKDOWN")
	_check(component.get_behavior_kind() == BehaviorState.Kind.LAUNCH, "behaviour is LAUNCH")
	_check(component.interrupt(BehaviorState.Kind.KNOCKDOWN), "KNOCKDOWN interrupts LAUNCH")
	_check(component.get_behavior_kind() == BehaviorState.Kind.KNOCKDOWN, "behaviour is KNOCKDOWN")

	# The tier order itself.
	_check(
		BehaviorState.new(BehaviorState.Kind.KNOCKDOWN).get_priority()
		== BehaviorState.new(BehaviorState.Kind.LAUNCH).get_priority(),
		"KNOCKDOWN and LAUNCH share a priority tier"
	)
	_check(
		BehaviorState.new(BehaviorState.Kind.KNOCKDOWN).get_priority()
		> BehaviorState.new(BehaviorState.Kind.HIT).get_priority(),
		"KNOCKDOWN outranks HIT"
	)
	_check(
		BehaviorState.new(BehaviorState.Kind.HIT).get_priority()
		> BehaviorState.new(BehaviorState.Kind.ATTACK).get_priority(),
		"HIT outranks ATTACK"
	)
	_check(
		BehaviorState.new(BehaviorState.Kind.ATTACK).get_priority()
		> BehaviorState.new(BehaviorState.Kind.JUMP).get_priority(),
		"ATTACK outranks JUMP"
	)
	_check(
		BehaviorState.new(BehaviorState.Kind.JUMP).get_priority()
		> BehaviorState.new(BehaviorState.Kind.MOVE).get_priority(),
		"JUMP outranks MOVE"
	)
	_check(
		BehaviorState.new(BehaviorState.Kind.MOVE).get_priority()
		> BehaviorState.new(BehaviorState.Kind.IDLE).get_priority(),
		"MOVE outranks IDLE"
	)
	component.free()


func _test_behavior_change_ignores_priority() -> void:
	var component := _make_component()
	component.change(BehaviorState.Kind.KNOCKDOWN)
	component.change(BehaviorState.Kind.IDLE)
	_check(component.get_behavior_kind() == BehaviorState.Kind.IDLE, "change downgrades freely")
	component.change(BehaviorState.Kind.HIT)
	component.change(BehaviorState.Kind.LAUNCH)
	_check(component.get_behavior_kind() == BehaviorState.Kind.LAUNCH, "change upgrades freely")
	component.free()


func _test_super_armor_blocks_interrupt() -> void:
	var component := _make_component()
	component.change(BehaviorState.Kind.ATTACK)
	_check(component.apply_skill(SkillState.Kind.SUPER_ARMOR), "super armor applies")
	_check(component.is_interrupt_immune(), "holder is interrupt immune")
	_check(not component.interrupt(BehaviorState.Kind.HIT), "super armor refuses HIT")
	_check(component.get_behavior_kind() == BehaviorState.Kind.ATTACK, "behaviour unchanged after refused interrupt")
	_check(not component.interrupt(BehaviorState.Kind.KNOCKDOWN), "super armor refuses KNOCKDOWN")
	component.free()


func _test_super_armor_does_not_block_change() -> void:
	var component := _make_component()
	component.apply_skill(SkillState.Kind.SUPER_ARMOR)
	component.change(BehaviorState.Kind.IDLE)
	_check(component.get_behavior_kind() == BehaviorState.Kind.IDLE, "change still applies under super armor")
	component.free()


func _test_hit_stun_is_behavior_duration() -> void:
	var component := _make_component()
	component.change(BehaviorState.Kind.IDLE)
	_check(component.interrupt(BehaviorState.Kind.HIT, 0.5), "HIT interrupts IDLE")
	var behavior := component.get_behavior_state()
	_check(behavior.has_timeout(), "HIT carries a duration")
	_check(is_equal_approx(behavior.remaining(), 0.5), "HIT duration is the base stun")

	component.advance(0.25)
	_check(is_equal_approx(component.get_behavior_state().remaining(), 0.25), "HIT timer counts down")
	component.advance(0.30)
	_check(component.get_behavior_kind() == BehaviorState.Kind.IDLE, "HIT expiry returns to default")

	# 击中僵直 scales the stun duration.
	component.increase_attribute(AttributeState.Kind.HIT_STUN, 0.5)
	component.interrupt(BehaviorState.Kind.HIT, 0.4)
	_check(
		is_equal_approx(component.get_behavior_state().remaining(), 0.6),
		"hit stun attribute scales the HIT duration"
	)
	component.free()


func _test_holy_blocks_filth() -> void:
	var component := _make_component()
	_check(component.apply_skill(SkillState.Kind.HOLY), "holy applies")
	_check(not component.apply_skill(SkillState.Kind.FILTH), "holy refuses filth")
	_check(not component.has_skill_state(SkillState.Kind.FILTH), "filth was not added")
	_check(component.has_skill_state(SkillState.Kind.HOLY), "holy is still held")
	component.free()


func _test_holy_purges_filth_and_negatives() -> void:
	var component := _make_component()
	_check(component.apply_skill(SkillState.Kind.FILTH), "filth applies without holy")
	_check(component.apply_skill(SkillState.Kind.BLEED, 0.0, 0.05), "bleed applies without holy")
	_check(component.apply_skill(SkillState.Kind.HOLY), "holy applies over filth")
	_check(not component.has_skill_state(SkillState.Kind.FILTH), "holy removed filth")
	_check(not component.has_skill_state(SkillState.Kind.BLEED), "holy removed bleed")
	_check(component.has_skill_state(SkillState.Kind.HOLY), "holy is held")

	# Holy also blocks other negative states.
	_check(not component.apply_skill(SkillState.Kind.BLEED), "holy refuses bleed")
	component.free()


func _test_skill_state_queries() -> void:
	var component := _make_component()
	component.apply_skill(SkillState.Kind.SUPER_ARMOR)
	component.apply_skill(SkillState.Kind.HOLY)
	var states := component.get_skill_states()
	_check(states.size() == 2, "two skill states are held")
	_check(component.get_skill_state(SkillState.Kind.HOLY) != null, "HOLY is queryable")
	_check(component.remove_skill(SkillState.Kind.HOLY), "HOLY can be removed")
	_check(component.get_skill_states().size() == 1, "one skill state remains")
	_check(not component.remove_skill(SkillState.Kind.HOLY), "removing an absent skill state fails")
	component.free()


func _test_attribute_stacking() -> void:
	var component := _make_component()
	component.increase_attribute(AttributeState.Kind.ATTACK, 0.2)
	component.increase_attribute(AttributeState.Kind.ATTACK, 0.3)
	component.decrease_attribute(AttributeState.Kind.ATTACK, 0.1)
	_check(component.get_attribute_states().size() == 1, "one attribute state per kind is owned")
	_check(
		is_equal_approx(component.get_attribute_percent(AttributeState.Kind.ATTACK), 0.4),
		"stacked attack percent sums to 0.4"
	)
	_check(
		is_equal_approx(component.get_attribute_multiplier(AttributeState.Kind.ATTACK), 1.4),
		"attack multiplier is 1.4"
	)
	_check(
		is_equal_approx(component.get_attribute_percent(AttributeState.Kind.DEFENSE), 0.0),
		"other attribute kinds are unaffected"
	)
	component.free()


func _test_attribute_bounds() -> void:
	var component := _make_component()
	component.increase_attribute(AttributeState.Kind.MOVE_SPEED, 0.5)
	component.decrease_attribute(AttributeState.Kind.MOVE_SPEED, 2.0)
	_check(
		is_equal_approx(component.get_attribute_percent(AttributeState.Kind.MOVE_SPEED), -1.5),
		"attribute percent is not clamped"
	)
	component.free()


func _test_attribute_state_queries() -> void:
	var component := _make_component()
	_check(component.get_attribute_states().is_empty(), "no attribute state is owned initially")
	component.increase_attribute(AttributeState.Kind.LIFESTEAL, 0.15)
	component.increase_attribute(AttributeState.Kind.DEFENSE, 0.25)
	_check(component.get_attribute_states().size() == 2, "two attribute kinds are owned")
	_check(component.get_attribute_state(AttributeState.Kind.LIFESTEAL) != null, "LIFESTEAL is queryable")
	_check(
		component.remove_attribute_state(component.get_attribute_state(AttributeState.Kind.LIFESTEAL)),
		"an attribute state can be removed"
	)
	_check(component.get_attribute_states().size() == 1, "one attribute kind remains")
	_check(
		is_equal_approx(component.get_attribute_percent(AttributeState.Kind.LIFESTEAL), 0.0),
		"removed attribute percent reads zero"
	)
	component.free()


func _test_bleed_ratio() -> void:
	var component := _make_component()
	component.apply_skill(SkillState.Kind.BLEED, 0.0, 0.1)
	_check(is_equal_approx(component.advance(1.0), 0.1), "bleed drains 10 percent per second")
	_check(is_equal_approx(component.take_bleed_ratio(), 0.1), "bleed ratio is queued")
	_check(is_equal_approx(component.take_bleed_ratio(), 0.0), "bleed queue drains once")
	component.free()


func _test_ready_shares_idle_tier() -> void:
	var component := _make_component()

	# 准备 (READY) sits on the 待机 tier, so it never outranks a normal
	# behaviour request and can always be displaced.
	_check(
		BehaviorState.new(BehaviorState.Kind.READY).get_priority()
		== BehaviorState.new(BehaviorState.Kind.IDLE).get_priority(),
		"READY shares the IDLE priority tier"
	)
	_check(
		BehaviorState.new(BehaviorState.Kind.READY).get_priority()
		< BehaviorState.new(BehaviorState.Kind.MOVE).get_priority(),
		"READY is outranked by MOVE"
	)

	# Same tier means READY and IDLE interrupt each other.
	component.change(BehaviorState.Kind.READY)
	_check(component.get_behavior_kind() == BehaviorState.Kind.READY, "behaviour is READY")
	_check(component.interrupt(BehaviorState.Kind.MOVE), "MOVE interrupts READY")
	_check(component.get_behavior_kind() == BehaviorState.Kind.MOVE, "behaviour is MOVE")

	# An attack in wind-up or recovery drops to READY and can therefore be
	# interrupted, while the active phase keeps the ATTACK tier.
	component.change(BehaviorState.Kind.ATTACK)
	_check(not component.interrupt(BehaviorState.Kind.MOVE), "ATTACK cannot be interrupted by MOVE")
	component.change(BehaviorState.Kind.READY)
	_check(component.interrupt(BehaviorState.Kind.MOVE), "READY can be interrupted by MOVE")
	component.free()
