extends Node

const TOWN := preload("res://world/town_world.tscn")
const MEAL := "shop_cat_meal"
const GRILL := "shop_grilled_fish"
const GARDEN := "producer_garden"
const SPA := "shop_capybara_onsen"
const BBQ := "shop_dog_bbq"
var checks := 0
var failures := 0


func _ready() -> void:
	var project := str(ProjectSettings.get_setting("application/config/name"))
	if not project.begins_with("CatLifeSaveTest_") or OS.get_user_data_dir().get_file() != project or ProjectSettings.get_setting("application/config/use_custom_user_dir", false):
		push_error("Refusing economy regression outside an isolated CatLifeSaveTest_ copy")
		get_tree().quit(2)
		return
	AudioManager.set_bgm_enabled(false)
	AudioManager.set_sfx_enabled(false)
	for manager in [GameManager, EventManager, TimeWeatherManager]:
		manager.set_process(false)
	SaveManager.select_slot(3)
	await _branch_panels()
	await _bbq_orders(0, 0, 0, false)
	await _bbq_orders(1, 0, 1, false)
	# 有配鱼但主料已耗尽，直到超时也不能单独扣鱼或多发收入。
	await _bbq_orders(1, 2, 1, true, true)
	await _bbq_orders(3, 0, 1, true)
	await _bbq_orders(3, 1, 2, true)
	await _bbq_orders(3, 2, 3, true)
	_branches()
	_legacy()
	_producers()
	_inventory()
	_reservations()
	await _offline()
	await _onsen()
	SaveManager.reset_all_state()
	await get_tree().process_frame
	if failures == 0:
		print("ECONOMY_REGRESSION_OK ", checks, " checks")
	get_tree().quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _fresh() -> void:
	SaveManager.reset_all_state()
	_check(SaveManager.reset_save(), "Reset isolated slot")
	SaveManager.story.intro = "done"


func _reload() -> void:
	SaveManager.reset_all_state()
	var data := SaveManager.load_game()
	_check(SaveManager.apply_loaded_data(data), "Restore snapshot")
	QuestManager.set_loading_state(true)
	for b in data.buildings:
		GameManager.register_building(b.building_id, Vector2i(b.x, b.y), b.level, b.instance_id)
	QuestManager.set_loading_state(false)


func _start(shop: String, key: String) -> MiniGameContext:
	var ctx := MiniGameContext.new()
	ctx.building_id = shop
	ctx.instance_id = key
	MiniGameBridge.minigame_requested.connect(func(_ctx): pass, CONNECT_ONE_SHOT)
	MiniGameBridge.launch_minigame(ctx)
	_check(MiniGameBridge.current == ctx, "Launch " + key)
	return ctx


func _frames() -> void:
	for i in 4:
		await get_tree().process_frame


func _pointer(button: Button, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = down
	get_viewport().push_input(event, true)


func _click(button: Button) -> void:
	_pointer(button, true)
	_pointer(button, false)


func _open_game(shop: String, key: String):
	var ctx := _start(shop, key)
	var game = load(GameManager.building_catalog[shop].minigame_scene_path).instantiate()
	add_child(game)
	game.start_with_context(ctx)
	game.set_process(false)
	await _frames()
	return game


func _branch_panels() -> void:
	_fresh()
	EconomyManager.add_coins(1000)
	InventoryManager.add_item("catnip", 1)
	GameManager.register_building(MEAL, Vector2i(17, 20))
	var b := GameManager.register_building(MEAL, Vector2i(25, 19))
	var uid: String = ResidentManager.resident_instances.front().uid
	_check(ResidentManager.assign_instance(MEAL, uid) and GameManager.upgrade_shop(b.instance_id), "A staffed, only B upgraded")
	_reload()
	var legacy := MiniGameContext.new()
	legacy.building_id = MEAL
	_check(MiniGameHelper.resolve_staff_profile(legacy, MEAL).instance.uid == uid, "Legacy type-only staff context")
	legacy.assigned_staff_ids.append(uid)
	_check(MiniGameHelper.resolve_staff_profile(legacy, GRILL).instance.uid == uid, "Legacy explicit staff UID")
	legacy.assigned_staff_ids[0] = ResidentManager.get_instance_by_uid(uid).species_id
	_check(MiniGameHelper.resolve_staff_profile(legacy, GRILL).instance.uid == uid, "Legacy explicit staff species")
	legacy.instance_id = b.instance_id
	legacy.staff_bonus = 1.3
	_check(not MiniGameHelper.resolve_staff_profile(legacy, MEAL).has_staff, "Empty site overrides stale staff hints")
	for key in [MEAL, b.instance_id]:
		var game = await _open_game(MEAL, key)
		_check(game._info_banner.visible == (key == MEAL), "Correct duty banner " + key)
		_check(game._staff_profile.has_staff == (key == MEAL), "Correct staff profile " + key)
		if key != MEAL:
			_check(game._staff_profile.patience_mult == 1.0 and game._staff_profile.speed_bonus == 0, "Empty branch has no inherited bonuses")
		_click(game._back_btn)
		await _frames()
		_check(not MiniGameBridge.is_in_minigame, "Leave branch")
	var panel := RecipeBookPanel.new()
	panel.setup(MEAL)
	add_child(panel)
	await _frames()
	_check("Lv.2" in panel._rep_shop_label.text, "Recipe header uses highest branch")
	var recipe := RecipeCatalog.get_recipe("meal_catnip_souffle")
	var research: Button
	for card in panel._recipes_vbox.get_children():
		var labels := []
		for label in card.find_children("*", "Label", true, false):
			labels.append(label.text)
		if recipe.name in labels:
			_check("✓ 店铺 Lv.2" in labels, "Recipe level requirement satisfied")
			research = card.find_children("*", "Button", true, false).front()
	if research and not research.disabled:
		panel._scroll.ensure_control_visible(research)
		await _frames()
		_click(research)
		await _frames()
	_check(RecipeManager.is_unlocked(recipe.id), "Research via visible button")
	panel.queue_free()
	await _frames()
	_reload()
	_check(RecipeManager.is_unlocked(recipe.id) and InventoryManager.get_count("catnip") == 0, "Research persisted with material cost")


func _bbq_orders(bones: int, fish: int, valid: int, surf: bool, timeout := false) -> void:
	_fresh()
	GameManager.unlocked_districts.append("dog_park")
	PackLoader.sync_unlocked_districts(GameManager.unlocked_districts)
	GameManager.register_building(BBQ, Vector2i(17, 20), 2)
	if surf:
		# 第一单经典大骨，第二单海陆双拼，第三单主打同样需要鲜鱼。
		EconomyManager.add_coins(1000)
		InventoryManager.add_item("bone_prime", 5)
		_check(RecipeManager.research_recipe("dog_surf_turf").ok and RecipeManager.set_featured_recipe(BBQ, "dog_surf_turf"), "Prepare two surf orders")
	InventoryManager.consume_item("bone_prime", InventoryManager.get_count("bone_prime") - bones)
	EconomyManager.spend_fish(EconomyManager.fish - fish)
	_check(SaveManager.save_game(), "Save BBQ stock")
	var start := EconomyManager.coins
	var game = await _open_game(BBQ, BBQ)
	var label := "BBQ bones=%d fish=%d" % [bones, fish]
	var earned := 0
	for i in mini(valid + 1, 3):
		_pointer(game._fan_btn, true)
		game._process(3.5)
		_pointer(game._fan_btn, false)
		_click(game._serve_btn)
		if i < valid:
			_check(game._total_coins > earned and game._bones_completed == i + 1, label + " served")
			earned = game._total_coins
		else:
			_click(game._serve_btn)
			_check(game._bones_completed == valid and game._total_coins == earned, label + " missing ingredient blocks repeated serve")
			_check("不足" in game._tip_label.text, label + " shortage hint")
	_check(InventoryManager.get_count("bone_prime") == bones and EconomyManager.fish == fish, label + " no early debit")
	if timeout:
		game._process(90.0)
	else:
		_click(game._back_btn)
	await _frames()
	_check(not MiniGameBridge.is_in_minigame and EconomyManager.coins == start + earned, label + " only completed orders paid")
	_reload()
	_check(EconomyManager.coins == start + earned and TimeWeatherManager.to_dict().daily_coins == earned, label + " persisted income")
	_check(InventoryManager.get_count("bone_prime") == bones - valid and EconomyManager.fish == fish - maxi(0, valid - 1), label + " exact debits")
	_check(QuestManager._stats.shop_games_completed == int(valid == 3), label + " only full shift advances quest")


func _branches() -> void:
	_fresh()
	EconomyManager.add_coins(2000)
	var a := GameManager.register_building(MEAL, Vector2i(17, 20))
	var b := GameManager.register_building(MEAL, Vector2i(25, 19))
	_check(a.instance_id == MEAL and b.instance_id == MEAL + "#2", "Stable initial IDs")
	var worker: ResidentInstance = ResidentManager.resident_instances.front()
	var uid := worker.uid
	_check(ResidentManager.assign_instance(a.instance_id, uid), "Staff A")
	_check(GameManager.upgrade_shop(a.instance_id), "Upgrade A")
	GameManager.activate_fever(a.instance_id, 60)
	_check(GameManager.move_building(MEAL, a.cell, Vector2i(14, 18)), "Move A")
	GameManager._process(5.0)
	_check(worker.exp == 2 and worker.stamina < 100, "One employee tick for two branches")
	_check(GameManager.get_shop_level(b.instance_id) == 1 and not GameManager.fever_timers.has(b.instance_id), "B stays level one without fever")
	_check(ResidentManager.get_assigned_instance(b.instance_id) == null, "B has no staff")
	var branch := _start(MEAL, b.instance_id)
	_check(branch.assigned_staff_ids.is_empty() and branch.staff_bonus == 1.0, "Unstaffed B launch context")
	MiniGameBridge.abort_launch()
	_check(SaveManager.save_game(), "Save A and B")
	_reload()
	_check(GameManager.get_placement(MEAL).cell == Vector2i(14, 18) and GameManager.get_shop_level(MEAL) == 2, "Moved A retained level")
	_check(ResidentManager.get_assigned_instance(MEAL).uid == uid and GameManager.fever_timers.has(MEAL), "A retained staff and fever")
	_check(GameManager.remove_building(MEAL, Vector2i(14, 18)), "Remove A")
	_check(ResidentManager.get_instance_by_uid(uid).assigned_building_id == "", "Demolition releases worker")
	_check(SaveManager.save_game(), "Persist removal")
	_reload()
	_check(GameManager.get_placement(MEAL).is_empty() and GameManager.get_placement(b.instance_id).cell == b.cell, "B not renumbered")
	for field in ["coins", "consume", "fever"]:
		_check(not GameManager.runtime_to_dict()[field].has(MEAL), "No stale A " + field)
	var c := GameManager.register_building(MEAL, Vector2i(14, 18))
	_check(c.instance_id == MEAL + "#3" and c.level == 1, "New branch cannot inherit demolished ID or ledger")
	_check(GameManager.upgrade_shop(b.instance_id), "Upgrade B alone")
	InventoryManager.add_item("catnip", 1)
	_check(RecipeManager.can_research("meal_catnip_souffle").ok, "Chain research recognizes B level")
	EventManager.trigger_event("vip_visit", MEAL)
	var ctx := _start(MEAL, b.instance_id)
	var before: int = TimeWeatherManager.to_dict().daily_building_coins.get(b.instance_id, 0)
	var result := MiniGameHelper.build_result(ctx, MEAL)
	result.completed = true
	result.full_clear = true
	result.coins_earned = 100
	result.stars = 2
	MiniGameBridge.finish_minigame(result)
	_reload()
	_check(TimeWeatherManager.to_dict().daily_building_coins[b.instance_id] == before + 300, "VIP and base credited to B on disk")
	_check(GameManager.remove_building(MEAL, b.cell), "Remove B")
	_check(SaveManager.save_game(), "Persist second removal")
	_reload()
	_check(GameManager.get_placement(b.instance_id).is_empty() and GameManager.get_placement(c.instance_id).level == 1, "Only replacement remains")


func _legacy() -> void:
	_fresh()
	GameManager.register_building(GARDEN, Vector2i(17, 20))
	GameManager.register_building(GARDEN, Vector2i(25, 19))
	_check(SaveManager.save_game(), "Create legacy fixture")
	var data := SaveManager.load_game()
	data.version = 2
	data.shop_levels[MEAL] = 3
	var inst: Dictionary = data.resident_life.instances.front()
	inst.assigned_building_id = MEAL
	data.resident_life.shop_assignments[MEAL] = inst.species_id
	data.shop_assignments[MEAL] = inst.species_id
	data.runtime.produce.pumpkin = 0.5
	_write(data)
	_reload()
	_check(not GameManager.shop_levels.has(MEAL), "Retired legacy level cannot restore a demolished shop")
	_check(ResidentManager.get_instance_by_uid(inst.uid).assigned_building_id.is_empty(), "Release orphaned legacy assignment")
	GameManager._apply_passive_income()
	var total := 0.0
	var fractions: Dictionary = GameManager.runtime_to_dict().produce
	for product in fractions:
		if str(product).ends_with("pumpkin"):
			total += fractions[product]
	var production := 2 * 1.5 / 12 * TimeWeatherManager.get_income_multiplier(GARDEN)
	_check(is_equal_approx(total, 0.5 + production), "Old shared remainder inherited only once")


func _producers() -> void:
	_fresh()
	var a := GameManager.register_building(GARDEN, Vector2i(17, 20))
	var b := GameManager.register_building(GARDEN, Vector2i(25, 19))
	_check(GameManager.harvest_producer(a.instance_id).ok and not GameManager.harvest_producer(a.instance_id).ok, "A cooldown")
	_check(GameManager.get_harvest_cooldown(b.instance_id) == 0, "B independent")
	_check(SaveManager.save_game(), "Save cooldown")
	_reload()
	_check(not GameManager.harvest_producer(a.instance_id).ok and GameManager.harvest_producer(b.instance_id).ok, "Restart cannot bypass cooldown")
	GameManager._process(5)
	_check(GameManager.remove_building(GARDEN, a.cell) and GameManager.get_harvest_cooldown(a.instance_id) == 0, "Clear removed cooldown")
	_check(GameManager.remove_building(GARDEN, b.cell) and GameManager.runtime_to_dict().produce.is_empty(), "Clear removed production fractions")
	var replacement := GameManager.register_building(GARDEN, a.cell)
	for item in ["catnip", "pumpkin"]:
		InventoryManager.add_item(item, 60)
	_check(not GameManager.harvest_producer(replacement.instance_id).ok and GameManager.get_harvest_cooldown(replacement.instance_id) == 0, "Full harvest has no cooldown")


func _inventory() -> void:
	_fresh()
	var initial: int = QuestManager._stats.total_fish_earned
	_check(EconomyManager.add_fish(47) == 47 and EconomyManager.add_fish(5) == 1 and EconomyManager.add_fish(5) == 0, "59/60 clamps actual fish")
	_check(EconomyManager.spend_fish(1) and EconomyManager.add_fish(5) == 1, "Refill one")
	_check(SaveManager.save_game(), "Save full inventory")
	_reload()
	_check(EconomyManager.fish == 60 and QuestManager._stats.total_fish_earned == initial + 49, "Only actual additions count across load")
	GameManager.register_building(MEAL, Vector2i(17, 20))
	GameManager.register_building(GRILL, Vector2i(18, 25), 3)
	EconomyManager.add_coins(500)
	InventoryManager.add_item("salmon", 2)
	_check(RecipeManager.research_recipe("grill_golden_salmon").ok and InventoryManager.get_count("salmon") == 1, "Unlock grilled salmon with one portion left")
	EconomyManager.spend_fish(EconomyManager.fish)
	for i in 11:
		GameManager._apply_passive_income()
	var ctx := _start(GRILL, GRILL)
	# 只剩黄金三文鱼可点。手动下单后让猫饭馆恰好走到自动扣料时刻。
	var game = load(GameManager.building_catalog[GRILL].minigame_scene_path).instantiate()
	add_child(game)
	game.start_with_context(ctx)
	game._salmon_btn.pressed.emit()
	GameManager._apply_passive_income()
	_check(InventoryManager.get_count("salmon") == 1, "Grill reserves last salmon against automatic cat meal")
	for side in 2:
		game._process(game._get_cook_time() + 0.01)
		game._stage.slot_clicked.emit(0)
	_check(game._served_count == 1, "Served one salmon")
	var coins := EconomyManager.coins
	game._back_btn.pressed.emit()
	_check(InventoryManager.get_count("salmon") == 0 and EconomyManager.coins > coins, "Hand order uses salmon once")
	InventoryManager.add_item("salmon", 1)
	GameManager._apply_passive_income()
	_check(InventoryManager.get_count("salmon") == 0, "Automatic use resumes from saved fraction")
	EconomyManager.add_fish(1)
	var fish := EconomyManager.fish
	_check(not InventoryManager.consume_batch({"fish_common": 1, "salmon": 10}) and EconomyManager.fish == fish, "Failed batch atomic")


func _reservations() -> void:
	_fresh()
	EconomyManager.add_coins(1000)
	GameManager.unlocked_districts.append("dog_park")
	PackLoader.sync_unlocked_districts(GameManager.unlocked_districts)
	GameManager.register_building("shop_dog_bbq", Vector2i(17, 20), 2)
	GameManager.register_building("shop_grooming", Vector2i(27, 20))
	_start("shop_dog_bbq", "shop_dog_bbq")
	_check(not MiniGameBridge.is_material_reserved("fish_common"), "Locked dish does not pause unrelated shops")
	MiniGameBridge.abort_launch()
	InventoryManager.add_item("bone_prime", 2)
	_check(RecipeManager.research_recipe("dog_surf_turf").ok, "Research surf and turf")
	_start("shop_dog_bbq", "shop_dog_bbq")
	_check(MiniGameBridge.is_material_reserved("fish_common") and MiniGameBridge.is_material_reserved("bone_prime"), "Reserve both surf and turf ingredients")
	MiniGameBridge.abort_launch()
	_check(RecipeManager.research_recipe("groom_catnip_spa").ok, "Research catnip bath")
	InventoryManager.add_item("catnip", 1)
	_start("shop_grooming", "shop_grooming")
	_check(MiniGameBridge.is_material_reserved("catnip"), "Catnip bath reserves catnip")
	MiniGameBridge.abort_launch()
	_check(not MiniGameBridge.is_material_reserved("catnip"), "Abort releases reservation")
	for x in [14, 22]:
		GameManager.register_building("shop_catnip_cafe", Vector2i(x, 19))
	for i in 12:
		GameManager._apply_passive_income()
	_check(InventoryManager.get_count("catnip") == 0, "Two cafes consume the last portion once")
	_check(GameManager.building_shortages.has("shop_catnip_cafe#2") and not GameManager.building_shortages.has("shop_catnip_cafe"), "Only losing branch reports shortage")


func _offline() -> void:
	_fresh()
	GameManager.register_building(MEAL, Vector2i(14, 18), 2)
	_check(SynergyManager.get_multiplier_for(MEAL, Vector2i(14, 18)) == 1.0, "Offline fixture without adjacency")
	GameManager.register_building("producer_pier", Vector2i(15, 31))
	for elapsed in [-60, 0, 59, 60, 28800, 36000]:
		var calc := GameManager.calculate_offline_earnings(elapsed)
		var minutes := 0.0 if elapsed < 60 else minf(elapsed, 28800) / 60.0
		_check(calc.coins == roundi(12 * 1.25 * minutes * 0.10) and calc.fish == roundi(2 * minutes * 0.10), "Offline payout %d" % elapsed)
		_check(calc.was_capped == (elapsed > 28800) and calc.capped_sec == clampi(elapsed, 0, 28800), "Offline cap %d" % elapsed)
	_check(SaveManager.save_game(), "Create offline fixture")
	var disk := SaveManager.load_game()
	# 实际主城读档会补齐初始店铺，按场景中的完整布局复核到账。
	disk.last_saved_unix = int(Time.get_unix_time_from_system()) - 36000
	_write(disk)
	SaveManager.reset_all_state()
	var town := TOWN.instantiate()
	add_child(town)
	var award: Dictionary = SaveManager.story.offline
	var calc := GameManager.calculate_offline_earnings(28800)
	_check(award.fish == 48 and award.overflow == calc.fish - 48 and EconomyManager.fish == 60, "Offline fish conserved")
	_check(award.coins == calc.coins and EconomyManager.coins == disk.coins + calc.coins, "Offline coins conserved")
	_check(TimeWeatherManager.to_dict().daily_fish == 48 and QuestManager._stats.total_fish_earned == 48, "Only banked fish in ledger and tasks")
	var balance := EconomyManager.coins
	town.queue_free()
	await get_tree().process_frame
	SaveManager.reset_all_state()
	town = TOWN.instantiate()
	add_child(town)
	_check(EconomyManager.coins == balance and EconomyManager.fish == 60, "No duplicate offline collection")
	town.queue_free()
	await get_tree().process_frame
	disk = SaveManager.load_game()
	disk.last_saved_unix = int(Time.get_unix_time_from_system()) + 3600
	_write(disk)
	_reload()
	_check(SaveManager.save_game() and SaveManager.load_game().last_saved_unix >= disk.last_saved_unix, "Rollback cannot reopen an already paid hour")


func _write(data: Dictionary) -> void:
	var file := FileAccess.open(SaveManager.slot_file(SaveManager.SAVE_PATH), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _onsen() -> void:
	_fresh()
	GameManager.unlocked_districts.append("capybara_onsen")
	PackLoader.sync_unlocked_districts(GameManager.unlocked_districts)
	GameManager.register_building(SPA, Vector2i(17, 20), 2)
	EconomyManager.add_coins(2000)
	for recipe in ["spring_yuzu", "spring_herbs", "spring_autumn"]:
		if not RecipeManager.is_unlocked(recipe):
			_check(RecipeManager.research_recipe(recipe).ok, "Research " + recipe)
		_check(RecipeManager.set_featured_recipe(SPA, recipe), "Feature " + recipe)
		_reload()
		for full in [false, true]:
			var ctx := _start(SPA, SPA)
			var game = load(GameManager.building_catalog[SPA].minigame_scene_path).instantiate()
			add_child(game)
			game.start_with_context(ctx)
			var coins := EconomyManager.coins
			game._warm_btn.pressed.emit()
			if full:
				game._yuzu_btn.pressed.emit()
				game._process(2.5)
				for i in 3:
					game._stage.capybara_tapped.emit(i)
				_check(game._care_done == 3, "Three care actions")
				game._process(90)
			else:
				game._back_btn.pressed.emit()
			var premium := int(RecipeCatalog.get_recipe(recipe).price) - 60 if full else 0
			var expected := (121 if full else 36) + premium
			var earned := EconomyManager.coins - coins
			_check(earned == expected and SaveManager.load_game().coins == coins + expected, "%s full=%s earned %d expected %d" % [recipe, full, earned, expected])
			await get_tree().process_frame
