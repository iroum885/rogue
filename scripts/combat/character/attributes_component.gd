class_name AttributesComponent
extends Node

## Owns the final attribute values of one character.
##
## Three sources are merged here:
## - the static CharacterDefinition baseline,
## - equipment/affix modifiers registered through add_modifier(),
## - the percentage states held by the StateComponent.
##
## Percentages are signed and never clamped, matching the state module rules.
## Flat bonuses are kept separately so an affix can add a flat amount without
## inventing a percentage kind for every stat.
##
## The 防御 -> damage reduction curve is a prototype assumption:
##   damage_taken = 1 / (1 + defense)
## so +25% defense means 20% less damage taken and -50% defense means double
## damage taken. The curve is isolated in one method so the owner can approve a
## different formula later without touching the hit pipeline.

signal attributes_changed

@export var definition: CharacterDefinition
@export var state_component: StateComponent

## source_id -> {AttributeState.Kind: percent}
var _modifiers: Dictionary = {}
## source_id -> {stat name: flat value}
var _flat_modifiers: Dictionary = {}
var _state_connected: bool = false


func _ready() -> void:
	if state_component == null:
		state_component = _find_state_component()
	_connect_state_component()
	_push_behavior_durations()


func setup(new_definition: CharacterDefinition, new_state_component: StateComponent = null) -> void:
	definition = new_definition
	if new_state_component != null:
		state_component = new_state_component
	_connect_state_component()
	_push_behavior_durations()
	attributes_changed.emit()


## Registers a percentage modifier from a source (equipment, affix, buff).
## Registering the same source and kind again replaces the previous value, so
## a re-equipped item never stacks with its older instance.
func add_modifier(source_id: StringName, kind: AttributeState.Kind, percent: float) -> void:
	var entry: Dictionary = _modifiers.get(source_id, {})
	entry[kind] = percent
	_modifiers[source_id] = entry
	_notify_changed()


## Registers a flat bonus, for example +2 max health from an item.
func add_flat_modifier(source_id: StringName, stat: StringName, value: float) -> void:
	var entry: Dictionary = _flat_modifiers.get(source_id, {})
	entry[stat] = value
	_flat_modifiers[source_id] = entry
	_notify_changed()


## Removes every modifier registered by a source.
func remove_modifiers(source_id: StringName) -> void:
	_modifiers.erase(source_id)
	_flat_modifiers.erase(source_id)
	_notify_changed()


## Removes every registered modifier.
func clear_modifiers() -> void:
	_modifiers.clear()
	_flat_modifiers.clear()
	_notify_changed()


func has_modifiers() -> bool:
	return not _modifiers.is_empty() or not _flat_modifiers.is_empty()


## Total percentage for a kind: state module percentage plus equipment
## percentages. Sign follows the state module convention.
func get_percent(kind: AttributeState.Kind) -> float:
	var percent := 0.0
	if state_component != null:
		percent += state_component.get_attribute_percent(kind)
	for entry in _modifiers.values():
		percent += float(entry.get(kind, 0.0))
	return percent


## base * (1 + percent), the same convention as the state module.
func get_multiplier(kind: AttributeState.Kind) -> float:
	return 1.0 + get_percent(kind)


func get_flat(stat: StringName) -> float:
	var total := 0.0
	for entry in _flat_modifiers.values():
		total += float(entry.get(stat, 0.0))
	return total


func get_max_health() -> int:
	var base := 8
	if definition != null:
		base = definition.max_health
	return maxi(1, base + int(get_flat(&"max_health")))


func get_attack_power() -> float:
	var base := 1.0
	if definition != null:
		base = definition.attack_power
	return base * get_multiplier(AttributeState.Kind.ATTACK)


func get_defense() -> float:
	var base := 0.0
	if definition != null:
		base = definition.defense
	return base + get_percent(AttributeState.Kind.DEFENSE)


## Damage reduction ratio in 0..1. Never negative, never fully immune.
func get_damage_reduction() -> float:
	var defense := get_defense()
	if defense <= 0.0:
		return 0.0
	return clampf(1.0 - (1.0 / (1.0 + defense)), 0.0, 0.95)


## Multiplier applied to incoming damage.
func get_damage_taken_multiplier() -> float:
	var defense := get_defense()
	if defense <= -0.9:
		return 10.0
	return 1.0 / (1.0 + defense)


func get_crit_chance() -> float:
	var base := 0.0
	if definition != null:
		base = definition.crit_chance
	# Critical chance is not a state module percentage kind, so equipment
	# contributes it as a flat modifier instead.
	return clampf(base + get_flat(&"crit_chance"), 0.0, 1.0)


func get_crit_damage() -> float:
	var base := 1.5
	if definition != null:
		base = definition.crit_damage
	return base + get_flat(&"crit_damage")


func get_move_speed() -> float:
	var base := 300.0
	if definition != null:
		base = definition.move_speed
	return base * get_multiplier(AttributeState.Kind.MOVE_SPEED)


func get_jump_velocity() -> float:
	var base := -560.0
	if definition != null:
		base = definition.jump_velocity
	return base * get_multiplier(AttributeState.Kind.JUMP_HEIGHT)


## Multiplier for attack wind-up duration. A reduction is stored as a negative
## percentage, so the multiplier is below 1.
func get_windup_multiplier() -> float:
	return get_multiplier(AttributeState.Kind.ATTACK_WINDUP_REDUCTION)


func get_hit_stun_multiplier() -> float:
	return get_multiplier(AttributeState.Kind.HIT_STUN)


## Base seconds of the 击退 (knockback) behaviour state, scaled by the
## 击退时长 percentage attribute.
func get_knockback_duration() -> float:
	var base := 0.45
	if definition != null:
		base = definition.base_knockback_sec
	return maxf(base * get_multiplier(AttributeState.Kind.KNOCKBACK_DURATION), 0.0)


## Base seconds of the 击飞 (launch) behaviour state, scaled by the
## 击飞时长 percentage attribute.
func get_launch_duration() -> float:
	var base := 0.45
	if definition != null:
		base = definition.base_launch_sec
	return maxf(base * get_multiplier(AttributeState.Kind.LAUNCH_DURATION), 0.0)


## Base seconds of the 倒地 (knockdown) behaviour state, scaled by the
## 倒地时长 percentage attribute.
func get_knockdown_duration() -> float:
	var base := 0.55
	if definition != null:
		base = definition.base_knockdown_sec
	return maxf(base * get_multiplier(AttributeState.Kind.KNOCKDOWN_DURATION), 0.0)


func get_lifesteal() -> float:
	return get_percent(AttributeState.Kind.LIFESTEAL)


func get_knockback_resistance() -> float:
	var base := 0.0
	if definition != null:
		base = definition.knockback_resistance
	return clampf(base, 0.0, 1.0)


func get_stun_resistance() -> float:
	var base := 0.0
	if definition != null:
		base = definition.stun_resistance
	return clampf(base, 0.0, 1.0)


func get_tags() -> Array[StringName]:
	if definition == null:
		return []
	return definition.tags.duplicate()


## Freezes the current attribute list for one hit.
## Optional health values are supplied by the caller so this component does
## not need to know about the health component.
func snapshot(health: HealthComponent = null) -> AttributeSnapshot:
	var snap := AttributeSnapshot.new()
	snap.instance_id = get_instance_id()
	if definition != null:
		snap.definition_id = definition.id
		snap.faction = definition.faction
		snap.tags = definition.tags.duplicate()
	var owner_node := get_parent()
	if owner_node is Node2D:
		snap.global_position = (owner_node as Node2D).global_position

	if state_component != null:
		var behavior := state_component.get_behavior_state()
		snap.behavior_kind = behavior.kind
		snap.behavior_priority = behavior.get_priority()
		snap.behavior_remaining = behavior.remaining()
		for skill in state_component.get_skill_states():
			snap.skill_states.append({
				"kind": skill.kind,
				"remaining": skill.remaining(),
			})
		for attribute in state_component.get_attribute_states():
			snap.attribute_percents[attribute.kind] = attribute.percent
		snap.is_interrupt_immune = state_component.is_interrupt_immune()
		snap.has_filth = state_component.has_filth()

	snap.max_health = get_max_health()
	if health != null:
		snap.current_health = health.current_health
		snap.invulnerable = health.is_invulnerable()
		snap.invulnerable_remaining = health.invulnerable_remaining()
		snap.dead = health.is_dead()
	snap.health_ratio = 0.0
	if snap.max_health > 0:
		snap.health_ratio = clampf(float(snap.current_health) / float(snap.max_health), 0.0, 1.0)

	snap.attack_power = get_attack_power()
	snap.damage_reduction = get_damage_reduction()
	snap.damage_taken_multiplier = get_damage_taken_multiplier()
	snap.crit_chance = get_crit_chance()
	snap.crit_damage = get_crit_damage()
	snap.windup_multiplier = get_windup_multiplier()
	snap.hit_stun_multiplier = get_hit_stun_multiplier()
	snap.move_speed = get_move_speed()
	snap.jump_multiplier = get_multiplier(AttributeState.Kind.JUMP_HEIGHT)
	snap.lifesteal = get_lifesteal()
	snap.knockback_resistance = get_knockback_resistance()
	snap.stun_resistance = get_stun_resistance()
	snap.knockback_duration = get_knockback_duration()
	snap.launch_duration = get_launch_duration()
	snap.knockdown_duration = get_knockdown_duration()

	for source_id in _modifiers:
		var entry: Dictionary = _modifiers[source_id]
		for kind in entry:
			snap.modifiers.append({
				"source_id": source_id,
				"kind": kind,
				"percent": float(entry[kind]),
			})
	return snap


func _find_state_component() -> StateComponent:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is StateComponent:
			return child
	return null


## Registers the attribute state changes that change how long the reaction
## states last, so the state module always holds the current durations.
func _connect_state_component() -> void:
	if state_component == null or _state_connected:
		return
	_state_connected = true
	state_component.attribute_state_added.connect(_on_attribute_state_changed)
	state_component.attribute_state_removed.connect(_on_attribute_state_changed)
	state_component.attribute_state_changed.connect(_on_attribute_state_changed)


func _on_attribute_state_changed(_state: AttributeState) -> void:
	_push_behavior_durations()


## Publishes the reaction durations to the state module. They belong to the
## character's own attribute list, so the state module reads them from here
## instead of taking them from the attack move.
func _push_behavior_durations() -> void:
	if state_component == null:
		return
	state_component.set_behavior_duration(
		BehaviorState.Kind.KNOCKBACK, get_knockback_duration()
	)
	state_component.set_behavior_duration(
		BehaviorState.Kind.LAUNCH, get_launch_duration()
	)
	state_component.set_behavior_duration(
		BehaviorState.Kind.KNOCKDOWN, get_knockdown_duration()
	)


## Announces a change of the attribute list and republishes the durations
## that are derived from it.
func _notify_changed() -> void:
	_push_behavior_durations()
	attributes_changed.emit()
