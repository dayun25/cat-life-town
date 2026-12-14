extends Node

const Events := preload("res://core/town_happenings.gd")
var events := Events.new()
var checks := 0
var failures := 0
var signals_seen := 0
var receipts := []


func _ready() -> void:
	var project: String = ProjectSettings.get_setting("application/config/name")
	if not project.begins_with("CatLifeSaveTest_") or OS.get_user_data_dir().get_file() != project \
			or ProjectSettings.get_setting("application/config/use_custom_user_dir", false):
		push_error("Refusing to run outside an isolated CatLifeSaveTest_ copy")
		get_tree().quit(2)
		return
	EconomyManager.coins_received.connect(func(amount, source): receipts.append([amount, source]))
	EconomyManager.resources_changed.connect(func(_c, _f, _r): signals_seen += 1)
	InventoryManager.inventory_changed.connect(func(): signals_seen += 1)
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--cold":
		_restore(args[1])
		if failures == 0:
			print("HAPPENINGS_COLD_OK ", args[1], " ", checks)
	else:
		_run()
		if failures == 0:
			print("TOWN_HAPPENINGS_REGRESSION_OK ", checks, " checks")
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
		"--log-file", ProjectSettings.globalize_path("user://happenings-" + stage + ".log"),
		scene_file_path, "--", "--cold", stage,
	], output, true, false)
	var log := "\n".join(output)
	print(log)
	_check(status == 0 and "HAPPENINGS_COLD_OK " + stage in log, "cold " + stage)


func _load(slot: int) -> void:
	SaveManager.select_slot(slot)
	SaveManager.reset_all_state()
	_check(SaveManager.apply_loaded_data(SaveManager.load_game()), "load slot %d" % slot)


func _balances() -> Array:
	return [EconomyManager.coins, EconomyManager.fame, EconomyManager.fish, InventoryManager.stock.pumpkin]


func _memory() -> Array:
	return [_balances(), InventoryManager.stock.duplicate(), SaveManager.story.duplicate(true),
		QuestManager.to_dict(), SaveManager.last_saved_unix, receipts.size(), signals_seen]


func _reject(s: Dictionary, option := "A", disk := false) -> void:
	var before := _memory()
	var preview := events.quote(s.id, option, s.day, s.slot)
	var result := events.resolve(s.id, option, s.day, s.slot)
	_check(preview.ok == disk and (disk or not preview.reason.is_empty()), "preview blocked " + str(s))
	_check(not result.ok and not result.reason.is_empty() and result.items.is_empty() and result.coins == 0 and result.fame == 0, "zero rejection")
	_check(before == _memory(), "no side effects " + str(s))


func _take(option: String, coins: int, fame: int, items := {}) -> void:
	var s := events.snapshot()
	var before := _memory()
	var offer := events.quote(s.id, option, s.day, s.slot)
	_check(before == _memory() and offer == {"ok": true, "reason": "", "coins": coins, "fame": fame, "items": items}, "offer " + str(offer))
	_check(events.resolve(s.id, option, s.day, s.slot) == offer, "settle " + str(s))
	var after := Events.new().snapshot()
	_check(after.done and after.choice == option and after.id == s.id, "one choice")
	_check(_balances() == [before[0][0] + coins, before[0][1] + fame,
		before[0][2] + items.get("fish_common", 0), before[0][3] + items.get("pumpkin", 0)], "balance")
	_check(EconomyManager.fish == InventoryManager.stock.fish_common, "fish mirror")
	_check(receipts.size() == before[5] + int(coins > 0) and (coins == 0 or receipts.back() == [coins, "town_happenings"]), "source")
	_check(signals_seen == before[6] + 1 + int(not items.is_empty()), "notifications")
	var quests := QuestManager.to_dict()
	_check(quests.stats.total_coins_earned == before[3].stats.total_coins_earned, "no business credit")
	_check(quests.stats.total_fish_earned == before[3].stats.total_fish_earned + maxi(0, items.get("fish_common", 0)), "fish credit once")
	_reject(s, "B" if option == "A" else "A")


func _restore(stage: String) -> void:
	if stage == "first":
		SaveManager.reset_all_state()
		_check(SaveManager.load_game().is_empty() and not SaveManager.has_save(), "first failure absent")
		_take("A", 0, 0, {"fish_common": 2, "pumpkin": 1})
	elif stage == "backup":
		_load(1)
		var s := events.snapshot()
		_check(not s.done and s.uid == "res_0001" and _balances() == [300, 10, 14, 7], "old day two")
		_take("A", 0, 4, {"fish_common": -1})
	else:
		for slot in [3, 1, 2]:
			_load(slot)
			var s := events.snapshot()
			_check(s.done and s.day == [3, 2, 3][slot - 1] and s.choice == ["A", "B", "B"][slot - 1], "cold review")
			_check(_balances() == [[315, 14, 13, 7], [318, 11, 12, 6], [300, 12, 12, 6]][slot - 1], "slot balance")
			_reject(s)
			_reject(s, "B")


func _failure(path: String, stage: String) -> void:
	var original := []
	for file in [SaveManager.SAVE_PATH, SaveManager.BACKUP_PATH]:
		if FileAccess.file_exists(file):
			original.append([file, FileAccess.get_file_as_bytes(file)])
	_check(DirAccess.make_dir_absolute(path) == OK, "block " + stage)
	_reject(events.snapshot(), "A", true)
	_check(DirAccess.remove_absolute(path) == OK, "unblock " + stage)
	_check(not FileAccess.file_exists(SaveManager.TRANSACTION_PATH), "pending removed")
	for pair in original:
		_check(FileAccess.get_file_as_bytes(pair[0]) == pair[1], "unchanged " + pair[0])
	_cold(stage)
	_load(1)


func _guards(s: Dictionary) -> void:
	for key in ["slot", "day", "id"]:
		var stale := s.duplicate()
		stale[key] = "wrong" if key == "id" else 2
		_reject(stale)
	_reject(s, "C")
	SaveManager.write_blocked = true
	_reject(s)
	SaveManager.write_blocked = false
	AudioManager.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	AudioManager.notification(NOTIFICATION_APPLICATION_PAUSED)
	_reject(s)
	AudioManager.notification(NOTIFICATION_APPLICATION_RESUMED)
	_reject(s)
	AudioManager.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	get_tree().paused = true
	_reject(s)
	get_tree().paused = false
	TimeWeatherManager.paused = true
	_reject(s)
	TimeWeatherManager.paused = false
	MiniGameBridge.is_in_minigame = true
	_reject(s, "B")
	MiniGameBridge.is_in_minigame = false
	MiniGameBridge.current = MiniGameContext.new()
	MiniGameBridge.current.building_id = "shop_grilled_fish"
	_reject(s)
	MiniGameBridge.current = null
	InventoryManager.stock.fish_common += 1
	_reject(s)
	InventoryManager.stock.fish_common -= 1
	InventoryManager.set_capacity(13)
	_reject(s)
	_check(events.quote(s.id, "A", 1, 1).items == {"fish_common": 2, "pumpkin": 1}, "full preview")
	InventoryManager.set_capacity(14)
	InventoryManager.add_item("pumpkin", 8)
	_reject(s)
	InventoryManager.consume_item("pumpkin", 1)
	_check(events.quote(s.id, "A", 1, 1).ok, "exact fit")
	var nested := []
	InventoryManager.inventory_changed.connect(func():
		nested.append(Events.new().resolve(s.id, "B", 1, 1))
	, CONNECT_ONE_SHOT)
	_take("A", 0, 0, {"fish_common": 2, "pumpkin": 1})
	_check(nested.size() == 1 and not nested[0].ok, "inventory reentry")
	_check(_balances() == [300, 10, 14, 14], "full")
	_check(SaveManager.reset_save(), "clear capacity fixture")
	SaveManager.reset_all_state()


func _run() -> void:
	SaveManager.reset_all_state()
	seed(73518)
	var expected_rng := randi()
	seed(73518)
	var first := events.snapshot()
	_check(randi() == expected_rng, "schedule does not consume global RNG")
	_check(first.kind == "crate" and first.uid == "" and not first.done and first.choice == "", "D1")
	_guards(first)
	_failure(SaveManager.TEMP_PATH, "first")
	_check(_balances() == [300, 10, 14, 7] and QuestManager.to_dict().stats.total_fish_earned == 2, "cold fish")
	for order in QuestManager.daily_orders:
		if order.metric == "fish_earned":
			_check(order.progress == 2, "cold daily progress")
	_reject(first)
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	var birthday := events.snapshot()
	_check(birthday.kind == "birthday" and birthday.uid == "res_0001" and birthday.day == 2, "D2")
	_reject(first)
	_check(events.quote(first.id, "A", 1, 1).items == {"fish_common": 2, "pumpkin": 1}, "stale quote")
	var residents := ResidentManager.resident_instances
	residents[0].nickname = residents[1].nickname
	residents.reverse()
	_check(Events.new().snapshot() == birthday, "stable when reordered")
	ResidentManager.residents.reverse()
	residents[2].nickname = "布丁"
	_check(events.snapshot() == birthday, "stable when renamed")
	_check(SaveManager.save_game() and SaveManager.save_game(), "old main and backup")
	_failure(SaveManager.BACKUP_TEMP_PATH, "backup")
	_check(events.snapshot().choice == "A" and _balances() == [300, 14, 13, 7], "cold birthday")
	_check(events.snapshot().uid == birthday.uid and ResidentManager.resident_instances.front().uid != birthday.uid, "cold stable UID")
	TimeWeatherManager.day_number = 3
	var letter := events.snapshot()
	_check(letter.kind == "letter" and letter.choice == "" and letter.uid == "", "D3")
	var nested := []
	EconomyManager.resources_changed.connect(func(_c, _f, _r):
		nested.append(Events.new().resolve(letter.id, "B", 3, 1))
		nested.append(SaveManager.load_game().story.town_happenings.choice)
	, CONNECT_ONE_SHOT)
	_take("A", 15, 0)
	_check(nested.size() == 2 and not nested[0].ok and nested[1] == "A", "disk first, no reentry")
	TimeWeatherManager.day_number = 2
	_reject(events.snapshot(), "B")
	TimeWeatherManager.day_number = 10
	_check(not events.snapshot().done and events.snapshot().uid == ResidentManager.resident_instances[2].uid, "skip days")
	TimeWeatherManager.day_number = 3
	_reject(letter)
	SaveManager.select_slot(2)
	_reject(letter)
	SaveManager.reset_all_state()
	_take("B", 18, 0)
	TimeWeatherManager.day_number = 2
	_reject(birthday)
	var second := events.snapshot()
	_check(second.uid == birthday.uid and second.id != birthday.id, "same UID, different slot")
	InventoryManager.consume_item("fish_common", 12)
	_reject(second)
	_check(events.quote(second.id, "A", 2, 2).fame == 4, "missing fish preview")
	InventoryManager.add_item("fish_common", 12)
	_take("B", 0, 1)
	SaveManager.select_slot(3)
	SaveManager.reset_all_state()
	TimeWeatherManager.day_number = 3
	_take("B", 0, 2)
	_cold("slots")
	TimeWeatherManager.day_number = 6
	ResidentManager.resident_instances.clear()
	ResidentManager.residents.clear()
	var empty := events.snapshot()
	_check(empty.kind in ["crate", "letter"] and empty.uid == "", "empty fallback")
	ResidentManager._init_starter_residents()
	_check(events.snapshot() == empty, "stable fallback")
	for slot in [1, 2, 3]:
		_month(slot)


func _month(slot: int) -> void:
	SaveManager.select_slot(slot)
	_check(SaveManager.reset_save(), "clear slot")
	SaveManager.reset_all_state()
	var counts := {"crate": 0, "birthday": 0, "letter": 0}
	for day in range(1, 31):
		var s := events.snapshot()
		_check(s.day == day and not s.done and s == Events.new().snapshot(), "stable day %d" % day)
		_check((s.kind == "birthday") == (day % 4 == 2), "birthday cadence")
		if s.kind == "birthday":
			_check(s.uid == ResidentManager.resident_instances[counts.birthday % 3].uid, "rotation")
		counts[s.kind] += 1
		var active := EventManager.to_dict().duplicate(true)
		match s.kind:
			"crate":
				if slot == 3:
					_take("A", 0, 0, {"fish_common": 2, "pumpkin": 1})
				else:
					_take("B", 18, 0)
			"birthday":
				if slot == 2:
					_take("A", 0, 4, {"fish_common": -1})
				else:
					_take("B", 0, 1)
			"letter":
				if slot == 2:
					_take("B", 0, 2)
				else:
					_take("A", 15, 0)
		_check(active == EventManager.to_dict(), "parallel event")
		if day < 30:
			TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	_check(counts.birthday == 8 and counts.crate > 1 and counts.letter > 1, "monthly mix")
	var max_coins: int = 18 * counts.crate + 15 * counts.letter
	var max_fame: int = 32 + 2 * counts.letter
	var expected := [300 + (0 if slot == 3 else 18 * counts.crate) + (0 if slot == 2 else 15 * counts.letter),
		10 + (max_fame if slot == 2 else 8), 12 + [0, -8, 2 * counts.crate][slot - 1], 6 + (counts.crate if slot == 3 else 0)]
	_check(_balances() == expected, "monthly balance " + str(_balances()))
	print("D30 slot=", slot, " mix=", counts, " balance=", _balances(), " separate caps coins=", max_coins, " fame=", max_fame)
