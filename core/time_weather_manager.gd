extends Node

## 昼夜光影循环、动态天气与每日经营日报管理器（Autoload: TimeWeatherManager）
## 1 游戏日 = 1200 秒（现实 20 分钟），分为清晨(5分) / 午后(6分) / 傍晚(4分) / 夜市(5分) 4 个时段；
## 每日切换晴朗暖阳 / 淅沥小雨 / 樱花微风，并预先掷出明日天气用于日报预告。

signal phase_changed(phase_id: String, display_name: String, tint: Color)
signal weather_changed(weather_id: String, display_name: String)
signal day_ended(ledger_summary: Dictionary)

const DAY_DURATION_SEC: float = 1200.0

const PHASES: Array[Dictionary] = [
	{
		"id": "morning",
		"name": "清晨",
		"start": 0.0,
		"end": 300.0,
		"tint": Color("#FFF7E8"),
		"lamps_lit": false,
		"buff_hint": "清晨：码头产鱼 +25%，烤鱼摊 +30%",
	},
	{
		"id": "afternoon",
		"name": "午后",
		"start": 300.0,
		"end": 660.0,
		"tint": Color("#FFFFFF"),
		"lamps_lit": false,
		"buff_hint": "午后：猫饭馆/洗护屋 +20%",
	},
	{
		"id": "evening",
		"name": "傍晚",
		"start": 660.0,
		"end": 900.0,
		"tint": Color("#E5A37E"),
		"lamps_lit": true,
		"buff_hint": "傍晚：全城小费 +15%，休息回体 ×2",
	},
	{
		"id": "night",
		"name": "夜市",
		"start": 900.0,
		"end": 1200.0,
		"tint": Color("#485A8B"),
		"lamps_lit": true,
		"buff_hint": "夜市：烤鱼摊/狗区烧烤 +40%",
	},
]

const WEATHERS: Dictionary = {
	"sunny": {
		"name": "晴朗暖阳",
		"short": "☀晴",
		"icon": "☀",
		"weight": 0.55,
		"buff_hint": "晴朗：菜园生长 +15%",
		"tomorrow_tip": "明日晴朗暖阳：菜园生长速度 +15%，小猫心情佳，适合扩建新店或研发菜谱！",
	},
	"rainy": {
		"name": "淅沥小雨",
		"short": "☂小雨",
		"icon": "☂",
		"weight": 0.25,
		"buff_hint": "小雨：猫饭馆 +30%，稀有流浪猫翻倍",
		"tomorrow_tip": "明日淅沥小雨：鲜食猫饭馆收益 +30%，稀有流浪猫刷新翻倍，建议提前备足鲜鱼和三文鱼！",
	},
	"sakura": {
		"name": "樱花微风",
		"short": "✿樱花",
		"icon": "✿",
		"weight": 0.20,
		"buff_hint": "樱花风：全城店铺小费 +25%",
		"tomorrow_tip": "明日樱花微风：全城游客增多、所有店铺小费 +25%，记得把天赋小猫排满班哦！",
	},
}

const FALLBACK_BUILDING_NAMES: Dictionary = {
	"producer_pier": "钓鱼码头",
	"shop_cat_meal": "鲜食猫饭馆",
	"shop_grooming": "蓬松洗护屋",
	"shop_grilled_fish": "炙烤小鱼干摊",
	"shop_dog_bbq": "汪汪大骨头烧烤摊",
	"producer_garden": "暖阳小菜园",
	"producer_supply_dock": "海港补给站",
	"decor_cat_tree": "猫爬架广场",
}

var day_number: int = 1
var day_elapsed_sec: float = 0.0
var current_phase_id: String = "morning"
var current_weather: String = "sunny"
var tomorrow_weather: String = "sunny"
var paused: bool = false

var last_ledger: Dictionary = {}

var _daily_coins: int = 0
var _daily_fish: int = 0
var _prev_day_coins: int = 0
var _daily_building_coins: Dictionary = {} # building_id -> int
var _daily_building_fish: Dictionary = {}  # building_id -> int


func _ready() -> void:
	current_phase_id = _resolve_phase_id(day_elapsed_sec)
	if not WEATHERS.has(current_weather):
		current_weather = "sunny"
	tomorrow_weather = _roll_weather()


func _process(delta: float) -> void:
	if paused or delta <= 0.0:
		return
	advance_time(delta)


## 推进游戏内时间（支持自然流逝与无头测试确定性推进）
func advance_time(delta_sec: float) -> void:
	if delta_sec <= 0.0:
		return
	day_elapsed_sec += delta_sec
	while day_elapsed_sec >= DAY_DURATION_SEC:
		day_elapsed_sec -= DAY_DURATION_SEC
		_complete_day()

	var next_phase: String = _resolve_phase_id(day_elapsed_sec)
	if next_phase != current_phase_id:
		current_phase_id = next_phase
		phase_changed.emit(current_phase_id, get_phase_display_name(), get_phase_tint())


## 快捷推进至下一时段（用于调试预览与日报演示；夜市推进后跨天结算日报）
func advance_phase_for_preview() -> void:
	var idx: int = _get_phase_index(current_phase_id)
	var next_idx: int = idx + 1
	if next_idx >= PHASES.size():
		day_elapsed_sec = 0.0
		_complete_day()
		return
	var target_phase: Dictionary = PHASES[next_idx]
	day_elapsed_sec = float(target_phase["start"])
	current_phase_id = str(target_phase["id"])
	phase_changed.emit(current_phase_id, get_phase_display_name(), get_phase_tint())


## 记录当日某建筑产出的金币与鲜鱼（用于每日经营日报统计明星店铺与涨跌幅）
func record_daily_income(building_id: String, coins: int, fish: int) -> void:
	var safe_coins: int = maxi(0, coins)
	var safe_fish: int = maxi(0, fish)
	if safe_coins == 0 and safe_fish == 0:
		return
	_daily_coins += safe_coins
	_daily_fish += safe_fish
	if building_id != "":
		_daily_building_coins[building_id] = int(_daily_building_coins.get(building_id, 0)) + safe_coins
		_daily_building_fish[building_id] = int(_daily_building_fish.get(building_id, 0)) + safe_fish


## 获取当前时段 × 天气对指定建筑的综合经营收益倍率
func get_income_multiplier(building_id: String) -> float:
	var phase_mult: float = 1.0
	match current_phase_id:
		"morning":
			if building_id == "producer_pier":
				phase_mult = 1.25
			elif building_id == "shop_grilled_fish":
				phase_mult = 1.30
		"afternoon":
			if building_id == "shop_cat_meal" or building_id == "shop_grooming":
				phase_mult = 1.20
		"evening":
			phase_mult = 1.15
		"night":
			if building_id == "shop_grilled_fish" or building_id == "shop_dog_bbq":
				phase_mult = 1.40

	var weather_mult: float = 1.0
	match current_weather:
		"sunny":
			if building_id == "producer_garden" or building_id.contains("garden"):
				weather_mult = 1.15
		"rainy":
			if building_id == "shop_cat_meal":
				weather_mult = 1.30
			else:
				weather_mult = float(PackLoader.shop_features(building_id).get("rain", 1.0))
		"sakura":
			weather_mult = 1.25

	return phase_mult * weather_mult


## 雨天稀有流浪猫刷新倍率 ×2，其余天气 1.0
func get_stray_spawn_multiplier() -> float:
	return 2.0 if current_weather == "rainy" else 1.0


## 傍晚猫爬架/长椅休息回体效率翻倍
func get_rest_efficiency_multiplier() -> float:
	return 2.0 if current_phase_id == "evening" else 1.0


## 晴天菜园生长速度 +15%
func get_garden_growth_multiplier() -> float:
	return 1.15 if current_weather == "sunny" else 1.0


func get_phase_display_name() -> String:
	return str(_get_phase_info(current_phase_id)["name"])


func get_phase_tint() -> Color:
	return _get_phase_info(current_phase_id)["tint"] as Color


func is_lamps_lit() -> bool:
	return bool(_get_phase_info(current_phase_id)["lamps_lit"])


## 返回傍晚柔和亮灯(0.30)与夜市温馨满亮(1.0)的灯光目标强度，白天为 0.0
func get_lamp_intensity() -> float:
	match current_phase_id:
		"evening":
			return 0.30
		"night":
			return 1.0
		_:
			return 0.0


func get_weather_display_name(weather_id: String = "") -> String:
	var wid: String = current_weather if weather_id == "" else weather_id
	if WEATHERS.has(wid):
		return str(WEATHERS[wid]["name"])
	return str(WEATHERS["sunny"]["name"])


func get_tomorrow_weather_display_name() -> String:
	return get_weather_display_name(tomorrow_weather)


func get_weather_short_label(weather_id: String = "") -> String:
	var wid: String = current_weather if weather_id == "" else weather_id
	if WEATHERS.has(wid):
		return str(WEATHERS[wid]["short"])
	return str(WEATHERS["sunny"]["short"])


func get_weather_icon(weather_id: String = "") -> String:
	var wid: String = current_weather if weather_id == "" else weather_id
	if WEATHERS.has(wid):
		return str(WEATHERS[wid]["icon"])
	return "☀"


func get_tomorrow_tip(weather_id: String = "") -> String:
	var wid: String = tomorrow_weather if weather_id == "" else weather_id
	if WEATHERS.has(wid):
		return str(WEATHERS[wid]["tomorrow_tip"])
	return str(WEATHERS["sunny"]["tomorrow_tip"])


func get_phase_buff_hint() -> String:
	return str(_get_phase_info(current_phase_id)["buff_hint"])


func get_weather_buff_hint() -> String:
	if WEATHERS.has(current_weather):
		return str(WEATHERS[current_weather]["buff_hint"])
	return str(WEATHERS["sunny"]["buff_hint"])


## 返回简短中文加成摘要（同时涵盖当前时段与当前天气加成）
func get_active_buff_hint() -> String:
	var phase_hint: String = get_phase_buff_hint()
	var weather_hint: String = get_weather_buff_hint()
	return "%s · %s" % [phase_hint, weather_hint]


## 获取当前正在进行中的“实时经营速报”摘要（用于第 1 天未跨日时点击时间徽章查看）
func get_live_ledger_summary() -> Dictionary:
	return _build_ledger_summary(day_number, _daily_coins, _daily_fish, _prev_day_coins, true)


## 手动设置天气（便于测试或特殊事件触发）
func set_weather(weather_id: String) -> void:
	if not WEATHERS.has(weather_id):
		return
	if current_weather == weather_id:
		return
	current_weather = weather_id
	weather_changed.emit(current_weather, get_weather_display_name())


## 序列化状态供 SaveManager 持久化
func to_dict() -> Dictionary:
	return {
		"day_number": day_number,
		"day_elapsed_sec": day_elapsed_sec,
		"current_weather": current_weather,
		"tomorrow_weather": tomorrow_weather,
		"daily_coins": _daily_coins,
		"daily_fish": _daily_fish,
		"prev_day_coins": _prev_day_coins,
		"daily_building_coins": _daily_building_coins.duplicate(),
		"daily_building_fish": _daily_building_fish.duplicate(),
		"last_ledger": last_ledger.duplicate(true),
	}


## 从存档字典恢复昼夜天气与日报统计状态
func apply_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	day_number = maxi(1, int(data.get("day_number", 1)))
	day_elapsed_sec = clampf(float(data.get("day_elapsed_sec", 0.0)), 0.0, DAY_DURATION_SEC - 0.01)

	var saved_weather: String = str(data.get("current_weather", "sunny"))
	current_weather = saved_weather if WEATHERS.has(saved_weather) else "sunny"

	var saved_tomorrow: String = str(data.get("tomorrow_weather", ""))
	tomorrow_weather = saved_tomorrow if WEATHERS.has(saved_tomorrow) else _roll_weather()

	_daily_coins = maxi(0, int(data.get("daily_coins", 0)))
	_daily_fish = maxi(0, int(data.get("daily_fish", 0)))
	_prev_day_coins = maxi(0, int(data.get("prev_day_coins", 0)))

	_daily_building_coins.clear()
	var raw_b_coins: Variant = data.get("daily_building_coins", {})
	if typeof(raw_b_coins) == TYPE_DICTIONARY:
		var bc_dict: Dictionary = raw_b_coins as Dictionary
		for key in bc_dict.keys():
			_daily_building_coins[str(key)] = maxi(0, int(bc_dict[key]))

	_daily_building_fish.clear()
	var raw_b_fish: Variant = data.get("daily_building_fish", {})
	if typeof(raw_b_fish) == TYPE_DICTIONARY:
		var bf_dict: Dictionary = raw_b_fish as Dictionary
		for key in bf_dict.keys():
			_daily_building_fish[str(key)] = maxi(0, int(bf_dict[key]))

	var raw_ledger: Variant = data.get("last_ledger", {})
	if typeof(raw_ledger) == TYPE_DICTIONARY:
		last_ledger = (raw_ledger as Dictionary).duplicate(true)
	else:
		last_ledger = {}

	current_phase_id = _resolve_phase_id(day_elapsed_sec)
	phase_changed.emit(current_phase_id, get_phase_display_name(), get_phase_tint())
	weather_changed.emit(current_weather, get_weather_display_name())


func _complete_day() -> void:
	var summary: Dictionary = _build_ledger_summary(
		day_number, _daily_coins, _daily_fish, _prev_day_coins, false
	)
	last_ledger = summary.duplicate(true)
	_prev_day_coins = _daily_coins
	_daily_coins = 0
	_daily_fish = 0
	_daily_building_coins.clear()
	_daily_building_fish.clear()

	day_number += 1
	current_weather = tomorrow_weather if WEATHERS.has(tomorrow_weather) else _roll_weather()
	tomorrow_weather = _roll_weather()

	var next_phase: String = _resolve_phase_id(day_elapsed_sec)
	var phase_did_change: bool = next_phase != current_phase_id
	current_phase_id = next_phase

	if phase_did_change:
		phase_changed.emit(current_phase_id, get_phase_display_name(), get_phase_tint())
	weather_changed.emit(current_weather, get_weather_display_name())
	day_ended.emit(summary)


func _build_ledger_summary(
	day_idx: int,
	coins_total: int,
	fish_total: int,
	prev_coins_total: int,
	is_live: bool
) -> Dictionary:
	var star_shop_id: String = _pick_star_shop_id()
	var star_shop_name: String = _resolve_building_name(star_shop_id) if star_shop_id != "" else "暂无营业记录"
	var mvp_species_id: String = ""
	var mvp_species_name: String = ""

	if star_shop_id != "" and ResidentManager != null:
		var assigned: SpeciesData = ResidentManager.get_assigned_species(star_shop_id)
		if assigned != null:
			mvp_species_id = assigned.species_id
			mvp_species_name = assigned.display_name
	if mvp_species_id == "" and ResidentManager != null and not ResidentManager.residents.is_empty():
		var first_res: SpeciesData = ResidentManager.residents[0]
		if first_res != null:
			mvp_species_id = first_res.species_id
			mvp_species_name = first_res.display_name

	return {
		"day": day_idx,
		"coins": coins_total,
		"fish": fish_total,
		"prev_coins": prev_coins_total,
		"star_shop_id": star_shop_id,
		"star_shop_name": star_shop_name,
		"tomorrow_weather": tomorrow_weather,
		"tomorrow_weather_name": get_tomorrow_weather_display_name(),
		"tomorrow_tip": get_tomorrow_tip(tomorrow_weather),
		"weather": current_weather,
		"mvp_species_id": mvp_species_id,
		"mvp_species_name": mvp_species_name,
		"is_live_preview": is_live,
	}


func _pick_star_shop_id() -> String:
	var best_id: String = ""
	var best_score: int = -1
	var candidate_ids: Dictionary = {}
	for key in _daily_building_coins.keys():
		candidate_ids[str(key)] = true
	for key in _daily_building_fish.keys():
		candidate_ids[str(key)] = true

	for raw_bid in candidate_ids.keys():
		var bid: String = str(raw_bid)
		var c: int = int(_daily_building_coins.get(bid, 0))
		var f: int = int(_daily_building_fish.get(bid, 0))
		# 优先比较小鱼干收益，若纯产出建筑（如钓鱼码头）则折算鲜鱼权重
		var score: int = c * 10 + f * 25
		if score > best_score and (c > 0 or f > 0):
			best_score = score
			best_id = bid
	return best_id


func _resolve_building_name(building_id: String) -> String:
	if building_id.contains("#"):
		return "%s · %s店" % [_resolve_building_name(building_id.get_slice("#", 0)), building_id.get_slice("#", 1)]
	if building_id == "":
		return ""
	if GameManager != null and GameManager.building_catalog.has(building_id):
		var b_data: BuildingData = GameManager.building_catalog[building_id] as BuildingData
		if b_data != null and b_data.display_name != "":
			return b_data.display_name
	if FALLBACK_BUILDING_NAMES.has(building_id):
		return str(FALLBACK_BUILDING_NAMES[building_id])
	return building_id


func _roll_weather() -> String:
	var r: float = randf()
	if r < 0.55:
		return "sunny"
	if r < 0.80:
		return "rainy"
	return "sakura"


func _resolve_phase_id(elapsed: float) -> String:
	var clamped: float = clampf(elapsed, 0.0, DAY_DURATION_SEC - 0.001)
	for p in PHASES:
		if clamped >= float(p["start"]) and clamped < float(p["end"]):
			return str(p["id"])
	return "night"


func _get_phase_index(phase_id: String) -> int:
	for i in range(PHASES.size()):
		if str(PHASES[i]["id"]) == phase_id:
			return i
	return 0


func _get_phase_info(phase_id: String) -> Dictionary:
	for p in PHASES:
		if str(p["id"]) == phase_id:
			return p
	return PHASES[0]
