class_name DamageNumber
extends Node2D

## The number of a hit, floating above the place where it happened.
##
## The number is drawn by the node itself instead of by a Label, so it can
## live in the world: it keeps the place of the hit while the character
## walks away from it. A critical hit is drawn larger, in its own colour
## and inside a ring, so it can be told apart from a normal hit at a
## glance.

## How long the number stays on screen.
const LIFETIME: float = 0.9
## How far the number rises while it fades.
const RISE_DISTANCE: float = 54.0
## Font size of a normal hit.
const FONT_SIZE: int = 22
## Font size of a critical hit.
const CRIT_FONT_SIZE: int = 32

var _amount: int = 0
var _is_crit: bool = false
var _color: Color = Color.WHITE
var _font: Font = null
var _font_size: int = FONT_SIZE
var _text_size: Vector2 = Vector2.ZERO
## The world position the number belongs to.
var _anchor: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0


## Prepares the number. The world position is the place of the hit, not a
## position inside the parent.
func setup(amount: int, is_crit: bool, color: Color, world_position: Vector2) -> void:
	_amount = maxi(amount, 0)
	_is_crit = is_crit
	_color = color
	_font_size = CRIT_FONT_SIZE if is_crit else FONT_SIZE
	_anchor = world_position
	# The number is a top level node, so it does not follow the character
	# that is hit: it stays at the place of the hit.
	top_level = true
	position = world_position
	queue_redraw()


func _ready() -> void:
	# A Node2D has no theme of its own, so the font of the project is taken
	# from the theme database.
	_font = ThemeDB.fallback_font
	_update_text_size()
	queue_redraw()


func _process(delta: float) -> void:
	if _elapsed >= LIFETIME:
		queue_free()
		return
	_elapsed += delta
	var t := clampf(_elapsed / LIFETIME, 0.0, 1.0)
	# The number is pinned to the place of the hit instead of following the
	# character, which keeps the number readable while the target walks.
	position = _anchor + Vector2(0.0, -RISE_DISTANCE * _ease_out(t))
	modulate.a = 1.0 if t < 0.45 else 1.0 - (t - 0.45) / 0.55
	if _is_crit:
		# A critical hit pops into place instead of simply appearing.
		var pop := 1.0 + 0.45 * (1.0 - _ease_out(clampf(t / 0.18, 0.0, 1.0)))
		scale = Vector2(pop, pop)


func _draw() -> void:
	if _font == null:
		return
	var text := str(_amount)
	var position := Vector2(-_text_size.x * 0.5, _text_size.y * 0.35)
	if _is_crit:
		draw_arc(
			Vector2.ZERO,
			maxf(_text_size.x, _text_size.y) * 0.75,
			0.0,
			TAU,
			28,
			Color(UiPalette.CRIT_TEXT.r, UiPalette.CRIT_TEXT.g, UiPalette.CRIT_TEXT.b, 0.75),
			2.0,
			true
		)
	draw_string_outline(
		_font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, 6,
		Color(0.02, 0.025, 0.05, 0.95)
	)
	draw_string(_font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, _color)


func _update_text_size() -> void:
	if _font == null:
		return
	_text_size = _font.get_string_size(str(_amount), HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size)


func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 2.0)
