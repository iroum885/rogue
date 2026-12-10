class_name DuelStation
extends LabStation

## Workbench for the full fight loop.
##
## The target here fights back, so the station watches the whole exchange: the
## enemy's health, the hits the player lands and the hits the player takes.
## The enemy only exists while the player is at this bench, so the corridor
## stays walkable and every visit starts from the same situation.

const ENEMY_SCENE: PackedScene = preload("res://scenes/characters/enemies/grunt_enemy.tscn")
## Where the enemy spawns, relative to the station origin.
const ENEMY_OFFSET: Vector2 = Vector2(150.0, 0.0)

var _enemy: GruntEnemy = null
var _player_hit_count: int = 0
var _player_hit_received_count: int = 0
var _last_damage_taken: int = 0


func get_tunable_target() -> LabDummy:
	# The opponent is a real enemy, not a dummy, so the bench cannot tune its
	# defence or health. The command answers with an explanation instead.
	return null


func on_activate() -> void:
	_spawn_enemy()


func on_deactivate() -> void:
	_despawn_enemy()


func on_reset() -> void:
	_player_hit_count = 0
	_player_hit_received_count = 0
	_last_damage_taken = 0
	_despawn_enemy()
	if is_active():
		_spawn_enemy()


func on_player_hit_landed(outcome: HitOutcome) -> void:
	if outcome == null or _enemy == null:
		return
	if outcome.target != _enemy:
		return
	_player_hit_count += 1


func on_player_hit_received(outcome: HitOutcome) -> void:
	if outcome == null:
		return
	_player_hit_received_count += 1
	_last_damage_taken = outcome.final_damage


## The opponent that is currently sparring, or null when the bench is empty.
func get_enemy() -> GruntEnemy:
	return _enemy


func get_debug_lines() -> Array[String]:
	var lines: Array[String] = super.get_debug_lines()
	if _enemy == null:
		lines.append("对手：未生成（走进本工位即可生成）")
	else:
		lines.append("对手 %s | HP %d/%d" % [
			_enemy.name,
			_enemy.current_health,
			_enemy.max_health,
		])
	lines.append("玩家命中 %d 次 | 玩家受击 %d 次 | 最近承受 %d" % [
		_player_hit_count, _player_hit_received_count, _last_damage_taken,
	])
	return lines


func _spawn_enemy() -> void:
	if player == null or _enemy != null:
		return
	var enemy := ENEMY_SCENE.instantiate() as GruntEnemy
	if enemy == null:
		return
	add_child(enemy)
	enemy.position = ENEMY_OFFSET
	enemy.setup(player, 1)
	enemy.died.connect(_on_enemy_died)
	_enemy = enemy


func _despawn_enemy() -> void:
	if _enemy == null:
		return
	_enemy.queue_free()
	_enemy = null


func _on_enemy_died() -> void:
	_enemy = null
