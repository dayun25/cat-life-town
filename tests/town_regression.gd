extends Node

const MEAL := "shop_cat_meal"
const GROOM := "shop_grooming"
var town
var checks := 0
var failures := 0


func _ready() -> void:
	var project := str(ProjectSettings.get_setting("application/config/name"))
	if not project.begins_with("CatLifeSaveTest_") or OS.get_user_data_dir().get_file() != project or ProjectSettings.get_setting("application/config/use_custom_user_dir", false):
		push_error("Refusing to run outside an isolated CatLifeSaveTest_ copy")
		get_tree().quit(2)
		return
	# 保留测试节点，真实标题页可以正常执行 change_scene_to_packed。
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene = null
	await _frames()
	AudioManager.set_bgm_enabled(false)
	AudioManager.set_sfx_enabled(false)
	GameManager.set_process(false)
	EventManager.set_process(false)
	TimeWeatherManager.set_process(false)
	await _run()
	await _leave()
	if failures == 0:
		print(scene_file_path.get_file().get_basename().to_upper(), "_OK ", checks, " checks")
	get_tree().quit(1 if failures else 0)


func _frames(n := 4) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	return ok


func _leave() -> void:
	if get_tree().current_scene:
		get_tree().current_scene.queue_free()
	town = null
	await _frames()
	SaveManager.reset_all_state()


func _press(root: Node, prefix: String) -> bool:
	for button in root.find_children("*", "Button", true, false):
		if button.text.begins_with(prefix) and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return _check(false, "Missing enabled button " + prefix)


func _enter(slot: int, fresh: bool) -> bool:
	var tree := get_tree()
	tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _frames()
	var title = tree.current_scene
	_check(tree.paused, "Title pauses town")
	title._choose.pressed.emit()
	await _frames()
	if not _press(title, "%d 号小镇" % slot):
		return false
	await _frames()
	title._start.pressed.emit()
	await _frames(8)
	town = tree.current_scene
	if not _check(town != null and town.scene_file_path == "res://world/town_world.tscn", "Title enters town"):
		return false
	_check(not tree.paused and town.can_process() and town.is_town_idle(), "Town interactive after title")
	_check(SaveManager.slot == slot and town.is_new_town == fresh, "Slot %d fresh=%s" % [slot, fresh])
	return true


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--cold"):
		if not _check(args.size() == 4, "Expected three slot balances"):
			return
		await _restore_slots({1: int(args[1]), 2: int(args[2]), 3: int(args[3])})
		return
	var balances := {}
	for slot in [1, 2, 3]:
		if not await _enter(slot, true):
			return
		_check(SaveManager.story.get("intro") == "rescue" and EconomyManager.coins == 300, "Clean start %d" % slot)
		if slot == 1:
			await _tutorial()
		elif slot == 2:
			town._journey._skip.pressed.emit()
			_check(SaveManager.story.intro == "done", "Skip tutorial")
			await _rollover()
		EconomyManager.add_coins(slot * 13)
		balances[slot] = EconomyManager.coins
		_check(SaveManager.save_game(), "Save slot %d" % slot)
		await _leave()
	# 另起无头进程，只传预期余额。独立日志避免与父进程同时轮转日志。
	var output := []
	var status := OS.execute(OS.get_executable_path(), [
		"--headless", "--language", "en", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path("user://cold.log"),
		scene_file_path, "--", "--cold", str(balances[1]), str(balances[2]), str(balances[3]),
	], output, true)
	var log := "\n".join(output)
	# 转发子进程诊断给 run_ci 的泄漏和错误检查，保留父进程独立成功标记。
	print(log.replace("TOWN_REGRESSION_OK", "COLD_RESTORE_OK"))
	_check(status == 0 and "TOWN_REGRESSION_OK" in log, "Cold process restored three slots")


func _restore_slots(balances: Dictionary) -> void:
	for slot in [2, 3, 1]:
		if not await _enter(slot, false):
			return
		_check(EconomyManager.coins == balances[slot], "Restored balance %d" % slot)
		_check(SaveManager.story.get("intro") == ("rescue" if slot == 3 else "done"), "Restored tutorial %d" % slot)
		_check(TimeWeatherManager.day_number == (2 if slot == 2 else 1), "Restored day %d" % slot)
		if slot == 1:
			var friend := ResidentManager.get_instance_by_uid(SaveManager.story.get("friend", ""))
			_check(friend != null and friend.nickname == "小栗" and friend.accessory_id == "bell" and friend.assigned_building_id != "", "Named friend on duty")
			_check(QuestManager.current_milestone_index == 1 and SaveManager.story.album.size() >= 3, "Claim and album persisted")
		await _leave()


func _wash(game, finish: bool) -> void:
	game._stage.set_key_sweeping(true)
	for i in 1200:
		game._stage._process(0.05)
		if game._acc_row.visible:
			break
		if not finish and game._stage.current_stage > 0:
			return
	if _check(game._acc_row.visible and finish, "Washed and dried"):
		game._bell_btn.pressed.emit()
		game._adopt_btn.pressed.emit()


func _serve_meal(game) -> void:
	game._salmon_btn.pressed.emit()
	for i in 8:
		game._stage.chop_once_from_keyboard()
	game._serve_btn.pressed.emit()
	game._process(0.5)
	game._process(1.3)


func _tutorial() -> void:
	var guide = town._journey
	guide._action.pressed.emit()
	if not _check(MiniGameBridge.current != null and MiniGameBridge.current.trigger_reason == "stray_rescue", "Rescue at fountain"):
		return
	_wash(town._active_game, true)
	await _frames()
	var overlay = town._overlay_layer
	var fields: Array = overlay.find_children("*", "LineEdit", true, false)
	if not _check(SaveManager.story.intro == "meal" and fields.size() == 1, "Adoption opens naming receipt"):
		return
	fields.front().text = "小栗"
	_press(overlay, "一起回家")
	await _frames()
	guide._action.pressed.emit()
	var game = town._active_game
	if not _check(game != null and MiniGameBridge.current.building_id == MEAL, "Guide opens meal shop"):
		return
	var key: String = MiniGameBridge.current.instance_id
	for i in game._shift_orders.size():
		_serve_meal(game)
	await _frames()
	_check(SaveManager.story.intro == "claim", "First meal completed")
	_press(overlay, "回到小镇")
	await _frames()
	guide._action.pressed.emit()
	await _frames()
	var milestone := QuestManager.get_current_milestone()
	var coins := EconomyManager.coins
	_press(overlay, "领取奖励")
	await _frames()
	_check(SaveManager.story.intro == "staff", "Claim advances guide")
	var saved := SaveManager.load_game()
	_check(saved.coins == coins + int(milestone.reward_coins) and saved.story.intro == "staff", "Claim saved immediately")
	town.request_back()
	await _frames()
	_check(ResidentManager.assign_instance(key, SaveManager.story.friend), "Assign rescued cat")
	_check(SaveManager.story.intro == "build", "Assignment advances guide")
	_check(GameManager.upgrade_shop(key) and SaveManager.story.intro == "done", "Upgrade finishes guide")


func _rollover() -> void:
	var cap := InventoryManager.capacity
	var events := [0]
	var count_change := func(): events[0] += 1
	InventoryManager.inventory_changed.connect(count_change)
	InventoryManager.add_item("fish_common", cap)
	_check(InventoryManager.add_item("fish_common", 3) == 0 and EconomyManager.fish == cap, "Full warehouse rejects excess")
	InventoryManager.inventory_changed.disconnect(count_change)
	_check(events[0] == 1, "One inventory signal, no reentry on overflow")
	EconomyManager.add_coins(200)
	_check(QuestManager.claim_daily_order(0) and not QuestManager.claim_daily_order(0), "Claim income only once")
	_check(not QuestManager.can_claim_daily_order(1) and QuestManager.can_claim_daily_order(2), "Shop unfinished, fish ready")
	var reward := int(QuestManager.daily_orders[2].reward_coins)
	var before := EconomyManager.coins
	town._on_warehouse_button_pressed()
	await _frames()
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	_check(QuestManager.current_day == 2 and EconomyManager.coins == before + reward, "Only unclaimed complete order paid")
	_check(town._overlay_layer.get_child_count() == 1 and not town._pending_ledger.is_empty(), "Ledger waits for warehouse")
	town.request_back()
	await _frames()
	_check(town._overlay_layer.get_child_count() == 1 and town._pending_ledger.is_empty(), "Deferred ledger displayed")
	town.request_back()
	await _frames()
	_check(town.is_town_idle(), "Ledger displayed once")
