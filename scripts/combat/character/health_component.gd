class_name HealthComponent
extends Node

## Owns hit points, death and the post-hit invulnerability window.
##
## Damage only ever arrives through this component. It does not know about
## hit boxes, weapons or state machines; the caller (HitComponent) decides what
## a hit means in gameplay terms.

signal health_changed(current: int, maximum: int)
signal damaged(amount: int)
signal healed(amount: int)
signal died
signal invulnerability_changed(active: bool)

@export var attributes: AttributesComponent
@export var max_health_override: int = 0
## Seconds of invulnerability granted after taking damage. Zero disables it.
@export var post_hit_invulnerability_sec: float = 0.0

var current_health: int = 0
var _dead: bool = false
var _invulnerable: bool = false
var _invulnerable_remaining: float = 0.0
var _attributes_resolved: bool = false


func _ready() -> void:
	if attributes == null:
		attributes = _find_attributes()
	_refill_health()


## Starts a fresh run: restores full health and clears death and invulnerability.
func reset() -> void:
	_dead = false
	_set_invulnerable(false)
	_refill_health()


func get_max_health() -> int:
	if max_health_override > 0:
		return max_health_override
	if attributes != null:
		return attributes.get_max_health()
	return 8


func is_dead() -> bool:
	return _dead


func is_invulnerable() -> bool:
	return _invulnerable


func invulnerable_remaining() -> float:
	return _invulnerable_remaining


func health_ratio() -> float:
	var maximum := get_max_health()
	if maximum <= 0:
		return 0.0
	return clampf(float(current_health) / float(maximum), 0.0, 1.0)


## Grants invulnerability for a fixed duration without dealing damage.
func grant_invulnerability(duration_sec: float) -> void:
	if duration_sec <= 0.0:
		return
	_invulnerable_remaining = maxf(_invulnerable_remaining, duration_sec)
	_set_invulnerable(true)


## Applies damage and returns how much was actually removed.
## Zero is returned for a dead or invulnerable target, so callers do not have
## to pre-check those cases.
func apply_damage(amount: int) -> int:
	if _dead or _invulnerable or amount <= 0:
		return 0
	current_health = maxi(current_health - amount, 0)
	damaged.emit(amount)
	health_changed.emit(current_health, get_max_health())
	if post_hit_invulnerability_sec > 0.0:
		grant_invulnerability(post_hit_invulnerability_sec)
	if current_health == 0:
		_dead = true
		died.emit()
	return amount


func heal(amount: int) -> int:
	if _dead or amount <= 0:
		return 0
	var maximum := get_max_health()
	var applied := mini(amount, maximum - current_health)
	if applied <= 0:
		return 0
	current_health += applied
	healed.emit(applied)
	health_changed.emit(current_health, maximum)
	return applied


## Applies damage expressed as a fraction of maximum health (bleed).
func apply_ratio_damage(ratio: float) -> int:
	if ratio <= 0.0:
		return 0
	var amount := int(round(float(get_max_health()) * ratio))
	amount = maxi(amount, 1)
	return apply_damage(amount)


func _process(delta: float) -> void:
	if not _invulnerable:
		return
	_invulnerable_remaining -= delta
	if _invulnerable_remaining <= 0.0:
		_invulnerable_remaining = 0.0
		_set_invulnerable(false)


func _set_invulnerable(active: bool) -> void:
	if _invulnerable == active:
		return
	_invulnerable = active
	invulnerability_changed.emit(active)


func _refill_health() -> void:
	current_health = get_max_health()
	health_changed.emit(current_health, get_max_health())


func _find_attributes() -> AttributesComponent:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is AttributesComponent:
			return child
	return null
