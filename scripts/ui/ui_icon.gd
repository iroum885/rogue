class_name UiIcon
extends Control

## A small vector icon drawn by the interface itself.
##
## The icons are geometry, so they scale to any size without a texture and
## they never depend on the pixel art filter settings. Every icon is drawn
## from the shared palette, so the set reads as one family instead of a pile
## of unrelated pictures.
##
## The icon id is stable and matches the asset ids in
## docs/production/ART_ASSET_CATALOG.md: a real sprite can replace the
## drawing later without touching the scenes that use the icon.

## Which icon to draw. See ICON_* below for the known ids.
@export var icon_id: StringName = &"item":
	set(value):
		icon_id = value
		queue_redraw()

## Multiplies the palette colour. The default keeps the palette colour.
@export var tint: Color = Color.WHITE:
	set(value):
		tint = value
		queue_redraw()

const ICON_HEALTH: StringName = &"health"
const ICON_CURRENCY: StringName = &"currency"
const ICON_WEAPON: StringName = &"weapon"
const ICON_CONSUMABLE: StringName = &"consumable"
const ICON_PASSIVE: StringName = &"passive"
const ICON_ITEM: StringName = &"item"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	match icon_id:
		ICON_HEALTH:
			_draw_heart()
		ICON_CURRENCY:
			_draw_diamond()
		ICON_WEAPON:
			_draw_sword()
		ICON_CONSUMABLE:
			_draw_flask()
		ICON_PASSIVE:
			_draw_shield()
		_:
			_draw_pouch()


## The icon that belongs to an item kind.
static func icon_for_kind(kind: ItemDefinition.Kind) -> StringName:
	match kind:
		ItemDefinition.Kind.WEAPON:
			return ICON_WEAPON
		ItemDefinition.Kind.PASSIVE:
			return ICON_PASSIVE
		ItemDefinition.Kind.CONSUMABLE:
			return ICON_CONSUMABLE
	return ICON_ITEM


# --- Drawing helpers --------------------------------------------------------

## Draws a polygon given in a normalised 0..1 box.
func _poly(points: Array, color: Color) -> void:
	var scaled := PackedVector2Array()
	for point in points:
		scaled.append(Vector2(point[0] * size.x, point[1] * size.y))
	draw_colored_polygon(scaled, color)


## Draws a circle given as a normalised centre and radius.
func _circle(center: Vector2, radius: float, color: Color) -> void:
	draw_circle(
		Vector2(center.x * size.x, center.y * size.y),
		radius * minf(size.x, size.y),
		color
	)


## The palette colour of the icon, scaled by the tint.
func _color(base: Color) -> Color:
	return Color(base.r * tint.r, base.g * tint.g, base.b * tint.b, base.a * tint.a)


# --- The icons --------------------------------------------------------------

## A heart for the health.
func _draw_heart() -> void:
	var red := _color(UiPalette.ACCENT_RED)
	_circle(Vector2(0.30, 0.33), 0.25, red)
	_circle(Vector2(0.70, 0.33), 0.25, red)
	_poly([Vector2(0.06, 0.40), Vector2(0.94, 0.40), Vector2(0.50, 0.95)], red)
	# The shine makes the flat shape read as a filled volume.
	_circle(Vector2(0.34, 0.27), 0.07, _color(Color(1, 1, 1, 0.45)))


## A cut gem for the currency.
func _draw_diamond() -> void:
	var gold := _color(UiPalette.ACCENT_GOLD)
	_poly(
		[Vector2(0.50, 0.03), Vector2(0.95, 0.42), Vector2(0.50, 0.97), Vector2(0.05, 0.42)],
		gold
	)
	_poly(
		[Vector2(0.50, 0.03), Vector2(0.50, 0.97), Vector2(0.05, 0.42)],
		_color(gold.lerp(Color.BLACK, 0.22))
	)
	_poly(
		[Vector2(0.50, 0.03), Vector2(0.95, 0.42), Vector2(0.50, 0.97)],
		_color(gold.lerp(Color.WHITE, 0.25))
	)


## A sword for the weapon slot.
func _draw_sword() -> void:
	var gold := _color(UiPalette.ACCENT_GOLD)
	var steel := _color(Color(0.78, 0.85, 0.95))
	_poly([Vector2(0.44, 0.05), Vector2(0.56, 0.17), Vector2(0.56, 0.62), Vector2(0.44, 0.70)], steel)
	_poly([Vector2(0.18, 0.64), Vector2(0.82, 0.64), Vector2(0.82, 0.74), Vector2(0.18, 0.74)], gold)
	_poly([Vector2(0.45, 0.74), Vector2(0.55, 0.74), Vector2(0.55, 0.92), Vector2(0.45, 0.92)], gold.lerp(Color.BLACK, 0.3))
	_circle(Vector2(0.50, 0.95), 0.07, gold)


## A flask for the consumables.
func _draw_flask() -> void:
	var glass := _color(UiPalette.ACCENT_GREEN)
	_poly([Vector2(0.35, 0.02), Vector2(0.65, 0.02), Vector2(0.62, 0.13), Vector2(0.38, 0.13)], glass.lerp(Color.BLACK, 0.35))
	_poly([Vector2(0.40, 0.13), Vector2(0.60, 0.13), Vector2(0.60, 0.32), Vector2(0.40, 0.32)], glass)
	_poly([Vector2(0.40, 0.32), Vector2(0.60, 0.32), Vector2(0.82, 0.93), Vector2(0.18, 0.93)], glass)
	_poly(
		[Vector2(0.33, 0.56), Vector2(0.67, 0.56), Vector2(0.78, 0.89), Vector2(0.22, 0.89)],
		_color(glass.lerp(Color.BLACK, 0.28))
	)


## A shield for the passive equipment.
func _draw_shield() -> void:
	var blue := _color(UiPalette.ACCENT_BLUE)
	_poly(
		[Vector2(0.50, 0.03), Vector2(0.90, 0.18), Vector2(0.90, 0.52), Vector2(0.50, 0.96), Vector2(0.10, 0.52), Vector2(0.10, 0.18)],
		blue
	)
	_poly(
		[Vector2(0.50, 0.16), Vector2(0.78, 0.26), Vector2(0.78, 0.50), Vector2(0.50, 0.82), Vector2(0.22, 0.50), Vector2(0.22, 0.26)],
		_color(blue.lerp(Color.BLACK, 0.25))
	)


## A tied pouch for everything that has no icon of its own.
func _draw_pouch() -> void:
	var muted := _color(UiPalette.TEXT_MUTED)
	_poly([Vector2(0.34, 0.08), Vector2(0.66, 0.08), Vector2(0.60, 0.28), Vector2(0.40, 0.28)], muted)
	_poly([Vector2(0.26, 0.26), Vector2(0.74, 0.26), Vector2(0.84, 0.94), Vector2(0.16, 0.94)], muted.lerp(Color.BLACK, 0.18))
