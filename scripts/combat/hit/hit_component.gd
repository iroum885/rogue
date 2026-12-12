class_name HitComponent
extends Node2D

## Combat contact point of a character.
##
## One instance gives a character both roles:
## - as an attacker it opens a hitbox during the active phase of an attack and
##   resolves the hits that land on other characters;
## - as a target it receives hits through receive_hit(), which is the single
##   damage entry point for the whole game.
##
## A received hit freezes the target's attribute list once and returns it in
## the HitOutcome, so the attacker can react to the target state it hit.

## Emitted when one of this character's attacks lands on another character.
signal hit_landed(outcome: HitOutcome)
## Emitted for every resolved hit, on the receiving side.
signal hit_received(outcome: HitOutcome)
## Emitted on the receiving side when the hit actually dealt damage.
signal damage_taken(amount: int, outcome: HitOutcome)
## Emitted on the receiving side when this hit killed the character.
signal killed_by_hit(outcome: HitOutcome)

## Faction of the owner. Hits inside the same faction are ignored.
@export var faction: StringName = &"player"

@export var state_component: StateComponent
@export var attributes: AttributesComponent
@export var health: HealthComponent

## Node that holds the active hitbox. Created on demand if missing.
@export var hitbox_container: Node2D
## Optional visual node mirroring the active hitbox.
@export var hitbox_visual: Node2D

var _hitbox: Hitbox = null
## instance_id -> number of hits already landed, cleared when a box opens.
var _hit_counts: Dictionary = {}
var _targets_hit: int = 0
var _max_targets: int = 0
var _active_info: HitInfo = null
## The character's own knockback buffer, mounted as a sibling node.
var _knockback: KnockbackComponent = null
## Authoritative open/closed flag. The Area2D itself only exists once the
## component is inside the scene tree, so this flag keeps the state machine
## testable without spawning physics nodes.
var _hitbox_open: bool = false


func _ready() -> void:
	if state_component == null:
		state_component = _find_sibling(StateComponent)
	if attributes == null:
		attributes = _find_sibling(AttributesComponent)
	if health == null:
		health = _find_sibling(HealthComponent)
	if _knockback == null:
		_knockback = _find_sibling(KnockbackComponent)
	if hitbox_container == null:
		hitbox_container = _find_child_by_type(Node2D)
	if hitbox_container == null:
		# The hit component itself is a Node2D and can host the hitbox, so a
		# scene does not have to provide a dedicated container.
		hitbox_container = self


func setup(
	new_state: StateComponent,
	new_attributes: AttributesComponent,
	new_health: HealthComponent
) -> void:
	state_component = new_state
	attributes = new_attributes
	health = new_health


# --- Receiving side --------------------------------------------------------

## Applies one hit to this character and returns the outcome.
## Every damage source in the game goes through this method.
func receive_hit(info: HitInfo) -> HitOutcome:
	var outcome := HitOutcome.new()
	outcome.target = get_parent()
	outcome.info = info
	outcome.hit_stop_sec = info.hit_stop_sec
	outcome.shake_strength = info.shake_strength

	if attributes == null:
		return outcome

	var snapshot := attributes.snapshot(health)
	outcome.attributes = snapshot

	if snapshot.dead:
		return outcome
	if info.faction != &"" and info.faction == faction:
		return outcome
	if snapshot.invulnerable:
		return outcome

	# Critical hit is rolled by the attacker and baked into the hit info, so
	# the receiving side never needs a second random source.
	outcome.is_crit = info.is_crit

	# get_damage() already carries the critical multiplier, so it must not be
	# applied a second time here: a critical hit is worth one multiplier,
	# not its square.
	var damage := info.get_damage()
	damage *= snapshot.damage_taken_multiplier
	var amount := maxi(int(round(damage)), 1)

	# The breakdown is produced here so the combat code stays the single
	# authority for the damage formula.
	var breakdown := DamageBreakdown.new()
	breakdown.base_damage = info.base_damage
	breakdown.attacker_multiplier = info.damage_multiplier
	breakdown.crit_multiplier = info.crit_multiplier if outcome.is_crit else 1.0
	breakdown.target_multiplier = snapshot.damage_taken_multiplier
	breakdown.raw_damage = damage
	breakdown.final_damage = amount
	breakdown.is_crit = outcome.is_crit
	outcome.damage_breakdown = breakdown

	var applied := 0
	if health != null:
		applied = health.apply_damage(amount)
	outcome.final_damage = applied
	outcome.landed = applied > 0

	if applied > 0:
		damage_taken.emit(applied, outcome)
		if health != null and health.is_dead():
			outcome.killed = true
			killed_by_hit.emit(outcome)

	# Behaviour interruption follows the state module priority table: the
	# target decides whether the hit actually displaces its current state.
	if state_component != null and info.forced_behavior != BehaviorState.Kind.IDLE:
		# 击退 / 击飞 / 倒地 take their length from the target's own attribute
		# list, so no duration is passed; 受击 keeps using the move's hit stun.
		var stun := 0.0
		if info.forced_behavior == BehaviorState.Kind.HIT:
			stun = info.hit_stun_sec * snapshot.hit_stun_multiplier
			stun *= 1.0 - snapshot.stun_resistance
		var interrupted := state_component.interrupt(info.forced_behavior, stun)
		outcome.behavior_interrupted = interrupted
		if interrupted and _is_displacing_state(info.forced_behavior):
			_apply_knockback(info, snapshot)

	for effect in info.effects:
		var effect_applied := false
		if state_component != null:
			effect_applied = state_component.apply_skill(
				effect.kind, effect.duration_sec, effect.bleed_ratio_per_sec
			)
		outcome.applied_effects.append({
			"kind": effect.kind,
			"applied": effect_applied,
		})

	hit_received.emit(outcome)
	return outcome


# --- Attacking side --------------------------------------------------------

## Opens the hitbox for the active phase of an attack.
## Clearing the hit counters here is what makes multi-segment attacks work.
func open_hitbox(info: HitInfo, max_targets: int = 0) -> void:
	close_hitbox()
	_active_info = info
	_max_targets = max_targets
	_hit_counts.clear()
	_targets_hit = 0
	_hitbox_open = true
	if is_inside_tree():
		if _hitbox == null:
			_hitbox = _create_hitbox()
		_hitbox.set_hit_info(info)
		_hitbox.monitoring = true
		_hitbox.visible = true
	if hitbox_visual != null:
		hitbox_visual.visible = true


## Closes the hitbox and drops the pending hit information.
func close_hitbox() -> void:
	_hitbox_open = false
	if _hitbox != null:
		_hitbox.monitoring = false
		_hitbox.visible = false
		_hitbox.set_hit_info(null)
	if hitbox_visual != null:
		hitbox_visual.visible = false
	_active_info = null


## True while the attack is in its active phase.
## Independent of the Area2D, so it also works before the node enters a tree.
func is_hitbox_open() -> bool:
	return _hitbox_open


## Called by the hitbox when it overlaps a hurtbox.
## Returns true when the overlap produced a hit.
func handle_hurtbox_entered(area: Area2D) -> bool:
	if _active_info == null:
		return false
	var target := _resolve_target(area)
	if target == null:
		return false
	return resolve_hit(target)


## Resolves one hit against a target HitComponent.
## Returns false when the target was already hit by this box, the target limit
## is reached, or the hit was ignored.
func resolve_hit(target: HitComponent) -> bool:
	if _active_info == null or target == null:
		return false
	if target == self:
		return false
	if target.faction == faction:
		return false
	var key := target.get_instance_id()
	var count := int(_hit_counts.get(key, 0))
	if count > 0:
		# The target was already hit during this activation. Multi-segment
		# attacks reopen the box, which clears the counters.
		return false
	if _max_targets > 0 and _targets_hit >= _max_targets:
		return false
	_hit_counts[key] = 1
	_targets_hit += 1

	var outcome := target.receive_hit(_active_info)
	if outcome.final_damage > 0:
		_apply_lifesteal(outcome)
	hit_landed.emit(outcome)
	return outcome.landed


## Places the hitbox relative to the owner and facing.
func place_hitbox(offset: Vector2, facing: float, shape: Shape2D = null) -> void:
	if not is_inside_tree():
		return
	if _hitbox == null:
		_hitbox = _create_hitbox()
	var direction := signf(facing)
	if is_zero_approx(direction):
		direction = 1.0
	_hitbox.position = Vector2(offset.x * direction, offset.y)
	_hitbox.scale.x = direction
	if shape != null:
		_hitbox.set_shape(shape)
	if hitbox_visual != null:
		hitbox_visual.position = _hitbox.position
		hitbox_visual.scale.x = _hitbox.scale.x


func _apply_lifesteal(outcome: HitOutcome) -> void:
	if _active_info == null or _active_info.lifesteal <= 0.0:
		return
	if health == null:
		return
	var amount := int(round(float(outcome.final_damage) * _active_info.lifesteal))
	if amount > 0:
		health.heal(amount)


## Pushes the target back. The impulse arrives in world space, already
## oriented by the attacker and scaled by the weapon's knockback profile.
func _apply_knockback(info: HitInfo, snapshot: AttributeSnapshot) -> void:
	if info.knockback == Vector2.ZERO:
		return
	var buffer := _ensure_knockback()
	if buffer == null:
		return
	var resistance := snapshot.knockback_resistance if snapshot != null else 0.0
	var scaled := info.knockback * (1.0 - clampf(resistance, 0.0, 1.0))
	buffer.apply(scaled)


## Resolves the knockback buffer lazily so a character assembled by a test
## without ever entering the scene tree still reacts to knockback.
func _ensure_knockback() -> KnockbackComponent:
	if _knockback == null:
		_knockback = _find_sibling(KnockbackComponent)
	return _knockback


## Only the reaction states that push the target move it. 受击 (hit stun)
## keeps the target in place, so the existing hits do not change their feel.
func _is_displacing_state(kind: BehaviorState.Kind) -> bool:
	return kind in [
		BehaviorState.Kind.KNOCKBACK,
		BehaviorState.Kind.KNOCKDOWN,
		BehaviorState.Kind.LAUNCH,
	]


## The pending knockback velocity of this character, in px/s. Character
## controllers add it on top of their own movement.
func get_knockback_velocity() -> Vector2:
	if _knockback == null:
		return Vector2.ZERO
	return _knockback.get_velocity()


func _create_hitbox() -> Hitbox:
	var box := Hitbox.new()
	box.name = "Hitbox"
	box.hit_component = self
	hitbox_container.add_child(box)
	return box


func _resolve_target(area: Area2D) -> HitComponent:
	if area is Hurtbox:
		var candidate := (area as Hurtbox).get_hit_component()
		if candidate is HitComponent:
			return candidate
	var node: Node = area.get_parent()
	while node != null:
		for child in node.get_children():
			if child is HitComponent:
				return child
		node = node.get_parent()
	return null


func _find_sibling(type: Variant) -> Variant:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child.get_script() != null and is_instance_of(child, type):
			return child
	return null


func _find_child_by_type(type: Variant) -> Variant:
	for child in get_children():
		if is_instance_of(child, type):
			return child
	return null
