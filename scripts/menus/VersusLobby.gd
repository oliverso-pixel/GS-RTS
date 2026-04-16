# res://scripts/menus/VersusLobby.gd
extends Control

# ═══════════════════════════════════════════════════
#  常數
# ═══════════════════════════════════════════════════
const SYS_NAMES     := ["甲", "乙", "丙", "丁", "戊", "己"]
const GREEK         := ["α", "β", "γ", "δ", "ε", "ζ", "η", "θ"]
const MAX_TOTAL     : int   = 32
const MAX_SYSTEMS   : int   = 6
const MAX_STARS     : int   = 3
const MAX_FACTIONS  : int   = 6
const SYS_DIST      : float = 2500.0
const DIFF_NAMES    := ["簡單", "普通", "困難"]
const DIFF_AI_INT   := [12.0, 8.0, 5.0]
const DIFF_AI_POP   := [55, 30, 20]

const PLAYER_COLORS := [Color(0.20,0.65,0.32), Color(0.18,0.58,0.52), Color(0.15,0.52,0.26)]
const ENEMY_COLORS  := [Color(0.80,0.25,0.25), Color(0.84,0.36,0.18), Color(0.55,0.20,0.20)]
const ALLY_COLORS   := [Color(0.28,0.90,0.40), Color(0.22,0.75,0.55)]
const NEUTRAL_COLORS:= [Color(0.55,0.55,0.58), Color(0.72,0.62,0.40), Color(0.60,0.78,0.94), Color(0.24,0.48,0.84)]
const GAS_COLORS    := [Color(0.74,0.58,0.30), Color(0.65,0.50,0.32), Color(0.52,0.42,0.26)]

# ═══════════════════════════════════════════════════
#  設定狀態
# ═══════════════════════════════════════════════════
var _num_systems   : int = 2
var _start_pop     : int = 10
var _ai_difficulty : int = 1

# 每個系統: {star_count, planet_count, sat_count, gas_count}
var _systems : Array = []
# 陣營: {type:"player"/"ally"/"enemy", sys:int}
var _factions : Array = []

# ═══════════════════════════════════════════════════
#  UI 引用
# ═══════════════════════════════════════════════════
var _star_field        : StarField      = null
var _sys_container     : VBoxContainer  = null
var _fac_container     : VBoxContainer  = null
var _total_lbl         : Label          = null
var _btn_start         : Button         = null
var _pop_lbl           : Label          = null
var _sys_count_btns    : Array          = []
var _diff_btns         : Array          = []


func _ready() -> void:
	_init_config()
	_build_ui()
	_rebuild_all()


func _init_config() -> void:
	_systems.clear()
	for i : int in _num_systems:
		_systems.append({"star_count": 1, "planet_count": 3, "sat_count": 0, "gas_count": 0})
	_factions = [
		{"type": "player", "sys": 0, "planet_pos": 1},
		{"type": "enemy",  "sys": mini(1, _num_systems - 1), "planet_pos": 1},
	]


# ═══════════════════════════════════════════════════
#  UI 建構
# ═══════════════════════════════════════════════════

func _build_ui() -> void:
	# 背景
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.04, 0.12)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_star_field = StarField.new()
	add_child(_star_field)

	# 外框
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left",   24)
	margin.add_theme_constant_override("margin_right",  24)
	margin.add_theme_constant_override("margin_top",    16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	margin.add_child(outer)

	# 標題
	var title := Label.new()
	title.text = "對戰大廳"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))
	outer.add_child(title)

	# 捲動區
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	outer.add_child(scroll)

	var scroll_vbox := VBoxContainer.new()
	scroll_vbox.add_theme_constant_override("separation", 10)
	scroll_vbox.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll_vbox.mouse_filter = Control.MOUSE_FILTER_PASS 
	scroll.add_child(scroll_vbox)

	# ── 全域設定 ──
	_build_global_section(scroll_vbox)

	# ── 系統配置 ──
	var sys_title := _make_section_label("── 恆星系統配置 ──")
	scroll_vbox.add_child(sys_title)
	_sys_container = VBoxContainer.new()
	_sys_container.add_theme_constant_override("separation", 8)
	_sys_container.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll_vbox.add_child(_sys_container)

	# ── 陣營配置 ──
	var fac_title := _make_section_label("── 陣營配置 ──")
	scroll_vbox.add_child(fac_title)
	_fac_container = VBoxContainer.new()
	_fac_container.add_theme_constant_override("separation", 6)
	_fac_container.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll_vbox.add_child(_fac_container)

	# 新增按鈕列
	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	add_row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_row.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll_vbox.add_child(add_row)
	var btn_ally := _make_btn("+ 盟友", Color(0.04, 0.18, 0.08, 0.92), Color(0.20, 0.75, 0.35))
	btn_ally.pressed.connect(func() -> void: _add_faction("ally"))
	add_row.add_child(btn_ally)
	var btn_enemy := _make_btn("+ 敵方", Color(0.20, 0.06, 0.06, 0.92), Color(0.80, 0.25, 0.25))
	btn_enemy.pressed.connect(func() -> void: _add_faction("enemy"))
	add_row.add_child(btn_enemy)

	# ── 底欄 ──
	_total_lbl = Label.new()
	_total_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_total_lbl.add_theme_font_size_override("font_size", 15)
	_total_lbl.add_theme_color_override("font_color", Color(0.70, 0.85, 1.0))
	outer.add_child(_total_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 16)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(btn_row)

	_btn_start = _make_btn("開始遊戲", Color(0.06, 0.24, 0.14, 0.95), Color(0.20, 0.78, 0.40))
	_btn_start.add_theme_font_size_override("font_size", 20)
	_btn_start.custom_minimum_size = Vector2(160.0, 50.0)
	_btn_start.pressed.connect(_on_start_pressed)
	btn_row.add_child(_btn_start)

	var btn_back := _make_btn("< 返回", Color(0.08, 0.14, 0.26, 0.90), Color(0.18, 0.45, 0.78))
	btn_back.add_theme_font_size_override("font_size", 18)
	btn_back.custom_minimum_size = Vector2(120.0, 46.0)
	btn_back.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/menus/ModeSelect.tscn"))
	btn_row.add_child(btn_back)


func _build_global_section(parent: VBoxContainer) -> void:
	var panel := _make_panel()
	parent.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	# ─ 系統數量 ─
	var sys_row := HBoxContainer.new()
	sys_row.add_theme_constant_override("separation", 6)
	vbox.add_child(sys_row)
	sys_row.add_child(_make_row_label("恆星系統數:"))
	_sys_count_btns.clear()
	for i : int in MAX_SYSTEMS:
		var btn := _make_toggle_btn(str(i + 1), i == _num_systems - 1)
		var ci := i
		btn.pressed.connect(func() -> void: _set_system_count(ci + 1))
		sys_row.add_child(btn)
		_sys_count_btns.append(btn)

	# ─ 開始人口 ─
	var pop_row := HBoxContainer.new()
	pop_row.add_theme_constant_override("separation", 6)
	vbox.add_child(pop_row)
	pop_row.add_child(_make_row_label("開始人口:"))
	var bm := _make_btn("-", Color(0.12, 0.12, 0.20, 0.90), Color(0.40, 0.40, 0.55))
	bm.custom_minimum_size = Vector2(36.0, 32.0)
	bm.pressed.connect(func() -> void: _start_pop = maxi(_start_pop - 5, 5); _pop_lbl.text = str(_start_pop))
	pop_row.add_child(bm)
	_pop_lbl = Label.new()
	_pop_lbl.text = str(_start_pop)
	_pop_lbl.add_theme_font_size_override("font_size", 16)
	_pop_lbl.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	_pop_lbl.custom_minimum_size = Vector2(36.0, 0.0)
	_pop_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pop_row.add_child(_pop_lbl)
	var bp := _make_btn("+", Color(0.12, 0.12, 0.20, 0.90), Color(0.40, 0.40, 0.55))
	bp.custom_minimum_size = Vector2(36.0, 32.0)
	bp.pressed.connect(func() -> void: _start_pop = mini(_start_pop + 5, 100); _pop_lbl.text = str(_start_pop))
	pop_row.add_child(bp)

	# ─ AI 難度 ─
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	vbox.add_child(diff_row)
	diff_row.add_child(_make_row_label("AI 難度:"))
	_diff_btns.clear()
	for i : int in 3:
		var btn := _make_toggle_btn(DIFF_NAMES[i], i == _ai_difficulty)
		var ci := i
		btn.pressed.connect(func() -> void: _set_difficulty(ci))
		diff_row.add_child(btn)
		_diff_btns.append(btn)


# ═══════════════════════════════════════════════════
#  系統卡片
# ═══════════════════════════════════════════════════

func _rebuild_systems() -> void:
	for c : Node in _sys_container.get_children():
		_sys_container.remove_child(c); c.queue_free()
	for si : int in _num_systems:
		_sys_container.add_child(_make_system_card(si))


func _make_system_card(si: int) -> PanelContainer:
	var cfg : Dictionary = _systems[si]
	var panel := _make_panel()
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(vbox)

	# 標題
	var hdr := Label.new()
	hdr.mouse_filter = Control.MOUSE_FILTER_PASS
	hdr.text = "系統 %s" % SYS_NAMES[si]
	hdr.add_theme_font_size_override("font_size", 16)
	hdr.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))
	vbox.add_child(hdr)

	# 恆星數
	var star_row := HBoxContainer.new()
	star_row.add_theme_constant_override("separation", 4)
	star_row.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(star_row)
	star_row.add_child(_make_row_label("恆星:"))
	for j : int in MAX_STARS:
		var btn := _make_toggle_btn(str(j + 1), j == cfg["star_count"] - 1)
		var csi := si; var cj := j
		btn.pressed.connect(func() -> void: _systems[csi]["star_count"] = cj + 1; _rebuild_all())
		star_row.add_child(btn)

	# 星球 / 衛星 / 氣態
	_add_spinner_row(vbox, "星球:", cfg, "planet_count", si, 1, 8)
	_add_spinner_row(vbox, "衛星:", cfg, "sat_count", si, 0, 4)
	_add_spinner_row(vbox, "氣態巨星:", cfg, "gas_count", si, 0, 2)

	return panel


func _add_spinner_row(parent: VBoxContainer, label: String, cfg: Dictionary,
		key: String, si: int, vmin: int, vmax: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(row)
	row.add_child(_make_row_label(label))
	var bm := _make_btn("-", Color(0.12, 0.12, 0.20, 0.90), Color(0.40, 0.40, 0.55))
	bm.custom_minimum_size = Vector2(32.0, 28.0)
	var vlbl := Label.new()
	vlbl.mouse_filter = Control.MOUSE_FILTER_PASS
	vlbl.text = str(cfg[key])
	vlbl.add_theme_font_size_override("font_size", 15)
	vlbl.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	vlbl.custom_minimum_size = Vector2(28.0, 0.0)
	vlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bp := _make_btn("+", Color(0.12, 0.12, 0.20, 0.90), Color(0.40, 0.40, 0.55))
	bp.custom_minimum_size = Vector2(32.0, 28.0)
	var csi := si; var ckey := key; var cvmin := vmin; var cvmax := vmax
	bm.pressed.connect(func() -> void:
		var v := maxi(_systems[csi][ckey] - 1, cvmin)
		_systems[csi][ckey] = v; _rebuild_all())
	bp.pressed.connect(func() -> void:
		if _get_total() >= MAX_TOTAL: return
		var v := mini(_systems[csi][ckey] + 1, cvmax)
		_systems[csi][ckey] = v; _rebuild_all())
	row.add_child(bm); row.add_child(vlbl); row.add_child(bp)


# ═══════════════════════════════════════════════════
#  陣營配置
# ═══════════════════════════════════════════════════

func _rebuild_factions() -> void:
	for c : Node in _fac_container.get_children():
		_fac_container.remove_child(c); c.queue_free()
	for fi : int in _factions.size():
		_fac_container.add_child(_make_faction_row(fi))


func _make_faction_row(fi: int) -> HBoxContainer:
	var f : Dictionary = _factions[fi]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_PASS

	# 類型標籤
	var type_lbl := Label.new()
	type_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	type_lbl.add_theme_font_size_override("font_size", 15)
	match f["type"]:
		"player":
			type_lbl.text = "🟢 玩家"
			type_lbl.add_theme_color_override("font_color", Color(0.15, 0.72, 1.0))
		"ally":
			type_lbl.text = "🟢 盟友"
			type_lbl.add_theme_color_override("font_color", Color(0.28, 0.90, 0.40))
		"enemy":
			type_lbl.text = "🔴 敵方"
			type_lbl.add_theme_color_override("font_color", Color(1.0, 0.28, 0.28))
	type_lbl.custom_minimum_size = Vector2(72.0, 0.0)
	row.add_child(type_lbl)

	# ── 系統選擇 ──
	row.add_child(_make_row_label("系統:"))
	var bm := _make_btn("<", Color(0.10, 0.10, 0.18, 0.90), Color(0.35, 0.35, 0.50))
	bm.custom_minimum_size = Vector2(28.0, 28.0)
	var sys_lbl := Label.new()
	sys_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	sys_lbl.text = SYS_NAMES[clampi(f["sys"], 0, _num_systems - 1)]
	sys_lbl.add_theme_font_size_override("font_size", 16)
	sys_lbl.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	sys_lbl.custom_minimum_size = Vector2(24.0, 0.0)
	sys_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bp := _make_btn(">", Color(0.10, 0.10, 0.18, 0.90), Color(0.35, 0.35, 0.50))
	bp.custom_minimum_size = Vector2(28.0, 28.0)
	var cfi := fi
	bm.pressed.connect(func() -> void:
		_factions[cfi]["sys"] = maxi(_factions[cfi]["sys"] - 1, 0); _rebuild_all())
	bp.pressed.connect(func() -> void:
		_factions[cfi]["sys"] = mini(_factions[cfi]["sys"] + 1, _num_systems - 1); _rebuild_all())
	row.add_child(bm); row.add_child(sys_lbl); row.add_child(bp)

	# ── ★ 位置選擇 ──
	row.add_child(_make_row_label("位置:"))
	var pos_bm := _make_btn("<", Color(0.10, 0.10, 0.18, 0.90), Color(0.35, 0.35, 0.50))
	pos_bm.custom_minimum_size = Vector2(28.0, 28.0)
	var pos_lbl := Label.new()
	pos_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	pos_lbl.text = str(int(f.get("planet_pos", 1)))
	pos_lbl.add_theme_font_size_override("font_size", 16)
	pos_lbl.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	pos_lbl.custom_minimum_size = Vector2(24.0, 0.0)
	pos_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pos_bp := _make_btn(">", Color(0.10, 0.10, 0.18, 0.90), Color(0.35, 0.35, 0.50))
	pos_bp.custom_minimum_size = Vector2(28.0, 28.0)
	pos_bm.pressed.connect(func() -> void:
		_factions[cfi]["planet_pos"] = maxi(int(_factions[cfi].get("planet_pos", 1)) - 1, 1)
		_rebuild_all())
	pos_bp.pressed.connect(func() -> void:
		var sys_i : int = clampi(_factions[cfi]["sys"], 0, _num_systems - 1)
		var mp : int = _systems[sys_i]["planet_count"]
		_factions[cfi]["planet_pos"] = mini(int(_factions[cfi].get("planet_pos", 1)) + 1, mp)
		_rebuild_all())
	row.add_child(pos_bm); row.add_child(pos_lbl); row.add_child(pos_bp)

	# 間距
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(spacer)

	# 移除按鈕（玩家不可移除）
	if f["type"] != "player":
		var btn_rm := _make_btn("✕", Color(0.25, 0.06, 0.06, 0.90), Color(0.85, 0.25, 0.25))
		btn_rm.custom_minimum_size = Vector2(32.0, 28.0)
		btn_rm.pressed.connect(func() -> void: _remove_faction(cfi))
		row.add_child(btn_rm)

	return row


func _add_faction(type: String) -> void:
	if _factions.size() >= 6: return
	var sys_idx := 0
	# 智慧分配：找一個沒有此類型的系統
	for si : int in _num_systems:
		var has := false
		for f : Dictionary in _factions:
			if f["sys"] == si: has = true; break
		if not has: sys_idx = si; break
	_factions.append({"type": type,
		"sys": clampi(sys_idx, 0, _num_systems - 1),
		"planet_pos": 1})
	_rebuild_all()


func _remove_faction(fi: int) -> void:
	if fi < 0 or fi >= _factions.size(): return
	if _factions[fi]["type"] == "player": return
	_factions.remove_at(fi)
	_rebuild_all()


# ═══════════════════════════════════════════════════
#  刷新
# ═══════════════════════════════════════════════════

func _rebuild_all() -> void:
	while _systems.size() < _num_systems:
		_systems.append({"star_count": 1, "planet_count": 3, "sat_count": 0, "gas_count": 0})
	while _systems.size() > _num_systems:
		_systems.pop_back()
	for f : Dictionary in _factions:
		f["sys"] = clampi(f["sys"], 0, _num_systems - 1)
		# ★ clamp planet_pos to system's planet_count
		var max_p : int = _systems[f["sys"]]["planet_count"]
		f["planet_pos"] = clampi(int(f.get("planet_pos", 1)), 1, maxi(max_p, 1))
	for i : int in _sys_count_btns.size():
		_highlight_toggle(_sys_count_btns[i], i == _num_systems - 1)
	for i : int in _diff_btns.size():
		_highlight_toggle(_diff_btns[i], i == _ai_difficulty)
	_rebuild_systems()
	_rebuild_factions()
	_update_total()


func _update_total() -> void:
	var total := _get_total()
	var valid := total > 0 and total <= MAX_TOTAL and _has_player_and_enemy()
	_total_lbl.text = "星球總數: %d / %d" % [total, MAX_TOTAL]
	if total > MAX_TOTAL:
		_total_lbl.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	else:
		_total_lbl.add_theme_color_override("font_color", Color(0.70, 0.85, 1.0))
	_btn_start.disabled = not valid


func _get_total() -> int:
	var t := 0
	for cfg : Dictionary in _systems:
		t += cfg["planet_count"] + cfg["sat_count"] + cfg["gas_count"]
	return t


func _has_player_and_enemy() -> bool:
	var has_p := false; var has_e := false
	for f : Dictionary in _factions:
		if f["type"] == "player": has_p = true
		if f["type"] == "enemy": has_e = true
	return has_p and has_e


func _set_system_count(n: int) -> void:
	_num_systems = clampi(n, 1, MAX_SYSTEMS)
	_rebuild_all()


func _set_difficulty(d: int) -> void:
	_ai_difficulty = clampi(d, 0, 2)
	for i : int in _diff_btns.size():
		_highlight_toggle(_diff_btns[i], i == _ai_difficulty)


# ═══════════════════════════════════════════════════
#  開始遊戲
# ═══════════════════════════════════════════════════

func _on_start_pressed() -> void:
	var config := _generate_config()
	if config.is_empty(): return
	GameGlobals.versus_config  = config
	GameGlobals.current_mode   = GameGlobals.GameMode.VERSUS
	get_tree().change_scene_to_file("res://scenes/game/Game.tscn")


# ═══════════════════════════════════════════════════
#  配置生成（碰撞安全）
# ═══════════════════════════════════════════════════

func _generate_config() -> Dictionary:
	var centers := _compute_centers()
	var all_star_entries : Array = []
	var all_planet_entries : Array = []
	var all_belt_entries : Array = []

	# ── 第 1 步：生成恆星 ──
	var sys_star_first : Array = []   # 每個系統第一顆恆星的全域 index
	for si : int in _num_systems:
		var cfg : Dictionary = _systems[si]
		var center : Vector2 = centers[si]
		var first_idx := all_star_entries.size()
		sys_star_first.append(first_idx)

		var star_count : int = cfg["star_count"]
		var types := _pick_star_types(star_count)
		var orbit_r := _compute_star_orbit_r(types)
		var orbit_spd := 0.0
		if star_count == 2: orbit_spd = randf_range(0.26, 0.36)
		elif star_count == 3: orbit_spd = randf_range(0.20, 0.28)

		for j : int in star_count:
			var ang := TAU / float(star_count) * float(j) if star_count > 1 else 0.0
			all_star_entries.append({
				"type": types[j],
				"orbit_r": orbit_r if star_count > 1 else 0.0,
				"orbit_spd": orbit_spd,
				"orbit_ang": ang,
				"name": SYS_NAMES[si] + "曜" + (GREEK[j] if star_count > 1 else ""),
				"center": center,
			})

	# ── 第 2 步：生成行星 ──
	for si : int in _num_systems:
		var cfg : Dictionary = _systems[si]
		var center : Vector2 = centers[si]
		var first_star : int = sys_star_first[si]
		var global_offset : int = all_planet_entries.size()

		var star_count : int = cfg["star_count"]
		var is_multi_star := star_count > 1

		# 計算安全內軌道
		var max_sr := 0.0; var max_sor := 0.0
		for j : int in cfg["star_count"]:
			var se : Dictionary = all_star_entries[first_star + j]
			var r := float(Star.get_star_props(se["type"])["radius"])
			max_sr = maxf(max_sr, r)
			max_sor = maxf(max_sor, float(se["orbit_r"]))
		var safe_inner := max_sor + max_sr + 80.0
		if star_count == 1:
			safe_inner = max_sr + 70.0

		# 收集陣營
		var fac_list := _get_factions_for_system(si)

		var normal_count : int = cfg["planet_count"]
		var gas_count    : int = cfg["gas_count"]
		var sat_count    : int = cfg["sat_count"]

		# ★ 建立混合天體列表並隨機排序
		var bodies : Array = []
		for _i : int in normal_count:
			bodies.append({"is_gas": false, "radius": randf_range(11.0, 18.0)})
		for _i : int in gas_count:
			bodies.append({"is_gas": true, "radius": randf_range(28.0, 36.0)})
		bodies.shuffle()

		var total_bodies : int = bodies.size()

		# ★ 分配衛星：允許同一星球擁有多顆衛星
		var sat_per_body : Dictionary = {}   # body_idx → 衛星數
		var eligible : Array = []
		for bi : int in total_bodies:
			if not bodies[bi]["is_gas"]:
				eligible.append(bi)
		var remaining_sats := sat_count
		var round_idx := 0
		while remaining_sats > 0 and not eligible.is_empty():
			var bi : int = eligible[round_idx % eligible.size()]
			sat_per_body[bi] = sat_per_body.get(bi, 0) + 1
			remaining_sats -= 1
			round_idx += 1

		# 天體半徑
		var body_radii : Array = []
		for b : Dictionary in bodies:
			body_radii.append(b["radius"])

		# 計算安全軌道
		var orbits := _compute_safe_orbits(body_radii, sat_per_body, safe_inner)

		# 建立條目
		var normal_idx := 0
		var gas_idx    := 0
		var local_entries : Array = []
		for i : int in total_bodies:
			var is_gas : bool = bodies[i]["is_gas"]
			var r : float = body_radii[i]
			var orbit_val : float = orbits[i]
			var speed := clampf(48.0 / orbit_val, 0.02, 0.30)

			var faction : int = GameGlobals.Faction.NEUTRAL
			var pop : int = 0
			var max_pop : int = 0

			if is_gas:
				pop = 0; max_pop = 0
			else:
				max_pop = int(r * 10.0 + randf_range(30.0, 60.0))
				if normal_idx < fac_list.size():
					faction = fac_list[normal_idx]
				if faction != GameGlobals.Faction.NEUTRAL:
					pop = _start_pop

			# ★ 命名：普通 / 氣態各自計數
			var pname : String = SYS_NAMES[si] + "-"
			if is_gas:
				pname += "巨" + (GREEK[gas_idx] if gas_idx < GREEK.size() else str(gas_idx))
				gas_idx += 1
			else:
				pname += GREEK[normal_idx] if normal_idx < GREEK.size() else str(normal_idx)
				normal_idx += 1

			var entry : Dictionary = {
				"name": pname,
				"orbit_radius": orbit_val,
				"orbit_speed": speed,
				"start_angle": randf() * TAU,
				"radius": r,
				"color": _pick_color(faction, is_gas),
				"faction": faction,
				"population": pop,
				"max_population": max_pop,
			}

			# ★ 多恆星系統：圍繞系統中心而非第一顆恆星
			if is_multi_star:
				entry["center"] = center          # 不設 orbit_star_idx
			else:
				entry["orbit_star_idx"] = first_star

			if is_gas:
				entry["is_gas_giant"] = true
			local_entries.append(entry)

			# ★ 衛星（同一星球可有多顆）
			var num_sats : int = sat_per_body.get(i, 0)
			if not is_gas and num_sats > 0:
				for sat_j : int in num_sats:
					var sat_orbit := randf_range(50.0, 65.0) + float(sat_j) * randf_range(25.0, 35.0)
					var sat_r := randf_range(6.0, 9.0)
					var sat_parent_local := local_entries.size() - 1
					var sat_name := pname + "-衛" + (str(sat_j + 1) if num_sats > 1 else "")
					var sat_entry : Dictionary = {
						"name": sat_name,
						"orbit_radius": sat_orbit,
						"orbit_speed": randf_range(0.38, 0.58) - float(sat_j) * 0.06,
						"start_angle": randf() * TAU,
						"radius": sat_r,
						"color": _pick_color(faction, false).darkened(0.12),
						"is_satellite": true,
						"parent_idx": sat_parent_local + global_offset,
						"faction": faction,
						"population": maxi(int(pop * 0.3), 0) if faction != GameGlobals.Faction.NEUTRAL else 0,
						"max_population": int(max_pop * 0.35),
					}
					if is_multi_star:
						sat_entry["center"] = center
					else:
						sat_entry["orbit_star_idx"] = first_star
					local_entries.append(sat_entry)

		all_planet_entries.append_array(local_entries)

		# 小行星帶（天體 ≥ 3 時）
		if total_bodies >= 3:
			var belt_idx := int(total_bodies * 0.55)
			var belt_orbit : float = orbits[clampi(belt_idx, 0, orbits.size() - 1)] + randf_range(25.0, 45.0)
			for o : float in orbits:
				if absf(belt_orbit - o) < 45.0:
					belt_orbit = o + randf_range(40.0, 55.0)
			all_belt_entries.append({
				"orbit_radius": belt_orbit,
				"width": randf_range(25.0, 35.0),
				"count": randi_range(50, 70),
				"color": Color(0.44, 0.40, 0.35, randf_range(0.45, 0.55)),
				"center": center,
			})

	return {
		"star_preset": {"stars": all_star_entries},
		"planets": all_planet_entries,
		"asteroid_belts": all_belt_entries,
		"ai_interval": DIFF_AI_INT[_ai_difficulty],
		"ai_min_pop": DIFF_AI_POP[_ai_difficulty],
		"start_pop": _start_pop,
	}


# ═══════════════════════════════════════════════════
#  碰撞安全演算法
# ═══════════════════════════════════════════════════

func _compute_centers() -> Array:
	if _num_systems == 1:
		return [Vector2.ZERO]
	# ★ 估算最大軌道半徑，動態計算系統間距
	var max_body_count := 0
	for cfg : Dictionary in _systems:
		max_body_count = maxi(max_body_count, int(cfg["planet_count"]) + int(cfg["gas_count"]))
	var est_max_orbit := 220.0 + float(maxi(max_body_count - 1, 0)) * 95.0
	var adj_dist := maxf(est_max_orbit * 2.2 + 200.0, 900.0)
	# 反推圓半徑使相鄰系統 = adj_dist
	var R := adj_dist / (2.0 * sin(PI / float(_num_systems)))
	var result : Array = []
	for i : int in _num_systems:
		var ang := TAU / float(_num_systems) * float(i) - PI * 0.5
		result.append(Vector2(cos(ang), sin(ang)) * R)
	return result


func _pick_star_types(count: int) -> Array:
	var pool := [0, 1, 2, 3, 4]
	var result : Array = []
	for i : int in count:
		result.append(pool[randi() % pool.size()])
	return result


func _compute_star_orbit_r(types: Array) -> float:
	if types.size() <= 1:
		return 0.0
	# 找最大半徑對之和
	var radii : Array = []
	for t : int in types:
		radii.append(float(Star.get_star_props(t)["radius"]))
	var max_pair_sum := 0.0
	for i : int in radii.size():
		for j : int in range(i + 1, radii.size()):
			max_pair_sum = maxf(max_pair_sum, radii[i] + radii[j])
	if types.size() == 2:
		# 距離 = 2 * orbit_r，需 > max_pair_sum + 20
		return maxf(70.0, (max_pair_sum + 20.0) / 2.0)
	else:
		# 距離 = orbit_r * √3（三星 120° 排列），需 > max_pair_sum + 20
		return maxf(80.0, (max_pair_sum + 20.0) / 1.732)


func _compute_safe_orbits(body_radii: Array, sat_counts: Dictionary, safe_inner: float) -> Array:
	var orbits : Array = []
	var current := maxf(safe_inner + 60.0, 220.0)
	for i : int in body_radii.size():
		var r : float = body_radii[i]
		current = maxf(current, safe_inner + r + 30.0)
		orbits.append(current)
		# ★ 按衛星數計算額外空間
		var ns : int = sat_counts.get(i, 0)
		var extra := float(ns) * 75.0
		if i + 1 < body_radii.size():
			var next_r : float = body_radii[i + 1]
			var next_ns : int = sat_counts.get(i + 1, 0)
			var next_extra := float(next_ns) * 75.0
			current += r + extra + next_r + next_extra + randf_range(55.0, 85.0)
		else:
			current += r + extra + 60.0
	return orbits


func _get_factions_for_system(si: int) -> Array:
	var facs_here : Array = []
	for f : Dictionary in _factions:
		if f["sys"] == si:
			facs_here.append(f)
	if facs_here.is_empty():
		return []
	# ★ 找出最大位置
	var max_pos := 0
	for f : Dictionary in facs_here:
		max_pos = maxi(max_pos, int(f.get("planet_pos", 1)))
	# ★ 建立結果陣列，預設 NEUTRAL
	var result : Array = []
	for i : int in max_pos:
		result.append(GameGlobals.Faction.NEUTRAL)
	# ★ 將各陣營放入指定位置
	for f : Dictionary in facs_here:
		var pos : int = int(f.get("planet_pos", 1)) - 1
		if pos >= 0 and pos < result.size():
			match f["type"]:
				"player": result[pos] = GameGlobals.Faction.PLAYER
				"ally":   result[pos] = GameGlobals.Faction.ALLY
				"enemy":  result[pos] = GameGlobals.Faction.ENEMY
	return result


func _pick_color(faction: int, is_gas: bool) -> Color:
	if is_gas:
		return GAS_COLORS[randi() % GAS_COLORS.size()]
	match faction:
		GameGlobals.Faction.PLAYER:
			return PLAYER_COLORS[randi() % PLAYER_COLORS.size()]
		GameGlobals.Faction.ENEMY:
			return ENEMY_COLORS[randi() % ENEMY_COLORS.size()]
		GameGlobals.Faction.ALLY:
			return ALLY_COLORS[randi() % ALLY_COLORS.size()]
	return NEUTRAL_COLORS[randi() % NEUTRAL_COLORS.size()]


# ═══════════════════════════════════════════════════
#  UI 輔助
# ═══════════════════════════════════════════════════

func _make_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.08, 0.18, 0.85)
	s.corner_radius_top_left = 8; s.corner_radius_top_right = 8
	s.corner_radius_bottom_left = 8; s.corner_radius_bottom_right = 8
	s.border_width_left = 1; s.border_width_right = 1
	s.border_width_top = 1; s.border_width_bottom = 1
	s.border_color = Color(0.18, 0.35, 0.60, 0.60)
	s.content_margin_left = 14.0; s.content_margin_right = 14.0
	s.content_margin_top = 10.0; s.content_margin_bottom = 10.0
	p.add_theme_stylebox_override("panel", s)
	return p


func _make_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", Color(0.55, 0.75, 0.95))
	return lbl


func _make_row_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.72, 0.80, 0.92))
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.custom_minimum_size = Vector2(80.0, 0.0)
	return lbl


func _make_btn(text: String, bg_c: Color, border_c: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	btn.custom_minimum_size = Vector2(0.0, 34.0)
	var sn := StyleBoxFlat.new()
	sn.bg_color = bg_c
	sn.corner_radius_top_left = 6; sn.corner_radius_top_right = 6
	sn.corner_radius_bottom_left = 6; sn.corner_radius_bottom_right = 6
	sn.border_width_left = 1; sn.border_width_right = 1
	sn.border_width_top = 1; sn.border_width_bottom = 2
	sn.border_color = border_c
	sn.content_margin_left = 10.0; sn.content_margin_right = 10.0
	sn.content_margin_top = 4.0; sn.content_margin_bottom = 4.0
	btn.add_theme_stylebox_override("normal", sn)
	var sh := sn.duplicate() as StyleBoxFlat
	sh.bg_color = bg_c.lightened(0.22); sh.border_color = Color.WHITE
	btn.add_theme_stylebox_override("hover", sh)
	btn.add_theme_stylebox_override("pressed", sh)
	btn.add_theme_stylebox_override("focus", sh)
	var sd := sn.duplicate() as StyleBoxFlat
	sd.bg_color = bg_c.darkened(0.20); sd.border_color = border_c.darkened(0.30)
	btn.add_theme_stylebox_override("disabled", sd)
	return btn


func _make_toggle_btn(text: String, active: bool) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.add_theme_font_size_override("font_size", 14)
	btn.custom_minimum_size = Vector2(40.0, 30.0)
	_highlight_toggle(btn, active)
	return btn


func _highlight_toggle(btn: Button, active: bool) -> void:
	var bg_c : Color
	var brd_c : Color
	if active:
		bg_c = Color(0.10, 0.30, 0.55, 0.95)
		brd_c = Color(0.30, 0.70, 1.0)
		btn.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	else:
		bg_c = Color(0.08, 0.10, 0.18, 0.70)
		brd_c = Color(0.25, 0.28, 0.38, 0.50)
		btn.add_theme_color_override("font_color", Color(0.50, 0.55, 0.65))
	var sn := StyleBoxFlat.new()
	sn.bg_color = bg_c
	sn.corner_radius_top_left = 5; sn.corner_radius_top_right = 5
	sn.corner_radius_bottom_left = 5; sn.corner_radius_bottom_right = 5
	sn.border_width_left = 1; sn.border_width_right = 1
	sn.border_width_top = 1; sn.border_width_bottom = 1
	sn.border_color = brd_c
	sn.content_margin_left = 6.0; sn.content_margin_right = 6.0
	sn.content_margin_top = 3.0; sn.content_margin_bottom = 3.0
	btn.add_theme_stylebox_override("normal", sn)
	var sh := sn.duplicate() as StyleBoxFlat
	sh.bg_color = bg_c.lightened(0.20); sh.border_color = Color.WHITE
	btn.add_theme_stylebox_override("hover", sh)
	btn.add_theme_stylebox_override("pressed", sh)
