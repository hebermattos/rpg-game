extends RefCounted
## Shared nearest-filtered sprite drawing and bounded pose transforms.

static func pose(canvas: CanvasItem, texture: Texture2D, destination: Rect2, frame: Dictionary, direction: int = 1, flip: bool = false) -> void:
	if texture == null:
		return
	var original_size := destination.size
	destination.position += (Vector2(float(frame.get("x", 0)) * direction, float(frame.get("y", 0))) * original_size / 100.0).round()
	destination.size.y = maxf(1.0, roundf(original_size.y * float(frame.get("scale_y", 100)) / 100.0))
	destination.position.y += original_size.y - destination.size.y
	var tint := Color(frame.get("tint", "#ffffff"))
	tint.a = float(frame.get("alpha", 100)) / 100.0
	if flip:
		canvas.draw_set_transform(destination.position + Vector2(destination.size.x, 0), 0.0, Vector2(-1, 1))
		canvas.draw_texture_rect(texture, Rect2(Vector2.ZERO, destination.size), false, tint)
		canvas.draw_set_transform(Vector2.ZERO)
	else:
		canvas.draw_texture_rect(texture, destination, false, tint)

static func sprite(canvas: CanvasItem, texture: Texture2D, destination: Rect2) -> void:
	if texture != null:
		canvas.draw_texture_rect(texture, destination, false)
