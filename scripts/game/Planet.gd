# res://scripts/game/Planet.gd
class_name Planet
extends Node2D

signal tapped(planet: Planet)

var orbit_radius : float = 200.0
var orbit_speed  : float = 0.30
var orbit_angle  : float = 0.0

var planet_name   : String = "未知星球"
var planet_radius : float  = 18.0
var base_color    : Color  = Color(0.50, 0.50, 0.55)
var owner_faction : int    = 0
var population    : int    = 50
var max_population: int    = 200

var is_gas_giant  : bool   = false
var is_satellite  : bool   = false
var parent_planet : Planet = null
var orbit_star    : Node2D = null
var center_offset : Vector2 = Vector2.ZERO

var flight_range  : float  = GameGlobals.DEFAULT_FLIGHT_RANGE

var is_selected        : bool  = false
var is_dispatch_source : bool  = false
var _pulse_t           : float = 0.0

var _growth_acc : float = 0.0

var planet_hp       : int = 0
var max_planet_hp   : int = 0
var max_building_slots : int = 0
var buildings       : Array = []

var _no_damage_timer : float = 999.0
var _hp_regen_acc    : float = 0.0

var _name_lbl       : Label              = null
var _pop_lbl        : Label              = null
var _collision_body : AnimatableBody2D   = null

# ═══ 星球引擎飛行 ═══
# 0=彈弓展開  1=航向目標恆星  2=繞目標恆星一圈  3=飛向目標星球
var engine_flight_active : bool    = false
var engine_target        : Planet  = null
var engine_phase         : int     = 0
var engine_velocity      : Vector2 = Vector2.ZERO
var engine_target_star   : Node2D  = null

var _engine_home_star      : Node2D  = null
var _engine_sling_center   : Vector2 = Vector2.ZERO
var _engine_orbit_r        : float   = 0.0
var _engine_orbit_ang      : float   = 0.0
var _engine_orbit_spd      : float   = 0.0
var _engine_initial_r      : float   = 0.0
var _engine_same_system    : bool    = false
var _engine_phase0_swept   : float   = 0.0
var _engine_phase2_swept   : float   = 0.0
var _engine_phase2_orbit_r : float   = 0.0

var _engine_trail        : PackedVector2Array = PackedVector2Array()
var _engine_trail_timer  : float   = 0.0
const ENGINE_TRAIL_LEN   : int     = 80
const ENGINE_TRAIL_INT   : float   = 0.035

var is_halved : bool = false

# ═══ 戰機 / 表面 / 生產動畫 ═══
var _fighters        : Array = []
var _spawn_fx        : Array = []   # [{ang, t, max_t}]
var _surface_features: Array = []   # [{type, ...}]

# ═══ 氣態巨星駐紮 ═══
var garrison : Dictionary = {}   # {faction_id: count} — 僅氣態巨星使用


func _ready() -> void:
	_build_collision()
	_build_labels()

func setup(data: Dictionary) -> void:
	planet_name    = data.get("name",           "未知星球")
	orbit_radius   = data.get("orbit_radius",   200.0)
	orbit_speed    = data.get("orbit_speed",    0.30)
	orbit_angle    = data.get("start_angle",    0.0)
	planet_radius  = data.get("radius",         18.0)
	base_color     = data.get("color",          Color(0.5, 0.5, 0.55))
	owner_faction  = data.get("faction",        0)
	population     = data.get("population",     50)
	max_population = data.get("max_population", 200)
	is_gas_giant   = data.get("is_gas_giant",   false)
	is_satellite   = data.get("is_satellite",   false)
	flight_range   = data.get("flight_range",   GameGlobals.DEFAULT_FLIGHT_RANGE)
	_init_hp_and_buildings()
	_init_fighters()
	_init_surface_features()

func _init_hp_and_buildings() -> void:
	if is_gas_giant:
		max_planet_hp = 0; planet_hp = 0; max_building_slots = 0
	elif is_satellite:
		max_planet_hp = int(planet_radius * 3.0); planet_hp = max_planet_hp; max_building_slots = 2
	else:
		max_planet_hp = int(planet_radius * 3.0); planet_hp = max_planet_hp
		max_building_slots = clampi(int(planet_radius / 2.5), 2, 8)
	buildings.clear()

func _init_fighters() -> void:
	_fighters.clear()
	if is_gas_giant: return
	for _i in max_population:
		_fighters.append(_make_fighter_data())

func _make_fighter_data() -> Dictionary:
	var r := planet_radius
	# ★ 軌道緊貼星球，Eufloria 風格
	var orbit_min := r * 1.25 + 5.0
	var orbit_max := r * 2.2 + 8.0
	return {
		"ang": randf() * TAU,
		"dist": randf_range(orbit_min, orbit_max),
		"spd": randf_range(0.4, 1.4) * (1.0 if randf() > 0.5 else -1.0),
		"wobble": randf() * TAU,
		"wobble_spd": randf_range(1.5, 4.0),
		"wobble_amp": randf_range(0.5, 1.5),
	}

# 取得星球在螢幕上的像素直徑（用於 LOD 判斷）
func _get_screen_diameter() -> float:
	var cam := get_viewport().get_camera_2d()
	if cam == null: return planet_radius * 2.0
	return planet_radius * 2.0 * cam.zoom.x

func _init_surface_features() -> void:
	_surface_features.clear()
	if is_gas_giant: return
	var r := planet_radius
	var rng := RandomNumberGenerator.new()
	rng.seed = planet_name.hash() & 0x7FFFFFFF

	# ── 隕石坑 ──
	var nc := clampi(int(r / 3.5), 2, 10)
	for _i in nc:
		var ca := rng.randf() * TAU
		var cd := rng.randf_range(0.08, 0.68) * r
		var cs := rng.randf_range(0.05, 0.18) * r
		var cpos := Vector2(cos(ca), sin(ca)) * cd
		if cpos.length() + cs < r * 0.88:
			_surface_features.append({"type": "crater", "pos": cpos, "size": cs,
				"depth": rng.randf_range(0.10, 0.25)})

	# ── 地形脊線 ──
	for _i in rng.randi_range(2, 4):
		var pts := PackedVector2Array()
		var sa := rng.randf() * TAU
		for _j in rng.randi_range(4, 7):
			sa += rng.randf_range(0.15, 0.50)
			var d := rng.randf_range(0.10, 0.62) * r
			var p := Vector2(cos(sa), sin(sa)) * d
			if p.length() < r * 0.85: pts.append(p)
		if pts.size() >= 2:
			_surface_features.append({"type": "ridge", "points": pts,
				"shade": rng.randf_range(0.06, 0.14)})

	# ── 色斑 ──
	for _i in rng.randi_range(1, 3):
		var pa := rng.randf() * TAU
		var pd := rng.randf_range(0.15, 0.55) * r
		var ps := rng.randf_range(0.08, 0.22) * r
		var pp := Vector2(cos(pa), sin(pa)) * pd
		if pp.length() + ps < r * 0.85:
			var hue_shift := rng.randf_range(-0.06, 0.06)
			_surface_features.append({"type": "patch", "pos": pp, "size": ps,
				"hue": hue_shift})

	# ★ ── 大陸板塊（較大的不規則色塊）──
	var n_continents := rng.randi_range(1, 3)
	for _i in n_continents:
		var ca := rng.randf() * TAU
		var cd := rng.randf_range(0.05, 0.35) * r
		var center_pos := Vector2(cos(ca), sin(ca)) * cd
		var verts := PackedVector2Array()
		var nv := rng.randi_range(5, 9)
		for j in nv:
			var va := float(j) / float(nv) * TAU + rng.randf_range(-0.3, 0.3)
			var vr := rng.randf_range(0.15, 0.42) * r
			var vp := center_pos + Vector2(cos(va), sin(va)) * vr
			if vp.length() < r * 0.88:
				verts.append(vp)
		if verts.size() >= 3:
			var hue_shift := rng.randf_range(-0.08, 0.08)
			var sat_shift := rng.randf_range(-0.04, 0.06)
			_surface_features.append({"type": "continent", "verts": verts,
				"hue": hue_shift, "sat": sat_shift})

	# ★ ── 海洋光斑（球面反光模擬）──
	if rng.randf() > 0.4:
		var oa := rng.randf() * TAU
		var od := rng.randf_range(0.1, 0.45) * r
		var opos := Vector2(cos(oa), sin(oa)) * od
		var osz := rng.randf_range(0.18, 0.35) * r
		if opos.length() + osz < r * 0.90:
			_surface_features.append({"type": "ocean_spec", "pos": opos, "size": osz})

func _draw_atmosphere(fc: Color, lod: int) -> void:
	var r := planet_radius

	# 外層大氣輝光
	draw_circle(Vector2.ZERO, r * 1.18,
		Color(fc.r, fc.g, fc.b, 0.015))
	draw_circle(Vector2.ZERO, r * 1.10,
		Color(fc.r, fc.g, fc.b, 0.028))

	# 明亮側散射弧
	var lit_c := Color(
		minf(fc.r * 0.5 + 0.5, 1.0),
		minf(fc.g * 0.5 + 0.5, 1.0),
		minf(fc.b * 0.5 + 0.5, 1.0), 0.10)
	draw_arc(Vector2.ZERO, r * 1.03, -PI * 0.7, PI * 0.2, 16,
		lit_c, maxf(r * 0.07, 1.0))

	if lod >= 3:
		# 暗側微弱散射
		draw_arc(Vector2.ZERO, r * 1.01, PI * 0.3, PI * 1.2, 12,
			Color(0.25, 0.20, 0.50, 0.04), maxf(r * 0.04, 0.6))
		# 內層薄霧
		draw_circle(Vector2(-r * 0.08, -r * 0.08), r * 0.90,
			Color(0.60, 0.75, 0.92, 0.03))

	if lod >= 4:
		# 極近距離：雲層暗紋
		draw_arc(Vector2.ZERO, r * 0.92, PI * 0.1, PI * 0.8, 10,
			Color(1.0, 1.0, 1.0, 0.025), r * 0.05)
		draw_arc(Vector2.ZERO, r * 0.75, -PI * 0.4, PI * 0.3, 8,
			Color(1.0, 1.0, 1.0, 0.018), r * 0.04)

func _draw_buildings_visual(lod: int) -> void:
	if buildings.is_empty(): return
	var r := planet_radius
	var count := buildings.size()
	var base_ang := PI * 0.55
	var ang_span := PI * 0.8
	var ang_step := ang_span / maxf(float(count), 1.0)

	for i in count:
		var b : Dictionary = buildings[i]
		var ang := base_ang + float(i) * ang_step
		var surface_pos := Vector2(cos(ang), sin(ang)) * (r * 0.80)
		var bsz := clampf(r * 0.14, 2.0, 6.0)
		var outward := Vector2(cos(ang), sin(ang))
		var perp := Vector2(-sin(ang), cos(ang))
		var hp_ratio := clampf(float(b["hp"]) / maxf(float(b["max_hp"]), 1.0), 0.0, 1.0)
		var alpha := lerpf(0.25, 0.70, hp_ratio)

		match b["type"]:
			GameGlobals.BuildingType.POP_FACTORY:
				var bc := Color(0.30, 0.88, 0.40, alpha)
				# 工廠方塊
				draw_colored_polygon(PackedVector2Array([
					surface_pos + perp * bsz * 0.38 + outward * bsz * 0.30,
					surface_pos + perp * bsz * 0.38 - outward * bsz * 0.22,
					surface_pos - perp * bsz * 0.38 - outward * bsz * 0.22,
					surface_pos - perp * bsz * 0.38 + outward * bsz * 0.30,
				]), bc)
				if lod >= 4:
					# 煙囪
					var ch := surface_pos + perp * bsz * 0.15 + outward * bsz * 0.30
					draw_line(ch, ch + outward * bsz * 0.45,
						Color(0.30, 0.88, 0.40, alpha * 0.7),
						maxf(bsz * 0.12, 0.6))
					# 窗戶亮點
					draw_circle(surface_pos + outward * bsz * 0.08,
						bsz * 0.10, Color(0.50, 1.0, 0.55, alpha * 0.4))

			GameGlobals.BuildingType.DEFENSE_MISSILE:
				var bc := Color(0.92, 0.55, 0.18, alpha)
				draw_colored_polygon(PackedVector2Array([
					surface_pos + outward * bsz * 0.80,
					surface_pos + perp * bsz * 0.28 - outward * bsz * 0.25,
					surface_pos - perp * bsz * 0.28 - outward * bsz * 0.25,
				]), bc)
				if lod >= 4:
					draw_line(
						surface_pos + perp * bsz * 0.35 - outward * bsz * 0.25,
						surface_pos - perp * bsz * 0.35 - outward * bsz * 0.25,
						Color(0.75, 0.45, 0.12, alpha * 0.5),
						maxf(bsz * 0.10, 0.5))

			GameGlobals.BuildingType.PLANET_ENGINE:
				var bc := Color(1.0, 0.65, 0.18, alpha)
				draw_colored_polygon(PackedVector2Array([
					surface_pos + outward * bsz * 0.65,
					surface_pos + perp * bsz * 0.30,
					surface_pos - outward * bsz * 0.50,
					surface_pos - perp * bsz * 0.30,
				]), bc)
				if lod >= 4:
					# 噴焰
					draw_colored_polygon(PackedVector2Array([
						surface_pos - outward * bsz * 0.50 + perp * bsz * 0.18,
						surface_pos - outward * bsz * 0.50 - perp * bsz * 0.18,
						surface_pos - outward * bsz * 0.95,
					]), Color(1.0, 0.40, 0.10, alpha * 0.5))

func initialize_position() -> void:
	if is_satellite and is_instance_valid(parent_planet):
		position = parent_planet.position + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
	elif is_instance_valid(orbit_star):
		position = orbit_star.position + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
	else:
		position = center_offset + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius

func is_in_range(target: Planet) -> bool:
	if flight_range <= 0.0: return true
	return global_position.distance_to(target.global_position) <= flight_range

func _sync_fighters(delta: float) -> void:
	if is_gas_giant: return
	# 確保 fighter 陣列足夠大
	while _fighters.size() < population:
		_fighters.append(_make_fighter_data())
	var count := mini(population, _fighters.size())
	for i in count:
		var f : Dictionary = _fighters[i]
		f["ang"] += f["spd"] * delta
		f["wobble"] += f["wobble_spd"] * delta

func _process_spawn_fx(delta: float) -> void:
	var i := _spawn_fx.size() - 1
	while i >= 0:
		_spawn_fx[i]["t"] += delta
		if _spawn_fx[i]["t"] >= _spawn_fx[i]["max_t"]:
			_spawn_fx.remove_at(i)
		i -= 1

func _on_fighter_spawned() -> void:
	_spawn_fx.append({"ang": randf() * TAU, "t": 0.0, "max_t": 0.7})

# ═══ 建築 API ═══

func get_empty_slots() -> int:
	return max_building_slots - buildings.size()

func has_buildings() -> bool:
	return buildings.size() > 0

func can_build(btype: int) -> bool:
	if is_gas_giant or get_empty_slots() <= 0: return false
	match btype:
		GameGlobals.BuildingType.POP_FACTORY:
			return population >= GameGlobals.POP_FACTORY_COST
		GameGlobals.BuildingType.DEFENSE_MISSILE:
			return population >= GameGlobals.DEFENSE_MISSILE_COST
		GameGlobals.BuildingType.PLANET_ENGINE:
			return population >= GameGlobals.PLANET_ENGINE_COST
	return false

func build(btype: int) -> bool:
	if not can_build(btype): return false
	var bdata : Dictionary = {}
	match btype:
		GameGlobals.BuildingType.POP_FACTORY:
			population -= GameGlobals.POP_FACTORY_COST
			bdata = {"type": GameGlobals.BuildingType.POP_FACTORY,
				"hp": GameGlobals.POP_FACTORY_HP, "max_hp": GameGlobals.POP_FACTORY_HP,
				"timer": 0.0, "no_dmg_t": 0.0, "regen_acc": 0.0}
		GameGlobals.BuildingType.DEFENSE_MISSILE:
			population -= GameGlobals.DEFENSE_MISSILE_COST
			bdata = {"type": GameGlobals.BuildingType.DEFENSE_MISSILE,
				"hp": GameGlobals.DEFENSE_MISSILE_HP, "max_hp": GameGlobals.DEFENSE_MISSILE_HP,
				"timer": 0.0, "no_dmg_t": 0.0, "regen_acc": 0.0}
		GameGlobals.BuildingType.PLANET_ENGINE:
			population -= GameGlobals.PLANET_ENGINE_COST
			bdata = {"type": GameGlobals.BuildingType.PLANET_ENGINE,
				"hp": GameGlobals.PLANET_ENGINE_HP, "max_hp": GameGlobals.PLANET_ENGINE_HP,
				"timer": 0.0, "no_dmg_t": 0.0, "regen_acc": 0.0}
		_:
			return false
	buildings.append(bdata)
	return true

func demolish_building(idx: int) -> void:
	if idx < 0 or idx >= buildings.size(): return
	buildings.remove_at(idx)

func get_weakest_building_index() -> int:
	if buildings.is_empty(): return -1
	var idx : int = 0; var low : int = buildings[0]["hp"]
	for i : int in range(1, buildings.size()):
		if buildings[i]["hp"] < low: low = buildings[i]["hp"]; idx = i
	return idx

func damage_building(idx: int, dmg: int) -> int:
	if idx < 0 or idx >= buildings.size(): return dmg
	buildings[idx]["hp"] -= dmg
	buildings[idx]["no_dmg_t"] = 0.0; buildings[idx]["regen_acc"] = 0.0
	_no_damage_timer = 0.0; _hp_regen_acc = 0.0
	var overflow : int = 0
	if buildings[idx]["hp"] <= 0:
		overflow = -buildings[idx]["hp"]; buildings.remove_at(idx)
	return overflow

func damage_hp(dmg: int) -> void:
	planet_hp = maxi(planet_hp - dmg, 0); _no_damage_timer = 0.0; _hp_regen_acc = 0.0

func restore_hp() -> void:
	planet_hp = max_planet_hp; _no_damage_timer = 999.0

func _process_buildings(delta: float) -> void:
	if owner_faction == GameGlobals.Faction.NEUTRAL: return
	for b : Dictionary in buildings:
		if b["type"] == GameGlobals.BuildingType.POP_FACTORY:
			b["timer"] += delta
			if b["timer"] >= GameGlobals.POP_FACTORY_INTERVAL:
				b["timer"] -= GameGlobals.POP_FACTORY_INTERVAL
				if population < max_population:
					population += 1
					_on_fighter_spawned()

func _process_building_regen(delta: float) -> void:
	if owner_faction == GameGlobals.Faction.NEUTRAL: return
	for b : Dictionary in buildings:
		if b["hp"] >= b["max_hp"]: continue
		if not b.has("no_dmg_t"): b["no_dmg_t"] = 0.0
		if not b.has("regen_acc"): b["regen_acc"] = 0.0
		b["no_dmg_t"] += delta
		if b["no_dmg_t"] >= GameGlobals.BUILDING_REGEN_DELAY:
			b["regen_acc"] += delta
			if b["regen_acc"] >= GameGlobals.BUILDING_REGEN_INTERVAL:
				b["regen_acc"] -= GameGlobals.BUILDING_REGEN_INTERVAL
				b["hp"] = mini(b["hp"] + 1, b["max_hp"])


# ═══ 星球引擎 API ═══

func get_engine_count() -> int:
	var c := 0
	for b : Dictionary in buildings:
		if b["type"] == GameGlobals.BuildingType.PLANET_ENGINE: c += 1
	return c

func get_required_engines() -> int:
	return GameGlobals.ENGINE_SAT_REQUIRED if is_satellite else GameGlobals.ENGINE_PLANET_REQUIRED

func can_launch_engine() -> bool:
	if is_gas_giant or engine_flight_active: return false
	if owner_faction != GameGlobals.Faction.PLAYER: return false
	return get_engine_count() >= get_required_engines()

func get_engine_speed() -> float:
	var count := get_engine_count()
	var required := get_required_engines()
	var extra := maxi(count - required, 0)
	return GameGlobals.ENGINE_BASE_SPEED + float(extra) * GameGlobals.ENGINE_EXTRA_SPEED

func launch_engine(target: Planet, sling_center: Vector2,
		home_star: Node2D, tgt_star: Node2D) -> void:
	engine_flight_active = true
	engine_target = target
	engine_phase = 0
	engine_velocity = Vector2.ZERO
	_engine_sling_center = sling_center
	_engine_home_star = home_star
	engine_target_star = tgt_star
	_engine_trail.clear()
	_engine_trail_timer = 0.0
	_engine_phase0_swept = 0.0
	_engine_phase2_swept = 0.0

	# ★ 若無恆星（極端情況），直接進 phase 3 直飛
	if not is_instance_valid(home_star) and not is_instance_valid(tgt_star):
		_engine_same_system = true
		_engine_orbit_r = 100.0
		_engine_orbit_ang = 0.0
		_engine_initial_r = 100.0
		_engine_orbit_spd = 0.0
		engine_phase = 3
		var dir := Vector2.RIGHT
		if is_instance_valid(target):
			dir = (target.global_position - global_position).normalized()
		engine_velocity = dir * get_engine_speed()
		return

	_engine_same_system = (home_star == tgt_star) or \
		(is_instance_valid(home_star) and is_instance_valid(tgt_star) \
		and home_star.global_position.distance_to(tgt_star.global_position) < 50.0)

	var diff := global_position - sling_center
	_engine_orbit_r = maxf(diff.length(), 10.0)
	_engine_orbit_ang = atan2(diff.y, diff.x)
	_engine_initial_r = _engine_orbit_r

	var spd_mag := get_engine_speed() / _engine_orbit_r
	_engine_orbit_spd = spd_mag if orbit_speed >= 0.0 else -spd_mag

func abort_engine_flight(nearest_star_pos: Vector2, nearest_star: Node2D) -> void:
	engine_flight_active = false
	engine_target = null
	engine_phase = 0
	engine_velocity = Vector2.ZERO
	engine_target_star = null
	_engine_home_star = null
	_engine_trail.clear()
	if is_satellite:
		parent_planet = null; is_satellite = false
	orbit_star = nearest_star
	var diff := global_position - nearest_star_pos
	orbit_radius = maxf(diff.length(), 100.0)
	orbit_angle = atan2(diff.y, diff.x)
	orbit_speed = clampf(48.0 / orbit_radius, 0.02, 0.30)

func _get_engine_target_star_pos() -> Vector2:
	if is_instance_valid(engine_target_star):
		return engine_target_star.global_position
	if is_instance_valid(engine_target):
		return engine_target.global_position
	return Vector2.ZERO

func _get_sling_center() -> Vector2:
	if is_instance_valid(_engine_home_star):
		return _engine_home_star.global_position
	return _engine_sling_center

func _process_engine_flight(delta: float) -> void:
	var speed := get_engine_speed()
	_engine_sling_center = _get_sling_center()

	if engine_phase == 0:
		# ── Phase 0：環繞母恆星（固定圓軌道）──
		var center := _engine_sling_center
		_engine_orbit_ang += _engine_orbit_spd * delta
		if _engine_orbit_ang >= TAU: _engine_orbit_ang -= TAU
		elif _engine_orbit_ang < 0.0: _engine_orbit_ang += TAU
		_engine_phase0_swept += absf(_engine_orbit_spd * delta)
		position = center + Vector2(cos(_engine_orbit_ang), sin(_engine_orbit_ang)) * _engine_orbit_r

		# 繞滿 85% 後開始檢查切線對準目標
		if _engine_phase0_swept >= TAU * 0.85:
			var tangent := _get_orbit_tangent(_engine_orbit_ang, _engine_orbit_spd >= 0.0)
			var aim_pos : Vector2
			if _engine_same_system and is_instance_valid(engine_target):
				aim_pos = engine_target.global_position
			else:
				aim_pos = _get_engine_target_star_pos()
			var to_aim := (aim_pos - global_position).normalized()
			if tangent.dot(to_aim) > 0.70:
				engine_velocity = tangent * speed
				if _engine_same_system:
					engine_phase = 3
				else:
					engine_phase = 1

		# 安全閥：1.5 圈強制釋放
		if engine_phase == 0 and _engine_phase0_swept >= TAU * 1.5:
			var tangent := _get_orbit_tangent(_engine_orbit_ang, _engine_orbit_spd >= 0.0)
			engine_velocity = tangent * speed
			if _engine_same_system:
				engine_phase = 3
			else:
				engine_phase = 1

	elif engine_phase == 1:
		# ── Phase 1：飛向目標恆星（柔和轉向）──
		var tgt_star_pos := _get_engine_target_star_pos()
		var to_star := tgt_star_pos - global_position
		var dist_to_star := to_star.length()
		var desired_dir := to_star.normalized()
		var cur_dir := engine_velocity.normalized() if engine_velocity.length() > 0.1 else desired_dir
		engine_velocity = cur_dir.lerp(desired_dir, delta * 1.5).normalized() * speed
		position += engine_velocity * delta

		var approach_r := 300.0
		if is_instance_valid(engine_target_star):
			approach_r = maxf(engine_target_star.star_radius * 5.0, 300.0)
		if dist_to_star < approach_r:
			_enter_phase2()

	elif engine_phase == 2:
		# ── Phase 2：環繞目標恆星（固定圓軌道，與 Phase 0 同方式）──
		var tgt_star_pos := _get_engine_target_star_pos()
		_engine_orbit_ang += _engine_orbit_spd * delta
		if _engine_orbit_ang >= TAU: _engine_orbit_ang -= TAU
		elif _engine_orbit_ang < 0.0: _engine_orbit_ang += TAU
		_engine_phase2_swept += absf(_engine_orbit_spd * delta)
		position = tgt_star_pos + Vector2(cos(_engine_orbit_ang), sin(_engine_orbit_ang)) * _engine_phase2_orbit_r

		# 繞滿 70% 後開始檢查切線對準目標星球
		if _engine_phase2_swept >= TAU * 0.70 and is_instance_valid(engine_target):
			var tangent := _get_orbit_tangent(_engine_orbit_ang, _engine_orbit_spd >= 0.0)
			var to_tgt := (engine_target.global_position - global_position).normalized()
			if tangent.dot(to_tgt) > 0.60:
				engine_velocity = tangent * speed
				engine_phase = 3

		# 安全閥：1.5 圈強制釋放
		if engine_phase == 2 and _engine_phase2_swept >= TAU * 1.5:
			var tangent := _get_orbit_tangent(_engine_orbit_ang, _engine_orbit_spd >= 0.0)
			engine_velocity = tangent * speed
			engine_phase = 3

	elif engine_phase == 3:
		# ── Phase 3：追蹤飛向目標星球 ──
		if is_instance_valid(engine_target):
			var to_tgt := (engine_target.global_position - global_position).normalized()
			var cur_dir := engine_velocity.normalized() if engine_velocity.length() > 0.1 else to_tgt
			engine_velocity = cur_dir.lerp(to_tgt, delta * 3.0).normalized() * speed
		position += engine_velocity * delta

	# 記錄軌跡
	_engine_trail_timer += delta
	if _engine_trail_timer >= ENGINE_TRAIL_INT:
		_engine_trail_timer = 0.0
		_engine_trail.append(position)
		if _engine_trail.size() > ENGINE_TRAIL_LEN:
			_engine_trail = _engine_trail.slice(_engine_trail.size() - ENGINE_TRAIL_LEN)

func _get_orbit_tangent(ang: float, ccw: bool) -> Vector2:
	if ccw:
		return Vector2(-sin(ang), cos(ang))
	else:
		return Vector2(sin(ang), -cos(ang))

func _enter_phase2() -> void:
	engine_phase = 2
	var tgt_star_pos := _get_engine_target_star_pos()
	var diff := global_position - tgt_star_pos
	_engine_phase2_orbit_r = maxf(diff.length(), 80.0)
	_engine_orbit_ang = atan2(diff.y, diff.x)
	_engine_phase2_swept = 0.0
	# ★ 根據到達速度方向選旋轉方向，角速度 = 線速度 / 半徑
	var perp := Vector2(-sin(_engine_orbit_ang), cos(_engine_orbit_ang))
	var spd_mag := get_engine_speed() / _engine_phase2_orbit_r
	_engine_orbit_spd = spd_mag if engine_velocity.dot(perp) >= 0.0 else -spd_mag

# 預測路徑點（供 StarSystem 繪製）
func get_engine_path_points() -> Array:
	var pts : Array = []
	if not engine_flight_active or not is_instance_valid(engine_target): return pts

	var tgt_star_pos := _get_engine_target_star_pos()
	var tgt_pos := engine_target.global_position

	match engine_phase:
		0:
			pts.append(global_position)
			if not _engine_same_system:
				pts.append(tgt_star_pos)
			pts.append(tgt_pos)
		1:
			pts.append(global_position)
			pts.append(tgt_star_pos)
			pts.append(tgt_pos)
		2:
			pts.append(global_position)
			pts.append(tgt_pos)
		3:
			pts.append(global_position)
			pts.append(tgt_pos)
	return pts

func get_engine_orbit_center_phase2() -> Vector2:
	if engine_phase == 2:
		return _get_engine_target_star_pos()
	return Vector2.ZERO

func get_engine_orbit_r_phase2() -> float:
	return _engine_phase2_orbit_r

func _draw_surface_detail() -> void:
	var screen_d := _get_screen_diameter()
	for feat : Dictionary in _surface_features:
		match feat["type"]:
			"crater":
				var pos : Vector2 = feat["pos"]
				var sz : float = feat["size"]
				var depth : float = feat.get("depth", 0.15)
				draw_circle(pos, sz, base_color.darkened(depth))
				if screen_d > 100.0:
					draw_arc(pos, sz * 0.92, -PI * 0.8, PI * 0.15, 6,
						Color(1.0, 1.0, 1.0, 0.06), maxf(sz * 0.15, 0.3))
					draw_arc(pos, sz, PI * 0.2, PI * 1.15, 6,
						base_color.darkened(depth + 0.10), maxf(sz * 0.12, 0.3))
				if screen_d > 300.0:
					draw_circle(pos + Vector2(-sz * 0.15, -sz * 0.15),
						sz * 0.25, Color(1.0, 1.0, 1.0, 0.03))

			"ridge":
				var pts : PackedVector2Array = feat["points"]
				var shade : float = feat.get("shade", 0.10)
				if pts.size() >= 2:
					# ★ 線寬不要太粗，LOD 感知
					var w := clampf(planet_radius * 0.018, 0.3, 1.2)
					draw_polyline(pts, base_color.darkened(shade * 0.7), w)

			"patch":
				var pos : Vector2 = feat["pos"]
				var sz : float = feat["size"]
				var hue : float = feat.get("hue", 0.0)
				var c := Color(
					clampf(base_color.r + hue, 0.0, 1.0),
					clampf(base_color.g + hue * 0.5, 0.0, 1.0),
					clampf(base_color.b - hue, 0.0, 1.0), 0.15)
				draw_circle(pos, sz, c)

			"continent":
				var verts : PackedVector2Array = feat["verts"]
				var hue : float = feat.get("hue", 0.0)
				var sat : float = feat.get("sat", 0.0)
				if verts.size() >= 3:
					var cc := Color(
						clampf(base_color.r + hue + 0.04, 0.0, 1.0),
						clampf(base_color.g + sat + 0.03, 0.0, 1.0),
						clampf(base_color.b - hue * 0.5 - 0.01, 0.0, 1.0), 0.18)
					draw_colored_polygon(verts, cc)
					if screen_d > 200.0:
						var edge_c := Color(cc.r, cc.g, cc.b, 0.07)
						var closed := verts.duplicate()
						closed.append(verts[0])
						draw_polyline(closed, edge_c,
							clampf(planet_radius * 0.015, 0.3, 0.8))

			"ocean_spec":
				if screen_d > 150.0:
					var pos : Vector2 = feat["pos"]
					var sz : float = feat["size"]
					draw_circle(pos, sz, Color(0.55, 0.70, 0.95, 0.04))


func _draw_fighters() -> void:
	if is_gas_giant or population <= 0: return
	var screen_d := _get_screen_diameter()
	var fc : Color = GameGlobals.FACTION_COLORS.get(owner_faction, Color.GRAY)
	var count := mini(population, _fighters.size())

	# ★ 極遠時限制繪製數量
	var draw_count : int
	if screen_d < 80.0:   draw_count = mini(count, 12)
	elif screen_d < 200.0: draw_count = mini(count, 40)
	else:                  draw_count = count

	# ★ 戰機大小隨星球縮放，但不超過合理範圍
	var sz := clampf(planet_radius * 0.10, 1.5, 4.5)

	for i in draw_count:
		var f : Dictionary = _fighters[i]
		var wobble_offset : float = sin(f["wobble"]) * f["wobble_amp"]
		var dist : float = f["dist"] + wobble_offset
		var ang : float = f["ang"]
		var pos : Vector2 = Vector2(cos(ang), sin(ang)) * dist
		var dir : Vector2 = Vector2(-sin(ang), cos(ang)) * sign(f["spd"])

		if screen_d < 80.0:
			# 遠景：只畫一個小點
			draw_circle(pos, sz * 0.6, Color(fc.r, fc.g, fc.b, 0.55))
		else:
			# 機身三角形
			var pts := PackedVector2Array([
				pos + dir * sz * 1.5,
				pos + dir.rotated(2.35) * sz,
				pos + dir.rotated(-2.35) * sz,
			])
			draw_colored_polygon(pts, Color(fc.r, fc.g, fc.b, 0.75))
			# 尾焰
			var tail : Vector2 = pos - dir * sz * 1.2
			draw_circle(tail, sz * 0.35, Color(fc.r, fc.g, fc.b, 0.30))
			if screen_d > 300.0:
				# 近距離額外尾焰
				var tail2 : Vector2 = pos - dir * sz * 1.8
				draw_circle(tail2, sz * 0.20, Color(fc.r, fc.g, fc.b, 0.15))

func _draw_spawn_effects() -> void:
	if _spawn_fx.is_empty(): return
	var fc : Color = GameGlobals.FACTION_COLORS.get(owner_faction, Color.GRAY)
	for fx : Dictionary in _spawn_fx:
		var t : float = fx["t"] / fx["max_t"]
		var ang : float = fx["ang"]
		var dist := planet_radius * (1.0 + t * 1.2)
		var pos := Vector2(cos(ang), sin(ang)) * dist
		var alpha := (1.0 - t) * 0.85
		# 生產光暈
		draw_circle(pos, 4.0 * (1.0 - t * 0.4), Color(1.0, 1.0, 1.0, alpha * 0.45))
		draw_circle(pos, 2.2, Color(fc.r, fc.g, fc.b, alpha))
		# 擴散線
		for j in 4:
			var ba := ang + float(j) * TAU / 4.0 + t * 3.0
			var bp := pos + Vector2(cos(ba), sin(ba)) * 5.5 * t
			draw_line(pos, bp, Color(fc.r, fc.g, fc.b, alpha * 0.35), 0.7)


# ═══ 碰撞 / 標籤 ═══

func _build_collision() -> void:
	_collision_body = AnimatableBody2D.new()
	_collision_body.sync_to_physics = true
	_collision_body.collision_layer = GameGlobals.COLLISION_LAYER_CELESTIAL
	_collision_body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new(); circle.radius = planet_radius
	shape.shape = circle; _collision_body.add_child(shape); add_child(_collision_body)

func _build_labels() -> void:
	_name_lbl = Label.new()
	_name_lbl.text = planet_name
	_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_lbl.add_theme_font_size_override("font_size", 13)
	_name_lbl.add_theme_color_override("font_color", Color(0.88, 0.93, 1.0))
	_name_lbl.custom_minimum_size = Vector2(120.0, 0.0)
	_name_lbl.position = Vector2(-60.0, -(planet_radius + 22.0))
	add_child(_name_lbl)
	# ★ 所有星球都建立人口 / 駐軍標籤
	_pop_lbl = Label.new()
	_pop_lbl.text = "" if is_gas_giant else str(population)
	_pop_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pop_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pop_lbl.add_theme_font_size_override("font_size", 11)
	_pop_lbl.add_theme_color_override("font_color", Color(0.70, 0.85, 1.0, 0.88))
	_pop_lbl.custom_minimum_size = Vector2(80.0, 0.0)
	_pop_lbl.position = Vector2(-40.0, planet_radius + 15.0)
	add_child(_pop_lbl)


func _process(delta: float) -> void:
	if engine_flight_active:
		_process_engine_flight(delta)
	else:
		orbit_angle += orbit_speed * delta
		if orbit_angle >= TAU: orbit_angle -= TAU
		if is_satellite and is_instance_valid(parent_planet):
			position = parent_planet.position + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
		elif is_instance_valid(orbit_star):
			position = orbit_star.position + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
		else:
			position = center_offset + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius

	if is_gas_giant:
		owner_faction = GameGlobals.Faction.NEUTRAL
		# ★ 駐軍或選取時都更新動畫
		if is_selected or not garrison.is_empty(): _pulse_t += delta
		else: _pulse_t = 0.0
		if _name_lbl: _name_lbl.text = planet_name
		if _pop_lbl:
			var total := get_total_garrison()
			if total > 0:
				_pop_lbl.text = "駐軍 %d" % total
				var gfac := get_garrison_faction()
				var gfc : Color = GameGlobals.FACTION_COLORS.get(gfac, Color.GRAY)
				_pop_lbl.add_theme_color_override("font_color",
					Color(gfc.r, gfc.g, gfc.b, 0.88))
			else:
				_pop_lbl.text = ""
				_pop_lbl.add_theme_color_override("font_color",
					Color(0.70, 0.85, 1.0, 0.88))
		queue_redraw(); return

	if is_selected or is_dispatch_source or engine_flight_active: _pulse_t += delta
	else: _pulse_t = 0.0

	_process_buildings(delta)
	_process_building_regen(delta)

	if owner_faction != GameGlobals.Faction.NEUTRAL and planet_hp < max_planet_hp:
		_no_damage_timer += delta
		if _no_damage_timer >= GameGlobals.HP_REGEN_DELAY:
			_hp_regen_acc += delta
			if _hp_regen_acc >= GameGlobals.HP_REGEN_INTERVAL:
				_hp_regen_acc -= GameGlobals.HP_REGEN_INTERVAL
				planet_hp = mini(planet_hp + 1, max_planet_hp)

	_sync_fighters(delta)
	_process_spawn_fx(delta)

	if _name_lbl: _name_lbl.text = planet_name
	if _pop_lbl: _pop_lbl.text = str(population)
	queue_redraw()


func _draw() -> void:
	if is_gas_giant:
		if is_selected:
			var pulse := 0.55 + 0.45 * sin(_pulse_t * 2.8)
			var gc := Color(0.85, 0.75, 0.30)
			draw_arc(Vector2.ZERO, planet_radius * 1.30, 0.0, TAU, 64,
				Color(gc.r, gc.g, gc.b, 0.50 * pulse), 2.8)
			draw_circle(Vector2.ZERO, planet_radius * (1.5 + 0.15 * pulse),
				Color(gc.r, gc.g, gc.b, 0.10 * pulse))
		# ★ 派遣來源光圈（氣態巨星也需要）
		if is_dispatch_source:
			var pulse : float = 0.5 + 0.5 * sin(_pulse_t * 4.5)
			draw_arc(Vector2.ZERO, planet_radius + 10.0 + pulse * 5.0, 0.0, TAU, 64,
				Color(1.0, 0.92, 0.2, 0.90), 2.8)
		_draw_gas_giant_body()
		if not garrison.is_empty():
			_draw_garrison()
			_draw_garrison_bar()
		return

	var screen_d := _get_screen_diameter()
	var lod : int
	if screen_d < 12.0:    lod = 0
	elif screen_d < 50.0:  lod = 1
	elif screen_d < 200.0: lod = 2
	elif screen_d < 600.0: lod = 3
	else:                  lod = 4

	var fc : Color = GameGlobals.FACTION_COLORS.get(owner_faction, Color.GRAY)

	if engine_flight_active and lod >= 1:
		_draw_engine_trail()

	if lod == 0:
		draw_circle(Vector2.ZERO, planet_radius, base_color.darkened(0.25))
		draw_circle(Vector2.ZERO, planet_radius * 0.6, fc.darkened(0.20))
		return

	if is_satellite and is_instance_valid(parent_planet) and not engine_flight_active:
		var orbit_c := -Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
		draw_arc(orbit_c, orbit_radius, 0.0, TAU, 64, Color(0.45, 0.60, 0.80, 0.15), 0.8)

	if is_dispatch_source:
		var pulse : float = 0.5 + 0.5 * sin(_pulse_t * 4.5)
		draw_arc(Vector2.ZERO, planet_radius + 10.0 + pulse * 5.0, 0.0, TAU, 64,
			Color(1.0, 0.92, 0.2, 0.90), 2.8)
		draw_arc(Vector2.ZERO, planet_radius + 18.0 + pulse * 5.0, 0.0, TAU, 48,
			Color(1.0, 0.92, 0.2, 0.35), 1.5)
	elif is_selected:
		var pulse : float = 0.55 + 0.45 * sin(_pulse_t * 3.5)
		draw_circle(Vector2.ZERO, planet_radius * (2.0 + 0.40 * pulse),
			Color(fc.r, fc.g, fc.b, 0.18 * pulse))
		draw_circle(Vector2.ZERO, planet_radius * 1.55,
			Color(fc.r, fc.g, fc.b, 0.30))

	if engine_flight_active:
		var ep := 0.5 + 0.5 * sin(_pulse_t * 5.0)
		draw_arc(Vector2.ZERO, planet_radius + 6.0, 0.0, TAU, 48,
			Color(1.0, 0.55, 0.10, 0.75 * ep), 3.0)
		draw_arc(Vector2.ZERO, planet_radius + 14.0, 0.0, TAU, 48,
			Color(1.0, 0.35, 0.05, 0.35 * ep), 1.5)

	if lod >= 2:
		_draw_atmosphere(fc, lod)

	var border_w := clampf(planet_radius * 0.12, 1.2, 3.0)
	draw_arc(Vector2.ZERO, planet_radius + border_w, 0.0, TAU, 48, fc, border_w)
	draw_circle(Vector2.ZERO, planet_radius, base_color.darkened(0.35))
	draw_circle(Vector2(-planet_radius * 0.15, -planet_radius * 0.15),
		planet_radius * 0.85, base_color)

	if lod >= 2:
		_draw_surface_detail()

	if lod >= 3:
		_draw_buildings_visual(lod)

	draw_circle(Vector2(planet_radius * 0.22, planet_radius * 0.18),
		planet_radius * 0.22, base_color.darkened(0.14))
	draw_circle(Vector2(-planet_radius * 0.10, planet_radius * 0.35),
		planet_radius * 0.16, base_color.darkened(0.10))

	if lod >= 2:
		draw_circle(Vector2(-planet_radius * 0.30, -planet_radius * 0.30),
			planet_radius * 0.28, Color(1.0, 1.0, 1.0, 0.14))
		draw_circle(Vector2(-planet_radius * 0.36, -planet_radius * 0.36),
			planet_radius * 0.12, Color(1.0, 1.0, 1.0, 0.20))
		draw_arc(Vector2.ZERO, planet_radius, -PI * 0.65, PI * 0.15, 16,
			Color(1.0, 1.0, 1.0, 0.07),
			maxf(planet_radius * 0.06, 0.8))

	if is_halved:
		_draw_halved_effect()

	if lod >= 1:
		_draw_pop_bar(fc); _draw_hp_bar(fc)

	if lod >= 2:
		_draw_fighters()
		_draw_spawn_effects()


func _draw_halved_effect() -> void:
	# 裂痕
	var crack_c := Color(1.0, 0.45, 0.10, 0.70)
	var r := planet_radius
	var pts := PackedVector2Array([
		Vector2(-r * 0.75, -r * 0.35),
		Vector2(-r * 0.25, r * 0.10),
		Vector2(r * 0.05, -r * 0.18),
		Vector2(r * 0.45, r * 0.22),
		Vector2(r * 0.78, -r * 0.08),
	])
	draw_polyline(pts, crack_c, 2.5)
	var pts2 := PackedVector2Array([
		Vector2(-r * 0.10, -r * 0.60),
		Vector2(-r * 0.25, r * 0.10),
		Vector2(-r * 0.05, r * 0.55),
	])
	draw_polyline(pts2, Color(1.0, 0.35, 0.05, 0.55), 1.8)
	# 岩漿光暈
	draw_circle(Vector2.ZERO, r * 0.95, Color(1.0, 0.35, 0.08, 0.08))
	# 碎裂邊緣
	for i in 5:
		var a := float(i) * TAU / 5.0 + 0.3
		var p1 := Vector2(cos(a), sin(a)) * r * 0.85
		var p2 := p1 + Vector2(cos(a + 0.4), sin(a + 0.4)) * r * 0.25
		draw_line(p1, p2, Color(1.0, 0.50, 0.15, 0.40), 1.5)


func _draw_engine_trail() -> void:
	if _engine_trail.size() < 2: return
	for i : int in _engine_trail.size():
		var t := float(i) / float(_engine_trail.size())
		var local_pos := _engine_trail[i] - position
		var sz := 1.5 + t * 3.5
		draw_circle(local_pos, sz, Color(1.0, 0.50, 0.08, 0.50 * t))


func _draw_gas_giant_body() -> void:
	var r := planet_radius
	draw_circle(Vector2.ZERO, r * 1.20, Color(base_color.r, base_color.g, base_color.b, 0.18))
	draw_circle(Vector2.ZERO, r, base_color.darkened(0.18))
	var bands : Array = [
		{"y": -r * 0.50, "h": r * 0.15, "c": Color(base_color.r * 1.24, base_color.g * 0.82, base_color.b * 0.70, 0.52)},
		{"y": -r * 0.18, "h": r * 0.20, "c": Color(base_color.r * 0.78, base_color.g * 1.12, base_color.b * 0.88, 0.42)},
		{"y":  r * 0.14, "h": r * 0.18, "c": Color(base_color.r * 1.18, base_color.g * 0.88, base_color.b * 0.65, 0.48)},
		{"y":  r * 0.44, "h": r * 0.14, "c": Color(base_color.r * 0.84, base_color.g * 1.08, base_color.b * 0.76, 0.38)},
	]
	for bd : Dictionary in bands:
		var cy : float = bd["y"]; var bh : float = bd["h"]
		var bw := sqrt(maxf(r * r - cy * cy, 0.0)) * 0.97
		if bw < 1.0: continue
		const SEGS : int = 28
		var pts := PackedVector2Array(); pts.resize(SEGS)
		for i : int in SEGS:
			var a := float(i) / float(SEGS) * TAU
			pts[i] = Vector2(cos(a) * bw, sin(a) * bh + cy)
		draw_colored_polygon(pts, bd["c"])
	draw_circle(Vector2(-r * 0.25, -r * 0.25), r * 0.28, Color(1.0, 1.0, 1.0, 0.13))
	if r >= 28.0: _draw_planetary_ring()

func _draw_planetary_ring() -> void:
	var r := planet_radius
	var rc := Color(base_color.r * 0.90, base_color.g * 0.80, base_color.b * 0.60, 0.38)
	const SEGS : int = 64
	for layer : int in 3:
		var t := float(layer) / 2.0
		var rx : float = r * lerp(1.62, 2.55, t); var ry : float = rx * 0.21
		var pts := PackedVector2Array(); pts.resize(SEGS + 1)
		for i : int in SEGS + 1:
			var a := float(i) / float(SEGS) * TAU
			pts[i] = Vector2(cos(a) * rx, sin(a) * ry)
		draw_polyline(pts, Color(rc.r, rc.g, rc.b, rc.a * (0.95 - float(layer) * 0.22)), 1.8)

func _draw_pop_bar(fc: Color) -> void:
	if max_population <= 0: return
	const BAR_H : float = 4.0
	var bar_w := planet_radius * 2.4; var bar_y := planet_radius + 6.0; var bar_x := -bar_w * 0.5
	var ratio := clampf(float(population) / float(max_population), 0.0, 1.0)
	draw_rect(Rect2(bar_x, bar_y, bar_w, BAR_H), Color(0.07, 0.07, 0.12, 0.90))
	if ratio > 0.0: draw_rect(Rect2(bar_x, bar_y, bar_w * ratio, BAR_H), fc.lightened(0.12))
	draw_rect(Rect2(bar_x, bar_y, bar_w, BAR_H), Color(0.28, 0.40, 0.55, 0.60), false, 1.0)

func _draw_hp_bar(_fc: Color) -> void:
	if max_planet_hp <= 0: return
	const BAR_H : float = 3.0
	var bar_w := planet_radius * 2.4; var bar_y := planet_radius + 12.0; var bar_x := -bar_w * 0.5
	var ratio := clampf(float(planet_hp) / float(max_planet_hp), 0.0, 1.0)
	draw_rect(Rect2(bar_x, bar_y, bar_w, BAR_H), Color(0.07, 0.07, 0.12, 0.80))
	var hp_c : Color
	if ratio > 0.5: hp_c = Color(0.25, 0.85, 0.30, 0.90)
	elif ratio > 0.25: hp_c = Color(0.90, 0.80, 0.15, 0.90)
	else: hp_c = Color(0.95, 0.25, 0.20, 0.90)
	if ratio > 0.0: draw_rect(Rect2(bar_x, bar_y, bar_w * ratio, BAR_H), hp_c)
	draw_rect(Rect2(bar_x, bar_y, bar_w, BAR_H), Color(0.35, 0.50, 0.40, 0.55), false, 1.0)

func _draw_garrison() -> void:
	if garrison.is_empty(): return
	var r := planet_radius
	var ring_idx := 0
	for fac : int in garrison:
		var count : int = garrison[fac]
		if count <= 0: continue
		var fc : Color = GameGlobals.FACTION_COLORS.get(fac, Color.GRAY)
		var orbit_r := r * 1.35 + float(ring_idx) * r * 0.25
		var draw_count := mini(count, 50)
		var sz := clampf(r * 0.05, 1.5, 3.5)
		for i in draw_count:
			var ang := float(i) / float(draw_count) * TAU + _pulse_t * (0.25 + ring_idx * 0.1)
			var pos := Vector2(cos(ang), sin(ang)) * orbit_r
			var dir := Vector2(-sin(ang), cos(ang))
			var pts := PackedVector2Array([
				pos + dir * sz * 1.5,
				pos + dir.rotated(2.35) * sz,
				pos + dir.rotated(-2.35) * sz,
			])
			draw_colored_polygon(pts, Color(fc.r, fc.g, fc.b, 0.70))
		ring_idx += 1

func _draw_garrison_bar() -> void:
	var total := get_total_garrison()
	if total <= 0: return
	var r := planet_radius
	const BAR_H := 4.0
	var bar_w := r * 2.4
	var bar_y := r + 6.0
	var bar_x := -bar_w * 0.5
	draw_rect(Rect2(bar_x, bar_y, bar_w, BAR_H), Color(0.07, 0.07, 0.12, 0.90))
	var drawn := 0.0
	for fac : int in garrison:
		var count : int = garrison[fac]
		if count <= 0: continue
		var fc : Color = GameGlobals.FACTION_COLORS.get(fac, Color.GRAY)
		var seg_w := (float(count) / float(total)) * bar_w
		draw_rect(Rect2(bar_x + drawn, bar_y, seg_w, BAR_H), fc.lightened(0.12))
		drawn += seg_w
	draw_rect(Rect2(bar_x, bar_y, bar_w, BAR_H), Color(0.28, 0.40, 0.55, 0.60), false, 1.0)

func hit_test(world_pos: Vector2) -> bool:
	if is_gas_giant:
		return global_position.distance_to(world_pos) <= planet_radius * 1.20
	return global_position.distance_to(world_pos) <= (planet_radius + 14.0)

func set_selected(value: bool) -> void:
	is_selected = value; if not value: _pulse_t = 0.0; queue_redraw()

func set_dispatch_source(value: bool) -> void:
	is_dispatch_source = value; if not value: _pulse_t = 0.0; queue_redraw()

# ═══ 駐紮 API（氣態巨星）═══

func get_total_garrison() -> int:
	var total := 0
	for fac : int in garrison:
		total += garrison[fac]
	return total

func get_garrison_faction() -> int:
	var best_fac := GameGlobals.Faction.NEUTRAL
	var best_count := 0
	for fac : int in garrison:
		if garrison[fac] > best_count:
			best_count = garrison[fac]; best_fac = fac
	return best_fac

func get_player_garrison() -> int:
	var total := 0
	for fac : int in garrison:
		if fac == GameGlobals.Faction.PLAYER or fac == GameGlobals.Faction.ALLY:
			total += garrison[fac]
	return total

func add_garrison(faction: int, count: int) -> void:
	if count <= 0: return
	if not garrison.has(faction): garrison[faction] = 0
	garrison[faction] += count

func remove_garrison(faction: int, count: int) -> int:
	var available : int = garrison.get(faction, 0)
	var actual := mini(count, available)
	garrison[faction] = available - actual
	if garrison.get(faction, 0) <= 0: garrison.erase(faction)
	return actual

## ★ 玩家可調度數量（含氣態巨星駐軍）
func get_player_dispatchable() -> int:
	if is_gas_giant:
		return garrison.get(GameGlobals.Faction.PLAYER, 0)
	return population
	


func get_dispatch_size() -> int:
	if is_gas_giant:
		var player_gar : int = garrison.get(GameGlobals.Faction.PLAYER, 0)
		if player_gar < 2: return 0
		return maxi(int(float(player_gar) * GameGlobals.FLEET_SEND_RATIO), 1)
	if population < 2 or engine_flight_active: return 0
	return maxi(int(float(population) * GameGlobals.FLEET_SEND_RATIO), 1)
