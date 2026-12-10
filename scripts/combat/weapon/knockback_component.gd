class_name KnockbackComponent
extends Node2D

## Knockback profile and buffer.
##
## The same class serves both ends of a knockback, because both ends tune the
## same kind of number:
##
## - mounted on a **weapon instance** it is the sender profile: it scales the
##   impulse an attack move declares, so "how hard does this weapon hit" is
##   weapon data instead of a formula hidden in the attack component;
## - mounted on a **character** it is the receiver buffer: it accumulates the
##   impulses that landed on that character and decays them over time.
##
## Keeping the receiver separate from the character controller matters because
## the controller rewrites velocity.x every frame; without a buffer the push
## would be erased on the next frame. The controller reads get_velocity() and
## adds it on top of its own movement.
##
## The component never writes a transform directly and never touches health:
## it only holds an impulse.

## Sender side: scales the impulse this weapon applies.
@export var multiplier: float = 1.0
## Sender side: impulses shorter than this are raised to it. 0 disables it.
@export var minimum_impulse: float = 0.0
## Receiver side: fraction of the remaining impulse removed per second.
@export var decay_per_sec: float = 7.5
## Receiver side: impulses below this are treated as finished, in px/s.
@export var stop_threshold: float = 8.0

var _velocity: Vector2 = Vector2.ZERO


func _process(delta: float) -> void:
	if _velocity == Vector2.ZERO:
		return
	advance(delta)


# --- Sender side -----------------------------------------------------------

## Returns the impulse the weapon actually applies.
func scale_impulse(impulse: Vector2) -> Vector2:
	var scaled := impulse * multiplier
	if minimum_impulse <= 0.0 or scaled.length() >= minimum_impulse:
		return scaled
	if is_zero_approx(scaled.length()):
		return scaled
	return scaled.normalized() * minimum_impulse


# --- Receiver side ---------------------------------------------------------

## Adds one impulse to the pending knockback of this character.
func apply(impulse: Vector2) -> void:
	_velocity += impulse


## Current knockback velocity in px/s. Callers add this to their own velocity.
func get_velocity() -> Vector2:
	return _velocity


func is_active() -> bool:
	return _velocity != Vector2.ZERO


## Clears any pending knockback, for example on death or on a teleport.
func clear() -> void:
	_velocity = Vector2.ZERO


## Decays the pending knockback. Called from _process, and directly by tests.
func advance(delta: float) -> void:
	if delta <= 0.0 or _velocity == Vector2.ZERO:
		return
	var damping := clampf(1.0 - decay_per_sec * delta, 0.0, 1.0)
	_velocity *= damping
	if _velocity.length() < stop_threshold:
		_velocity = Vector2.ZERO
