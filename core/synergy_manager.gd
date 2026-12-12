extends Node

## 建筑邻接商圈加成引擎（Autoload: SynergyManager）
## 负责扫描已放置建筑与固定地形锚点（中央喷泉、北坡风车、汪汪飞盘广场、天然热泉眼），
## 计算 8 套商圈组合加成、全城地标区全局倍率以及建造/移动实时预览。

signal synergies_updated()

const FOUNTAIN_CELL := Vector2i(22, 22)
const WINDMILL_CELL := Vector2i(22, 9)
const DOG_PLAZA_CELL := Vector2i(41, 18)
const HOT_SPRING_CELL := Vector2i(4, 17)
const SYNERGY_RANGE: int = 5
const MAX_MULTIPLIER: float = 2.0

const COMBO_DEFS: Dictionary = {
	"lantern_walk": {
		"id": "lantern_walk", "name": "灯下夜市", "bonus": 0.15,
		"desc": "夜间靠近暖灯小径，店铺营业额 +15%", "hint": "暖灯小径 5 格内的店铺享受夜间加成",
	},
	"fresh_direct": {
		"id": "fresh_direct",
		"name": "鲜味直达",
		"bonus": 0.15,
		"desc": "邻近钓鱼码头，餐饮收益 +15%",
		"hint": "靠近「钓鱼码头」5 格内可激活【鲜味直达 +15%】",
	},
	"farm_fresh": {
		"id": "farm_fresh",
		"name": "田园现采",
		"bonus": 0.15,
		"desc": "邻近暖阳小菜园，菜谱小费 +15%",
		"hint": "周边 5 格内建造「暖阳小菜园」可激活【田园现采 +15%】",
	},
	"popular_plaza": {
		"id": "popular_plaza",
		"name": "人气商圈",
		"bonus": 0.12,
		"desc": "邻近猫爬架广场或中央鱼形喷泉，营业额 +12%",
		"hint": "周边 5 格内放置「猫爬架广场」或靠近中央喷泉可激活【人气商圈 +12%】",
	},
	"cozy_corner": {
		"id": "cozy_corner",
		"name": "治愈转角",
		"bonus": 0.20,
		"desc": "邻近猫爬架、猫窝民宅或中央喷泉，洗护收益 +20%",
		"hint": "靠近「猫爬架广场」「猫窝民宅」或中央喷泉可激活【治愈转角 +20%】",
	},
	"bbq_street": {
		"id": "bbq_street",
		"name": "夜市烧烤一条街",
		"bonus": 0.25,
		"desc": "烤鱼摊与汪汪大骨头烧烤摊相邻，双店收益各 +25%",
		"hint": "周边 5 格内建造「汪汪大骨头烧烤摊」可激活【夜市烧烤一条街 +25%】",
	},
	"windmill_harvest": {
		"id": "windmill_harvest",
		"name": "田园风车",
		"bonus": 0.20,
		"desc": "邻近北坡山坡风车水塔，田园/民宅与猫饭馆效率 +20%",
		"hint": "靠近北坡「山坡风车水塔」5 格内可激活【田园风车 +20%】",
	},
	"dog_frisbee_plaza": {
		"id": "dog_frisbee_plaza",
		"name": "汪汪人气",
		"bonus": 0.20,
		"desc": "邻近汪汪飞盘广场，周边店铺营业额 +20%",
		"hint": "靠近「汪汪飞盘广场」5 格内可激活【汪汪人气 +20%】",
	},
	"hot_spring_spa": {
		"id": "hot_spring_spa",
		"name": "热泉疗愈",
		"bonus": 0.25,
		"desc": "邻近天然露天热泉眼，温泉/洗护/按摩收益 +25%",
		"hint": "靠近「天然露天热泉眼」5 格内可激活【热泉疗愈 +25%】",
	},
}

var _synergy_cache: Dictionary = {} # key("bid@x,y") -> Array[Dictionary]
var _building_keys_by_id: Dictionary = {} # building_id -> Array[Vector2i]
var _has_calculated: bool = false


func _ready() -> void:
	if is_instance_valid(GameManager):
		if not GameManager.building_registered.is_connected(_on_building_registered):
			GameManager.building_registered.connect(_on_building_registered)
		if not GameManager.placed_buildings.is_empty():
			recalculate(GameManager.placed_buildings)
	if is_instance_valid(PackLoader):
		if not PackLoader.pack_unlocked.is_connected(_on_pack_unlocked):
			PackLoader.pack_unlocked.connect(_on_pack_unlocked)


func _on_building_registered(_instance: Dictionary) -> void:
	recalculate(GameManager.placed_buildings)


func _on_pack_unlocked(_pack_id: String) -> void:
	if is_instance_valid(GameManager):
		recalculate(GameManager.placed_buildings)


func recalculate(placed_buildings: Array[Dictionary]) -> void:
	_synergy_cache.clear()
	_building_keys_by_id.clear()
	_has_calculated = true

	for entry in placed_buildings:
		var bid: String = str(entry.get("building_id", ""))
		if bid == "":
			continue
		var cell: Vector2i = _extract_cell(entry)
		var key: String = _make_key(bid, cell)
		_synergy_cache[key] = _evaluate_synergies(bid, cell, placed_buildings, Vector2i(-999, -999))
		if not _building_keys_by_id.has(bid):
			var list: Array[Vector2i] = []
			_building_keys_by_id[bid] = list
		var cells_for_bid: Array[Vector2i] = _building_keys_by_id[bid] as Array[Vector2i]
		if not cells_for_bid.has(cell):
			cells_for_bid.append(cell)

	synergies_updated.emit()


func get_synergies_for(building_id: String, origin_cell: Vector2i) -> Array[Dictionary]:
	_ensure_initialized()
	var key: String = _make_key(building_id, origin_cell)
	var out: Array[Dictionary] = []
	if not _synergy_cache.has(key):
		return out
	var cached: Array = _synergy_cache[key] as Array
	for item in cached:
		if item is Dictionary:
			out.append((item as Dictionary).duplicate())
	return out


func get_multiplier_for(building_id: String, origin_cell: Vector2i) -> float:
	var combos: Array[Dictionary] = get_synergies_for(building_id, origin_cell)
	var total_bonus: float = 0.0
	for combo in combos:
		total_bonus += float(combo.get("bonus", 0.0))
	return minf(MAX_MULTIPLIER, 1.0 + total_bonus)


func get_best_multiplier_for_building_id(building_id: String) -> float:
	_ensure_initialized()
	if not _building_keys_by_id.has(building_id):
		return 1.0
	var cells: Array[Vector2i] = _building_keys_by_id[building_id] as Array[Vector2i]
	var best: float = 1.0
	for cell in cells:
		best = maxf(best, get_multiplier_for(building_id, cell))
	return best


func get_global_district_multiplier(is_night: bool) -> float:
	var mult: float = 1.0
	if is_instance_valid(GameManager):
		if is_night and "south_lighthouse" in GameManager.unlocked_districts:
			mult *= 1.20
		if "sakura_shrine" in GameManager.unlocked_districts:
			mult *= 1.15
	return mult


func preview_synergies_at(
	building_id: String,
	candidate_cell: Vector2i,
	placed_buildings: Array[Dictionary],
	ignore_cell: Vector2i = Vector2i(-999, -999)
) -> Array[Dictionary]:
	if building_id == "":
		return []
	return _evaluate_synergies(building_id, candidate_cell, placed_buildings, ignore_cell)


func get_potential_synergies_for(building_id: String, origin_cell: Vector2i) -> Array[Dictionary]:
	var active: Array[Dictionary] = get_synergies_for(building_id, origin_cell)
	var active_ids: Dictionary = {}
	for item in active:
		active_ids[str(item.get("id", ""))] = true

	var applicable_ids: Array[String] = []
	if building_id == "shop_cat_meal":
		applicable_ids = ["fresh_direct", "farm_fresh", "popular_plaza", "windmill_harvest", "dog_frisbee_plaza"]
	elif building_id == "shop_grilled_fish":
		applicable_ids = ["bbq_street", "fresh_direct", "popular_plaza", "dog_frisbee_plaza"]
	elif building_id == "shop_grooming":
		applicable_ids = ["cozy_corner", "popular_plaza", "hot_spring_spa", "dog_frisbee_plaza"]
	elif building_id == "shop_dog_bbq":
		applicable_ids = ["bbq_street", "popular_plaza", "dog_frisbee_plaza"]
	elif building_id == "shop_capybara_onsen" or building_id == "shop_massage":
		applicable_ids = ["hot_spring_spa", "popular_plaza", "dog_frisbee_plaza"]
	elif building_id == "producer_garden" or building_id == "housing_cat_house":
		applicable_ids = ["windmill_harvest"]
	elif _is_shop_category(building_id):
		applicable_ids = ["popular_plaza", "dog_frisbee_plaza"]

	var out: Array[Dictionary] = []
	for cid in applicable_ids:
		if active_ids.has(cid):
			continue
		var def_dict: Dictionary = COMBO_DEFS[cid] as Dictionary
		var hint_text: String = str(def_dict.get("hint", ""))
		if cid == "bbq_street" and building_id == "shop_dog_bbq":
			hint_text = "周边 5 格内建造「炙烤小鱼干摊」可激活【夜市烧烤一条街 +25%】"
		elif cid == "windmill_harvest" and not _is_district_unlocked("north_terrace"):
			hint_text = "解锁「北坡暖阳梯田」后靠近山坡风车水塔 5 格内可激活【田园风车 +20%】"
		elif cid == "dog_frisbee_plaza" and not _is_district_unlocked("dog_park"):
			hint_text = "解锁「汪汪公园」后靠近汪汪飞盘广场 5 格内可激活【汪汪人气 +20%】"
		elif cid == "hot_spring_spa" and not _is_district_unlocked("capybara_onsen"):
			hint_text = "解锁「卡皮巴拉温泉谷」后靠近天然露天热泉眼 5 格内可激活【热泉疗愈 +25%】"
		out.append({
			"id": str(def_dict["id"]),
			"name": str(def_dict["name"]),
			"bonus": float(def_dict["bonus"]),
			"desc": str(def_dict["desc"]),
			"hint": hint_text,
		})
	return out


func _ensure_initialized() -> void:
	if not _has_calculated and is_instance_valid(GameManager) and not GameManager.placed_buildings.is_empty():
		recalculate(GameManager.placed_buildings)


func _is_district_unlocked(district_id: String) -> bool:
	if not is_instance_valid(GameManager):
		return false
	return district_id in GameManager.unlocked_districts


func _evaluate_synergies(
	building_id: String,
	origin_cell: Vector2i,
	placed_buildings: Array[Dictionary],
	ignore_cell: Vector2i
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var added_ids: Dictionary = {}
	var fp_self: Vector2i = _get_footprint(building_id)
	var is_shop: bool = _is_shop_category(building_id)
	var near_fountain: bool = _footprint_manhattan_distance(origin_cell, fp_self, FOUNTAIN_CELL, Vector2i(2, 2)) <= SYNERGY_RANGE
	var near_windmill: bool = _is_district_unlocked("north_terrace") and _footprint_manhattan_distance(origin_cell, fp_self, WINDMILL_CELL, Vector2i(2, 2)) <= SYNERGY_RANGE
	var near_dog_plaza: bool = _is_district_unlocked("dog_park") and _footprint_manhattan_distance(origin_cell, fp_self, DOG_PLAZA_CELL, Vector2i(2, 2)) <= SYNERGY_RANGE
	var near_hot_spring: bool = _is_district_unlocked("capybara_onsen") and _footprint_manhattan_distance(origin_cell, fp_self, HOT_SPRING_CELL, Vector2i(2, 2)) <= SYNERGY_RANGE

	var near_pier: bool = false
	var near_garden: bool = false
	var near_cat_tree: bool = false
	var near_lanterns := false
	var near_cat_house: bool = false
	var near_dog_bbq: bool = false
	var near_grilled_fish: bool = false

	for entry in placed_buildings:
		var other_bid: String = str(entry.get("building_id", ""))
		if other_bid == "":
			continue
		var other_cell: Vector2i = _extract_cell(entry)
		if ignore_cell != Vector2i(-999, -999) and other_cell == ignore_cell:
			continue
		if other_bid == building_id and other_cell == origin_cell:
			continue
		var fp_other: Vector2i = _get_footprint(other_bid)
		if _footprint_manhattan_distance(origin_cell, fp_self, other_cell, fp_other) > SYNERGY_RANGE:
			continue

		if other_bid == "producer_pier":
			near_pier = true
		elif other_bid == "producer_garden":
			near_garden = true
		elif other_bid == "decor_lanterns":
			near_lanterns = true
		elif other_bid == "decor_cat_tree":
			near_cat_tree = true
		elif other_bid == "housing_cat_house":
			near_cat_house = true
		elif other_bid == "shop_dog_bbq":
			near_dog_bbq = true
		elif other_bid == "shop_grilled_fish":
			near_grilled_fish = true

	if is_shop and near_lanterns and TimeWeatherManager and TimeWeatherManager.current_phase_id == "night":
		_append_combo(result, added_ids, "lantern_walk")

	# 1. 鲜味直达 (+15%): shop_cat_meal 或 shop_grilled_fish 邻近 producer_pier
	if (building_id == "shop_cat_meal" or building_id == "shop_grilled_fish") and near_pier:
		_append_combo(result, added_ids, "fresh_direct")

	# 2. 田园现采 (+15%): shop_cat_meal 邻近 producer_garden
	if building_id == "shop_cat_meal" and near_garden:
		_append_combo(result, added_ids, "farm_fresh")

	# 3. 人气商圈 (+12%): 任意 category == "shop" 建筑邻近 decor_cat_tree 或中央鱼形喷泉 (22, 22)
	if is_shop and (near_cat_tree or near_fountain):
		_append_combo(result, added_ids, "popular_plaza")

	# 4. 治愈转角 (+20%): shop_grooming 邻近 decor_cat_tree / housing_cat_house / 中央喷泉 (22, 22)
	if building_id == "shop_grooming" and (near_cat_tree or near_cat_house or near_fountain):
		_append_combo(result, added_ids, "cozy_corner")

	# 5. 夜市烧烤一条街 (+25%): shop_grilled_fish 与 shop_dog_bbq 双向相邻
	if (building_id == "shop_grilled_fish" and near_dog_bbq) or (building_id == "shop_dog_bbq" and near_grilled_fish):
		_append_combo(result, added_ids, "bbq_street")

	# 6. 田园风车 (+20%): producer_garden / housing_cat_house / shop_cat_meal 邻近山坡风车水塔 (22, 9)（需解锁北坡梯田）
	if (building_id == "producer_garden" or building_id == "housing_cat_house" or building_id == "shop_cat_meal") and near_windmill:
		_append_combo(result, added_ids, "windmill_harvest")

	# 7. 汪汪人气 (+20%): 任意店铺邻近汪汪飞盘广场 (41, 18)（需解锁汪汪公园）
	if is_shop and near_dog_plaza:
		_append_combo(result, added_ids, "dog_frisbee_plaza")

	# 8. 热泉疗愈 (+25%): shop_capybara_onsen / shop_grooming / shop_massage 邻近天然露天热泉眼 (4, 17)（需解锁卡皮巴拉温泉谷）
	if (building_id == "shop_capybara_onsen" or building_id == "shop_grooming" or building_id == "shop_massage") and near_hot_spring:
		_append_combo(result, added_ids, "hot_spring_spa")

	return result


func _append_combo(target: Array[Dictionary], added_ids: Dictionary, combo_id: String) -> void:
	if added_ids.has(combo_id) or not COMBO_DEFS.has(combo_id):
		return
	added_ids[combo_id] = true
	var def_dict: Dictionary = COMBO_DEFS[combo_id] as Dictionary
	target.append({
		"id": str(def_dict["id"]),
		"name": str(def_dict["name"]),
		"bonus": float(def_dict["bonus"]),
		"desc": str(def_dict["desc"]),
	})


func _is_shop_category(building_id: String) -> bool:
	if is_instance_valid(GameManager) and GameManager.building_catalog.has(building_id):
		var b_data: BuildingData = GameManager.building_catalog[building_id] as BuildingData
		if b_data != null:
			return b_data.category == "shop"
	return building_id.begins_with("shop_")


func _get_footprint(building_id: String) -> Vector2i:
	if is_instance_valid(GameManager) and GameManager.building_catalog.has(building_id):
		var b_data: BuildingData = GameManager.building_catalog[building_id] as BuildingData
		if b_data != null:
			return b_data.footprint
	if building_id.begins_with("decor_"):
		return Vector2i(1, 1)
	return Vector2i(2, 2)


func _footprint_manhattan_distance(origin_a: Vector2i, fp_a: Vector2i, origin_b: Vector2i, fp_b: Vector2i) -> int:
	var ax0: int = origin_a.x
	var ay0: int = origin_a.y
	var ax1: int = origin_a.x + maxi(1, fp_a.x) - 1
	var ay1: int = origin_a.y + maxi(1, fp_a.y) - 1

	var bx0: int = origin_b.x
	var by0: int = origin_b.y
	var bx1: int = origin_b.x + maxi(1, fp_b.x) - 1
	var by1: int = origin_b.y + maxi(1, fp_b.y) - 1

	var dx: int = 0
	if ax1 < bx0:
		dx = bx0 - ax1
	elif bx1 < ax0:
		dx = ax0 - bx1

	var dy: int = 0
	if ay1 < by0:
		dy = by0 - ay1
	elif by1 < ay0:
		dy = ay0 - by1

	return dx + dy


func _extract_cell(entry: Dictionary) -> Vector2i:
	if entry.has("cell"):
		var raw_cell: Variant = entry["cell"]
		if raw_cell is Vector2i:
			return raw_cell as Vector2i
	return Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))


func _make_key(building_id: String, origin_cell: Vector2i) -> String:
	return "%s@%d,%d" % [building_id, origin_cell.x, origin_cell.y]
