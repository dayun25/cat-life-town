extends Node

const Cart := preload("res://core/harbor_cart.gd")
var cart := Cart.new()
var checks := 0
var failures := 0
var receipts := []
var changes := 0
var nested := []


func _ready() -> void:
	var project: String = ProjectSettings.get_setting("application/config/name")
	if not project.begins_with("CatLifeSaveTest_") or OS.get_user_data_dir().get_file() != project or ProjectSettings.get_setting("application/config/use_custom_user_dir", false):
		push_error("Refusing to run outside an isolated CatLifeSaveTest_ copy")
		get_tree().quit(2)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--cold":
		_restore(args[1])
		if failures == 0:
			print("CART_COLD_OK ", args[1], " ", checks)
	else:
		_run()
		if failures == 0:
			print("HARBOR_CART_REGRESSION_OK ", checks, " checks")
	get_tree().quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _cold(stage: String) -> void:
	var output := []
	var status := OS.execute(OS.get_executable_path(), [
		"--headless", "--language", "en", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path("user://cart-" + stage + ".log"),
		scene_file_path, "--", "--cold", stage,
	], output, true, false)
	var log := "\n".join(output)
	print(log)
	_check(status == 0 and "CART_COLD_OK " + stage in log, "cold " + stage)


func _restore(stage: String) -> void:
	if stage == "damaged":
		_load(2)
		_check(SaveManager.load_status == "recovered" and not SaveManager.write_blocked, "backup after temp recovery")
		_state(2, 1, [], 0)
		_balance(300, 10, 12, 6, 6)
		return
	if stage == "pending":
		for slot in [2, 3]:
			SaveManager.select_slot(slot)
			_check(not SaveManager.has_save() and SaveManager.load_game().is_empty() and SaveManager.load_status == "none", "ignore pending %d" % slot)
			_check(FileAccess.file_exists(SaveManager.slot_file(SaveManager.TRANSACTION_PATH)), "pending fixture %d" % slot)
			_check(SaveManager.reset_save(), "clear %d" % slot)
			_check(not FileAccess.file_exists(SaveManager.slot_file(SaveManager.TRANSACTION_PATH)), "pending cleared %d" % slot)
		_load(1)
		_state(1, 8, ["B", "C"], 0)
		return
	if stage == "empty":
		_check(SaveManager.load_game().is_empty() and SaveManager.load_status == "none", "no rejected first save")
		return
	if stage == "temp":
		_load(2)
		_check(SaveManager.load_status == "recovered" and not SaveManager.story.has("harbor_cart"), "prior temp")
		_balance(300, 10, 12, 6, 6)
		return
	if stage == "backup":
		_load(3)
		_check(SaveManager.load_status == "recovered" and not SaveManager.story.has("harbor_cart"), "prior backup")
		_balance(300, 10, 2, 6, 6)
		return
	_load(1)
	if stage == "five":
		_balance(529, 20, 9, 4, 5)
		_state(1, 5, ["B"], 5)
		_check(cart.quote("C", 5, 1).bonus, "sixth still available")
		return
	_balance(1048, 46, 0, 0, 2)
	_state(1, 8, ["B", "C"], 0)
	_load(3)
	_balance(338, 11, 0, 6, 6)
	_state(3, 1, ["A"], 1)
	_load(2)
	_balance(345, 12, 11, 6, 5)
	_state(2, 1, ["C"], 1)


func _load(slot: int) -> void:
	SaveManager.select_slot(slot)
	SaveManager.reset_all_state()
	_check(SaveManager.apply_loaded_data(SaveManager.load_game()), "load slot %d" % slot)


func _state(slot: int, day: int, served: Array, stamps: int) -> void:
	_check(cart.snapshot() == {"slot": slot, "day": day, "served": served, "stamps": stamps, "stamp_goal": 6}, "state " + str(cart.snapshot()))


func _balance(coins: int, fame: int, fish: int, pumpkin: int, yolk: int) -> void:
	_check(EconomyManager.coins == coins and EconomyManager.fame == fame, "coins and fame")
	_check(EconomyManager.fish == fish and InventoryManager.stock.fish_common == fish, "fish mirror")
	_check(InventoryManager.get_count("pumpkin") == pumpkin and InventoryManager.get_count("egg_yolk") == yolk, "other stock")


func _memory() -> Array:
	return [EconomyManager.coins, EconomyManager.fish, EconomyManager.fame, InventoryManager.to_dict(),
		QuestManager.to_dict(), SaveManager.story.duplicate(true), SaveManager.last_saved_unix, receipts.size(), changes]


func _reject(id: String, day: int, slot: int, disk := false) -> void:
	var before := _memory()
	var preview := cart.quote(id, day, slot)
	var result := cart.deliver(id, day, slot)
	_check(preview.ok == disk and not result.ok and not result.reason.is_empty(), "reject " + id)
	_check(result.coins == 0 and result.fame == 0 and not result.bonus and before == _memory(), "no side effects " + id)


func _serve(id: String, coins: int, fame: int, bonus := false) -> void:
	var day := TimeWeatherManager.day_number
	var slot := SaveManager.slot
	var before := _memory()
	var preview := cart.quote(id, day, slot)
	_check(before == _memory() and preview == {"ok": true, "reason": "", "coins": coins, "fame": fame, "bonus": bonus}, "preview " + id)
	_check(cart.deliver(id, day, slot) == preview, "deliver " + id)
	_check(receipts.size() == before[7] + 1 and receipts.back() == [coins, "harbor_cart"], "income " + id)
	_check(changes == before[8] + 2, "inventory and resources " + id)
	var quests := QuestManager.to_dict()
	_check(quests.stats == before[4].stats and quests.daily_orders == before[4].daily_orders, "no business or night-market credit")


func _first_failure(slot: int, stage: String) -> void:
	var path := SaveManager.slot_file(SaveManager.SAVE_PATH)
	_check(DirAccess.make_dir_absolute(path) == OK, "block first rename")
	_reject("A", 1, slot, true)
	_check("主存档替换失败" in SaveManager.last_error, "candidate written before rejection")
	_check(DirAccess.remove_absolute(path) == OK, "unblock rename")
	_cold(stage)


func _sixth_failure() -> void:
	var main := FileAccess.get_file_as_bytes(SaveManager.SAVE_PATH)
	var backup := FileAccess.get_file_as_bytes(SaveManager.BACKUP_PATH)
	var path := SaveManager.BACKUP_TEMP_PATH
	_check(DirAccess.make_dir_absolute(path) == OK, "block backup write")
	_reject("C", 5, 1, true)
	_check(DirAccess.remove_absolute(path) == OK, "unblock backup")
	_check(main == FileAccess.get_file_as_bytes(SaveManager.SAVE_PATH) and backup == FileAccess.get_file_as_bytes(SaveManager.BACKUP_PATH), "prior files unchanged")
	_cold("five")
	_load(1)


func _run() -> void:
	SaveManager.reset_all_state()
	EconomyManager.coins_received.connect(func(amount, source): receipts.append([amount, source]))
	EconomyManager.resources_changed.connect(func(_coins, _fish, _fame): changes += 1)
	InventoryManager.inventory_changed.connect(func(): changes += 1)
	var menu := cart.catalog()
	menu[0].costs.fish_common = 0
	menu.clear()
	_check(cart.catalog()[0].costs.fish_common == 2, "isolated menu")
	_reject("X", 1, 1)
	_reject("A", 2, 1)
	_reject("A", 1, 2)
	SaveManager.write_blocked = true
	_reject("A", 1, 1)
	SaveManager.write_blocked = false
	AudioManager.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_reject("A", 1, 1)
	AudioManager.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	get_tree().paused = true
	_reject("A", 1, 1)
	get_tree().paused = false
	MiniGameBridge.current = MiniGameContext.new()
	MiniGameBridge.current.building_id = "shop_grilled_fish"
	_reject("A", 1, 1)
	MiniGameBridge.current = null
	_check(not SaveManager.has_save() and SaveManager.story.is_empty(), "read-only preview")
	_first_failure(1, "empty")
	InventoryManager.add_item("fish_common", 4)
	InventoryManager.add_item("pumpkin", 2)
	InventoryManager.inventory_changed.connect(func(): nested.append(Cart.new().deliver("B", 1, 1)), CONNECT_ONE_SHOT)
	EconomyManager.coins_received.connect(func(_a, _s): nested.append(Cart.new().deliver("C", 1, 1)), CONNECT_ONE_SHOT)
	_serve("A", 38, 1)
	_check(nested.size() == 2 and not nested[0].ok and not nested[1].ok, "cross-instance reentry")
	cart.snapshot().served.clear()
	_reject("A", 1, 1)
	_serve("B", 54, 3)
	_reject("C", 1, 1)
	TimeWeatherManager.advance_time(3 * TimeWeatherManager.DAY_DURATION_SEC)
	_state(1, 4, [], 2)
	_reject("A", 1, 1)
	_serve("A", 38, 1)
	TimeWeatherManager.day_number = 2
	_reject("C", 2, 1)
	TimeWeatherManager.day_number = 4
	_reject("A", 4, 1)
	_serve("C", 45, 2)
	TimeWeatherManager.day_number = 5
	_serve("B", 54, 3)
	_sixth_failure()
	_serve("C", 145, 8, true)
	_state(1, 5, ["B", "C"], 0)
	TimeWeatherManager.day_number = 6
	_serve("A", 38, 1)
	_serve("B", 54, 3)
	TimeWeatherManager.day_number = 7
	_serve("A", 38, 1)
	_serve("C", 45, 2)
	TimeWeatherManager.day_number = 8
	_serve("B", 54, 3)
	_serve("C", 145, 8, true)
	_balance(1048, 46, 0, 0, 2)

	SaveManager.select_slot(2)
	SaveManager.reset_all_state()
	_check(SaveManager.save_game(), "legacy save without cart")
	var temp := SaveManager.slot_file(SaveManager.TEMP_PATH)
	_check(DirAccess.rename_absolute(SaveManager.slot_file(SaveManager.SAVE_PATH), temp) == OK, "first interrupted save")
	var prior := FileAccess.get_file_as_bytes(temp)
	_first_failure(2, "temp")
	_check(prior == FileAccess.get_file_as_bytes(temp), "preserve legal temp")
	_load(2)
	_check(SaveManager.load_status == "recovered", "restore only temp before delivery")
	_serve("C", 45, 2)
	_check(not FileAccess.file_exists(temp) and FileAccess.get_file_as_bytes(SaveManager.slot_file(SaveManager.BACKUP_PATH)) == prior, "promote old temp to backup")
	SaveManager.select_slot(3)
	SaveManager.reset_all_state()
	InventoryManager.consume_item("fish_common", 10)
	_check(SaveManager.save_game(), "save last portion")
	var backup := SaveManager.slot_file(SaveManager.BACKUP_PATH)
	_check(DirAccess.rename_absolute(SaveManager.slot_file(SaveManager.SAVE_PATH), backup) == OK, "only backup remains")
	_load(3)
	prior = FileAccess.get_file_as_bytes(backup)
	_first_failure(3, "backup")
	_check(prior == FileAccess.get_file_as_bytes(backup), "preserve legal backup")
	_serve("A", 38, 1)
	_reject("B", 1, 3)
	_cold("all")
	var damaged := FileAccess.open(SaveManager.slot_file(SaveManager.SAVE_PATH, 2), FileAccess.WRITE)
	_check(damaged != null and damaged.store_string("{broken"), "damage new slot 2 main")
	damaged.close()
	_cold("damaged")
	for slot in [2, 3]:
		SaveManager.select_slot(slot)
		_check(SaveManager.reset_save(), "prepare pending-only slot")
		var pending := SaveManager.slot_file(SaveManager.TEMP_PATH) + ".pending"
		_check(DirAccess.copy_absolute(SaveManager.SAVE_PATH, pending) == OK, "interrupt before commit %d" % slot)
	_cold("pending")
	for slot in [2, 3]:
		_check(not FileAccess.file_exists(SaveManager.slot_file(SaveManager.TRANSACTION_PATH, slot)), "cleared across processes %d" % slot)
