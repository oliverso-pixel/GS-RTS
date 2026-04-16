# res://scripts/game/Star.gd
class_name Star
extends Node2D

enum StarType {
	RED_DWARF    = 0,
	YELLOW_DWARF = 1,
	ORANGE_DWARF = 2,
	BLUE_GIANT   = 3,
	WHITE_DWARF  = 4,
}

const STAR_TYPE_NAMES : Dictionary = {
	StarType.RED_DWARF:    "紅矮星",
	StarType.YELLOW_DWARF: "黃矮星",
	StarType.ORANGE_DWARF: "橙矮星",
	StarType.BLUE_GIANT:   "藍巨星",
	StarType.WHITE_DWARF:  "白矮星",
}

static func get_star_props(type: int) -> Dictionary:
	match type:
		StarType.RED_DWARF:
			return {"radius": 28.0, "color": Color(0.90,0.22,0.12),
					"corona": Color(0.95,0.30,0.15), "glow": Color(0.75,0.08,0.03)}
		StarType.YELLOW_DWARF:
			return {"radius": 45.0, "color": Color(1.00,0.85,0.40),
					"corona": Color(1.00,0.92,0.55), "glow": Color(1.00,0.55,0.06)}
		StarType.ORANGE_DWARF:
			return {"radius": 36.0, "color": Color(1.00,0.52,0.18),
					"corona": Color(1.00,0.62,0.25), "glow": Color(0.95,0.38,0.05)}
		StarType.BLUE_GIANT:
			return {"radius": 58.0, "color": Color(0.52,0.75,1.00),
					"corona": Color(0.65,0.85,1.00), "glow": Color(0.15,0.45,0.90)}
		StarType.WHITE_DWARF:
			return {"radius": 20.0, "color": Color(0.92,0.95,1.00),
					"corona": Color(0.96,0.98,1.00), "glow": Color(0.65,0.75,0.95)}
		_:
			return {"radius": 45.0, "color": Color(1.00,0.85,0.40),
					"corona": Color(1.00,0.92,0.55), "glow": Color(1.00,0.55,0.06)}

static func get_type_name(type: int) -> String:
	return STAR_TYPE_NAMES.get(type, "恆星")

var star_type    : int   = StarType.YELLOW_DWARF
var star_radius  : float = 45.0
var star_color   : Color = Color(1.00, 0.85, 0.40)
var corona_color : Color = Color(1.00, 0.92, 0.55)
var glow_color   : Color = Color(1.00, 0.55, 0.06)

var orbit_radius : float = 0.0
var orbit_speed  : float = 0.0
var orbit_angle  : float = 0.0

var star_name : String = ""

# ★ 多星系中心偏移
var center_offset : Vector2 = Vector2.ZERO

var _time           : float            = 0.0
var _collision_body : AnimatableBody2D = null
var _name_lbl       : Label            = null
var _orbit_radii : Array[float] = []

var is_selected : bool  = false
var _pulse_t    : float = 0.0


func setup(type: int, orb_r: float = 0.0, orb_spd: float = 0.0,
		orb_ang: float = 0.0, sname: String = "",
		center: Vector2 = Vector2.ZERO) -> void:
	star_type    = type
	orbit_radius = orb_r
	orbit_speed  = orb_spd
	orbit_angle  = orb_ang
	star_name    = sname
	center_offset = center
	var props    := get_star_props(type)
	star_radius  = props["radius"]
	star_color   = props["color"]
	corona_color = props["corona"]
	glow_color   = props["glow"]
	if orbit_radius > 0.0:
		position = center_offset + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
	else:
		position = center_offset


func _ready() -> void:
	_build_collision()
	_build_label()


func _build_collision() -> void:
	_collision_body = AnimatableBody2D.new()
	_collision_body.sync_to_physics    = true
	_collision_body.collision_layer    = GameGlobals.COLLISION_LAYER_CELESTIAL
	_collision_body.collision_mask     = 0
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = star_radius * 1.15
	shape.shape   = circle
	_collision_body.add_child(shape)
	add_child(_collision_body)


func _build_label() -> void:
	if star_name.is_empty(): return
	_name_lbl = Label.new()
	_name_lbl.text                 = star_name
	_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	_name_lbl.add_theme_font_size_override("font_size", 13)
	_name_lbl.add_theme_color_override("font_color",
		Color(star_color.r, star_color.g, star_color.b, 0.88))
	_name_lbl.custom_minimum_size = Vector2(120.0, 0.0)
	_name_lbl.position = Vector2(-60.0, -(star_radius * 1.5 + 14.0))
	add_child(_name_lbl)


func set_orbit_radii(radii: Array[float]) -> void:
	_orbit_radii = radii

func hit_test(world_pos: Vector2) -> bool:
	return global_position.distance_to(world_pos) <= star_radius * 1.20

func set_selected(value: bool) -> void:
	is_selected = value
	if not value: _pulse_t = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if is_selected: _pulse_t += delta
	if orbit_radius > 0.0:
		orbit_angle += orbit_speed * delta
		if orbit_angle >= TAU: orbit_angle -= TAU
		position = center_offset + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
	else:
		position = center_offset
	queue_redraw()


func _draw() -> void:
	for r : float in _orbit_radii:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 96,
			Color(0.40, 0.55, 0.75, 0.15), 0.8)

	if is_selected:
		var pulse := 0.55 + 0.45 * sin(_pulse_t * 2.8)
		draw_arc(Vector2.ZERO, star_radius * 1.60, 0.0, TAU, 64,
			Color(star_color.r, star_color.g, star_color.b, 0.35 * pulse), 2.5)

	for i : int in range(6, 0, -1):
		var glow_r : float = star_radius * (1.0 + float(i) * 0.50)
		var alpha  : float = maxf(0.055 - float(i) * 0.007, 0.0)
		var pulse  : float = 0.88 + 0.12 * sin(_time * 1.1 + float(i) * 0.7)
		draw_circle(Vector2.ZERO, glow_r * pulse,
			Color(glow_color.r, glow_color.g, glow_color.b, alpha))

	var cp : float = 0.97 + 0.03 * sin(_time * 2.2)
	draw_circle(Vector2.ZERO, star_radius * 1.30 * cp,
		Color(corona_color.r, corona_color.g, corona_color.b, 0.28))
	draw_circle(Vector2.ZERO, star_radius * 1.10 * cp,
		Color(corona_color.r, corona_color.g, corona_color.b, 0.48))
	draw_circle(Vector2.ZERO, star_radius, star_color)
	draw_circle(Vector2.ZERO, star_radius * 0.55, Color(1.0, 1.0, 1.0, 0.82))
	draw_circle(Vector2.ZERO, star_radius * 0.25, Color(1.0, 1.0, 1.0, 0.65))
