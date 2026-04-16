# res://scripts/menus/MainMenu.gd
extends Control

@onready var bg             : ColorRect       = $Background
@onready var title_label    : Label           = $CenterContainer/VBoxContainer/TitleLabel
@onready var subtitle_label : Label           = $CenterContainer/VBoxContainer/SubtitleLabel
@onready var vbox           : VBoxContainer   = $CenterContainer/VBoxContainer
@onready var btn_single     : Button          = $CenterContainer/VBoxContainer/BtnSinglePlayer
@onready var btn_settings   : Button          = $CenterContainer/VBoxContainer/BtnSettings
@onready var btn_exit       : Button          = $CenterContainer/VBoxContainer/BtnExit

func _ready() -> void:
	_setup_ui()
	_connect_signals()

func _setup_ui() -> void:
	bg.color = Color(0.04, 0.04, 0.12)

	title_label.text                 = "ORBITAL STRATEGY"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 52)
	title_label.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))

	subtitle_label.text                 = "佔領星球・征服星系"
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.add_theme_font_size_override("font_size", 18)
	subtitle_label.add_theme_color_override("font_color", Color(0.45, 0.68, 0.9, 0.85))

	vbox.add_theme_constant_override("separation", 18)

	btn_single.text   = "單　人　遊　戲"
	btn_settings.text = "設　　　　　定"
	btn_exit.text     = "退　　　　　出"

	_style_button(btn_single,   Color(0.08, 0.30, 0.70), Color(0.16, 0.50, 1.00))
	_style_button(btn_settings, Color(0.06, 0.20, 0.36), Color(0.10, 0.35, 0.60))
	_style_button(btn_exit,     Color(0.36, 0.07, 0.07), Color(0.62, 0.12, 0.12))


func _style_button(btn: Button, col_normal: Color, col_hover: Color) -> void:
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_color_override("font_color",         Color(0.90, 0.95, 1.00))
	btn.add_theme_color_override("font_hover_color",   Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color(0.75, 0.85, 1.0))
	btn.add_theme_stylebox_override("normal",  _make_stylebox(col_normal, col_hover,          2))
	btn.add_theme_stylebox_override("hover",   _make_stylebox(col_hover,  Color.WHITE,         2))
	btn.add_theme_stylebox_override("pressed", _make_stylebox(col_normal.darkened(0.30), col_hover, 1))
	btn.add_theme_stylebox_override("focus",   _make_stylebox(col_hover,  Color.WHITE,         2))


func _make_stylebox(bg_color: Color, border_color: Color, border_bottom: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color                   = bg_color
	s.corner_radius_top_left     = 7; s.corner_radius_top_right    = 7
	s.corner_radius_bottom_left  = 7; s.corner_radius_bottom_right = 7
	s.border_width_left   = 1; s.border_width_right  = 1
	s.border_width_top    = 1; s.border_width_bottom = border_bottom
	s.border_color        = border_color
	s.content_margin_left   = 24; s.content_margin_right  = 24
	s.content_margin_top    = 10; s.content_margin_bottom = 10
	return s


func _connect_signals() -> void:
	btn_single.pressed.connect(_on_single_pressed)
	btn_settings.pressed.connect(_on_settings_pressed)
	btn_exit.pressed.connect(_on_exit_pressed)


# ★ 改為前往模式選擇畫面
func _on_single_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/ModeSelect.tscn")


func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/Settings.tscn")


func _on_exit_pressed() -> void:
	get_tree().quit()
