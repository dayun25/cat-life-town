extends Node

## 菜谱研发树与店铺口碑星级管理器（v2.2 Autoload: RecipeManager）
## 管理 4 家主力店铺的 17 道递进菜谱解锁、今日主打菜谱（+10%）与 1★–5★ 店铺口碑倍率。

signal recipes_updated()
signal recipe_unlocked(recipe_id: String, shop_id: String)
signal reputation_changed(shop_id: String, new_stars: int)

const REPUTATION_THRESHOLDS: Array[int] = [0, 30, 80, 160, 280]
const STAR_BONUS_PER_LEVEL: float = 0.08
const FEATURED_RECIPE_BONUS: float = 0.10
const MAX_RECIPE_MULTIPLIER: float = 2.5
const RESEARCH_REPUTATION_GAIN: int = 25
const RESEARCH_FAME_GAIN: int = 15
const MINIGAME_STAR_REP_MULT: int = 10

var unlocked_recipes: Dictionary = {} # recipe_id: String -> true
var featured_recipes: Dictionary = {} # shop_id: String -> recipe_id: String
var shop_reputation_points: Dictionary = {} # shop_id: String -> int


func _ready() -> void:
	_init_defaults()
	if MiniGameBridge != null and not MiniGameBridge.minigame_completed.is_connected(_on_minigame_completed):
		MiniGameBridge.minigame_completed.connect(_on_minigame_completed)


func _init_defaults() -> void:
	unlocked_recipes.clear()
	for rid in RecipeCatalog.get_starter_recipe_ids():
		unlocked_recipes[rid] = true

	featured_recipes.clear()

	shop_reputation_points.clear()
	for sid in RecipeCatalog.get_shop_ids():
		shop_reputation_points[sid] = 0


func reset_to_defaults() -> void:
	_init_defaults()
	recipes_updated.emit()


func is_unlocked(recipe_id: String) -> bool:
	return bool(unlocked_recipes.get(recipe_id, false))


func get_unlocked_count(shop_id: String = "") -> int:
	var count: int = 0
	var list: Array[Dictionary] = (
		RecipeCatalog.get_all_recipes()
		if shop_id.is_empty()
		else RecipeCatalog.get_recipes_for_shop(shop_id)
	)
	for entry in list:
		if is_unlocked(str(entry.get("id", ""))):
			count += 1
	return count


func get_featured_recipe(shop_id: String) -> String:
	return str(featured_recipes.get(shop_id, ""))


func set_featured_recipe(shop_id: String, recipe_id: String) -> bool:
	var recipe: Dictionary = RecipeCatalog.get_recipe(recipe_id)
	if recipe.is_empty():
		return false
	if str(recipe.get("shop_id", "")) != shop_id:
		return false
	if not is_unlocked(recipe_id):
		return false
	if str(featured_recipes.get(shop_id, "")) == recipe_id:
		return true
	featured_recipes[shop_id] = recipe_id
	recipes_updated.emit()
	if SaveManager != null:
		SaveManager.save_game()
	return true


func get_shop_reputation_points(shop_id: String) -> int:
	return maxi(0, int(shop_reputation_points.get(shop_id, 0)))


func get_shop_reputation_stars(shop_id: String) -> int:
	var pts: int = get_shop_reputation_points(shop_id)
	var stars: int = 1
	for i in range(REPUTATION_THRESHOLDS.size()):
		if pts >= REPUTATION_THRESHOLDS[i]:
			stars = i + 1
	return clampi(stars, 1, REPUTATION_THRESHOLDS.size())


func get_shop_reputation_progress(shop_id: String) -> Dictionary:
	var pts: int = get_shop_reputation_points(shop_id)
	var stars: int = get_shop_reputation_stars(shop_id)
	var max_stars: int = REPUTATION_THRESHOLDS.size()
	var is_max: bool = stars >= max_stars
	var cur_threshold: int = REPUTATION_THRESHOLDS[clampi(stars - 1, 0, max_stars - 1)]
	var next_threshold: int = (
		REPUTATION_THRESHOLDS[max_stars - 1]
		if is_max
		else REPUTATION_THRESHOLDS[stars]
	)
	var ratio: float = 1.0
	if not is_max:
		var span: int = maxi(1, next_threshold - cur_threshold)
		ratio = clampf(float(pts - cur_threshold) / float(span), 0.0, 1.0)
	return {
		"stars": stars,
		"points": pts,
		"current_threshold": cur_threshold,
		"next_threshold": next_threshold,
		"is_max": is_max,
		"progress_ratio": ratio,
	}


func add_shop_reputation(shop_id: String, points: int, emit_update: bool = true) -> int:
	if points <= 0:
		return get_shop_reputation_points(shop_id)
	if not RecipeCatalog.get_shop_ids().has(shop_id):
		return 0
	var old_stars: int = get_shop_reputation_stars(shop_id)
	var next_pts: int = get_shop_reputation_points(shop_id) + points
	shop_reputation_points[shop_id] = next_pts
	var new_stars: int = get_shop_reputation_stars(shop_id)
	if new_stars > old_stars:
		reputation_changed.emit(shop_id, new_stars)
	if emit_update:
		recipes_updated.emit()
	return next_pts


func get_shop_multiplier_breakdown(shop_id: String) -> Dictionary:
	if not RecipeCatalog.get_shop_ids().has(shop_id):
		return {
			"recipe_bonus": 0.0,
			"featured_bonus": 0.0,
			"reputation_bonus": 0.0,
			"stars": 1,
			"total_multiplier": 1.0,
		}

	var recipe_bonus: float = 0.0
	var shop_recipes: Array[Dictionary] = RecipeCatalog.get_recipes_for_shop(shop_id)
	for entry in shop_recipes:
		var rid: String = str(entry.get("id", ""))
		if is_unlocked(rid):
			recipe_bonus += float(entry.get("bonus", 0.0))

	var featured_id: String = get_featured_recipe(shop_id)
	var featured_valid: bool = false
	if not featured_id.is_empty() and is_unlocked(featured_id):
		var feat_entry: Dictionary = RecipeCatalog.get_recipe(featured_id)
		featured_valid = str(feat_entry.get("shop_id", "")) == shop_id
	var featured_bonus: float = FEATURED_RECIPE_BONUS if featured_valid else 0.0

	var stars: int = get_shop_reputation_stars(shop_id)
	var reputation_bonus: float = float(maxi(0, stars - 1)) * STAR_BONUS_PER_LEVEL
	var total: float = clampf(1.0 + recipe_bonus + featured_bonus + reputation_bonus, 1.0, MAX_RECIPE_MULTIPLIER)
	return {
		"recipe_bonus": recipe_bonus,
		"featured_bonus": featured_bonus,
		"reputation_bonus": reputation_bonus,
		"stars": stars,
		"total_multiplier": total,
	}


func get_shop_recipe_multiplier(shop_id: String) -> float:
	var info: Dictionary = get_shop_multiplier_breakdown(shop_id)
	return float(info.get("total_multiplier", 1.0))


func can_research(recipe_id: String) -> Dictionary:
	var recipe: Dictionary = RecipeCatalog.get_recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "reason": "未找到该菜谱"}

	if is_unlocked(recipe_id):
		return {"ok": false, "reason": "该菜谱已研发解锁"}

	var shop_id: String = str(recipe.get("shop_id", ""))
	var req_lv: int = maxi(1, int(recipe.get("req_lv", 1)))
	var cur_lv: int = GameManager.get_highest_shop_level(shop_id) if GameManager != null else 1
	if cur_lv < req_lv:
		var shop_name: String = RecipeCatalog.get_shop_display_name(shop_id)
		return {
			"ok": false,
			"reason": "需%s达到 Lv.%d（当前 Lv.%d）" % [shop_name, req_lv, cur_lv],
		}

	var cost_coins: int = maxi(0, int(recipe.get("cost_coins", 0)))
	var cur_coins: int = EconomyManager.coins if EconomyManager != null else 0
	if cur_coins < cost_coins:
		return {
			"ok": false,
			"reason": "小鱼干不足（需 %d，当前 %d）" % [cost_coins, cur_coins],
		}

	var req_item: String = str(recipe.get("req_item", ""))
	var req_qty: int = maxi(0, int(recipe.get("req_qty", 0)))
	if not req_item.is_empty() and req_qty > 0:
		var cur_qty: int = InventoryManager.get_count(req_item) if InventoryManager != null else 0
		if cur_qty < req_qty:
			var item_name: String = (
				InventoryManager.get_item_display_name(req_item)
				if InventoryManager != null
				else req_item
			)
			return {
				"ok": false,
				"reason": "%s不足（需 %d，当前 %d）" % [item_name, req_qty, cur_qty],
			}

	return {"ok": true, "reason": ""}


func research_recipe(recipe_id: String) -> Dictionary:
	var check: Dictionary = can_research(recipe_id)
	if not bool(check.get("ok", false)):
		return {
			"ok": false,
			"reason": str(check.get("reason", "无法研发")),
			"recipe_id": recipe_id,
		}

	var recipe: Dictionary = RecipeCatalog.get_recipe(recipe_id)
	var shop_id: String = str(recipe.get("shop_id", ""))
	var cost_coins: int = maxi(0, int(recipe.get("cost_coins", 0)))
	var req_item: String = str(recipe.get("req_item", ""))
	var req_qty: int = maxi(0, int(recipe.get("req_qty", 0)))

	# 扣除小鱼干
	if cost_coins > 0:
		if EconomyManager == null or not EconomyManager.spend_coins(cost_coins):
			return {
				"ok": false,
				"reason": "小鱼干不足",
				"recipe_id": recipe_id,
			}

	# 扣除研发食材（若扣料失败则退还小鱼干，确保原子性）
	if not req_item.is_empty() and req_qty > 0:
		if InventoryManager == null or not InventoryManager.consume_item(req_item, req_qty):
			if cost_coins > 0 and EconomyManager != null:
				EconomyManager.add_coins(cost_coins, "refund")
			return {
				"ok": false,
				"reason": "食材不足",
				"recipe_id": recipe_id,
			}

	unlocked_recipes[recipe_id] = true

	# 增加店铺口碑 +25 与小镇繁荣度 +15
	add_shop_reputation(shop_id, RESEARCH_REPUTATION_GAIN, false)
	if EconomyManager != null:
		EconomyManager.add_fame(RESEARCH_FAME_GAIN)

	if AudioManager != null:
		AudioManager.play_sfx("stage_sparkle", -1.0, 0.04)

	recipe_unlocked.emit(recipe_id, shop_id)
	recipes_updated.emit()

	if SaveManager != null:
		SaveManager.save_game()

	return {
		"ok": true,
		"reason": "",
		"recipe_id": recipe_id,
		"shop_id": shop_id,
		"recipe_name": str(recipe.get("name", recipe_id)),
		"reputation_gained": RESEARCH_REPUTATION_GAIN,
		"fame_gained": RESEARCH_FAME_GAIN,
		"new_stars": get_shop_reputation_stars(shop_id),
		"new_multiplier": get_shop_recipe_multiplier(shop_id),
	}


func _on_minigame_completed(result: MiniGameResult) -> void:
	if result == null or not result.completed:
		return
	var shop_id: String = result.building_id
	if not RecipeCatalog.get_shop_ids().has(shop_id):
		return
	var stars: int = maxi(0, result.stars)
	if stars <= 0:
		return
	add_shop_reputation(shop_id, stars * MINIGAME_STAR_REP_MULT, true)


func to_dict() -> Dictionary:
	var unlocked_list: Array[String] = []
	for rid_key in unlocked_recipes.keys():
		if bool(unlocked_recipes[rid_key]):
			unlocked_list.append(str(rid_key))
	unlocked_list.sort()

	var featured_copy: Dictionary = {}
	for sid_key in featured_recipes.keys():
		var sid: String = str(sid_key)
		var rid: String = str(featured_recipes[sid_key])
		if not rid.is_empty():
			featured_copy[sid] = rid

	var rep_copy: Dictionary = {}
	for sid in RecipeCatalog.get_shop_ids():
		rep_copy[sid] = get_shop_reputation_points(sid)

	return {
		"unlocked_recipes": unlocked_list,
		"featured_recipes": featured_copy,
		"shop_reputation_points": rep_copy,
	}


func apply_dict(data: Dictionary) -> void:
	_init_defaults()
	if data.is_empty():
		recipes_updated.emit()
		return

	# 1. 恢复已解锁菜谱（兼容 Array[String] 与 Dictionary 两种形态，且保留全部初始菜谱）
	var raw_unlocked: Variant = data.get("unlocked_recipes", [])
	if typeof(raw_unlocked) == TYPE_ARRAY:
		for raw_rid in raw_unlocked as Array:
			var rid: String = str(raw_rid)
			if not RecipeCatalog.get_recipe(rid).is_empty():
				unlocked_recipes[rid] = true
	elif typeof(raw_unlocked) == TYPE_DICTIONARY:
		var u_dict: Dictionary = raw_unlocked as Dictionary
		for rid_key in u_dict.keys():
			var rid: String = str(rid_key)
			if bool(u_dict[rid_key]) and not RecipeCatalog.get_recipe(rid).is_empty():
				unlocked_recipes[rid] = true

	# 2. 恢复各店铺今日主打菜谱
	var raw_featured: Variant = data.get("featured_recipes", {})
	if typeof(raw_featured) == TYPE_DICTIONARY:
		var f_dict: Dictionary = raw_featured as Dictionary
		for sid_key in f_dict.keys():
			var sid: String = str(sid_key)
			var rid: String = str(f_dict[sid_key])
			var entry: Dictionary = RecipeCatalog.get_recipe(rid)
			if not entry.is_empty() and str(entry.get("shop_id", "")) == sid and is_unlocked(rid):
				featured_recipes[sid] = rid

	# 3. 恢复店铺口碑积分
	var raw_rep: Variant = data.get("shop_reputation_points", {})
	if typeof(raw_rep) == TYPE_DICTIONARY:
		var r_dict: Dictionary = raw_rep as Dictionary
		for sid in RecipeCatalog.get_shop_ids():
			if r_dict.has(sid):
				shop_reputation_points[sid] = maxi(0, int(r_dict[sid]))

	recipes_updated.emit()
