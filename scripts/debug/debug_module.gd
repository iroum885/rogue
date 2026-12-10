class_name DebugModule
extends Node

## Scene-local debug console embedded in the main game window.
## Gameplay systems provide immutable diagnostic snapshots; this module only
## presents them and accepts a small allow-list of read-only commands.

const MAX_EVENTS: int = 120
const DISPLAY_EVENTS: int = 80
const REFRESH_INTERVAL_SEC: float = 0.20
const TOGGLE_KEY: Key = KEY_F9
const SIDEBAR_WIDTH: float = 420.0
const GROUP_NAME: StringName = &"debug_module"
const EMPTY_SNAPSHOT: String = "No diagnostics registered."

var is_open: bool = false
var _refresh_elapsed: float = 0.0
var _events: Array[String] = []
var _snapshot_sections: Dictionary = {}
## Registered diagnostics sections in the order they are rendered.
var _section_titles: Dictionary = {}
var _section_order: Array[StringName] = []
## Commands the module forwards to whoever registered them.
var _command_handlers: Dictionary = {}
var _command_usage: Dictionary = {}
var _panel: PanelContainer
var _sidebar_host: Control
var _terminal_text: RichTextLabel
var _diagnostics_text: RichTextLabel
var _command_input: LineEdit
var _footer: Label
var _diagnostics_heading: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP_NAME)
	# The built-in sections keep the current behaviour. A scene that needs
	# more registers its own; the module never assumes what they mean.
	register_section(&"input", "INPUT")
	register_section(&"combat", "COMBAT / AI")
	var user_args := OS.get_cmdline_user_args()
	if user_args.has("--debug") or user_args.has("--debug-combat") or user_args.has("--input-debug"):
		set_open(true)


## Returns the debug module that owns the in-window sidebar, if any.
## Gameplay scenes use this instead of creating a second module, so F9 is
## handled exactly once per run.
static func find_in_tree(tree: SceneTree) -> DebugModule:
	if tree == null:
		return null
	return tree.get_first_node_in_group(GROUP_NAME) as DebugModule


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == TOGGLE_KEY:
		set_open(not is_open)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_open:
		return
	_refresh_elapsed += delta
	if _refresh_elapsed < REFRESH_INTERVAL_SEC:
		return
	_refresh_elapsed = 0.0
	_refresh_text()


func mount_sidebar(parent: Control) -> void:
	if _panel != null:
		_panel.queue_free()
	_sidebar_host = parent
	_panel = _build_console(parent)
	_apply_open_state()


func attach_sidebar(parent: Control) -> void:
	mount_sidebar(parent)


## Standalone scenes (run directly with F6 or as main scene) have no shell to
## host the sidebar. This gives them the same sidebar as a right-anchored
## overlay so debug tooling keeps working without the combined layout.
func ensure_overlay_sidebar() -> void:
	if _sidebar_host != null:
		return
	var layer := CanvasLayer.new()
	layer.name = "DebugSidebarLayer"
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	var host := VBoxContainer.new()
	host.name = "DebugSidebarHost"
	host.anchor_left = 1.0
	host.anchor_right = 1.0
	host.anchor_top = 0.0
	host.anchor_bottom = 1.0
	host.offset_left = -SIDEBAR_WIDTH
	host.offset_right = 0.0
	host.offset_top = 0.0
	host.offset_bottom = 0.0
	layer.add_child(host)
	mount_sidebar(host)


func set_open(open: bool) -> void:
	is_open = open
	_apply_open_state()
	if open:
		_refresh_text()
		if _command_input != null:
			_command_input.grab_focus()


## Hiding the sidebar host (not just the panel) lets the HBoxContainer hand the
## released width back to the game area, so the game fills the whole window.
func _apply_open_state() -> void:
	if _sidebar_host != null:
		_sidebar_host.visible = is_open
	if _panel != null:
		_panel.visible = is_open


func toggle() -> void:
	set_open(not is_open)


func is_visible() -> bool:
	return is_open


## Business modules hand this module immutable, display-ready diagnostics.
## They remain the authority for interpreting their own runtime state.
func set_snapshot(domain: StringName, lines: Array[String]) -> void:
	if not _section_titles.has(domain):
		# An unknown domain still shows up, so a scene that forgot to
		# register a title never loses its data silently.
		register_section(domain, String(domain))
	_snapshot_sections[domain] = lines.duplicate()


## Registers a diagnostics section and the title it is rendered under.
## The module only knows how to render what a scene registered; it never
## assumes what the numbers mean.
func register_section(domain: StringName, title: String) -> void:
	if _section_titles.has(domain):
		_section_titles[domain] = title
		_update_heading()
		return
	_section_titles[domain] = title
	_section_order.append(domain)
	_update_heading()


## Registers a command. The module forwards the whole command line to the
## handler and prints whatever the handler answers, so a scene owns its own
## commands without the module knowing they exist.
func register_command(name: StringName, handler: Callable, usage: String) -> void:
	_command_handlers[name] = handler
	_command_usage[name] = usage
	_update_footer()


## The sections that are currently registered, in render order.
func get_registered_sections() -> Array[StringName]:
	return _section_order.duplicate()


## The commands that are currently registered.
func get_registered_commands() -> Array[StringName]:
	var names: Array[StringName] = []
	for name in _command_handlers.keys():
		names.append(StringName(name))
	return names


## Records only low-frequency events into a fixed-capacity in-memory buffer.
## No console or disk logging is performed.
func record_event(message: String) -> void:
	var elapsed_sec := float(Time.get_ticks_msec()) / 1000.0
	_events.append("[%08.2f] %s" % [elapsed_sec, message])
	while _events.size() > MAX_EVENTS:
		_events.pop_front()
	if is_open:
		_refresh_terminal()


func _build_console(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "DebugSidebar"
	panel.custom_minimum_size = Vector2(SIDEBAR_WIDTH, 0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("111821")
	panel_style.border_color = Color("34475a")
	panel_style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", panel_style)
	parent.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "DEBUG CONSOLE"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("d8e6f3"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var toggle_hint := Label.new()
	toggle_hint.text = "F9 隐藏"
	toggle_hint.add_theme_font_size_override("font_size", 12)
	toggle_hint.add_theme_color_override("font_color", Color("8294a5"))
	header.add_child(toggle_hint)

	var subtitle := Label.new()
	subtitle.text = "● LIVE  |  日志仅保存在本次运行内存中"
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", Color("72d6a0"))
	column.add_child(subtitle)

	var divider := HSeparator.new()
	column.add_child(divider)

	var terminal_heading := Label.new()
	terminal_heading.text = "SERIAL OUTPUT  ·  最近事件"
	terminal_heading.add_theme_font_size_override("font_size", 13)
	column.add_child(terminal_heading)

	var terminal_frame := PanelContainer.new()
	terminal_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	terminal_frame.custom_minimum_size = Vector2(0, 250)
	var terminal_style := StyleBoxFlat.new()
	terminal_style.bg_color = Color("080d12")
	terminal_style.border_color = Color("263746")
	terminal_style.set_border_width_all(1)
	terminal_frame.add_theme_stylebox_override("panel", terminal_style)
	column.add_child(terminal_frame)

	_terminal_text = RichTextLabel.new()
	_terminal_text.bbcode_enabled = false
	_terminal_text.fit_content = false
	_terminal_text.scroll_active = true
	_terminal_text.selection_enabled = true
	_terminal_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_terminal_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_terminal_text.add_theme_font_size_override("normal_font_size", 13)
	_terminal_text.add_theme_color_override("default_color", Color("a9c5d8"))
	terminal_frame.add_child(_terminal_text)

	var diagnostics_heading := Label.new()
	diagnostics_heading.text = "SNAPSHOTS"
	diagnostics_heading.add_theme_font_size_override("font_size", 13)
	column.add_child(diagnostics_heading)
	_diagnostics_heading = diagnostics_heading
	_diagnostics_text = RichTextLabel.new()
	_diagnostics_text.bbcode_enabled = false
	_diagnostics_text.fit_content = false
	_diagnostics_text.scroll_active = true
	_diagnostics_text.custom_minimum_size = Vector2(0, 170)
	_diagnostics_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diagnostics_text.add_theme_font_size_override("normal_font_size", 12)
	_diagnostics_text.add_theme_color_override("default_color", Color("c4d2df"))
	column.add_child(_diagnostics_text)

	var command_row := HBoxContainer.new()
	command_row.add_theme_constant_override("separation", 6)
	column.add_child(command_row)
	var prompt := Label.new()
	prompt.text = ">"
	prompt.add_theme_color_override("font_color", Color("72d6a0"))
	command_row.add_child(prompt)
	_command_input = LineEdit.new()
	_command_input.placeholder_text = "命令（help 查看白名单）"
	_command_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_command_input.clear_button_enabled = true
	_command_input.text_submitted.connect(_on_command_submitted)
	command_row.add_child(_command_input)

	var footer := Label.new()
	footer.text = "help · clear · status · input · combat · close"
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", Color("8294a5"))
	column.add_child(footer)
	_footer = footer
	_update_heading()
	return panel


func _refresh_text() -> void:
	_refresh_terminal()
	if _diagnostics_text == null:
		return
	var blocks: Array[String] = []
	for domain in _section_order:
		blocks.append("%s\n%s" % [
			str(_section_titles.get(domain, String(domain))),
			_join_section(domain, EMPTY_SNAPSHOT),
		])
	_diagnostics_text.text = "\n\n".join(blocks)


func _refresh_terminal() -> void:
	if _terminal_text == null:
		return
	if _events.is_empty():
		_terminal_text.text = "Waiting for events..."
		return
	var start_index := maxi(_events.size() - DISPLAY_EVENTS, 0)
	var recent: Array[String] = []
	for index in range(start_index, _events.size()):
		recent.append(_events[index])
	_terminal_text.text = "\n".join(recent)
	_terminal_text.scroll_to_line(_terminal_text.get_line_count())


func _join_section(domain: StringName, empty_text: String) -> String:
	var lines: Array = _snapshot_sections.get(domain, [])
	if lines.is_empty():
		return empty_text
	var result: Array[String] = []
	for line in lines:
		result.append(str(line))
	return "\n".join(result)


func _on_command_submitted(raw_command: String) -> void:
	var command := raw_command.strip_edges().to_lower()
	_command_input.clear()
	if command.is_empty():
		return
	var elapsed_sec := float(Time.get_ticks_msec()) / 1000.0
	_events.append("[%08.2f] > %s" % [elapsed_sec, command])
	while _events.size() > MAX_EVENTS:
		_events.pop_front()
	var response := _execute_command(command)
	if not response.is_empty():
		_append_command_response(response)
	_refresh_text()
	if is_open:
		_command_input.grab_focus()


func _execute_command(command: String) -> String:
	match command:
		"help":
			var extra := ""
			for name in _command_handlers.keys():
				extra += "\n  %s — %s" % [name, _command_usage.get(name, "")]
			return "Commands: help, clear, status, input, combat, close.%s\nBuilt-ins are read-only; a registered command acts on the scene that registered it." % extra
		"clear":
			_events.clear()
			return "[system] terminal buffer cleared"
		"status":
			var domains: Array[String] = []
			for domain in _section_order:
				domains.append(str(domain))
			var domain_text := ", ".join(domains) if not domains.is_empty() else "none"
			var commands: Array[String] = []
			for name in _command_handlers.keys():
				commands.append(str(name))
			var command_text := ", ".join(commands) if not commands.is_empty() else "none"
			return "Debug sidebar: %s | sections: %s | registered commands: %s" % [
				"open" if is_open else "hidden", domain_text, command_text,
			]
		"input":
			return "INPUT\n%s" % _join_section(&"input", EMPTY_SNAPSHOT)
		"combat":
			return "COMBAT / AI\n%s" % _join_section(&"combat", EMPTY_SNAPSHOT)
		"close":
			set_open(false)
			return "[system] debug sidebar hidden"
		_:
			var handler := _find_command_handler(command)
			if handler.is_valid():
				return str(handler.call(command))
			return "[error] unknown command: %s (type help)" % command


## Finds the handler for a command line. The registered name is the first
## word, the rest of the line belongs to the handler.
func _find_command_handler(command: String) -> Callable:
	if command.is_empty():
		return Callable()
	var head := command.split(" ", false)[0]
	var handler: Variant = _command_handlers.get(StringName(head), null)
	if handler is Callable:
		return handler
	return Callable()


## Lists the built-in commands plus the registered ones in the footer.
func _update_footer() -> void:
	if _footer == null:
		return
	var names: Array[String] = ["help", "clear", "status", "input", "combat", "close"]
	for name in _command_handlers.keys():
		names.append(str(name))
	_footer.text = " · ".join(names)


## Names the registered sections in the heading, so a scene that adds its own
## section does not have to hide behind a hard coded title.
func _update_heading() -> void:
	if _diagnostics_heading == null:
		return
	var titles: Array[String] = []
	for domain in _section_order:
		titles.append(str(_section_titles.get(domain, String(domain))))
	_diagnostics_heading.text = "SNAPSHOTS · %s" % (" · ".join(titles) if not titles.is_empty() else "none")


func _append_command_response(message: String) -> void:
	for line in message.split("\n"):
		_events.append("           %s" % line)
	while _events.size() > MAX_EVENTS:
		_events.pop_front()
