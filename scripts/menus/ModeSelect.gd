# res://scripts/menus/ModeSelect.gd
extends Control

var _star_field : StarField = null


func _ready() -> void:
	# ── 背景 ──
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.04, 0.12)
	add_child(bg)

	# ── 星空 ──
	_star_field = StarField.new()
	add_child(_star_field)

	# ── 中央容器 ──
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	vbox.custom_minimum_size = Vector2(340.0, 0.0)
	center.add_child(vbox)

	# ── 標題 ──
	var title := Label.new()
	title.text                 = "選擇模式"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))
	vbox.add_child(title)

	# ── 間距 ──
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 12.0)
	vbox.add_child(spacer)

	# ── 故事模式按鈕 ──
	var btn_story := _make_mode_button(
		"故事模式",
		"跟隨劇情逐關挑戰，共 10 個關卡",
		Color(0.06, 0.24, 0.14, 0.95),
		Color(0.20, 0.78, 0.40)
	)
	vbox.add_child(btn_story)
	btn_story.pressed.connect(_on_story_pressed)

	# ── 對戰電腦按鈕 ──
	var btn_versus := _make_mode_button(
		"對戰電腦",
		"自訂星系配置，自由對戰",
		Color(0.06, 0.16, 0.34, 0.95),
		Color(0.15, 0.55, 1.00)
	)
	vbox.add_child(btn_versus)
	btn_versus.pressed.connect(_on_versus_pressed)

	# ── 間距 ──
	var spacer2 := Control.new()
	spacer2.custom_minimum_size = Vector2(0.0, 8.0)
	vbox.add_child(spacer2)

	# ── 返回按鈕 ──
	var btn_back := _make_small_button("< 返回", Color(0.08, 0.14, 0.26, 0.90), Color(0.18, 0.45, 0.78))
	btn_back.size_flags_horizontal = SIZE_SHRINK_CENTER
	vbox.add_child(btn_back)
	btn_back.pressed.connect(_on_back_pressed)


func _make_mode_button(title_text: String, desc_text: String, bg_c: Color, border_c: Color) -> Button:
	var btn := Button.new()

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = MOUSE_FILTER_IGNORE

	var t := Label.new()
	t.text                 = title_text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", Color.WHITE)
	t.mouse_filter = MOUSE_FILTER_IGNORE

	var d := Label.new()
	d.text                 = desc_text
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.add_theme_font_size_override("font_size", 14)
	d.add_theme_color_override("font_color", Color(0.65, 0.78, 0.92, 0.85))
	d.mouse_filter = MOUSE_FILTER_IGNORE

	# 用空白文字撐按鈕高度，實際內容由子節點顯示
	btn.text = "\n\n\n"
	btn.add_theme_color_override("font_color", Color(0, 0, 0, 0))
	btn.custom_minimum_size = Vector2(0.0, 80.0)

	var sn := StyleBoxFlat.new()
	sn.bg_color                   = bg_c
	sn.corner_radius_top_left     = 10; sn.corner_radius_top_right    = 10
	sn.corner_radius_bottom_left  = 10; sn.corner_radius_bottom_right = 10
	sn.border_width_left = 2; sn.border_width_right = 2
	sn.border_width_top  = 2; sn.border_width_bottom= 3
	sn.border_color      = border_c
	sn.content_margin_left   = 18.0; sn.content_margin_right  = 18.0
	sn.content_margin_top    = 14.0; sn.content_margin_bottom = 14.0
	btn.add_theme_stylebox_override("normal", sn)
	var sh := sn.duplicate() as StyleBoxFlat
	sh.bg_color = bg_c.lightened(0.22)
	btn.add_theme_stylebox_override("hover",   sh)
	btn.add_theme_stylebox_override("focus",   sh)
	btn.add_theme_stylebox_override("pressed", sh)

	btn.add_child(vbox)
	vbox.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(t)
	vbox.add_child(d)

	return btn


func _make_small_button(label: String, bg_c: Color, border_c: Color) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.82, 0.90, 1.0))
	btn.custom_minimum_size = Vector2(140.0, 46.0)

	var sn := StyleBoxFlat.new()
	sn.bg_color                   = bg_c
	sn.corner_radius_top_left     = 7; sn.corner_radius_top_right    = 7
	sn.corner_radius_bottom_left  = 7; sn.corner_radius_bottom_right = 7
	sn.border_width_bottom = 2; sn.border_color = border_c
	sn.content_margin_left   = 16.0; sn.content_margin_right  = 16.0
	sn.content_margin_top    = 8.0;  sn.content_margin_bottom = 8.0
	btn.add_theme_stylebox_override("normal", sn)
	var sh := sn.duplicate() as StyleBoxFlat
	sh.bg_color = bg_c.lightened(0.25); sh.border_color = Color.WHITE
	btn.add_theme_stylebox_override("hover", sh)
	btn.add_theme_stylebox_override("focus", sh)
	btn.add_theme_stylebox_override("pressed", sh)
	return btn


func _on_story_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/StorySelect.tscn")


func _on_versus_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/VersusLobby.tscn")


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/MainMenu.tscn")
