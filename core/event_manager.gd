extends Node

## 限时小镇节庆与 VIP 稀客探店事件管理器（v2.3 Autoload: EventManager）
## 负责驱动三大动态事件：
## 1. seafood_festival（海滨鱼干节）：持续 120s，全城店铺收益 ×2.0；
## 2. vip_visit（VIP 稀客探店挑战）：持续 90s，随机选中已建造可玩店铺与 VIP 评审，完成对应小游戏赢取 3 倍小鱼干 + 繁荣度 + 口碑；
## 3. rainy_rare_stray（雨天稀有流浪猫热潮）：持续 75s，雨天自动触发（不打断进行中的节庆/VIP）。

signal event_started(event_data: Dictionary)
signal event_ended(event_id: String)
signal vip_challenge_completed(reward: Dictionary)

const EVENT_SEAFOOD_FESTIVAL: String = "seafood_festival"
const EVENT_VIP_VISIT: String = "vip_visit"
const EVENT_RAINY_RARE_STRAY: String = "rainy_rare_stray"

const SEAFOOD_FESTIVAL_DURATION_SEC: float = 120.0
const VIP_VISIT_DURATION_SEC: float = 90.0
const RAINY_STRAY_DURATION_SEC: float = 75.0

const FESTIVAL_INCOME_MULTIPLIER: float = 2.0
const VIP_MIN_BONUS_COINS: int = 180
const VIP_BONUS_FAME: int = 30
const VIP_BONUS_REPUTATION: int = 40

const INITIAL_EVENT_DELAY_SEC: float = 70.0
const SUBSEQUENT_EVENT_INTERVAL_SEC: float = 165.0

const PLAYABLE_VIP_SHOPS: Array[String] = [
	"shop_cat_meal",
	"shop_grilled_fish",
	"shop_grooming",
	"shop_dog_bbq",
]

const FALLBACK_SHOP_NAMES: Dictionary = {
	"shop_cat_meal": "鲜食猫饭馆",
	"shop_grilled_fish": "炙烤小鱼干摊",
	"shop_grooming": "蓬松洗护屋",
	"shop_dog_bbq": "汪汪大骨头烧烤摊",
}

const VIP_PERSONAS: Array[Dictionary] = [
	{
		"name": "美食家布偶评审",
		"species_id": "cat_ragdoll",
		"requires_district": "",
	},
	{
		"name": "网红橘座评委",
		"species_id": "cat_orange",
		"requires_district": "",
	},
	{
		"name": "柴犬美食博主",
		"species_id": "dog_shiba",
		"requires_district": "dog_park",
	},
]

var _active_event: Dictionary = {}
var _next_event_timer: float = INITIAL_EVENT_DELAY_SEC
var _last_scheduled_event_id: String = ""


func _ready() -> void:
	if TimeWeatherManager != null and not TimeWeatherManager.weather_changed.is_connected(_on_weather_changed):
		TimeWeatherManager.weather_changed.connect(_on_weather_changed)


func _exit_tree() -> void:
	if TimeWeatherManager != null and TimeWeatherManager.weather_changed.is_connected(_on_weather_changed):
		TimeWeatherManager.weather_changed.disconnect(_on_weather_changed)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	if MiniGameBridge != null and MiniGameBridge.is_in_minigame:
		return
	tick_scheduler(delta)


## 推进事件计时器与自动排期（供 _process 与无头测试确定性推进使用）
func tick_scheduler(delta_sec: float) -> void:
	if delta_sec <= 0.0:
		return
	if is_event_active():
		var rem: float = float(_active_event.get("remaining_sec", 0.0)) - delta_sec
		_active_event["remaining_sec"] = maxf(0.0, rem)
		if rem <= 0.0:
			_end_active_event()
		return

	_next_event_timer -= delta_sec
	if _next_event_timer <= 0.0:
		_next_event_timer = SUBSEQUENT_EVENT_INTERVAL_SEC
		_roll_and_trigger_scheduled_event()


## 手动或系统触发指定动态事件；若已有活跃事件会先干净结束旧事件
func trigger_event(event_id: String, target_shop_id: String = "") -> Dictionary:
	var new_event: Dictionary = _build_event_payload(event_id, target_shop_id)
	if new_event.is_empty():
		return {}

	if is_event_active():
		_end_active_event()

	_active_event = new_event
	_next_event_timer = SUBSEQUENT_EVENT_INTERVAL_SEC
	if event_id == EVENT_SEAFOOD_FESTIVAL or event_id == EVENT_VIP_VISIT:
		_last_scheduled_event_id = event_id

	var snapshot: Dictionary = get_active_event()
	event_started.emit(snapshot)
	return snapshot


func is_event_active() -> bool:
	return not _active_event.is_empty() and not str(_active_event.get("id", "")).is_empty()


func get_active_event() -> Dictionary:
	if not is_event_active():
		return {}
	return _active_event.duplicate(true)


func is_festival_active() -> bool:
	return is_event_active() and str(_active_event.get("id", "")) == EVENT_SEAFOOD_FESTIVAL


func get_festival_income_multiplier() -> float:
	if is_festival_active():
		return FESTIVAL_INCOME_MULTIPLIER
	return 1.0


func get_active_vip_shop_id() -> String:
	if is_event_active() and str(_active_event.get("id", "")) == EVENT_VIP_VISIT:
		return str(_active_event.get("target_shop_id", ""))
	return ""


func get_remaining_sec() -> float:
	if not is_event_active():
		return 0.0
	return maxf(0.0, float(_active_event.get("remaining_sec", 0.0)))


## 当玩家完成 VIP 探店目标店铺小游戏时结算 3 倍小鱼干额外奖励、繁荣度与店铺口碑
func consume_vip_challenge_reward(building_id: String, stars: int, base_coins: int, instance_id: String = "") -> Dictionary:
	var empty_res: Dictionary = {
		"triggered": false,
		"building_id": building_id,
		"stars": stars,
		"bonus_coins": 0,
		"bonus_fame": 0,
		"bonus_reputation": 0,
		"message": "",
	}
	if building_id.is_empty() or stars < 2:
		return empty_res
	if not is_event_active() or str(_active_event.get("id", "")) != EVENT_VIP_VISIT:
		return empty_res
	if str(_active_event.get("target_shop_id", "")) != building_id:
		return empty_res

	var vip_name: String = str(_active_event.get("vip_name", "VIP 评审"))
	var vip_species_id: String = str(_active_event.get("vip_species_id", "cat_ragdoll"))
	var shop_name: String = str(_active_event.get("target_shop_name", _resolve_shop_display_name(building_id)))

	var safe_base: int = maxi(0, base_coins)
	var bonus_coins: int = maxi(VIP_MIN_BONUS_COINS, safe_base * 2)
	var bonus_fame: int = VIP_BONUS_FAME
	var bonus_reputation: int = VIP_BONUS_REPUTATION

	if EconomyManager != null:
		EconomyManager.add_coins(bonus_coins)
		EconomyManager.add_fame(bonus_fame)
	if TimeWeatherManager != null and bonus_coins > 0:
		TimeWeatherManager.record_daily_income(instance_id if instance_id else building_id, bonus_coins, 0)
	if RecipeManager != null and RecipeManager.has_method("add_shop_reputation"):
		RecipeManager.add_shop_reputation(building_id, bonus_reputation, true)
	if AudioManager != null:
		AudioManager.play_sfx("stage_sparkle", -1.0, 0.03)

	var star_phrase: String = "%d★ 盛赞" % stars if stars > 0 else "热情好评"
	var msg: String = "⭐ VIP 探店圆满成功！%s对「%s」给出%s：额外奖励 +%d 小鱼干、+%d 繁荣度、+%d 店铺口碑！" % [
		vip_name,
		shop_name,
		star_phrase,
		bonus_coins,
		bonus_fame,
		bonus_reputation,
	]

	var reward: Dictionary = {
		"triggered": true,
		"building_id": building_id,
		"stars": stars,
		"bonus_coins": bonus_coins,
		"bonus_fame": bonus_fame,
		"bonus_reputation": bonus_reputation,
		"vip_name": vip_name,
		"vip_species_id": vip_species_id,
		"shop_name": shop_name,
		"message": msg,
	}

	_end_active_event()
	vip_challenge_completed.emit(reward)
	return reward


func to_dict() -> Dictionary:
	return {
		"next_event_timer": _next_event_timer,
		"last_scheduled_event_id": _last_scheduled_event_id,
		"active_event": _active_event.duplicate(true),
	}


func apply_dict(data: Dictionary) -> void:
	var prev_id: String = str(_active_event.get("id", "")) if is_event_active() else ""
	_active_event.clear()

	if data.is_empty():
		_next_event_timer = INITIAL_EVENT_DELAY_SEC
		_last_scheduled_event_id = ""
		if not prev_id.is_empty():
			event_ended.emit(prev_id)
		return

	_next_event_timer = maxf(0.0, float(data.get("next_event_timer", INITIAL_EVENT_DELAY_SEC)))
	_last_scheduled_event_id = str(data.get("last_scheduled_event_id", ""))

	var raw_active: Variant = data.get("active_event", {})
	if typeof(raw_active) == TYPE_DICTIONARY:
		var ev_dict: Dictionary = raw_active as Dictionary
		var restored: Dictionary = _sanitize_saved_event(ev_dict)
		if not restored.is_empty():
			_active_event = restored
			if not prev_id.is_empty() and prev_id != str(_active_event["id"]):
				event_ended.emit(prev_id)
			event_started.emit(get_active_event())
			return

	if not prev_id.is_empty():
		event_ended.emit(prev_id)


func _on_weather_changed(weather_id: String, _display_name: String) -> void:
	if weather_id != "rainy":
		return
	# 不打断进行中的海滨鱼干节或 VIP 探店，也避免重复覆盖已激活的雨天热潮
	if is_event_active():
		return
	trigger_event(EVENT_RAINY_RARE_STRAY)


func _roll_and_trigger_scheduled_event() -> void:
	var candidates: Array[String] = [EVENT_SEAFOOD_FESTIVAL, EVENT_VIP_VISIT]
	var chosen: String = candidates[randi() % candidates.size()]
	if candidates.size() > 1 and chosen == _last_scheduled_event_id and randf() < 0.7:
		chosen = EVENT_VIP_VISIT if _last_scheduled_event_id == EVENT_SEAFOOD_FESTIVAL else EVENT_SEAFOOD_FESTIVAL
	trigger_event(chosen)


func _end_active_event() -> void:
	if not is_event_active():
		return
	var ended_id: String = str(_active_event.get("id", ""))
	_active_event.clear()
	_next_event_timer = SUBSEQUENT_EVENT_INTERVAL_SEC
	if not ended_id.is_empty():
		event_ended.emit(ended_id)


func _build_event_payload(event_id: String, target_shop_id: String) -> Dictionary:
	match event_id:
		EVENT_SEAFOOD_FESTIVAL:
			return {
				"id": EVENT_SEAFOOD_FESTIVAL,
				"title": "🎉 海滨鱼干节！全城店铺收益 ×2",
				"duration_sec": SEAFOOD_FESTIVAL_DURATION_SEC,
				"remaining_sec": SEAFOOD_FESTIVAL_DURATION_SEC,
				"income_multiplier": FESTIVAL_INCOME_MULTIPLIER,
				"target_shop_id": "",
				"target_shop_name": "",
				"vip_name": "",
				"vip_species_id": "",
			}
		EVENT_VIP_VISIT:
			var shop_id: String = target_shop_id if not target_shop_id.is_empty() else _pick_random_placed_vip_shop()
			var shop_name: String = _resolve_shop_display_name(shop_id)
			var persona: Dictionary = _pick_random_vip_persona()
			var vip_name: String = str(persona.get("name", "美食家布偶评审"))
			var vip_species_id: String = str(persona.get("species_id", "cat_ragdoll"))
			return {
				"id": EVENT_VIP_VISIT,
				"title": "⭐ VIP 探店：%s正在「%s」门口等候！" % [vip_name, shop_name],
				"duration_sec": VIP_VISIT_DURATION_SEC,
				"remaining_sec": VIP_VISIT_DURATION_SEC,
				"income_multiplier": 1.0,
				"target_shop_id": shop_id,
				"target_shop_name": shop_name,
				"vip_name": vip_name,
				"vip_species_id": vip_species_id,
			}
		EVENT_RAINY_RARE_STRAY:
			return {
				"id": EVENT_RAINY_RARE_STRAY,
				"title": "🌧 雨天奇遇：稀有花色的小猫正在街角徘徊！",
				"duration_sec": RAINY_STRAY_DURATION_SEC,
				"remaining_sec": RAINY_STRAY_DURATION_SEC,
				"income_multiplier": 1.0,
				"target_shop_id": "",
				"target_shop_name": "",
				"vip_name": "",
				"vip_species_id": "",
			}
		_:
			return {}


func _sanitize_saved_event(raw: Dictionary) -> Dictionary:
	var eid: String = str(raw.get("id", ""))
	if eid != EVENT_SEAFOOD_FESTIVAL and eid != EVENT_VIP_VISIT and eid != EVENT_RAINY_RARE_STRAY:
		return {}
	var rem: float = float(raw.get("remaining_sec", 0.0))
	if rem <= 0.0:
		return {}

	var default_dur: float = SEAFOOD_FESTIVAL_DURATION_SEC
	if eid == EVENT_VIP_VISIT:
		default_dur = VIP_VISIT_DURATION_SEC
	elif eid == EVENT_RAINY_RARE_STRAY:
		default_dur = RAINY_STRAY_DURATION_SEC

	var dur: float = maxf(rem, float(raw.get("duration_sec", default_dur)))
	var shop_id: String = str(raw.get("target_shop_id", ""))
	var shop_name: String = str(raw.get("target_shop_name", ""))
	var vip_name: String = str(raw.get("vip_name", ""))
	var vip_species_id: String = str(raw.get("vip_species_id", ""))
	var title: String = str(raw.get("title", ""))

	if eid == EVENT_VIP_VISIT:
		if shop_id.is_empty():
			shop_id = _pick_random_placed_vip_shop()
		if shop_name.is_empty():
			shop_name = _resolve_shop_display_name(shop_id)
		if vip_name.is_empty():
			vip_name = "美食家布偶评审"
		if vip_species_id.is_empty():
			vip_species_id = "cat_ragdoll"
		if title.is_empty():
			title = "⭐ VIP 探店：%s正在「%s」门口等候！" % [vip_name, shop_name]
	elif eid == EVENT_SEAFOOD_FESTIVAL and title.is_empty():
		title = "🎉 海滨鱼干节！全城店铺收益 ×2"
	elif eid == EVENT_RAINY_RARE_STRAY and title.is_empty():
		title = "🌧 雨天奇遇：稀有花色的小猫正在街角徘徊！"

	return {
		"id": eid,
		"title": title,
		"duration_sec": dur,
		"remaining_sec": rem,
		"income_multiplier": FESTIVAL_INCOME_MULTIPLIER if eid == EVENT_SEAFOOD_FESTIVAL else 1.0,
		"target_shop_id": shop_id,
		"target_shop_name": shop_name,
		"vip_name": vip_name,
		"vip_species_id": vip_species_id,
	}


func _pick_random_placed_vip_shop() -> String:
	var placed_playable: Array[String] = []
	if GameManager != null:
		for entry in GameManager.placed_buildings:
			var bid: String = str(entry.get("building_id", ""))
			if (PLAYABLE_VIP_SHOPS.has(bid) or PackLoader.shop_features(bid).get("vip", false)) and not placed_playable.has(bid):
				placed_playable.append(bid)
	if not placed_playable.is_empty():
		return placed_playable[randi() % placed_playable.size()]
	return "shop_cat_meal"


func _pick_random_vip_persona() -> Dictionary:
	var pool: Array[Dictionary] = []
	for persona in VIP_PERSONAS:
		var req_district: String = str(persona.get("requires_district", ""))
		if req_district.is_empty() or _is_district_unlocked(req_district):
			pool.append(persona)
	if pool.is_empty():
		return VIP_PERSONAS[0]
	return pool[randi() % pool.size()]


func _is_district_unlocked(district_id: String) -> bool:
	if GameManager != null and GameManager.unlocked_districts.has(district_id):
		return true
	if PackLoader != null and PackLoader.has_method("is_district_unlocked"):
		return bool(PackLoader.is_district_unlocked(district_id))
	return false


func _resolve_shop_display_name(shop_id: String) -> String:
	if shop_id.is_empty():
		return ""
	if GameManager != null and GameManager.building_catalog.has(shop_id):
		var b_data: BuildingData = GameManager.building_catalog[shop_id] as BuildingData
		if b_data != null and not b_data.display_name.is_empty():
			return b_data.display_name
	if FALLBACK_SHOP_NAMES.has(shop_id):
		return str(FALLBACK_SHOP_NAMES[shop_id])
	return shop_id
