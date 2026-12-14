extends RefCounted

const KEY := "town_happenings"
const OPTIONS := {
	"crate": {
		"A": {"items": {"fish_common": 2, "pumpkin": 1}},
		"B": {"coins": 18},
	},
	"birthday": {
		"A": {"items": {"fish_common": -1}, "fame": 4},
		"B": {"fame": 1},
	},
	"letter": {
		"A": {"coins": 15},
		"B": {"fame": 2},
	},
}

# 同步信号可能重新打开面板并创建另一个实例。
static var _resolving := false


func _record() -> Dictionary:
	var saved: Variant = SaveManager.story.get(KEY, {"slot": SaveManager.slot, "day": 0})
	if not saved is Dictionary or saved.get("slot") != SaveManager.slot:
		return {}
	var day: Variant = saved.get("day")
	if not (day is int or day is float) or day < 0 or int(day) != day:
		return {}
	if day > 0 and (saved.get("choice") not in ["A", "B"] or not saved.get("uid") is String):
		return {}
	var pinned: Variant = saved.get("birthday_day", 0)
	if not (pinned is int or pinned is float) or int(pinned) != pinned or not saved.get("birthday_uid", "") is String:
		return {}
	return saved


func _schedule(record: Dictionary) -> Dictionary:
	var slot := SaveManager.slot
	var day := TimeWeatherManager.day_number
	var done: bool = day > 0 and day == record.get("day")
	var draw := ("town:%d:%d" % [slot, day]).sha256_buffer()[0]
	var kind := "crate" if day == 1 or (day != 3 and draw < 128) else "letter"
	var uid := ""
	if day % 4 == 2:
		# 空镇也固定当日的替代事件。已办记录单独保留，预览未来生日不覆盖它。
		if done:
			uid = record.uid
		elif record.get("birthday_day") == day and record.get("birthday_uid") is String:
			uid = record.birthday_uid
		elif not ResidentManager.resident_instances.is_empty() and not ResidentManager.residents.is_empty():
			var residents := ResidentManager.resident_instances
			var resident := residents[floori(day / 4.0) % residents.size()]
			if resident != null:
				uid = resident.uid
		if not uid.is_empty():
			kind = "birthday"
	return {"slot": slot, "day": day, "kind": kind, "uid": uid,
		"id": "%d:%d:%s:%s" % [slot, day, kind, uid],
		"done": done, "choice": record.choice if done else ""}


func snapshot() -> Dictionary:
	var record := _record()
	var state := _schedule(record)
	# 只在首次查看生日时锁定 UID，随正常保存持久化。报价不调用此入口。
	if not record.is_empty() and state.day % 4 == 2 and state.day > record.day \
			and state.day > record.get("birthday_day", 0) and not SaveManager.write_blocked and not SaveManager._busy:
		record.birthday_day = state.day
		record.birthday_uid = state.uid
		SaveManager.story[KEY] = record
	return state


func _reason(state: Dictionary, record: Dictionary, event_id: String, option: String,
		expected_day: int, expected_slot: int, items: Dictionary) -> String:
	if _resolving or SaveManager._busy:
		return "正在结算，请稍候"
	if state.slot != expected_slot or state.day != expected_day or state.id != event_id or option not in ["A", "B"]:
		return "新鲜事已变化，请重新选择"
	if SaveManager.write_blocked:
		return "存档受保护，暂不能办理"
	if record.is_empty() or expected_day < 1 or expected_day < record.day:
		return "请核对小镇日期和记录"
	if state.done:
		return "今天的新鲜事已办好"
	if AudioManager.is_suspended() or SaveManager.get_tree().paused or TimeWeatherManager.paused:
		return "游戏暂停中"
	if MiniGameBridge.is_in_minigame or MiniGameBridge._settling:
		return "请先完成小游戏"
	if state.kind == "birthday" and not ResidentManager.resident_instances.any(
			func(resident): return resident != null and resident.uid == state.uid):
		return "今天的寿星暂时不在镇上"
	var stock := InventoryManager.stock
	if stock.get("fish_common") != EconomyManager.fish or EconomyManager.fish < 0 or EconomyManager.fish > InventoryManager.capacity:
		return "鲜鱼库存正在同步，请稍后再试"
	for item in items:
		if MiniGameBridge.is_material_reserved(item):
			return "食材已为店铺预留"
		var count := int(stock.get(item, 0)) + int(items[item])
		if count < 0:
			return "鲜鱼不足，可以改送祝福"
		if count > InventoryManager.capacity:
			return "仓库空间不足，请为 2 条鲜鱼和 1 个南瓜腾出位置"
	return ""


func quote(event_id: String, option: String, expected_day: int, expected_slot: int) -> Dictionary:
	var record := _record()
	var state := _schedule(record)
	# 跨日的旧面板仍展示原报价，只有当前完整 ID 能通过结算校验。
	var kind := event_id.get_slice(":", 2) if event_id.get_slice_count(":") >= 3 else ""
	var offer: Dictionary = OPTIONS.get(kind, {}).get(option, {})
	var items: Dictionary = offer.get("items", {}).duplicate()
	var reason := _reason(state, record, event_id, option, expected_day, expected_slot, items)
	return {"ok": reason.is_empty(), "reason": reason, "coins": offer.get("coins", 0),
		"fame": offer.get("fame", 0), "items": items}


func _reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "coins": 0, "fame": 0, "items": {}}


func _stage_fish_progress(quests: Dictionary, amount: int) -> void:
	# 与 QuestManager._on_resources_changed 同步，仅修改落盘副本。内存由原信号推进一次。
	if amount <= 0 or QuestManager._is_loading or QuestManager._is_granting_reward:
		return
	quests.stats.total_fish_earned += amount
	for order in quests.daily_orders:
		if not order.claimed and order.metric == "fish_earned":
			order.progress = mini(maxi(1, order.target), order.progress + amount)


func resolve(event_id: String, option: String, expected_day: int, expected_slot: int) -> Dictionary:
	var result := quote(event_id, option, expected_day, expected_slot)
	if not result.ok:
		return _reject(result.reason)
	_resolving = true
	var state := _schedule(_record())
	var candidate := SaveManager._snapshot()
	candidate.story[KEY] = {"slot": state.slot, "day": state.day, "uid": state.uid, "choice": option}
	for item in result.items:
		candidate.inventory.stock[item] += result.items[item]
	candidate.fish = candidate.inventory.stock.fish_common
	candidate.coins += result.coins
	candidate.fame += result.fame
	_stage_fish_progress(candidate.quests, result.items.get("fish_common", 0))
	if not SaveManager.save_transaction(candidate):
		_resolving = false
		return _reject("保存失败，请重试")

	SaveManager.story[KEY] = candidate.story[KEY]
	for item in result.items:
		InventoryManager.stock[item] = candidate.inventory.stock[item]
	EconomyManager.fish = candidate.fish
	EconomyManager.coins = candidate.coins
	EconomyManager.fame = candidate.fame
	EconomyManager.resources_changed.emit(candidate.coins, candidate.fish, candidate.fame)
	if not result.items.is_empty():
		InventoryManager.inventory_changed.emit()
	if result.coins > 0:
		EconomyManager.coins_received.emit(result.coins, KEY)
	_resolving = false
	return result
