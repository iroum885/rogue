class_name AttackStation
extends LabStation

## Workbench for the attack state machine and the weapon feel.
##
## The station records what the last attack did: which move ran, how long its
## three phases took and how long the press needed before the hit landed. The
## phase lengths are read from the move definition, so the numbers shown here
## are the tuned values and not a second copy of them.

@onready var target: LabDummy = $Target

## Move of the running attack, null while no attack is running.
var _current_move: AttackMoveDefinition = null
## Seconds since the press that started the running attack, -1 when none runs.
var _press_elapsed: float = -1.0
## Seconds between the press and the hit, -1 when the attack has not hit yet.
var _press_to_hit_sec: float = -1.0

var _last_move_id: StringName = &""
var _last_windup_sec: float = 0.0
var _last_active_sec: float = 0.0
var _last_recovery_sec: float = 0.0
var _last_hit_damage: int = 0
var _attack_count: int = 0
var _hit_count: int = 0


func _process(delta: float) -> void:
	if _press_elapsed < 0.0:
		return
	_press_elapsed += delta


func get_tunable_target() -> LabDummy:
	return target


## How many attacks the player started at this bench.
func get_attack_count() -> int:
	return _attack_count


## How many of those attacks landed on the bench target.
func get_hit_count() -> int:
	return _hit_count


## Damage of the last hit that landed on the bench target.
func get_last_hit_damage() -> int:
	return _last_hit_damage


## Id of the move that ran last.
func get_last_move_id() -> StringName:
	return _last_move_id


func on_reset() -> void:
	_current_move = null
	_press_elapsed = -1.0
	_press_to_hit_sec = -1.0
	_last_move_id = &""
	_last_windup_sec = 0.0
	_last_active_sec = 0.0
	_last_recovery_sec = 0.0
	_last_hit_damage = 0
	_attack_count = 0
	_hit_count = 0
	if target != null:
		target.reset()


func on_player_attack_started(move: AttackMoveDefinition, _index: int) -> void:
	_current_move = move
	_attack_count += 1
	_last_move_id = move.id
	_last_windup_sec = move.windup_sec
	_last_active_sec = move.active_sec
	_last_recovery_sec = move.recovery_sec
	_press_elapsed = 0.0
	_press_to_hit_sec = -1.0


func on_player_hit_landed(outcome: HitOutcome) -> void:
	if outcome == null or target == null:
		return
	if outcome.target != target:
		return
	_hit_count += 1
	_last_hit_damage = outcome.final_damage
	if _press_elapsed >= 0.0:
		_press_to_hit_sec = _press_elapsed
	_press_elapsed = -1.0


func get_debug_lines() -> Array[String]:
	var lines: Array[String] = super.get_debug_lines()
	var move_name := String(_last_move_id)
	if move_name.is_empty():
		move_name = "—"
	lines.append("招式 %s | 前摇 %.3fs / 生效 %.3fs / 后摇 %.3fs" % [
		move_name, _last_windup_sec, _last_active_sec, _last_recovery_sec,
	])
	var press_to_hit := "—"
	if _press_to_hit_sec >= 0.0:
		press_to_hit = "%.3fs" % _press_to_hit_sec
	lines.append("攻击 %d 次 / 命中 %d 次 | 最近伤害 %d | 按键到命中 %s" % [
		_attack_count, _hit_count, _last_hit_damage, press_to_hit,
	])
	if target != null:
		lines.append_array(target.get_debug_lines())
	return lines
