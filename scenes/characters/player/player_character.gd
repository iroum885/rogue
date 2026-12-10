class_name PlayerCharacter
extends CharacterBody2D

## Player character driven by the shared combat components.
##
## The character owns no combat rules of its own: state, attributes, health,
## hit detection and the attack state machine live in their own components.
## This script only turns input into intent, moves the body and keeps the
## placeholder visuals in sync.

signal health_changed(current: int, maximum: int)
signal died
## Emitted when an attack state machine starts, for scene level feedback.
signal attack_requested(attack_origin: Vector2, facing: float)
signal dash_started
signal hit_landed(outcome: HitOutcome)
## Re-emitted for scene level HUD code.
signal inventory_changed
signal weapon_changed(definition: WeaponDefinition)

const DASH_SPEED: float = 670.0
const DASH_DURATION: float = 0.18
const DASH_COOLDOWN: float = 0.55
const GRAVITY: float = 1500.0
const DASH_ACTION: StringName = &"dash"
const JUMP_ACTION: StringName = &"jump"
const MAX_JUMPS: int = 2
const ATTACK_ACTION: StringName = &"primary_attack"
const ATTACK_ALT_ACTION: StringName = &"attack_alt"
const PICKUP_ACTION: StringName = &"pickup"
## Quick slot shortcuts, in slot order.
const USE_ITEM_ACTIONS: Array[StringName] = [&"use_item_1", &"use_item_2", &"use_item_3"]

@onready var input_router: InputRouter = $InputRouter
@onready var body_shape: Polygon2D = $BodyShape
@onready var attack_box_visual: Polygon2D = $AttackBoxVisual
@onready var state_component: StateComponent = $StateComponent
@onready var attributes: AttributesComponent = $AttributesComponent
@onready var health_component: HealthComponent = $HealthComponent
@onready var hit_component: HitComponent = $HitComponent
@onready var attack_component: AttackComponent = $AttackComponent
@onready var inventory: InventoryComponent = $InventoryComponent
@onready var pickup_component: PickupComponent = $PickupComponent
@onready var dash_timer: Timer = $DashTimer
@onready var dash_cooldown_timer: Timer = $DashCooldownTimer

var facing: float = 1.0
var _jumps_used: int = 0
var _dash_ready: bool = true
var _dash_direction: float = 1.0
var _dead: bool = false

## Read-only compatibility accessors for scene level HUD code.
var current_health: int:
	get:
		return health_component.current_health

var max_health: int:
	get:
		return health_component.get_max_health()


func _ready() -> void:
	dash_timer.timeout.connect(_on_dash_timer_timeout)
	dash_cooldown_timer.timeout.connect(_on_dash_cooldown_timer_timeout)
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)
	health_component.invulnerability_changed.connect(_on_invulnerability_changed)
	attack_component.attack_started.connect(_on_attack_started)
	attack_component.phase_changed.connect(_on_attack_phase_changed)
	attack_component.hit_landed.connect(_on_hit_landed)
	inventory.weapon_changed.connect(_on_weapon_changed)
	inventory.inventory_changed.connect(_on_inventory_changed)
	pickup_component.inventory = inventory
	_apply_equipped_weapon()
	_update_body_color()


func get_max_health() -> int:
	return health_component.get_max_health()


func get_current_health() -> int:
	return health_component.current_health


func is_dead() -> bool:
	return _dead


func _physics_process(delta: float) -> void:
	if _dead:
		velocity = Vector2.ZERO
		return

	var move_axis := input_router.get_move_vector().x
	var movement_locked := attack_component.is_locking_movement()
	if movement_locked:
		# The attack owns the body, so no movement intent is issued at all.
		move_axis = 0.0

	if not movement_locked and absf(move_axis) > 0.08:
		facing = signf(move_axis)
		body_shape.scale.x = facing

	if is_on_floor():
		_jumps_used = 0
	if not is_on_floor() and dash_timer.is_stopped():
		velocity.y += GRAVITY * delta

	if dash_timer.is_stopped():
		velocity.x = move_axis * attributes.get_move_speed()
	else:
		velocity.x = _dash_direction * DASH_SPEED

	# A knockback in flight overrides the walk speed, so a pushed character
	# keeps sliding instead of stopping dead on the frame it is hit.
	var knockback := hit_component.get_knockback_velocity()
	if knockback != Vector2.ZERO:
		velocity.x = knockback.x
		if knockback.y < 0.0 and is_on_floor():
			velocity.y = knockback.y

	if not movement_locked and input_router.is_action_just_pressed(JUMP_ACTION) and _jumps_used < MAX_JUMPS:
		velocity.y = attributes.get_jump_velocity()
		if _jumps_used > 0:
			# The second jump is slightly weaker so double jumping stays a
			# situational tool instead of a free extra height.
			velocity.y *= 0.88
		_jumps_used += 1

	if input_router.is_action_just_pressed(ATTACK_ACTION) or input_router.is_action_just_pressed(ATTACK_ALT_ACTION):
		attack_component.request_attack(facing)
	if input_router.is_action_just_pressed(DASH_ACTION) and _dash_ready:
		_start_dash()
	if input_router.is_action_just_pressed(PICKUP_ACTION):
		pickup_component.try_pickup()
	_handle_quick_slot_input()

	_update_behavior_state(move_axis)
	move_and_slide()


## Turns the quick slot shortcuts into consumable uses. The slot index is the
## position of the shortcut, so key 1 uses the first consumable slot.
func _handle_quick_slot_input() -> void:
	for index in USE_ITEM_ACTIONS.size():
		if input_router.is_action_just_pressed(USE_ITEM_ACTIONS[index]):
			inventory.use_consumable(index)
			return


## Mirrors the movement intent into the behaviour state.
##
## The state module is the single authority. Movement and jumping only
## *request* a state through interrupt(), so a higher priority state such as
## 受击 or 倒地 is never overwritten by walking or falling. 待机 is written only
## as the fallback after our own movement state, never as a blanket reset.
func _update_behavior_state(move_axis: float) -> void:
	if attack_component.is_attacking():
		return
	var kind := state_component.get_behavior_kind()
	match kind:
		BehaviorState.Kind.HIT, BehaviorState.Kind.KNOCKBACK, BehaviorState.Kind.KNOCKDOWN, \
		BehaviorState.Kind.LAUNCH, BehaviorState.Kind.ATTACK:
			# Somebody with higher priority owns the body; do not fight it.
			return
	if not is_on_floor():
		if kind != BehaviorState.Kind.JUMP:
			state_component.interrupt(BehaviorState.Kind.JUMP)
		return
	if absf(move_axis) > 0.08:
		if kind != BehaviorState.Kind.MOVE:
			state_component.interrupt(BehaviorState.Kind.MOVE)
		return
	if kind == BehaviorState.Kind.MOVE or kind == BehaviorState.Kind.JUMP:
		# 待机 cannot outrank 移动 or 跳跃 on the priority table, so the
		# fallback back to idle is an explicit change. It is only safe
		# because the states above already returned for every state with a
		# higher priority than idle.
		state_component.change(BehaviorState.Kind.IDLE)


func _start_dash() -> void:
	_dash_ready = false
	_dash_direction = facing
	health_component.grant_invulnerability(DASH_DURATION + 0.08)
	dash_timer.start(DASH_DURATION)
	dash_cooldown_timer.start(DASH_COOLDOWN)
	dash_started.emit()
	_update_body_color()


func _on_dash_timer_timeout() -> void:
	velocity.x = 0.0


func _on_dash_cooldown_timer_timeout() -> void:
	_dash_ready = true


func _on_health_changed(current: int, maximum: int) -> void:
	health_changed.emit(current, maximum)
	_update_body_color()


func _on_died() -> void:
	_dead = true
	died.emit()
	_update_body_color()


func _on_invulnerability_changed(_active: bool) -> void:
	_update_body_color()


func _on_attack_started(move: AttackMoveDefinition, _index: int) -> void:
	attack_requested.emit(global_position, facing)
	_sync_attack_visual(move)


func _on_attack_phase_changed(phase: AttackComponent.Phase, move: AttackMoveDefinition) -> void:
	match phase:
		AttackComponent.Phase.ACTIVE:
			attack_box_visual.visible = true
			_sync_attack_visual(move)
		_:
			attack_box_visual.visible = false


func _on_hit_landed(outcome: HitOutcome) -> void:
	hit_landed.emit(outcome)


func _on_inventory_changed() -> void:
	inventory_changed.emit()


func _on_weapon_changed(definition: WeaponDefinition) -> void:
	_apply_equipped_weapon()
	weapon_changed.emit(definition)


## The attack component always fights with the weapon the inventory holds.
## With an empty weapon slot that is the bare fists, so dropping a weapon
## returns the character to the unarmed moves.
func _apply_equipped_weapon() -> void:
	attack_component.weapon = inventory.get_equipped_weapon()


## Keeps the placeholder attack shape on the same numbers as the hitbox, so
## what is drawn and what is tested cannot drift apart.
func _sync_attack_visual(move: AttackMoveDefinition) -> void:
	if move == null:
		return
	var size := move.hitbox_size
	attack_box_visual.polygon = PackedVector2Array([
		-size.x * 0.5, -size.y * 0.5,
		size.x * 0.5, -size.y * 0.5,
		size.x * 0.5, size.y * 0.5,
		-size.x * 0.5, size.y * 0.5,
	])
	var direction := signf(facing)
	if is_zero_approx(direction):
		direction = 1.0
	attack_box_visual.position = Vector2(move.hitbox_offset.x * direction, move.hitbox_offset.y)
	attack_box_visual.scale.x = direction


func _update_body_color() -> void:
	if _dead:
		body_shape.color = Color(0.18, 0.18, 0.22)
	elif health_component.is_invulnerable():
		body_shape.color = Color(0.55, 0.9, 1.0)
	elif health_component.current_health <= 2:
		body_shape.color = Color(1.0, 0.35, 0.28)
	else:
		body_shape.color = Color(0.24, 0.78, 0.92)
