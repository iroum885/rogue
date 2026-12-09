class_name PlayerCharacter
extends CharacterBody2D

signal health_changed(current: int, maximum: int)
signal died
signal attack_requested(attack_origin: Vector2, facing: float)
signal dash_started
signal hit_landed

const MOVE_SPEED: float = 300.0
const JUMP_VELOCITY: float = -560.0
const GRAVITY: float = 1500.0
const DASH_SPEED: float = 670.0
const DASH_DURATION: float = 0.18
const DASH_COOLDOWN: float = 0.55
const DASH_ACTION: StringName = &"dash"
const ATTACK_WINDUP: float = 0.16
const ATTACK_ACTIVE_TIME: float = 0.10
const ATTACK_RECOVERY: float = 0.28
const ATTACK_RANGE_X: float = 58.0
const ATTACK_HALF_HEIGHT: float = 27.0
const ATTACK_CENTER_X: float = 36.0
const ATTACK_CENTER_Y: float = -9.0
const ATTACK_HITSTOP: float = 0.045
const JUMP_ACTION: StringName = &"jump"
const MAX_JUMPS: int = 2
const INVULNERABILITY_TIME: float = 0.75

@onready var input_router: InputRouter = $InputRouter
@onready var body_shape: Polygon2D = $BodyShape
@onready var attack_arc: Polygon2D = $AttackArc
@onready var attack_hitbox: Polygon2D = $AttackHitbox
@onready var attack_phase_timer: Timer = $AttackPhaseTimer
@onready var dash_timer: Timer = $DashTimer
@onready var dash_cooldown_timer: Timer = $DashCooldownTimer
@onready var invulnerability_timer: Timer = $InvulnerabilityTimer

var max_health: int = 8
var current_health: int = 8
var facing: float = 1.0
var _jumps_used: int = 0
var _attack_ready: bool = true
var _attack_phase: int = 0
var _attack_facing: float = 1.0
var _dash_ready: bool = true
var _dash_direction: float = 1.0
var _dead: bool = false
var _invulnerable: bool = false


func _ready() -> void:
	attack_arc.visible = false
	attack_hitbox.visible = false
	attack_phase_timer.timeout.connect(_on_attack_phase_timer_timeout)
	dash_timer.timeout.connect(_on_dash_timer_timeout)
	dash_cooldown_timer.timeout.connect(_on_dash_cooldown_timeout)
	invulnerability_timer.timeout.connect(_on_invulnerability_timeout)
	_update_body_color()


func _physics_process(delta: float) -> void:
	if _dead:
		velocity = Vector2.ZERO
		return

	var move_axis := input_router.get_move_vector().x
	if absf(move_axis) > 0.08 and _attack_phase == 0:
		facing = signf(move_axis)
		body_shape.scale.x = facing

	if is_on_floor():
		_jumps_used = 0
	if not is_on_floor() and dash_timer.is_stopped():
		velocity.y += GRAVITY * delta

	if dash_timer.is_stopped():
		velocity.x = move_axis * MOVE_SPEED
	else:
		velocity.x = _dash_direction * DASH_SPEED

	if input_router.is_action_just_pressed(JUMP_ACTION) and _jumps_used < MAX_JUMPS:
		velocity.y = JUMP_VELOCITY if _jumps_used == 0 else JUMP_VELOCITY * 0.88
		_jumps_used += 1

	if input_router.is_action_just_pressed(&"primary_attack") or input_router.is_action_just_pressed(&"attack_alt"):
		_perform_attack()
	if input_router.is_action_just_pressed(DASH_ACTION) and _dash_ready:
		_start_dash()

	move_and_slide()


func take_damage(amount: int) -> void:
	if _dead or _invulnerable or amount <= 0:
		return
	current_health = maxi(current_health - amount, 0)
	_invulnerable = true
	invulnerability_timer.start(INVULNERABILITY_TIME)
	_update_body_color()
	health_changed.emit(current_health, max_health)
	if current_health == 0:
		_dead = true
		died.emit()


func _perform_attack() -> void:
	if not _attack_ready or _dead:
		return
	_attack_ready = false
	_attack_phase = 1
	_attack_facing = facing
	attack_arc.position = Vector2(ATTACK_CENTER_X * _attack_facing, ATTACK_CENTER_Y)
	attack_hitbox.position = Vector2(ATTACK_CENTER_X * _attack_facing, ATTACK_CENTER_Y)
	attack_arc.scale.x = 1.0
	attack_hitbox.scale.x = 1.0
	attack_arc.color = Color(1.0, 0.38, 0.25, 0.58)
	attack_hitbox.color = Color(1.0, 0.24, 0.18, 0.16)
	attack_arc.visible = true
	attack_hitbox.visible = true
	attack_phase_timer.start(ATTACK_WINDUP)


func _on_attack_phase_timer_timeout() -> void:
	if _attack_phase == 1:
		_attack_phase = 2
		attack_arc.color = Color(1.0, 0.9, 0.42, 0.9)
		attack_hitbox.color = Color(0.35, 1.0, 0.58, 0.3)
		attack_requested.emit(global_position, _attack_facing)
		attack_phase_timer.start(ATTACK_ACTIVE_TIME)
	elif _attack_phase == 2:
		_attack_phase = 3
		attack_arc.visible = false
		attack_hitbox.visible = false
		velocity.x = -_attack_facing * 28.0
		attack_phase_timer.start(ATTACK_RECOVERY)
	elif _attack_phase == 3:
		_attack_phase = 0
		_attack_ready = true


func _start_dash() -> void:
	_dash_ready = false
	_dash_direction = facing
	_invulnerable = true
	dash_timer.start(DASH_DURATION)
	dash_cooldown_timer.start(DASH_COOLDOWN)
	invulnerability_timer.start(DASH_DURATION + 0.08)
	dash_started.emit()
	_update_body_color()


func _update_body_color() -> void:
	if _dead:
		body_shape.color = Color(0.18, 0.18, 0.22)
	elif _invulnerable:
		body_shape.color = Color(0.55, 0.9, 1.0)
	elif current_health <= 2:
		body_shape.color = Color(1.0, 0.35, 0.28)
	else:
		body_shape.color = Color(0.24, 0.78, 0.92)


func _on_dash_timer_timeout() -> void:
	velocity.x = 0.0


func _on_dash_cooldown_timeout() -> void:
	_dash_ready = true


func _on_invulnerability_timeout() -> void:
	_invulnerable = false
	_update_body_color()
