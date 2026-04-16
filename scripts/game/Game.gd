# res://scripts/game/Game.gd
extends Node2D

@onready var star_system : StarSystem = $StarSystem
@onready var camera      : Camera2D   = $Camera2D
@onready var hud         : GameHUD    = $UILayer/HUD

const ZOOM_MIN  : float = 0.10
const ZOOM_MAX  : float = 80.00
const ZOOM_STEP : float = 0.14

var _touches          : Dictionary = {}
var _touch_start      : Dictionary = {}
var _touch_start_time : Dictionary = {}
var _touch_on_gui     : Dictionary = {}
var _prev_pinch_dist  : float      = -1.0

const TAP_MAX_MOVE : float = 22.0
const TAP_MAX_TIME : float = 0.40

var _mouse_is_dragging    : bool    = false
var _mouse_last_pos       : Vector2 = Vector2.ZERO
var _mouse_started_on_gui : bool    = false

var _drag_dispatch_finger : int    = -1
var _drag_dispatch_source : Planet = null
var _drag_dispatch_active : bool   = false
var _drag_dispatch_mouse  : bool   = false

const DRAG_DISPATCH_MIN_DIST : float = 40.0

var _long_press_timer : float = 0.0
const LONG_PRESS_TIME : float = 0.28

var _radial_dragging_finger : int  = -1
var _radial_dragging_mouse  : bool = false
var _tracking_planet : Planet = null
var _tracking_star   : Star   = null

const DEVICE_EMULATED : int = -1
const CAMERA_TRACK_SPEED : float = 6.0

var _right_panel_timer : float = 0.0
const RIGHT_PANEL_INTERVAL : float = 0.5


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.set_default_clear_color(Color(0.022, 0.022, 0.078))
	camera.zoom = Vector2(0.45, 0.45); camera.position = Vector2.ZERO
	star_system.process_mode = Node.PROCESS_MODE_PAUSABLE
	star_system.planet_selected.connect(_on_planet_selected)
	star_system.planet_deselected.connect(_on_planet_deselected)
	star_system.source_selected.connect(_on_source_selected)
	star_system.dispatch_cancelled.connect(_on_dispatch_cancelled)
	star_system.fleet_count_changed.connect(_on_fleet_count_changed)
	star_system.game_over.connect(_on_game_over)
	star_system.radial_amount_changed.connect(_on_radial_amount_changed)
	star_system.confirm_dispatch_entered.connect(_on_confirm_dispatch_entered)
	star_system.star_info_selected.connect(_on_star_info_selected)
	star_system.engine_launched.connect(_on_engine_launched)
	hud.back_button_pressed.connect(_on_back_pressed)
	hud.close_panel_pressed.connect(_on_close_panel_pressed)
	hud.dispatch_fleet_pressed.connect(_on_dispatch_fleet_pressed)
	hud.engine_launch_pressed.connect(_on_engine_launch_pressed)
	hud.cancel_dispatch_pressed.connect(_on_cancel_dispatch_pressed)
	hud.restart_pressed.connect(_on_restart_pressed)
	hud.pause_pressed.connect(_on_pause_pressed)
	hud.resume_pressed.connect(_on_resume_pressed)
	hud.next_level_pressed.connect(_on_next_level_pressed)
	hud.planet_focused.connect(_on_planet_focused)
	hud.build_requested.connect(_on_build_requested)
	hud.demolish_requested.connect(_on_demolish_requested)
	hud.cancel_engine_flight_pressed.connect(_on_cancel_engine_flight_pressed)
	star_system.engine_flight_cancelled.connect(_on_engine_flight_cancelled)
	call_deferred("_init_map_panel")
	call_deferred("_focus_player_start")

func _focus_player_start() -> void:
	for p : Planet in star_system.get_all_planets():
		if is_instance_valid(p) and not p.is_gas_giant \
				and p.owner_faction == GameGlobals.Faction.PLAYER:
			camera.position = p.global_position
			_tracking_planet = p
			star_system.select_and_focus(p)
			return

func _init_map_panel() -> void:
	hud.setup_map_panel(star_system.get_stars(), star_system.get_all_planets(), star_system.get_planet_config())

func _process(delta: float) -> void:
	if is_instance_valid(_tracking_planet):
		camera.position = camera.position.lerp(_tracking_planet.global_position, minf(delta * CAMERA_TRACK_SPEED, 1.0))
	elif is_instance_valid(_tracking_star):
		camera.position = camera.position.lerp(_tracking_star.global_position, minf(delta * CAMERA_TRACK_SPEED, 1.0))

	# ★ 節流更新右側面板，避免每幀重建
	if hud.is_right_panel_visible():
		_right_panel_timer += delta
		if _right_panel_timer >= RIGHT_PANEL_INTERVAL:
			_right_panel_timer = 0.0
			hud.update_right_panel(star_system.get_active_fleet_info(), star_system.get_faction_stats())

	if get_tree().paused: _long_press_timer = 0.0; return
	var has_pending : bool = ((_drag_dispatch_finger >= 0 or _drag_dispatch_mouse) \
		and is_instance_valid(_drag_dispatch_source) and not _drag_dispatch_active)
	if has_pending:
		_long_press_timer += delta
		if _long_press_timer >= LONG_PRESS_TIME:
			_drag_dispatch_active = true
			star_system.update_drag_preview(_drag_dispatch_source, _drag_dispatch_source.global_position,
				star_system.get_radial_amount_for(_drag_dispatch_source))
	else: _long_press_timer = 0.0

func _set_pause(value: bool) -> void: get_tree().paused = value

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			_touches[e.index] = e.position; _touch_start[e.index] = e.position
			_touch_start_time[e.index] = Time.get_ticks_msec() / 1000.0
			_touch_on_gui[e.index] = get_viewport().gui_get_hovered_control() != null
			_prev_pinch_dist = -1.0
		else:
			_touches.erase(e.index); _touch_on_gui.erase(e.index)
			if _touches.size() < 2: _prev_pinch_dist = -1.0
	elif event is InputEventScreenDrag:
		_on_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		if event.device == DEVICE_EMULATED: return
		var e := event as InputEventMouseButton
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				if e.pressed: _mouse_started_on_gui = get_viewport().gui_get_hovered_control() != null
				else: _mouse_started_on_gui = false
			MOUSE_BUTTON_WHEEL_UP:   _set_zoom(camera.zoom.x * 1.12)
			MOUSE_BUTTON_WHEEL_DOWN: _set_zoom(camera.zoom.x / 1.12)
	elif event is InputEventMouseMotion:
		if event.device == DEVICE_EMULATED: return
		_on_mouse_motion(event as InputEventMouseMotion)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventMouseButton:
		if event.device == DEVICE_EMULATED: return
		var e := event as InputEventMouseButton
		if e.button_index == MOUSE_BUTTON_LEFT: _on_mouse_left(e)

func _on_screen_touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		if get_tree().paused: return
		var world_pos := _screen_to_world(e.position)
		if star_system.is_in_radial_zone(world_pos):
			_radial_dragging_finger = e.index
			star_system.update_radial_from_world(world_pos); return
		var hit := star_system.find_planet_at(world_pos)
		if hit == null: hit = star_system.find_gas_giant_at(world_pos)
		if hit != null and _is_player_dispatchable(hit) \
				and not star_system.is_dispatching():
			_drag_dispatch_finger = e.index; _drag_dispatch_source = hit
	else:
		_long_press_timer = 0.0
		var is_tap := _is_tap(e.index, e.position)
		if e.index == _radial_dragging_finger:
			_radial_dragging_finger = -1
			_touch_start.erase(e.index); _touch_start_time.erase(e.index); return
		if e.index == _drag_dispatch_finger:
			if _drag_dispatch_active:
				var world_pos := _screen_to_world(e.position)
				if is_instance_valid(_drag_dispatch_source):
					star_system.finish_drag_dispatch(_drag_dispatch_source, world_pos,
						star_system.get_radial_amount_for(_drag_dispatch_source))
				else: star_system.cancel_drag_preview()
			elif is_tap: _process_tap(e.position)
			_drag_dispatch_finger = -1; _drag_dispatch_source = null; _drag_dispatch_active = false
		elif is_tap: _process_tap(e.position)
		_touch_start.erase(e.index); _touch_start_time.erase(e.index)

func _on_screen_drag(e: InputEventScreenDrag) -> void:
	_touches[e.index] = e.position
	if _touch_on_gui.get(e.index, false): return
	if e.index == _radial_dragging_finger:
		star_system.update_radial_from_world(_screen_to_world(e.position)); return
	if _touches.size() == 1:
		if e.index == _drag_dispatch_finger and is_instance_valid(_drag_dispatch_source):
			var world_pos := _screen_to_world(e.position)
			if world_pos.distance_to(_drag_dispatch_source.global_position) >= DRAG_DISPATCH_MIN_DIST:
				_drag_dispatch_active = true
			if _drag_dispatch_active:
				star_system.update_drag_preview(_drag_dispatch_source, world_pos,
					star_system.get_radial_amount_for(_drag_dispatch_source))
			return
		_stop_tracking(); camera.position -= e.relative / camera.zoom
	elif _touches.size() >= 2:
		if _drag_dispatch_active or _drag_dispatch_finger >= 0:
			star_system.cancel_drag_preview()
			_drag_dispatch_active = false; _drag_dispatch_finger = -1; _drag_dispatch_source = null
		if _radial_dragging_finger >= 0: _radial_dragging_finger = -1
		_stop_tracking()
		var keys := _touches.keys()
		var dist := (_touches[keys[0]] as Vector2).distance_to(_touches[keys[1]] as Vector2)
		if _prev_pinch_dist > 0.0 and _prev_pinch_dist > 1.0:
			_set_zoom(camera.zoom.x * (dist / _prev_pinch_dist))
		_prev_pinch_dist = dist

func _is_tap(finger_idx: int, current_pos: Vector2) -> bool:
	if not (_touch_start.has(finger_idx) and _touch_start_time.has(finger_idx)): return false
	return current_pos.distance_to(_touch_start[finger_idx]) < TAP_MAX_MOVE \
		and (Time.get_ticks_msec() / 1000.0 - _touch_start_time[finger_idx]) < TAP_MAX_TIME

func _is_player_dispatchable(planet: Planet) -> bool:
	if planet == null or not is_instance_valid(planet): return false
	if planet.is_gas_giant:
		return planet.garrison.get(GameGlobals.Faction.PLAYER, 0) > 0
	return planet.owner_faction == GameGlobals.Faction.PLAYER \
		and planet.population > 0 and not planet.engine_flight_active

func _on_mouse_left(e: InputEventMouseButton) -> void:
	if e.pressed:
		_mouse_is_dragging = false; _drag_dispatch_active = false; _radial_dragging_mouse = false
		if get_tree().paused: _drag_dispatch_source = null; _drag_dispatch_mouse = false; return
		var world_pos := _screen_to_world(e.position)
		if star_system.is_in_radial_zone(world_pos):
			_radial_dragging_mouse = true; star_system.update_radial_from_world(world_pos); return
		var hit := star_system.find_planet_at(world_pos)
		if hit == null: hit = star_system.find_gas_giant_at(world_pos)
		if hit != null and _is_player_dispatchable(hit) and not star_system.is_dispatching():
			_drag_dispatch_source = hit; _drag_dispatch_mouse = true
		else: _drag_dispatch_source = null; _drag_dispatch_mouse = false
	else:
		_long_press_timer = 0.0
		if _radial_dragging_mouse: _radial_dragging_mouse = false; return
		if _drag_dispatch_mouse:
			if _drag_dispatch_active:
				var world_pos := _screen_to_world(e.position)
				if is_instance_valid(_drag_dispatch_source):
					star_system.finish_drag_dispatch(_drag_dispatch_source, world_pos,
						star_system.get_radial_amount_for(_drag_dispatch_source))
				else: star_system.cancel_drag_preview()
			elif not _mouse_is_dragging: _process_tap(e.position)
			_drag_dispatch_source = null; _drag_dispatch_mouse = false; _drag_dispatch_active = false
		elif not _mouse_is_dragging: _process_tap(e.position)
		_mouse_is_dragging = false

func _on_mouse_motion(e: InputEventMouseMotion) -> void:
	if e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if _mouse_started_on_gui: return
		if _radial_dragging_mouse:
			star_system.update_radial_from_world(_screen_to_world(e.position)); return
		if _drag_dispatch_mouse and is_instance_valid(_drag_dispatch_source):
			var world_pos := _screen_to_world(e.position)
			if world_pos.distance_to(_drag_dispatch_source.global_position) >= DRAG_DISPATCH_MIN_DIST:
				_drag_dispatch_active = true
			if _drag_dispatch_active:
				star_system.update_drag_preview(_drag_dispatch_source, world_pos,
					star_system.get_radial_amount_for(_drag_dispatch_source))
			return
		if e.relative.length() > 4.0: _mouse_is_dragging = true
		_stop_tracking(); camera.position -= e.relative / camera.zoom

func _set_zoom(z: float) -> void:
	camera.zoom = Vector2(clampf(z, ZOOM_MIN, ZOOM_MAX), clampf(z, ZOOM_MIN, ZOOM_MAX))

func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_pos

func _stop_tracking() -> void:
	_tracking_planet = null; _tracking_star = null

func _process_tap(screen_pos: Vector2) -> void:
	if get_tree().paused: return
	var world_pos := _screen_to_world(screen_pos)
	var hit := star_system.find_planet_at(world_pos)
	# ★ 同時搜尋氣態巨星
	if hit == null:
		hit = star_system.find_gas_giant_at(world_pos)

	if hit != null and hit == star_system.selected_planet \
			and star_system._sel_state == StarSystem.SelState.IDLE:
		# ★ 氣態巨星駐軍派遣
		if hit.is_gas_giant:
			if hit.garrison.get(GameGlobals.Faction.PLAYER, 0) > 0:
				var sz := star_system.get_radial_amount()
				if sz < 1: sz = hit.get_dispatch_size()
				if sz > 0:
					star_system.enter_dispatch_mode(hit, sz); return
		elif _is_player_dispatchable(hit):
			var sz := star_system.get_radial_amount()
			if sz < 1: sz = hit.get_dispatch_size()
			star_system.enter_dispatch_mode(hit, sz); return

	star_system.try_select_at(world_pos)
	if is_instance_valid(star_system.selected_planet):
		_tracking_planet = star_system.selected_planet; _tracking_star = null
	elif is_instance_valid(star_system._selected_star):
		_tracking_star = star_system._selected_star; _tracking_planet = null
	else: _stop_tracking()

# ═══ Signals ═══

func _on_planet_selected(planet: Planet) -> void:
	_tracking_planet = planet; _tracking_star = null
	hud.update_dispatch_amount(star_system.get_radial_amount())
	hud.show_planet_info(planet)

func _on_planet_deselected() -> void:
	hud.hide_planet_info(); hud.hide_dispatch_mode()

func _on_source_selected(planet: Planet) -> void:
	hud.show_dispatch_mode(planet)

func _on_dispatch_cancelled() -> void:
	hud.hide_dispatch_mode()

func _on_fleet_count_changed(count: int) -> void:
	hud.update_fleet_counter(count)

func _on_radial_amount_changed(amount: int) -> void:
	hud.update_dispatch_amount(amount)

func _on_confirm_dispatch_entered(target_name: String, amount: int) -> void:
	hud.show_confirm_dispatch(target_name, amount)

# ★ 恆星選取
func _on_star_info_selected(star: Star) -> void:
	_tracking_star = star; _tracking_planet = null
	hud.show_star_info(star)

func _on_game_over(player_won: bool) -> void:
	if player_won: GameGlobals.complete_current_level()
	hud.show_game_over(player_won); _set_pause(true)

func _on_dispatch_fleet_pressed(planet: Planet, sz: int) -> void:
	if planet.is_gas_giant:
		if planet.garrison.get(GameGlobals.Faction.PLAYER, 0) < 1: return
	else:
		if planet.owner_faction != GameGlobals.Faction.PLAYER or planet.population < 1: return
	star_system.enter_dispatch_mode(planet, sz)

func _on_cancel_dispatch_pressed() -> void:
	if star_system._sel_state == StarSystem.SelState.ENGINE_TARGETING \
			or star_system._sel_state == StarSystem.SelState.ENGINE_CONFIRMING:
		star_system.cancel_engine_targeting()
	else:
		star_system.cancel_dispatch()

func _on_close_panel_pressed() -> void: star_system.deselect_all()

func _on_back_pressed() -> void:
	get_tree().paused = false; get_tree().change_scene_to_file("res://scenes/menus/MainMenu.tscn")

func _on_restart_pressed() -> void:
	get_tree().paused = false; get_tree().reload_current_scene()

func _on_pause_pressed() -> void: _set_pause(true); hud.show_pause_overlay()
func _on_resume_pressed() -> void: _set_pause(false); hud.hide_pause_overlay()

func _on_next_level_pressed() -> void:
	GameGlobals.current_level += 1; get_tree().paused = false; get_tree().reload_current_scene()

func _on_planet_focused(planet: Planet) -> void:
	if not is_instance_valid(planet): return
	_tracking_planet = planet; _tracking_star = null

	# ★ 派遣/引擎目標模式下，星圖點擊當作選擇目標
	match star_system._sel_state:
		StarSystem.SelState.DISPATCHING, StarSystem.SelState.CONFIRMING, \
		StarSystem.SelState.ENGINE_TARGETING, StarSystem.SelState.ENGINE_CONFIRMING:
			star_system.try_select_at(planet.global_position)
		_:
			star_system.select_and_focus(planet)

func _on_build_requested(planet: Planet, building_type: int) -> void:
	star_system.try_build(planet, building_type)

func _on_demolish_requested(planet: Planet, building_idx: int) -> void:
	star_system.try_demolish(planet, building_idx)

func _on_engine_launch_pressed(planet: Planet) -> void:
	if not is_instance_valid(planet) or not planet.can_launch_engine(): return
	star_system.enter_engine_targeting(planet)
	hud.show_dispatch_mode(planet, true)

func _on_engine_launched(_planet: Planet, _target: Planet) -> void:
	hud.hide_dispatch_mode()
	hud.hide_planet_info()

func _on_cancel_engine_flight_pressed(planet: Planet) -> void:
	if not is_instance_valid(planet) or not planet.engine_flight_active: return
	star_system.cancel_active_engine_flight(planet)

func _on_engine_flight_cancelled(planet: Planet) -> void:
	if is_instance_valid(planet):
		_tracking_planet = planet; _tracking_star = null
		hud.show_planet_info(planet)
