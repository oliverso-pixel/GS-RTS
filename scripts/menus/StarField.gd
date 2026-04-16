# res://scripts/menus/StarField.gd
class_name StarField
extends Node2D

# ── 內部資料類別 ──────────────────────────────
class StarData:
	var position : Vector2
	var radius   : float
	var alpha    : float
	var speed    : float
	var layer    : int     # 0 = 遠景（慢）、1 = 中景、2 = 近景（快）

	func _init(p: Vector2, r: float, a: float, s: float, l: int) -> void:
		position = p
		radius   = r
		alpha    = a
		speed    = s
		layer    = l

# ── 參數 ─────────────────────────────────────────────────────────
@export var star_count    : int   = 320
@export var parallax_base : float = 18.0   # 最遠層每秒移動像素
@export var twinkle_speed : float = 1.2    # 閃爍週期倍率

# ── 內部狀態 ─────────────────────────────────────────────────────
var _stars    : Array[StarData] = []
var _time     : float           = 0.0
var _cam_pos  : Vector2         = Vector2.ZERO
var _last_cam : Vector2         = Vector2.ZERO

# ── Viewport 快取 ────────────────────────────────────────────────
var _vp_size  : Vector2         = Vector2.ZERO


# ════════════════════════════════════════════════════════════════
#  Lifecycle
# ════════════════════════════════════════════════════════════════

func _ready() -> void:
	_vp_size = get_viewport_rect().size
	_generate_stars()
	get_viewport().size_changed.connect(_on_viewport_resized)


func _process(delta: float) -> void:
	_time += delta

	# 取得攝影機位移量（若沒有 Camera2D 就跳過視差）
	var cam := get_viewport().get_camera_2d()
	if cam:
		_cam_pos  = cam.global_position
	queue_redraw()


func _draw() -> void:
	for sd: StarData in _stars:
		# ─ 視差偏移 ─
		var parallax_factor : float = 0.05 + float(sd.layer) * 0.12
		var offset          : Vector2 = -_cam_pos * parallax_factor

		# ─ 閃爍（每顆星相位不同）─
		var twinkle : float = sin(_time * twinkle_speed + sd.speed) * 0.25 + 0.75
		var a       : float = clampf(sd.alpha * twinkle, 0.0, 1.0)

		# ─ 繪製（視口重複）─
		var base_pos : Vector2 = sd.position + offset
		var draw_pos : Vector2 = Vector2(
			fposmod(base_pos.x, _vp_size.x),
			fposmod(base_pos.y, _vp_size.y)
		)

		var size_factor : float = 0.6 + float(sd.layer) * 0.3
		var r           : float = sd.radius * size_factor

		draw_circle(draw_pos, r, Color(1.0, 1.0, 1.0, a))

		# 較大的星加光暈
		if sd.radius >= 2.2:
			draw_circle(draw_pos, r * 2.2, Color(0.72, 0.88, 1.0, a * 0.18))


# ════════════════════════════════════════════════════════════════
#  Helper
# ════════════════════════════════════════════════════════════════

func _generate_stars() -> void:
	_stars.clear()
	for i: int in star_count:
		var pos   : Vector2 = Vector2(
			randf_range(0.0, _vp_size.x),
			randf_range(0.0, _vp_size.y)
		)
		var r     : float = randf_range(0.8, 3.0)
		var alpha : float = randf_range(0.45, 1.0)
		var spd   : float = randf_range(0.0, TAU)
		var layer : int   = randi() % 3

		_stars.append(StarData.new(pos, r, alpha, spd, layer))


func _on_viewport_resized() -> void:
	_vp_size = get_viewport_rect().size
	_generate_stars()
