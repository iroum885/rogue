class_name UiPalette
extends RefCounted

## The colours of the game interface, in one place.
##
## The theme resource (assets/ui/theme/game_theme.tres) and the runtime
## feedback code both read their colours from here, so a palette change
## reaches the whole interface at once instead of drifting apart between the
## theme and the scripts. The theme is generated from this palette by
## tools/build_ui_theme.gd, so the two cannot disagree.
##
## The colours follow the world palette that is already in the scenes: a cold
## blue night for the background, warm gold for the weapon slot, cyan for the
## player, red for the enemy and the health bar.

# --- Surfaces ---------------------------------------------------------------

## The darkest layer, behind everything in the world.
const BG_DEEP: Color = Color(0.055, 0.075, 0.12)
## Background of a framed panel, for example the HUD or the attribute menu.
const PANEL_BG: Color = Color(0.071, 0.086, 0.129, 0.96)
## The line that frames a panel.
const PANEL_BORDER: Color = Color(0.176, 0.216, 0.298)
## Background of a panel header.
const PANEL_HEADER_BG: Color = Color(0.098, 0.118, 0.176)
## Background of a row inside a panel.
const ROW_BG: Color = Color(0.129, 0.157, 0.227)
## Background of the row the player has selected.
const ROW_BG_SELECTED: Color = Color(0.180, 0.235, 0.353)
## Background of a button.
const BUTTON_BG: Color = Color(0.129, 0.157, 0.227)
## Border of a button.
const BUTTON_BORDER: Color = Color(0.176, 0.216, 0.298)
## Background of a button under the pointer.
const BUTTON_BG_HOVER: Color = Color(0.180, 0.235, 0.353)
## Border of a focused button.
const BUTTON_BORDER_FOCUS: Color = Color(0.24, 0.78, 0.92)

# --- Text -------------------------------------------------------------------

## The colour of a value the player has to read.
const TEXT_PRIMARY: Color = Color(0.86, 0.93, 1.0)
## The colour of a label that explains a value.
const TEXT_MUTED: Color = Color(0.60, 0.65, 0.74)
## The colour of a hint that is not important right now.
const TEXT_DIM: Color = Color(0.42, 0.47, 0.56)

# --- Accents ----------------------------------------------------------------

## Weapons and currency.
const ACCENT_GOLD: Color = Color(0.98, 0.85, 0.45)
## The player.
const ACCENT_CYAN: Color = Color(0.24, 0.78, 0.92)
## The enemy and the danger.
const ACCENT_RED: Color = Color(0.93, 0.32, 0.35)
## Consumables.
const ACCENT_GREEN: Color = Color(0.55, 0.90, 0.60)
## Passive equipment.
const ACCENT_BLUE: Color = Color(0.45, 0.78, 0.95)

# --- Feedback ---------------------------------------------------------------

## Fill of the health bar while the character is comfortable.
const HP_FILL: Color = Color(0.93, 0.32, 0.35)
## Fill of the health bar when the character is nearly dead.
const HP_FILL_LOW: Color = Color(1.0, 0.55, 0.25)
## The empty part of the health bar.
const HP_BACKGROUND: Color = Color(0.086, 0.102, 0.141)
## The damage number of a normal hit on an enemy.
const DAMAGE_TEXT: Color = Color(1.0, 0.93, 0.78)
## The damage number of a hit on the player.
const DAMAGE_TEXT_PLAYER: Color = Color(1.0, 0.55, 0.52)
## The damage number of a critical hit.
const CRIT_TEXT: Color = Color(1.0, 0.82, 0.35)
## The sparks of a normal hit.
const SPARK: Color = Color(1.0, 0.88, 0.55)
## The sparks of a critical hit.
const SPARK_CRIT: Color = Color(1.0, 0.72, 0.28)


## The colour of the health bar fill for the given health.
## The bar turns orange when the character is close to dying, so the state
## is readable without looking at the numbers.
static func health_fill_color(current: int, maximum: int) -> Color:
	if maximum <= 0:
		return HP_FILL
	if current <= maxi(1, int(round(float(maximum) * 0.25))):
		return HP_FILL_LOW
	return HP_FILL
