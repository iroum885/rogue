class_name DebugModule
extends Node

## Project-level, scene-local debug HUD.
##
## This initial implementation is attached to the combat scene rather than
## registered as an Autoload: it owns the F9 switch, UI visibility, low-rate
## snapshot refresh and a bounded in-memory event buffer. Gameplay systems
## provide their own diagnostic snapshots; this module only presents them.
##
## The panel is read-only and uses mouse_filter IGNORE so opening it never
## consumes gameplay input or changes pause/focus state.

const MAX_EVENTS: int = 80
const DISPLAY_EVENTS: int = 12
const REFRESH_INTERVAL_SEC: float = 0.20
const TOGGLE_KEY: Key = KEY_F9

var is_open: bool = false
var _refresh_elapsed: float = 0.0
var _events: Array[String] = []
var _snapshot_sections: Dictionary = {}

var _canvas_layer: CanvasLayer
var _panel: PanelContainer
var _input_text: RichTextLabel
var _combat_text: RichTextLabel
var _events_text: RichTextLabel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()
	var user_args := OS.get_cmdline_user_args()
	if user_args.has("--debug") or user_args.has("--debug-combat") or user_args.has("--input-debug"):
		set_open(true)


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


func set_open(open: bool) -> void:
	is_open = open
	if _panel != null:
		_panel.visible = open
	if open:
		_refresh_text()


func toggle() -> void:
	set_open(not is_open)


func is_visible() -> bool:
	return is_open


## Business modules hand this module immutable, display-ready diagnostics.
## They remain the authority for interpreting their own runtime state.
func set_snapshot(domain: StringName, lines: Array[String]) -> void:
	_snapshot_sections[domain] = lines.duplicate()


## Records only low-frequency events into a fixed-capacity ring buffer.
## No console or disk logging is performed.
func record_event(message: String) -> void:
	var elapsed_sec := float(Time.get_ticks_msec()) / 1000.0
	var time_text := "%.1f" % elapsed_sec
	_events.append("[%ss] %s" % [time_text, message])
	while _events.size() > MAX_EVENTS:
		_events.pop_front()


func _build_hud() -> void:
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.name = "DebugCanvasLayer"
	_canvas_layer.layer = 100
	_canvas_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_canvas_layer)

	_panel = PanelContainer.new()
	_panel.name = "DebugWindow"
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.anchor_left = 0.02
	_panel.anchor_top = 0.10
	_panel.anchor_right = 0.53
	_panel.anchor_bottom = 0.88
	_panel.offset_left = 0.0
	_panel.offset_top = 0.0
	_panel.offset_right = 0.0
	_panel.offset_bottom = 0.0
	_canvas_layer.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)

	var title := Label.new()
	title.text = "DEBUG MODULE  |  F9：关闭  |  只读诊断"
	title.add_theme_font_size_override("font_size", 19)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)

	var divider := HSeparator.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(divider)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(content)

	_input_text = _make_section(content, "INPUT")
	_combat_text = _make_section(content, "COMBAT / AI")
	_events_text = _make_section(content, "RECENT EVENTS (bounded, memory only)")


func _make_section(parent: VBoxContainer, title: String) -> RichTextLabel:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 15)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)

	var text := RichTextLabel.new()
	text.bbcode_enabled = false
	text.fit_content = true
	text.scroll_active = false
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(text)
	return text


func _refresh_text() -> void:
	if _input_text == null:
		return
	_input_text.text = _join_section(&"input", "No input diagnostics registered.")
	_combat_text.text = _join_section(&"combat", "No combat diagnostics registered.")
	if _events.is_empty():
		_events_text.text = "No recent events."
	else:
		var start_index := maxi(_events.size() - DISPLAY_EVENTS, 0)
		var recent: Array[String] = []
		for index in range(start_index, _events.size()):
			recent.append(_events[index])
		_events_text.text = "\n".join(recent)


func _join_section(domain: StringName, empty_text: String) -> String:
	var lines: Array = _snapshot_sections.get(domain, [])
	if lines.is_empty():
		return empty_text
	var result: Array[String] = []
	for line in lines:
		result.append(str(line))
	return "\n".join(result)
