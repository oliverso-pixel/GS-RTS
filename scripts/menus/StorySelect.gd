# res://scripts/menus/StorySelect.gd
extends Control

var _star_field   : StarField    = null
var _level_buttons: Array[Button] = []


func _ready() -> void:
	GameGlobals.load_story_progress()

	# ── 背景 ──
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.04, 0.12)
	add_child(bg)

	# ── 星空 ──
	_star_field = StarField.new()
	add_child(_star_field)

	# ── 外層 MarginContainer ──
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left",   32)
	margin.add_theme_constant_override("margin_right",  32)
	margin.add_theme_constant_override("margin_top",    24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 14)
	margin.add_child(outer_vbox)

	# ── 標題 ──
	var title := Label.new()
	title.text                 = "故事模式"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))
	outer_vbox.add_child(title)

	# ── 進度提示 ──
	var progress_lbl := Label.new()
	var cleared : int = mini(GameGlobals.story_progress, StoryLevels.STORY_LEVELS.size())
	progress_lbl.text                 = "已通關 %d / %d" % [cleared, StoryLevels.STORY_LEVELS.size()]
	progress_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress_lbl.add_theme_font_size_override("font_size", 15)
	progress_lbl.add_theme_color_override("font_color", Color(0.50, 0.68, 0.88, 0.80))
	outer_vbox.add_child(progress_lbl)

	# ── 關卡列表（ScrollContainer + VBoxContainer）──
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(list)

	for i: int in StoryLevels.STORY_LEVELS.size():
		var level_data : Dictionary = StoryLevels.STORY_LEVELS[i]
		var unlocked   : bool       = i <= GameGlobals.story_progress
		var completed  : bool       = i <  GameGlobals.story_progress
		var btn := _make_level_button(i, level_data, unlocked, completed)
		list.add_child(btn)
		_level_buttons.append(btn)

	# ── 底部返回按鈕 ──
	var btn_back := _make_back_button()
	btn_back.size_flags_horizontal = SIZE_SHRINK_CENTER
	outer_vbox.add_child(btn_back)


func _make_level_button(idx: int, data: Dictionary, unlocked: bool, completed: bool) -> Button:
	var btn := Button.new()
	var level_num : int = idx + 1

	var status_text : String = ""
	if completed:
		status_text = "  [V]"
	elif not unlocked:
		status_text = "  [--]"

	btn.text = "第 %d 關  -  %s%s" % [level_num, data["name"], status_text]
	btn.add_theme_font_size_override("font_size", 18)
	btn.custom_minimum_size = Vector2(0.0, 56.0)
	btn.size_flags_horizontal = SIZE_EXPAND_FILL

	var bg_c     : Color
	var border_c : Color
	var font_c   : Color

	if not unlocked:
		bg_c     = Color(0.12, 0.12, 0.16, 0.70)
		border_c = Color(0.30, 0.30, 0.35, 0.50)
		font_c   = Color(0.40, 0.42, 0.48)
		btn.disabled = true
	elif completed:
		bg_c     = Color(0.05, 0.20, 0.10, 0.90)
		border_c = Color(0.20, 0.70, 0.35)
		font_c   = Color(0.75, 0.95, 0.80)
	else:
		bg_c     = Color(0.06, 0.16, 0.34, 0.90)
		border_c = Color(0.18, 0.55, 0.95)
		font_c   = Color(0.85, 0.92, 1.0)

	btn.add_theme_color_override("font_color", font_c)
	btn.add_theme_color_override("font_disabled_color", font_c)

	var sn := StyleBoxFlat.new()
	sn.bg_color                   = bg_c
	sn.corner_radius_top_left     = 8; sn.corner_radius_top_right    = 8
	sn.corner_radius_bottom_left  = 8; sn.corner_radius_bottom_right = 8
	sn.border_width_left = 2; sn.border_width_right = 2
	sn.border_width_top  = 1; sn.border_width_bottom= 2
	sn.border_color      = border_c
	sn.content_margin_left   = 18.0; sn.content_margin_right  = 18.0
	sn.content_margin_top    = 8.0;  sn.content_margin_bottom = 8.0
	btn.add_theme_stylebox_override("normal",   sn)
	btn.add_theme_stylebox_override("disabled", sn)

	if unlocked:
		var sh := sn.duplicate() as StyleBoxFlat
		sh.bg_color = bg_c.lightened(0.20); sh.border_color = Color.WHITE
		btn.add_theme_stylebox_override("hover",   sh)
		btn.add_theme_stylebox_override("focus",   sh)
		btn.add_theme_stylebox_override("pressed", sh)

		var level_idx := idx
		btn.pressed.connect(func() -> void: _on_level_selected(level_idx))

	# ── 副標題描述 ──
	var desc_lbl := Label.new()
	desc_lbl.text                 = data.get("desc", "")
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	desc_lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	desc_lbl.add_theme_font_size_override("font_size", 12)
	var desc_c := font_c
	desc_c.a = 0.55
	desc_lbl.add_theme_color_override("font_color", desc_c)
	desc_lbl.mouse_filter = MOUSE_FILTER_IGNORE
	desc_lbl.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	desc_lbl.offset_right = -18.0
	btn.add_child(desc_lbl)

	return btn


func _make_back_button() -> Button:
	var btn := Button.new()
	btn.text = "< 返回"
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.82, 0.90, 1.0))
	btn.custom_minimum_size = Vector2(140.0, 46.0)

	var sn := StyleBoxFlat.new()
	sn.bg_color                   = Color(0.08, 0.14, 0.26, 0.90)
	sn.corner_radius_top_left     = 7; sn.corner_radius_top_right    = 7
	sn.corner_radius_bottom_left  = 7; sn.corner_radius_bottom_right = 7
	sn.border_width_bottom = 2; sn.border_color = Color(0.18, 0.45, 0.78)
	sn.content_margin_left   = 16.0; sn.content_margin_right  = 16.0
	sn.content_margin_top    = 8.0;  sn.content_margin_bottom = 8.0
	btn.add_theme_stylebox_override("normal", sn)
	var sh := sn.duplicate() as StyleBoxFlat
	sh.bg_color = sn.bg_color.lightened(0.25); sh.border_color = Color.WHITE
	btn.add_theme_stylebox_override("hover", sh)
	btn.add_theme_stylebox_override("focus", sh)
	btn.add_theme_stylebox_override("pressed", sh)

	btn.pressed.connect(_on_back_pressed)
	return btn


func _on_level_selected(idx: int) -> void:
	GameGlobals.current_mode  = GameGlobals.GameMode.STORY
	GameGlobals.current_level = idx
	get_tree().change_scene_to_file("res://scenes/game/Game.tscn")


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/ModeSelect.tscn")
