# res://scripts/game/PlanetExplosion.gd
class_name PlanetExplosion
extends Node2D

var _color    : Color = Color.WHITE
var _radius   : float = 18.0
var _time     : float = 0.0
const DURATION : float = 0.85


func setup(col: Color, r: float) -> void:
	_color  = col
	_radius = r


func _process(delta: float) -> void:
	_time += delta
	if _time >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t       : float = _time / DURATION
	var expand  : float = _radius * (1.0 + t * 3.5)
	var alpha   : float = (1.0 - t) * (1.0 - t)

	# 內部閃光
	draw_circle(Vector2.ZERO, expand * 0.45,
		Color(1.0, 1.0, 0.9, alpha * 0.7))
	# 主爆炸環
	draw_arc(Vector2.ZERO, expand, 0.0, TAU, 36,
		Color(1.0, 0.85, 0.4, alpha * 0.9), 3.5)
	# 外擴散環
	draw_arc(Vector2.ZERO, expand * 1.4, 0.0, TAU, 28,
		Color(_color.r, _color.g, _color.b, alpha * 0.45), 2.2)
	# 碎片提示
	for i : int in 8:
		var ang   : float = float(i) / 8.0 * TAU + t * 1.5
		var dist  : float = expand * (0.6 + t * 0.8)
		var pos   : Vector2 = Vector2(cos(ang), sin(ang)) * dist
		var fsize : float = _radius * 0.15 * (1.0 - t)
		draw_circle(pos, maxf(fsize, 0.5),
			Color(_color.r, _color.g, _color.b, alpha * 0.6))
