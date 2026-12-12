class_name CharacterAnimator
extends Node

## Drives the character sprite from the combat state.
##
## The animator is the only place that decides which frame is on screen.  The
## behaviour state picks the animation; an attack drives its animation from
## the attack phase instead of from its own clock, so the strike pose is on
## screen exactly while the hitbox is open.  That matters because the wind-up
## can be shortened by an attribute: a baked animation would drift away from
## the hitbox, a phase driven one cannot.
##
## The component only observes the state, the attack and the inventory.  It
## never changes them.

## The behaviour state names the animation sets are keyed by.
const STATE_NAMES: Dictionary = {
	BehaviorState.Kind.IDLE: &"idle",
	BehaviorState.Kind.MOVE: &"move",
	BehaviorState.Kind.JUMP: &"jump",
	BehaviorState.Kind.ATTACK: &"attack",
	BehaviorState.Kind.HIT: &"hit",
	BehaviorState.Kind.KNOCKDOWN: &"knockdown",
	BehaviorState.Kind.LAUNCH: &"launch",
	BehaviorState.Kind.READY: &"ready",
	BehaviorState.Kind.KNOCKBACK: &"knockback",
}

## How many pixels above the bottom of a frame the character stands.
## It has to match GROUND_MARGIN in tools/build_sprite_sheets.gd.
const GROUND_MARGIN: int = 2

@export var sprite: AnimatedSprite2D
## The path to the sprite, relative to the animator.  The sprite sits under
## the placeholder body, so it is not a sibling of the animator and cannot be
## found by looking at the siblings.
@export var sprite_path: NodePath
@export var state_component: StateComponent
@export var attack_component: AttackComponent
@export var inventory: InventoryComponent
## The looks this character has.  The one whose weapon matches the equipped
## weapon wins; the look without a weapon id is the fallback.
@export var animation_sets: Array[CharacterAnimationSet] = []

var _current_set: CharacterAnimationSet = null
var _inventory_connected: bool = false


func _ready() -> void:
	if sprite == null and sprite_path != NodePath():
		sprite = get_node_or_null(sprite_path) as AnimatedSprite2D
	if sprite == null:
		sprite = _find_sibling(AnimatedSprite2D) as AnimatedSprite2D
	if state_component == null:
		state_component = _find_sibling(StateComponent)
	if attack_component == null:
		attack_component = _find_sibling(AttackComponent)
	if inventory == null:
		inventory = _find_sibling(InventoryComponent)
	_connect_inventory()
	_select_set(_equipped_weapon_id())
	_apply_anchor()


func _process(_delta: float) -> void:
	update_animation()


## Picks the frame for the current state.  Tests call it directly so the
## frame does not depend on the frame rate.
func update_animation() -> void:
	if sprite == null or sprite.sprite_frames == null or _current_set == null:
		return
	if attack_component != null and attack_component.is_attacking():
		_update_attack_frame()
		return
	_update_state_frame()


## The look the character is showing right now.
func get_current_set() -> CharacterAnimationSet:
	return _current_set


## True when the character has sprite frames to show.
##
## A character without art keeps the placeholder body, so the scenes use this
## to decide whether the placeholder is still needed.
func has_sprite() -> bool:
	return sprite != null and sprite.sprite_frames != null and _current_set != null


## The animation the character is showing right now.
func get_current_animation() -> StringName:
	return sprite.animation if sprite != null else &""


## The frame the character is showing right now.
func get_current_frame() -> int:
	return sprite.frame if sprite != null else 0


# --- Frame selection -------------------------------------------------------

## Plays the animation of the current behaviour state.
##
## The animation is only restarted when it changes, so a one-shot animation
## such as the hit reaction holds its last frame until the state moves on.
func _update_state_frame() -> void:
	var kind := BehaviorState.Kind.IDLE
	if state_component != null:
		kind = state_component.get_behavior_kind()
	var name := _animation_for_state(kind)
	if name == &"" or not sprite.sprite_frames.has_animation(name):
		name = &"idle"
	if not sprite.sprite_frames.has_animation(name):
		return
	if sprite.animation != name:
		sprite.play(name)


## Shows the attack frame that belongs to the current attack phase.
##
## The frames of an attack are split over the three phases in proportion to
## the phase lengths, so the strike frame is the one on screen while the
## hitbox is open.
func _update_attack_frame() -> void:
	var move := attack_component.get_current_move()
	if move == null:
		return
	var name: StringName = _current_set.move_animations.get(move.id, &"")
	if name == &"" or not sprite.sprite_frames.has_animation(name):
		return
	var frames := sprite.sprite_frames.get_frame_count(name)
	if frames <= 0:
		return
	var index := _attack_frame(move, frames)
	if sprite.animation != name:
		sprite.animation = name
	sprite.pause()
	sprite.frame = clampi(index, 0, frames - 1)


## The frame of the attack that belongs to the current phase.
func _attack_frame(move: AttackMoveDefinition, frames: int) -> int:
	var windup := attack_component.get_windup_duration_sec()
	var active := move.active_sec
	var recovery := move.recovery_sec
	var total := windup + active + recovery
	if total <= 0.0:
		return 0
	# The frames of the wind-up and of the active phase are split in the
	# proportion of the phase lengths, but every phase keeps at least one
	# frame: a short wind-up must not swallow the strike frame.
	var windup_end := clampi(int(round(float(frames) * windup / total)), 1, maxi(frames - 2, 1))
	var active_end := clampi(
		int(round(float(frames) * (windup + active) / total)),
		windup_end + 1, maxi(frames - 1, windup_end + 1))
	match attack_component.phase:
		AttackComponent.Phase.WINDUP:
			return _phase_frame(0, windup_end, attack_component.get_phase_elapsed_sec(), windup)
		AttackComponent.Phase.ACTIVE:
			return _phase_frame(windup_end, active_end, attack_component.get_phase_elapsed_sec(), active)
		AttackComponent.Phase.RECOVERY:
			return _phase_frame(active_end, frames, attack_component.get_phase_elapsed_sec(), recovery)
	return 0


## The frame inside one phase, advanced with the phase clock.
func _phase_frame(start: int, end: int, elapsed: float, duration: float) -> int:
	var count := end - start
	if count <= 1:
		return start
	if duration <= 0.0:
		return start
	var progress := clampf(elapsed / duration, 0.0, 0.999)
	return start + clampi(int(float(count) * progress), 0, count - 1)


## The animation of a behaviour state, read from the current look.
func _animation_for_state(kind: BehaviorState.Kind) -> StringName:
	var key: StringName = STATE_NAMES.get(kind, &"")
	if key == &"":
		return &""
	return _current_set.state_animations.get(key, &"")


# --- Look switching --------------------------------------------------------

## Connects to the inventory so a weapon change swaps the look.
func _connect_inventory() -> void:
	if inventory == null or _inventory_connected:
		return
	_inventory_connected = true
	inventory.weapon_changed.connect(_on_weapon_changed)


func _on_weapon_changed(definition: WeaponDefinition) -> void:
	var weapon_id: StringName = &"" if definition == null else definition.id
	_select_set(weapon_id)
	update_animation()


## The id of the equipped weapon, empty when there is none.
func _equipped_weapon_id() -> StringName:
	if inventory == null:
		return &""
	var weapon := inventory.get_equipped_weapon()
	if weapon == null:
		return &""
	return weapon.id


## Shows the look that belongs to a weapon, or the fallback look.
func _select_set(weapon_id: StringName) -> void:
	var chosen: CharacterAnimationSet = null
	for candidate in animation_sets:
		if candidate.weapon_id == weapon_id:
			chosen = candidate
			break
	if chosen == null:
		for candidate in animation_sets:
			if candidate.weapon_id == &"":
				chosen = candidate
				break
	if chosen == null or chosen == _current_set:
		return
	_current_set = chosen
	if sprite != null:
		sprite.sprite_frames = chosen.sprite_frames
	_apply_anchor()


## Puts the character's feet on the character's origin.
##
## The frames are anchored on their bottom, so the sprite is moved up by the
## height of the frame minus the ground margin.
func _apply_anchor() -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var names := sprite.sprite_frames.get_animation_names()
	if names.is_empty():
		return
	var size := sprite.sprite_frames.get_frame_texture(names[0], 0).get_size()
	sprite.centered = false
	sprite.position = Vector2(-size.x * 0.5, -(size.y - GROUND_MARGIN))


func _find_sibling(type: Variant) -> Variant:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is Node and is_instance_of(child, type):
			return child
	return null
