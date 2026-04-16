# res://scripts/menus/Settings.gd
extends Control

const SETTINGS_PATH := "user://settings.cfg"

# ── 節點引用 ──────────────────────────────────
@onready var bg               : ColorRect = $Background
@onready var title_label      : Label     = $MarginContainer/VBoxContainer/TitleLabel
@onready var section_label    : Label     = $MarginContainer/VBoxContainer/SectionLabel
@onready var master_slider    : HSlider   = $MarginContainer/VBoxContainer/MasterRow/MasterSlider
@onready var master_val_label : Label     = $MarginContainer/VBoxContainer/MasterRow/MasterValueLabel
@onready var music_slider     : HSlider   = $MarginContainer/VBoxContainer/MusicRow/MusicSlider
@onready var music_val_label  : Label     = $MarginContainer/VBoxContainer/MusicRow/MusicValueLabel
@onready var sfx_slider       : HSlider   = $MarginContainer/VBoxContainer/SFXRow/SFXSlider
@onready var sfx_val_label    : Label     = $MarginContainer/VBoxContainer/SFXRow/SFXValueLabel
@onready var master_label     : Label     = $MarginContainer/VBoxContainer/MasterRow/MasterLabel
@onready var music_label      : Label     = $MarginContainer/VBoxContainer/MusicRow/MusicLabel
@onready var sfx_label        : Label     = $MarginContainer/VBoxContainer/SFXRow/SFXLabel
@onready var btn_back         : Button    = $MarginContainer/VBoxContainer/BtnBack

func _ready() -> void:
	_setup_ui()
	_load_settings()
	_connect_signals()

# ── UI 外觀設定 ───────────────────────────────
func _setup_ui() -> void:
	bg.color = Color(0.04, 0.04, 0.12)

	title_label.text                = "設　　　定"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 40)
	title_label.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))

	section_label.text = "▸ 音量設定"
	section_label.add_theme_font_size_override("font_size", 20)
	section_label.add_theme_color_override("font_color", Color(0.55, 0.75, 0.95))

	# 行標籤文字
	master_label.text = "主音量"
	music_label.text  = "音樂"
	sfx_label.text    = "音效"

	for lbl: Label in [master_label, music_label, sfx_label]:
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Color(0.82, 0.88, 0.95))
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	# Slider 範圍
	for slider: HSlider in [master_slider, music_slider, sfx_slider]:
		slider.min_value = 0
		slider.max_value = 100
		slider.step      = 1

	# 數值 Label
	for lbl: Label in [master_val_label, music_val_label, sfx_val_label]:
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER

	# Back 按鈕
	btn_back.text = "←  返　回"
	btn_back.add_theme_font_size_override("font_size", 20)
	btn_back.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))

	var s := StyleBoxFlat.new()
	s.bg_color                   = Color(0.08, 0.22, 0.38)
	s.corner_radius_top_left     = 7
	s.corner_radius_top_right    = 7
	s.corner_radius_bottom_left  = 7
	s.corner_radius_bottom_right = 7
	s.border_width_bottom        = 2
	s.border_color               = Color(0.2, 0.5, 0.8)
	s.content_margin_left        = 20
	s.content_margin_right       = 20
	s.content_margin_top         = 10
	s.content_margin_bottom      = 10
	btn_back.add_theme_stylebox_override("normal", s)

	var s2 := s.duplicate() as StyleBoxFlat
	s2.bg_color    = Color(0.12, 0.38, 0.65)
	s2.border_color = Color.WHITE
	btn_back.add_theme_stylebox_override("hover",  s2)
	btn_back.add_theme_stylebox_override("focus",  s2)

# ── 讀取 / 儲存設定 ───────────────────────────
func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(SETTINGS_PATH):
		cfg.load(SETTINGS_PATH)

	master_slider.value = cfg.get_value("audio", "master", 100.0)
	music_slider.value  = cfg.get_value("audio", "music",   80.0)
	sfx_slider.value    = cfg.get_value("audio", "sfx",    100.0)

	_refresh_value_labels()

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_slider.value)
	cfg.set_value("audio", "music",  music_slider.value)
	cfg.set_value("audio", "sfx",    sfx_slider.value)
	cfg.save(SETTINGS_PATH)
	_apply_volumes()

func _apply_volumes() -> void:
	# 主音量套用到 AudioServer
	var master_linear := master_slider.value / 100.0
	var master_db     := -80.0 if master_linear <= 0.0 else linear_to_db(master_linear)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), master_db)

func _refresh_value_labels() -> void:
	master_val_label.text = str(int(master_slider.value)) + "%"
	music_val_label.text  = str(int(music_slider.value))  + "%"
	sfx_val_label.text    = str(int(sfx_slider.value))    + "%"

# ── Signal 連接 ───────────────────────────────
func _connect_signals() -> void:
	master_slider.value_changed.connect(_on_slider_changed)
	music_slider.value_changed.connect(_on_slider_changed)
	sfx_slider.value_changed.connect(_on_slider_changed)
	btn_back.pressed.connect(_on_back_pressed)

func _on_slider_changed(_value: float) -> void:
	_refresh_value_labels()
	_save_settings()

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/MainMenu.tscn")
	
