# res://scripts/game/OrbitLines.gd
class_name OrbitLines
extends Node2D

var orbit_radii: Array[float] = []


func set_orbits(radii: Array[float]) -> void:
	orbit_radii = radii
	queue_redraw()


func _draw() -> void:
	for r: float in orbit_radii:
		# 虛線效果：每段繪製約 55% 長度
		var total_segs  : int   = 96
		var draw_frac   : float = 0.55
		for i: int in total_segs:
			var a_start : float = (TAU / total_segs) * float(i)
			var a_end   : float = a_start + (TAU / total_segs) * draw_frac
			draw_arc(Vector2.ZERO, r, a_start, a_end, 4,
				Color(0.35, 0.50, 0.72, 0.22), 1.0)
