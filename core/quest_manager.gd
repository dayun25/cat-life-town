extends Node

## 镇长成长等级、10 步主线里程碑与每日 3 单委托板引擎（Autoload: QuestManager）
## 自动监听 EconomyManager / MiniGameBridge / ResidentManager / GameManager / PackLoader 信号，
## 零紧耦合推进长短线目标，并提供 to_dict / apply_dict 供 SaveManager 持久化。

signal mayor_rank_changed(new_level: int, title: String)
signal quests_updated()
signal milestone_completed(milestone: Dictionary)

const MAYOR_RANK_THRESHOLDS: Array[int] = [0, 30, 80, 160, 280, 440, 650, 920, 1250, 1650]
const MAYOR_RANK_TITLES: Array[String] = [
	"初来乍到",
	"街角暖意",
	"烟火市集",
	"萌宠社区",
	"跨桥新章",
	"海滨小镇",
	"萌宠名城",
	"繁华港湾",
	"明星之都",
	"萌宠大都市",
]

const DAILY_CHEST_REWARD_COINS: int = 200
const DAILY_CHEST_REWARD_FAME: int = 30
const MAIN_MILESTONES: Array[Dictionary] = [
	{
		"id": "ms_01_first_shop",
		"title": "完成 1 局任意店铺手操营业",
		"hint": "点击小镇里的任意营业店铺进店手操完成 1 局吧~",
		"metric": "shop_games",
		"target": 1,
		"reward_coins": 120,
		"reward_fame": 20,
	},
	{
		"id": "ms_02_assign_staff",
		"title": "派驻 1 只小猫到店铺打工",
		"hint": "打开「图鉴」为任意店铺派驻 1 只小猫店员~",
		"metric": "staff_assigned",
		"target": 1,
		"reward_coins": 100,
		"reward_fame": 20,
	},
	{
		"id": "ms_03_fishing_pier",
		"title": "在钓鱼码头完成 1 局钓鱼",
		"hint": "点击河畔的「钓鱼码头」亲手钓上一批鲜鱼~",
		"metric": "fishing_games",
		"target": 1,
		"reward_coins": 130,
		"reward_fame": 20,
	},
	{
		"id": "ms_04_rescue_cat",
		"title": "救助并收编 1 只新猫咪居民",
		"hint": "点击街角的脏流浪猫，或在洗护屋完成救助收编~",
		"metric": "residents_rescued",
		"target": 1,
		"reward_coins": 150,
		"reward_fame": 25,
	},
	{
		"id": "ms_05_build_new",
		"title": "建造 1 座新建筑或景观",
		"hint": "打开底部「建造」抽屉，在空地上添置新建筑或景观~",
		"metric": "buildings_built",
		"target": 1,
		"reward_coins": 160,
		"reward_fame": 25,
	},
	{
		"id": "ms_06_upgrade_shop",
		"title": "将任意一家店铺升级到 Lv.2",
		"hint": "攒够小鱼干升级任意一家店铺，解锁更高经营收益~",
		"metric": "shop_lv2",
		"target": 1,
		"reward_coins": 220,
		"reward_fame": 35,
	},
	{
		"id": "ms_07_collect_5_cats",
		"title": "收集 5 种不同品种的猫咪",
		"hint": "持续救助街角不同花色的流浪猫，充实小镇猫咪图鉴~",
		"metric": "cat_species_count",
		"target": 5,
		"reward_coins": 260,
		"reward_fame": 40,
	},
	{
		"id": "ms_08_unlock_dog_park",
		"title": "修复东侧断桥，开通汪汪公园区",
		"hint": "点击东侧断桥或底部「狗区」按钮修复桥梁，迎接狗狗好友~",
		"metric": "dog_park_unlocked",
		"target": 1,
		"reward_coins": 300,
		"reward_fame": 50,
	},
	{
		"id": "ms_09_dog_bbq",
		"title": "建造并营业 1 局汪汪大骨头烧烤摊",
		"hint": "开通汪汪公园区后，建造「汪汪大骨头烧烤摊」并营业 1 局~",
		"metric": "dog_bbq_ready_and_played",
		"target": 2,
		"reward_coins": 320,
		"reward_fame": 50,
	},
	{
		"id": "ms_10_fame_400",
		"title": "小镇繁荣度达到 400",
		"hint": "不断营业、完成每日委托与建设小镇，向繁华名城进发！",
		"metric": "fame_total",
		"target": 400,
		"reward_coins": 500,
		"reward_fame": 80,
	},
	{
		"id": "ms_11_warm_spring", "title": "陪水豚泡一次暖汤",
		"hint": "开通温泉谷，建一座温泉屋，完成一次柚子浴。",
		"metric": "onsen_games", "target": 1, "reward_coins": 260, "reward_fame": 55,
	},
	{
		"id": "ms_12_north", "title": "在北坡和居民野餐",
		"hint": "在扩建面板开放北坡，给风车下的居民带一份南瓜。",
		"metric": "north_picnic", "target": 1, "reward_coins": 250, "reward_fame": 55,
	},
	{
		"id": "ms_13_beacon", "title": "点亮南岬夜市",
		"hint": "繁荣达到 650 后解锁南岬灯塔，在夜晚完成一场营业。",
		"metric": "night_market", "target": 1, "reward_coins": 300, "reward_fame": 65,
	},
	{
		"id": "ms_14_neighbors", "title": "认识全部六种猫",
		"hint": "在洗护屋救助不同花色的小猫，雨天更容易遇到稀有花色。",
		"metric": "cat_species_count", "target": 6, "reward_coins": 310, "reward_fame": 65,
	},
	{
		"id": "ms_15_fame_920", "title": "小镇来信",
		"hint": "让小镇繁荣度达到 920，给准备去神社旅行的猫咪写封回信。",
		"metric": "fame_total", "target": 920, "reward_coins": 320, "reward_fame": 70,
	},
	{
		"id": "ms_16_sakura", "title": "樱花树下的合照",
		"hint": "繁荣度达到 1250 后开放樱花神社，带领养的小猫去拍一张照。",
		"metric": "shrine_photo", "target": 1, "reward_coins": 360, "reward_fame": 85,
	},
	{
		"id": "ms_17_master", "title": "海港十级镇长",
		"hint": "继续照顾居民、研究菜品、完成每日委托，繁荣度达到 1650。",
		"metric": "fame_total", "target": 1650, "reward_coins": 500, "reward_fame": 100,
	},
]

# 每日 3 单委托模板池：每天从 3 个槽位各抽取 1 单，确保「经营 + 手操 + 养成/建设」均衡
const DAILY_SLOT_ECONOMY: Array[Dictionary] = [
	{
		"id": "daily_earn_coins_200",
		"title": "赚取 200 小鱼干",
		"category": "经营",
		"metric": "coins_earned",
		"target": 200,
		"reward_coins": 80,
		"reward_fame": 10,
	},
	{
		"id": "daily_harvest_fish_8",
		"title": "收获 8 条鲜鱼",
		"category": "渔获",
		"metric": "fish_earned",
		"target": 8,
		"reward_coins": 90,
		"reward_fame": 12,
	},
	{
		"id": "daily_earn_coins_320",
		"title": "累计赚取 320 小鱼干",
		"category": "经营",
		"metric": "coins_earned",
		"target": 320,
		"reward_coins": 120,
		"reward_fame": 15,
	},
]

const DAILY_SLOT_GAMEPLAY: Array[Dictionary] = [
	{
		"id": "daily_play_shops_2",
		"title": "完成 2 局店铺营业",
		"category": "营业",
		"metric": "shop_games",
		"target": 2,
		"reward_coins": 110,
		"reward_fame": 15,
	},
	{
		"id": "daily_fishing_1",
		"title": "在钓鱼码头完成 1 局钓鱼",
		"category": "钓鱼",
		"metric": "fishing_games",
		"target": 1,
		"reward_coins": 95,
		"reward_fame": 12,
	},
	{
		"id": "daily_three_star_1",
		"title": "取得 1 次 3 星好评营业",
		"category": "口碑",
		"metric": "three_star_games",
		"target": 1,
		"reward_coins": 120,
		"reward_fame": 16,
	},
]

const DAILY_SLOT_TOWN: Array[Dictionary] = [
	{
		"id": "daily_harvest_fish_8_day1",
		"title": "收获 8 条鲜鱼",
		"category": "渔获",
		"metric": "fish_earned",
		"target": 8,
		"reward_coins": 90,
		"reward_fame": 12,
	},
	{
		"id": "daily_rescue_cat_1",
		"title": "救助 1 只小猫",
		"category": "救助",
		"metric": "residents_added",
		"target": 1,
		"reward_coins": 110,
		"reward_fame": 15,
	},
	{
		"id": "daily_upgrade_shop_1",
		"title": "升级 1 次店铺",
		"category": "升级",
		"metric": "shop_upgrades",
		"target": 1,
		"reward_coins": 130,
		"reward_fame": 18,
	},
	{
		"id": "daily_staff_assign_1",
		"title": "调整 1 次猫咪店员排班",
		"category": "排班",
		"metric": "staff_changes",
		"target": 1,
		"reward_coins": 80,
		"reward_fame": 10,
	},
	{
		"id": "daily_build_structure_1",
		"title": "建造 1 座建筑或景观",
		"category": "建造",
		"metric": "buildings_built",
		"target": 1,
		"reward_coins": 120,
		"reward_fame": 15,
	},
]

var current_day: int = 1
var current_milestone_index: int = 0
var claimed_milestone_ids: Array[String] = []
var daily_orders: Array[Dictionary] = []
var daily_chest_claimed: bool = false

var _current_mayor_level: int = 1
var _last_coins: int = 0
var _last_fish: int = 0
var _last_fame: int = 0
var _is_loading: bool = false
var _is_granting_reward: bool = false
var _notified_milestone_ids: Dictionary = {} # milestone_id -> true
var last_rollover: Dictionary = {}

var _stats: Dictionary = {
	"shop_games_completed": 0,
	"fishing_games_completed": 0,
	"dog_bbq_games_completed": 0,
	"dog_bbq_built": 0,
	"onsen_games": 0, "north_picnic": 0, "night_market": 0, "shrine_photo": 0,
	"staff_assigned_ever": 0,
	"residents_rescued": 0,
	"buildings_built": 0,
	"shop_upgraded_lv2": 0,
	"total_coins_earned": 0,
	"total_fish_earned": 0,
}


func _ready() -> void:
	_last_coins = EconomyManager.coins
	_last_fish = EconomyManager.fish
	_last_fame = EconomyManager.fame
	_current_mayor_level = get_mayor_rank_level(EconomyManager.fame)
	_generate_daily_orders(current_day)
	_connect_autoload_signals()


func reset_town() -> void:
	for key in _stats:
		_stats[key] = 0
	current_day = 1
	current_milestone_index = 0
	claimed_milestone_ids.clear()
	_notified_milestone_ids.clear()
	last_rollover.clear()
	daily_chest_claimed = false
	_generate_daily_orders(1)
	set_loading_state(false)


func _connect_autoload_signals() -> void:
	EconomyManager.coins_received.connect(_on_coins_received)
	if not EconomyManager.resources_changed.is_connected(_on_resources_changed):
		EconomyManager.resources_changed.connect(_on_resources_changed)
	if not MiniGameBridge.minigame_completed.is_connected(_on_minigame_completed):
		MiniGameBridge.minigame_completed.connect(_on_minigame_completed)
	if not ResidentManager.cat_rescued.is_connected(_on_resident_added):
		ResidentManager.cat_rescued.connect(_on_resident_added)
	if not ResidentManager.manual_assignment_changed.is_connected(_on_staff_assignments_changed):
		ResidentManager.manual_assignment_changed.connect(_on_staff_assignments_changed)
	if not GameManager.building_registered.is_connected(_on_building_registered):
		GameManager.building_registered.connect(_on_building_registered)
	if not GameManager.shop_level_changed.is_connected(_on_shop_level_changed):
		GameManager.shop_level_changed.connect(_on_shop_level_changed)
	if not PackLoader.pack_unlocked.is_connected(_on_pack_unlocked):
		PackLoader.pack_unlocked.connect(_on_pack_unlocked)


# ---------------------------------------------------------------------------
# 镇长成长等级（Lv.1 ~ Lv.10）
# ---------------------------------------------------------------------------

func get_mayor_rank_level(fame_value: int = -1) -> int:
	var f: int = EconomyManager.fame if fame_value < 0 else fame_value
	var level: int = 1
	for i in range(MAYOR_RANK_THRESHOLDS.size()):
		if f >= MAYOR_RANK_THRESHOLDS[i]:
			level = i + 1
		else:
			break
	return clampi(level, 1, MAYOR_RANK_TITLES.size())


func get_mayor_rank_title(level: int = -1) -> String:
	var lv: int = get_mayor_rank_level() if level < 0 else clampi(level, 1, MAYOR_RANK_TITLES.size())
	return MAYOR_RANK_TITLES[lv - 1]


func get_mayor_rank_info() -> Dictionary:
	var fame_val: int = EconomyManager.fame
	var lv: int = get_mayor_rank_level(fame_val)
	var max_lv: int = MAYOR_RANK_TITLES.size()
	var is_max: bool = lv >= max_lv
	var cur_th: int = MAYOR_RANK_THRESHOLDS[lv - 1]
	var next_th: int = cur_th if is_max else MAYOR_RANK_THRESHOLDS[lv]
	var next_title: String = "" if is_max else MAYOR_RANK_TITLES[lv]
	var ratio: float = 1.0
	if not is_max and next_th > cur_th:
		ratio = clampf(float(fame_val - cur_th) / float(next_th - cur_th), 0.0, 1.0)
	return {
		"level": lv,
		"max_level": max_lv,
		"title": MAYOR_RANK_TITLES[lv - 1],
		"fame": fame_val,
		"current_threshold": cur_th,
		"next_threshold": next_th,
		"next_title": next_title,
		"progress_ratio": ratio,
		"is_max": is_max,
	}


# ---------------------------------------------------------------------------
# 主线里程碑（10 步顺序推进）
# ---------------------------------------------------------------------------

func are_all_milestones_claimed() -> bool:
	return current_milestone_index >= MAIN_MILESTONES.size()


func get_current_milestone() -> Dictionary:
	if are_all_milestones_claimed():
		return {}
	var def: Dictionary = MAIN_MILESTONES[current_milestone_index]
	var target: int = int(def["target"])
	var progress: int = clampi(_evaluate_milestone_progress(str(def["metric"])), 0, target)
	var completed: bool = progress >= target
	return {
		"id": str(def["id"]),
		"step": current_milestone_index + 1,
		"total_steps": MAIN_MILESTONES.size(),
		"title": str(def["title"]),
		"hint": str(def["hint"]),
		"metric": str(def["metric"]),
		"progress": progress,
		"target": target,
		"reward_coins": int(def["reward_coins"]),
		"reward_fame": int(def["reward_fame"]),
		"completed": completed,
		"claimed": false,
	}


func can_claim_current_milestone() -> bool:
	var ms: Dictionary = get_current_milestone()
	if ms.is_empty():
		return false
	return bool(ms.get("completed", false))


func claim_current_milestone() -> bool:
	if not can_claim_current_milestone():
		return false
	var ms: Dictionary = get_current_milestone()
	var ms_id: String = str(ms["id"])
	var reward_coins: int = int(ms["reward_coins"])
	var reward_fame: int = int(ms["reward_fame"])

	if not claimed_milestone_ids.has(ms_id):
		claimed_milestone_ids.append(ms_id)
	current_milestone_index = mini(current_milestone_index + 1, MAIN_MILESTONES.size())

	_grant_reward(reward_coins, reward_fame)
	if are_all_milestones_claimed():
		AudioManager.play_sfx("stage_sparkle", -1.0, 0.04)
	else:
		AudioManager.play_sfx("coin_earn", -1.0, 0.04)

	_check_milestone_completion_notification()
	quests_updated.emit()
	SaveManager.save_game()
	return true


# ---------------------------------------------------------------------------
# 每日 3 单委托板与每日全勤宝箱
# ---------------------------------------------------------------------------

func refresh_daily_orders_for_day(day_num: int, force: bool = false) -> void:
	var safe_day: int = maxi(1, day_num)
	if not force and safe_day == current_day and daily_orders.size() == 3:
		return
	if current_day < safe_day:
		_settle_unclaimed_orders()
	current_day = safe_day
	daily_chest_claimed = false
	_generate_daily_orders(safe_day)
	quests_updated.emit()


func _settle_unclaimed_orders() -> void:
	var coins := 0
	var fame := 0
	for i in range(daily_orders.size()):
		if can_claim_daily_order(i):
			daily_orders[i]["claimed"] = true
			coins += int(daily_orders[i]["reward_coins"])
			fame += int(daily_orders[i]["reward_fame"])
	if can_claim_daily_bonus_chest():
		daily_chest_claimed = true
		coins += DAILY_CHEST_REWARD_COINS
		fame += DAILY_CHEST_REWARD_FAME
	last_rollover = {"day": current_day, "coins": coins, "fame": fame}
	if coins > 0 or fame > 0:
		_grant_reward(coins, fame)
		GameManager.show_toast("昨日未领奖励已送达：+%d 小鱼干，+%d 繁荣度" % [coins, fame])


func get_daily_orders() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(daily_orders.size()):
		var order: Dictionary = daily_orders[i]
		var target: int = maxi(1, int(order.get("target", 1)))
		var progress: int = clampi(int(order.get("progress", 0)), 0, target)
		var claimed: bool = bool(order.get("claimed", false))
		out.append({
			"index": i,
			"id": str(order.get("id", "")),
			"title": str(order.get("title", "")),
			"category": str(order.get("category", "委托")),
			"metric": str(order.get("metric", "")),
			"progress": progress,
			"target": target,
			"reward_coins": int(order.get("reward_coins", 0)),
			"reward_fame": int(order.get("reward_fame", 0)),
			"completed": progress >= target,
			"claimed": claimed,
		})
	return out


func can_claim_daily_order(index: int) -> bool:
	if index < 0 or index >= daily_orders.size():
		return false
	var order: Dictionary = daily_orders[index]
	if bool(order.get("claimed", false)):
		return false
	return int(order.get("progress", 0)) >= maxi(1, int(order.get("target", 1)))


func claim_daily_order(index: int) -> bool:
	if not can_claim_daily_order(index):
		return false
	var order: Dictionary = daily_orders[index]
	order["claimed"] = true
	var reward_coins: int = int(order.get("reward_coins", 0))
	var reward_fame: int = int(order.get("reward_fame", 0))

	_grant_reward(reward_coins, reward_fame)
	AudioManager.play_sfx("coin_earn", -1.0, 0.04)

	_check_milestone_completion_notification()
	quests_updated.emit()
	SaveManager.save_game()
	return true


func get_claimed_daily_count() -> int:
	var count: int = 0
	for order in daily_orders:
		if bool(order.get("claimed", false)):
			count += 1
	return count


func is_daily_chest_unlocked() -> bool:
	return daily_orders.size() >= 3 and get_claimed_daily_count() >= daily_orders.size()


func can_claim_daily_bonus_chest() -> bool:
	return is_daily_chest_unlocked() and not daily_chest_claimed


func claim_daily_bonus_chest() -> bool:
	if not can_claim_daily_bonus_chest():
		return false
	daily_chest_claimed = true

	_grant_reward(DAILY_CHEST_REWARD_COINS, DAILY_CHEST_REWARD_FAME)
	AudioManager.play_sfx("stage_sparkle", -1.0, 0.04)

	_check_milestone_completion_notification()
	quests_updated.emit()
	SaveManager.save_game()
	return true


func get_claimable_count() -> int:
	var count: int = 0
	if can_claim_current_milestone():
		count += 1
	for i in range(daily_orders.size()):
		if can_claim_daily_order(i):
			count += 1
	if can_claim_daily_bonus_chest():
		count += 1
	return count


func has_any_claimable() -> bool:
	return get_claimable_count() > 0


# ---------------------------------------------------------------------------
# 存档序列化（供 SaveManager 调用）
# ---------------------------------------------------------------------------

func set_loading_state(loading: bool) -> void:
	_is_loading = loading
	if not loading:
		_last_coins = EconomyManager.coins
		_last_fish = EconomyManager.fish
		_last_fame = EconomyManager.fame
		_current_mayor_level = get_mayor_rank_level(EconomyManager.fame)


func to_dict() -> Dictionary:
	var orders_copy: Array[Dictionary] = []
	for order in daily_orders:
		orders_copy.append({
			"id": str(order.get("id", "")),
			"title": str(order.get("title", "")),
			"category": str(order.get("category", "委托")),
			"metric": str(order.get("metric", "")),
			"progress": int(order.get("progress", 0)),
			"target": int(order.get("target", 1)),
			"reward_coins": int(order.get("reward_coins", 0)),
			"reward_fame": int(order.get("reward_fame", 0)),
			"claimed": bool(order.get("claimed", false)),
		})
	var notified_list: Array[String] = []
	for k in _notified_milestone_ids.keys():
		notified_list.append(str(k))
	return {
		"version": 1,
		"current_day": current_day,
		"current_milestone_index": current_milestone_index,
		"claimed_milestone_ids": claimed_milestone_ids.duplicate(),
		"notified_milestone_ids": notified_list,
		"daily_chest_claimed": daily_chest_claimed,
		"daily_orders": orders_copy,
		"stats": _stats.duplicate(),
		"last_rollover": last_rollover.duplicate(),
	}


func apply_dict(data: Dictionary) -> void:
	_is_loading = true
	if data.is_empty():
		_last_coins = EconomyManager.coins
		_last_fish = EconomyManager.fish
		_last_fame = EconomyManager.fame
		_current_mayor_level = get_mayor_rank_level(EconomyManager.fame)
		_is_loading = false
		quests_updated.emit()
		return

	last_rollover = data.get("last_rollover", {}) if data.get("last_rollover") is Dictionary else {}
	current_day = maxi(1, int(data.get("current_day", 1)))
	current_milestone_index = clampi(int(data.get("current_milestone_index", 0)), 0, MAIN_MILESTONES.size())
	daily_chest_claimed = bool(data.get("daily_chest_claimed", false))

	claimed_milestone_ids.clear()
	var raw_claimed: Variant = data.get("claimed_milestone_ids", [])
	if typeof(raw_claimed) == TYPE_ARRAY:
		for item in raw_claimed as Array:
			claimed_milestone_ids.append(str(item))

	_notified_milestone_ids.clear()
	var raw_notified: Variant = data.get("notified_milestone_ids", [])
	if typeof(raw_notified) == TYPE_ARRAY:
		for item in raw_notified as Array:
			_notified_milestone_ids[str(item)] = true

	var raw_stats: Variant = data.get("stats", {})
	if typeof(raw_stats) == TYPE_DICTIONARY:
		var saved_stats: Dictionary = raw_stats as Dictionary
		for key in _stats.keys():
			if saved_stats.has(key):
				_stats[key] = int(saved_stats[key])

	daily_orders.clear()
	var raw_orders: Variant = data.get("daily_orders", [])
	if typeof(raw_orders) == TYPE_ARRAY:
		for item in raw_orders as Array:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = item as Dictionary
			daily_orders.append({
				"id": str(d.get("id", "")),
				"title": str(d.get("title", "")),
				"category": str(d.get("category", "委托")),
				"metric": str(d.get("metric", "")),
				"progress": int(d.get("progress", 0)),
				"target": maxi(1, int(d.get("target", 1))),
				"reward_coins": int(d.get("reward_coins", 0)),
				"reward_fame": int(d.get("reward_fame", 0)),
				"claimed": bool(d.get("claimed", false)),
			})
	if daily_orders.size() != 3:
		_generate_daily_orders(current_day)

	_last_coins = EconomyManager.coins
	_last_fish = EconomyManager.fish
	_last_fame = EconomyManager.fame
	_current_mayor_level = get_mayor_rank_level(EconomyManager.fame)
	_is_loading = false
	quests_updated.emit()


# ---------------------------------------------------------------------------
# 内部逻辑：委托生成、信号响应与奖励发放
# ---------------------------------------------------------------------------

func _generate_daily_orders(day_num: int) -> void:
	daily_orders.clear()
	if day_num <= 1:
		# 第 1 天固定新手友好三联单：赚小鱼干 + 店铺营业 + 收获鲜鱼
		daily_orders.append(_clone_order_template(DAILY_SLOT_ECONOMY[0]))
		daily_orders.append(_clone_order_template(DAILY_SLOT_GAMEPLAY[0]))
		daily_orders.append(_clone_order_template(DAILY_SLOT_TOWN[0]))
		return

	var eco_tpl: Dictionary = DAILY_SLOT_ECONOMY[(day_num - 1) % DAILY_SLOT_ECONOMY.size()]
	var play_tpl: Dictionary = DAILY_SLOT_GAMEPLAY[(day_num - 1) % DAILY_SLOT_GAMEPLAY.size()]
	# 第 2 天起从养成/建设槽位轮换（跳过第 1 天重复的鲜鱼单，避免和经济槽冲突）
	var town_pool_size: int = DAILY_SLOT_TOWN.size() - 1
	var town_idx: int = 1 + ((day_num - 2) % maxi(1, town_pool_size))
	var town_tpl: Dictionary = DAILY_SLOT_TOWN[town_idx]
	if town_tpl["metric"] == "shop_upgrades" and not _has_upgrade_target():
		town_tpl = DAILY_SLOT_TOWN[3]

	# 若经济槽抽到了收获鲜鱼而手操槽抽到钓鱼，完全互补；确保 3 单 metric 不重复
	if str(town_tpl["metric"]) == str(eco_tpl["metric"]) or str(town_tpl["metric"]) == str(play_tpl["metric"]):
		for cand in DAILY_SLOT_TOWN:
			var m: String = str(cand["metric"])
			if m != str(eco_tpl["metric"]) and m != str(play_tpl["metric"]):
				town_tpl = cand
				break

	daily_orders.append(_clone_order_template(eco_tpl))
	daily_orders.append(_clone_order_template(play_tpl))
	daily_orders.append(_clone_order_template(town_tpl))


func _has_upgrade_target() -> bool:
	for placement in GameManager.placed_buildings:
		if GameManager.get_upgrade_cost(placement["instance_id"]) >= 0:
			return true
	return false


func refresh_available_orders() -> void:
	if _is_loading or _has_upgrade_target():
		return
	for index in range(daily_orders.size()):
		var order := daily_orders[index]
		if order.metric == "shop_upgrades" and not order.claimed and order.progress < order.target:
			daily_orders[index] = _clone_order_template(DAILY_SLOT_TOWN[3])
			quests_updated.emit()


func _clone_order_template(tpl: Dictionary) -> Dictionary:
	return {
		"id": str(tpl["id"]),
		"title": str(tpl["title"]),
		"category": str(tpl["category"]),
		"metric": str(tpl["metric"]),
		"progress": 0,
		"target": int(tpl["target"]),
		"reward_coins": int(tpl["reward_coins"]),
		"reward_fame": int(tpl["reward_fame"]),
		"claimed": false,
	}


func _grant_reward(coins: int, fame: int) -> void:
	_is_granting_reward = true
	if coins > 0:
		EconomyManager.add_coins(coins, "reward")
	if fame > 0:
		EconomyManager.add_fame(fame)
	_is_granting_reward = false


func _advance_daily_metric(metric: String, delta: int) -> bool:
	if delta <= 0:
		return false
	var changed: bool = false
	for order in daily_orders:
		if bool(order.get("claimed", false)):
			continue
		if str(order.get("metric", "")) != metric:
			continue
		var target: int = maxi(1, int(order.get("target", 1)))
		var prev: int = int(order.get("progress", 0))
		var next_val: int = mini(target, prev + delta)
		if next_val != prev:
			order["progress"] = next_val
			changed = true
	return changed


func _evaluate_milestone_progress(metric: String) -> int:
	match metric:
		"shop_games":
			return int(_stats["shop_games_completed"])
		"staff_assigned":
			return maxi(int(_stats["staff_assigned_ever"]), ResidentManager.shop_assignments.size())
		"fishing_games":
			return int(_stats["fishing_games_completed"])
		"residents_rescued":
			return int(_stats["residents_rescued"])
		"onsen_games", "north_picnic", "night_market", "shrine_photo":
			return int(_stats[metric])
		"buildings_built":
			return int(_stats["buildings_built"])
		"shop_lv2":
			if int(_stats["shop_upgraded_lv2"]) > 0:
				return 1
			for bid in GameManager.shop_levels.keys():
				if int(GameManager.shop_levels[bid]) >= 2:
					return 1
			return 0
		"cat_species_count":
			return _get_collected_cat_species_count()
		"dog_park_unlocked":
			if PackLoader.is_district_unlocked("dog_park") or PackLoader.is_pack_unlocked("pack_dogs"):
				return 1
			return 0
		"dog_bbq_ready_and_played":
			if int(_stats["dog_bbq_games_completed"]) >= 1:
				return 2
			if _has_dog_bbq_built():
				return 1
			return 0
		"fame_total":
			return EconomyManager.fame
		_:
			return 0


func _get_collected_cat_species_count() -> int:
	var seen: Dictionary = {}
	for r in ResidentManager.residents:
		if r == null:
			continue
		if r.animal_group == "cat" or r.species_id.begins_with("cat_"):
			seen[r.species_id] = true
	return seen.size()


func _has_dog_bbq_built() -> bool:
	if int(_stats["dog_bbq_built"]) > 0:
		return true
	for entry in GameManager.placed_buildings:
		if str(entry.get("building_id", "")) == "shop_dog_bbq":
			return true
	return false


func _check_milestone_completion_notification() -> void:
	if _is_loading or are_all_milestones_claimed():
		return
	var ms: Dictionary = get_current_milestone()
	if ms.is_empty():
		return
	var ms_id: String = str(ms["id"])
	if bool(ms.get("completed", false)) and not _notified_milestone_ids.has(ms_id):
		_notified_milestone_ids[ms_id] = true
		milestone_completed.emit(ms)


func _check_mayor_rank_change() -> bool:
	var new_lv: int = get_mayor_rank_level(EconomyManager.fame)
	if new_lv == _current_mayor_level:
		return false
	var prev_lv: int = _current_mayor_level
	_current_mayor_level = new_lv
	if not _is_loading:
		var title: String = get_mayor_rank_title(new_lv)
		mayor_rank_changed.emit(new_lv, title)
		if new_lv > prev_lv:
			AudioManager.play_sfx("stage_sparkle", -1.5, 0.03)
	return true


# ---------------------------------------------------------------------------
# Autoload 信号监听（零耦合自动推进）
# ---------------------------------------------------------------------------

func _on_coins_received(amount: int, source: String) -> void:
	if _is_loading or _is_granting_reward or source not in ["income", "offline"]:
		return
	_stats["total_coins_earned"] += amount
	if _advance_daily_metric("coins_earned", amount):
		quests_updated.emit()


func _on_resources_changed(coins: int, fish: int, fame: int) -> void:
	var delta_fish: int = fish - _last_fish
	var fame_changed: bool = fame != _last_fame
	_last_coins = coins
	_last_fish = fish
	_last_fame = fame

	if _is_loading:
		_current_mayor_level = get_mayor_rank_level(fame)
		return

	var dirty: bool = false
	if not _is_granting_reward:
		if delta_fish > 0:
			_stats["total_fish_earned"] = int(_stats["total_fish_earned"]) + delta_fish
			if _advance_daily_metric("fish_earned", delta_fish):
				dirty = true

	if fame_changed:
		dirty = true
		_check_mayor_rank_change()

	_check_milestone_completion_notification()
	if dirty:
		quests_updated.emit()


func _on_minigame_completed(result: MiniGameResult) -> void:
	if _is_loading or result == null or not result.completed or not result.full_clear:
		return
	var bid: String = result.building_id
	if bid == "producer_pier":
		_stats["fishing_games_completed"] = int(_stats["fishing_games_completed"]) + 1
		_advance_daily_metric("fishing_games", 1)
	else:
		_stats["shop_games_completed"] = int(_stats["shop_games_completed"]) + 1
		_advance_daily_metric("shop_games", 1)
		if bid == "shop_capybara_onsen":
			_stats["onsen_games"] += 1
		if "south_lighthouse" in GameManager.unlocked_districts and TimeWeatherManager.current_phase_id == "night":
			_stats["night_market"] = 1
		if bid == "shop_dog_bbq":
			_stats["dog_bbq_games_completed"] = int(_stats["dog_bbq_games_completed"]) + 1
	if result.stars >= 3:
		_advance_daily_metric("three_star_games", 1)

	_check_milestone_completion_notification()
	quests_updated.emit()


func complete_outing(metric: String) -> void:
	if metric not in ["north_picnic", "shrine_photo"] or _is_loading:
		return
	_stats[metric] = 1
	_check_milestone_completion_notification()
	quests_updated.emit()


func _on_resident_added(uid: String) -> void:
	if _is_loading or uid.is_empty():
		return
	_stats["residents_rescued"] = int(_stats["residents_rescued"]) + 1
	_advance_daily_metric("residents_added", 1)
	_check_milestone_completion_notification()
	quests_updated.emit()


func _on_staff_assignments_changed() -> void:
	if _is_loading:
		return
	if ResidentManager.shop_assignments.size() > 0:
		_stats["staff_assigned_ever"] = maxi(int(_stats["staff_assigned_ever"]), ResidentManager.shop_assignments.size())
	_advance_daily_metric("staff_changes", 1)
	_check_milestone_completion_notification()
	quests_updated.emit()


func _on_building_registered(instance: Dictionary) -> void:
	if _is_loading:
		return
	var bid: String = str(instance.get("building_id", ""))
	# 初始建筑与自动解锁的地标由世界加载器登记，不算玩家主动建设。
	if instance.get("auto_placed", false):
		return
	_stats["buildings_built"] = int(_stats["buildings_built"]) + 1
	if bid == "shop_dog_bbq":
		_stats["dog_bbq_built"] = 1
	_advance_daily_metric("buildings_built", 1)
	_check_milestone_completion_notification()
	quests_updated.emit()


func _on_shop_level_changed(_building_id: String, new_level: int) -> void:
	if _is_loading:
		return
	if new_level >= 2:
		_stats["shop_upgraded_lv2"] = 1
	_advance_daily_metric("shop_upgrades", 1)
	_check_milestone_completion_notification()
	quests_updated.emit()


func _on_pack_unlocked(_pack_id: String) -> void:
	if _is_loading:
		return
	_check_milestone_completion_notification()
	quests_updated.emit()
