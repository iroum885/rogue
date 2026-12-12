extends SceneTree

## Builds the project interface theme from the shared palette.
##
## The theme is a generated artifact: scripts/ui/ui_palette.gd is the single
## source of truth for the colours, and this script turns them into the Theme
## resource the project loads. Run it after a palette change:
##
##   godot --headless --path . --script res://tools/build_ui_theme.gd
##
## The generated resource is committed, so a plain clone never has to run
## this script.

const THEME_PATH: String = "res://assets/ui/theme/game_theme.tres"


func _initialize() -> void:
	var theme := _build_theme()
	# The saver does not create the directory it writes into.
	DirAccess.make_dir_recursive_absolute(THEME_PATH.get_base_dir())
	var error := ResourceSaver.save(theme, THEME_PATH)
	if error != OK:
		printerr("FAIL: could not write %s (error %d)" % [THEME_PATH, error])
		quit(1)
		return
	# The saved resource is what the project actually loads, so it is read
	# back: a theme that does not survive the round trip would look fine
	# here and break in the game.
	var loaded := ResourceLoader.load(THEME_PATH) as Theme
	if loaded == null:
		printerr("FAIL: the saved theme cannot be loaded back")
		quit(1)
		return
	print("theme written to %s" % THEME_PATH)
	print("type variations kept: %s" % str(loaded.get_type_variation_base(&"HudTitle")))
	quit(0)


# --- Theme construction ------------------------------------------------------

func _build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 16

	_build_label(theme)
	_build_button(theme)
	_build_panels(theme)
	_build_progress_bar(theme)
	_build_containers(theme)
	_build_separator(theme)
	_build_variations(theme)
	return theme


## The base text style: readable on a dark background because every glyph
## carries a dark outline.
func _build_label(theme: Theme) -> void:
	theme.set_color("font_color", "Label", UiPalette.TEXT_PRIMARY)
	theme.set_font_size("font_size", "Label", 16)
	theme.set_color("font_outline_color", "Label", Color(0.02, 0.025, 0.05, 0.9))
	theme.set_constant("outline_size", "Label", 4)


func _build_button(theme: Theme) -> void:
	theme.set_stylebox("normal", "Button", _button_box(
		UiPalette.BUTTON_BG, UiPalette.BUTTON_BORDER))
	theme.set_stylebox("hover", "Button", _button_box(
		UiPalette.BUTTON_BG_HOVER, UiPalette.ACCENT_BLUE))
	theme.set_stylebox("pressed", "Button", _button_box(
		Color(0.098, 0.125, 0.192), UiPalette.ACCENT_BLUE))
	theme.set_stylebox("focus", "Button", _button_box(
		Color(0, 0, 0, 0), UiPalette.BUTTON_BORDER_FOCUS, 2))
	theme.set_stylebox("disabled", "Button", _button_box(
		Color(0.098, 0.110, 0.145), Color(0.153, 0.169, 0.204)))
	theme.set_color("font_color", "Button", UiPalette.TEXT_PRIMARY)
	theme.set_color("font_hover_color", "Button", Color(1, 1, 1))
	theme.set_color("font_pressed_color", "Button", UiPalette.TEXT_PRIMARY)
	theme.set_color("font_focus_color", "Button", Color(1, 1, 1))
	theme.set_color("font_disabled_color", "Button", UiPalette.TEXT_DIM)
	theme.set_font_size("font_size", "Button", 15)
	theme.set_color("font_outline_color", "Button", Color(0.02, 0.025, 0.05, 0.8))
	theme.set_constant("outline_size", "Button", 3)


func _build_panels(theme: Theme) -> void:
	var panel := _panel_box(UiPalette.PANEL_BG, UiPalette.PANEL_BORDER)
	theme.set_stylebox("panel", "Panel", panel)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("panel", "PopupMenu", _panel_box(
		UiPalette.PANEL_HEADER_BG, UiPalette.PANEL_BORDER))


func _build_progress_bar(theme: Theme) -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = UiPalette.HP_BACKGROUND
	background.border_color = UiPalette.PANEL_BORDER
	background.set_border_width_all(1)
	background.set_corner_radius_all(3)
	theme.set_stylebox("background", "ProgressBar", background)

	var fill := StyleBoxFlat.new()
	fill.bg_color = UiPalette.HP_FILL
	fill.set_corner_radius_all(3)
	theme.set_stylebox("fill", "ProgressBar", fill)

	theme.set_color("font_color", "ProgressBar", UiPalette.TEXT_PRIMARY)
	theme.set_font_size("font_size", "ProgressBar", 13)
	theme.set_color("font_outline_color", "ProgressBar", Color(0.02, 0.025, 0.05, 0.9))
	theme.set_constant("outline_size", "ProgressBar", 3)
	theme.set_constant("separation", "ProgressBar", 4)


func _build_containers(theme: Theme) -> void:
	theme.set_constant("separation", "HBoxContainer", 8)
	theme.set_constant("separation", "VBoxContainer", 6)
	theme.set_constant("margin_left", "MarginContainer", 12)
	theme.set_constant("margin_right", "MarginContainer", 12)
	theme.set_constant("margin_top", "MarginContainer", 10)
	theme.set_constant("margin_bottom", "MarginContainer", 10)


func _build_separator(theme: Theme) -> void:
	var line := StyleBoxFlat.new()
	line.bg_color = UiPalette.PANEL_BORDER
	line.content_margin_top = 1
	line.content_margin_bottom = 1
	theme.set_stylebox("separator", "HSeparator", line)
	theme.set_constant("separation", "HSeparator", 10)


## The named text styles of the interface.
##
## A variation inherits everything it does not define from its base type, so
## a heading only has to say what makes it a heading.
func _build_variations(theme: Theme) -> void:
	_variation(theme, &"HudTitle", &"Label")
	theme.set_color("font_color", &"HudTitle", UiPalette.ACCENT_GOLD)
	theme.set_font_size("font_size", &"HudTitle", 26)

	_variation(theme, &"HudValue", &"Label")
	theme.set_color("font_color", &"HudValue", UiPalette.TEXT_PRIMARY)
	theme.set_font_size("font_size", &"HudValue", 18)

	_variation(theme, &"HudHint", &"Label")
	theme.set_color("font_color", &"HudHint", UiPalette.TEXT_MUTED)
	theme.set_font_size("font_size", &"HudHint", 15)

	_variation(theme, &"SectionTitle", &"Label")
	theme.set_font_size("font_size", &"SectionTitle", 19)

	_variation(theme, &"MenuTitle", &"Label")
	theme.set_color("font_color", &"MenuTitle", UiPalette.ACCENT_GOLD)
	theme.set_font_size("font_size", &"MenuTitle", 30)

	_variation(theme, &"MenuHint", &"Label")
	theme.set_color("font_color", &"MenuHint", UiPalette.TEXT_MUTED)
	theme.set_font_size("font_size", &"MenuHint", 15)

	_variation(theme, &"MenuRow", &"Label")
	theme.set_font_size("font_size", &"MenuRow", 17)


func _variation(theme: Theme, variation: StringName, base: StringName) -> void:
	theme.set_type_variation(variation, base)


# --- Style helpers -----------------------------------------------------------

func _button_box(background: Color, border: Color, border_width: int = 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(4)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box


func _panel_box(background: Color, border: Color, border_width: int = 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(6)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	return box
