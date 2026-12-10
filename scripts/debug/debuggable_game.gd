extends Control

## Single-window shell: the game renders in a scaled viewport on the left and
## the project debug console occupies a collapsible right-hand sidebar.
##
## The game area keeps the design aspect ratio and scales with the window, so
## the same 1280x720 layout stays readable at any window size.

const GAME_SCENE: PackedScene = preload("res://scenes/combat/side_scroller_demo.tscn")

@onready var _game_area: AspectRatioContainer = $Shell/Columns/GameArea
@onready var _game_host: SubViewportContainer = $Shell/Columns/GameArea/GameHost
@onready var _game_viewport: SubViewport = $Shell/Columns/GameArea/GameHost/GameViewport
@onready var _debug_sidebar: Control = $Shell/Columns/DebugSidebarHost
@onready var _debug_module: DebugModule = $DebugModule


func _ready() -> void:
	_debug_module.mount_sidebar(_debug_sidebar)
	_mount_game_scene()


func _mount_game_scene() -> void:
	var game_scene := GAME_SCENE.instantiate()
	game_scene.name = "GameScene"
	# Hand over the shell's module before the scene enters the tree, so the game
	# scene never creates a second module and F9 stays a single global switch.
	if game_scene.has_method("set_debug_module"):
		game_scene.call("set_debug_module", _debug_module)
	_game_viewport.add_child(game_scene)
