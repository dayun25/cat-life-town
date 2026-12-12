extends RefCounted

const ORDERS := [
	{"id": "A", "title": "烤鱼", "costs": {"fish_common": 2}, "coins": 38, "fame": 1},
	{"id": "B", "title": "南瓜盅", "costs": {"fish_common": 1, "pumpkin": 2}, "coins": 54, "fame": 3},
	{"id": "C", "title": "蛋黄饭", "costs": {"fish_common": 1, "egg_yolk": 1}, "coins": 45, "fame": 2},
]
const STAMP_GOAL := 6
const KEY := "harbor_cart"

# 同步通知期间，即使面板重新创建了实例，也不能再次交餐。
static var _delivering := false


func catalog() -> Array:
	return ORDERS.duplicate(true)


func _record() -> Dictionary:
	var saved: Variant = SaveManager.story.get(KEY, {"day": 0, "served": [], "stamps": 0})
	if not saved is Dictionary or not saved.get("served") is Array or saved.served.size() > 2:
		return {}
	for field in ["day", "stamps"]:
		var value: Variant = saved.get(field)
		if not (value is int or value is float) or value < 0 or int(value) != value:
			return {}
	if saved.stamps >= STAMP_GOAL:
		return {}
	for id in saved.served:
		if id not in ["A", "B", "C"] or saved.served.count(id) != 1:
			return {}
	return saved


func snapshot() -> Dictionary:
	var record := _record()
	var day := TimeWeatherManager.day_number
	# 只在成交时推进保存的日号。回拨时仍保留最近一次成交的限额。
	var served: Array = []
	if day <= int(record.get("day", 0)):
		served = record.served.duplicate()
	return {"slot": SaveManager.slot, "day": day, "served": served,
		"stamps": int(record.get("stamps", 0)), "stamp_goal": STAMP_GOAL}


func _reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "coins": 0, "fame": 0, "bonus": false}


func _order(order_id: String) -> Dictionary:
	for order in ORDERS:
		if order.id == order_id:
			return order
	return {}


func quote(order_id: String, expected_day: int, expected_slot: int) -> Dictionary:
	if _delivering or SaveManager._busy:
		return _reject("正在结算，请稍候")
	if expected_slot != SaveManager.slot or expected_day != TimeWeatherManager.day_number:
		return _reject("订单已变化，请重新选择")
	if SaveManager.write_blocked:
		return _reject("存档受保护，暂不能交餐")
	if AudioManager.is_suspended() or SaveManager.get_tree().paused or TimeWeatherManager.paused:
		return _reject("游戏暂停中")
	var order := _order(order_id)
	if order.is_empty():
		return _reject("找不到这份订单")
	var record := _record()
	if record.is_empty() or expected_day < 1 or expected_day < int(record.day):
		return _reject("请核对餐车日期和记录")
	if expected_day == int(record.day):
		if order_id in record.served:
			return _reject("今天已交过这份餐")
		if record.served.size() >= 2:
			return _reject("今日已交满两单")
	for item in order.costs:
		if MiniGameBridge.is_material_reserved(item):
			return _reject("食材已为店铺预留")
	if not InventoryManager.can_consume(order.costs):
		return _reject("仓库食材不足")
	var bonus: bool = int(record.stamps) + 1 == STAMP_GOAL
	return {"ok": true, "reason": "", "bonus": bonus,
		"coins": order.coins + (100 if bonus else 0), "fame": order.fame + (6 if bonus else 0)}


func deliver(order_id: String, expected_day: int, expected_slot: int) -> Dictionary:
	var result := quote(order_id, expected_day, expected_slot)
	if not result.ok:
		return result
	_delivering = true
	var state := snapshot()
	state.served.append(order_id)
	var record := {"day": state.day, "served": state.served, "stamps": (state.stamps + 1) % STAMP_GOAL}
	# 在独立的整档快照里扣料和入账，主档替换成功后才发布一次完整状态。
	var candidate := SaveManager._snapshot()
	var costs: Dictionary = _order(order_id).costs
	for item in costs:
		candidate.inventory.stock[item] -= costs[item]
	candidate.fish = candidate.inventory.stock.fish_common
	candidate.coins += result.coins
	candidate.fame += result.fame
	candidate.story[KEY] = record
	if not SaveManager.save_transaction(candidate):
		_delivering = false
		return _reject("保存失败，请重试")

	SaveManager.story[KEY] = record
	for item in costs:
		InventoryManager.stock[item] = candidate.inventory.stock[item]
	EconomyManager.fish = candidate.fish
	EconomyManager.coins = candidate.coins
	EconomyManager.fame = candidate.fame
	EconomyManager.resources_changed.emit(candidate.coins, candidate.fish, candidate.fame)
	InventoryManager.inventory_changed.emit()
	EconomyManager.coins_received.emit(result.coins, KEY)
	_delivering = false
	return result
