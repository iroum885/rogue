extends SceneTree

## Headless tests for the combat lab: the three workbenches, the `lab` command
## whitelist and the damage breakdown they read from the combat code.
## Run from the repository root:
##   godot --headless --path . --script res://tests/lab/combat_lab_tests.gd

const LAB_SCENE: PackedScene = preload("res://tests/scenes/combat_lab.tscn")
const FIST_MOVE: AttackMoveDefinition = preload("res://data/weapons/moves/fist_jab_left.tres")
const IRON_SWORD: WeaponDefinition = preload("res://data/weapons/iron_sword.tres")
## The configuration file the test writes to. It lives in the user directory,
## so the test never touches the configuration of the repository.
const TIMING_TEST_PATH: String = "user://combat_timing_test.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var lab := LAB_SCENE.instantiate() as CombatLab
	root.add_child(lab)
	await process_frame
	await process_frame

	var player := lab.player
	var module := DebugModule.find_in_tree(self)

	# --- The lab registers itself with the generic debug module --------------
	_check(module != null, "the lab provides a debug module")
	if module == null:
		_finish()
		return
	_check(
		module.get_registered_sections().has(&"lab"),
		"the lab registers its own diagnostics section"
	)
	_check(
		module.get_registered_commands().has(&"lab"),
		"the lab registers its own command"
	)
	_check(
		module.get_registered_sections().has(&"input") and module.get_registered_sections().has(&"combat"),
		"the built-in sections are still there"
	)

	# --- Three workbenches ---------------------------------------------------
	var stations := lab.get_stations()
	_check(stations.size() == 3, "the lab has three workbenches")
	var attack_station := _station(lab, &"attack") as AttackStation
	var damage_station := _station(lab, &"damage") as DamageStation
	var duel_station := _station(lab, &"duel") as DuelStation
	_check(attack_station != null, "the attack bench exists")
	_check(damage_station != null, "the damage bench exists")
	_check(duel_station != null, "the sparring bench exists")
	if attack_station == null or damage_station == null or duel_station == null:
		_finish()
		return
	_check(
		lab.get_active_station() == attack_station,
		"the lab starts at the attack bench"
	)

	# --- The attack bench records what the attack state machine did ---------
	player.attack_component.request_attack(1.0)
	await process_frame
	player.attack_component.cancel()
	_check(attack_station.get_attack_count() == 1, "the attack bench counts the attack")
	_check(
		attack_station.get_last_move_id() == FIST_MOVE.id,
		"the attack bench names the move that ran"
	)
	var attack_target := attack_station.get_tunable_target()
	_check(attack_target != null, "the attack bench has a dummy")
	if attack_target != null:
		var attack_hit := _resolve_hit(player, attack_target, false)
		_check(attack_hit != null, "the hit on the dummy resolves")
		_check(attack_station.get_hit_count() == 1, "the attack bench counts the hit")
		_check(
			attack_station.get_last_hit_damage() == 2,
			"the attack bench reports the damage of the hit"
		)

	# --- `lab goto` switches the bench and moves the player onto it ---------
	var goto_response := module._execute_command("lab goto damage")
	_check(
		goto_response.contains("伤害标定台"),
		"the lab command answers which bench was entered"
	)
	_check(
		lab.get_active_station() == damage_station,
		"the damage bench becomes the active bench"
	)
	_check(
		is_equal_approx(player.global_position.x, damage_station.get_stance_position().x),
		"the player is moved onto the working spot of the bench"
	)

	# --- The damage bench reads the breakdown from the combat code ---------
	var damage_target := damage_station.get_tunable_target()
	_check(damage_target != null, "the damage bench has a dummy")
	if damage_target == null:
		_finish()
		return
	var plain_hit := _resolve_hit(player, damage_target, false)
	_check(plain_hit != null, "the hit on the damage dummy resolves")
	_check(plain_hit != null and plain_hit.final_damage == 2, "a plain hit deals two damage")
	_check(
		plain_hit != null and plain_hit.damage_breakdown != null,
		"the outcome carries the damage breakdown"
	)
	var breakdown := damage_station.get_last_breakdown()
	_check(breakdown != null, "the damage bench recorded the breakdown")
	if breakdown != null:
		_check(is_equal_approx(breakdown.base_damage, 2.0), "the breakdown keeps the base damage")
		_check(is_equal_approx(breakdown.attacker_multiplier, 0.9), "the breakdown keeps the attacker multiplier")
		_check(is_equal_approx(breakdown.crit_multiplier, 1.0), "a plain hit has no critical multiplier")
		_check(is_equal_approx(breakdown.target_multiplier, 1.0), "a dummy without defence takes full damage")
		_check(is_equal_approx(breakdown.raw_damage, 1.8), "the breakdown keeps the unrounded damage")
		_check(breakdown.final_damage == 2, "the breakdown keeps the final damage")
	_check(damage_station.get_hit_count() == 1, "the damage bench counts the hit")

	# --- A critical hit applies its multiplier exactly once -----------------
	damage_target.reset()
	var crit_hit := _resolve_hit(player, damage_target, true)
	_check(crit_hit != null and crit_hit.is_crit, "the critical hit is marked as critical")
	_check(
		crit_hit != null and crit_hit.final_damage == 3,
		"the critical multiplier is applied once, not twice"
	)
	var crit_breakdown := damage_station.get_last_breakdown()
	_check(
		crit_breakdown != null and is_equal_approx(crit_breakdown.crit_multiplier, 1.5),
		"the breakdown reports the critical multiplier"
	)

	# --- `lab def` / `lab hp` / `lab armor` tune the bench -----------------
	var def_response := module._execute_command("lab def 50")
	_check(def_response.contains("[lab]"), "the defence command answers")
	_check(
		is_equal_approx(damage_target.get_defense_percent(), 0.5),
		"the defence command sets the defence of the dummy"
	)
	_check(
		is_equal_approx(damage_target.attributes.get_damage_taken_multiplier(), 1.0 / 1.5),
		"the defence follows the documented damage curve"
	)
	var defended_hit := _resolve_hit(player, damage_target, false)
	_check(
		defended_hit != null and defended_hit.final_damage == 1,
		"a defended dummy takes less damage"
	)

	var hp_response := module._execute_command("lab hp 30")
	_check(hp_response.contains("[lab]"), "the health command answers")
	_check(damage_target.get_max_health() == 30, "the health command sets the health of the dummy")
	_check(
		damage_target.health_component.current_health == 30,
		"the health command refills the dummy"
	)

	damage_target.reset()
	damage_target.state_component.change(BehaviorState.Kind.IDLE)
	var interrupting_hit := _resolve_hit(player, damage_target, false)
	_check(
		interrupting_hit != null and interrupting_hit.behavior_interrupted,
		"a normal hit interrupts the dummy"
	)
	module._execute_command("lab armor on")
	_check(damage_target.is_super_armor(), "the armour command turns 霸体 on")
	damage_target.state_component.change(BehaviorState.Kind.IDLE)
	var armoured_hit := _resolve_hit(player, damage_target, false)
	_check(
		armoured_hit != null and not armoured_hit.behavior_interrupted,
		"霸体 refuses the interrupt of a hit"
	)
	module._execute_command("lab armor off")
	_check(not damage_target.is_super_armor(), "the armour command turns 霸体 off")

	# --- Leaving every bench clears the active bench -----------------------
	player.global_position = Vector2(700.0, 598.0)
	await process_frame
	_check(lab.get_active_station() == null, "the corridor has no active bench")
	_check(
		damage_station.get_hit_count() == 0,
		"leaving a bench resets it"
	)

	# --- The sparring bench spawns an opponent -----------------------------
	module._execute_command("lab goto duel")
	await process_frame
	_check(lab.get_active_station() == duel_station, "the sparring bench becomes active")
	_check(duel_station.get_enemy() != null, "the sparring bench spawns an opponent")
	var reset_response := module._execute_command("lab reset all")
	_check(reset_response.contains("[lab]"), "the reset command answers")
	_check(duel_station.get_enemy() != null, "the reset command respawns the opponent")
	player.global_position = Vector2(1250.0, 598.0)
	await process_frame
	_check(duel_station.get_enemy() == null, "leaving the sparring bench clears the opponent")

	# --- The rest of the whitelist -----------------------------------------
	var weapon_response := module._execute_command("lab weapon sword")
	_check(weapon_response.contains("[lab]"), "the weapon command answers")
	_check(
		player.attack_component.get_weapon_definition() == IRON_SWORD,
		"the weapon command swaps the weapon of the player"
	)
	var buffer_response := module._execute_command("lab buffer 0.3")
	_check(buffer_response.contains("[lab]"), "the buffer command answers")
	_check(
		is_equal_approx(player.attack_component.input_buffer_sec, 0.3),
		"the buffer command sets the input buffer"
	)
	var policy_response := module._execute_command("lab policy cancel")
	_check(policy_response.contains("[lab]"), "the policy command answers")
	var policy_applied := true
	for move in IRON_SWORD.attack_moves:
		if move.movement_policy != AttackMoveDefinition.MovementPolicy.CANCEL:
			policy_applied = false
	_check(policy_applied, "the policy command changes every move of the weapon")
	module._execute_command("lab policy lock")
	var seed_response := module._execute_command("lab seed 42")
	_check(seed_response.contains("[lab]"), "the seed command answers")
	var stations_response := module._execute_command("lab stations")
	_check(
		stations_response.contains("attack") and stations_response.contains("duel"),
		"the station command lists the benches"
	)
	var help_response := module._execute_command("lab help")
	_check(help_response.contains("lab goto"), "the help lists the whitelist")
	var unknown_response := module._execute_command("lab teleport")
	_check(unknown_response.contains("[error]"), "an unknown lab command is refused")
	var unknown_station := module._execute_command("lab goto nowhere")
	_check(unknown_station.contains("[error]"), "an unknown bench name is refused")

	# --- A defeated character is replaced so the bench stays usable --------
	module._execute_command("lab goto damage")
	await process_frame
	var defeated := player
	defeated.health_component.apply_damage(defeated.max_health)
	await process_frame
	_check(lab.player != defeated, "the bench replaces a defeated character")
	_check(lab.player != null and not lab.player.is_dead(), "the replacement is alive")
	_check(
		damage_station.player == lab.player,
		"the bench hands the new character to the workbench"
	)

	# --- The timing configuration overrides the phase durations -------------
	var timing := lab.timing_config
	_check(timing != null, "the lab loads the timing configuration")
	if timing != null:
		# The assertion reads the move the attack component really uses, not
		# the constant of this test file. The player of this test file was
		# replaced by the bench, so the current one is used here.
		module._execute_command("lab weapon fists")
		await process_frame
		var current_player := lab.player
		_check(current_player != null, "the bench still has a character")
		var live_move := current_player.attack_component.get_weapon_definition().get_move(0)
		_check(live_move != null, "the equipped weapon has its first move")
		var original_windup := live_move.windup_sec
		var original_active := live_move.active_sec
		timing.config_path = TIMING_TEST_PATH
		timing.poll_interval_sec = 0.0

		_write_text(TIMING_TEST_PATH, JSON.stringify({
			"moves": {"move.fist.jab_left": {"windup": 0.25}},
		}))
		_check(timing.reload(), "the timing configuration loads")
		_check(
			is_equal_approx(live_move.windup_sec, 0.25),
			"the configuration overrides the wind-up duration"
		)
		_check(
			is_equal_approx(live_move.active_sec, original_active),
			"the configuration leaves the fields it does not mention alone"
		)
		_check(
			timing.is_overridden(&"move.fist.jab_left"),
			"the configuration reports the move it overrides"
		)

		# Saving the file is enough: the running game picks the change up.
		_write_text(TIMING_TEST_PATH, JSON.stringify({
			"moves": {"move.fist.jab_left": {"windup": 0.31}},
		}))
		await process_frame
		await process_frame
		_check(
			is_equal_approx(live_move.windup_sec, 0.31),
			"saving the configuration file hot reloads it"
		)

		# A key that was removed falls back to the value in the data file.
		_write_text(TIMING_TEST_PATH, JSON.stringify({"moves": {}}))
		timing.reload()
		_check(
			is_equal_approx(live_move.windup_sec, original_windup),
			"removing a key restores the duration of the data file"
		)

		# A broken file keeps the values that are already in effect.
		_write_text(TIMING_TEST_PATH, JSON.stringify({
			"moves": {"move.fist.jab_left": {"windup": 0.4}},
		}))
		timing.reload()
		_write_text(TIMING_TEST_PATH, "this is not json")
		_check(not timing.reload(), "a broken configuration file is refused")
		_check(
			is_equal_approx(live_move.windup_sec, 0.4),
			"a broken configuration file keeps the values in effect"
		)

		_write_text(TIMING_TEST_PATH, JSON.stringify({"moves": {}}))
		timing.reload()
		_check(
			is_equal_approx(live_move.windup_sec, original_windup),
			"the durations are back at the values of the data file"
		)
		_remove_file(TIMING_TEST_PATH)

	_finish()


## Writes a text file, used to feed the timing configuration in a test.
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


## Resolves one hit from the player onto the target through the real attack
## pipeline, so the outcome carries the same breakdown the game uses.
func _resolve_hit(
	player: PlayerCharacter, target: LabDummy, is_crit: bool
) -> HitOutcome:
	var captured: Array[HitOutcome] = []
	var collector := func(outcome: HitOutcome) -> void:
		captured.append(outcome)
	target.hit_component.hit_received.connect(collector)
	var info := FIST_MOVE.build_hit_info(
		player, FIST_MOVE.id, &"player", 1.0, 0.0, is_crit
	)
	info.crit_multiplier = 1.5
	player.hit_component.open_hitbox(info, 0)
	player.hit_component.resolve_hit(target.hit_component)
	player.hit_component.close_hitbox()
	target.hit_component.hit_received.disconnect(collector)
	if captured.is_empty():
		return null
	return captured[0]


func _station(lab: CombatLab, id: StringName) -> LabStation:
	for station in lab.get_stations():
		if station.get_station_id() == id:
			return station
	return null


func _finish() -> void:
	if _failures == 0:
		print("combat lab tests: %d checks passed" % _checks)
		quit(0)
		return
	printerr("combat lab tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)
