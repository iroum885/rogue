extends SceneTree

## Builds the character sprite atlases and their SpriteFrames resources.
##
## The source sheets are generated sprite sheets: a flat magenta background,
## a regular grid of cells and thin white separator lines.  This tool turns
## them into transparent atlases that the game can draw:
##
## - the magenta background and the magenta tinted white separator lines are
##   keyed out by colour, so the character silhouette stays crisp;
## - every cell is scaled down to the in-game size with an area average that
##   premultiplies the alpha, so the edges stay anti-aliased and no
##   background colour bleeds into them;
## - every animation row is aligned on its own ground line, so the character
##   stands on the same spot in every animation and in every weapon variant.
##
## The atlases and the SpriteFrames resources are generated artifacts.  Run
## this tool after a source sheet changes and do not edit them by hand:
##
##   godot --headless --path . --import
##   godot --headless --path . --script res://tools/build_sprite_sheets.gd
##
## The import step comes first because the SpriteFrames resource references
## the atlas as an imported texture.  The atlas bytes are stable, so a second
## run does not invalidate the import.

## One sheet: where the source lives, where the generated files go, how the
## grid is laid out and which animation owns which row.
const SHEETS: Array = [
	{
		"id": "player_bare_fists",
		"source": "res://assets/sprites/characters/player/player_bare_fists.png",
		"atlas": "res://assets/sprites/characters/player/player_bare_fists_atlas.png",
		"frames": "res://assets/sprites/characters/player/player_bare_fists_frames.tres",
		"cols": 6,
		"rows": 10,
		# The character height in the finished atlas, in pixels.  It matches the
		# height of the placeholder body, so the swap does not change the
		# character's size on screen.
		"target_height": 48.0,
		"animations": [
			{"name": "idle", "row": 0, "frames": 4, "fps": 6.0, "loop": true},
			{"name": "run", "row": 1, "frames": 6, "fps": 16.0, "loop": true},
			{"name": "jump", "row": 2, "frames": 4, "fps": 10.0, "loop": false},
			{"name": "dash", "row": 3, "frames": 3, "fps": 12.0, "loop": false},
			{"name": "hit", "row": 4, "frames": 2, "fps": 8.0, "loop": false},
			{"name": "knockdown", "row": 5, "frames": 3, "fps": 8.0, "loop": false},
			{"name": "death", "row": 6, "frames": 2, "fps": 6.0, "loop": false},
			{"name": "attack_a", "row": 7, "frames": 4, "fps": 16.0, "loop": false},
			{"name": "attack_b", "row": 8, "frames": 4, "fps": 16.0, "loop": false},
			{"name": "attack_c", "row": 9, "frames": 4, "fps": 12.0, "loop": false},
		],
	},
	{
		"id": "player_iron_sword",
		"source": "res://assets/sprites/characters/player/player_iron_sword.png",
		"atlas": "res://assets/sprites/characters/player/player_iron_sword_atlas.png",
		"frames": "res://assets/sprites/characters/player/player_iron_sword_frames.tres",
		"cols": 6,
		"rows": 10,
		"target_height": 48.0,
		"animations": [
			{"name": "idle", "row": 0, "frames": 4, "fps": 6.0, "loop": true},
			{"name": "run", "row": 1, "frames": 6, "fps": 16.0, "loop": true},
			{"name": "jump", "row": 2, "frames": 4, "fps": 10.0, "loop": false},
			{"name": "dash", "row": 3, "frames": 3, "fps": 12.0, "loop": false},
			{"name": "hit", "row": 4, "frames": 2, "fps": 8.0, "loop": false},
			{"name": "knockdown", "row": 5, "frames": 3, "fps": 8.0, "loop": false},
			{"name": "death", "row": 6, "frames": 2, "fps": 6.0, "loop": false},
			{"name": "attack_a", "row": 7, "frames": 4, "fps": 16.0, "loop": false},
			{"name": "attack_b", "row": 8, "frames": 4, "fps": 16.0, "loop": false},
			{"name": "attack_c", "row": 9, "frames": 4, "fps": 12.0, "loop": false},
		],
	},
	{
		"id": "grunt",
		"source": "res://assets/sprites/characters/enemies/grunt/grunt.png",
		"atlas": "res://assets/sprites/characters/enemies/grunt/grunt_atlas.png",
		"frames": "res://assets/sprites/characters/enemies/grunt/grunt_frames.tres",
		"cols": 6,
		"rows": 6,
		"target_height": 40.0,
		"animations": [
			{"name": "idle", "row": 0, "frames": 4, "fps": 6.0, "loop": true},
			{"name": "walk", "row": 1, "frames": 6, "fps": 12.0, "loop": true},
			{"name": "hit", "row": 2, "frames": 2, "fps": 8.0, "loop": false},
			{"name": "knockdown", "row": 3, "frames": 3, "fps": 8.0, "loop": false},
			{"name": "death", "row": 4, "frames": 2, "fps": 6.0, "loop": false},
			{"name": "claw", "row": 5, "frames": 4, "fps": 12.0, "loop": false},
		],
	},
]

## The colour rules that decide what is background.
##
## The flat magenta background has a high red-minus-green and a high
## blue-minus-green.  The separator lines are white tinted magenta, so they
## are bright and their blue channel is above their green channel.  The
## character's skin is a warm yellow, so its blue channel is below its green
## channel, and the enemy's dark crimson hide has a blue-minus-green far
## below the background's, which keeps it out of the background rule.
const MAGENTA_R_MINUS_G: int = 70
const MAGENTA_B_MINUS_G: int = 45
const LINE_MAX_VALUE: int = 235
const LINE_MAX_SPREAD: int = 20
const TINTED_MAX_VALUE: int = 175
const TINTED_R_MINUS_G: int = 20
const TINTED_B_MINUS_G: int = 18

## How many pixels below the atlas cell the character's feet rest.
const GROUND_MARGIN: int = 2


func _initialize() -> void:
	for spec in SHEETS:
		if not _build_sheet(spec):
			quit(1)
			return
	quit(0)


# --- Sheet build -----------------------------------------------------------

## Builds one sheet: the atlas image and the SpriteFrames resource.
func _build_sheet(spec: Dictionary) -> bool:
	var source := Image.new()
	var file := FileAccess.open(spec["source"], FileAccess.READ)
	if file == null:
		printerr("FAIL: could not open %s" % spec["source"])
		return false
	var error := source.load_png_from_buffer(file.get_buffer(file.get_length()))
	file.close()
	if error != OK:
		printerr("FAIL: could not read %s (error %d)" % [spec["source"], error])
		return false
	source.convert(Image.FORMAT_RGB8)
	var width := source.get_width()
	var height := source.get_height()
	var data := source.get_data()
	var alpha := _build_alpha(data, width, height)
	_trim_border(data, alpha, width, height)

	var cols: int = spec["cols"]
	var rows: int = spec["rows"]
	var cell_w := width / float(cols)
	var cell_h := height / float(rows)

	var boxes := _content_boxes(alpha, width, height, cols, rows, cell_w, cell_h)
	var scale := _resolve_scale(spec, boxes)
	var out_cell_w := maxi(int(round(cell_w * scale)), 1)
	var out_cell_h := maxi(int(round(cell_h * scale)), 1)

	# Every animation row is aligned on its own ground line: the lowest foot
	# of that row lands on the same spot in the atlas as every other row.
	var offsets := {}
	for animation in spec["animations"]:
		var row: int = animation["row"]
		var ground := _row_ground_line(boxes, row, animation["frames"])
		offsets[row] = int(round((out_cell_h - GROUND_MARGIN) - ground * scale))

	var layout := _atlas_layout(spec, out_cell_w, out_cell_h)
	var atlas_data := PackedByteArray()
	atlas_data.resize(layout["width"] * layout["height"] * 4)

	var slot := 0
	for animation in spec["animations"]:
		var row: int = animation["row"]
		for frame in int(animation["frames"]):
			var sx := int(floor(frame * cell_w))
			var sy := int(floor(row * cell_h))
			var sw := int(floor((frame + 1) * cell_w)) - sx
			var sh := int(floor((row + 1) * cell_h)) - sy
			var cell := _resample(data, alpha, width, sx, sy, sw, sh, out_cell_w, out_cell_h)
			_blend_into(atlas_data, layout["width"], layout["height"], cell,
				out_cell_w, out_cell_h, layout["x"][slot], layout["y"][slot] + int(offsets[row]))
			slot += 1

	var atlas := Image.create_from_data(
		layout["width"], layout["height"], false, Image.FORMAT_RGBA8, atlas_data)
	if not _write_png(atlas, spec["atlas"]):
		return false
	print("%s: atlas %dx%d, cell %dx%d, %d frames" % [
		spec["id"], layout["width"], layout["height"], out_cell_w, out_cell_h, slot])

	return _write_frames(spec, layout, out_cell_w, out_cell_h)


## Writes the SpriteFrames resource for a sheet.
##
## The atlas has to be an imported texture, so the import step has to run
## before this.  The atlas bytes do not change between runs, so the import
## stays valid.
func _write_frames(spec: Dictionary, layout: Dictionary, cell_w: int, cell_h: int) -> bool:
	var texture := load(spec["atlas"]) as Texture2D
	if texture == null:
		printerr("FAIL: %s is not imported yet; run: godot --headless --path . --import" % spec["atlas"])
		return false
	var frames := SpriteFrames.new()
	var slot := 0
	for animation in spec["animations"]:
		var name: String = animation["name"]
		frames.add_animation(name)
		frames.set_animation_speed(name, animation["fps"])
		frames.set_animation_loop(name, animation["loop"])
		for frame in int(animation["frames"]):
			var atlas_texture := AtlasTexture.new()
			atlas_texture.atlas = texture
			atlas_texture.region = Rect2(layout["x"][slot], layout["y"][slot], cell_w, cell_h)
			frames.add_frame(name, atlas_texture, 1.0)
			slot += 1
	DirAccess.make_dir_recursive_absolute(spec["frames"].get_base_dir())
	var error := ResourceSaver.save(frames, spec["frames"])
	if error != OK:
		printerr("FAIL: could not write %s (error %d)" % [spec["frames"], error])
		return false
	print("%s: frames written to %s" % [spec["id"], spec["frames"]])
	return true


## Saves the atlas only when the bytes changed, so the import stays valid.
func _write_png(image: Image, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var buffer := image.save_png_to_buffer()
	if FileAccess.file_exists(path):
		var existing := FileAccess.open(path, FileAccess.READ)
		if existing != null:
			var current := existing.get_buffer(existing.get_length())
			existing.close()
			if current == buffer:
				return true
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("FAIL: could not write %s" % path)
		return false
	file.store_buffer(buffer)
	file.close()
	return true


# --- Colour rules ----------------------------------------------------------

## Builds the alpha mask: 0 for background, 255 for the character.
func _build_alpha(data: PackedByteArray, width: int, height: int) -> PackedByteArray:
	var alpha := PackedByteArray()
	alpha.resize(width * height)
	var total := width * height
	var index := 0
	while index < total:
		var base := index * 3
		alpha[index] = 0 if _is_background(data[base], data[base + 1], data[base + 2]) else 255
		index += 1
	return alpha


## True when the pixel belongs to the sheet background or to a separator line.
func _is_background(r: int, g: int, b: int) -> bool:
	if r - g >= MAGENTA_R_MINUS_G and b - g >= MAGENTA_B_MINUS_G:
		return true
	var maximum := maxi(r, maxi(g, b))
	var minimum := mini(r, mini(g, b))
	if maximum >= LINE_MAX_VALUE and maximum - minimum <= LINE_MAX_SPREAD:
		return true
	if maximum >= TINTED_MAX_VALUE \
			and r - g >= TINTED_R_MINUS_G and b - g >= TINTED_B_MINUS_G:
		return true
	return false


## True when the pixel has the flat magenta hue, whatever its brightness.
func _is_magenta_hue(r: int, g: int, b: int) -> bool:
	return r - g >= MAGENTA_R_MINUS_G and b - g >= MAGENTA_B_MINUS_G


## Removes the frame some sheets carry around the outside.
##
## The frame is not magenta, so the outermost rows and columns that are not
## magenta are dropped.  The grid is still measured on the full image, so the
## cells keep their position.
func _trim_border(data: PackedByteArray, alpha: PackedByteArray, width: int, height: int) -> void:
	var top := 0
	while top < height and not _row_is_magenta(data, width, top):
		top += 1
	var bottom := height - 1
	while bottom > top and not _row_is_magenta(data, width, bottom):
		bottom -= 1
	var left := 0
	while left < width and not _column_is_magenta(data, width, height, left):
		left += 1
	var right := width - 1
	while right > left and not _column_is_magenta(data, width, height, right):
		right -= 1
	if top == 0 and bottom == height - 1 and left == 0 and right == width - 1:
		return
	print("  border trimmed: top %d bottom %d left %d right %d" % [
		top, height - 1 - bottom, left, width - 1 - right])
	for y in range(top, height - bottom):
		for x in range(left, width - right):
			alpha[y * width + x] = 0


## A row counts as background when most of its samples have the magenta hue.
func _row_is_magenta(data: PackedByteArray, width: int, y: int) -> bool:
	var magenta := 0
	var samples := 0
	var x := 0
	while x < width:
		var base: int = (y * width + x) * 3
		if _is_magenta_hue(data[base], data[base + 1], data[base + 2]):
			magenta += 1
		samples += 1
		x += 2
	return float(magenta) / float(samples) >= 0.4


func _column_is_magenta(data: PackedByteArray, width: int, height: int, x: int) -> bool:
	var magenta := 0
	var samples := 0
	var y := 0
	while y < height:
		var base: int = (y * width + x) * 3
		if _is_magenta_hue(data[base], data[base + 1], data[base + 2]):
			magenta += 1
		samples += 1
		y += 2
	return float(magenta) / float(samples) >= 0.4


# --- Geometry --------------------------------------------------------------

## Finds the character pixels of every cell of the grid.
func _content_boxes(
	alpha: PackedByteArray, width: int, height: int,
	cols: int, rows: int, cell_w: float, cell_h: float
) -> Dictionary:
	var boxes := {}
	for row in rows:
		for column in cols:
			var sx := int(floor(column * cell_w))
			var sy := int(floor(row * cell_h))
			var sw := int(floor((column + 1) * cell_w)) - sx
			var sh := int(floor((row + 1) * cell_h)) - sy
			var min_x := sw
			var max_x := -1
			var min_y := sh
			var max_y := -1
			for y in range(sy, sy + sh):
				var row_base := y * width
				for x in range(sx, sx + sw):
					if alpha[row_base + x] == 0:
						continue
					if x - sx < min_x:
						min_x = x - sx
					if x - sx > max_x:
						max_x = x - sx
					if y - sy < min_y:
						min_y = y - sy
					if y - sy > max_y:
						max_y = y - sy
			boxes["%d,%d" % [row, column]] = {
				"min_x": min_x, "max_x": max_x,
				"min_y": min_y, "max_y": max_y,
			}
	return boxes


## The scale that brings the standing character to the target height.
##
## The idle row is the reference: it is the only row where the character
## stands in full height, so it measures the body and not a pose.
func _resolve_scale(spec: Dictionary, boxes: Dictionary) -> float:
	var best := 0.0
	for animation in spec["animations"]:
		if animation["name"] != "idle":
			continue
		var row: int = animation["row"]
		for frame in int(animation["frames"]):
			var box: Dictionary = boxes["%d,%d" % [row, frame]]
			if box["max_y"] < 0:
				continue
			best = maxf(best, float(box["max_y"] - box["min_y"] + 1))
	if best <= 0.0:
		printerr("FAIL: %s has no idle frames to measure" % spec["id"])
		return 1.0
	return float(spec["target_height"]) / best


## The lowest foot of an animation row, in source pixels.
func _row_ground_line(boxes: Dictionary, row: int, frames: int) -> float:
	var ground := 0.0
	for frame in frames:
		var box: Dictionary = boxes["%d,%d" % [row, frame]]
		if box["max_y"] < 0:
			continue
		ground = maxf(ground, float(box["max_y"]))
	return ground


## Where every frame of the sheet goes in the atlas.
##
## The frames are packed into a grid with one column per frame of the
## longest animation, so the atlas stays compact.
func _atlas_layout(spec: Dictionary, cell_w: int, cell_h: int) -> Dictionary:
	var total := 0
	var widest := 0
	for animation in spec["animations"]:
		total += int(animation["frames"])
		widest = maxi(widest, int(animation["frames"]))
	var xs := []
	var ys := []
	var slot := 0
	for animation in spec["animations"]:
		for frame in int(animation["frames"]):
			xs.append((slot % widest) * cell_w)
			ys.append((slot / widest) * cell_h)
			slot += 1
	return {
		"width": widest * cell_w,
		"height": int(ceil(float(total) / float(widest))) * cell_h,
		"x": xs,
		"y": ys,
	}


# --- Resampling ------------------------------------------------------------

## Area averages a source region into a cell of the atlas.
##
## The alpha is averaged over every sample and the colour over the opaque
## samples only, so a transparent pixel never bleeds its colour into the
## edge of the character.
func _resample(
	data: PackedByteArray, alpha: PackedByteArray, width: int,
	sx: int, sy: int, sw: int, sh: int, tw: int, th: int
) -> PackedByteArray:
	var result := PackedByteArray()
	result.resize(tw * th * 4)
	if sw <= 0 or sh <= 0 or tw <= 0 or th <= 0:
		return result

	# Horizontal pass: every source pixel is spread over the columns it
	# covers, and the accumulators keep the premultiplied colour.
	var horizontal := PackedFloat32Array()
	horizontal.resize(tw * sh * 4)
	var x_weights := _weights(sw, tw)
	for row in range(sh):
		var source_y := sy + row
		var row_base := row * tw * 4
		var x := 0
		while x < sw:
			var source_x := sx + x
			var alpha_value := alpha[source_y * width + source_x]
			if alpha_value == 0:
				x += 1
				continue
			var base := (source_y * width + source_x) * 3
			var a := float(alpha_value) / 255.0
			var r := float(data[base])
			var g := float(data[base + 1])
			var b := float(data[base + 2])
			for entry in x_weights[x]:
				var slot := row_base + int(entry[0]) * 4
				var weight: float = entry[1]
				horizontal[slot] += weight * a
				horizontal[slot + 1] += weight * a * r
				horizontal[slot + 2] += weight * a * g
				horizontal[slot + 3] += weight * a * b
			x += 1

	# Vertical pass: the same area average over the rows.
	var y_weights := _weights_by_target(sh, th)
	for oy in range(th):
		for ox in range(tw):
			var sum_a := 0.0
			var sum_r := 0.0
			var sum_g := 0.0
			var sum_b := 0.0
			for entry in y_weights[oy]:
				var slot := (int(entry[0]) * tw + ox) * 4
				var weight: float = entry[1]
				sum_a += weight * horizontal[slot]
				sum_r += weight * horizontal[slot + 1]
				sum_g += weight * horizontal[slot + 2]
				sum_b += weight * horizontal[slot + 3]
			var index := (oy * tw + ox) * 4
			if sum_a > 0.0001:
				result[index] = int(clampf(sum_r / sum_a, 0.0, 255.0))
				result[index + 1] = int(clampf(sum_g / sum_a, 0.0, 255.0))
				result[index + 2] = int(clampf(sum_b / sum_a, 0.0, 255.0))
			result[index + 3] = int(clampf(sum_a, 0.0, 1.0) * 255.0)
	return result


## Weights that spread every source pixel over the target pixels it covers.
##
## The weights are the overlap of the two areas, so every target pixel ends
## up with a total weight of one and the image keeps its exposure.
func _weights(source_size: int, target_size: int) -> Array:
	var ratio := float(target_size) / float(source_size)
	var weights := []
	for x in source_size:
		var start := float(x) * ratio
		var end := float(x + 1) * ratio
		var first := int(floor(start))
		var last := int(floor(end))
		if last >= target_size:
			last = target_size - 1
		var entries := []
		for j in range(first, last + 1):
			var overlap := minf(end, float(j + 1)) - maxf(start, float(j))
			if overlap > 0.0:
				entries.append([j, overlap])
		weights.append(entries)
	return weights


## Weights that spread every target pixel over the source pixels it covers.
##
## This is the transpose of _weights: the entry for a target pixel lists the
## source pixels and how much of each one falls into it.
func _weights_by_target(source_size: int, target_size: int) -> Array:
	var forward := _weights(source_size, target_size)
	var result := []
	for target in target_size:
		result.append([])
	for source in source_size:
		for entry in forward[source]:
			result[entry[0]].append([source, entry[1]])
	return result


## Writes a cell into the atlas buffer.
func _blend_into(
	atlas: PackedByteArray, atlas_w: int, atlas_h: int,
	cell: PackedByteArray, cell_w: int, cell_h: int, dx: int, dy: int
) -> void:
	for y in range(cell_h):
		var target_y := dy + y
		if target_y < 0 or target_y >= atlas_h:
			continue
		for x in range(cell_w):
			var target_x := dx + x
			if target_x < 0 or target_x >= atlas_w:
				continue
			var source_index := (y * cell_w + x) * 4
			var target_index := (target_y * atlas_w + target_x) * 4
			atlas[target_index] = cell[source_index]
			atlas[target_index + 1] = cell[source_index + 1]
			atlas[target_index + 2] = cell[source_index + 2]
			atlas[target_index + 3] = cell[source_index + 3]
