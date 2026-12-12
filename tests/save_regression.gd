extends Node

const MAIN := SaveManager.SAVE_PATH
const BACKUP := SaveManager.BACKUP_PATH
const TEMP := SaveManager.TEMP_PATH
const STAGED := SaveManager.BACKUP_TEMP_PATH
const SHOP := "shop_grilled_fish"
var failures := 0
var checks := 0


class ShortWrite extends "res://core/save_manager.gd":
	var fail_path := ""

	func _write_file(path: String, content: String) -> bool:
		# 模拟磁盘满导致的静默短写。即使底层返回成功，读回校验也必须失败。
		if path == fail_path:
			return super(path, content.left(content.length() / 2))
		return super(path, content)


func _ready() -> void:
	var name_setting: String = ProjectSettings.get_setting("application/config/name")
	if not name_setting.begins_with("CatLifeSaveTest_") or OS.get_user_data_dir().get_file() != name_setting:
		push_error("Refusing to run outside an isolated save test copy")
		get_tree().quit(2)
		return
	AudioManager.set_bgm_enabled(false)
	AudioManager.set_sfx_enabled(false)
	_run()
	await get_tree().create_timer(0.15).timeout
	if failures == 0:
		print("SAVE_REGRESSION_OK ", checks, " checks")
	get_tree().quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _put(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null and file.store_string(content), "write fixture " + path)
	file.close()


func _run() -> void:
	_check(not SaveManager.has_save(), "fresh directory")
	_check(SaveManager.load_game().is_empty() and SaveManager.load_status == "none", "fresh load")
	GameManager.register_building(SHOP, Vector2i(15, 19), 2)
	_check(SaveManager.save_game(), "fresh save " + SaveManager.last_error)
	var first := FileAccess.get_file_as_string(MAIN)
	_check(SaveManager.save_game(), "second save")
	_check(FileAccess.get_file_as_string(BACKUP) == first, "backup byte identity")
	_check(SaveManager.reset_save(), "clear")

	_test_damage(first)
	_test_legacy_and_catalog(first)
	_test_interruption(first)
	_test_io_failure(first)
	_test_migration(first)
	_test_clock()
	_test_settlement()
	_check(SaveManager.reset_save(), "final reset")


func _test_damage(first: String) -> void:
	var broken := ["", "{", "[]", "{}", '{"version":2,"coins":30,"buildings":"broken"}']
	for path in ["coins", "buildings.0.x", "shop_levels." + SHOP, "resident_life.instances.0.level",
			"inventory.stock.fish_common", "quests.stats.shop_games_completed", "quests.daily_orders.0.claimed",
			"recipes.shop_reputation_points." + SHOP, "events.active_event", "time_weather.day_number",
			"runtime.tick", "runtime.fever", "story"]:
		var payload: Dictionary = JSON.parse_string(first)
		var keys := str(path).split(".")
		var obj: Variant = payload
		for i in range(keys.size() - 1):
			obj = obj[int(keys[i])] if obj is Array else obj[keys[i]]
		obj[keys[-1]] = "wrong"
		broken.append(JSON.stringify(payload))
	for bad in broken:
		_put(MAIN, bad)
		_check(not SaveManager.save_game(), "pre-load autosave protected")
		_check(SaveManager.load_game().is_empty() and SaveManager.load_status == "corrupt", "detect corruption")
		_check(SaveManager.write_blocked and not SaveManager.last_error.is_empty(), "recovery hint")
		_check(not SaveManager.save_game() and FileAccess.get_file_as_string(MAIN) == bad, "keep original")
		_check(SaveManager.reset_save() and not SaveManager.has_save(), "explicit reset")
	_put(MAIN, "{")
	_put(BACKUP, "[]")
	_put(TEMP, first)
	_put(STAGED, first)
	_check(SaveManager.load_game().is_empty() and not SaveManager.save_game(), "two corrupt files")
	_check(FileAccess.get_file_as_string(BACKUP) == "[]" and FileAccess.get_file_as_string(MAIN) == "{", "keep both")
	_check(SaveManager.reset_save() and not SaveManager.has_save() and not FileAccess.file_exists(STAGED), "remove all slots")
	_put(BACKUP, first)
	var future := '{"version":999}'
	_put(MAIN, future)
	_check(SaveManager.load_game().is_empty() and SaveManager.load_status == "incompatible", "no downgrade")
	_check(not SaveManager.save_game() and FileAccess.get_file_as_string(MAIN) == future, "keep future")
	_check(SaveManager.reset_save() and not SaveManager.write_blocked, "unlock after reset")
	for slot in [BACKUP, TEMP, STAGED]:
		_put(MAIN, first)
		_put(slot, future)
		_check(SaveManager.load_game().is_empty() and not SaveManager.save_game(), "protect future " + slot)
		_check(FileAccess.get_file_as_string(slot) == future and SaveManager.reset_save(), "explicit reset future slot")


func _test_legacy_and_catalog(first: String) -> void:
	var data: Dictionary = JSON.parse_string(first)
	var sid: String = data.residents[0]
	var legacy := {
		"version": 1, "coins": 390, "fish": 9, "inventory": {"fish_common": 9},
		"residents": [sid, sid], "shop_assignments": {SHOP: sid},
		"buildings": [{"building_id": SHOP, "x": 15, "y": 19}], "shop_levels": {SHOP: 3},
	}
	_put(MAIN, JSON.stringify(legacy))
	_check(SaveManager.apply_loaded_data(SaveManager.load_game()), "v1 load")
	_check(GameManager.get_shop_level(SHOP) == 3 and EconomyManager.fish == 9, "v1 level and flat stock")
	var residents := ResidentManager.resident_instances
	_check(residents.size() == 2 and residents[0].uid != residents[1].uid, "v1 independent residents")
	_check(ResidentManager.get_assigned_instance(SHOP).species_id == sid, "v1 assignment")
	data.resident_life.instances[0].species_id = "missing_species_from_pack"
	var missing := JSON.stringify(data)
	_put(MAIN, missing)
	_check(not SaveManager.apply_loaded_data(SaveManager.load_game()), "reject incomplete resident restore")
	_check(EconomyManager.coins == 390 and not SaveManager.save_game(), "blocked before mutating economy")
	_check(FileAccess.get_file_as_string(MAIN) == missing and SaveManager.reset_save(), "keep missing resource save")


func _test_interruption(first: String) -> void:
	_put(TEMP, first)
	var recovered := SaveManager.load_game()
	_check(not recovered.is_empty() and SaveManager.load_status == "recovered", "first save interrupted")
	_check(SaveManager.apply_loaded_data(recovered) and SaveManager.save_game(), "recover temp")
	var old := FileAccess.get_file_as_string(MAIN)
	var changed: Dictionary = JSON.parse_string(old)
	changed.coins += 100
	var newer := JSON.stringify(changed)
	_put(TEMP, newer)
	_check(SaveManager.load_game().coins != changed.coins, "interruption after temp")
	_put(BACKUP, old)
	_check(SaveManager.load_game().coins != changed.coins, "interruption before replacement")
	_put(MAIN, newer)
	_check(SaveManager.load_game().coins == changed.coins, "interruption after replacement")
	_put(MAIN, "{")
	var rollback := SaveManager.load_game()
	_check(SaveManager.load_status == "recovered" and SaveManager.apply_loaded_data(rollback), "rollback")
	_check(SaveManager.save_game() and not SaveManager.recovery_message.is_empty(), "rollback notice survives save")
	_check(FileAccess.get_file_as_string(BACKUP) == old, "bad main never backed up")
	_check(DirAccess.remove_absolute(MAIN) == OK and not SaveManager.load_game().is_empty(), "backup alone")
	_check(SaveManager.reset_save(), "clear after interruption")


func _test_io_failure(first: String) -> void:
	var writer := ShortWrite.new()
	writer.fail_path = TEMP
	_check(not writer.save_game() and not writer.has_save(), "first short write")
	writer.fail_path = ""
	_check(writer.save_game(), "retry first save")
	_put(MAIN, first)
	_put(BACKUP, first)
	for path in [TEMP, STAGED]:
		writer.fail_path = path
		_check(not writer.save_game() and not writer.write_blocked, "short write " + path)
		_check(FileAccess.get_file_as_string(MAIN) == first and FileAccess.get_file_as_string(BACKUP) == first, "unchanged after short write")
	writer.free()
	if OS.get_name() == "Windows":
		_put(TEMP, first)
		_check(FileAccess.set_read_only_attribute(TEMP, true) == OK, "set read-only")
		_check(not SaveManager.save_game() and not SaveManager.write_blocked, "read-only retryable")
		_check(FileAccess.get_file_as_string(MAIN) == first, "read-only main unchanged")
		_check(FileAccess.set_read_only_attribute(TEMP, false) == OK, "restore write access")
		_check(FileAccess.set_read_only_attribute(MAIN, true) == OK, "set read-only main")
		_check(not SaveManager.save_game() and not SaveManager.write_blocked, "failed replacement retryable")
		_check(FileAccess.get_file_as_string(MAIN) == first, "failed replacement keeps main")
		_check(FileAccess.set_read_only_attribute(MAIN, false) == OK, "restore main access")
	_check(SaveManager.save_game(), "retry after IO fault")
	_check(SaveManager.reset_save(), "clear after IO fault")


func _test_migration(first: String) -> void:
	var legacy: Dictionary = JSON.parse_string(first)
	legacy.version = 2
	legacy.erase("runtime")
	legacy.erase("story")
	legacy.extension = {"legacy_flag": true}
	legacy.buildings[0].erase("instance_id")
	legacy.buildings.append({"building_id": SHOP, "x": 20, "y": 22})
	legacy.shop_levels["producer_garden"] = 1
	legacy.events.active_event = {"id": "vip_visit", "target_shop_id": SHOP, "remaining_sec": 23.5}
	legacy.quests.daily_chest_claimed = true
	legacy.quests.daily_orders[0].claimed = true
	var resident: Dictionary = legacy.resident_life.instances[0]
	resident.assigned_building_id = SHOP
	legacy.resident_life.shop_assignments[SHOP] = resident.species_id
	legacy.shop_assignments[SHOP] = resident.species_id
	var original := JSON.stringify(legacy)
	_put(MAIN, original)
	for i in 2:
		var data := SaveManager.load_game()
		_check(SaveManager.apply_loaded_data(data), "apply migrated save")
		_check(data.buildings[0].instance_id == SHOP and data.buildings[1].instance_id == SHOP + "#2", "stable IDs")
		_check(data.buildings[1].x == 20 and data.buildings[1].y == 22, "keep location")
		_check(GameManager.get_shop_level(SHOP + "#2") == 2, "branch inherits level")
		_check(EventManager.get_active_event().remaining_sec == 23.5, "VIP remains active")
		_check(QuestManager.daily_chest_claimed and QuestManager.daily_orders[0].claimed, "claimed progress")
		_check(ResidentManager.get_assigned_instance(SHOP).uid == resident.uid, "assigned UID")
		var fame := EconomyManager.fame
		GameManager.reward_first_build(SHOP)
		GameManager.reward_first_build("producer_garden")
		_check(EconomyManager.fame == fame, "legacy first build already awarded")
		GameManager.placed_buildings.clear()
		QuestManager.set_loading_state(true)
		for building in data.buildings:
			GameManager.register_building(building.building_id, Vector2i(building.x, building.y), building.level, building.instance_id)
		QuestManager.set_loading_state(false)
		if i == 0:
			SaveManager.story = {"ftue": true, "badges": ["first"]}
		else:
			_check(SaveManager.story.ftue and data.extension.legacy_flag, "story and extra field survive")
		_check(SaveManager.save_game(), "resave migration")
		if i == 0:
			_check(FileAccess.get_file_as_string(BACKUP) == original, "original v2 retained")


func _test_clock() -> void:
	var data := SaveManager.load_game()
	data.runtime = {
		"tick": 3.75, "coins": {SHOP: 0.125}, "produce": {"pumpkin": 0.25},
		"consume": {SHOP: 0.75}, "fever": {SHOP: 60.0, "long": 50000.0},
		"cooldowns": {"producer_garden": 15.0},
	}
	for seconds in [-30, 1, 15, 20, 65, 40000]:
		data.last_saved_unix = int(Time.get_unix_time_from_system()) - seconds
		_check(SaveManager.apply_loaded_data(data), "apply clock")
		var state := GameManager.runtime_to_dict()
		var elapsed := maxi(0, seconds)
		_check(absf(state.fever.get(SHOP, 0.0) - maxf(0.0, 60.0 - elapsed)) <= 1.0, "fever elapsed")
		_check(absf(state.fever.long - (50000.0 - elapsed)) <= 1.0, "elapsed independent of income cap")
		_check(absf(state.cooldowns.get("producer_garden", 0.0) - maxf(0.0, 15.0 - elapsed)) <= 1.0, "cooldown elapsed")
		_check(state.tick == 3.75 and state.produce.pumpkin == 0.25 and state.consume[SHOP] == 0.75 and state.coins[SHOP] == 0.125, "fractions unchanged")
	_check(SaveManager.save_game() and SaveManager.load_game().runtime.tick == 3.75, "persist clock")


func _test_settlement() -> void:
	var settled: Array[bool] = []
	MiniGameBridge.minigame_requested.connect(func(_ctx): pass)
	MiniGameBridge.shift_settled.connect(func(_result, saved): settled.append(saved))
	for force_failure in [true, false]:
		var before := FileAccess.get_file_as_string(MAIN)
		var fish := EconomyManager.fish
		var coins := EconomyManager.coins
		var count := int(QuestManager.to_dict().stats.shop_games_completed)
		var reputation := RecipeManager.get_shop_reputation_points(SHOP)
		if force_failure:
			_check(DirAccess.make_dir_absolute(TEMP) == OK, "simulate unwritable temp")
		var context := MiniGameContext.new()
		context.building_id = SHOP
		MiniGameBridge.launch_minigame(context)
		var result := MiniGameResult.new()
		result.building_id = SHOP
		result.shift_id = context.shift_id
		result.completed = true
		result.full_clear = true
		result.fish_used = 1
		result.coins_earned = 36
		result.stars = 3
		result.fever_duration_sec = 60
		MiniGameBridge.finish_minigame(result)
		MiniGameBridge.finish_minigame(result)
		_check(not settled.is_empty() and settled.back() == (not force_failure), "settlement result")
		if force_failure:
			_check(not SaveManager.last_error.is_empty() and not SaveManager.write_blocked, "retryable error")
			_check(FileAccess.get_file_as_string(MAIN) == before, "failed write keeps previous state")
			_check(DirAccess.remove_absolute(TEMP) == OK, "restore temp")
			_check(SaveManager.save_game() and SaveManager.last_error.is_empty(), "retry saving")
		var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAIN))
		_check(FileAccess.get_file_as_string(BACKUP) == before, "no intermediate settlement save")
		_check(disk.coins == EconomyManager.coins and disk.coins > coins and disk.fish == fish - 1, "exactly one reward and cost")
		_check(disk.inventory.stock.fish_common == disk.fish and disk.fame == EconomyManager.fame, "consistent resources")
		_check(disk.quests.stats.shop_games_completed == count + 1, "quest same snapshot")
		_check(disk.recipes.shop_reputation_points[SHOP] == RecipeManager.get_shop_reputation_points(SHOP) and disk.recipes.shop_reputation_points[SHOP] > reputation, "reputation same snapshot")
		_check(disk.events.active_event.is_empty() and disk.runtime.fever[SHOP] == 60, "VIP and fever same snapshot")
		_check(SaveManager.apply_loaded_data(SaveManager.load_game()) and EconomyManager.coins == disk.coins, "cold restore")
	_check(settled.size() == 2, "no duplicate callback")
