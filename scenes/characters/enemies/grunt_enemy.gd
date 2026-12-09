class_name GruntEnemy
extends CharacterBody2D

signal died

const MOVE_SPEED: float = 86.0
const GRAVITY: float = 1400.0
const ATTACK_RANGE_X: float = 42.0
const ATTACK_HALF_HEIGHT: float = 31.0
const ATTACK_WINDUP: float = 0.52
const ATTACK_ACTIVE_TIME: float = 0.14
const ATTACK_RECOVERY: float = 0.54
const ATTACK_COOLDOWN: float = 1.15
const CONTACT_DAMAGE: int = 1
const HIT_STUN_TIME: float = 0.24
const INVULNERABILITY_TIME: float = 0.24

@onready var body_shape: Polygon2D = $BodyShape
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var attack_timer: Timer = $AttackTimer
@onready var attack_phase_timer: Timer = $AttackPhaseTimer
@onready var warning_arc: Polygon2D = $AttackWarning
@onready var flash_timer: Timer = $FlashTimer
@onready var hit_stun_timer: Timer = $HitStunTimer

var player: PlayerCharacter
var max_health: int = 3
var current_health: int = 3
var is_alive: bool = true
var _wave: int = 1
var _invulnerable: bool = false
var _attack_phase: int = 0
var _attack_direction: float = -1.0
var _hit_stunned: bool = false


func _ready() -> void:
	attack_timer.timeout.connect(_on_attack_timer_timeout)
	attack_phase_timer.timeout.connect(_on_attack_phase_timer_timeout)
	flash_timer.timeout.connect(_on_flash_timer_timeout)
	hit_stun_timer.timeout.connect(_on_hit_stun_timeout)
	warning_arc.visible = false


func setup(target: PlayerCharacter, wave: int) -> void:
	player = target
	_wave = wave
	max_health = 2 + mini(wave, 4)
	current_health = max_health


func _physics_process(delta: float) -> void:
	if not is_alive or not is_instance_valid(player) or player.current_health <= 0:
		velocity.x = move_toward(velocity.x, 0.0, MOVE_SPEED * delta)
		return

	if not is_on_floor():
		velocity.y += GRAVITY * delta
	else:
		velocity.y = 0.0

	if _hit_stunned:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		move_and_slide()
		return

	var toward_player := signf(player.global_position.x - global_position.x)
	var horizontal_distance := absf(player.global_position.x - global_position.x)
	var vertical_distance := absf(player.global_position.y - global_position.y)
	if _attack_phase != 0:
		velocity.x = 0.0
	elif horizontal_distance > ATTACK_RANGE_X or vertical_distance > ATTACK_HALF_HEIGHT:
		velocity.x = toward_player * MOVE_SPEED
		if toward_player != 0.0:
			body_shape.scale.x = toward_player
	elif attack_timer.is_stopped():
		_begin_attack(toward_player)
	else:
		velocity.x = 0.0

	move_and_slide()


func take_damage(amount: int, hit_direction: float) -> void:
	if not is_alive or _invulnerable or amount <= 0:
		return
	current_health -= amount
	_invulnerable = true
	_hit_stunned = true
	velocity = Vector2(hit_direction * 300.0, -95.0)
	warning_arc.visible = false
	_attack_phase = 0
	attack_phase_timer.stop()
	hit_stun_timer.start(HIT_STUN_TIME)
	body_shape.color = Color(1.0, 0.92, 0.62)
	flash_timer.start(INVULNERABILITY_TIME)
	if current_health <= 0:
		is_alive = false
		collision_shape.set_deferred("disabled", true)
		body_shape.color = Color(0.18, 0.16, 0.22, 0.45)
		_despawn_after_death()


func _despawn_after_death() -> void:
	died.emit()
	queue_free()


func _begin_attack(direction: float) -> void:
	if not is_alive or _attack_phase != 0:
		return
	_attack_phase = 1
	_attack_direction = direction if not is_zero_approx(direction) else -body_shape.scale.x
	body_shape.scale.x = _attack_direction
	attack_timer.start(ATTACK_COOLDOWN)
	attack_phase_timer.start(ATTACK_WINDUP)
	warning_arc.position = Vector2(_attack_direction * ATTACK_RANGE_X * 0.5, 0.0)
	warning_arc.scale.x = 1.0
	warning_arc.color = Color(1.0, 0.12, 0.16, 0.34)
	warning_arc.visible = true


func _on_attack_timer_timeout() -> void:
	if not is_alive or _hit_stunned:
		return
	if _attack_phase == 1:
		_attack_phase = 2
		warning_arc.color = Color(1.0, 0.46, 0.18, 0.6)
		attack_phase_timer.start(ATTACK_ACTIVE_TIME)
	elif _attack_phase == 2:
		if is_instance_valid(player):
			var offset := player.global_position - global_position
			var forward_distance := offset.x * _attack_direction
			var in_front := forward_distance >= -8.0 and forward_distance <= ATTACK_RANGE_X
			var in_height := absf(offset.y) <= ATTACK_HALF_HEIGHT
			if in_front and in_height:
				player.take_damage(CONTACT_DAMAGE)
			_attack_phase = 3
			warning_arc.visible = false
			attack_phase_timer.start(ATTACK_RECOVERY)
	elif _attack_phase == 3:
		_attack_phase = 0


func _on_attack_phase_timer_timeout() -> void:
	_on_attack_timer_timeout()


func _on_hit_stun_timeout() -> void:
	_hit_stunned = false


func _on_flash_timer_timeout() -> void:
	_invulnerable = false
	if is_alive:
		body_shape.color = Color(0.93, 0.32, 0.35)
