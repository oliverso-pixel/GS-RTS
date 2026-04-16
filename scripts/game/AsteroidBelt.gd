# res://scripts/game/AsteroidBelt.gd
class_name AsteroidBelt
extends Node2D

var orbit_radius : float = 260.0
var belt_width   : float = 28.0
var rock_count   : int   = 65
var belt_color   : Color = Color(0.46, 0.42, 0.37, 0.58)

var _rocks : Array = []
var _time  : float = 0.0


func setup(radius: float, width: float, count: int, color: Color) -> void:
	orbit_radius = radius
	belt_width   = width
	rock_count   = count
	belt_color   = color
	_generate_rocks()
	queue_redraw()


func _generate_rocks() -> void:
	_rocks.clear()
	for _i : int in rock_count:
		_rocks.append({
			"angle": randf() * TAU,
			"r_off": randf_range(-belt_width * 0.5, belt_width * 0.5),
			"size":  randf_range(0.8, 3.4),
			"alpha": randf_range(0.28, 0.95),
			"spd":   randf_range(-0.016, 0.016),
		})


func _process(delta: float) -> void:
	_time += delta
	for rock : Dictionary in _rocks:
		rock["angle"] += rock["spd"] * delta
	queue_redraw()


func _draw() -> void:
	for rock : Dictionary in _rocks:
		var r   : float   = orbit_radius + rock["r_off"]
		var pos : Vector2 = Vector2(cos(rock["angle"]), sin(rock["angle"])) * r
		var a   : float   = belt_color.a * rock["alpha"]
		draw_circle(pos, rock["size"],
			Color(belt_color.r, belt_color.g, belt_color.b, a))
