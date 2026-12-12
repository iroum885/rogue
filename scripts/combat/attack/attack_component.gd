class_name AttackComponent
extends Node

## Runs one weapon's attack state machines.
##
## A move is split into 前摇 (wind-up), 生效 (active) and 后摇 (recovery).
## During wind-up and recovery the character behaviour state is forced to
## 准备 (READY), which shares the 待机 tier: any normal behaviour request
## outranks it, so the attack stays interruptible. During the active phase the
## behaviour state becomes 攻击 (ATTACK) and the hitbox opens.
##
## Behaviour state writes always use change(), never interrupt(): the attack
## must be able to move freely between 攻击 and 准备 in both directions.
##
## There are exactly two ways an attack ends and they must not be mixed:
## - finished: the last segment recovered with no buffered input, and the
##   attack writes 待机 back;
## - interrupted: an external state (受击, 移动, ...) displaced the attack. The
##   attack tears itself down and does NOT write any behaviour state, so the
##   interrupting state survives.

signal attack_started(move: AttackMoveDefinition, index: int)
signal phase_changed(phase: Phase, move: AttackMoveDefinition)
signal attack_finished
## Emitted when an external behaviour state displaced the attack.
signal attack_interrupted(by_kind: BehaviorState.Kind)
## Emitted for each target hit during the active phase.
signal hit_landed(outcome: HitOutcome)

enum Phase {
	IDLE,
	WINDUP,
	ACTIVE,
	RECOVERY,
}

## Advances the attack automatically each frame. Tests disable this and drive
## advance() manually for deterministic timing.
@export var auto_advance: bool = true
## How long an attack press stays buffered for the next combo segment.
@export var input_buffer_sec: float = 0.18
## When true, a segment only chains if the previous one hit something.
@export var require_hit_confirm: bool = false

@export var weapon: WeaponDefinition
## Optional weapon instance. When it carries a definition it takes over from
## `weapon`, because the instance is the half of a weapon that exists at
## runtime: the visuals and the components such as the knockback profile.
@export var weapon_instance: WeaponInstance
@export var state_component: StateComponent
@export var hit_component: HitComponent
@export var attributes: AttributesComponent
@export var health: HealthComponent

var phase: Phase = Phase.IDLE
var current_index: int = -1
var _elapsed: float = 0.0
var _hit_interval_elapsed: float = 0.0
var _buffered: bool = false
var _buffered_age: float = 0.0
var _segment_hit: bool = false
var _facing: float = 1.0
## Guards behavior_changed so the attack does not treat its own writes as an
## external interruption.
var _writing_state: bool = false
var _connected: bool = false
var _rng: RandomNumberGenerator = null


func _ready() -> void:
	if state_component == null:
		state_component = _find_sibling(StateComponent)
	if hit_component == null:
		hit_component = _find_sibling(HitComponent)
	if attributes == null:
		attributes = _find_sibling(AttributesComponent)
	if health == null:
		health = _find_sibling(HealthComponent)
	_ensure_connections()


## Connects to the components this attack observes.
## The connections are made lazily so the component also works when it is
## driven from a test without ever entering the scene tree.
func _ensure_connections() -> void:
	if _connected:
		return
	_connected = true
	if state_component != null:
		state_component.behavior_changed.connect(_on_behavior_changed_while_attacking)
	if hit_component != null:
		hit_component.hit_landed.connect(_on_hit_landed)


func _process(delta: float) -> void:
	if auto_advance:
		advance(delta)


## Supplies the deterministic random source used for critical rolls.
func set_rng(rng: RandomNumberGenerator) -> void:
	_rng = rng


func is_attacking() -> bool:
	return phase != Phase.IDLE


## True while the attack owns the body and the controller must not request
## MOVE or JUMP.
##
## A LOCK move owns the body for its whole duration.  A CANCEL move owns it
## during the active phase only: wind-up and recovery can be displaced by a
## movement request, but the active phase keeps the body rooted so the
## character and the open hitbox cannot drift apart.
func is_locking_movement() -> bool:
	if phase == Phase.IDLE:
		return false
	var move := _current_move()
	if move == null:
		return false
	if move.movement_policy == AttackMoveDefinition.MovementPolicy.LOCK:
		return true
	return phase == Phase.ACTIVE


## True while a normal behaviour request (移动 / 跳跃) may displace the
## attack.
##
## Only a CANCEL move exposes its wind-up and recovery to that.  The active
## phase always owns the body, and 攻击 outranks 移动 on the priority table
## anyway, so a movement request is refused there.
func is_cancellable() -> bool:
	if phase == Phase.IDLE or phase == Phase.ACTIVE:
		return false
	var move := _current_move()
	if move == null:
		return false
	return move.movement_policy == AttackMoveDefinition.MovementPolicy.CANCEL


func get_current_move() -> AttackMoveDefinition:
	return _current_move()


## The direction the current attack was committed to.
## The hitbox is placed with the same value, so a visual that mirrors this
## direction stays aligned with what is actually tested.
func get_facing() -> float:
	return _facing


## Seconds left in the current phase.
## The attack component owns the phase clock, so a visual reads the remaining
## time here instead of running a second timer that could drift.
func get_phase_remaining_sec() -> float:
	if phase == Phase.IDLE:
		return 0.0
	var move := _current_move()
	if move == null:
		return 0.0
	var total := 0.0
	match phase:
		Phase.WINDUP:
			total = _windup_duration()
		Phase.ACTIVE:
			total = move.active_sec
		Phase.RECOVERY:
			total = move.recovery_sec
	return maxf(total - _elapsed, 0.0)


## How long the current wind-up lasts, in seconds.
##
## The number already carries the attribute multiplier, because a shortened
## wind-up has to shorten the animation with it.  A visual that runs its own
## clock would drift away from the hitbox.
func get_windup_duration_sec() -> float:
	return _windup_duration()


## How long the current phase has been running, in seconds.
func get_phase_elapsed_sec() -> float:
	return _elapsed


# --- Input ----------------------------------------------------------------

## Called when the attack action is pressed.
## Returns true when the press started a new attack.
func request_attack(facing: float = 1.0) -> bool:
	if can_start():
		_facing = facing
		return start(facing)
	# Already attacking: buffer the press for the next combo segment.
	_buffered = true
	_buffered_age = 0.0
	return false


func can_start() -> bool:
	var definition := get_weapon_definition()
	if definition == null or definition.get_move_count() == 0:
		return false
	if health != null and health.is_dead():
		return false
	if state_component != null:
		match state_component.get_behavior_kind():
			BehaviorState.Kind.HIT, BehaviorState.Kind.KNOCKDOWN, BehaviorState.Kind.LAUNCH:
				return false
	return phase == Phase.IDLE


## Starts the attack from the first segment.
func start(facing: float = 1.0) -> bool:
	if not can_start():
		return false
	_ensure_connections()
	_facing = facing
	_buffered = false
	_buffered_age = 0.0
	_begin_segment(0)
	return true


# --- Phase machine --------------------------------------------------------

func advance(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	if delta <= 0.0:
		# A zero step still has to honour a buffered press, otherwise a chain
		# would need one extra frame to start.
		_try_consume_buffer()
		return

	_elapsed += delta
	if _buffered:
		_buffered_age += delta
		if _buffered_age > input_buffer_sec:
			_buffered = false

	match phase:
		Phase.WINDUP:
			if _elapsed >= _windup_duration():
				_enter_active()
		Phase.ACTIVE:
			_advance_active(delta)
		Phase.RECOVERY:
			_try_consume_buffer()
			if phase == Phase.RECOVERY and _elapsed >= _current_move().recovery_sec:
				_finish()


func _windup_duration() -> float:
	var move := _current_move()
	var base := move.windup_sec if move != null else 0.0
	if attributes != null:
		base *= attributes.get_windup_multiplier()
	return maxf(base, 0.0)


func _begin_segment(index: int) -> void:
	var move := get_weapon_definition().get_move(index)
	if move == null:
		_finish()
		return
	current_index = index
	phase = Phase.WINDUP
	_elapsed = 0.0
	_hit_interval_elapsed = 0.0
	_segment_hit = false
	_write_behavior(BehaviorState.Kind.READY)
	attack_started.emit(move, index)
	phase_changed.emit(phase, move)
	# A zero-length wind-up must still transition on the same frame so tests
	# and very fast moves behave predictably.
	if _windup_duration() <= 0.0:
		_enter_active()


func _enter_active() -> void:
	var move := _current_move()
	if move == null:
		_finish()
		return
	phase = Phase.ACTIVE
	_elapsed = 0.0
	_hit_interval_elapsed = 0.0
	_write_behavior(BehaviorState.Kind.ATTACK)
	if hit_component != null:
		hit_component.place_hitbox(move.hitbox_offset, _facing, move.get_hitbox_shape())
		hit_component.open_hitbox(_build_hit_info(move), move.max_targets)
	phase_changed.emit(phase, move)


func _advance_active(delta: float) -> void:
	var move := _current_move()
	if move == null:
		_finish()
		return
	if move.hit_interval_sec > 0.0:
		_hit_interval_elapsed += delta
		if _hit_interval_elapsed >= move.hit_interval_sec:
			_hit_interval_elapsed = 0.0
			# Reopening clears the per-target counters, which is what turns one
			# active phase into several hits on the same target.
			if hit_component != null:
				hit_component.open_hitbox(_build_hit_info(move), move.max_targets)
	if _elapsed >= move.active_sec:
		_enter_recovery()


func _enter_recovery() -> void:
	var move := _current_move()
	if move == null:
		_finish()
		return
	phase = Phase.RECOVERY
	_elapsed = 0.0
	if hit_component != null:
		hit_component.close_hitbox()
	_write_behavior(BehaviorState.Kind.READY)
	phase_changed.emit(phase, move)
	_try_consume_buffer()


## Chains into the next segment when the buffered press is still valid.
func _try_consume_buffer() -> void:
	if phase != Phase.RECOVERY:
		return
	if not _buffered:
		return
	if _buffered_age > input_buffer_sec:
		_buffered = false
		return
	if require_hit_confirm and not _segment_hit:
		return
	var next_index := get_weapon_definition().get_next_index(current_index)
	if next_index < 0:
		return
	_buffered = false
	_buffered_age = 0.0
	_begin_segment(next_index)


func _finish() -> void:
	var was_attacking := phase != Phase.IDLE
	phase = Phase.IDLE
	current_index = -1
	_elapsed = 0.0
	_buffered = false
	_buffered_age = 0.0
	_segment_hit = false
	if hit_component != null:
		hit_component.close_hitbox()
	if was_attacking:
		# Only hand the body back when the attack still owns it. If something
		# else already claimed the behaviour state, that state stays.
		if state_component == null:
			_write_behavior(BehaviorState.Kind.IDLE)
		else:
			var kind := state_component.get_behavior_kind()
			if kind == BehaviorState.Kind.READY or kind == BehaviorState.Kind.ATTACK:
				_write_behavior(BehaviorState.Kind.IDLE)
		attack_finished.emit()


## Tears the attack down without writing any behaviour state.
func _interrupt_by(kind: BehaviorState.Kind) -> void:
	if phase == Phase.IDLE:
		return
	phase = Phase.IDLE
	current_index = -1
	_elapsed = 0.0
	_buffered = false
	_buffered_age = 0.0
	if hit_component != null:
		hit_component.close_hitbox()
	attack_interrupted.emit(kind)


## Cancels the attack through the public API, for example on death.
## Unlike an external interruption this writes 待机 back, because nothing else
## is claiming the behaviour state.
func cancel() -> void:
	if phase == Phase.IDLE:
		return
	_finish()


# --- Reactions ------------------------------------------------------------

func _on_behavior_changed_while_attacking(
	previous: BehaviorState, current: BehaviorState
) -> void:
	if _writing_state:
		return
	if phase == Phase.IDLE:
		return
	# 准备 and 攻击 are the attack's own states, so another system writing
	# them means it is fighting for control and the attack yields.
	if current.kind == BehaviorState.Kind.READY or current.kind == BehaviorState.Kind.ATTACK:
		if previous.kind != current.kind:
			_interrupt_by(current.kind)
		return
	_interrupt_by(current.kind)


func _on_hit_landed(outcome: HitOutcome) -> void:
	# Only hits that were actually caused by this character confirm a segment.
	if outcome.info == null:
		return
	if outcome.info.source != get_parent():
		return
	if outcome.final_damage <= 0:
		return
	_segment_hit = true
	hit_landed.emit(outcome)


# --- Helpers --------------------------------------------------------------

func _current_move() -> AttackMoveDefinition:
	return get_weapon_definition().get_move(current_index)


## The definition of the weapon this component runs. A weapon instance wins
## over the plain definition, because the instance carries the runtime half of
## a weapon.
func get_weapon_definition() -> WeaponDefinition:
	if weapon_instance != null and weapon_instance.definition != null:
		return weapon_instance.definition
	return weapon


func _write_behavior(kind: BehaviorState.Kind) -> void:
	if state_component == null:
		return
	_writing_state = true
	state_component.change(kind)
	_writing_state = false


func _build_hit_info(move: AttackMoveDefinition) -> HitInfo:
	var faction: StringName = &""
	if hit_component != null:
		faction = hit_component.faction
	var attack_power := 1.0
	var lifesteal := 0.0
	var crit := false
	if attributes != null:
		attack_power = attributes.get_attack_power()
		lifesteal = attributes.get_lifesteal()
		crit = _roll_crit(attributes.get_crit_chance())
	var info := move.build_hit_info(
		get_parent(), move.id, faction, attack_power, lifesteal, crit
	)
	if attributes != null:
		info.crit_multiplier = attributes.get_crit_damage()
	# How hard this weapon pushes is weapon data, so the impulse is scaled by
	# the weapon instance instead of by the attacker's attributes.
	if weapon_instance != null:
		var knockback := weapon_instance.get_knockback_component()
		if knockback != null:
			info.knockback = knockback.scale_impulse(info.knockback)
	# The move declares the impulse in the attacker's local space, where a
	# positive x means "away from the attacker". The receiver cannot know the
	# attacker's facing, so it is resolved here into world space.
	info.knockback.x *= signf(_facing) if not is_zero_approx(_facing) else 1.0
	return info


func _roll_crit(chance: float) -> bool:
	if chance <= 0.0:
		return false
	if chance >= 1.0:
		return true
	if _rng == null:
		_rng = RandomNumberGenerator.new()
	return _rng.randf() < chance


func _find_sibling(type: Variant) -> Variant:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is Node and is_instance_of(child, type):
			return child
	return null
