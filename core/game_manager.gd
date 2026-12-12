extends Node

signal building_registered(instance: Dictionary)
signal shop_level_changed(building_id: String, new_level: int)
signal fever_updated(building_id: String, remaining_sec: float)
signal building_shortage_changed(building_id: String, missing_item_name: String)
signal toast_requested(message: String)

var building_catalog: Dictionary = {}
var placed_buildings: Array[Dictionary] = []
var visit_slots: Dictionary = {} # 客人预约只在当前场景有效
var shop_levels: Dictionary = {} # instance_id -> level (1..4)
var unlocked_districts: Array[String] = ["cat_main_street"]
var map_size: int = 48 # 48×48 宽敞六阶渐进解锁大世界
var fever_timers: Dictionary = {} # instance_id -> remaining seconds
var building_shortages: Dictionary = {} # instance_id -> shortage text (e.g. "缺肥美三文鱼!")
var harvest_cooldowns: Dictionary = {} # instance_id -> remaining cooldown seconds

var _passive_accum: float = 0.0
var _first_builds: Dictionary = {}
var _next_branch: Dictionary = {}
var _building_coin_accum: Dictionary = {} # instance_id -> fractional coin yield
var _producer_accum: Dictionary = {} # instance_id:item_id -> fractional yield
var _shop_consume_accum: Dictionary = {} # instance_id -> fractional consume
const PASSIVE_TICK_SEC: float = 5.0
const SHORTAGE_REVENUE_MULT: float = 0.35
const HARVEST_COOLDOWN_SEC: float = 15.0
const OFFLINE_MAX_SEC: int = 8 * 3600
# 夜间委托采用轻量代管，不消耗仓库原料，也不叠加限时热潮或节庆。
const OFFLINE_EFFICIENCY: float = 0.10


func _ready() -> void:
	building_catalog = MvpCatalog.get_all_buildings()
	# 在导入完成的运行时装入字体，空缓存第一次扫描时主题本身不依赖导入文件。
	var theme := load("res://assets/ui/storybook_theme.tres") as Theme
	theme.default_font = load("res://assets/fonts/LXGWWenKaiLite-Medium.ttf") as Font


func reset_town() -> void:
	placed_buildings.clear()
	visit_slots.clear()
	shop_levels.clear()
	unlocked_districts.assign(["cat_main_street"])
	building_shortages.clear()
	apply_runtime_dict({}, 0)


func _process(delta: float) -> void:
	# 倒计时店铺热潮 Buff
	for bid in fever_timers.keys():
		fever_timers[bid] = maxf(0.0, float(fever_timers[bid]) - delta)
		if float(fever_timers[bid]) <= 0.0:
			fever_timers.erase(bid)
			fever_updated.emit(bid, 0.0)

	# 倒计时上游产区手动采收冷却
	for bid in harvest_cooldowns.keys():
		harvest_cooldowns[bid] = maxf(0.0, float(harvest_cooldowns[bid]) - delta)
		if float(harvest_cooldowns[bid]) <= 0.0:
			harvest_cooldowns.erase(bid)

	# 挂机自动营业结算（每 5 秒结一次）
	_passive_accum += delta
	if _passive_accum >= PASSIVE_TICK_SEC:
		_passive_accum -= PASSIVE_TICK_SEC
		if ResidentManager != null:
			var rest_bonus := ResidentManager.has_housing_rest_bonus(placed_buildings)
			var rest_mult: float = TimeWeatherManager.get_rest_efficiency_multiplier() if TimeWeatherManager != null else 1.0
			var massage_mult: float = _get_massage_rest_multiplier()
			ResidentManager.tick_stamina(PASSIVE_TICK_SEC, rest_bonus, rest_mult * massage_mult)
		_apply_passive_income()


func runtime_to_dict() -> Dictionary:
	return {
		"fever": fever_timers.duplicate(), "cooldowns": harvest_cooldowns.duplicate(),
		"built": _first_builds.duplicate(), "next_branch": _next_branch.duplicate(),
		"coins": _building_coin_accum.duplicate(), "produce": _producer_accum.duplicate(),
		"consume": _shop_consume_accum.duplicate(), "tick": _passive_accum,
	}


func apply_runtime_dict(state: Dictionary, elapsed_sec: int) -> void:
	var collections := {
		"fever": fever_timers, "cooldowns": harvest_cooldowns, "built": _first_builds,
		"next_branch": _next_branch, "coins": _building_coin_accum, "produce": _producer_accum,
		"consume": _shop_consume_accum,
	}
	for key in collections:
		var target: Dictionary = collections[key]
		target.clear()
		var raw: Variant = state.get(key, {})
		if not raw is Dictionary:
			continue
		for id in raw:
			var value: Variant = raw[id]
			if key == "built":
				if value == true:
					target[id] = true
			elif value is float or value is int:
				if key == "fever" or key == "cooldowns":
					var remaining := float(value) - maxi(elapsed_sec, 0)
					if remaining > 0.0:
						target[id] = remaining
				elif key == "next_branch":
					target[id] = maxi(2, int(value))
				else:
					target[id] = clampf(float(value), 0.0, 1.0)
	if not state.has("built"):
		for id in shop_levels:
			_first_builds[str(id).get_slice("#", 0)] = true
	_passive_accum = clampf(float(state.get("tick", 0.0)), 0.0, PASSIVE_TICK_SEC)


func get_placement(instance_id: String) -> Dictionary:
	for entry in placed_buildings:
		if entry.get("instance_id", entry["building_id"]) == instance_id:
			return entry
	return {}


func is_work_site(instance_id: String) -> bool:
	var bid: String = get_placement(instance_id).get("building_id", "")
	var data := building_catalog.get(bid) as BuildingData
	return data != null and data.category in ["producer", "shop"]


func get_build_cost(bid: String) -> int:
	var data := building_catalog.get(bid) as BuildingData
	if data == null:
		return -1
	var existing := 0
	if data.category in ["shop", "producer"]:
		for entry in placed_buildings:
			if entry["building_id"] == bid:
				existing += 1
	return data.build_cost * (1 + 2 * existing)


func reward_first_build(bid: String) -> void:
	if not _first_builds.has(bid) and building_catalog.has(bid):
		_first_builds[bid] = true
		EconomyManager.add_fame(15)


func register_building(building_id: String, grid_cell: Vector2i, level: int = 1, instance_id: String = "", auto_placed: bool = false) -> Dictionary:
	# 老存档第一座店沿用原键。坐标随搬迁变化，身份不变。
	var seq := int(_next_branch.get(building_id, 2))
	if instance_id.is_empty() or instance_id.get_slice("#", 0) != building_id:
		# 首店拆除后不复用其历史编号，避免当日日报和旧预约指向新店。
		instance_id = "%s#%d" % [building_id, seq] if _next_branch.has(building_id) else building_id
	while not get_placement(instance_id).is_empty():
		instance_id = "%s#%d" % [building_id, seq]
		seq += 1
	if instance_id.contains("#"):
		seq = maxi(seq, instance_id.get_slice("#", 1).to_int() + 1)
	_next_branch[building_id] = seq
	var lv := clampi(level, 1, 4)
	shop_levels[instance_id] = lv
	var entry := {
		"building_id": building_id, "instance_id": instance_id,
		"cell": grid_cell, "level": lv, "auto_placed": auto_placed,
	}
	placed_buildings.append(entry)
	building_registered.emit(entry)
	return entry


func get_shop_level(building_id: String) -> int:
	return int(shop_levels.get(building_id, 1))


func get_highest_shop_level(building_id: String) -> int:
	# 配方全连锁共享，研发资格由仍在营业的最高等级分店提供。
	var highest := 1
	for entry in placed_buildings:
		if entry.building_id == building_id:
			highest = maxi(highest, get_shop_level(entry.instance_id))
	return highest


func get_upgrade_cost(building_id: String) -> int:
	if not is_work_site(building_id):
		return -1
	var lv := get_shop_level(building_id)
	match lv:
		1: return 300
		2: return 800
		3: return 1800
		_: return -1


func upgrade_shop(building_id: String) -> bool:
	var cost := get_upgrade_cost(building_id)
	if cost < 0:
		return false
	if not EconomyManager.spend_coins(cost):
		return false
	var next_lv := get_shop_level(building_id) + 1
	shop_levels[building_id] = next_lv
	for entry in placed_buildings:
		if entry["instance_id"] == building_id:
			entry["level"] = next_lv
	shop_level_changed.emit(building_id, next_lv)
	SaveManager.save_game()
	return true


func activate_fever(building_id: String, duration_sec: float) -> void:
	if duration_sec <= 0.0:
		return
	fever_timers[building_id] = maxf(fever_timers.get(building_id, 0.0), duration_sec)
	fever_updated.emit(building_id, fever_timers[building_id])


func show_toast(message: String) -> void:
	toast_requested.emit(message)


func move_building(building_id: String, old_cell: Vector2i, new_cell: Vector2i) -> bool:
	for entry in placed_buildings:
		var bid: String = str(entry.get("building_id", ""))
		var cell: Vector2i = entry.get("cell", Vector2i.ZERO) as Vector2i
		if bid == building_id and cell == old_cell:
			entry["cell"] = new_cell
			if SynergyManager != null:
				SynergyManager.recalculate(placed_buildings)
			return true
	return false


func remove_building(building_id: String, origin_cell: Vector2i) -> bool:
	for i in range(placed_buildings.size()):
		var entry: Dictionary = placed_buildings[i]
		var bid: String = str(entry.get("building_id", ""))
		var cell: Vector2i = entry.get("cell", Vector2i.ZERO) as Vector2i
		if bid == building_id and cell == origin_cell:
			var key: String = entry["instance_id"]
			placed_buildings.remove_at(i)
			visit_slots.erase(key)
			ResidentManager.unassign_staff(key, false)
			for bucket in [shop_levels, fever_timers, harvest_cooldowns, building_shortages, _building_coin_accum, _shop_consume_accum]:
				bucket.erase(key)
			for product in _producer_accum.keys():
				if str(product).begins_with(key + ":"):
					_producer_accum.erase(product)
			if SynergyManager != null:
				SynergyManager.recalculate(placed_buildings)
			QuestManager.refresh_available_orders()
			return true
	return false


func calculate_offline_earnings(elapsed_sec: int) -> Dictionary:
	var clamped_sec: int = clampi(elapsed_sec, 0, OFFLINE_MAX_SEC)
	if clamped_sec < 60:
		return {"coins": 0, "fish": 0, "capped_sec": clamped_sec, "was_capped": false}
	var total_coins: float = 0.0
	var total_fish: float = 0.0
	for entry in placed_buildings:
		var bid: String = str(entry.get("building_id", ""))
		if not building_catalog.has(bid):
			continue
		var data: BuildingData = building_catalog[bid] as BuildingData
		if data == null:
			continue
		var cell: Vector2i = entry.get("cell", Vector2i.ZERO) as Vector2i
		var key: String = entry.get("instance_id", bid)
		var level_mult := 1.0 + 0.25 * float(get_shop_level(key) - 1)
		var staff_mult: float = ResidentManager.get_shop_talent_multiplier(key)
		var synergy_mult: float = SynergyManager.get_multiplier_for(bid, cell) if SynergyManager != null else 1.0
		var recipe_mult: float = RecipeManager.get_shop_recipe_multiplier(bid) if RecipeManager != null else 1.0
		total_coins += (data.coins_per_minute / 60.0) * float(clamped_sec) * level_mult * staff_mult * synergy_mult * recipe_mult * OFFLINE_EFFICIENCY
		total_fish += (data.fish_per_minute / 60.0) * float(clamped_sec) * level_mult * staff_mult * synergy_mult * OFFLINE_EFFICIENCY
	return {
		"coins": int(round(total_coins)),
		"fish": int(round(total_fish)),
		"capped_sec": clamped_sec,
		"was_capped": elapsed_sec > OFFLINE_MAX_SEC,
	}


func get_harvest_cooldown(building_id: String) -> float:
	return float(harvest_cooldowns.get(building_id, 0.0))


func get_building_shortage_text(building_id: String) -> String:
	return str(building_shortages.get(building_id, ""))


func harvest_producer(instance_id: String) -> Dictionary:
	var building_id: String = get_placement(instance_id).get("building_id", "")
	if building_id != "producer_garden" and building_id != "producer_supply_dock":
		return {
			"ok": false,
			"message": "该建筑不支持手动采收",
			"items": {},
		}

	var cd: float = get_harvest_cooldown(instance_id)
	if cd > 0.0:
		return {
			"ok": false,
			"message": "原料准备中，请 %d 秒后再来采收~" % int(ceil(cd)),
			"items": {},
		}

	var lv: int = get_shop_level(instance_id)
	var grants: Dictionary = {}
	var label_prefix: String = ""
	if building_id == "producer_garden":
		label_prefix = "采收暖阳小菜园"
		grants["pumpkin"] = 4 + maxi(0, lv - 1)
		grants["catnip"] = 2 + maxi(0, lv - 1)
	elif building_id == "producer_supply_dock":
		label_prefix = "海港补给站卸货"
		grants["chicken"] = 5 + maxi(0, lv - 1)
		grants["egg_yolk"] = 4 + maxi(0, lv - 1)
		grants["duck"] = 3 + maxi(0, lv - 1)
		if "dog_park" in unlocked_districts:
			grants["bone_prime"] = 3 + maxi(0, lv - 1)

	var added_items: Dictionary = {}
	var parts: Array[String] = []
	var total_added: int = 0
	for item_id_key in grants.keys():
		var item_id: String = str(item_id_key)
		var req_amt: int = int(grants[item_id_key])
		var added: int = InventoryManager.add_item(item_id, req_amt)
		if added > 0:
			added_items[item_id] = added
			total_added += added
			parts.append("%s +%d" % [InventoryManager.get_item_display_name(item_id), added])

	if total_added <= 0:
		return {
			"ok": false,
			"message": "仓库对应食材已满，先让小店消耗一些再采收吧~",
			"items": {},
		}

	harvest_cooldowns[instance_id] = HARVEST_COOLDOWN_SEC
	return {
		"ok": true,
		"message": "%s：%s！" % [label_prefix, "、".join(parts)],
		"items": added_items,
	}


func _set_building_shortage(building_id: String, shortage_text: String) -> void:
	var prev: String = str(building_shortages.get(building_id, ""))
	if shortage_text.is_empty():
		if building_shortages.has(building_id):
			building_shortages.erase(building_id)
		if not prev.is_empty():
			building_shortage_changed.emit(building_id, "")
	else:
		building_shortages[building_id] = shortage_text
		if prev != shortage_text:
			building_shortage_changed.emit(building_id, shortage_text)


func _accumulate_and_add_item(key: String, item_id: String, delta_amount: float) -> int:
	if delta_amount <= 0.0 or InventoryManager == null:
		return 0
	var product := key + ":" + item_id
	# 旧档按食材合并余量，只能由第一家生产该食材的分店承接一次。
	var acc: float = float(_producer_accum.get(product, _producer_accum.get(item_id, 0.0))) + delta_amount
	_producer_accum.erase(item_id)
	var whole: int = int(floor(acc))
	_producer_accum[product] = acc - float(whole)
	if item_id == "pumpkin":
		var batches := whole
		whole = 0
		for i in batches:
			whole += randi_range(1, 2)
	if whole > 0:
		return InventoryManager.add_item(item_id, whole)
	return 0


func _get_massage_rest_multiplier() -> float:
	for entry in placed_buildings:
		if str(entry.get("building_id", "")) == "shop_massage":
			return 1.5
	return 1.0


func _apply_passive_income() -> void:
	var whole_total_coins: int = 0
	var tick_min: float = PASSIVE_TICK_SEC / 60.0
	var festival_mult: float = EventManager.get_festival_income_multiplier() if EventManager != null else 1.0
	var is_night: bool = TimeWeatherManager != null and TimeWeatherManager.current_phase_id == "night"
	var global_dist_mult: float = SynergyManager.get_global_district_multiplier(is_night) if SynergyManager != null and SynergyManager.has_method("get_global_district_multiplier") else 1.0
	for entry in placed_buildings:
		var bid: String = str(entry.get("building_id", ""))
		if not building_catalog.has(bid):
			continue
		var data: BuildingData = building_catalog[bid] as BuildingData
		if data == null:
			continue
		var cell: Vector2i = entry.get("cell", Vector2i.ZERO) as Vector2i
		var key: String = entry.get("instance_id", bid)
		var lv := get_shop_level(key)
		# 手操期间，使用同种原料的自动营业暂停，避免同时扣走最后一份。
		if MiniGameBridge.is_material_reserved(InventoryManager.get_shop_required_item(bid)):
			continue
		var lv_mult: float = 1.0 + 0.25 * float(lv - 1)
		var fever_mult: float = 2.0 if fever_timers.has(key) else 1.0
		var staff_mult: float = ResidentManager.get_shop_talent_multiplier(key)
		var synergy_mult: float = SynergyManager.get_multiplier_for(bid, cell) if SynergyManager != null else 1.0
		var time_weather_mult: float = TimeWeatherManager.get_income_multiplier(bid) if TimeWeatherManager != null else 1.0
		var recipe_mult: float = RecipeManager.get_shop_recipe_multiplier(bid) if RecipeManager != null else 1.0
		var lucky_mult: float = ResidentManager.roll_lucky_bonus_multiplier(key) if ResidentManager != null else 1.0
		var shop_fest_mult: float = (festival_mult * global_dist_mult) if data.category == "shop" else 1.0
		var mult: float = fever_mult * staff_mult * synergy_mult * time_weather_mult * recipe_mult * lucky_mult * shop_fest_mult
		var added_fish: int = 0

		# 1. 上游产区自动生产原料进入 InventoryManager（fish_common 自动同步 EconomyManager.fish）
		if bid == "producer_pier":
			var fish_rate: float = data.fish_per_minute if data.fish_per_minute > 0.0 else 2.0
			added_fish += _accumulate_and_add_item(key, "fish_common", fish_rate * tick_min * mult * lv_mult)
			if lv >= 2:
				_accumulate_and_add_item(key, "salmon", 0.4 * tick_min * mult)
				if randf() < 0.05 * mult:
					InventoryManager.add_item("salmon", 1)
		elif bid == "producer_garden":
			_accumulate_and_add_item(key, "pumpkin", 1.5 * tick_min * mult * lv_mult)
			var catnip_rate: float = 0.6 if lv == 1 else 0.9
			_accumulate_and_add_item(key, "catnip", catnip_rate * tick_min * mult)
		elif bid == "producer_supply_dock":
			_accumulate_and_add_item(key, "chicken", 1.4 * tick_min * mult * lv_mult)
			_accumulate_and_add_item(key, "egg_yolk", 1.2 * tick_min * mult * lv_mult)
			var duck_rate: float = 0.6 if lv == 1 else 0.85
			_accumulate_and_add_item(key, "duck", duck_rate * tick_min * mult)
			if "dog_park" in unlocked_districts:
				_accumulate_and_add_item(key, "bone_prime", 1.0 * tick_min * mult * lv_mult)
		elif data.fish_per_minute > 0.0:
			added_fish += _accumulate_and_add_item(key, "fish_common", data.fish_per_minute * tick_min * mult)

		# 2. 餐饮店铺自动耗料与柔性缺货（库存足 100%，缺货降为 35% 并提示，绝不卡死）
		var revenue_mult: float = 1.0
		var req_item: String = InventoryManager.get_shop_required_item(bid) if InventoryManager != null else ""
		if not req_item.is_empty():
			var consume_acc: float = float(_shop_consume_accum.get(key, 0.0)) + tick_min
			var is_short: bool = false
			if consume_acc >= 1.0 - 0.000001:
				var need: int = int(floor(consume_acc + 0.000001))
				_shop_consume_accum[key] = maxf(0.0, consume_acc - float(need))
				is_short = not InventoryManager.consume_item(req_item, need)
			else:
				_shop_consume_accum[key] = consume_acc
				is_short = InventoryManager.get_count(req_item) <= 0

			if is_short:
				revenue_mult = SHORTAGE_REVENUE_MULT
				var item_name: String = InventoryManager.get_item_display_name(req_item)
				_set_building_shortage(key, "缺%s!" % item_name)
			else:
				_set_building_shortage(key, "")

		var b_coins: float = (data.coins_per_minute / 60.0) * PASSIVE_TICK_SEC * lv_mult * mult * revenue_mult
		var b_acc: float = float(_building_coin_accum.get(key, 0.0)) + b_coins
		var whole_b_coins: int = int(floor(b_acc))
		_building_coin_accum[key] = b_acc - float(whole_b_coins)
		whole_total_coins += whole_b_coins

		if data.category == "shop" and ResidentManager != null:
			ResidentManager.grant_work_exp(key, 2)

		if TimeWeatherManager != null and (whole_b_coins > 0 or added_fish > 0):
			TimeWeatherManager.record_daily_income(key, whole_b_coins, added_fish)

	if whole_total_coins > 0:
		EconomyManager.add_coins(whole_total_coins)
