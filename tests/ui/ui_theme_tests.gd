extends SceneTree

## Checks the interface theme and the interface layout.
##
## The theme is the single source of truth for the look of the interface, so
## the checks read the palette and the theme and compare them: a theme that
## was edited by hand instead of generated would drift away from the palette
## and fail this test.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/ui/ui_theme_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const DEMO_SCENE: PackedScene = preload("res://scenes/combat/side_scroller_demo.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player/player_character.tscn")
const MENU_SCENE: PackedScene = preload("res://scenes/ui/menus/equipment_menu.tscn")
const IRON_SWORD: WeaponDefinition = preload("res://data/weapons/iron_sword.tres")
## Hard frame budget so a broken scene fails instead of hanging.
const MAX_FRAMES: int = 900

var _failures: int = 0
var _checks: int = 0
var _frames: int = 0


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)


func _tick() -> void:
	_frames += 1
	if _frames > MAX_FRAMES:
		printerr("FAIL: exceeded the %d frame budget" % MAX_FRAMES)
		_finish()


func _finish() -> void:
	if _failures == 0:
		print("ui theme tests: %d checks passed after %d frames" % [_checks, _frames])
		quit(0)
		return
	printerr("ui theme tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _run() -> void:
	await _check_theme()
	await _check_hud()
	await _check_menu()
	_finish()


# --- The theme ---------------------------------------------------------------

func _check_theme() -> void:
	var theme_path := String(ProjectSettings.get_setting("gui/theme/custom", ""))
	_check(not theme_path.is_empty(), "the project sets a theme")
	if theme_path.is_empty():
		return
	var theme := ResourceLoader.load(theme_path) as Theme
	_check(theme != null, "the project theme loads")
	if theme == null:
		return

	# The theme is generated from the palette, so the two must not drift
	# apart. A hand edited theme fails here.
	var button_box := theme.get_stylebox("normal", "Button") as StyleBoxFlat
	_check(button_box != null, "the theme styles the buttons")
	_check(
		button_box != null and button_box.bg_color.is_equal_approx(UiPalette.BUTTON_BG),
		"the button colour comes from the palette"
	)
	_check(
		theme.get_color("font_color", "Label").is_equal_approx(UiPalette.TEXT_PRIMARY),
		"the label colour comes from the palette"
	)
	_check(
		theme.get_color("font_color", &"HudTitle").is_equal_approx(UiPalette.ACCENT_GOLD),
		"the heading style comes from the palette"
	)
	_check(
		theme.get_type_variation_base(&"HudTitle") == &"Label",
		"the named text styles inherit from the base style"
	)

	# The theme has to reach the running game, not only the resource file.
	var probe := Button.new()
	root.add_child(probe)
	await process_frame
	var applied := probe.get_theme_stylebox("normal") as StyleBoxFlat
	_check(
		applied != null and applied.bg_color.is_equal_approx(UiPalette.BUTTON_BG),
		"the project theme styles the controls of the running game"
	)
	probe.queue_free()


# --- The HUD -----------------------------------------------------------------

func _check_hud() -> void:
	var demo := DEMO_SCENE.instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	_tick()

	var hud := demo.get_node_or_null("CanvasLayer/HUD")
	_check(hud != null, "the demo scene carries a HUD")

	var health_bar := demo.get_node_or_null(
		"CanvasLayer/HUD/TopLeftPanel/Rows/HealthRow/HealthBar"
	) as ProgressBar
	_check(health_bar != null, "the HUD shows a health bar")

	var health_icon := demo.get_node_or_null(
		"CanvasLayer/HUD/TopLeftPanel/Rows/HealthRow/HealthIcon"
	) as UiIcon
	_check(health_icon != null, "the health bar carries an icon")
	_check(
		health_icon != null and health_icon.icon_id == UiIcon.ICON_HEALTH,
		"the health icon says what it is"
	)

	# Every carried slot has its own icon, so the rows can be read without
	# reading the text.
	var slot_icons := {
		"CanvasLayer/HUD/CarriedPanel/Rows/WeaponRow/WeaponIcon": UiIcon.ICON_WEAPON,
		"CanvasLayer/HUD/CarriedPanel/Rows/ConsumableRow/ConsumableIcon": UiIcon.ICON_CONSUMABLE,
		"CanvasLayer/HUD/CarriedPanel/Rows/PassiveRow/PassiveIcon": UiIcon.ICON_PASSIVE,
	}
	for icon_path in slot_icons:
		var icon := demo.get_node_or_null(icon_path) as UiIcon
		_check(icon != null, "the HUD has the %s" % icon_path.get_file())
		_check(
			icon != null and icon.icon_id == slot_icons[icon_path],
			"the %s says what it is" % icon_path.get_file()
		)

	# The bar follows the health of the character.
	var player := demo.get_node_or_null("Player") as PlayerCharacter
	_check(player != null, "the demo scene carries a player")
	if player == null or health_bar == null:
		return
	_check(
		health_bar.max_value == player.max_health,
		"the health bar starts at the maximum health"
	)
	player.health_component.apply_damage(1)
	await process_frame
	_tick()
	_check(
		health_bar.value == player.current_health,
		"the health bar follows the health of the character"
	)
	var health_label := demo.get_node_or_null(
		"CanvasLayer/HUD/TopLeftPanel/Rows/HealthRow/HealthLabel"
	) as Label
	_check(
		health_label != null and health_label.text == "%d / %d" % [
			player.current_health, player.max_health
		],
		"the health numbers follow the health of the character"
	)


# --- The attribute menu ------------------------------------------------------

func _check_menu() -> void:
	var player := PLAYER_SCENE.instantiate() as PlayerCharacter
	root.add_child(player)
	var menu := MENU_SCENE.instantiate() as EquipmentMenu
	root.add_child(menu)
	await process_frame
	await process_frame

	player.inventory.add(IRON_SWORD)
	await process_frame
	menu.setup(player.inventory, player.pickup_component)
	menu.open()
	await process_frame
	_tick()

	var rows := menu.get_node_or_null("Panel/Layout/WeaponSection/WeaponRows")
	_check(rows != null, "the menu keeps the weapon rows")
	if rows == null:
		return
	_check(rows.get_child_count() == 1, "the menu lists the carried weapon")

	var row := rows.get_child(0)
	var icon: UiIcon = null
	var label: Label = null
	for child in row.get_children():
		if child is UiIcon:
			icon = child as UiIcon
		elif child is Label:
			label = child as Label
	_check(icon != null, "every item row carries an icon")
	_check(
		icon != null and icon.icon_id == UiIcon.ICON_WEAPON,
		"the icon of a row says what the item is"
	)
	_check(label != null, "every item row names the item")
	var background: StyleBox = null
	if label != null:
		background = label.get_theme_stylebox("normal")
	_check(background is StyleBoxFlat, "every item row has a background")
	_check(
		background is StyleBoxFlat
			and (background as StyleBoxFlat).bg_color.is_equal_approx(UiPalette.ROW_BG_SELECTED),
		"the selected row is highlighted"
	)

	# The panel itself is a framed surface instead of a flat rectangle.
	var panel := menu.get_node_or_null("Panel")
	_check(panel is PanelContainer, "the menu is drawn as a panel")
	var panel_box: StyleBox = null
	if panel != null:
		panel_box = panel.get_theme_stylebox("panel")
	_check(panel_box is StyleBoxFlat, "the panel carries the frame of the theme")
	menu.close()
