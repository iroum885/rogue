extends Node2D

const ENEMY_SCENE: PackedScene = preload("res://scenes/characters/enemies/grunt_enemy.tscn")
const ROOM_LEFT: float = 72.0
const ROOM_RIGHT: float = 1208.0
const FLOOR_Y: float = 612.0
const WAVE_SPAWN_COUNT: int = 3
const MOVE_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]
const ACCEPT_ACTION: StringName = &"ui_accept"
const INTERACT_ACTION: StringName = &"interact"
const JUMP_ACTION: StringName = &"jump"
const ATTACK_ACTION: StringName = &"primary_attack"
const ATTACK_ALT_ACTION: StringName = &"attack_alt"
const DASH_ACTION: StringName = &"dash"
const HITSTOP_SLOWDOWN: float = 0.18
const PLAYER_START: Vector2 = Vector2(640.0, FLOOR_Y - 52.0)

@onready var player: PlayerCharacter = $Player
@onready var camera: ScreenShake = $Camera
@onready var enemy_container: Node2D = $Enemies
@onready var items_container: Node2D = $Items
@onready var wave_label: Label = $CanvasLayer/HUD/TopLeftPanel/Rows/WaveRow/WaveLabel
@onready var health_label: Label = $CanvasLayer/HUD/TopLeftPanel/Rows/HealthRow/HealthLabel
@onready var health_bar: ProgressBar = $CanvasLayer/HUD/TopLeftPanel/Rows/HealthRow/HealthBar
@onready var message_label: Label = $CanvasLayer/HUD/MessageArea/MessageLabel
@onready var weapon_label: Label = $CanvasLayer/HUD/CarriedPanel/Rows/WeaponRow/WeaponLabel
@onready var consumable_label: Label = $CanvasLayer/HUD/CarriedPanel/Rows/ConsumableRow/ConsumableLabel
@onready var passive_label: Label = $CanvasLayer/HUD/CarriedPanel/Rows/PassiveRow/PassiveLabel
@onready var pickup_prompt: Label = $CanvasLayer/HUD/PickupPrompt
@onready var toast_label: Label = $CanvasLayer/HUD/MessageArea/ToastLabel
@onready var controls_label: Label = $CanvasLayer/HUD/ControlsLabel
@onready var gamepad_status_label: Label = $CanvasLayer/HUD/GamepadStatusLabel
@onready var equipment_menu: EquipmentMenu = $CanvasLayer/EquipmentMenu

var _wave: int = 1
var _run_over: bool = false
var _wave_transition_pending: bool = false
var _hitstop_timer: SceneTreeTimer
var _debug_module: DebugModule
var _debug_sample_elapsed: float = 0.0
## The fill of the health bar. It is kept as a stylebox so the colour can
## follow the health without rebuilding the bar on every change.
var _health_fill: StyleBoxFlat = null


## Receives the debug module owned by the application shell. Called before
## this scene enters the tree so the scene never creates a second module.
func set_debug_module(module: DebugModule) -> void:
	_debug_module = module


func _ready() -> void:
	player.position = PLAYER_START
	_prepare_health_bar()
	player.died.connect(_on_player_died)
	player.health_changed.connect(_on_player_health_changed)
	player.hit_landed.connect(_on_player_hit_landed)
	player.dash_started.connect(_on_player_dash_started)
	controls_label.text = _controls_for_device()
	gamepad_status_label.text = "调试诊断：按 F9 打开 / 关闭"
	# A reload keeps the paused flag of the tree, and the attribute menu
	# pauses the game. A fresh scene always starts running.
	get_tree().paused = false
	if _debug_module == null:
		_debug_module = DebugModule.find_in_tree(get_tree())
	if _debug_module == null:
		_debug_module = DebugModule.new()
		_debug_module.name = "DebugModule"
		add_child(_debug_module)
		_debug_module.ensure_overlay_sidebar()
	_debug_module.record_event("Combat scene ready")
	player.input_router.active_device_changed.connect(_on_debug_device_changed)
	player.hit_component.hit_received.connect(_on_player_hit_received)
	player.state_component.behavior_changed.connect(_on_player_behavior_changed)
	player.attack_component.attack_started.connect(_on_player_attack_started)
	player.attack_component.attack_interrupted.connect(_on_player_attack_interrupted)
	player.attack_component.attack_finished.connect(_on_player_attack_finished)
	player.inventory.inventory_changed.connect(_update_inventory_hud)
	player.weapon_changed.connect(_on_player_weapon_changed)
	player.pickup_component.items_root = items_container
	player.pickup_component.focus_changed.connect(_on_pickup_focus_changed)
	player.pickup_component.pickup_completed.connect(_on_pickup_completed)
	player.pickup_component.pickup_failed.connect(_on_pickup_failed)
	equipment_menu.setup(player.inventory, player.pickup_component)
	equipment_menu.item_dropped.connect(_on_equipment_dropped)
	_update_inventory_hud()
	_update_hud()
	_spawn_wave()


func _process(_delta: float) -> void:
	controls_label.text = _controls_for_device()
	_update_gamepad_status()
	if _debug_module != null and _debug_module.is_visible():
		_debug_sample_elapsed += _delta
		if _debug_sample_elapsed >= 0.20:
			_debug_sample_elapsed = 0.0
			_refresh_debug_snapshots()
	# The attribute menu owns the pause: Esc / Menu opens it and the game
	# stops behind the panel.
	if _run_over and not equipment_menu.is_open() and (
		Input.is_action_just_pressed(INTERACT_ACTION) or Input.is_action_just_pressed(ACCEPT_ACTION)
	):
		get_tree().reload_current_scene()
		return
	if _wave_transition_pending and not _run_over:
		_wave_transition_pending = false
		_wave += 1
		_spawn_wave()


func _physics_process(_delta: float) -> void:
	if _run_over:
		return
	if enemy_container.get_child_count() == 0 and not _wave_transition_pending:
		_wave_transition_pending = true
		# Dropped clutter is swept when the room is cleared. Items that were
		# placed on purpose survive.
		player.pickup_component.clear_dropped_items()
		message_label.text = "区域已清理！准备迎接下一波……"


func _spawn_wave() -> void:
	message_label.text = "第 %d 波：击败所有敌人" % _wave
	for index in range(WAVE_SPAWN_COUNT + mini(_wave - 1, 2)):
		var enemy := ENEMY_SCENE.instantiate() as GruntEnemy
		enemy_container.add_child(enemy)
		var spawn_side := -1.0 if index % 2 == 0 else 1.0
		enemy.position = Vector2(
			ROOM_RIGHT - 150.0 if spawn_side > 0.0 else ROOM_LEFT + 150.0,
			FLOOR_Y - 28.0
		)
		enemy.setup(player, _wave)
		enemy.died.connect(_on_enemy_died)
		enemy.hit_component.hit_landed.connect(_on_enemy_hit_landed.bind(enemy))
		enemy.state_component.behavior_changed.connect(_on_enemy_behavior_changed.bind(enemy))
		enemy.attack_component.attack_started.connect(_on_enemy_attack_started.bind(enemy))
		enemy.attack_component.attack_interrupted.connect(_on_enemy_attack_interrupted.bind(enemy))
	_update_hud()


func _on_player_hit_landed(outcome: HitOutcome) -> void:
	# Combat pause and the message text are presentation only; damage, state
	# and death were already resolved by the combat components.
	if outcome.hit_stop_sec > 0.0:
		Engine.time_scale = HITSTOP_SLOWDOWN
		_hitstop_timer = get_tree().create_timer(outcome.hit_stop_sec, true, false, true)
		_hitstop_timer.timeout.connect(_on_hitstop_finished)
	# The shake strength comes from the move that caused the hit, so a heavy
	# attack shakes the screen harder than a light one.
	camera.add_shake(outcome.shake_strength)
	if _debug_module != null:
		_debug_module.record_event("PLAYER hit %s for %d%s" % [
			_describe_target(outcome.target), outcome.final_damage,
			" (crit)" if outcome.is_crit else "",
		])
	if outcome.killed:
		message_label.text = "击杀！"
	else:
		message_label.text = "命中 %d 点伤害" % outcome.final_damage


func _on_enemy_hit_landed(outcome: HitOutcome, enemy: GruntEnemy) -> void:
	camera.add_shake(outcome.shake_strength)
	if _debug_module != null:
		_debug_module.record_event("ENEMY %s hit %s for %d%s" % [
			enemy.name, _describe_target(outcome.target), outcome.final_damage,
			" (crit)" if outcome.is_crit else "",
		])


func _on_player_hit_received(outcome: HitOutcome) -> void:
	if _debug_module != null and outcome.final_damage > 0:
		_debug_module.record_event("PLAYER received %d damage%s" % [
			outcome.final_damage,
			"; behavior interrupted" if outcome.behavior_interrupted else "",
		])


func _on_player_behavior_changed(previous: BehaviorState, current: BehaviorState) -> void:
	if _debug_module != null:
		_debug_module.record_event("PLAYER state %s -> %s" % [
			_behavior_name(previous.kind), _behavior_name(current.kind),
		])


func _on_enemy_behavior_changed(
	previous: BehaviorState, current: BehaviorState, enemy: GruntEnemy
) -> void:
	if _debug_module != null:
		_debug_module.record_event("%s state %s -> %s" % [
			enemy.name, _behavior_name(previous.kind), _behavior_name(current.kind),
		])


func _on_player_attack_started(move: AttackMoveDefinition, index: int) -> void:
	if _debug_module != null:
		_debug_module.record_event("PLAYER attack[%d] %s started" % [index + 1, move.id])


func _on_enemy_attack_started(move: AttackMoveDefinition, index: int, enemy: GruntEnemy) -> void:
	if _debug_module != null:
		_debug_module.record_event("%s attack[%d] %s started" % [enemy.name, index + 1, move.id])


func _on_player_attack_interrupted(kind: BehaviorState.Kind) -> void:
	if _debug_module != null:
		_debug_module.record_event("PLAYER attack interrupted by %s" % _behavior_name(kind))


func _on_enemy_attack_interrupted(kind: BehaviorState.Kind, enemy: GruntEnemy) -> void:
	if _debug_module != null:
		_debug_module.record_event("%s attack interrupted by %s" % [enemy.name, _behavior_name(kind)])


func _on_player_attack_finished() -> void:
	if _debug_module != null:
		_debug_module.record_event("PLAYER combo finished")


func _on_debug_device_changed(device: InputRouter.DeviceType) -> void:
	if _debug_module == null:
		return
	_debug_module.record_event("Input device changed: %s" % ["Keyboard / Mouse" if device == InputRouter.DeviceType.KEYBOARD_MOUSE else "Gamepad"])


func _refresh_debug_snapshots() -> void:
	if _debug_module == null or not _debug_module.is_visible():
		return
	_debug_module.set_snapshot(&"input", player.input_router.get_debug_snapshot(player.global_position))
	var combat_lines: Array[String] = []
	combat_lines.append("Wave: %d | Enemies alive: %d" % [_wave, enemy_container.get_child_count()])
	combat_lines.append(_character_debug_line("PLAYER", player.state_component, player.attack_component, player.health_component))
	for child in enemy_container.get_children():
		if child is GruntEnemy:
			var enemy := child as GruntEnemy
			combat_lines.append(_character_debug_line(enemy.name, enemy.state_component, enemy.attack_component, enemy.health_component))
	_debug_module.set_snapshot(&"combat", combat_lines)


func _character_debug_line(
	label: String, state: StateComponent, attack: AttackComponent, health: HealthComponent
) -> String:
	var move_name := "none"
	var move := attack.get_current_move()
	if move != null:
		move_name = String(move.id)
	return "%s | HP %d/%d | state %s | attack %s / %s | hitbox %s" % [
		label,
		health.current_health,
		health.get_max_health(),
		_behavior_name(state.get_behavior_kind()),
		_attack_phase_name(attack.phase),
		move_name,
		"ON" if attack.hit_component != null and attack.hit_component.is_hitbox_open() else "off",
	]


func _behavior_name(kind: BehaviorState.Kind) -> String:
	match kind:
		BehaviorState.Kind.IDLE: return "IDLE"
		BehaviorState.Kind.READY: return "READY"
		BehaviorState.Kind.MOVE: return "MOVE"
		BehaviorState.Kind.JUMP: return "JUMP"
		BehaviorState.Kind.ATTACK: return "ATTACK"
		BehaviorState.Kind.HIT: return "HIT"
		BehaviorState.Kind.KNOCKDOWN: return "KNOCKDOWN"
		BehaviorState.Kind.LAUNCH: return "LAUNCH"
		BehaviorState.Kind.KNOCKBACK: return "KNOCKBACK"
	return "UNKNOWN"


func _attack_phase_name(phase: AttackComponent.Phase) -> String:
	match phase:
		AttackComponent.Phase.IDLE: return "IDLE"
		AttackComponent.Phase.WINDUP: return "WINDUP"
		AttackComponent.Phase.ACTIVE: return "ACTIVE"
		AttackComponent.Phase.RECOVERY: return "RECOVERY"
	return "UNKNOWN"


func _describe_target(target: Node) -> String:
	if target == null:
		return "unknown"
	return String(target.name)


func _on_player_dash_started() -> void:
	message_label.text = "闪避！短暂无敌"
	if _debug_module != null:
		_debug_module.record_event("PLAYER dash started")


func _on_hitstop_finished() -> void:
	Engine.time_scale = 1.0


func _on_player_health_changed(_current: int, _maximum: int) -> void:
	_update_hud()


func _on_player_died() -> void:
	_run_over = true
	message_label.text = "你倒下了！按 E / A 重新开始"
	_update_hud()


func _on_enemy_died() -> void:
	_update_hud()


func _update_hud() -> void:
	wave_label.text = "第 %d 波" % _wave
	health_label.text = "%d / %d" % [player.current_health, player.max_health]
	health_bar.max_value = player.max_health
	health_bar.value = player.current_health
	if _health_fill != null:
		_health_fill.bg_color = UiPalette.health_fill_color(
			player.current_health, player.max_health
		)


## The fill of the health bar is a stylebox of its own, so its colour can
## follow the health: the bar turns orange when the character is close to
## dying, which is readable without looking at the numbers.
func _prepare_health_bar() -> void:
	_health_fill = StyleBoxFlat.new()
	_health_fill.set_corner_radius_all(3)
	_health_fill.bg_color = UiPalette.health_fill_color(
		player.current_health, player.max_health
	)
	health_bar.add_theme_stylebox_override("fill", _health_fill)


## Refreshes the slot corner of the HUD. There is no full inventory panel, so
## the HUD is the only place the player sees what is carried. The icon in
## front of every row says what the row is, so the text only carries the
## name of the item.
func _update_inventory_hud() -> void:
	var weapon := player.inventory.get_equipped_weapon()
	weapon_label.text = "空手" if weapon == null else weapon.display_name

	var consumables: Array[String] = []
	for slot in player.inventory.get_consumable_slots():
		if slot == null or slot.definition == null:
			continue
		consumables.append("%s x%d" % [slot.definition.display_name, slot.count])
	consumable_label.text = "、".join(consumables) if consumables.size() > 0 else "—"

	var passives: Array[String] = []
	for slot in player.inventory.get_passive_slots():
		if slot == null or slot.definition == null:
			continue
		passives.append(slot.definition.display_name)
	passive_label.text = "、".join(passives) if passives.size() > 0 else "—"


func _on_player_weapon_changed(_definition: WeaponDefinition) -> void:
	_update_inventory_hud()


func _on_pickup_focus_changed(item_name: String) -> void:
	if item_name == "":
		pickup_prompt.text = ""
		return
	pickup_prompt.text = "按 %s 拾取 %s" % [_pickup_key_hint(), item_name]


func _on_pickup_completed(definition: ItemDefinition, replaced: ItemDefinition) -> void:
	if replaced == null:
		toast_label.text = "拾取 %s" % definition.display_name
		return
	# The player has to know what the new item pushed out of the inventory.
	toast_label.text = "%s 已替换 %s" % [definition.display_name, replaced.display_name]


func _on_pickup_failed(message: String) -> void:
	toast_label.text = message


## The player put a piece of equipment back on the ground from the menu.
func _on_equipment_dropped(definition: ItemDefinition, _count: int) -> void:
	toast_label.text = "丢弃 %s" % definition.display_name


## The key that triggers the pickup on the device the player is using.
func _pickup_key_hint() -> String:
	if player.input_router.active_device == InputRouter.DeviceType.GAMEPAD:
		return "Y"
	return "E"


func _controls_for_device() -> String:
	if player.input_router.active_device == InputRouter.DeviceType.GAMEPAD:
		return "左摇杆移动 / A跳跃（二段跳） / RT或X攻击 / RB闪避 / Y拾取 / Menu属性菜单 / 倒下后A重开"
	return "A/D移动 / Space跳跃（二段跳） / J或左键攻击 / Shift闪避 / E拾取 / 1-3使用消耗品 / Esc属性菜单 / 倒下后E重开"


func _update_gamepad_status() -> void:
	# Live device/action diagnostics belong only in the project DebugModule.
	# Keep the normal HUD as a discoverable hint instead of exposing debug data.
	gamepad_status_label.text = "输入/战斗诊断：按 F9 打开调试窗口"
