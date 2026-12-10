extends SceneTree

## Headless tests for the weapon configuration overlay: the JSON file that
## overrides the attributes of the weapons and their moves while the game is
## running.
##
## The assertions read the definitions through `load()`, never through a
## `preload` constant: a constant binding keeps the value it had when the
## script was parsed, so it does not see a value the loader changed. The
## runtime path (the weapon's own move list) does see it, and that is the
## path the game uses.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/combat/weapon_config_tests.gd

## The configuration file the test writes to. It lives in the user directory,
## so the test never touches the configuration of the repository.
const CONFIG_TEST_PATH: String = "user://weapon_config_test.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	_write_text(CONFIG_TEST_PATH, JSON.stringify({"weapons": {}, "moves": {}}))
	var config := WeaponConfig.new()
	config.config_path = CONFIG_TEST_PATH
	config.poll_interval_sec = 0.0
	root.add_child(config)
	await process_frame

	var fist := load("res://data/weapons/bare_fists.tres") as WeaponDefinition
	var sword := load("res://data/weapons/iron_sword.tres") as WeaponDefinition
	var jab := fist.attack_moves[0] as AttackMoveDefinition
	var palm := fist.attack_moves[2] as AttackMoveDefinition
	_check(fist != null and sword != null and jab != null, "the weapon data is reachable")

	# --- The loader knows the content of the repository -----------------------
	_check(config.get_known_weapons().size() == 3, "the loader knows every weapon")
	_check(config.get_known_moves().size() == 7, "the loader knows every move")
	_check(
		config.get_known_weapons().has("weapon.fist.bare"),
		"the loader knows the bare fists by id"
	)
	_check(
		config.get_known_moves().has("move.fist.push_palm"),
		"the loader knows a move by id"
	)

	var original_damage := fist.base_damage
	var original_name := fist.display_name
	var original_tags := fist.tags.duplicate()
	var original_windup := jab.windup_sec
	var original_active := jab.active_sec
	var original_policy := jab.movement_policy
	var original_box := jab.hitbox_size
	var original_behavior := palm.forced_behavior
	var original_knockback := palm.knockback

	# --- A weapon and a move are overridden ----------------------------------
	_write_text(CONFIG_TEST_PATH, JSON.stringify({
		"weapons": {"weapon.fist.bare": {"base_damage": 3.5}},
		"moves": {"move.fist.jab_left": {"windup_sec": 0.25}},
	}))
	_check(config.reload(), "the configuration file loads")
	_check(
		is_equal_approx(fist.base_damage, 3.5),
		"the configuration overrides the base damage of a weapon"
	)
	_check(
		is_equal_approx(jab.windup_sec, 0.25),
		"the configuration overrides the wind-up of a move"
	)
	_check(
		is_equal_approx(jab.active_sec, original_active),
		"the configuration leaves the fields it does not mention alone"
	)
	_check(
		config.is_overridden(&"weapon.fist.bare"),
		"the configuration reports the weapon it overrides"
	)
	_check(
		config.is_overridden(&"move.fist.jab_left"),
		"the configuration reports the move it overrides"
	)
	_check(
		not config.is_overridden(&"weapon.sword.iron"),
		"the configuration does not claim a weapon it does not touch"
	)
	_check(
		config.get_overridden_weapon_ids().size() == 1,
		"the configuration lists the overridden weapons"
	)
	_check(
		config.get_overridden_move_ids().size() == 1,
		"the configuration lists the overridden moves"
	)

	# --- The other types are converted ---------------------------------------
	_write_text(CONFIG_TEST_PATH, JSON.stringify({
		"weapons": {"weapon.fist.bare": {
			"display_name": "拳套",
			"tags": ["melee", "fist"],
		}},
		"moves": {"move.fist.jab_left": {
			"movement_policy": "cancel",
			"hitbox_size": {"x": 40.0, "y": 44.0},
			"forced_behavior": "knockback",
			"can_crit": false,
			"max_targets": 3,
		}},
	}))
	_check(config.reload(), "the configuration with other types loads")
	_check(fist.display_name == "拳套", "a string overrides the display name")
	_check(
		fist.tags.size() == 2 and fist.tags[0] == &"melee",
		"a list of strings overrides the tags"
	)
	_check(
		jab.movement_policy == AttackMoveDefinition.MovementPolicy.CANCEL,
		"an enum name overrides the movement policy"
	)
	_check(
		jab.hitbox_size == Vector2(40.0, 44.0),
		"a vector overrides the hitbox size"
	)
	_check(
		jab.forced_behavior == BehaviorState.Kind.KNOCKBACK,
		"an enum name overrides the forced behaviour"
	)
	_check(not jab.can_crit, "a boolean overrides the critical hit flag")
	_check(jab.max_targets == 3, "a number overrides the target limit")

	# --- An unknown id is reported and changes nothing -----------------------
	var warnings: Array[String] = []
	var failures: Array[String] = []
	config.configuration_warning.connect(func(message: String) -> void: warnings.append(message))
	config.configuration_failed.connect(func(message: String) -> void: failures.append(message))
	_write_text(CONFIG_TEST_PATH, JSON.stringify({
		"weapons": {"weapon.unknown": {"base_damage": 9.0}},
		"moves": {"move.unknown": {"windup_sec": 9.0}},
	}))
	_check(config.reload(), "a configuration with an unknown id still loads")
	_check(warnings.size() == 2, "both unknown ids are reported")
	_check(failures.is_empty(), "an unknown id is a warning, not a failure")
	_check(
		not is_equal_approx(fist.base_damage, 9.0),
		"an unknown weapon id changes nothing"
	)
	_check(
		not is_equal_approx(jab.windup_sec, 9.0),
		"an unknown move id changes nothing"
	)

	# --- A field that cannot be overridden is refused -------------------------
	warnings.clear()
	_write_text(CONFIG_TEST_PATH, JSON.stringify({
		"weapons": {"weapon.fist.bare": {"id": "weapon.other"}},
	}))
	_check(config.reload(), "a configuration with a forbidden field still loads")
	_check(warnings.size() == 1, "the forbidden field is reported")
	_check(fist.id == &"weapon.fist.bare", "the id of a weapon cannot be changed")

	# --- Removing a key restores the value of the data file -------------------
	_write_text(CONFIG_TEST_PATH, JSON.stringify({
		"weapons": {"weapon.fist.bare": {"base_damage": 3.5}},
		"moves": {"move.fist.jab_left": {"windup_sec": 0.25}},
	}))
	config.reload()
	_write_text(CONFIG_TEST_PATH, JSON.stringify({"weapons": {}, "moves": {}}))
	config.reload()
	_check(
		is_equal_approx(fist.base_damage, original_damage),
		"removing a key restores the weapon value of the data file"
	)
	_check(
		is_equal_approx(jab.windup_sec, original_windup),
		"removing a key restores the move value of the data file"
	)
	_check(fist.display_name == original_name, "the display name is back as well")
	_check(fist.tags == original_tags, "the tags are back as well")
	_check(
		jab.movement_policy == original_policy,
		"the movement policy is back as well"
	)
	_check(jab.hitbox_size == original_box, "the hitbox size is back as well")
	_check(
		palm.forced_behavior == original_behavior,
		"the forced behaviour is back as well"
	)
	_check(palm.knockback == original_knockback, "the knockback is back as well")

	# --- A broken file keeps the values that are in effect --------------------
	_write_text(CONFIG_TEST_PATH, JSON.stringify({
		"moves": {"move.fist.jab_left": {"windup_sec": 0.4}},
	}))
	config.reload()
	_write_text(CONFIG_TEST_PATH, "this is not json")
	_check(not config.reload(), "a broken configuration file is refused")
	_check(
		is_equal_approx(jab.windup_sec, 0.4),
		"a broken configuration file keeps the values in effect"
	)

	# --- Saving the file is enough -------------------------------------------
	_write_text(CONFIG_TEST_PATH, JSON.stringify({
		"moves": {"move.fist.jab_left": {"windup_sec": 0.31}},
	}))
	await process_frame
	await process_frame
	_check(
		is_equal_approx(jab.windup_sec, 0.31),
		"saving the configuration file hot reloads it"
	)

	# --- The reset takes the configuration back out --------------------------
	config.reset()
	_check(
		is_equal_approx(jab.windup_sec, original_windup),
		"resetting restores the value of the data file"
	)
	_check(not config.is_overridden(&"move.fist.jab_left"), "resetting clears the overrides")

	_remove_file(CONFIG_TEST_PATH)
	_finish()


## Writes a text file, used to feed the configuration in a test.
func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(text)
	file.close()


## Removes a file the test created in the user directory.
func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("  ok   %s" % message)
		return
	_failures += 1
	printerr("  FAIL %s" % message)


func _finish() -> void:
	if _failures > 0:
		printerr("weapon config tests: %d checks, %d failed" % [_checks, _failures])
		quit(1)
		return
	print("weapon config tests: %d checks passed" % _checks)
	quit(0)
