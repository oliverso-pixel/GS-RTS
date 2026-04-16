# res://scripts/game/Fleet.gd
class_name Fleet
extends CharacterBody2D

signal arrived(fleet: Fleet)

var from_planet : Planet = null
var to_planet   : Planet = null
var fleet_size  : int    = 0
var faction     : int    = 0

var _speed       : float = GameGlobals.FLEET_SPEED
var _arrived     : bool  = false
var _faction_col : Color = Color.WHITE
var _stars       : Array = []
var _returning : bool = false

const FLEET_COLLISION_RADIUS : float = 5.0
const ARRIVAL_MARGIN         : float = 12.0
const STAR_AVOID_MULT        : float = 3.5
const AVOID_STRENGTH         : float = 3.2

# ★ 被飛彈擊中的閃爍效果
var _hit_flash : float = 0.0


func _ready() -> void:
	motion_mode     = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = GameGlobals.COLLISION_LAYER_FLEET
	collision_mask  = GameGlobals.COLLISION_LAYER_CELESTIAL

	var shape  := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = FLEET_COLLISION_RADIUS
	shape.shape   = circle
	add_child(shape)


func launch(from: Planet, to: Planet, size: int, fac: int, stars: Array = []) -> void:
	from_planet  = from
	to_planet    = to
	fleet_size   = size
	faction      = fac
	_faction_col = GameGlobals.FACTION_COLORS.get(fac, Color.WHITE)
	_stars       = stars
	global_position = from.global_position


func take_missile_damage(dmg: int) -> void:
	fleet_size -= dmg
	_hit_flash  = 0.25
	if fleet_size <= 0:
		fleet_size = 0
		queue_free()


func _physics_process(delta: float) -> void:
	if _arrived:
		return

	if _hit_flash > 0.0:
		_hit_flash -= delta

	# ★ 目標已解體 → 返航
	if not is_instance_valid(to_planet):
		if _returning:
			queue_free(); return
		if is_instance_valid(from_planet):
			to_planet = from_planet
			_returning = true
		else:
			queue_free(); return

	var target_pos := to_planet.global_position
	var to_target  := target_pos - global_position
	var dist       := to_target.length()

	if dist <= to_planet.planet_radius + ARRIVAL_MARGIN:
		_arrived = true
		arrived.emit(self)
		return

	var desired_dir := to_target.normalized()
	var avoidance := _compute_star_avoidance(desired_dir, dist)
	var final_dir := (desired_dir + avoidance).normalized()

	velocity = final_dir * _speed
	move_and_slide()

	if get_real_velocity().length() < _speed * 0.12 \
			and dist > to_planet.planet_radius + ARRIVAL_MARGIN + 20.0:
		var perp := final_dir.rotated(PI * 0.5)
		velocity = (final_dir + perp * 0.65).normalized() * _speed
		move_and_slide()

	queue_redraw()


func _compute_star_avoidance(desired_dir: Vector2, target_dist: float) -> Vector2:
	var avoidance := Vector2.ZERO
	var perp := Vector2(-desired_dir.y, desired_dir.x)
	var near_target := clampf(target_dist / 150.0, 0.15, 1.0)

	for i : int in _stars.size():
		var star : Star = _stars[i] as Star
		if star == null or not is_instance_valid(star):
			continue
		var to_star   : Vector2 = star.global_position - global_position
		var star_dist : float   = to_star.length()
		if star_dist < 1.0:
			continue
		var avoid_r : float = star.star_radius * STAR_AVOID_MULT
		if star_dist >= avoid_r:
			continue
		var ahead : float = desired_dir.dot(to_star)
		if ahead < -avoid_r * 0.4:
			continue
		var proximity : float = 1.0 - clampf(star_dist / avoid_r, 0.0, 1.0)
		var alignment : float = clampf(ahead / maxf(star_dist, 1.0), 0.0, 1.0)
		var strength  : float = proximity * proximity * (0.5 + alignment * 0.5) * AVOID_STRENGTH * near_target
		var side : float = perp.dot(to_star)
		if absf(side) < 2.0:
			var cross : float = desired_dir.x * to_star.y - desired_dir.y * to_star.x
			avoidance += perp * strength * signf(cross + 0.001)
		else:
			avoidance -= signf(side) * perp * strength
		if star_dist < star.star_radius * 2.0:
			avoidance -= to_star.normalized() * strength * 1.2

	return avoidance


func _draw() -> void:
	var dir := Vector2.RIGHT
	if is_instance_valid(to_planet):
		var to_t := to_planet.global_position - global_position
		if to_t.length() > 1.0:
			dir = to_t.normalized()

	var tip_size : float = clampf(3.0 + float(fleet_size) * 0.06, 4.0, 12.0)
	var tip   := dir * tip_size
	var left  := dir.rotated(2.5) * tip_size * 0.65
	var right := dir.rotated(-2.5) * tip_size * 0.65

	var draw_col := _faction_col
	if _hit_flash > 0.0:
		draw_col = Color(1.0, 1.0, 1.0, 0.95)

	draw_colored_polygon(
		PackedVector2Array([tip, left, right]),
		draw_col)

	draw_string(ThemeDB.fallback_font,
		Vector2(6.0, -4.0), str(fleet_size),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		Color(draw_col.r, draw_col.g, draw_col.b, 0.85))
