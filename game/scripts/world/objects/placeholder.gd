extends Node2D
## Fallback for unknown object types: a magenta marker so missing art is obvious.

var kind := "?"


func setup(data: Dictionary) -> void:
	kind = data.get("type", "?")
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-3, -6, 6, 6), Color.MAGENTA)
