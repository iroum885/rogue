class_name GruntEnemy
extends CharacterBody2D

## Basic melee enemy built from the same combat components as the player.
##
## The AI only decides when to start an attack and where to walk; the attack
## state machine, hit detection, damage and behaviour state all come from the
## shared components.

signal died
signal attack_started

const GRAVITY: float = 1400.0
const ATTACK_COOLDOWN: float = 1.15
## Distance at which the AI commits to an attack.
const ATTACK_TRIGGER_RANGE_X: float = 42.0
const ATTACK_TRIGGER_RANGE_Y: float = 31.0
## Seconds the body keeps the hit flash colour.
const FLASH_DURATION: float = 0.24
## Seconds the body takes to fade out after it dies.
const DISSOLVE_DURATION: float = 0.32

@onready var body_shape: Polygon2D = $BodyShape
@onready var sprite: AnimatedSprite2D = $BodyShape/Sprite
@onready var eye: Polygon2D = $BodyShape/Eye
@onready var animator: CharacterAnimator = $CharacterAnimator
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var state_component: StateComponent = $StateComponent
@onready var attributes: AttributesComponent = $AttributesComponent
@onready var health_component: HealthComponent = $HealthComponent
@onready var hit_component: HitComponent = $HitComponent
@onready var attack_component: AttackComponent = $AttackComponent

var player: PlayerCharacter
var is_alive: bool = true
var _wave: int = 1
var _attack_cooldown_remaining: float = 0.0
var _face_direction: float = -1.0
var _flash_remaining: float = 0.0

## Scene level compatibility accessor.
var current_health: int:
	get:
		return health_component.current_health

var max_health: int:
	get:
		return health_component.get_max_health()


func _ready() -> void:
	health_component.died.connect(_on_died)
	health_component.health_changed.connect(_on_health_changed)
	health_component.invulnerability_changed.connect(_on_invulnerability_changed)
	attack_component.attack_started.connect(_on_attack_started)
	# The eye is a hint for the placeholder body.  The sprite shows the face
	# on its own, so the eye only stays for a character without art.
	if animator != null and animator.has_sprite():
		eye.visible = false
	_set_body_color(Color(0.93, 0.32, 0.35), Color(1, 1, 1))


func setup(target: PlayerCharacter, wave: int) -> void:
	player = target
	_wave = wave
	# Wave scaling lives in the AI, not in the shared character definition.
	health_component.max_health_override = 2 + mini(wave, 4)
	health_component.reset()


func _physics_process(delta: float) -> void:
	_update_flash(delta)

	if not is_alive or not is_instance_valid(player) or player.is_dead():
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		_apply_gravity(delta)
		move_and_slide()
		return

	_apply_gravity(delta)

	# A stunned or knocked down character does not act; the state module owns
	# that decision, the AI only reads it.
	if state_component.get_behavior_kind() in [
		BehaviorState.Kind.HIT,
		BehaviorState.Kind.KNOCKBACK,
		BehaviorState.Kind.KNOCKDOWN,
		BehaviorState.Kind.LAUNCH,
	]:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		_apply_knockback(delta)
		move_and_slide()
		return

	if _attack_cooldown_remaining > 0.0:
		_attack_cooldown_remaining -= delta

	var toward_player := signf(player.global_position.x - global_position.x)
	var horizontal_distance := absf(player.global_position.x - global_position.x)
	var vertical_distance := absf(player.global_position.y - global_position.y)

	if attack_component.is_attacking():
		velocity.x = 0.0
	elif horizontal_distance > ATTACK_TRIGGER_RANGE_X or vertical_distance > ATTACK_TRIGGER_RANGE_Y:
		velocity.x = toward_player * attributes.get_move_speed()
		if not is_zero_approx(toward_player):
			_face_direction = toward_player
			body_shape.scale.x = toward_player
	elif _attack_cooldown_remaining <= 0.0:
		_start_attack(toward_player)
		velocity.x = 0.0
	else:
		velocity.x = 0.0

	move_and_slide()


func _start_attack(direction: float) -> void:
	if is_zero_approx(direction):
		direction = _face_direction
	_face_direction = direction
	body_shape.scale.x = direction
	if attack_component.request_attack(direction):
		_attack_cooldown_remaining = ATTACK_COOLDOWN


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	else:
		velocity.y = 0.0


## Adds the pending knockback of this character to its own movement. The
## knockback component decays on its own, so the character only has to read
## the current velocity.
func _apply_knockback(_delta: float) -> void:
	var knockback := hit_component.get_knockback_velocity()
	if knockback == Vector2.ZERO:
		return
	velocity.x = knockback.x
	if knockback.y < 0.0 and is_on_floor():
		velocity.y = knockback.y


func _update_flash(delta: float) -> void:
	if _flash_remaining <= 0.0:
		return
	_flash_remaining -= delta
	if _flash_remaining <= 0.0 and is_alive:
		_set_body_color(Color(0.93, 0.32, 0.35), Color(1, 1, 1))


func _on_attack_started(_move: AttackMoveDefinition, _index: int) -> void:
	attack_started.emit()


func _on_health_changed(_current: int, _maximum: int) -> void:
	if not is_alive:
		return
	_flash_remaining = FLASH_DURATION
	_set_body_color(Color(1.0, 0.92, 0.62), Color(1.0, 0.92, 0.62))


func _on_invulnerability_changed(active: bool) -> void:
	if not active and is_alive and _flash_remaining <= 0.0:
		_set_body_color(Color(0.93, 0.32, 0.35), Color(1, 1, 1))


## The body colour of the placeholder body and the tint of the sprite.
##
## The sprite carries its own colours, so it only takes a tint: white while
## the enemy is alive, the flash colour while it is hit, and a dark tint
## while it dissolves.
##
## The placeholder body keeps its place once the sprite draws the enemy: it
## still carries the facing mirror, but it turns transparent.
func _set_body_color(body_color: Color, tint: Color) -> void:
	if sprite != null and animator != null and animator.has_sprite():
		body_color.a = 0.0
	body_shape.color = body_color
	if sprite != null:
		sprite.modulate = tint


func _on_died() -> void:
	is_alive = false
	collision_shape.set_deferred("disabled", true)
	# The corpse must not keep fighting and must not take part in the
	# collision any more: the attack is torn down and the hurtbox stops
	# offering itself to the hitboxes of the other characters.
	attack_component.cancel()
	hit_component.close_hitbox()
	hurtbox.set_deferred("monitorable", false)
	died.emit()
	_start_dissolve()


## The body fades out instead of disappearing in the same frame, so the
## death is readable. The enemy stays in the room until the fade is over,
## which also gives the wave clear a moment to breathe.
func _start_dissolve() -> void:
	_set_body_color(Color(0.18, 0.16, 0.22, 0.9), Color(0.3, 0.28, 0.34, 0.9))
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(body_shape, "modulate:a", 0.0, DISSOLVE_DURATION)
	tween.tween_property(
		body_shape, "position:y", body_shape.position.y - 16.0, DISSOLVE_DURATION
	)
	tween.chain().tween_callback(queue_free)
