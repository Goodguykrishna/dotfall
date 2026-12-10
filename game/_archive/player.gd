extends Node2D
## Placeholder Keeper drawn from rects, side view. Origin = feet.
## Hooded cloak, scarf trailing in the wind, small lantern glow.

var walking := false
var airborne := false
var facing := 1.0
var t := 0.0
var flash := 0.0


func splash() -> void:
	flash = 1.0


func _process(delta: float) -> void:
	t += delta * (12.0 if walking else 2.5)
	flash = maxf(0.0, flash - delta * 1.5)
	queue_redraw()


func _draw() -> void:
	var f := facing
	var bob := -1.0 if walking and sin(t) > 0.0 else 0.0
	var cloak := Color(0.20, 0.75, 0.78)
	var dark := Color(0.10, 0.35, 0.40)
	# legs
	var stride := sin(t) if walking else 0.0
	if airborne:
		stride = 0.6
	draw_rect(Rect2(-1 + stride, -2, 1, 2), Color(0.15, 0.18, 0.25))
	draw_rect(Rect2(1 - stride, -2, 1, 2), Color(0.15, 0.18, 0.25))
	# cloak body (flares at the hem)
	draw_rect(Rect2(-2, -7 + bob, 5, 5), cloak)
	draw_rect(Rect2(-3, -3 + bob, 7, 1), dark)
	# hood + face
	draw_rect(Rect2(-2, -10 + bob, 5, 3), cloak)
	draw_rect(Rect2(0 if f > 0.0 else -1, -9 + bob, 2, 2), Color(1.0, 0.88, 0.72))
	draw_rect(Rect2(1 if f > 0.0 else -1, -9 + bob, 1, 1), Color(0.1, 0.1, 0.15))
	# scarf trailing behind, waving
	var wave := sin(t * 0.7 + Time.get_ticks_msec() * 0.006)
	for i in 3:
		draw_rect(Rect2(-f * (3 + i) - (1 if f < 0.0 else 0), -7 + bob + roundf(wave * i * 0.4), 1, 1),
				Color(1.0, 0.5, 0.2))
	# lantern
	var lx := f * 3.0
	draw_circle(Vector2(lx, -4 + bob), 3.0, Color(1.0, 0.8, 0.4, 0.25))
	draw_rect(Rect2(lx, -5 + bob, 1, 2), Color(1.0, 0.9, 0.55))
	if flash > 0.0:
		draw_circle(Vector2(0, -4), 10.0 * (1.0 - flash) + 2.0, Color(0.8, 0.95, 1.0, flash * 0.8))
