extends SceneTree

## Captures a screenshot of a scene, so the look of the interface can be
## checked without a human in front of the game.
##
## Run from the repository root:
##   godot --path . --script res://tools/capture_screenshot.gd -- <scene path> <output path> [options]
##
## The options are:
##   --frames N   how many frames the scene runs before the picture is
##                taken; the default is 120, which is enough for the combat
##                scene to have spawned a wave.
##   --open PATH  opens a panel of the scene before the picture is taken,
##                for example CanvasLayer/EquipmentMenu.
##   --press LIST presses input actions before the picture is taken. The
##                list is comma separated and every entry may carry the
##                number of frames the action is held down:
##                move_right:150,pickup:1
##   --settle N   waits N frames after the presses before the picture is
##                taken, so an action that is still playing (an attack in its
##                active phase, for example) can be caught in the frame.
##
## For example:
##   godot --path . --script res://tools/capture_screenshot.gd -- \
##       res://scenes/combat/side_scroller_demo.tscn out.png \
##       --frames 60 --open CanvasLayer/EquipmentMenu --press "move_right:45,pickup:1"
##
## The window is opened for the capture, so the command needs a display. It
## cannot run with --headless, because the headless renderer draws nothing.

const DEFAULT_FRAMES: int = 120
## Frames an action is held down when the list does not say otherwise.
const DEFAULT_HOLD_FRAMES: int = 3


func _initialize() -> void:
	_run()


func _run() -> void:
	var arguments := _user_arguments()
	if arguments.size() < 2:
		printerr("usage: godot --path . --script res://tools/capture_screenshot.gd -- <scene> <output.png> [--frames N] [--open PATH] [--press LIST] [--settle N]")
		quit(1)
		return
	var scene_path := arguments[0]
	var output_path := arguments[1]
	var options := _parse_options(arguments)
	var frames: int = int(options.get("frames", DEFAULT_FRAMES))
	var open_path := String(options.get("open", ""))
	var press_list := String(options.get("press", ""))
	var settle: int = int(options.get("settle", 0))

	if not ResourceLoader.exists(scene_path):
		printerr("FAIL: %s does not exist" % scene_path)
		quit(1)
		return
	var scene := ResourceLoader.load(scene_path) as PackedScene
	if scene == null:
		printerr("FAIL: %s cannot be loaded as a scene" % scene_path)
		quit(1)
		return

	var scene_root := scene.instantiate()
	root.add_child(scene_root)
	for index in frames:
		await process_frame

	if press_list != "":
		for entry in press_list.split(",", false):
			var parts := entry.split(":")
			var action := StringName(parts[0].strip_edges())
			var hold_frames := DEFAULT_HOLD_FRAMES
			if parts.size() > 1:
				hold_frames = int(parts[1])
			await _press(action, hold_frames)

	for index in maxi(settle, 0):
		await process_frame

	if open_path != "":
		var panel := scene_root.get_node_or_null(open_path)
		if panel == null:
			printerr("FAIL: %s is not part of %s" % [open_path, scene_path])
			quit(1)
			return
		if panel is CanvasItem:
			(panel as CanvasItem).visible = true
		if panel.has_method("open"):
			panel.call("open")
		for index in 8:
			await process_frame

	var image := root.get_texture().get_image()
	if image == null:
		printerr("FAIL: the viewport produced no image")
		quit(1)
		return
	var error := image.save_png(output_path)
	if error != OK:
		printerr("FAIL: could not write %s (error %d)" % [output_path, error])
		quit(1)
		return
	print("screenshot written to %s" % output_path)
	quit(0)


## The arguments behind the `--` of the command line.
func _user_arguments() -> PackedStringArray:
	var arguments := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		arguments.append(argument)
	return arguments


## Reads the named options behind the scene and the output path.
##
## The options are named instead of positional, so an option that is not
## used does not leave a hole in the command line.
func _parse_options(arguments: PackedStringArray) -> Dictionary:
	var options: Dictionary = {}
	var index := 2
	while index < arguments.size():
		var name := arguments[index]
		if not name.begins_with("--"):
			index += 1
			continue
		var key := name.substr(2)
		if index + 1 >= arguments.size():
			options[key] = ""
			break
		options[key] = arguments[index + 1]
		index += 2
	return options


## Holds an action down for a number of frames.
##
## The press has to start right after a frame boundary: an action is
## stamped with the frame it was pressed in, so a press in the middle of a
## frame would be missed by the character that reads it.
func _press(action: StringName, hold_frames: int) -> void:
	if not InputMap.has_action(action):
		printerr("FAIL: %s is not a known action" % action)
		return
	await process_frame
	Input.action_press(action)
	for index in hold_frames:
		await process_frame
	Input.action_release(action)
	await process_frame
