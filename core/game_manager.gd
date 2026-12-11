extends Node

signal building_registered(instance: Dictionary)
signal shop_level_changed(building_id: String, new_level: int)
signal fever_updated(building_id: String, remaining_sec: float)
signal toast_requested(message: String)

var building_catalog: Dictionary = {}
var placed_buildings: Array[Dictionary] = []
var shop_levels: Dictionary = {} # building_id -> level (1..4)
var unlocked_districts: Array[String] = ["cat_main_street"]
var fever_timers: Dictionary = {} # building_id -> remaining seconds

var _passive_accum: float = 0.0
const PASSIVE_TICK_SEC: float = 5.0


func _ready() -> void:
	building_catalog = MvpCatalog.get_all_buildings()


func _process(delta: float) -> void:
	# 倒计时店铺热潮 Buff
	for bid in fever_timers.keys():
		fever_timers[bid] = maxf(0.0, fever_timers[bid] - delta)
		if fever_timers[bid] <= 0.0:
			fever_timers.erase(bid)
			fever_updated.emit(bid, 0.0)

	# 挂机自动营业结算（每 5 秒结一次）
	_passive_accum += delta
	if _passive_accum >= PASSIVE_TICK_SEC:
		_passive_accum -= PASSIVE_TICK_SEC
		_apply_passive_income()


func register_building(building_id: String, grid_cell: Vector2i, level: int = 1) -> Dictionary:
	var lv := maxi(level, get_shop_level(building_id))
	shop_levels[building_id] = lv
	var entry := {
		"building_id": building_id,
		"cell": grid_cell,
		"level": lv,
	}
	placed_buildings.append(entry)
	building_registered.emit(entry)
	return entry


func get_shop_level(building_id: String) -> int:
	return int(shop_levels.get(building_id, 1))


func get_upgrade_cost(building_id: String) -> int:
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
		if entry["building_id"] == building_id:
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


func _apply_passive_income() -> void:
	var total_coins: float = 0.0
	var total_fish: float = 0.0
	for entry in placed_buildings:
		var bid: String = entry["building_id"]
		if not building_catalog.has(bid):
			continue
		var data: BuildingData = building_catalog[bid]
		var mult: float = 2.0 if fever_timers.has(bid) else 1.0
		total_coins += (data.coins_per_minute / 60.0) * PASSIVE_TICK_SEC * mult
		total_fish += (data.fish_per_minute / 60.0) * PASSIVE_TICK_SEC * mult
	if total_coins >= 1.0:
		EconomyManager.add_coins(int(round(total_coins)))
	if total_fish >= 1.0:
		EconomyManager.add_fish(int(round(total_fish)))
