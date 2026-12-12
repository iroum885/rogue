extends SceneTree

## Checks the character animation: the generated sprite sets, the mapping of
## the behaviour state onto the animations and the attack frames that follow
## the attack phase.
##
## The attack frames are the part that can drift.  The wind-up can be
## shortened by an attribute, so an animation that runs on its own clock
## would show the strike pose at the wrong time.  The checks drive the phases
## by hand and read the frame the animator picked, so a baked animation
## fails here.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/combat/character_animator_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player/player_character.tscn")
const GRUNT_SCENE: PackedScene = preload("res://scenes/characters/enemies/grunt_enemy.tscn")
const IRON_SWORD: WeaponDefinition = preload("res://data/weapons/iron_sword.tres")

## The animation names and their frame counts, per look.
const EXPECTED_ANIMATIONS: Dictionary = {
	"res://assets/sprites/characters/player/player_bare_fists_set.tres": {
		"idle": 4, "run": 6, "jump": 4, "dash": 3, "hit": 2,
		"knockdown": 3, "death": 2, "attack_a": 4, "attack_b": 4, "attack_c": 4,
	},
	"res://assets/sprites/characters/player/player_iron_sword_set.tres": {
		"idle": 4, "run": 6, "jump": 4, "dash": 3, "hit": 2,
		"knockdown": 3, "death": 2, "attack_a": 4, "attack_b": 4, "attack_c": 4,
	},
	"res://assets/sprites/characters/enemies/grunt/grunt_set.tres": {
		"idle": 4, "walk": 6, "hit": 2, "knockdown": 3, "death": 2, "claw": 4,
	},
}

const SET_PATHS: Array = [
	"res://assets/sprites/characters/player/player_bare_fists_set.tres",
	"res://assets/sprites/characters/player/player_iron_sword_set.tres",
	"res://assets/sprites/characters/enemies/grunt/grunt_set.tres",
]

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)


func _finish() -> void:
	if _failures == 0:
		print("character animator tests: %d checks passed" % _checks)
		quit(0)
		return
	printerr("character animator tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _run() -> void:
	await _check_sprite_sets()
	await _check_state_mapping()
	await _check_attack_frames()
	await _check_shortened_windup()
	await _check_weapon_swap()
	_finish()


# --- The generated sprite sets ---------------------------------------------

func _check_sprite_sets() -> void:
	for path in SET_PATHS:
		var set := load(path) as CharacterAnimationSet
		_check(set != null, "%s is reachable" % path)
		if set == null:
			continue
		var key := String(path)
		var expected: Dictionary = EXPECTED_ANIMATIONS.get(key, {})
		_check(not expected.is_empty(), "%s has an expected frame count" % path)
		_check(set.sprite_frames != null, "%s brings sprite frames" % path)
		if set.sprite_frames == null:
			continue
		for animation in expected:
			_check(
				set.sprite_frames.has_animation(animation),
				"%s has the animation %s" % [path, animation])
			if not set.sprite_frames.has_animation(animation):
				continue
			_check(
				set.sprite_frames.get_frame_count(animation) == int(expected[animation]),
				"%s has %d frames of %s" % [path, int(expected[animation]), animation])
		_check_background_is_gone(set, path)


## The background has to be gone, otherwise the character stands in a
## coloured rectangle.
func _check_background_is_gone(set: CharacterAnimationSet, path: String) -> void:
	var frames := set.sprite_frames
	if frames == null:
		return
	var names := frames.get_animation_names()
	if names.is_empty():
		return
	var texture := frames.get_frame_texture(names[0], 0)
	_check(texture != null, "%s has a texture for %s" % [path, names[0]])
	if texture == null:
		return
	var image := texture.get_image()
	_check(image != null, "the texture of %s can be read back" % path)
	if image == null:
		return
	var transparent := 0
	var opaque := 0
	var samples := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var alpha := image.get_pixel(x, y).a
			samples += 1
			if alpha < 0.06:
				transparent += 1
			elif alpha > 0.94:
				opaque += 1
	_check(
		float(transparent) / float(samples) > 0.4,
		"the background of %s is gone" % path)
	_check(
		float(opaque) / float(samples) > 0.05,
		"%s carries the character" % path)


# --- The behaviour state maps onto the animations --------------------------

func _check_state_mapping() -> void:
	var player_set := load(SET_PATHS[0]) as CharacterAnimationSet
	var grunt_set := load(SET_PATHS[2]) as CharacterAnimationSet
	_check(player_set != null and grunt_set != null, "the looks are reachable")
	if player_set == null or grunt_set == null:
		return
	_check(player_set.state_animations.get(&"idle", &"") == &"idle", "the player is idle")
	_check(player_set.state_animations.get(&"move", &"") == &"run", "the player runs")
	_check(player_set.state_animations.get(&"jump", &"") == &"jump", "the player jumps")
	_check(player_set.state_animations.get(&"hit", &"") == &"hit", "the player takes a hit")
	_check(
		player_set.state_animations.get(&"knockdown", &"") == &"knockdown",
		"the player goes down")
	_check(grunt_set.state_animations.get(&"move", &"") == &"walk", "the grunt walks")
	_check(grunt_set.move_animations.get(&"move.grunt.claw", &"") == &"claw", "the grunt claws")


# --- The attack frame follows the attack phase -----------------------------

func _check_attack_frames() -> void:
	var player := PLAYER_SCENE.instantiate() as PlayerCharacter
	root.add_child(player)
	await process_frame
	var animator := player.get_node("CharacterAnimator") as CharacterAnimator
	var attack := player.get_node("AttackComponent") as AttackComponent
	attack.auto_advance = false
	_check(animator.has_sprite(), "the player shows a sprite")

	attack.request_attack(1.0)
	animator.update_animation()
	_check(animator.get_current_animation() == &"attack_a", "the jab uses the first attack animation")
	_check(animator.get_current_frame() == 0, "the wind-up shows the first frame")

	var move := attack.get_current_move()
	_check(move != null, "the attack has a move")
	if move == null:
		return
	attack.advance(move.windup_sec + 0.001)
	animator.update_animation()
	_check(attack.phase == AttackComponent.Phase.ACTIVE, "the attack reached the active phase")
	_check(
		animator.get_current_frame() == 1,
		"the strike frame is on screen while the hitbox is open")

	attack.advance(move.active_sec + 0.001)
	animator.update_animation()
	_check(attack.phase == AttackComponent.Phase.RECOVERY, "the attack reached the recovery")
	_check(
		animator.get_current_frame() >= 2,
		"the recovery shows the follow through frame")

	attack.advance(move.recovery_sec + 0.001)
	animator.update_animation()
	_check(not attack.is_attacking(), "the attack is over")
	_check(animator.get_current_animation() == &"idle", "the player is idle again")
	player.queue_free()


## The wind-up can be shortened by an attribute.  The strike frame still has
## to be the one on screen while the hitbox is open.
func _check_shortened_windup() -> void:
	var player := PLAYER_SCENE.instantiate() as PlayerCharacter
	root.add_child(player)
	await process_frame
	var animator := player.get_node("CharacterAnimator") as CharacterAnimator
	var attack := player.get_node("AttackComponent") as AttackComponent
	var state := player.get_node("StateComponent") as StateComponent
	attack.auto_advance = false
	# A reduction of the wind-up is a negative percentage, and the percentage
	# is a fraction: 0.9 is ninety percent.
	state.decrease_attribute(AttributeState.Kind.ATTACK_WINDUP_REDUCTION, 0.9)

	attack.request_attack(1.0)
	var move := attack.get_current_move()
	_check(move != null, "the shortened attack has a move")
	if move == null:
		return
	attack.advance(attack.get_windup_duration_sec() + 0.001)
	animator.update_animation()
	_check(attack.phase == AttackComponent.Phase.ACTIVE, "the short wind-up reached the active phase")
	_check(
		animator.get_current_frame() == 1,
		"the strike frame is on screen even with a short wind-up")
	player.queue_free()


# --- The weapon swaps the look ---------------------------------------------

func _check_weapon_swap() -> void:
	var player := PLAYER_SCENE.instantiate() as PlayerCharacter
	root.add_child(player)
	await process_frame
	var animator := player.get_node("CharacterAnimator") as CharacterAnimator
	var inventory := player.get_node("InventoryComponent") as InventoryComponent
	_check(animator.get_current_set() != null, "the player starts with a look")
	_check(
		animator.get_current_set().weapon_id == &"weapon.fist.bare",
		"the player starts with the bare fists")

	inventory.add(IRON_SWORD)
	await process_frame
	animator.update_animation()
	_check(
		animator.get_current_set().weapon_id == &"weapon.sword.iron",
		"the sword swaps the look")
	_check(
		animator.sprite.sprite_frames == animator.get_current_set().sprite_frames,
		"the sprite shows the frames of the new look")
	player.queue_free()
