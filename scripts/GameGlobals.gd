# res://scripts/GameGlobals.gd
class_name GameGlobals
extends Node

enum Faction { NEUTRAL = 0, PLAYER = 1, ENEMY = 2, ALLY = 3 }
enum GameMode { VERSUS = 0, STORY = 1 }
enum BuildingType { NONE = 0, POP_FACTORY = 1, DEFENSE_MISSILE = 2, PLANET_ENGINE = 3 }

const FACTION_COLORS : Dictionary = {
	Faction.NEUTRAL: Color(0.52, 0.54, 0.62),
	Faction.PLAYER:  Color(0.15, 0.72, 1.00),
	Faction.ENEMY:   Color(1.00, 0.28, 0.28),
	Faction.ALLY:    Color(0.28, 0.90, 0.40),
}
const FACTION_NAMES : Dictionary = {
	Faction.NEUTRAL: "中立",
	Faction.PLAYER:  "玩家",
	Faction.ENEMY:   "敵方",
	Faction.ALLY:    "盟友",
}

const FLEET_SPEED      : float = 150.0
const FLEET_SEND_RATIO : float = 0.50
const AI_INTERVAL      : float = 8.0
const AI_MIN_POP       : int   = 15

const COLLISION_LAYER_CELESTIAL : int = 1
const COLLISION_LAYER_FLEET     : int = 2

const DEFAULT_FLIGHT_RANGE : float = 600.0

const POP_FACTORY_COST      : int   = 10
const DEFENSE_MISSILE_COST  : int   = 15
const POP_FACTORY_INTERVAL  : float = 3.0
const POP_FACTORY_HP        : int   = 20
const DEFENSE_MISSILE_HP    : int   = 25
const MISSILE_RANGE         : float = 350.0
const MISSILE_FIRE_INTERVAL : float = 2.0
const MISSILE_DAMAGE        : int   = 3

const HP_REGEN_DELAY    : float = 8.0
const HP_REGEN_INTERVAL : float = 1.5

const BUILDING_REGEN_DELAY    : float = 10.0
const BUILDING_REGEN_INTERVAL : float = 2.0

const PLANET_ENGINE_COST      : int   = 100
const PLANET_ENGINE_HP        : int   = 100
const ENGINE_PLANET_REQUIRED  : int   = 3
const ENGINE_SAT_REQUIRED     : int   = 2
const ENGINE_BASE_SPEED       : float = 120.0
const ENGINE_EXTRA_SPEED      : float = 25.0   # 每個多餘引擎

const DEBUG_PLAYER_START_POP  : int   = 600      # -1=正常, 正數=強制覆蓋玩家初始人口（debug）

const BUILDING_NAMES : Dictionary = {
	BuildingType.NONE:            "空位",
	BuildingType.POP_FACTORY:     "人口工廠",
	BuildingType.DEFENSE_MISSILE: "防禦飛彈",
	BuildingType.PLANET_ENGINE:   "星球引擎",
}

const BUILDING_DESCS : Dictionary = {
	BuildingType.POP_FACTORY:
		"人口工廠 — 每 3 秒 +1 人口（消耗 10 人口 / 耐久 20）",
	BuildingType.DEFENSE_MISSILE:
		"防禦飛彈 — 射程 350 / 每 2 秒攻擊 / 傷害 3（消耗 15 人口 / 耐久 25）",
	BuildingType.PLANET_ENGINE:
		"星球引擎 — 星球需 3 座、衛星需 2 座即可發動（消耗 100 人口 / 耐久 100）",
}

static var current_mode   : int = GameMode.VERSUS
static var current_level  : int = 0
static var story_progress : int = 0

# ★ 對戰大廳設定
static var versus_config : Dictionary = {}

const PROGRESS_PATH : String = "user://story_progress.cfg"


static func are_allied(a: int, b: int) -> bool:
	if a == b: return true
	if (a == Faction.PLAYER and b == Faction.ALLY) \
			or (a == Faction.ALLY and b == Faction.PLAYER):
		return true
	return false

static func are_hostile(a: int, b: int) -> bool:
	if a == Faction.NEUTRAL or b == Faction.NEUTRAL: return false
	return not are_allied(a, b)

static func get_current_level_data() -> Dictionary:
	if current_mode != GameMode.STORY: return {}
	if current_level < 0 or current_level >= StoryLevels.STORY_LEVELS.size(): return {}
	return StoryLevels.STORY_LEVELS[current_level]

static func complete_current_level() -> void:
	if current_mode != GameMode.STORY: return
	if current_level >= story_progress:
		story_progress = current_level + 1
		save_story_progress()

static func has_next_level() -> bool:
	return current_mode == GameMode.STORY \
		and (current_level + 1) < StoryLevels.STORY_LEVELS.size()

static func save_story_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("story", "progress", story_progress)
	cfg.save(PROGRESS_PATH)

static func load_story_progress() -> void:
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(PROGRESS_PATH): cfg.load(PROGRESS_PATH)
	story_progress = cfg.get_value("story", "progress", 0)

static func get_star_system_for_mode() -> Dictionary:
	if current_mode == GameMode.STORY:
		var level_data := get_current_level_data()
		if not level_data.is_empty():
			var idx : int = level_data.get("star_preset", 0)
			idx = clampi(idx, 0, StoryLevels.STAR_PRESETS.size() - 1)
			return StoryLevels.STAR_PRESETS[idx]
	# ★ 對戰模式：優先使用大廳生成的設定
	if current_mode == GameMode.VERSUS and not versus_config.is_empty():
		return versus_config.get("star_preset", StoryLevels.STAR_PRESETS[0])
	return StoryLevels.STAR_PRESETS[randi() % 7]
