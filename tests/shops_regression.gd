extends "res://tests/town_regression.gd"

const GRILL := "shop_grilled_fish"
const PIER := "producer_pier"
const BBQ := "shop_dog_bbq"
const SPA := "shop_capybara_onsen"
const TIMED := [GRILL, BBQ, SPA]
var result: MiniGameResult
var callbacks := 0
var saves := 0
var vip_awards := 0


func _run() -> void:
	await _test_catch_release()
	if not await _enter(1, true):
		return
	town._journey._skip.pressed.emit()
	EconomyManager.add_coins(10000)
	EconomyManager.add_fame(1400)
	for id in ["dog_park", "north_terrace", "capybara_onsen"]:
		town._on_district_unlock_requested(id, 0, 0)
		if id == "dog_park":
			town._on_confirm_repair_bridge()
	for shop in [BBQ, SPA]:
		if not _check(_place(shop), "Place " + shop):
			return
	await _frames()
	MiniGameBridge.minigame_completed.connect(func(res):
		result = res
		callbacks += 1
	)
	MiniGameBridge.shift_settled.connect(func(_res, saved):
		_check(saved, "Shift committed")
		saves += 1
	)
	EventManager.vip_challenge_completed.connect(func(_reward): vip_awards += 1)
	for shop in [GRILL, BBQ, SPA, MEAL, PIER, GROOM]:
		var target: String = GRILL if shop == PIER else shop
		EventManager.trigger_event("vip_visit", target)
		for mode in ["zero", "early", "full"]:
			if shop == PIER and mode == "full":
				InventoryManager.add_item("fish_common", InventoryManager.capacity)
			if not await _shift(shop, mode, target):
				return
	# 不再手动保存。最后一次洗护的自动结算必须已经提交任务和 VIP 奖励。
	var expected := _snapshot(GROOM)
	_check(expected.stats.shop_games_completed == 5 and expected.stats.fishing_games_completed == 1, "All six services counted once")
	await _leave()
	if await _enter(1, false):
		_check(_snapshot(GROOM) == expected, "Reload shift, tasks, inventory, reputation and VIP")
		_check(not EventManager.is_event_active(), "Consumed VIP remains gone")
		MiniGameBridge.finish_minigame(result)
		_check(_snapshot(GROOM) == expected, "Stale callback after reload")


func _place(shop: String) -> bool:
	var data: BuildingData = GameManager.building_catalog.get(shop)
	if data:
		for x in range(12, 40):
			for y in range(12, 32):
				var cell := Vector2i(x, y)
				if town._can_place_building(data, cell):
					town._place_building_internal(shop, cell, true)
					return town._building_nodes.has(shop)
	return false


func _snapshot(shop: String) -> Dictionary:
	return {
		"coins": EconomyManager.coins, "fame": EconomyManager.fame,
		"stock": InventoryManager.stock.duplicate(),
		"rep": RecipeManager.get_shop_reputation_points(shop),
		"residents": ResidentManager.resident_instances.size(),
		"stats": QuestManager._stats.duplicate(), "orders": QuestManager.get_daily_orders(),
		"vip": EventManager.get_active_vip_shop_id(),
		"ledger": TimeWeatherManager.to_dict().daily_coins,
		"day": TimeWeatherManager.day_number,
	}


func _shift(shop: String, mode: String, target: String) -> bool:
	var label := shop + " " + mode
	var full := mode == "full"
	var paid := full or (mode == "early" and shop != GROOM)
	var overnight := full and shop == GROOM
	if overnight:
		TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC - 1.0)
	var before := _snapshot(shop)
	var old_fever := GameManager.fever_timers.duplicate()
	var awards := vip_awards
	callbacks = 0
	saves = 0
	result = null
	town._launch_building_minigame(town._building_nodes[shop].front())
	var game = town._active_game
	if not _check(game != null and MiniGameBridge.current.is_vip == (target == shop), label + " launch"):
		return false
	if overnight:
		EventManager._process(100.0)
		TimeWeatherManager.advance_time(2.0)
		_check(EventManager.get_active_vip_shop_id() == shop, "Accepted VIP held overnight")
		_check(QuestManager.current_day == 2 and TimeWeatherManager.last_ledger.coins == before.ledger, "Yesterday excludes pending service")
		_check(town._overlay_layer.get_child_count() == 0 and not town._pending_ledger.is_empty(), "Ledger waits for game")
		before = _snapshot(shop)
	if mode != "zero":
		match shop:
			GROOM:
				_wash(game, full)
			MEAL:
				for i in (game._shift_orders.size() if full else 1):
					_serve_meal(game)
			PIER:
				for i in (3 if full else 1):
					_fish(game)
			GRILL:
				_grill(game)
			BBQ:
				for i in (3 if full else 1):
					game._fan_btn.button_down.emit()
					game._process(3.5)
					game._fan_btn.button_up.emit()
					game._serve_btn.pressed.emit()
			SPA:
				game._warm_btn.pressed.emit()
				if full:
					game._yuzu_btn.pressed.emit()
					for i in 2:
						game._process(2.5)
						for j in 3:
							game._stage.capybara_tapped.emit(j)
	if shop in TIMED and mode != "early":
		game._process(90.0)
	elif not full:
		game._back_btn.pressed.emit()
	if not _check(result != null and not MiniGameBridge.is_in_minigame, label + " returns"):
		return false
	var after := _snapshot(shop)
	_check(result.completed == paid and result.full_clear == full, label + " service eligibility")
	_check(result.stars > 0 if full else result.stars == 0, label + " stars")
	if not paid:
		_check(before == after, label + " no rewards or charges")
	if not full:
		_check(old_fever == GameManager.fever_timers and before.rep == after.rep, label + " no fever or reputation")
	var metric := "fishing_games_completed" if shop == PIER else "shop_games_completed"
	_check(after.stats[metric] == before.stats[metric] + int(full), label + " quest count")
	var wins := full and target == shop and result.stars >= 2
	var bonus := maxi(180, result.coins_earned * 2) if wins else 0
	_check(vip_awards == awards + int(wins) and after.vip == ("" if wins else target), label + " VIP consumed only on success")
	_check(after.coins == before.coins + result.coins_earned + bonus, label + " exact coins")
	_check(after.ledger == before.ledger + result.coins_earned + bonus, label + " daily income")
	_check(after.fame == before.fame + result.stars * 5 + (30 if wins else 0), label + " exact fame")
	if full and shop == GROOM:
		_check(wins and after.rep == before.rep + 70, "Three-star grooming plus VIP reputation")
	if full and shop == GRILL:
		_check(result.stars == 1 and not wins, "One dish misses VIP threshold")
	if paid:
		_check(result.coins_earned > 0 or shop == PIER, label + " service income")
		if shop in [GRILL, MEAL, BBQ]:
			var item: String = {GRILL: "fish_common", MEAL: "salmon", BBQ: "bone_prime"}[shop]
			var count := 1
			if full and shop == MEAL:
				count = game._shift_orders.size()
			elif full and shop == BBQ:
				count = 3
			_check(before.stock[item] - after.stock[item] == count, label + " exact material costs")
		if shop == PIER:
			if full:
				_check(result.overflow.get("fish_common") == 9 and result.fish_earned == 0, "Full warehouse reports all overflow")
				_check(before.stats.total_fish_earned == after.stats.total_fish_earned, "Overflow excluded from tasks")
			else:
				_check(after.stock.fish_common == before.stock.fish_common + 3, "One catch banked")
	# 模拟同帧返回和延迟重复回调，结算对象来自真实游戏。
	game._back_btn.pressed.emit()
	MiniGameBridge.finish_minigame(result)
	_check(callbacks == 1 and saves == int(paid) and _snapshot(shop) == after, label + " exactly once")
	await _frames()
	if paid:
		town.request_back()
		await _frames()
	if overnight:
		_check(town._overlay_layer.get_child_count() == 1, "Receipt and ledger close separately")
		town.request_back()
		await _frames()
	return _check(town.is_town_idle() and not is_instance_valid(game), label + " clean exit")


func _grill(game) -> void:
	game._put_fish_btn.pressed.emit()
	for side in 2:
		game._process(game._get_cook_time() + 0.01)
		game._stage.slot_clicked.emit(0)


func _pointer(button: Button, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = button.get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	button.get_viewport().push_input(event, true)


func _test_catch_release() -> void:
	# 独立场景不提交渔获。由 Viewport 分发按下、点击与松开，保留引擎的信号顺序。
	var game = preload("res://minigames/fishing_pier/fishing_pier.tscn").instantiate()
	add_child(game)
	await _frames()
	var button: Button = game._action_btn
	game._forced_catch_id = "sardine"
	_pointer(button, true)
	_pointer(button, false)
	game._process(1.0)
	game._process(3.0)
	_check(game._phase == game.Phase.BITE, "Cast reaches bite before hold")
	_pointer(button, true)
	if _check(game._phase == game.Phase.REEL and game._btn_holding, "Hold enters reel"):
		# 固定钓起瞬间，确保指针仍按着。完整收线与渔获结算由 _fish 覆盖。
		game._complete_catch()
		await get_tree().create_timer(0.65).timeout
		_check(game._phase == game.Phase.CATCH and game._catch_lock_timer <= 0.0, "Catch unlocked before release")
	_pointer(button, false)
	await _frames()
	_check(game._phase == game.Phase.CATCH, "Releasing reel after lock must keep CATCH")
	_pointer(button, true)
	_pointer(button, false)
	_check(game._phase == game.Phase.CAST, "Next tap advances CATCH to CAST")
	game.queue_free()
	await _frames()


func _fish(game) -> void:
	game._forced_catch_id = "sardine"
	var count: int = game._catches_done
	game._action_btn.pressed.emit()
	game._process(1.0)
	game._process(3.0)
	game._action_btn.button_down.emit()
	for frame in 300:
		if game._catches_done > count:
			break
		if game._fish_pos > game._zone_center and not game._btn_holding:
			game._action_btn.button_down.emit()
		elif game._fish_pos <= game._zone_center and game._btn_holding:
			game._action_btn.button_up.emit()
		game._process(0.05)
	game._action_btn.button_up.emit()
	game._process(0.5)
	game._action_btn.pressed.emit()
