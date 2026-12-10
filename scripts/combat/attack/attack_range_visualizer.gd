class_name AttackRangeVisualizer
extends Node2D

## Draws the range of the current attack move and names the phase it is in.
##
## The drawn shape is taken from the move's hitbox size and offset, the same
## numbers the hitbox itself is placed with, so what is drawn and what is
## tested cannot drift apart.
##
## The colour encodes the phase of the attack state machine:
## - 前摇 (wind-up) green: the range is announced before the move can hit.
## - 生效 (active) red: the hitbox is open right now.
## - 后摇 (recovery) orange: the move is committed but can no longer hit.
##
## The range stays visible during all three phases, so the player can read the
## attack before it lands instead of only seeing a flash on the hit frame.
## This is placeholder art for the attack arc, not a debug overlay: it follows
## the move data, so a design change moves the picture and the hitbox together.
##
## The component owns its own shape nodes. The other combat components find
## their collaborators the same way: by looking for a sibling of the expected
## type, because a node reference stored in a scene file is not resolved by
## the engine at runtime.

## The attack state machine this visual follows.
@export var attack_component: AttackComponent

@export_group("Phase colours")
## 前摇: the range is announced, the move cannot hit yet.
@export var windup_color: Color = Color(0.32, 0.92, 0.45, 0.38)
## 生效: the hitbox is open.
@export var active_color: Color = Color(1.0, 0.24, 0.2, 0.48)
## 后摇: the move is committed but cannot hit anymore.
@export var recovery_color: Color = Color(1.0, 0.62, 0.15, 0.34)

@export_group("State label")
## Shows the phase name and the time left in it above the character.
@export var show_label: bool = true
@export var label_font_size: int = 15
## Label position relative to the character origin.
@export var label_offset: Vector2 = Vector2(-60.0, -62.0)

var _range_visual: Polygon2D
var _outline: Line2D
var _label: Label
var _connected: bool = false


func _ready() -> void:
	if attack_component == null:
		attack_component = _find_sibling(AttackComponent)
	_build_range_visual()
	_build_label()
	_connect_attack()
	_refresh()


func _process(_delta: float) -> void:
	# Only the countdown text changes every frame; the shape and the colour
	# follow the phase signal.
	if _label == null or attack_component == null:
		return
	if not attack_component.is_attacking():
		return
	_update_label_text()


## The polygon that carries the range shape. Exposed for diagnostics and
## tests; the component owns it, so it is never null once the scene is ready.
func get_range_visual() -> Polygon2D:
	return _range_visual


## The label that names the current phase.
func get_state_label() -> Label:
	return _label


# --- Wiring ----------------------------------------------------------------

func _connect_attack() -> void:
	if _connected or attack_component == null:
		return
	_connected = true
	attack_component.phase_changed.connect(_on_phase_changed)
	attack_component.attack_finished.connect(_on_attack_finished)
	attack_component.attack_interrupted.connect(_on_attack_interrupted)


func _on_phase_changed(phase: AttackComponent.Phase, move: AttackMoveDefinition) -> void:
	_update_shape(move)
	_apply_phase(phase)


func _on_attack_finished() -> void:
	_hide()


func _on_attack_interrupted(_by_kind: BehaviorState.Kind) -> void:
	_hide()


# --- Presentation -----------------------------------------------------------

## Draws the range of the given move at the place the hitbox is placed.
func _update_shape(move: AttackMoveDefinition) -> void:
	if move == null or _range_visual == null:
		return
	var size := move.hitbox_size
	var points := PackedVector2Array([
		Vector2(-size.x * 0.5, -size.y * 0.5),
		Vector2(size.x * 0.5, -size.y * 0.5),
		Vector2(size.x * 0.5, size.y * 0.5),
		Vector2(-size.x * 0.5, size.y * 0.5),
	])
	_range_visual.polygon = points
	if _outline != null:
		_outline.points = points
	var direction := _facing_direction()
	_range_visual.position = Vector2(move.hitbox_offset.x * direction, move.hitbox_offset.y)
	_range_visual.scale.x = direction


func _apply_phase(phase: AttackComponent.Phase) -> void:
	if _range_visual == null:
		return
	var color := _phase_color(phase)
	_range_visual.color = color
	_range_visual.visible = true
	if _outline != null:
		_outline.default_color = Color(color.r, color.g, color.b, 1.0)
	if _label != null:
		_label.visible = true
		_label.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.45))
		_update_label_text()


## Writes the phase name and the time left in it above the character.
func _update_label_text() -> void:
	if _label == null or attack_component == null:
		return
	_label.text = "%s %.2fs" % [
		_phase_name(attack_component.phase),
		attack_component.get_phase_remaining_sec(),
	]


func _hide() -> void:
	if _range_visual != null:
		_range_visual.visible = false
	if _label != null:
		_label.visible = false


## Brings the visual in line with the attack that is already running, for
## characters that enter the tree in the middle of a move.
func _refresh() -> void:
	if attack_component == null or not attack_component.is_attacking():
		_hide()
		return
	var move := attack_component.get_current_move()
	if move == null:
		_hide()
		return
	_update_shape(move)
	_apply_phase(attack_component.phase)


func _phase_color(phase: AttackComponent.Phase) -> Color:
	match phase:
		AttackComponent.Phase.WINDUP:
			return windup_color
		AttackComponent.Phase.ACTIVE:
			return active_color
		AttackComponent.Phase.RECOVERY:
			return recovery_color
	return windup_color


func _phase_name(phase: AttackComponent.Phase) -> String:
	match phase:
		AttackComponent.Phase.WINDUP:
			return "前摇"
		AttackComponent.Phase.ACTIVE:
			return "生效"
		AttackComponent.Phase.RECOVERY:
			return "后摇"
	return ""


## The direction the attack was committed to. It matches the direction the
## hitbox was placed with, so the drawn range covers the real hit area.
func _facing_direction() -> float:
	if attack_component == null:
		return 1.0
	var direction := signf(attack_component.get_facing())
	if is_zero_approx(direction):
		return 1.0
	return direction


# --- Nodes ------------------------------------------------------------------

func _build_range_visual() -> void:
	_range_visual = Polygon2D.new()
	_range_visual.name = "AttackRange"
	_range_visual.visible = false
	add_child(_range_visual)

	_outline = Line2D.new()
	_outline.name = "Outline"
	_outline.closed = true
	_outline.width = 2.0
	_outline.joint_mode = Line2D.LINE_JOINT_ROUND
	_outline.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_outline.end_cap_mode = Line2D.LINE_CAP_ROUND
	_outline.default_color = Color(1.0, 1.0, 1.0, 1.0)
	_range_visual.add_child(_outline)


func _build_label() -> void:
	if not show_label:
		return
	_label = Label.new()
	_label.name = "PhaseLabel"
	_label.custom_minimum_size = Vector2(120.0, 20.0)
	_label.size = Vector2(120.0, 20.0)
	_label.position = label_offset
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", label_font_size)
	_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.05, 0.9))
	_label.add_theme_constant_override("outline_size", 5)
	_label.visible = false
	add_child(_label)


func _find_sibling(type: Variant) -> Variant:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is Node and is_instance_of(child, type):
			return child
	return null
