# res://scripts/game/StarSystem.gd
class_name StarSystem
extends Node2D

class CollisionDebris extends Node2D:
	var _rocks : Array = []
	var _timer : float = 0.0
	var _lifetime : float = 80.0
	var _orbit_star : Node2D = null
	var _has_orbit : bool = false

	func setup(color: Color, radius: float) -> void:
		_has_orbit = false
		var count := clampi(int(radius * 1.8), 10, 50)
		for i in count:
			var ang := randf() * TAU
			var dist := randf_range(radius * 0.2, radius * 1.4)
			_rocks.append({
				"pos": Vector2(cos(ang), sin(ang)) * dist,
				"size": randf_range(1.2, 4.5),
				"drift": Vector2(cos(ang), sin(ang)) * randf_range(0.8, 5.0),
				"c": Color(
					clampf(color.r + randf_range(-0.12, 0.12), 0.0, 1.0),
					clampf(color.g + randf_range(-0.12, 0.12), 0.0, 1.0),
					clampf(color.b + randf_range(-0.12, 0.12), 0.0, 1.0)),
			})

	func setup_orbital(color: Color, radius: float, orbit_center: Vector2,
			orbit_r: float, base_angle: float, star: Node2D = null) -> void:
		_has_orbit = true
		_orbit_star = star
		position = orbit_center
		var base_spd := 48.0 / maxf(orbit_r, 50.0)
		var count := clampi(int(radius * 1.8), 10, 50)
		for i in count:
			_rocks.append({
				"ang": base_angle + randf_range(-0.06, 0.06),
				"r": orbit_r + randf_range(-radius * 0.35, radius * 0.35),
				"orbit_spd": base_spd * randf_range(0.82, 1.18),
				"size": randf_range(1.0, 4.0),
				"c": Color(
					clampf(color.r + randf_range(-0.12, 0.12), 0.0, 1.0),
					clampf(color.g + randf_range(-0.12, 0.12), 0.0, 1.0),
					clampf(color.b + randf_range(-0.12, 0.12), 0.0, 1.0)),
			})

	func _process(delta: float) -> void:
		_timer += delta
		if _timer >= _lifetime: queue_free(); return
		if _has_orbit:
			if is_instance_valid(_orbit_star):
				position = _orbit_star.position
			for r : Dictionary in _rocks:
				r["ang"] += r["orbit_spd"] * delta
		else:
			for r : Dictionary in _rocks:
				r["pos"] += r["drift"] * delta
				r["drift"] *= 0.997
		queue_redraw()

	func _draw() -> void:
		var a := clampf(1.0 - _timer / _lifetime, 0.0, 1.0)
		if _has_orbit:
			for r : Dictionary in _rocks:
				var c : Color = r["c"]
				var pos : Vector2 = Vector2(cos(r["ang"]), sin(r["ang"])) * r["r"]
				draw_circle(pos, r["size"], Color(c.r, c.g, c.b, a * 0.50))
		else:
			for r : Dictionary in _rocks:
				var c : Color = r["c"]
				draw_circle(r["pos"], r["size"], Color(c.r, c.g, c.b, a * 0.50))

signal planet_selected(planet: Planet)
signal planet_deselected()
signal source_selected(planet: Planet)
signal dispatch_cancelled()
signal fleet_launched(from_p: Planet, to_p: Planet, size: int)
signal fleet_count_changed(count: int)
signal game_over(player_won: bool)
signal radial_amount_changed(amount: int)
signal confirm_dispatch_entered(target_name: String, amount: int)
signal star_info_selected(star: Star)
signal engine_launched(planet: Planet, target: Planet)
signal engine_flight_cancelled(planet: Planet)

enum SelState { IDLE, DISPATCHING, CONFIRMING, ENGINE_TARGETING, ENGINE_CONFIRMING }
var _sel_state              : SelState = SelState.IDLE
var _source                 : Planet   = null
var _confirm_target         : Planet   = null
var _dispatch_override_size : int      = -1

var PLANET_CONFIG : Array = []
var _stars         : Array[Star]  = []
var _orbit_lines   : OrbitLines   = null
var _planet_root   : Node2D       = null
var _fleet_root    : Node2D       = null
var _asteroid_root : Node2D       = null
var planets         : Array[Planet] = []
var _all_planets    : Array[Planet] = []
var selected_planet : Planet        = null
var _selected_star  : Star          = null  # ★
var _active_fleets  : Array[Fleet]  = []
var _ai_timer      : float = 0.0
var _ally_ai_timer : float = 0.0
var _ai_interval   : float = GameGlobals.AI_INTERVAL
var _ai_min_pop    : int   = GameGlobals.AI_MIN_POP
var _game_ended    : bool  = false
var _pulse_t       : float = 0.0
var _star_config  : Dictionary = {}
var _belt_configs : Array      = []
var _drag_preview_active     : bool    = false
var _drag_preview_source     : Planet  = null
var _drag_preview_target_pos : Vector2 = Vector2.ZERO
var _drag_preview_size       : int     = 0
var _collision_warmup : float = 0.0
const COLLISION_WARMUP_TIME : float = 0.5
var _missile_shots : Array = []
var _radial_amount : int = 0
var _had_visuals : bool = false
var _reset_population : int = 10
var _engine_source : Planet = null    # 引擎發動來源


func _ready() -> void:
	_apply_mode_config(); _spawn_orbit_lines(); _spawn_stars()
	_spawn_planets(); _spawn_asteroid_belts(); _spawn_fleet_root()

func _apply_mode_config() -> void:
	if GameGlobals.current_mode == GameGlobals.GameMode.STORY:
		var level_data : Dictionary = GameGlobals.get_current_level_data()
		if not level_data.is_empty():
			PLANET_CONFIG = level_data["planets"]
			_ai_interval  = level_data.get("ai_interval", GameGlobals.AI_INTERVAL)
			_ai_min_pop   = level_data.get("ai_min_pop",  GameGlobals.AI_MIN_POP)
			_belt_configs = level_data.get("asteroid_belts", [])
			_reset_population = level_data.get("start_population", 10)
	else:
		if not GameGlobals.versus_config.is_empty():
			PLANET_CONFIG = GameGlobals.versus_config.get("planets", [])
			_ai_interval  = GameGlobals.versus_config.get("ai_interval", GameGlobals.AI_INTERVAL)
			_ai_min_pop   = GameGlobals.versus_config.get("ai_min_pop",  GameGlobals.AI_MIN_POP)
			_belt_configs = GameGlobals.versus_config.get("asteroid_belts", [])
			_reset_population = GameGlobals.versus_config.get("start_pop", 10)
		else:
			PLANET_CONFIG = StoryLevels.DEFAULT_PLANET_CONFIG.duplicate(true)
			_ai_interval  = GameGlobals.AI_INTERVAL
			_ai_min_pop   = GameGlobals.AI_MIN_POP
			_belt_configs = StoryLevels.DEFAULT_ASTEROID_BELTS
			_reset_population = 10
	_star_config = GameGlobals.get_star_system_for_mode()

func _spawn_orbit_lines() -> void:
	_orbit_lines = OrbitLines.new()
	_orbit_lines.name = "OrbitLines"
	add_child(_orbit_lines)

	# ★ 按中心點分組（支援多系統各自中心）
	var center_groups : Dictionary = {}
	for cfg : Dictionary in PLANET_CONFIG:
		if cfg.get("is_satellite", false): continue
		if cfg.get("orbit_star_idx", -1) >= 0: continue
		var center : Vector2 = cfg.get("center", Vector2.ZERO)
		var key := "%d_%d" % [roundi(center.x), roundi(center.y)]
		if not center_groups.has(key):
			center_groups[key] = {"center": center, "radii": []}
		center_groups[key]["radii"].append(float(cfg["orbit_radius"]))

	# 原點組用既有 _orbit_lines
	var default_key := "0_0"
	if center_groups.has(default_key):
		var typed : Array[float] = []
		for r in center_groups[default_key]["radii"]:
			typed.append(float(r))
		_orbit_lines.set_orbits(typed)
		center_groups.erase(default_key)

	# 其餘中心各建一個 OrbitLines
	for key : String in center_groups:
		var data : Dictionary = center_groups[key]
		var ol := OrbitLines.new()
		ol.position = data["center"]
		var typed : Array[float] = []
		for r in data["radii"]:
			typed.append(float(r))
		ol.set_orbits(typed)
		add_child(ol)

func _spawn_stars() -> void:
	var star_defs : Array = _star_config.get("stars", [{"type": Star.StarType.YELLOW_DWARF, "orbit_r": 0.0, "orbit_spd": 0.0, "orbit_ang": 0.0}])
	for i : int in star_defs.size():
		var cfg : Dictionary = star_defs[i]
		var s := Star.new()
		s.name = "Star" if star_defs.size() == 1 else "Star%d" % i
		var center : Vector2 = cfg.get("center", Vector2.ZERO)
		s.setup(cfg.get("type", Star.StarType.YELLOW_DWARF),
			cfg.get("orbit_r", 0.0), cfg.get("orbit_spd", 0.0),
			cfg.get("orbit_ang", 0.0), cfg.get("name", ""), center)
		add_child(s); _stars.append(s)

func _spawn_planets() -> void:
	_planet_root = Node2D.new(); _planet_root.name = "Planets"; add_child(_planet_root)
	for cfg : Dictionary in PLANET_CONFIG:
		var p := Planet.new(); p.setup(cfg); _planet_root.add_child(p); _all_planets.append(p)
		if not p.is_gas_giant: planets.append(p)
	for i : int in _all_planets.size():
		var p : Planet = _all_planets[i]; var cfg : Dictionary = PLANET_CONFIG[i]
		if p.is_satellite:
			var pidx : int = cfg.get("parent_idx", -1)
			if pidx >= 0 and pidx < _all_planets.size(): p.parent_planet = _all_planets[pidx]
		var star_idx : int = cfg.get("orbit_star_idx", -1)
		if star_idx >= 0 and star_idx < _stars.size(): p.orbit_star = _stars[star_idx]
		# ★ center_offset for planets without orbit_star
		p.center_offset = cfg.get("center", Vector2.ZERO)
	for p : Planet in _all_planets:
		if not p.is_satellite: p.initialize_position()
	for p : Planet in _all_planets:
		if p.is_satellite: p.initialize_position()
	_assign_star_orbit_radii()
	for p : Planet in _all_planets:
		if p.is_gas_giant: continue
		if p.owner_faction == GameGlobals.Faction.NEUTRAL: p.population = 0
		else: p.population = _reset_population
	# Debug 玩家初始人口覆蓋
	if GameGlobals.DEBUG_PLAYER_START_POP > 0:
		for p : Planet in _all_planets:
			if p.is_gas_giant: continue
			if p.owner_faction == GameGlobals.Faction.PLAYER:
				p.population = GameGlobals.DEBUG_PLAYER_START_POP

func _assign_star_orbit_radii() -> void:
	var radii_map : Dictionary = {}
	for i : int in _all_planets.size():
		var p : Planet = _all_planets[i]; var cfg : Dictionary = PLANET_CONFIG[i]
		if p.is_satellite: continue
		var star_idx : int = cfg.get("orbit_star_idx", -1)
		if star_idx < 0 or star_idx >= _stars.size(): continue
		if not radii_map.has(star_idx): radii_map[star_idx] = []
		radii_map[star_idx].append(p.orbit_radius)
	for star_idx : int in radii_map:
		var typed : Array[float] = []
		for r : float in radii_map[star_idx]: typed.append(r)
		_stars[star_idx].set_orbit_radii(typed)

func _spawn_asteroid_belts() -> void:
	_asteroid_root = Node2D.new(); _asteroid_root.name = "AsteroidBelts"; add_child(_asteroid_root)
	for bc : Dictionary in _belt_configs:
		var belt := AsteroidBelt.new()
		belt.setup(bc.get("orbit_radius", 300.0), bc.get("width", 28.0), bc.get("count", 60), bc.get("color", Color(0.45, 0.42, 0.37, 0.56)))
		belt.position = bc.get("center", Vector2.ZERO)
		_asteroid_root.add_child(belt)

func _spawn_fleet_root() -> void:
	_fleet_root = Node2D.new(); _fleet_root.name = "Fleets"; add_child(_fleet_root)

func get_stars() -> Array[Star]: return _stars
func get_all_planets() -> Array[Planet]: return _all_planets
func get_planet_config() -> Array: return PLANET_CONFIG

func try_build(planet: Planet, btype: int) -> bool:
	if not is_instance_valid(planet): return false
	if planet.owner_faction != GameGlobals.Faction.PLAYER: return false
	return planet.build(btype)

func try_demolish(planet: Planet, building_idx: int) -> bool:
	if not is_instance_valid(planet): return false
	if planet.owner_faction != GameGlobals.Faction.PLAYER: return false
	if building_idx < 0 or building_idx >= planet.buildings.size(): return false
	planet.demolish_building(building_idx); return true

func find_gas_giant_at(world_pos: Vector2) -> Planet:
	return _find_gas_giant_at(world_pos)

func cancel_active_engine_flight(planet: Planet) -> void:
	if not is_instance_valid(planet) or not planet.engine_flight_active: return
	_abort_planet_engine(planet)
	engine_flight_cancelled.emit(planet)


# ═══ 艦隊資訊 ═══

func get_active_fleet_info() -> Array:
	var result := []
	for f : Fleet in _active_fleets:
		if not is_instance_valid(f): continue
		result.append({
			"from": f.from_planet.planet_name if is_instance_valid(f.from_planet) else "?",
			"to": f.to_planet.planet_name if is_instance_valid(f.to_planet) else "?",
			"size": f.fleet_size,
			"faction": f.faction,
		})
	return result

func get_faction_stats() -> Dictionary:
	var stats := {}
	for fac : int in [GameGlobals.Faction.PLAYER, GameGlobals.Faction.ENEMY,
			GameGlobals.Faction.ALLY, GameGlobals.Faction.NEUTRAL]:
		stats[fac] = {"planets": 0, "population": 0}
	for p : Planet in planets:
		var fac := p.owner_faction
		if stats.has(fac):
			stats[fac]["planets"] += 1
			stats[fac]["population"] += p.population
	return stats


# ═══ 環形選擇器 ═══

func get_radial_amount() -> int: return _radial_amount

func get_radial_amount_for(planet: Planet) -> int:
	if is_instance_valid(selected_planet) and selected_planet == planet and _radial_amount > 0:
		return _radial_amount
	return planet.get_dispatch_size()

func set_radial_amount(amount: int) -> void:
	_radial_amount = amount; radial_amount_changed.emit(amount)
	if _sel_state == SelState.CONFIRMING and is_instance_valid(_confirm_target):
		confirm_dispatch_entered.emit(_confirm_target.planet_name, amount)
	queue_redraw()

func _get_radial_radius(planet: Planet) -> float:
	return maxf(planet.planet_radius * 5.0, 80.0)

func _get_radial_center() -> Planet:
	if _sel_state == SelState.CONFIRMING and is_instance_valid(_confirm_target):
		return _confirm_target
	return null

func _get_radial_pop_source() -> Planet:
	if _sel_state == SelState.CONFIRMING and is_instance_valid(_source): return _source
	if _sel_state == SelState.IDLE and is_instance_valid(selected_planet): return selected_planet
	return null

func is_in_radial_zone(world_pos: Vector2) -> bool:
	var center := _get_radial_center()
	if center == null: return false
	var hit := _find_planet_at(world_pos)
	if hit != null: return false
	return world_pos.distance_to(center.global_position) <= _get_radial_radius(center) + 20.0

func update_radial_from_world(world_pos: Vector2) -> void:
	var center_p := _get_radial_center(); var pop_p := _get_radial_pop_source()
	if center_p == null or pop_p == null: return
	var diff := world_pos - center_p.global_position
	if diff.length() < 5.0: return
	var raw := atan2(diff.y, diff.x)
	var angle := fmod(raw + PI * 0.5 + TAU, TAU)
	var pop := pop_p.population; if pop <= 0: return
	set_radial_amount(clampi(ceili(angle / TAU * float(pop)), 1, pop))

func _init_radial_for(planet: Planet) -> void:
	if planet.is_gas_giant:
		var pg : int = planet.garrison.get(GameGlobals.Faction.PLAYER, 0)
		if pg > 0:
			_radial_amount = maxi(planet.get_dispatch_size(), 1)
		else:
			_radial_amount = 0
	elif planet.owner_faction == GameGlobals.Faction.PLAYER \
			and planet.population > 0 and not planet.engine_flight_active:
		_radial_amount = maxi(planet.get_dispatch_size(), 1)
	else:
		_radial_amount = 0

func is_confirming() -> bool: return _sel_state == SelState.CONFIRMING


# ═══ Per-frame ═══

func _process(delta: float) -> void:
	if _game_ended: return
	_pulse_t += delta
	_ai_timer += delta
	if _ai_timer >= _ai_interval: _ai_timer = 0.0; _ai_act()
	_ally_ai_timer += delta
	if _ally_ai_timer >= _ai_interval * 1.1: _ally_ai_timer = 0.0; _ally_ai_act()
	_process_defense_missiles(delta)
	var i : int = _missile_shots.size() - 1
	while i >= 0:
		_missile_shots[i]["timer"] -= delta
		if _missile_shots[i]["timer"] <= 0.0: _missile_shots.remove_at(i)
		i -= 1
	if _collision_warmup < COLLISION_WARMUP_TIME: _collision_warmup += delta
	else: _check_star_planet_collisions(); _check_planet_collisions()
	var pop_src := _get_radial_pop_source()
	if pop_src != null:
		var dispatchable := pop_src.get_player_dispatchable()
		if _radial_amount > dispatchable:
			_radial_amount = maxi(dispatchable, 0)
	var has_vis := _sel_state != SelState.IDLE or _drag_preview_active \
			or _has_range_visual() or not _missile_shots.is_empty() \
			or _has_radial_visual() or _has_missile_visual() \
			or _has_engine_flight_visual()
	if has_vis or _had_visuals: queue_redraw()
	_had_visuals = has_vis
	# ★ 引擎飛行動力檢查與目標檢查
	_check_engine_flights()

func _has_range_visual() -> bool:
	if _sel_state == SelState.CONFIRMING and is_instance_valid(_source):
		return _source.flight_range > 0.0
	if is_instance_valid(selected_planet) and not selected_planet.is_gas_giant \
			and (selected_planet.owner_faction == GameGlobals.Faction.PLAYER \
				or selected_planet.owner_faction == GameGlobals.Faction.ALLY) \
			and selected_planet.flight_range > 0.0:
		return true
	# ★ 氣態巨星也顯示範圍
	if is_instance_valid(selected_planet) and selected_planet.is_gas_giant \
			and selected_planet.flight_range > 0.0:
		return true
	return false


func _has_radial_visual() -> bool:
	return _get_radial_center() != null and _radial_amount > 0


func _has_missile_visual() -> bool:
	if not is_instance_valid(selected_planet) or selected_planet.is_gas_giant: return false
	if selected_planet.owner_faction != GameGlobals.Faction.PLAYER \
			and selected_planet.owner_faction != GameGlobals.Faction.ALLY:
		return false
	for b : Dictionary in selected_planet.buildings:
		if b["type"] == GameGlobals.BuildingType.DEFENSE_MISSILE: return true
	return false


func _has_engine_flight_visual() -> bool:
	for planet : Planet in _all_planets:
		if is_instance_valid(planet) and planet.engine_flight_active:
			return true
	return false


# ═══ 飛彈 ═══

func _process_defense_missiles(delta: float) -> void:
	for planet : Planet in _all_planets:
		if not is_instance_valid(planet) or planet.is_gas_giant: continue
		if planet.owner_faction == GameGlobals.Faction.NEUTRAL: continue
		for b : Dictionary in planet.buildings:
			if b["type"] != GameGlobals.BuildingType.DEFENSE_MISSILE: continue
			b["timer"] += delta
			if b["timer"] < GameGlobals.MISSILE_FIRE_INTERVAL: continue
			var target_fleet := _find_enemy_fleet_in_range(planet.global_position, GameGlobals.MISSILE_RANGE, planet.owner_faction)
			if target_fleet == null: continue
			b["timer"] = 0.0
			_missile_shots.append({"from": planet.global_position, "to": target_fleet.global_position, "timer": 0.15,
				"color": GameGlobals.FACTION_COLORS.get(planet.owner_faction, Color.WHITE)})
			target_fleet.take_missile_damage(GameGlobals.MISSILE_DAMAGE)

func _find_enemy_fleet_in_range(pos: Vector2, rng: float, fac: int) -> Fleet:
	var best : Fleet = null; var best_d := rng + 1.0
	for f : Fleet in _active_fleets:
		if not is_instance_valid(f): continue
		if GameGlobals.are_hostile(f.faction, fac):
			var d := pos.distance_to(f.global_position)
			if d <= rng and d < best_d: best_d = d; best = f
	return best


# ═══ 碰撞 ═══

func _check_star_planet_collisions() -> void:
	for star : Star in _stars:
		if not is_instance_valid(star): continue
		for planet : Planet in _all_planets.duplicate():
			if not is_instance_valid(planet): continue
			if star.global_position.distance_to(planet.global_position) < star.star_radius + planet.planet_radius:
				_destroy_planet(planet)

func _check_planet_collisions() -> void:
	var pairs : Array = []
	var count := _all_planets.size()
	for idx : int in count:
		var a := _all_planets[idx]
		if not is_instance_valid(a): continue
		for j : int in range(idx + 1, count):
			var b := _all_planets[j]
			if not is_instance_valid(b): continue
			# 正常衛星跳過父子碰撞（引擎飛行中不跳過）
			if not a.engine_flight_active and not b.engine_flight_active:
				if (a.is_satellite and a.parent_planet == b) or (b.is_satellite and b.parent_planet == a):
					continue
			if a.global_position.distance_to(b.global_position) < a.planet_radius + b.planet_radius:
				pairs.append([a, b])
	for pair : Array in pairs:
		if is_instance_valid(pair[0]) and is_instance_valid(pair[1]):
			_resolve_planet_collision(pair[0] as Planet, pair[1] as Planet)

func _resolve_planet_collision(a: Planet, b: Planet) -> void:
	if a.engine_flight_active or b.engine_flight_active:
		_resolve_engine_collision(a, b)
	else:
		var lighter := _get_lighter_planet(a, b)
		if not lighter.engine_flight_active and is_instance_valid(lighter):
			_destroy_planet(lighter)


func _resolve_engine_collision(a: Planet, b: Planet) -> void:
	# 效果 4：星體 → 氣態巨星
	if b.is_gas_giant:
		_spawn_collision_debris(a.global_position, a.base_color, a.planet_radius)
		_destroy_planet(a); return
	if a.is_gas_giant:
		_spawn_collision_debris(b.global_position, b.base_color, b.planet_radius)
		_destroy_planet(b); return

	var a_is_sat := a.is_satellite
	var b_is_sat := b.is_satellite

	if not a_is_sat and not b_is_sat:
		var mid := (a.global_position + b.global_position) * 0.5
		_spawn_collision_debris(mid, a.base_color.lerp(b.base_color, 0.5),
			maxf(a.planet_radius, b.planet_radius) * 1.5)
		_destroy_planet(a); _destroy_planet(b); return

	if a_is_sat and b_is_sat:
		var mid := (a.global_position + b.global_position) * 0.5
		_spawn_collision_debris(mid, a.base_color.lerp(b.base_color, 0.5),
			maxf(a.planet_radius, b.planet_radius))
		_destroy_planet(a); _destroy_planet(b); return

	var satellite := a if a_is_sat else b
	var planet    := b if a_is_sat else a
	_spawn_collision_debris(satellite.global_position, satellite.base_color, satellite.planet_radius * 1.2)
	_destroy_planet(satellite)
	_halve_planet(planet)

func _spawn_collision_debris(pos: Vector2, color: Color, radius: float) -> void:
	var debris := CollisionDebris.new()
	var star := _find_nearest_star(pos)
	if is_instance_valid(star):
		var orbit_center := star.global_position
		var orbit_r := pos.distance_to(orbit_center)
		if orbit_r > 30.0:
			var base_angle := atan2(pos.y - orbit_center.y, pos.x - orbit_center.x)
			debris.setup_orbital(color, radius, orbit_center, orbit_r, base_angle, star)
		else:
			debris.global_position = pos
			debris.setup(color, radius)
	else:
		debris.global_position = pos
		debris.setup(color, radius)
	add_child(debris)

func _halve_planet(planet: Planet) -> void:
	if not is_instance_valid(planet): return
	planet.is_halved = true
	planet.max_planet_hp = maxi(planet.max_planet_hp / 2, 1)
	planet.planet_hp = mini(planet.planet_hp, planet.max_planet_hp)
	planet.max_building_slots = maxi(planet.max_building_slots / 2, 1)
	while planet.buildings.size() > planet.max_building_slots:
		planet.buildings.pop_back()
	if planet.engine_flight_active:
		_abort_planet_engine(planet)
	# 爆炸 + 碎石
	var fx := PlanetExplosion.new()
	fx.global_position = planet.global_position
	fx.setup(Color(1.0, 0.6, 0.1), planet.planet_radius * 0.6)
	add_child(fx)
	_spawn_collision_debris(planet.global_position, planet.base_color, planet.planet_radius)

func _get_lighter_planet(a: Planet, b: Planet) -> Planet:
	if a.is_gas_giant and not b.is_gas_giant: return b
	if b.is_gas_giant and not a.is_gas_giant: return a
	if a.planet_radius < b.planet_radius: return a
	if b.planet_radius < a.planet_radius: return b
	return a if a.population <= b.population else b

func _destroy_planet(planet: Planet) -> void:
	if not is_instance_valid(planet): return
	var fx := PlanetExplosion.new(); fx.global_position = planet.global_position
	fx.setup(planet.base_color, planet.planet_radius); add_child(fx)
	if selected_planet == planet: selected_planet = null; planet_deselected.emit()
	if _source == planet: _clear_source(); _confirm_target = null; _sel_state = SelState.IDLE; dispatch_cancelled.emit()
	if _confirm_target == planet: _confirm_target = null; _sel_state = SelState.DISPATCHING
	for p : Planet in _all_planets.duplicate():
		if is_instance_valid(p) and p != planet and p.parent_planet == planet: _destroy_planet(p)
	planets.erase(planet); _all_planets.erase(planet); planet.queue_free(); _check_game_over()

func _check_engine_flights() -> void:
	for planet : Planet in _all_planets.duplicate():
		if not is_instance_valid(planet) or not planet.engine_flight_active: continue
		# 動力不足
		if planet.get_engine_count() < planet.get_required_engines():
			_abort_planet_engine(planet); continue
		# 目標已消失
		if not is_instance_valid(planet.engine_target):
			_abort_planet_engine(planet); continue

func _find_nearest_star(pos: Vector2) -> Star:
	var best : Star = null; var best_d := INF
	for s : Star in _stars:
		if not is_instance_valid(s): continue
		var d := pos.distance_to(s.global_position)
		if d < best_d: best_d = d; best = s
	return best

func _abort_planet_engine(planet: Planet) -> void:
	if not is_instance_valid(planet): return
	var star := _find_nearest_star(planet.global_position)
	var star_pos := star.global_position if is_instance_valid(star) else Vector2.ZERO
	planet.abort_engine_flight(star_pos, star)


func enter_engine_targeting(planet: Planet) -> void:
	if not is_instance_valid(planet) or not planet.can_launch_engine(): return
	_deselect_current(); _deselect_star(); _clear_source()
	_confirm_target = null; _engine_source = planet
	_sel_state = SelState.ENGINE_TARGETING
	planet.set_dispatch_source(true)
	source_selected.emit(planet); queue_redraw()

func cancel_engine_targeting() -> void:
	var was := _engine_source
	if is_instance_valid(_engine_source):
		_engine_source.set_dispatch_source(false)
	_engine_source = null; _confirm_target = null
	_sel_state = SelState.IDLE
	dispatch_cancelled.emit(); queue_redraw()
	if is_instance_valid(was):
		_deselect_current(); selected_planet = was; was.set_selected(true)
		_init_radial_for(was); planet_selected.emit(was)

func _launch_planet_engine(source: Planet, target: Planet) -> void:
	if not is_instance_valid(source) or not is_instance_valid(target): return
	if not source.can_launch_engine(): return

	# ── 尋找母恆星 ──
	var home_star : Star = null
	var sling_center := Vector2.ZERO

	if is_instance_valid(source.orbit_star):
		home_star = source.orbit_star as Star
		sling_center = home_star.global_position
	elif source.is_satellite and is_instance_valid(source.parent_planet):
		if is_instance_valid(source.parent_planet.orbit_star):
			home_star = source.parent_planet.orbit_star as Star
			sling_center = home_star.global_position
		else:
			home_star = _find_nearest_star(source.parent_planet.global_position)
			sling_center = home_star.global_position if is_instance_valid(home_star) else source.global_position
	else:
		home_star = _find_nearest_star(source.global_position)
		sling_center = home_star.global_position if is_instance_valid(home_star) else source.center_offset

	# ★ 若仍然找不到恆星，使用自身位置作為彈弓中心
	if not is_instance_valid(home_star):
		sling_center = source.global_position

	# ── 分離子衛星 ──
	for p : Planet in _all_planets:
		if is_instance_valid(p) and p.parent_planet == source and p.is_satellite:
			p.parent_planet = null; p.is_satellite = false
			var star := _find_nearest_star(p.global_position)
			p.orbit_star = star
			if is_instance_valid(star):
				var diff := p.global_position - star.global_position
				p.orbit_radius = maxf(diff.length(), 80.0)
				p.orbit_angle = atan2(diff.y, diff.x)
				p.orbit_speed = clampf(48.0 / p.orbit_radius, 0.02, 0.30)

	if source.is_satellite:
		source.parent_planet = null; source.is_satellite = false

	# ── 尋找目標恆星 ──
	var tgt_star : Star = null
	if is_instance_valid(target.orbit_star):
		tgt_star = target.orbit_star as Star
	elif target.is_satellite and is_instance_valid(target.parent_planet) \
			and is_instance_valid(target.parent_planet.orbit_star):
		tgt_star = target.parent_planet.orbit_star as Star
	else:
		tgt_star = _find_nearest_star(target.global_position)

	# ★ 最終回退
	if not is_instance_valid(tgt_star): tgt_star = home_star
	if not is_instance_valid(tgt_star):
		# 實在找不到任何恆星 → 跳過環繞，直飛
		tgt_star = null

	source.launch_engine(target, sling_center, home_star, tgt_star)
	engine_launched.emit(source, target)

# ═══ 繪製 ═══

func _draw() -> void:
	for shot : Dictionary in _missile_shots:
		var alpha := clampf(shot["timer"] / 0.15, 0.0, 1.0)
		var c : Color = shot["color"]
		draw_line(shot["from"], shot["to"], Color(c.r, c.g, c.b, alpha * 0.85), 1.5)

	if _has_radial_visual():
		var center_p := _get_radial_center(); var pop_p := _get_radial_pop_source()
		if center_p != null and pop_p != null: _draw_radial_selector(center_p, pop_p)

	_draw_missile_ranges()

	# ── 射程圈 ──
	var range_planet : Planet = null
	if _drag_preview_active and is_instance_valid(_drag_preview_source):
		range_planet = _drag_preview_source
	elif (_sel_state == SelState.DISPATCHING or _sel_state == SelState.CONFIRMING) and is_instance_valid(_source):
		range_planet = _source
	elif is_instance_valid(selected_planet):
		if selected_planet.is_gas_giant:
			range_planet = selected_planet  # ★ 氣態巨星也顯示範圍
		elif (selected_planet.owner_faction == GameGlobals.Faction.PLAYER \
				or selected_planet.owner_faction == GameGlobals.Faction.ALLY):
			range_planet = selected_planet
	if range_planet != null and range_planet.flight_range > 0.0:
		_draw_range_circle(range_planet.position, range_planet.flight_range,
			range_planet.is_gas_giant)
		if range_planet.owner_faction != GameGlobals.Faction.NEUTRAL \
				and not range_planet.is_gas_giant:
			var relays := get_relay_network(range_planet)
			for relay : Planet in relays:
				var r := relay.flight_range if relay.flight_range > 0.0 else GameGlobals.DEFAULT_FLIGHT_RANGE
				_draw_range_circle(relay.position, r, true)

	# ── 派遣模式提示 ──
	if _sel_state == SelState.DISPATCHING and is_instance_valid(_source):
		for p : Planet in planets:
			if p == _source: continue
			if can_reach(_source, p):
				var pulse := 0.4 + 0.3 * sin(_pulse_t * 2.5 + p.orbit_angle)
				draw_arc(p.position, p.planet_radius + 18.0, 0.0, TAU, 32,
					Color(1.0, 0.92, 0.2, 0.30 * pulse), 1.5)
			else:
				draw_arc(p.position, p.planet_radius + 14.0, 0.0, TAU, 24,
					Color(1.0, 0.20, 0.15, 0.12), 1.0)
		# ★ 氣態巨星目標提示（金色）
		for p : Planet in _all_planets:
			if not p.is_gas_giant or p == _source: continue
			if can_reach(_source, p):
				var pulse := 0.4 + 0.3 * sin(_pulse_t * 2.5)
				draw_arc(p.position, p.planet_radius + 18.0, 0.0, TAU, 32,
					Color(0.85, 0.75, 0.30, 0.25 * pulse), 1.5)

	if _drag_preview_active and is_instance_valid(_drag_preview_source):
		_draw_drag_preview()

	# ── 引擎目標模式提示 ──
	if _sel_state == SelState.ENGINE_TARGETING and is_instance_valid(_engine_source):
		for p : Planet in _all_planets:
			if p == _engine_source or p.is_gas_giant: continue
			if not p.is_gas_giant:
				var pulse := 0.4 + 0.3 * sin(_pulse_t * 2.5 + p.orbit_angle)
				draw_arc(p.position, p.planet_radius + 18.0, 0.0, TAU, 32,
					Color(1.0, 0.55, 0.10, 0.30 * pulse), 1.5)
	if _sel_state == SelState.ENGINE_CONFIRMING and is_instance_valid(_engine_source) \
			and is_instance_valid(_confirm_target):
		var src := _engine_source.position
		var tgt := _confirm_target.position
		var diff := tgt - src
		if diff.length() > 5.0:
			var dir := diff.normalized()
			var lc := Color(1.0, 0.55, 0.10, 0.85)
			draw_line(src, tgt - dir * (_confirm_target.planet_radius + 8.0), lc, 2.5)
			var tip := tgt - dir * (_confirm_target.planet_radius + 8.0)
			draw_colored_polygon(PackedVector2Array([tip,
				tip + dir.rotated(2.5) * 13.0, tip + dir.rotated(-2.5) * 13.0]), lc)
			draw_string(ThemeDB.fallback_font, (src + tgt) * 0.5 + Vector2(6.0, -6.0),
				"引擎發動", HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				Color(1.0, 0.80, 0.20, 0.95))
				
	# ── 引擎飛行路徑 ──
	_draw_engine_flight_paths()


func _draw_engine_flight_paths() -> void:
	for planet : Planet in _all_planets:
		if not is_instance_valid(planet) or not planet.engine_flight_active: continue
		if not is_instance_valid(planet.engine_target): continue
		_draw_one_engine_path(planet)

func _draw_one_engine_path(planet: Planet) -> void:
	var path_c := Color(1.0, 0.55, 0.12, 0.30)
	var orbit_c := Color(1.0, 0.55, 0.12, 0.18)

	if not is_instance_valid(planet.engine_target): return
	var tgt_pos := planet.engine_target.global_position
	var tgt_star_pos := planet._get_engine_target_star_pos()

	match planet.engine_phase:
		0:
			# 母恆星軌道圈
			var home_center := planet._get_sling_center()
			_draw_orbit_ring(home_center, planet._engine_orbit_r, orbit_c)
			if planet._engine_same_system:
				_draw_dashed_line_world(planet.global_position, tgt_pos, path_c, 1.5, 10.0)
			else:
				_draw_dashed_line_world(planet.global_position, tgt_star_pos, path_c, 1.5, 10.0)
				var preview_r := maxf(tgt_star_pos.distance_to(tgt_pos) * 0.6, 120.0)
				_draw_orbit_ring(tgt_star_pos, preview_r, orbit_c)
				_draw_dashed_line_world(tgt_star_pos, tgt_pos, path_c, 1.5, 10.0)
		1:
			_draw_dashed_line_world(planet.global_position, tgt_star_pos, path_c, 1.5, 10.0)
			var preview_r := maxf(tgt_star_pos.distance_to(tgt_pos) * 0.6, 120.0)
			_draw_orbit_ring(tgt_star_pos, preview_r, orbit_c)
			_draw_dashed_line_world(tgt_star_pos, tgt_pos, path_c, 1.5, 10.0)
		2:
			var center := planet.get_engine_orbit_center_phase2()
			var r := planet.get_engine_orbit_r_phase2()
			if r > 10.0:
				_draw_orbit_ring(center, r, Color(1.0, 0.55, 0.12, 0.25))
			_draw_dashed_line_world(planet.global_position, tgt_pos, path_c, 1.5, 10.0)
		3:
			_draw_dashed_line_world(planet.global_position, tgt_pos, path_c, 1.5, 10.0)

func _draw_orbit_ring(center: Vector2, radius: float, color: Color) -> void:
	for idx : int in 36:
		var a1 := float(idx) / 36.0 * TAU
		var a2 := a1 + TAU / 36.0 * 0.55
		draw_arc(center, radius, a1, a2, 4, color, 1.0)

func _draw_dashed_line_world(from: Vector2, to: Vector2, color: Color,
		width: float = 1.5, dash_len: float = 10.0) -> void:
	var diff := to - from
	var dist := diff.length()
	if dist < 1.0: return
	var dir := diff / dist
	var drawn := 0.0
	var on := true
	while drawn < dist:
		var seg := minf(dash_len, dist - drawn)
		if on:
			var p1 := from + dir * drawn
			var p2 := from + dir * (drawn + seg)
			draw_line(p1, p2, color, width)
		drawn += seg
		on = not on

func _draw_confirm_arrow(src: Vector2, tgt: Vector2, tgt_r: float) -> void:
	var diff := tgt - src; if diff.length() < 5.0: return
	var dir := diff.normalized(); var line_end := tgt - dir * (tgt_r + 8.0)
	var lc := Color(0.20, 0.92, 0.38, 0.88)
	draw_line(src, line_end, lc, 2.5)
	draw_colored_polygon(PackedVector2Array([line_end, line_end + dir.rotated(2.5) * 13.0, line_end + dir.rotated(-2.5) * 13.0]), lc)
	var mid := (src + line_end) * 0.5
	draw_string(ThemeDB.fallback_font, mid + Vector2(6.0, -6.0), "> %d" % _radial_amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.95, 0.30, 0.95))

func _draw_drag_preview() -> void:
	var src := _drag_preview_source.position; var tgt := to_local(_drag_preview_target_pos)
	var diff := tgt - src; if diff.length() < 5.0: return
	var world_tgt := world_pos_from_local(tgt)
	var hit := _find_planet_at(world_tgt)
	if hit == null: hit = _find_gas_giant_at(world_tgt)
	var valid_tgt := hit != null and hit != _drag_preview_source
	var in_range := valid_tgt and can_reach(_drag_preview_source, hit)
	var line_c : Color
	if valid_tgt and in_range: line_c = Color(0.20, 0.92, 0.38, 0.88)
	elif valid_tgt: line_c = Color(1.0, 0.30, 0.20, 0.72)
	else: line_c = Color(0.45, 0.68, 1.0, 0.60)
	draw_line(src, tgt, line_c, 2.5)
	var dir := diff.normalized(); var tip := tgt
	if valid_tgt and is_instance_valid(hit): tip = tgt - dir * (hit.planet_radius + 8.0)
	draw_colored_polygon(PackedVector2Array([tip, tip + dir.rotated(2.5) * 13.0,
		tip + dir.rotated(-2.5) * 13.0]), line_c)
	var mid := (src + tgt) * 0.5
	if valid_tgt and not in_range:
		draw_string(ThemeDB.fallback_font, mid + Vector2(6.0, -6.0),
			"超出射程", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.35, 0.25, 0.90))
	else:
		draw_string(ThemeDB.fallback_font, mid + Vector2(6.0, -6.0),
			"> %d" % _drag_preview_size, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			Color(1.0, 0.95, 0.30, 0.95))
	if valid_tgt and in_range and is_instance_valid(hit):
		_draw_radial_preview(hit, _drag_preview_source, _drag_preview_size)

# ★ 輔助：local → world（用於 drag preview 的 hit test）
func world_pos_from_local(lp: Vector2) -> Vector2:
	return global_transform * lp

func _draw_radial_selector(center_planet: Planet, pop_planet: Planet) -> void:
	var center := center_planet.position; var r := _get_radial_radius(center_planet)
	var pop := pop_planet.population; if pop <= 0: return
	var fc : Color = GameGlobals.FACTION_COLORS.get(GameGlobals.Faction.PLAYER, Color.WHITE)
	var frac := clampf(float(_radial_amount) / float(pop), 0.0, 1.0)
	draw_circle(center, r, Color(fc.r, fc.g, fc.b, 0.06))
	if frac > 0.001: _draw_pie(center, r, -PI * 0.5, -PI * 0.5 + frac * TAU, Color(fc.r, fc.g, fc.b, 0.18))
	draw_arc(center, r, 0.0, TAU, 64, Color(fc.r, fc.g, fc.b, 0.35), 2.0)
	if frac > 0.001 and frac < 0.999:
		var end_a := -PI * 0.5 + frac * TAU
		draw_line(center, center + Vector2(cos(end_a), sin(end_a)) * r, Color(fc.r, fc.g, fc.b, 0.45), 1.5)
	var label_dir : Vector2
	if frac > 0.001: label_dir = Vector2(cos(-PI * 0.5 + frac * TAU * 0.5), sin(-PI * 0.5 + frac * TAU * 0.5))
	else: label_dir = Vector2(-1.0, 0.0)
	draw_string(ThemeDB.fallback_font, center + label_dir * (r * 0.55) + Vector2(-12.0, 6.0), str(_radial_amount), HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(fc.r, fc.g, fc.b, 0.95))

func _draw_radial_preview(target: Planet, source: Planet, amount: int) -> void:
	var center := target.position; var r := _get_radial_radius(target)
	var pop := source.population; if pop <= 0: return
	var fc : Color = GameGlobals.FACTION_COLORS.get(GameGlobals.Faction.PLAYER, Color.WHITE)
	var frac := clampf(float(amount) / float(pop), 0.0, 1.0)
	draw_circle(center, r, Color(fc.r, fc.g, fc.b, 0.04))
	if frac > 0.001: _draw_pie(center, r, -PI * 0.5, -PI * 0.5 + frac * TAU, Color(fc.r, fc.g, fc.b, 0.12))
	draw_arc(center, r, 0.0, TAU, 64, Color(fc.r, fc.g, fc.b, 0.25), 1.5)

func _draw_pie(center: Vector2, radius: float, start: float, end_angle: float, color: Color) -> void:
	var pts := PackedVector2Array(); pts.append(center)
	const SEGS : int = 48; var span := end_angle - start
	for idx : int in SEGS + 1:
		pts.append(center + Vector2(cos(start + float(idx) / float(SEGS) * span), sin(start + float(idx) / float(SEGS) * span)) * radius)
	draw_colored_polygon(pts, color)

func _draw_missile_ranges() -> void:
	if not is_instance_valid(selected_planet) or selected_planet.is_gas_giant: return
	if selected_planet.owner_faction != GameGlobals.Faction.PLAYER \
			and selected_planet.owner_faction != GameGlobals.Faction.ALLY:
		return
	var mc := 0
	for b : Dictionary in selected_planet.buildings:
		if b["type"] == GameGlobals.BuildingType.DEFENSE_MISSILE: mc += 1
	if mc <= 0: return
	var c := Color(0.95, 0.60, 0.15, 0.22)
	for idx : int in 40:
		var a1 := float(idx * 2) / 80.0 * TAU
		var a2 := a1 + (TAU / 80.0) * 0.7
		draw_arc(selected_planet.position, GameGlobals.MISSILE_RANGE, a1, a2, 5, c, 1.5)

func _draw_range_circle(center: Vector2, radius: float, is_relay: bool = false) -> void:
	var alpha := 0.14 if is_relay else 0.28
	var width := 1.0 if is_relay else 1.5
	var c : Color
	if is_relay: c = Color(0.30, 0.80, 0.50, alpha)
	else: c = Color(0.35, 0.65, 1.0, alpha)
	for idx : int in 48:
		var a1 := float(idx * 2) / 96.0 * TAU; var a2 := a1 + (TAU / 96.0) * 0.7
		draw_arc(center, radius, a1, a2, 5, c, width)


# ═══ 中繼範圍系統 ═══

func can_reach(source: Planet, target: Planet) -> bool:
	if source.flight_range <= 0.0: return true
	if source.global_position.distance_to(target.global_position) <= source.flight_range:
		return true
	var visited : Dictionary = {}; var queue : Array = []
	visited[source.get_instance_id()] = true
	for p : Planet in _all_planets:
		if p == source or not is_instance_valid(p): continue
		if visited.has(p.get_instance_id()): continue
		if source.global_position.distance_to(p.global_position) > source.flight_range: continue
		if _is_valid_relay(p, source.owner_faction):
			visited[p.get_instance_id()] = true; queue.append(p)
	while not queue.is_empty():
		var current : Planet = queue.pop_front()
		var rng := current.flight_range if current.flight_range > 0.0 else GameGlobals.DEFAULT_FLIGHT_RANGE
		if current.global_position.distance_to(target.global_position) <= rng:
			return true
		for p : Planet in _all_planets:
			if visited.has(p.get_instance_id()) or not is_instance_valid(p): continue
			if p == target: continue
			if current.global_position.distance_to(p.global_position) > rng: continue
			if _is_valid_relay(p, source.owner_faction):
				visited[p.get_instance_id()] = true; queue.append(p)
	return false

func _is_valid_relay(planet: Planet, source_faction: int) -> bool:
	if planet.is_gas_giant: return source_faction != GameGlobals.Faction.NEUTRAL
	return GameGlobals.are_allied(planet.owner_faction, source_faction)

func get_relay_network(source: Planet) -> Array[Planet]:
	var result : Array[Planet] = []
	if source.flight_range <= 0.0: return result
	var visited : Dictionary = {}; var queue : Array = []
	visited[source.get_instance_id()] = true
	for p : Planet in _all_planets:
		if p == source or not is_instance_valid(p): continue
		if visited.has(p.get_instance_id()): continue
		if source.global_position.distance_to(p.global_position) > source.flight_range: continue
		if _is_valid_relay(p, source.owner_faction):
			visited[p.get_instance_id()] = true; queue.append(p); result.append(p)
	while not queue.is_empty():
		var current : Planet = queue.pop_front()
		var rng := current.flight_range if current.flight_range > 0.0 else GameGlobals.DEFAULT_FLIGHT_RANGE
		for p : Planet in _all_planets:
			if visited.has(p.get_instance_id()) or not is_instance_valid(p): continue
			if current.global_position.distance_to(p.global_position) > rng: continue
			if _is_valid_relay(p, source.owner_faction):
				visited[p.get_instance_id()] = true; queue.append(p); result.append(p)
	return result


# ═══ 輸入 ═══

func try_select_at(world_pos: Vector2) -> void:
	if _game_ended: return
	var hit := _find_planet_at(world_pos)
	if hit == null: hit = _find_gas_giant_at(world_pos)
	if hit != null:
		match _sel_state:
			SelState.IDLE:                _handle_idle_tap(hit)
			SelState.DISPATCHING:         _handle_dispatch_tap(hit)
			SelState.CONFIRMING:          _handle_confirm_tap(hit)
			SelState.ENGINE_TARGETING:    _handle_engine_targeting_tap(hit)
			SelState.ENGINE_CONFIRMING:   _handle_engine_confirming_tap(hit)
		return
	var star_hit := _find_star_at(world_pos)
	if star_hit != null:
		_deselect_current(); _deselect_star()
		_selected_star = star_hit; star_hit.set_selected(true)
		star_info_selected.emit(star_hit)
		if _sel_state != SelState.IDLE:
			_clear_source()
			if is_instance_valid(_engine_source): _engine_source.set_dispatch_source(false)
			_engine_source = null; _confirm_target = null; _sel_state = SelState.IDLE
			dispatch_cancelled.emit()
		return
	match _sel_state:
		SelState.IDLE:                _handle_idle_tap(null)
		SelState.DISPATCHING:         _handle_dispatch_tap(null)
		SelState.CONFIRMING:          _handle_confirm_tap(null)
		SelState.ENGINE_TARGETING:    cancel_engine_targeting()
		SelState.ENGINE_CONFIRMING:   cancel_engine_targeting()

func _handle_engine_targeting_tap(hit: Planet) -> void:
	# 氣態巨星不可作為引擎目標
	if hit == null or hit.is_gas_giant or hit == _engine_source:
		cancel_engine_targeting(); return
	_confirm_target = hit
	_sel_state = SelState.ENGINE_CONFIRMING
	selected_planet = hit; hit.set_selected(true)
	planet_selected.emit(hit)
	confirm_dispatch_entered.emit(hit.planet_name, 0); queue_redraw()

func _handle_engine_confirming_tap(hit: Planet) -> void:
	if hit == _confirm_target:
		# 確認發動
		if is_instance_valid(_engine_source) and is_instance_valid(_confirm_target):
			_launch_planet_engine(_engine_source, _confirm_target)
		if is_instance_valid(_engine_source): _engine_source.set_dispatch_source(false)
		_engine_source = null; _confirm_target = null; _sel_state = SelState.IDLE
		dispatch_cancelled.emit()
		_deselect_current()
		planet_deselected.emit()
		queue_redraw()
	else:
		cancel_engine_targeting()

func _handle_idle_tap(hit: Planet) -> void:
	_deselect_current(); _deselect_star()
	if hit == null: planet_deselected.emit(); return
	selected_planet = hit; hit.set_selected(true)
	if not hit.is_gas_giant: _init_radial_for(hit)
	else: _radial_amount = 0
	planet_selected.emit(hit)

func _handle_dispatch_tap(hit: Planet) -> void:
	if hit == null or hit == _source:
		cancel_dispatch(); return
	if is_instance_valid(_source) and not can_reach(_source, hit): return
	_confirm_target = hit; _sel_state = SelState.CONFIRMING
	if _dispatch_override_size > 0: _radial_amount = mini(_dispatch_override_size, _source.get_player_dispatchable())
	elif _radial_amount < 1: _radial_amount = _source.get_dispatch_size()
	selected_planet = hit; hit.set_selected(true)
	planet_selected.emit(hit)
	confirm_dispatch_entered.emit(hit.planet_name, _radial_amount); queue_redraw()

func _handle_confirm_tap(hit: Planet) -> void:
	if hit == _confirm_target: _do_dispatch_confirmed()
	else: cancel_dispatch()

func _do_dispatch_confirmed() -> void:
	if not is_instance_valid(_source) or not is_instance_valid(_confirm_target): cancel_dispatch(); return
	var size := _radial_amount; if size < 1: size = _source.get_dispatch_size()
	_do_dispatch(_source, _confirm_target, size)
	var target := _confirm_target
	_confirm_target = null; _dispatch_override_size = -1
	_clear_source(); _sel_state = SelState.IDLE; dispatch_cancelled.emit()
	_deselect_current()
	selected_planet = target; target.set_selected(true)
	_init_radial_for(target); planet_selected.emit(target); queue_redraw()


# ═══ 派遣 API ═══

func enter_dispatch_mode(planet: Planet, dispatch_size: int = -1) -> void:
	if planet.is_gas_giant:
		if planet.garrison.get(GameGlobals.Faction.PLAYER, 0) < 1: return
	else:
		if planet.owner_faction != GameGlobals.Faction.PLAYER or planet.population < 1: return
	if planet.engine_flight_active: return
	_deselect_current(); _deselect_star(); _clear_source(); _confirm_target = null
	_source = planet; _dispatch_override_size = dispatch_size; _sel_state = SelState.DISPATCHING
	planet.set_dispatch_source(true); source_selected.emit(planet); queue_redraw()

func cancel_dispatch() -> void:
	var was_source := _source
	_clear_source(); _confirm_target = null; _sel_state = SelState.IDLE; _dispatch_override_size = -1
	dispatch_cancelled.emit(); queue_redraw()
	if is_instance_valid(was_source):
		_deselect_current(); selected_planet = was_source; was_source.set_selected(true)
		_init_radial_for(was_source); planet_selected.emit(was_source)
	else: _deselect_current(); planet_deselected.emit()

func deselect_all() -> void:
	if _sel_state != SelState.IDLE:
		_clear_source()
		if is_instance_valid(_engine_source): _engine_source.set_dispatch_source(false)
		_engine_source = null; _confirm_target = null; _sel_state = SelState.IDLE
		_dispatch_override_size = -1; dispatch_cancelled.emit()
	_deselect_current(); _deselect_star(); _radial_amount = 0; planet_deselected.emit(); queue_redraw()


# ═══ 拖曳 ═══

func update_drag_preview(source: Planet, world_pos: Vector2, size: int) -> void:
	_drag_preview_active = true; _drag_preview_source = source
	_drag_preview_target_pos = world_pos; _drag_preview_size = size; queue_redraw()

func finish_drag_dispatch(source: Planet, world_pos: Vector2, size: int) -> void:
	_drag_preview_active = false; queue_redraw()
	if not is_instance_valid(source): return
	# ★ 檢查來源是否可派遣
	if source.is_gas_giant:
		if source.garrison.get(GameGlobals.Faction.PLAYER, 0) < 1: return
	else:
		if source.owner_faction != GameGlobals.Faction.PLAYER or source.population < 1: return
	var hit := _find_planet_at(world_pos)
	if hit == null: hit = _find_gas_giant_at(world_pos)
	if hit != null and hit != source and can_reach(source, hit):
		_source = source; source.set_dispatch_source(true)
		_confirm_target = hit; _radial_amount = size; _sel_state = SelState.CONFIRMING
		selected_planet = hit; hit.set_selected(true)
		planet_selected.emit(hit); source_selected.emit(source)
		confirm_dispatch_entered.emit(hit.planet_name, size); queue_redraw(); return
	_deselect_current(); selected_planet = source; source.set_selected(true)
	_init_radial_for(source); planet_selected.emit(source)

func cancel_drag_preview() -> void: _drag_preview_active = false; queue_redraw()

func is_dispatching() -> bool:
	return _sel_state == SelState.DISPATCHING or _sel_state == SelState.CONFIRMING \
		or _sel_state == SelState.ENGINE_TARGETING or _sel_state == SelState.ENGINE_CONFIRMING

func find_planet_at(world_pos: Vector2) -> Planet: return _find_planet_at(world_pos)

func select_and_focus(planet: Planet) -> void:
	if not is_instance_valid(planet): return
	_deselect_current(); _deselect_star()
	selected_planet = planet; planet.set_selected(true)
	if not planet.is_gas_giant: _init_radial_for(planet)
	else: _radial_amount = 0
	planet_selected.emit(planet)


# ═══ 內部 ═══

func _find_planet_at(world_pos: Vector2) -> Planet:
	for p : Planet in planets:
		if p.hit_test(world_pos): return p
	return null

# ★ 分開搜尋氣態巨星
func _find_gas_giant_at(world_pos: Vector2) -> Planet:
	for p : Planet in _all_planets:
		if p.is_gas_giant and p.hit_test(world_pos): return p
	return null

# ★ 搜尋恆星
func _find_star_at(world_pos: Vector2) -> Star:
	for s : Star in _stars:
		if is_instance_valid(s) and s.hit_test(world_pos): return s
	return null

func _deselect_current() -> void:
	if selected_planet != null: selected_planet.set_selected(false); selected_planet = null
	queue_redraw()

func _deselect_star() -> void:
	if _selected_star != null: _selected_star.set_selected(false); _selected_star = null

func _clear_source() -> void:
	if _source != null: _source.set_dispatch_source(false); _source = null


# ═══ 艦隊 ═══

func _do_dispatch(from: Planet, to: Planet, override_size: int = -1) -> void:
	if from.flight_range > 0.0 and not can_reach(from, to): return

	var faction : int
	var max_pop : int

	if from.is_gas_giant:
		faction = GameGlobals.Faction.PLAYER
		max_pop = from.garrison.get(faction, 0)
	else:
		faction = from.owner_faction
		max_pop = from.population

	var size : int
	if override_size > 0: size = mini(override_size, max_pop)
	else: size = from.get_dispatch_size()
	if size < 1: return

	if from.is_gas_giant:
		from.remove_garrison(faction, size)
	else:
		from.population -= size

	var fleet := Fleet.new(); _fleet_root.add_child(fleet)
	fleet.launch(from, to, size, faction, _stars)
	fleet.arrived.connect(_on_fleet_arrived)
	fleet.tree_exiting.connect(func() -> void:
		if _active_fleets.has(fleet): _active_fleets.erase(fleet); fleet_count_changed.emit(_active_fleets.size()))
	_active_fleets.append(fleet)
	fleet_launched.emit(from, to, size); fleet_count_changed.emit(_active_fleets.size())


func _on_fleet_arrived(fleet: Fleet) -> void:
	if not is_instance_valid(fleet): return
	_resolve_combat(fleet); _active_fleets.erase(fleet); fleet.queue_free()
	fleet_count_changed.emit(_active_fleets.size()); _check_game_over()

func _resolve_combat(fleet: Fleet) -> void:
	var target := fleet.to_planet
	if not is_instance_valid(target): return
	var attack := fleet.fleet_size
	if attack <= 0: return

	# ★ 氣態巨星 → 駐紮系統
	if target.is_gas_giant:
		_resolve_gas_giant_arrival(fleet); return

	# ── 友軍增援（可超過人口上限）──
	if GameGlobals.are_allied(fleet.faction, target.owner_faction):
		target.population += attack; return

	# ── 中立星球直接佔領 ──
	if target.owner_faction == GameGlobals.Faction.NEUTRAL:
		target.owner_faction = fleet.faction
		target.population += attack
		target.restore_hp()
		target._growth_acc = 0.0; return

	# ── 敵對戰鬥 ──
	var remaining := attack
	if target.population > 0:
		var pop_dmg := mini(remaining, target.population)
		target.population -= pop_dmg; remaining -= pop_dmg
	if remaining <= 0: return
	if target.buildings.size() >= target.max_building_slots and target.has_buildings():
		var bi := target.get_weakest_building_index()
		remaining = target.damage_building(bi, remaining)
		if remaining <= 0: return
	target.damage_hp(remaining)
	if target.planet_hp <= 0:
		target.owner_faction = fleet.faction
		target.buildings.clear()
		target.restore_hp()
		target.population = maxi(remaining / 3, 1)
		target._growth_acc = 0.0

func _resolve_gas_giant_arrival(fleet: Fleet) -> void:
	var target := fleet.to_planet
	var remaining := fleet.fleet_size
	if remaining <= 0: return

	# 收集敵對駐軍陣營
	var hostile_facs : Array = []
	for fac : int in target.garrison.keys():
		if GameGlobals.are_hostile(fleet.faction, fac):
			hostile_facs.append(fac)

	# 依駐軍人數由少到多排序，逐一戰鬥
	hostile_facs.sort_custom(func(a: int, b: int) -> bool:
		return target.garrison.get(a, 0) < target.garrison.get(b, 0))

	for fac : int in hostile_facs:
		if remaining <= 0: break
		var def_count : int = target.garrison.get(fac, 0)
		if def_count <= 0: continue
		var killed := mini(remaining, def_count)
		target.garrison[fac] = target.garrison[fac] - killed
		remaining -= killed
		if target.garrison.get(fac, 0) <= 0:
			target.garrison.erase(fac)

	# 殘餘部隊加入駐軍
	if remaining > 0:
		target.add_garrison(fleet.faction, remaining)

# ═══ AI ═══

func _ai_act() -> void:
	if _game_ended: return
	_ai_faction_act(GameGlobals.Faction.ENEMY)

func _ally_ai_act() -> void:
	if _game_ended: return
	_ai_faction_act(GameGlobals.Faction.ALLY)

func _ai_faction_act(fac: int) -> void:
	_ai_try_build(fac)
	var srcs : Array[Planet] = []
	for p : Planet in planets:
		if p.owner_faction == fac and p.get_dispatch_size() >= 1 and p.population > _ai_min_pop: srcs.append(p)
	if srcs.is_empty(): return
	var src := srcs[randi() % srcs.size()]
	var tgts : Array[Planet] = []
	for p : Planet in planets:
		if not GameGlobals.are_allied(p.owner_faction, fac) and can_reach(src, p): tgts.append(p)
	if tgts.is_empty(): return
	tgts.sort_custom(func(a: Planet, b: Planet) -> bool: return a.population < b.population)
	_do_dispatch(src, tgts[mini(randi() % 2, tgts.size() - 1)])

func _ai_try_build(fac: int) -> void:
	for p : Planet in planets:
		if p.owner_faction != fac or p.get_empty_slots() <= 0: continue
		var has_factory := false
		var has_missile := false
		for b : Dictionary in p.buildings:
			if b["type"] == GameGlobals.BuildingType.POP_FACTORY: has_factory = true
			if b["type"] == GameGlobals.BuildingType.DEFENSE_MISSILE: has_missile = true

		# ★ 優先：沒有工廠就建工廠
		if not has_factory and p.can_build(GameGlobals.BuildingType.POP_FACTORY):
			var ok := p.build(GameGlobals.BuildingType.POP_FACTORY)
			#print("[AI Build] fac=%d planet=%s POP_FACTORY ok=%s pop=%d buildings=%d/%d" \
				#% [fac, p.planet_name, ok, p.population, p.buildings.size(), p.max_building_slots])
			if ok: return

		# ★ 其次：沒有飛彈就建飛彈
		if not has_missile and p.can_build(GameGlobals.BuildingType.DEFENSE_MISSILE):
			var ok := p.build(GameGlobals.BuildingType.DEFENSE_MISSILE)
			#print("[AI Build] fac=%d planet=%s DEFENSE_MISSILE ok=%s pop=%d buildings=%d/%d" \
				#% [fac, p.planet_name, ok, p.population, p.buildings.size(), p.max_building_slots])
			if ok: return

		# ★ 再多一座工廠
		if p.can_build(GameGlobals.BuildingType.POP_FACTORY):
			var ok := p.build(GameGlobals.BuildingType.POP_FACTORY)
			#print("[AI Build] fac=%d planet=%s extra_FACTORY ok=%s pop=%d buildings=%d/%d" \
				#% [fac, p.planet_name, ok, p.population, p.buildings.size(), p.max_building_slots])
			if ok: return

	# ★ 沒有任何星球可建造時也印一行
	#print("[AI Build] fac=%d — nothing to build" % fac)


# ═══ 勝負 ═══

func _check_game_over() -> void:
	if _game_ended: return
	var has_player := false
	var has_enemy := false
	for p : Planet in planets:
		match p.owner_faction:
			GameGlobals.Faction.PLAYER: has_player = true
			GameGlobals.Faction.ALLY:   has_player = true
			GameGlobals.Faction.ENEMY:  has_enemy = true
	# ★ 氣態巨星駐軍也算
	for p : Planet in _all_planets:
		if not p.is_gas_giant: continue
		for fac : int in p.garrison:
			if p.garrison[fac] <= 0: continue
			if fac == GameGlobals.Faction.PLAYER or fac == GameGlobals.Faction.ALLY:
				has_player = true
			elif fac == GameGlobals.Faction.ENEMY:
				has_enemy = true
	for f : Fleet in _active_fleets:
		if not is_instance_valid(f): continue
		if f.faction == GameGlobals.Faction.PLAYER or f.faction == GameGlobals.Faction.ALLY:
			has_player = true
		elif f.faction == GameGlobals.Faction.ENEMY:
			has_enemy = true
	if not has_enemy:
		_game_ended = true; game_over.emit(true)
	elif not has_player:
		_game_ended = true; game_over.emit(false)
