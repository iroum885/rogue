class_name FeedbackTextures
extends RefCounted

## The little textures the hit feedback draws with.
##
## The particle system has no texture of its own, so it would draw squares
## of a single flat colour. A soft dot reads as a spark instead of as a
## rectangle, and building it here keeps the feedback free of image files.

const DOT_SIZE: int = 16

static var _dot: ImageTexture = null


## A soft round dot, used as the particle texture.
static func get_dot() -> ImageTexture:
	if _dot != null:
		return _dot
	var image := Image.create(DOT_SIZE, DOT_SIZE, false, Image.FORMAT_RGBA8)
	var center := Vector2(DOT_SIZE - 1, DOT_SIZE - 1) * 0.5
	var radius := DOT_SIZE * 0.5
	for y in DOT_SIZE:
		for x in DOT_SIZE:
			var distance := Vector2(x, y).distance_to(center) / radius
			var alpha := clampf(1.0 - distance, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha * alpha))
	_dot = ImageTexture.create_from_image(image)
	return _dot
