class_name CharacterAnimationSet
extends Resource

## One look of a character: the sprite frames and the names that map the
## combat state onto the animations.
##
## A character can have more than one look.  The player changes with the
## equipped weapon, and every look brings its own sprite frames and its own
## animation names.  The set is plain data: the animator reads it, nothing
## writes back into it.

## The identity of the look, for logs and tests.
@export var id: StringName = &""
## The weapon this look belongs to.  An empty id is the fallback look, used
## when no look matches the equipped weapon.
@export var weapon_id: StringName = &""
## The frames of the look.
@export var sprite_frames: SpriteFrames
## Behaviour state name to animation name.  The behaviour state names are
## the ones CharacterAnimator.STATE_NAMES maps the behaviour kinds to.
@export var state_animations: Dictionary = {}
## Move id to animation name.  The attack animations are driven by the
## attack phase, not by their own clock.
@export var move_animations: Dictionary = {}
