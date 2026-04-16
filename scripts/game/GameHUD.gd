# res://scripts/game/GameHUD.gd
class_name GameHUD
extends Control

signal back_button_pressed()
signal close_panel_pressed()
signal dispatch_fleet_pressed(planet: Planet, size: int)
signal cancel_dispatch_pressed()
signal restart_pressed()
signal pause_pressed()
signal resume_pressed()
signal next_level_pressed()
signal planet_focused(planet: Planet)
signal build_requested(planet: Planet, building_type: int)
signal demolish_requested(planet: Planet, building_idx: int)
signal engine_launch_pressed(planet: Planet)
signal cancel_engine_targeting_pressed()
signal cancel_engine_flight_pressed(planet: Planet)

var _btn_pause         : Button         = null
var _dispatch_bar      : PanelContainer = null
var _dispatch_lbl      : Label          = null
var _level_info_lbl    : Label          = null
var _msg_lbl           : Label          = null

var _info_panel        : PanelContainer = null
var _left_grid         : GridContainer  = null
var _right_grid        : GridContainer  = null

var _planet_name_lbl   : Label    = null
var _hp_bar_bg         : ColorRect = null
var _hp_bar_fill       : ColorRect = null
var _hp_text_lbl       : Label    = null
var _owner_lbl         : Label    = null
var _pop_lbl           : Label    = null

var _building_section    : VBoxContainer = null
var _buildings_title_lbl : Label         = null
var _building_slot_row   : HBoxContainer = null
var _building_slot_btns  : Array         = []
var _last_building_count : int           = -1

var _btn_build_factory : Button = null
var _btn_build_missile : Button = null
var _btn_left_3        : Button = null
var _btn_left_4        : Button = null

var _btn_dispatch      : Button = null
var _btn_cancel_disp   : Button = null
var _btn_right_3       : Button = null
#var _btn_right_4       : Button = null
var _btn_cancel_engine : Button = null

var _build_mode_active  : bool = false
var _build_target_slot  : int  = -1
var _pending_build_type : int  = -1

var _game_over_ctrl      : Control       = null
var _game_over_title_lbl : Label         = null
var _game_over_sub_lbl   : Label         = null
var _game_over_btn_col   : VBoxContainer = null
var _pause_overlay       : Control       = null

var _map_toggle_btn  : Button         = null
var _map_panel       : PanelContainer = null
var _map_content     : VBoxContainer  = null
var _map_expanded    : bool           = false
var _map_star_groups : Array          = []

var _right_toggle_btn : Button         = null
var _right_panel      : PanelContainer = null
var _right_content    : VBoxContainer  = null
var _right_expanded   : bool           = false
var _right_tab        : int            = 0
var _right_tab_btns   : Array          = []

const SIDE_PANEL_W : float = 210.0
const TOGGLE_W     : float = 60.0

var _current_planet          : Planet = null
var _current_star            : Star   = null
var _panel_tween             : Tween  = null
var _current_dispatch_amount : int    = 0
var _confirm_target_name     : String = ""
var _bottom_visible          : bool   = false

var _btn_build_engine  : Button = null
var _btn_engine_launch : Button = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_pause_button(); _build_level_info(); _build_msg_label()
	_build_dispatch_bar()
	_build_info_panel(); _build_left_grid(); _build_right_grid()
	_build_map_toggle(); _build_right_toggle()
	_build_pause_overlay(); _build_game_over_overlay()
	_set_bottom_visible(false)
	_dispatch_bar.visible = false; _game_over_ctrl.visible = false
	_pause_overlay.visible = false


func _process(_delta: float) -> void:
	if not _bottom_visible: return
	if is_instance_valid(_current_star):
		_left_grid.visible = false; _right_grid.visible = false
		return
	if not is_instance_valid(_current_planet): return
	var p := _current_planet
	var in_disp := _dispatch_bar.visible

	# ═══ 氣態巨星 ═══
	if p.is_gas_giant:
		var total_gar := p.get_total_garrison()
		var player_gar : int = p.garrison.get(GameGlobals.Faction.PLAYER, 0)
		_owner_lbl.text = "氣態巨星"
		_owner_lbl.add_theme_color_override("font_color", Color(0.85, 0.75, 0.30))
		if total_gar > 0:
			var parts : PackedStringArray = []
			for fac : int in p.garrison:
				if p.garrison[fac] <= 0: continue
				var fname : String = GameGlobals.FACTION_NAMES.get(fac, "?")
				parts.append("%s %d" % [fname, p.garrison[fac]])
			_pop_lbl.text = "駐軍 " + " / ".join(parts) + "  射程 %d" % int(p.flight_range)
		else:
			_pop_lbl.text = "中繼射程 %d" % int(p.flight_range)
		_hp_bar_bg.visible = false; _hp_bar_fill.visible = false; _hp_text_lbl.visible = false
		_building_section.visible = false
		_left_grid.visible = false

		# ★ 右側按鈕：駐軍派遣
		var show_dispatch : bool = player_gar > 0 and not in_disp
		_set_right_btn_state(_btn_dispatch, show_dispatch)
		if show_dispatch:
			_btn_dispatch.text = "▶\n%d" % _current_dispatch_amount
		_set_right_btn_state(_btn_engine_launch, false)
		_set_right_btn_state(_btn_cancel_disp, in_disp)
		if in_disp: _btn_cancel_disp.text = "✕"
		_set_right_btn_state(_btn_cancel_engine, false)
		_right_grid.visible = show_dispatch or in_disp

		if in_disp and _confirm_target_name != "":
			_dispatch_lbl.text = "派遣 %d → %s（點選確認）" % [_current_dispatch_amount, _confirm_target_name]
		_update_map_labels()
		return

	# ═══ 普通星球 ═══
	var fc : Color = GameGlobals.FACTION_COLORS.get(p.owner_faction, Color.GRAY)
	_owner_lbl.text = GameGlobals.FACTION_NAMES.get(p.owner_faction, "未知")
	_owner_lbl.add_theme_color_override("font_color", fc.lightened(0.22))
	_pop_lbl.text = "人口  %d / %d" % [p.population, p.max_population]
	if _hp_bar_fill != null:
		if p.max_planet_hp > 0:
			var ratio := clampf(float(p.planet_hp) / float(p.max_planet_hp), 0.0, 1.0)
			_hp_bar_fill.anchor_right = ratio
			if ratio > 0.5: _hp_bar_fill.color = Color(0.25, 0.85, 0.30, 0.90)
			elif ratio > 0.25: _hp_bar_fill.color = Color(0.90, 0.80, 0.15, 0.90)
			else: _hp_bar_fill.color = Color(0.95, 0.25, 0.20, 0.90)
			_hp_text_lbl.text = "%d/%d" % [p.planet_hp, p.max_planet_hp]
			_hp_bar_bg.visible = true; _hp_bar_fill.visible = true; _hp_text_lbl.visible = true
		else:
			_hp_bar_bg.visible = false; _hp_bar_fill.visible = false; _hp_text_lbl.visible = false
	if _building_section != null:
		if p.max_building_slots > 0:
			_building_section.visible = true
			if p.buildings.size() != _last_building_count: _rebuild_buildings_ui()
			else: _update_building_slots(); _buildings_title_lbl.text = "建築 [%d/%d]" % [p.buildings.size(), p.max_building_slots]
		else: _building_section.visible = false
	if _build_mode_active:
		if not is_instance_valid(p) or p.owner_faction != GameGlobals.Faction.PLAYER or p.get_empty_slots() <= 0:
			_exit_build_mode()
		else:
			_btn_build_factory.disabled = not p.can_build(GameGlobals.BuildingType.POP_FACTORY)
			_btn_build_missile.disabled = not p.can_build(GameGlobals.BuildingType.DEFENSE_MISSILE)
			_btn_build_engine.disabled = not p.can_build(GameGlobals.BuildingType.PLANET_ENGINE)
			_update_build_highlight()
	_left_grid.visible = _build_mode_active

	var is_player_p := p.owner_faction == GameGlobals.Faction.PLAYER and p.population > 0 \
		and not p.is_gas_giant and not p.engine_flight_active
	var can_engine := is_instance_valid(p) and p.can_launch_engine() and not in_disp
	var show_dispatch := is_player_p and not in_disp
	# ★ 引擎飛行中 → 顯示取消按鈕
	var show_cancel_engine := is_instance_valid(p) and p.engine_flight_active \
		and p.owner_faction == GameGlobals.Faction.PLAYER and not in_disp

	_set_right_btn_state(_btn_dispatch, show_dispatch)
	if show_dispatch:
		_btn_dispatch.text = "▶\n%d" % _current_dispatch_amount
	_set_right_btn_state(_btn_engine_launch, can_engine)
	if can_engine:
		var ec := p.get_engine_count(); var req := p.get_required_engines()
		_btn_engine_launch.text = "🚀 %d/%d" % [ec, req]
	_set_right_btn_state(_btn_cancel_disp, in_disp)
	if in_disp: _btn_cancel_disp.text = "✕"
	_set_right_btn_state(_btn_cancel_engine, show_cancel_engine)
	if show_cancel_engine:
		_btn_cancel_engine.text = "⛔\n取消引擎"

	_right_grid.visible = show_dispatch or can_engine or in_disp or show_cancel_engine

	if _dispatch_bar.visible and _confirm_target_name != "":
		_dispatch_lbl.text = "派遣 %d → %s（點選確認）" % [_current_dispatch_amount, _confirm_target_name]
	_update_map_labels()


# ═══ 建造模式 ═══

func _enter_build_mode(slot_idx: int) -> void:
	_build_mode_active = true; _build_target_slot = slot_idx; _pending_build_type = -1
	_set_msg("選擇建築類型"); _update_build_highlight()

func _exit_build_mode() -> void:
	_build_mode_active = false; _build_target_slot = -1; _pending_build_type = -1
	_set_msg(""); _update_build_highlight()

func _on_build_btn_pressed(btype: int) -> void:
	if not _build_mode_active or not is_instance_valid(_current_planet): return
	if _pending_build_type == btype:
		if _current_planet.can_build(btype): build_requested.emit(_current_planet, btype)
		_exit_build_mode(); _last_building_count = -1
	else:
		_pending_build_type = btype
		_set_msg(GameGlobals.BUILDING_DESCS.get(btype, "") + "  [再按確認]")
		_update_build_highlight()

func _update_build_highlight() -> void:
	_set_build_btn_selected(_btn_build_factory,
		_build_mode_active and _pending_build_type == GameGlobals.BuildingType.POP_FACTORY)
	_set_build_btn_selected(_btn_build_missile,
		_build_mode_active and _pending_build_type == GameGlobals.BuildingType.DEFENSE_MISSILE)
	_set_build_btn_selected(_btn_build_engine,
		_build_mode_active and _pending_build_type == GameGlobals.BuildingType.PLANET_ENGINE)

func _set_build_btn_selected(btn: Button, selected: bool) -> void:
	if not is_instance_valid(btn): return
	if selected:
		var ss := StyleBoxFlat.new(); ss.bg_color = Color(0.15, 0.40, 0.20, 0.98)
		ss.corner_radius_top_left = 6; ss.corner_radius_top_right = 6
		ss.corner_radius_bottom_left = 6; ss.corner_radius_bottom_right = 6
		ss.border_width_left = 2; ss.border_width_right = 2; ss.border_width_top = 2; ss.border_width_bottom = 2
		ss.border_color = Color(0.40, 1.0, 0.50, 0.95)
		btn.add_theme_stylebox_override("normal", ss)
	else:
		var bg_c : Color; var brd_c : Color
		if btn == _btn_build_factory:
			bg_c = Color(0.04, 0.18, 0.08, 0.95); brd_c = Color(0.20, 0.70, 0.30)
		elif btn == _btn_build_missile:
			bg_c = Color(0.18, 0.10, 0.02, 0.95); brd_c = Color(0.80, 0.48, 0.15)
		elif btn == _btn_build_engine:
			bg_c = Color(0.20, 0.12, 0.02, 0.95); brd_c = Color(0.90, 0.55, 0.10)
		else:
			bg_c = Color(0.08, 0.08, 0.14, 0.40); brd_c = Color(0.15, 0.18, 0.25, 0.30)
		btn.add_theme_stylebox_override("normal", _make_grid_btn_style(bg_c, brd_c))


# ═══ 建築欄位 ═══

func _rebuild_buildings_ui() -> void:
	for child : Node in _building_slot_row.get_children(): child.queue_free()
	_building_slot_btns.clear()
	var planet := _current_planet
	if not is_instance_valid(planet) or planet.max_building_slots <= 0:
		_building_section.visible = false; _last_building_count = -1; return
	_building_section.visible = true
	_buildings_title_lbl.text = "建築 [%d/%d]" % [planet.buildings.size(), planet.max_building_slots]
	_last_building_count = planet.buildings.size()
	for i : int in planet.max_building_slots:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0.0, 28.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 10)
		var sn := StyleBoxFlat.new()
		sn.corner_radius_top_left = 4; sn.corner_radius_top_right = 4
		sn.corner_radius_bottom_left = 4; sn.corner_radius_bottom_right = 4
		sn.content_margin_left = 2; sn.content_margin_right = 2
		sn.content_margin_top = 1; sn.content_margin_bottom = 1
		sn.border_width_left = 1; sn.border_width_right = 1
		sn.border_width_top = 1; sn.border_width_bottom = 1
		if i < planet.buildings.size():
			var b : Dictionary = planet.buildings[i]
			var bname : String = GameGlobals.BUILDING_NAMES.get(b["type"], "?")
			btn.text = "%s %d" % [bname, b["hp"]]
			match b["type"]:
				GameGlobals.BuildingType.POP_FACTORY:
					sn.bg_color = Color(0.06, 0.22, 0.10, 0.95); sn.border_color = Color(0.20, 0.70, 0.30)
					btn.add_theme_color_override("font_color", Color(0.30, 0.90, 0.40))
				GameGlobals.BuildingType.DEFENSE_MISSILE:
					sn.bg_color = Color(0.22, 0.14, 0.04, 0.95); sn.border_color = Color(0.85, 0.50, 0.15)
					btn.add_theme_color_override("font_color", Color(0.95, 0.60, 0.20))
				GameGlobals.BuildingType.PLANET_ENGINE:
					sn.bg_color = Color(0.22, 0.14, 0.02, 0.95); sn.border_color = Color(0.90, 0.55, 0.10)
					btn.add_theme_color_override("font_color", Color(1.0, 0.70, 0.20))
				_:
					sn.bg_color = Color(0.12, 0.12, 0.18, 0.80); sn.border_color = Color(0.30, 0.30, 0.40)
			if planet.owner_faction == GameGlobals.Faction.PLAYER:
				btn.tooltip_text = "點擊拆除"
				var sh := sn.duplicate() as StyleBoxFlat
				sh.bg_color = Color(0.35, 0.10, 0.10, 0.95); sh.border_color = Color(0.90, 0.30, 0.30)
				btn.add_theme_stylebox_override("hover", sh); btn.add_theme_stylebox_override("pressed", sh)
				var cap_i := i
				btn.pressed.connect(func() -> void:
					if is_instance_valid(_current_planet): demolish_requested.emit(_current_planet, cap_i))
			else: btn.disabled = true
		else:
			btn.text = ""
			sn.bg_color = Color(0.06, 0.08, 0.14, 0.60); sn.border_color = Color(0.18, 0.22, 0.32, 0.40)
			btn.add_theme_color_override("font_color", Color(0.30, 0.35, 0.45, 0.50))
			if planet.owner_faction == GameGlobals.Faction.PLAYER:
				var sh := sn.duplicate() as StyleBoxFlat
				sh.bg_color = Color(0.08, 0.16, 0.30, 0.80); sh.border_color = Color(0.25, 0.55, 0.90, 0.70)
				btn.add_theme_stylebox_override("hover", sh); btn.add_theme_stylebox_override("pressed", sh)
				var cap_i := i
				btn.pressed.connect(func() -> void: _on_empty_slot_clicked(cap_i))
			else: btn.disabled = true
		btn.add_theme_stylebox_override("normal", sn)
		var sd := sn.duplicate() as StyleBoxFlat; sd.bg_color = sn.bg_color.lightened(0.06)
		btn.add_theme_stylebox_override("disabled", sd)
		_building_slot_row.add_child(btn); _building_slot_btns.append(btn)

func _on_empty_slot_clicked(slot_idx: int) -> void:
	if _build_mode_active and _build_target_slot == slot_idx and _pending_build_type >= 0:
		if is_instance_valid(_current_planet) and _current_planet.can_build(_pending_build_type):
			build_requested.emit(_current_planet, _pending_build_type)
		_exit_build_mode(); _last_building_count = -1
	else: _enter_build_mode(slot_idx)

func _update_building_slots() -> void:
	if not is_instance_valid(_current_planet): return
	for i : int in _building_slot_btns.size():
		var btn : Button = _building_slot_btns[i]
		if not is_instance_valid(btn): continue
		if i < _current_planet.buildings.size():
			var b : Dictionary = _current_planet.buildings[i]
			btn.text = "%s %d" % [GameGlobals.BUILDING_NAMES.get(b["type"], "?"), b["hp"]]

func update_dispatch_amount(amount: int) -> void:
	_current_dispatch_amount = amount

# ★ 保留空函式，避免 Game.gd 呼叫報錯
func update_fleet_counter(_count: int) -> void:
	pass

func _set_msg(text: String) -> void:
	if is_instance_valid(_msg_lbl): _msg_lbl.text = text; _msg_lbl.visible = text != ""

func _set_right_btn_state(btn: Button, active: bool) -> void:
	btn.visible = true   # ★ GridContainer 子節點永遠保持 visible，否則佈局亂掉
	if active:
		btn.disabled = false
		btn.modulate.a = 1.0
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		btn.disabled = true
		btn.text = ""
		btn.modulate.a = 0.0
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ════════════════════════════════════════════════════════════════
#  UI 構建 — 頂部
# ════════════════════════════════════════════════════════════════

func _build_pause_button() -> void:
	_btn_pause = Button.new(); _btn_pause.text = "||"
	_btn_pause.add_theme_font_size_override("font_size", 20)
	_btn_pause.add_theme_color_override("font_color", Color(0.82, 0.92, 1.0))
	_btn_pause.custom_minimum_size = Vector2(50.0, 50.0)
	var sn := StyleBoxFlat.new(); sn.bg_color = Color(0.05, 0.14, 0.28, 0.88)
	sn.corner_radius_top_left = 8; sn.corner_radius_top_right = 8
	sn.corner_radius_bottom_left = 8; sn.corner_radius_bottom_right = 8
	sn.border_width_left = 1; sn.border_width_right = 1; sn.border_width_top = 1; sn.border_width_bottom = 2
	sn.border_color = Color(0.18, 0.45, 0.78)
	sn.content_margin_left = 6; sn.content_margin_right = 6; sn.content_margin_top = 4; sn.content_margin_bottom = 4
	_btn_pause.add_theme_stylebox_override("normal", sn)
	var sh := sn.duplicate() as StyleBoxFlat; sh.bg_color = Color(0.12, 0.30, 0.55, 0.96); sh.border_color = Color.WHITE
	_btn_pause.add_theme_stylebox_override("hover", sh); _btn_pause.add_theme_stylebox_override("pressed", sh)
	_btn_pause.anchor_left = 0.5; _btn_pause.anchor_right = 0.5
	_btn_pause.offset_left = -25.0; _btn_pause.offset_right = 25.0
	_btn_pause.offset_top = 16.0; _btn_pause.offset_bottom = 66.0
	add_child(_btn_pause); _btn_pause.pressed.connect(func() -> void: pause_pressed.emit())

func _build_level_info() -> void:
	_level_info_lbl = Label.new()
	_level_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_info_lbl.add_theme_font_size_override("font_size", 14)
	_level_info_lbl.add_theme_color_override("font_color", Color(0.60, 0.78, 0.95, 0.85))
	_level_info_lbl.anchor_left = 0.5; _level_info_lbl.anchor_right = 0.5
	_level_info_lbl.offset_left = -150.0; _level_info_lbl.offset_right = 150.0
	_level_info_lbl.offset_top = 70.0; _level_info_lbl.offset_bottom = 90.0
	add_child(_level_info_lbl)
	if GameGlobals.current_mode == GameGlobals.GameMode.STORY:
		var ld := GameGlobals.get_current_level_data()
		_level_info_lbl.text = ("第 %d 關 - %s" % [GameGlobals.current_level + 1, ld["name"]]) if not ld.is_empty() else ""
	else: _level_info_lbl.text = "對戰模式"

func _build_msg_label() -> void:
	_msg_lbl = Label.new()
	_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_lbl.add_theme_font_size_override("font_size", 13)
	_msg_lbl.add_theme_color_override("font_color", Color(0.95, 0.75, 0.30, 0.95))
	_msg_lbl.anchor_left = 0.15; _msg_lbl.anchor_right = 0.85
	_msg_lbl.offset_top = 92.0; _msg_lbl.offset_bottom = 115.0
	_msg_lbl.visible = false; add_child(_msg_lbl)

func _build_dispatch_bar() -> void:
	_dispatch_bar = PanelContainer.new()
	_dispatch_bar.anchor_left = 0.18; _dispatch_bar.anchor_right = 0.82
	_dispatch_bar.offset_top = 16.0; _dispatch_bar.offset_bottom = 58.0
	var ps := StyleBoxFlat.new(); ps.bg_color = Color(0.22, 0.18, 0.04, 0.95)
	ps.corner_radius_top_left = 8; ps.corner_radius_top_right = 8
	ps.corner_radius_bottom_left = 8; ps.corner_radius_bottom_right = 8
	ps.border_width_left = 2; ps.border_width_right = 2; ps.border_width_top = 2; ps.border_width_bottom = 2
	ps.border_color = Color(1.0, 0.82, 0.2, 0.85)
	ps.content_margin_left = 18; ps.content_margin_right = 12; ps.content_margin_top = 6; ps.content_margin_bottom = 6
	_dispatch_bar.add_theme_stylebox_override("panel", ps); add_child(_dispatch_bar)
	var hbox := HBoxContainer.new(); hbox.add_theme_constant_override("separation", 12); _dispatch_bar.add_child(hbox)
	_dispatch_lbl = Label.new(); _dispatch_lbl.text = "請點選目標星球"
	_dispatch_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dispatch_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dispatch_lbl.add_theme_font_size_override("font_size", 16)
	_dispatch_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.3)); hbox.add_child(_dispatch_lbl)
	var btn_c := _make_small_button("取消", Color(0.30, 0.10, 0.10, 0.80), Color(0.8, 0.3, 0.3))
	btn_c.add_theme_color_override("font_color", Color(1.0, 0.55, 0.55))
	hbox.add_child(btn_c); btn_c.pressed.connect(func() -> void: cancel_dispatch_pressed.emit())


# ════════════════════════════════════════════════════════════════
#  UI 構建 — 底部（固定位置）
# ════════════════════════════════════════════════════════════════

func _build_info_panel() -> void:
	_info_panel = PanelContainer.new()
	_info_panel.anchor_left = 0.0; _info_panel.anchor_right = 1.0
	_info_panel.anchor_top = 1.0; _info_panel.anchor_bottom = 1.0
	_info_panel.offset_left = SIDE_PANEL_W + 134.0
	_info_panel.offset_right = -(SIDE_PANEL_W + 134.0)
	_info_panel.offset_top = -170.0; _info_panel.offset_bottom = -6.0
	var ps := StyleBoxFlat.new(); ps.bg_color = Color(0.03, 0.06, 0.14, 0.94)
	ps.corner_radius_top_left = 10; ps.corner_radius_top_right = 10
	ps.corner_radius_bottom_left = 6; ps.corner_radius_bottom_right = 6
	ps.border_width_top = 2; ps.border_width_left = 1; ps.border_width_right = 1; ps.border_width_bottom = 1
	ps.border_color = Color(0.18, 0.40, 0.70, 0.70)
	ps.content_margin_left = 14; ps.content_margin_right = 14
	ps.content_margin_top = 8; ps.content_margin_bottom = 8
	_info_panel.add_theme_stylebox_override("panel", ps)
	add_child(_info_panel)

	var vbox := VBoxContainer.new(); vbox.add_theme_constant_override("separation", 3)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _info_panel.add_child(vbox)

	var name_row := HBoxContainer.new(); name_row.add_theme_constant_override("separation", 10)
	vbox.add_child(name_row)
	_planet_name_lbl = Label.new()
	_planet_name_lbl.add_theme_font_size_override("font_size", 20)
	_planet_name_lbl.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))
	_planet_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(_planet_name_lbl)
	var spacer := Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(spacer)
	var hp_outer := Control.new(); hp_outer.custom_minimum_size = Vector2(100.0, 14.0)
	hp_outer.size_flags_vertical = Control.SIZE_SHRINK_CENTER; name_row.add_child(hp_outer)
	_hp_bar_bg = ColorRect.new(); _hp_bar_bg.color = Color(0.06, 0.06, 0.10, 0.90)
	_hp_bar_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); hp_outer.add_child(_hp_bar_bg)
	_hp_bar_fill = ColorRect.new(); _hp_bar_fill.color = Color(0.25, 0.85, 0.30, 0.90)
	_hp_bar_fill.anchor_left = 0.0; _hp_bar_fill.anchor_right = 1.0
	_hp_bar_fill.anchor_top = 0.0; _hp_bar_fill.anchor_bottom = 1.0
	_hp_bar_fill.offset_left = 0; _hp_bar_fill.offset_right = 0
	_hp_bar_fill.offset_top = 0; _hp_bar_fill.offset_bottom = 0; hp_outer.add_child(_hp_bar_fill)
	_hp_text_lbl = Label.new(); _hp_text_lbl.add_theme_font_size_override("font_size", 11)
	_hp_text_lbl.add_theme_color_override("font_color", Color(0.72, 0.82, 0.68, 0.85))
	_hp_text_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; name_row.add_child(_hp_text_lbl)

	var info_row := HBoxContainer.new(); info_row.add_theme_constant_override("separation", 14)
	vbox.add_child(info_row)
	_owner_lbl = Label.new(); _owner_lbl.add_theme_font_size_override("font_size", 14); info_row.add_child(_owner_lbl)
	_pop_lbl = Label.new(); _pop_lbl.add_theme_font_size_override("font_size", 14)
	_pop_lbl.add_theme_color_override("font_color", Color(0.72, 0.88, 1.0)); info_row.add_child(_pop_lbl)

	_building_section = VBoxContainer.new(); _building_section.add_theme_constant_override("separation", 2)
	_building_section.visible = false; vbox.add_child(_building_section)
	_buildings_title_lbl = Label.new(); _buildings_title_lbl.add_theme_font_size_override("font_size", 11)
	_buildings_title_lbl.add_theme_color_override("font_color", Color(0.55, 0.62, 0.48, 0.80))
	_building_section.add_child(_buildings_title_lbl)
	_building_slot_row = HBoxContainer.new(); _building_slot_row.add_theme_constant_override("separation", 4)
	_building_section.add_child(_building_slot_row)


func _build_left_grid() -> void:
	_left_grid = GridContainer.new(); _left_grid.columns = 2
	_left_grid.add_theme_constant_override("h_separation", 3)
	_left_grid.add_theme_constant_override("v_separation", 3)
	_left_grid.anchor_top = 1.0; _left_grid.anchor_bottom = 1.0
	_left_grid.offset_left = SIDE_PANEL_W + 4.0
	_left_grid.offset_right = SIDE_PANEL_W + 130.0
	_left_grid.offset_top = -170.0; _left_grid.offset_bottom = -6.0
	_left_grid.visible = false; add_child(_left_grid)

	_btn_build_factory = _make_grid_button("工廠\n-%d" % GameGlobals.POP_FACTORY_COST,
		Color(0.04, 0.18, 0.08, 0.95), Color(0.20, 0.70, 0.30), Color(0.30, 0.90, 0.40))
	_btn_build_factory.pressed.connect(func() -> void: _on_build_btn_pressed(GameGlobals.BuildingType.POP_FACTORY))
	_left_grid.add_child(_btn_build_factory)

	_btn_build_missile = _make_grid_button("飛彈\n-%d" % GameGlobals.DEFENSE_MISSILE_COST,
		Color(0.18, 0.10, 0.02, 0.95), Color(0.80, 0.48, 0.15), Color(0.95, 0.60, 0.20))
	_btn_build_missile.pressed.connect(func() -> void: _on_build_btn_pressed(GameGlobals.BuildingType.DEFENSE_MISSILE))
	_left_grid.add_child(_btn_build_missile)

	# ★ 星球引擎
	_btn_build_engine = _make_grid_button("引擎\n-%d" % GameGlobals.PLANET_ENGINE_COST,
		Color(0.20, 0.12, 0.02, 0.95), Color(0.90, 0.55, 0.10), Color(1.0, 0.70, 0.20))
	_btn_build_engine.pressed.connect(func() -> void: _on_build_btn_pressed(GameGlobals.BuildingType.PLANET_ENGINE))
	_left_grid.add_child(_btn_build_engine)

	_btn_left_4 = _make_grid_button("", Color(0.08, 0.08, 0.14, 0.40), Color(0.15, 0.18, 0.25, 0.30))
	_btn_left_4.disabled = true; _left_grid.add_child(_btn_left_4)


func _build_right_grid() -> void:
	_right_grid = GridContainer.new(); _right_grid.columns = 2
	_right_grid.add_theme_constant_override("h_separation", 3)
	_right_grid.add_theme_constant_override("v_separation", 3)
	_right_grid.anchor_left = 1.0; _right_grid.anchor_right = 1.0
	_right_grid.anchor_top = 1.0; _right_grid.anchor_bottom = 1.0
	_right_grid.offset_left = -(SIDE_PANEL_W + 130.0)
	_right_grid.offset_right = -(SIDE_PANEL_W + 4.0)
	_right_grid.offset_top = -170.0; _right_grid.offset_bottom = -6.0
	_right_grid.visible = false; add_child(_right_grid)

	_btn_dispatch = _make_grid_button("▶\n5", Color(0.04, 0.18, 0.30, 0.95),
		Color(0.15, 0.65, 0.95), Color(0.60, 0.92, 1.0))
	_btn_dispatch.add_theme_font_size_override("font_size", 16)
	_btn_dispatch.pressed.connect(func() -> void:
		if is_instance_valid(_current_planet):
			dispatch_fleet_pressed.emit(_current_planet, _current_dispatch_amount))
	_right_grid.add_child(_btn_dispatch)

	_btn_engine_launch = _make_grid_button("", Color(0.22, 0.12, 0.02, 0.95),
		Color(0.95, 0.55, 0.10), Color(1.0, 0.75, 0.25))
	_btn_engine_launch.add_theme_font_size_override("font_size", 12)
	_btn_engine_launch.pressed.connect(func() -> void:
		if is_instance_valid(_current_planet):
			engine_launch_pressed.emit(_current_planet))
	_right_grid.add_child(_btn_engine_launch)

	_btn_cancel_disp = _make_grid_button("↩", Color(0.25, 0.06, 0.06, 0.95),
		Color(0.90, 0.30, 0.30), Color(1.0, 0.55, 0.55))
	_btn_cancel_disp.add_theme_font_size_override("font_size", 20)
	_btn_cancel_disp.pressed.connect(func() -> void: cancel_dispatch_pressed.emit())
	_right_grid.add_child(_btn_cancel_disp)

	# ★ 取消引擎飛行按鈕（原 _btn_right_4）
	_btn_cancel_engine = _make_grid_button("⛔\n取消引擎", Color(0.28, 0.08, 0.02, 0.95),
		Color(0.95, 0.40, 0.10), Color(1.0, 0.60, 0.20))
	_btn_cancel_engine.add_theme_font_size_override("font_size", 11)
	_btn_cancel_engine.pressed.connect(func() -> void:
		if is_instance_valid(_current_planet):
			cancel_engine_flight_pressed.emit(_current_planet))
	_right_grid.add_child(_btn_cancel_engine)


# ════════════════════════════════════════════════════════════════
#  左側地圖面板
# ════════════════════════════════════════════════════════════════

func _build_map_toggle() -> void:
	_map_toggle_btn = _make_side_toggle("星圖", true)
	add_child(_map_toggle_btn); _map_toggle_btn.pressed.connect(_on_map_toggle)
	_map_panel = _make_side_panel(true)
	add_child(_map_panel)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; _map_panel.add_child(scroll)
	_map_content = VBoxContainer.new(); _map_content.add_theme_constant_override("separation", 4)
	_map_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(_map_content)

func _on_map_toggle() -> void:
	_map_expanded = not _map_expanded; _map_panel.visible = _map_expanded
	_map_toggle_btn.text = "<" if _map_expanded else "星圖"
	_map_toggle_btn.offset_left = SIDE_PANEL_W if _map_expanded else 0.0
	_map_toggle_btn.offset_right = (SIDE_PANEL_W + TOGGLE_W) if _map_expanded else TOGGLE_W


# ════════════════════════════════════════════════════════════════
#  右側艦隊面板
# ════════════════════════════════════════════════════════════════

func _build_right_toggle() -> void:
	_right_toggle_btn = _make_side_toggle("資訊", false)
	add_child(_right_toggle_btn); _right_toggle_btn.pressed.connect(_on_right_toggle)
	_right_panel = _make_side_panel(false)
	add_child(_right_panel)
	var vbox := VBoxContainer.new(); vbox.add_theme_constant_override("separation", 4)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL; _right_panel.add_child(vbox)
	var tab_row := HBoxContainer.new(); tab_row.add_theme_constant_override("separation", 4)
	vbox.add_child(tab_row)
	for i : int in 2:
		var tname := "艦隊" if i == 0 else "統計"
		var tb := Button.new(); tb.text = tname
		tb.add_theme_font_size_override("font_size", 13)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tbs := _make_tab_style(i == 0)
		tb.add_theme_stylebox_override("normal", tbs)
		var ci := i; tb.pressed.connect(func() -> void: _switch_right_tab(ci))
		tab_row.add_child(tb); _right_tab_btns.append(tb)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; vbox.add_child(scroll)
	_right_content = VBoxContainer.new(); _right_content.add_theme_constant_override("separation", 2)
	_right_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(_right_content)

func _on_right_toggle() -> void:
	_right_expanded = not _right_expanded; _right_panel.visible = _right_expanded
	_right_toggle_btn.text = ">" if _right_expanded else "資訊"
	if _right_expanded:
		_right_toggle_btn.offset_left = -(SIDE_PANEL_W + TOGGLE_W)
		_right_toggle_btn.offset_right = -SIDE_PANEL_W
	else:
		_right_toggle_btn.offset_left = -TOGGLE_W
		_right_toggle_btn.offset_right = 0.0

func _make_tab_style(active: bool) -> StyleBoxFlat:
	var tbs := StyleBoxFlat.new()
	tbs.bg_color = Color(0.10, 0.18, 0.30, 0.80) if active else Color(0.06, 0.10, 0.20, 0.50)
	tbs.corner_radius_top_left = 4; tbs.corner_radius_top_right = 4
	tbs.corner_radius_bottom_left = 4; tbs.corner_radius_bottom_right = 4
	tbs.content_margin_left = 6; tbs.content_margin_right = 6
	tbs.content_margin_top = 3; tbs.content_margin_bottom = 3
	return tbs

func _switch_right_tab(tab: int) -> void:
	_right_tab = tab
	for i : int in _right_tab_btns.size():
		_right_tab_btns[i].add_theme_stylebox_override("normal", _make_tab_style(i == tab))

# ★ 修正：用 remove_child 避免 queue_free 無限迴圈
func update_right_panel(fleet_info: Array, faction_stats: Dictionary) -> void:
	if not _right_expanded: return
	if _right_tab == 0: _update_fleet_tab(fleet_info)
	else: _update_stats_tab(faction_stats)

func _clear_right_content() -> void:
	var children := _right_content.get_children()
	for c : Node in children:
		_right_content.remove_child(c)
		c.queue_free()

func _update_fleet_tab(fleet_info: Array) -> void:
	var count := _right_content.get_child_count()
	var need := maxi(fleet_info.size(), 1)
	# 移除多餘
	while count > need:
		count -= 1
		var c := _right_content.get_child(count)
		_right_content.remove_child(c)
		c.queue_free()
	# 補足
	while _right_content.get_child_count() < need:
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 12)
		_right_content.add_child(lbl)
	# 更新
	if fleet_info.is_empty():
		var lbl := _right_content.get_child(0) as Label
		if is_instance_valid(lbl):
			lbl.text = "（無艦隊）"
			lbl.add_theme_color_override("font_color", Color(0.40, 0.45, 0.55, 0.60))
		return
	for i : int in fleet_info.size():
		var info : Dictionary = fleet_info[i]
		var lbl := _right_content.get_child(i) as Label
		if not is_instance_valid(lbl): continue
		var fc : Color = GameGlobals.FACTION_COLORS.get(info["faction"], Color.GRAY)
		lbl.text = "%s → %s  (%d)" % [info["from"], info["to"], info["size"]]
		lbl.add_theme_color_override("font_color", fc.lightened(0.15))

func _update_stats_tab(stats: Dictionary) -> void:
	_clear_right_content()
	for fac : int in [GameGlobals.Faction.PLAYER, GameGlobals.Faction.ALLY,
			GameGlobals.Faction.ENEMY, GameGlobals.Faction.NEUTRAL]:
		var s : Dictionary = stats.get(fac, {"planets": 0, "population": 0})
		var fc : Color = GameGlobals.FACTION_COLORS.get(fac, Color.GRAY)
		var fname : String = GameGlobals.FACTION_NAMES.get(fac, "?")
		var lbl := Label.new()
		lbl.text = "%s：%d 星球 / %d 人口" % [fname, s["planets"], s["population"]]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", fc.lightened(0.15))
		_right_content.add_child(lbl)

func is_right_panel_visible() -> bool:
	return _right_expanded


# ════════════════════════════════════════════════════════════════
#  共用面板建構
# ════════════════════════════════════════════════════════════════

func _make_side_toggle(text: String, is_left: bool) -> Button:
	var btn := Button.new(); btn.text = text
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", Color(0.82, 0.92, 1.0))
	btn.custom_minimum_size = Vector2(TOGGLE_W, TOGGLE_W)
	var sn := StyleBoxFlat.new(); sn.bg_color = Color(0.05, 0.14, 0.28, 0.88)
	if is_left:
		sn.corner_radius_top_right = 8; sn.corner_radius_bottom_right = 8
		sn.border_width_right = 1
	else:
		sn.corner_radius_top_left = 8; sn.corner_radius_bottom_left = 8
		sn.border_width_left = 1
	sn.border_width_top = 1; sn.border_width_bottom = 1
	sn.border_color = Color(0.18, 0.45, 0.78)
	sn.content_margin_left = 4; sn.content_margin_right = 4
	btn.add_theme_stylebox_override("normal", sn)
	var sh := sn.duplicate() as StyleBoxFlat; sh.bg_color = Color(0.12, 0.30, 0.55, 0.96)
	btn.add_theme_stylebox_override("hover", sh); btn.add_theme_stylebox_override("pressed", sh)
	if is_left:
		btn.offset_left = 0.0; btn.offset_right = TOGGLE_W
	else:
		btn.anchor_left = 1.0; btn.anchor_right = 1.0
		btn.offset_left = -TOGGLE_W; btn.offset_right = 0.0
	btn.offset_top = 16.0; btn.offset_bottom = 60.0
	return btn

func _make_side_panel(is_left: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.anchor_top = 0.0; panel.anchor_bottom = 1.0
	if is_left:
		panel.offset_left = 0.0; panel.offset_right = SIDE_PANEL_W
	else:
		panel.anchor_left = 1.0; panel.anchor_right = 1.0
		panel.offset_left = -SIDE_PANEL_W; panel.offset_right = 0.0
	panel.offset_top = 68.0; panel.offset_bottom = -10.0; panel.visible = false
	var mps := StyleBoxFlat.new(); mps.bg_color = Color(0.03, 0.06, 0.16, 0.92)
	if is_left:
		mps.corner_radius_top_right = 10; mps.corner_radius_bottom_right = 10
		mps.border_width_right = 1
	else:
		mps.corner_radius_top_left = 10; mps.corner_radius_bottom_left = 10
		mps.border_width_left = 1
	mps.border_width_top = 1; mps.border_width_bottom = 1
	mps.border_color = Color(0.18, 0.40, 0.70, 0.65)
	mps.content_margin_left = 8; mps.content_margin_right = 8
	mps.content_margin_top = 8; mps.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", mps)
	return panel


func _make_grid_button(label: String, bg: Color, border: Color, font_c: Color = Color.WHITE) -> Button:
	var btn := Button.new(); btn.text = label
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", font_c)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sn := _make_grid_btn_style(bg, border)
	btn.add_theme_stylebox_override("normal", sn)
	var sh := sn.duplicate() as StyleBoxFlat; sh.bg_color = bg.lightened(0.20)
	btn.add_theme_stylebox_override("hover", sh); btn.add_theme_stylebox_override("pressed", sh)
	var sd := sn.duplicate() as StyleBoxFlat; sd.bg_color = bg.darkened(0.15); sd.border_color = border.darkened(0.30)
	btn.add_theme_stylebox_override("disabled", sd)
	return btn

func _make_grid_btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sn := StyleBoxFlat.new(); sn.bg_color = bg
	sn.corner_radius_top_left = 6; sn.corner_radius_top_right = 6
	sn.corner_radius_bottom_left = 6; sn.corner_radius_bottom_right = 6
	sn.border_width_left = 1; sn.border_width_right = 1
	sn.border_width_top = 1; sn.border_width_bottom = 1; sn.border_color = border
	sn.content_margin_left = 4; sn.content_margin_right = 4
	sn.content_margin_top = 2; sn.content_margin_bottom = 2
	return sn

func _make_small_button(label: String, bg: Color, border: Color) -> Button:
	var btn := Button.new(); btn.text = label; btn.add_theme_font_size_override("font_size", 14)
	var sn := StyleBoxFlat.new(); sn.bg_color = bg
	sn.corner_radius_top_left = 6; sn.corner_radius_top_right = 6
	sn.corner_radius_bottom_left = 6; sn.corner_radius_bottom_right = 6
	sn.border_width_left = 1; sn.border_width_right = 1; sn.border_width_top = 1; sn.border_width_bottom = 1
	sn.border_color = border
	sn.content_margin_left = 10; sn.content_margin_right = 10; sn.content_margin_top = 4; sn.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sn); return btn

func _make_action_button(label: String, bg: Color, border: Color) -> Button:
	var btn := Button.new(); btn.text = label
	btn.add_theme_font_size_override("font_size", 15); btn.add_theme_color_override("font_color", Color.WHITE)
	btn.custom_minimum_size = Vector2(0.0, 44.0)
	var sn := StyleBoxFlat.new(); sn.bg_color = bg
	sn.corner_radius_top_left = 8; sn.corner_radius_top_right = 8
	sn.corner_radius_bottom_left = 8; sn.corner_radius_bottom_right = 8
	sn.border_width_left = 2; sn.border_width_right = 2; sn.border_width_top = 2; sn.border_width_bottom = 2
	sn.border_color = border; sn.content_margin_left = 10; sn.content_margin_right = 10
	sn.content_margin_top = 4; sn.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sn)
	var sh := sn.duplicate() as StyleBoxFlat; sh.bg_color = bg.lightened(0.18)
	btn.add_theme_stylebox_override("hover", sh); btn.add_theme_stylebox_override("pressed", sh)
	return btn


# ════════════════════════════════════════════════════════════════
#  地圖面板內容
# ════════════════════════════════════════════════════════════════

func setup_map_panel(stars: Array[Star], all_planets: Array[Planet], planet_configs: Array) -> void:
	for child : Node in _map_content.get_children(): child.queue_free()
	_map_star_groups.clear()
	var star_planet_map : Dictionary = {}
	for i : int in all_planets.size():
		var p : Planet = all_planets[i]
		var cfg : Dictionary = planet_configs[i] if i < planet_configs.size() else {}
		var si : int = cfg.get("orbit_star_idx", -1)
		if p.is_satellite and is_instance_valid(p.parent_planet):
			var pi : int = all_planets.find(p.parent_planet)
			if pi >= 0 and pi < planet_configs.size(): si = planet_configs[pi].get("orbit_star_idx", -1)
		if si < 0: si = 0
		if not star_planet_map.has(si): star_planet_map[si] = []
		star_planet_map[si].append(p)
	for si : int in stars.size():
		var star : Star = stars[si]; var sp : Array = star_planet_map.get(si, [])
		if sp.is_empty(): continue
		var gd : Dictionary = {"star": star, "planets": sp, "expanded": true, "labels": []}
		var hdr := Button.new(); hdr.text = "▼ " + star.star_name
		hdr.add_theme_font_size_override("font_size", 14)
		hdr.add_theme_color_override("font_color", Color(star.star_color.r, star.star_color.g, star.star_color.b, 0.95))
		hdr.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var hbs := StyleBoxFlat.new(); hbs.bg_color = Color(0.08, 0.12, 0.22, 0.60)
		hbs.corner_radius_top_left = 4; hbs.corner_radius_top_right = 4
		hbs.corner_radius_bottom_left = 4; hbs.corner_radius_bottom_right = 4
		hbs.content_margin_left = 6; hbs.content_margin_right = 6
		hbs.content_margin_top = 3; hbs.content_margin_bottom = 3
		hdr.add_theme_stylebox_override("normal", hbs)
		var hbsh := hbs.duplicate() as StyleBoxFlat; hbsh.bg_color = Color(0.15, 0.22, 0.38, 0.80)
		hdr.add_theme_stylebox_override("hover", hbsh); hdr.add_theme_stylebox_override("pressed", hbsh)
		_map_content.add_child(hdr); gd["header"] = hdr
		var pc := VBoxContainer.new(); pc.add_theme_constant_override("separation", 2)
		_map_content.add_child(pc); gd["container"] = pc
		var csi := si; hdr.pressed.connect(func() -> void: _toggle_star_group(csi))
		for p : Planet in sp:
			var pb := Button.new(); pb.add_theme_font_size_override("font_size", 13)
			pb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			var pbs := StyleBoxFlat.new(); pbs.bg_color = Color(0.05, 0.08, 0.18, 0.40)
			pbs.corner_radius_top_left = 3; pbs.corner_radius_top_right = 3
			pbs.corner_radius_bottom_left = 3; pbs.corner_radius_bottom_right = 3
			pbs.content_margin_left = 16; pbs.content_margin_right = 4
			pbs.content_margin_top = 2; pbs.content_margin_bottom = 2
			pb.add_theme_stylebox_override("normal", pbs)
			var pbsh := pbs.duplicate() as StyleBoxFlat; pbsh.bg_color = Color(0.12, 0.20, 0.35, 0.70)
			pb.add_theme_stylebox_override("hover", pbsh); pb.add_theme_stylebox_override("pressed", pbsh)
			pc.add_child(pb); var cp := p; pb.pressed.connect(func() -> void: planet_focused.emit(cp))
			gd["labels"].append({"button": pb, "planet": p, "name": p.planet_name, "is_sat": p.is_satellite})
		_map_star_groups.append(gd)
	_update_map_labels()

func _toggle_star_group(star_idx: int) -> void:
	if star_idx < 0 or star_idx >= _map_star_groups.size(): return
	var g : Dictionary = _map_star_groups[star_idx]; g["expanded"] = not g["expanded"]
	var cont = g.get("container"); if is_instance_valid(cont): cont.visible = g["expanded"]
	var hdr = g.get("header")
	if is_instance_valid(hdr):
		var sr = g.get("star"); var sname : String = sr.star_name if is_instance_valid(sr) else "?"
		hdr.text = ("▼ " if g["expanded"] else "▶ ") + sname

func _update_map_labels() -> void:
	for g : Dictionary in _map_star_groups:
		for entry : Dictionary in g["labels"]:
			var br = entry.get("button"); if not is_instance_valid(br): continue
			var btn : Button = br as Button; var pr = entry.get("planet")
			if not is_instance_valid(pr):
				var pname : String = entry.get("name", "?")
				var prefix := "  ○ " if entry.get("is_sat", false) else "● "
				btn.text = prefix + pname + "  (已摧毀)"
				btn.add_theme_color_override("font_color", Color(0.40, 0.35, 0.35, 0.50))
				btn.disabled = true
				continue
			var planet : Planet = pr as Planet
			if planet.is_gas_giant:
				btn.text = "◇ " + planet.planet_name + "  中繼"
				btn.add_theme_color_override("font_color", Color(0.75, 0.65, 0.30, 0.70))
			elif planet.engine_flight_active:
				var prefix := "  ○ " if planet.is_satellite else "● "
				btn.text = "🚀" + prefix + planet.planet_name
				btn.add_theme_color_override("font_color", Color(1.0, 0.55, 0.10, 0.85))
			else:
				var pfc : Color = GameGlobals.FACTION_COLORS.get(planet.owner_faction, Color.GRAY)
				btn.text = ("  ○ " if planet.is_satellite else "● ") + planet.planet_name + "  %d" % planet.population
				btn.add_theme_color_override("font_color", pfc.lightened(0.15))


# ════════════════════════════════════════════════════════════════
#  遊戲結束 / 暫停
# ════════════════════════════════════════════════════════════════

func _build_game_over_overlay() -> void:
	_game_over_ctrl = Control.new(); _game_over_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game_over_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(_game_over_ctrl)
	var bg := ColorRect.new(); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.08, 0.82); bg.mouse_filter = Control.MOUSE_FILTER_STOP; _game_over_ctrl.add_child(bg)
	var vbox := VBoxContainer.new(); vbox.add_theme_constant_override("separation", 18)
	vbox.anchor_left = 0.5; vbox.anchor_right = 0.5; vbox.anchor_top = 0.5; vbox.anchor_bottom = 0.5
	vbox.offset_left = -180.0; vbox.offset_right = 180.0; vbox.offset_top = -220.0; vbox.offset_bottom = 220.0
	_game_over_ctrl.add_child(vbox)
	_game_over_title_lbl = Label.new(); _game_over_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_title_lbl.add_theme_font_size_override("font_size", 48); vbox.add_child(_game_over_title_lbl)
	_game_over_sub_lbl = Label.new(); _game_over_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_sub_lbl.add_theme_font_size_override("font_size", 20)
	_game_over_sub_lbl.add_theme_color_override("font_color", Color(0.72, 0.80, 0.95)); vbox.add_child(_game_over_sub_lbl)
	_game_over_btn_col = VBoxContainer.new(); _game_over_btn_col.add_theme_constant_override("separation", 10)
	_game_over_btn_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_game_over_btn_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vbox.add_child(_game_over_btn_col)

func _build_pause_overlay() -> void:
	_pause_overlay = Control.new(); _pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(_pause_overlay)
	var bg := ColorRect.new(); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.02, 0.10, 0.78); bg.mouse_filter = Control.MOUSE_FILTER_STOP; _pause_overlay.add_child(bg)
	var vbox := VBoxContainer.new(); vbox.add_theme_constant_override("separation", 16)
	vbox.anchor_left = 0.5; vbox.anchor_right = 0.5; vbox.anchor_top = 0.5; vbox.anchor_bottom = 0.5
	vbox.offset_left = -160.0; vbox.offset_right = 160.0; vbox.offset_top = -150.0; vbox.offset_bottom = 150.0
	_pause_overlay.add_child(vbox)
	var title := Label.new(); title.text = "已暫停"; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44); title.add_theme_color_override("font_color", Color(0.82, 0.92, 1.0)); vbox.add_child(title)
	var br := _make_action_button("繼續遊戲", Color(0.04, 0.22, 0.10, 0.95), Color(0.20, 0.85, 0.35))
	br.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vbox.add_child(br); br.pressed.connect(func() -> void: resume_pressed.emit())
	var brs := _make_action_button("重新開始", Color(0.05, 0.20, 0.10, 0.95), Color(0.20, 0.75, 0.35))
	brs.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vbox.add_child(brs); brs.pressed.connect(func() -> void: restart_pressed.emit())
	if GameGlobals.current_mode == GameGlobals.GameMode.STORY:
		var bl := _make_action_button("關卡選擇", Color(0.05, 0.14, 0.28, 0.95), Color(0.18, 0.50, 0.85))
		bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vbox.add_child(bl)
		bl.pressed.connect(func() -> void: get_tree().paused = false; get_tree().change_scene_to_file("res://scenes/menus/StorySelect.tscn"))
	var bm := _make_action_button("主選單", Color(0.05, 0.14, 0.28, 0.95), Color(0.20, 0.50, 0.90))
	bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vbox.add_child(bm); bm.pressed.connect(func() -> void: back_button_pressed.emit())


# ════════════════════════════════════════════════════════════════
#  公開介面
# ════════════════════════════════════════════════════════════════

func _set_bottom_visible(vis: bool) -> void:
	_bottom_visible = vis
	_info_panel.visible = vis; _left_grid.visible = false; _right_grid.visible = false
	if not vis: _info_panel.modulate.a = 0.0

func show_planet_info(planet: Planet) -> void:
	_current_planet = planet; _current_star = null
	_last_building_count = -1; hide_dispatch_mode(); _exit_build_mode()
	_planet_name_lbl.text = planet.planet_name
	if planet.is_gas_giant:
		_owner_lbl.text = "氣態巨星"
		_owner_lbl.add_theme_color_override("font_color", Color(0.85, 0.75, 0.30))
		_pop_lbl.text = "中繼射程 %d" % int(planet.flight_range)
		_hp_bar_bg.visible = false; _hp_bar_fill.visible = false; _hp_text_lbl.visible = false
		_building_section.visible = false
	else:
		var fc : Color = GameGlobals.FACTION_COLORS.get(planet.owner_faction, Color.GRAY)
		_owner_lbl.text = GameGlobals.FACTION_NAMES.get(planet.owner_faction, "未知")
		_owner_lbl.add_theme_color_override("font_color", fc.lightened(0.22))
		_pop_lbl.text = "人口  %d / %d" % [planet.population, planet.max_population]
		_rebuild_buildings_ui()
	_set_bottom_visible(true); _kill_tween()
	_panel_tween = create_tween()
	_panel_tween.tween_property(_info_panel, "modulate:a", 1.0, 0.18).set_ease(Tween.EASE_OUT)

func show_star_info(star: Star) -> void:
	_current_planet = null; _current_star = star
	_last_building_count = -1; hide_dispatch_mode(); _exit_build_mode()
	_planet_name_lbl.text = star.star_name
	_owner_lbl.text = Star.get_type_name(star.star_type)
	_owner_lbl.add_theme_color_override("font_color", star.star_color.lightened(0.22))
	_pop_lbl.text = ""
	_hp_bar_bg.visible = false; _hp_bar_fill.visible = false; _hp_text_lbl.visible = false
	_building_section.visible = false
	_left_grid.visible = false; _right_grid.visible = false
	_set_bottom_visible(true); _kill_tween()
	_panel_tween = create_tween()
	_panel_tween.tween_property(_info_panel, "modulate:a", 1.0, 0.18).set_ease(Tween.EASE_OUT)

func hide_planet_info() -> void:
	if not _bottom_visible: return
	_current_planet = null; _current_star = null; _last_building_count = -1
	_exit_build_mode(); _kill_tween()
	_panel_tween = create_tween()
	_panel_tween.tween_property(_info_panel, "modulate:a", 0.0, 0.14).set_ease(Tween.EASE_IN)
	_panel_tween.tween_callback(func() -> void: _set_bottom_visible(false))

func show_dispatch_mode(_planet: Planet, is_engine: bool = false) -> void:
	_dispatch_bar.visible = true; _exit_build_mode()
	if is_engine:
		_dispatch_lbl.text = "選擇引擎撞擊目標"
	else:
		_dispatch_lbl.text = "請點選目標星球"
	_right_grid.visible = true

func show_confirm_dispatch(target_name: String, amount: int) -> void:
	_confirm_target_name = target_name; _current_dispatch_amount = amount
	_dispatch_lbl.text = "派遣 %d → %s（點選確認）" % [amount, target_name]
	_dispatch_bar.visible = true
	_right_grid.visible = true

func hide_dispatch_mode() -> void:
	_dispatch_bar.visible = false; _confirm_target_name = ""

func show_game_over(player_won: bool) -> void:
	_btn_pause.visible = false
	if player_won:
		_game_over_title_lbl.text = "勝利！"
		_game_over_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.2))
		_game_over_sub_lbl.text = ("第 %d 關 通關！" % (GameGlobals.current_level + 1)) \
			if GameGlobals.current_mode == GameGlobals.GameMode.STORY else "所有星球已納入版圖"
	else:
		_game_over_title_lbl.text = "失敗"
		_game_over_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.30, 0.30))
		_game_over_sub_lbl.text = "帝國已覆滅……"
	for child: Node in _game_over_btn_col.get_children(): child.queue_free()
	if player_won and GameGlobals.current_mode == GameGlobals.GameMode.STORY and GameGlobals.has_next_level():
		var bn := _make_action_button("下一關  >>", Color(0.05, 0.26, 0.12, 0.95), Color(0.22, 0.90, 0.40))
		bn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _game_over_btn_col.add_child(bn)
		bn.pressed.connect(func() -> void: next_level_pressed.emit())
	if GameGlobals.current_mode == GameGlobals.GameMode.STORY:
		var bl := _make_action_button("關卡選擇", Color(0.05, 0.16, 0.30, 0.95), Color(0.18, 0.50, 0.85))
		bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _game_over_btn_col.add_child(bl)
		bl.pressed.connect(func() -> void: get_tree().paused = false; get_tree().change_scene_to_file("res://scenes/menus/StorySelect.tscn"))
	var brs := _make_action_button("重新開始", Color(0.05, 0.22, 0.10, 0.95), Color(0.2, 0.85, 0.35))
	brs.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _game_over_btn_col.add_child(brs)
	brs.pressed.connect(func() -> void: restart_pressed.emit())
	var bm := _make_action_button("主選單", Color(0.05, 0.14, 0.28, 0.95), Color(0.2, 0.5, 0.9))
	bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _game_over_btn_col.add_child(bm)
	bm.pressed.connect(func() -> void: back_button_pressed.emit())
	_game_over_ctrl.visible = true; _game_over_ctrl.modulate = Color(1, 1, 1, 0)
	var tw := create_tween(); tw.tween_property(_game_over_ctrl, "modulate:a", 1.0, 0.60).set_ease(Tween.EASE_OUT)

func show_pause_overlay() -> void: _pause_overlay.visible = true
func hide_pause_overlay() -> void: _pause_overlay.visible = false
func _kill_tween() -> void:
	if _panel_tween and _panel_tween.is_valid(): _panel_tween.kill()
