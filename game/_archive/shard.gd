extends Node2D
## Light shard collectible: a pulsing, glowing diamond. Bursts when collected.

var t := 0.0
var taken := false
var burst := 0.0


func collect() -> void:
	taken = true
	burst = 1.0


func _process(delta: float) -> void:
	t += delta
	burst = maxf(0.0, burst - delta * 1.2)
	queue_redraw()


func _draw() -> void:
	if burst > 0.0:
		draw_circle(Vector2.ZERO, 22.0 * (1.0 - burst) + 2.0, Color(1.0, 0.95, 0.7, burst * 0.6))
	if taken:
		return
	var y := sin(t * 2.0) * 1.5
	var p := 0.5 + 0.5 * sin(t * 4.0)
	draw_circle(Vector2(0, y), 5.0 + p, Color(1.0, 0.9, 0.5, 0.18))
	draw_colored_polygon(PackedVector2Array([Vector2(0, y - 3), Vector2(2, y), Vector2(0, y + 3), Vector2(-2, y)]),
			Color(1.0, 0.97, 0.8))
