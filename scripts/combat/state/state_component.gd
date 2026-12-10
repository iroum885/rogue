class_name StateComponent
extends Node

## Per-character state container.
##
## A character owns exactly one StateComponent and therefore exactly one
## active behaviour state, plus any number of skill states and attribute
## states.
##
## Behaviour states are switched through two independent entries:
## - interrupt(): follows priority. The incoming state must reach at least the
##   current state's tier, so equal tiers interrupt each other.
## - change(): ignores priority entirely and always replaces the current state.
## 霸体 (SUPER_ARMOR) only stops interrupt(); change() still applies, because
## change() is an explicit scripted override rather than an in-game interruption.
##
## Skill states have no priority. 圣洁 (HOLY) blocks every negative skill state;
## 污垢 (FILTH) can never be applied while HOLY is present, and applying HOLY
## first strips FILTH and every other negative state.
##
## Attribute states are signed percentages with one owned entry per kind.
## Repeated increases and decreases accumulate into that percentage, so
## same-kind modifiers stack additively and are never clamped.

signal behavior_changed(previous: BehaviorState, current: BehaviorState)
## Emitted when interrupt() is refused, with the reason it was refused.
signal behavior_interrupt_rejected(requested_kind: BehaviorState.Kind, current: BehaviorState, reason: StringName)
signal skill_state_applied(state: SkillState)
signal skill_state_removed(state: SkillState)
signal skill_state_rejected(kind: SkillState.Kind, reason: StringName)
signal attribute_state_added(state: AttributeState)
signal attribute_state_removed(state: AttributeState)
## Emitted after the percentage of an attribute state changed. It is separate
## from attribute_state_added because that one fires when the state is
## created, before the new percentage is known.
signal attribute_state_changed(state: AttributeState)
## Emitted by auto advance with the fraction of maximum health to drain.
signal bleed_ratio_accumulated(ratio: float)

## Reason codes reported by behavior_interrupt_rejected / skill_state_rejected.
const REASON_SUPER_ARMOR: StringName = &"super_armor"
const REASON_LOWER_PRIORITY: StringName = &"lower_priority"
const REASON_HOLY_IMMUNE: StringName = &"holy_immune"

## Behaviour states that follow another one when its timer runs out.
## 击飞 ends in 倒地, so a launched character lands and stays down before it
## recovers. Every other timed state falls back to the default behaviour.
const TIMEOUT_TRANSITIONS: Dictionary = {
	BehaviorState.Kind.LAUNCH: BehaviorState.Kind.KNOCKDOWN,
}

## Advances behaviour timers, skill timers and bleed automatically each frame.
@export var auto_advance: bool = true
## Behaviour state returned to once a timed behaviour state expires.
@export var default_behavior_kind: BehaviorState.Kind = BehaviorState.Kind.IDLE

## Seconds the 击退 / 击飞 / 倒地 behaviour states last for this character.
## The attributes component owns these numbers, because they come from the
## character's own attribute list, and refreshes them whenever that list
## changes. The defaults here keep the component usable on its own.
var _behavior_durations: Dictionary = {
	BehaviorState.Kind.KNOCKBACK: 0.45,
	BehaviorState.Kind.LAUNCH: 0.45,
	BehaviorState.Kind.KNOCKDOWN: 0.55,
}

var _behavior: BehaviorState = BehaviorState.new(BehaviorState.Kind.IDLE)
var _skill_states: Array[SkillState] = []
var _attribute_states: Dictionary = {}
var _pending_bleed_ratio: float = 0.0
var _behavior_resolved: bool = false


func _ready() -> void:
	# Exported values are only final once the node enters the tree, so the
	# initial behaviour state is resolved here rather than in _init().
	if _behavior_resolved:
		return
	_behavior_resolved = true
	if _behavior.kind == BehaviorState.Kind.IDLE:
		_behavior = BehaviorState.new(default_behavior_kind)


func _process(delta: float) -> void:
	if auto_advance:
		advance(delta)


## Advances every timed state by delta. Returns the bleed ratio accrued in this
## call; the same amount is also queued for take_bleed_ratio().
func advance(delta: float) -> float:
	if delta <= 0.0:
		return 0.0
	_advance_behavior(delta)
	var bleed_ratio := _advance_skill_states(delta)
	if bleed_ratio > 0.0:
		_pending_bleed_ratio += bleed_ratio
		bleed_ratio_accumulated.emit(bleed_ratio)
	return bleed_ratio


## Returns and clears the bleed ratio queued since the last call.
func take_bleed_ratio() -> float:
	var ratio := _pending_bleed_ratio
	_pending_bleed_ratio = 0.0
	return ratio


# --- Behaviour state -------------------------------------------------------

func get_behavior_state() -> BehaviorState:
	return _behavior


func get_behavior_kind() -> BehaviorState.Kind:
	return _behavior.kind


## Requests a behaviour switch that follows priority. Equal tiers succeed.
func interrupt(kind: BehaviorState.Kind, duration_sec: float = 0.0) -> bool:
	if has_skill_state(SkillState.Kind.SUPER_ARMOR):
		behavior_interrupt_rejected.emit(kind, _behavior, REASON_SUPER_ARMOR)
		return false
	var candidate := _build_behavior(kind, duration_sec)
	if candidate.get_priority() < _behavior.get_priority():
		behavior_interrupt_rejected.emit(kind, _behavior, REASON_LOWER_PRIORITY)
		return false
	_replace_behavior(candidate)
	return true


## Registers how long a behaviour state lasts for this character. The values
## come from the character's own attribute list, so they are refreshed whenever
## the attributes change.
func set_behavior_duration(kind: BehaviorState.Kind, duration_sec: float) -> void:
	_behavior_durations[kind] = maxf(duration_sec, 0.0)


## The registered duration of a behaviour state, in seconds.
func get_behavior_duration(kind: BehaviorState.Kind) -> float:
	return float(_behavior_durations.get(kind, 0.0))


## Replaces the behaviour state regardless of priority.
func change(kind: BehaviorState.Kind, duration_sec: float = 0.0) -> void:
	_replace_behavior(_build_behavior(kind, duration_sec))


## 击中僵直 scales the 受击 state duration, so hit stun only exists while the
## character actually sits in the HIT state. 霸体 prevents entering HIT at all,
## which is what removes hit stun entirely.
func get_hit_stun_duration(base_duration_sec: float) -> float:
	return base_duration_sec * get_attribute_multiplier(AttributeState.Kind.HIT_STUN)


func _build_behavior(kind: BehaviorState.Kind, duration_sec: float) -> BehaviorState:
	var duration := duration_sec
	if kind == BehaviorState.Kind.HIT:
		duration = get_hit_stun_duration(duration_sec)
	elif duration <= 0.0:
		# 击退, 击飞 and 倒地 keep their length in the character's own
		# attribute list instead of in the attack move.
		duration = get_behavior_duration(kind)
	var behavior := BehaviorState.new(kind, duration)
	behavior.next_kind = TIMEOUT_TRANSITIONS.get(kind, BehaviorState.Kind.IDLE)
	return behavior


func _replace_behavior(next: BehaviorState) -> void:
	var previous := _behavior
	_behavior = next
	_behavior_resolved = true
	behavior_changed.emit(previous, next)


func _advance_behavior(delta: float) -> void:
	if not _behavior.has_timeout():
		return
	if not _behavior.advance(delta):
		return
	if _behavior.next_kind != BehaviorState.Kind.IDLE:
		# 击飞 lands into 倒地. The follow-up state is written directly: this
		# is the state module's own rule, not an external interruption. Its
		# duration is taken from the character again, so a changed attribute
		# applies to the landing as well.
		_replace_behavior(_build_behavior(_behavior.next_kind, 0.0))
		return
	_replace_behavior(BehaviorState.new(default_behavior_kind))


# --- Skill state -----------------------------------------------------------

func get_skill_states() -> Array[SkillState]:
	return _skill_states.duplicate()


func get_skill_state(kind: SkillState.Kind) -> SkillState:
	for state in _skill_states:
		if state.kind == kind:
			return state
	return null


func has_skill_state(kind: SkillState.Kind) -> bool:
	return get_skill_state(kind) != null


## True while the character holds 霸体 and therefore ignores every interrupt.
func is_interrupt_immune() -> bool:
	return has_skill_state(SkillState.Kind.SUPER_ARMOR)


## True while the character holds 污垢. Combat code may read this to decide that
## its negative effects bypass any remaining resistance.
func has_filth() -> bool:
	return has_skill_state(SkillState.Kind.FILTH)


## Applies a skill state. Returns false when 圣洁 refuses a negative state.
func apply_skill(kind: SkillState.Kind, duration_sec: float = 0.0, bleed_ratio_per_sec: float = 0.0) -> bool:
	var state := SkillState.new(kind, duration_sec)
	state.bleed_ratio_per_sec = bleed_ratio_per_sec
	return apply_skill_state(state)


func apply_skill_state(state: SkillState) -> bool:
	if state.kind == SkillState.Kind.HOLY:
		# 圣洁 is the only way to strip 污垢, so applying it purges first.
		remove_all_negative_skill_states()
	elif SkillState.is_negative(state.kind) and has_skill_state(SkillState.Kind.HOLY):
		skill_state_rejected.emit(state.kind, REASON_HOLY_IMMUNE)
		return false

	var existing := get_skill_state(state.kind)
	if existing != null:
		# One instance per kind by default: re-applying refreshes it.
		existing.duration = state.duration
		existing.elapsed = 0.0
		existing.bleed_ratio_per_sec = state.bleed_ratio_per_sec
		skill_state_applied.emit(existing)
		return true

	_skill_states.append(state)
	skill_state_applied.emit(state)
	return true


func remove_skill(kind: SkillState.Kind) -> bool:
	var state := get_skill_state(kind)
	if state == null:
		return false
	remove_skill_state(state)
	return true


func remove_skill_state(state: SkillState) -> bool:
	var index := _skill_states.find(state)
	if index < 0:
		return false
	_skill_states.remove_at(index)
	skill_state_removed.emit(state)
	return true


## Removes every negative skill state and returns how many were removed.
func remove_all_negative_skill_states() -> int:
	var removed := 0
	for state in _skill_states.duplicate():
		if SkillState.is_negative(state.kind):
			if remove_skill_state(state):
				removed += 1
	return removed


func _advance_skill_states(delta: float) -> float:
	var bleed_ratio := 0.0
	for state in _skill_states.duplicate():
		if state.kind == SkillState.Kind.BLEED:
			bleed_ratio += state.bleed_ratio_per_sec * delta
		if state.has_timeout() and state.advance(delta):
			remove_skill_state(state)
	return bleed_ratio


# --- Attribute state -------------------------------------------------------

## Attribute states currently owned by this character, one entry per kind.
func get_attribute_states() -> Array[AttributeState]:
	var result: Array[AttributeState] = []
	for kind in _attribute_states.keys():
		result.append(_attribute_states[kind])
	return result


func get_attribute_state(kind: AttributeState.Kind) -> AttributeState:
	return _attribute_states.get(kind, null)


## Adds a positive percentage to this kind. Returns the owned attribute state.
func increase_attribute(kind: AttributeState.Kind, percent: float) -> AttributeState:
	var state := _get_or_create_attribute_state(kind)
	state.increase(percent)
	attribute_state_changed.emit(state)
	return state


## Adds a negative percentage to this kind. Returns the owned attribute state.
func decrease_attribute(kind: AttributeState.Kind, percent: float) -> AttributeState:
	var state := _get_or_create_attribute_state(kind)
	state.decrease(percent)
	attribute_state_changed.emit(state)
	return state


## Drops this kind entirely.
func remove_attribute_state(state: AttributeState) -> bool:
	if not _attribute_states.has(state.kind):
		return false
	if _attribute_states[state.kind] != state:
		return false
	_attribute_states.erase(state.kind)
	attribute_state_removed.emit(state)
	return true


## Sums the percentage of this kind. Values are not clamped.
func get_attribute_percent(kind: AttributeState.Kind) -> float:
	var state := get_attribute_state(kind)
	if state == null:
		return 0.0
	return state.percent


## base value * (1 + percent).
func get_attribute_multiplier(kind: AttributeState.Kind) -> float:
	return 1.0 + get_attribute_percent(kind)


func _get_or_create_attribute_state(kind: AttributeState.Kind) -> AttributeState:
	var state := get_attribute_state(kind)
	if state == null:
		state = AttributeState.new(kind)
		_attribute_states[kind] = state
		attribute_state_added.emit(state)
	return state
