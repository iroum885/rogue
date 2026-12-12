class_name ScreenShake
extends Camera2D

## Shakes the camera when something hits hard.
##
## The strength comes from the attack that caused the hit: the move data
## carries a shake_strength, so a heavy attack shakes the screen harder than
## a light one and the numbers stay in one place instead of being scattered
## through the feedback code.
##
## The shake is an offset on the camera and not a move of the camera itself,
## so the view always returns to exactly where it was.

## The highest offset the shake may reach, in pixels.
@export var max_offset: float = 20.0
## How fast the shake dies out. Higher means a shorter shake.
@export var decay: float = 6.0
## Below this strength the shake stops instead of jittering forever.
@export var rest_threshold: float = 0.05

## The strength of the shake that is running right now.
var _strength: float = 0.0


## Starts a shake. A shake that is already running is never made stronger
## than the new one, so a flurry of hits cannot turn the screen unreadable.
func add_shake(strength: float) -> void:
	if strength <= 0.0:
		return
	_strength = maxf(_strength, strength)


## The strength of the shake that is running right now.
func get_shake_strength() -> float:
	return _strength


func _process(delta: float) -> void:
	if _strength <= 0.0:
		if offset != Vector2.ZERO:
			offset = Vector2.ZERO
		return
	# The strength falls off faster the stronger it is, so a heavy hit
	# rings for a moment instead of ending abruptly.
	_strength = maxf(0.0, _strength - decay * delta * maxf(_strength, 1.0))
	if _strength <= rest_threshold:
		_strength = 0.0
		offset = Vector2.ZERO
		return
	var amount := minf(_strength, max_offset)
	offset = Vector2(
		randf_range(-amount, amount),
		randf_range(-amount, amount)
	)
