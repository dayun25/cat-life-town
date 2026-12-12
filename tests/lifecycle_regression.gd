extends "res://tests/town_regression.gd"

# 继承主城测试的隔离目录校验、场景清理、成功标记和失败退出码。
const OUT := NOTIFICATION_APPLICATION_FOCUS_OUT
const IN_FOCUS := NOTIFICATION_APPLICATION_FOCUS_IN
const PAUSE := NOTIFICATION_APPLICATION_PAUSED
const RESUME := NOTIFICATION_APPLICATION_RESUMED
const GRILL := "shop_grilled_fish"


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--cold-lifecycle"):
		await _cold(int(args[1]), int(args[2]), args.has("--offline"))
		return
	var tree := get_tree()
	tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _frames()
	for event in [OUT, PAUSE, IN_FOCUS, RESUME, RESUME]:
		tree.current_scene.propagate_notification(event)
	_check(tree.paused and not SaveManager.has_save(), "Title keeps pause and creates no town")
	tree.current_scene._start.pressed.emit()
	await _frames(8)
	town = tree.current_scene
	_check(town.is_town_idle() and not tree.paused, "Title enters active town")
	town._journey._skip.pressed.emit()
	await _town_buttons()
	await _sequences()
	await _in_game()
	await _intervals()
	await _restart_after_kill()
	await _protected_save()


func _notify(events: Array) -> void:
	for event in events:
		town.propagate_notification(event)


func _pointer(button: BaseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = button.get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	get_viewport().push_input(event, true)


func _interrupt_press(button: BaseButton) -> void:
	var down := [false]
	button.button_down.connect(func(): down[0] = true, CONNECT_ONE_SHOT)
	_pointer(button, true)
	var focus := get_viewport().gui_get_focus_owner()
	_check(down[0], "Real pointer reached " + button.text)
	for what in [OUT, PAUSE]:
		get_tree().root.propagate_notification(what)
	await _frames()
	for what in [IN_FOCUS, RESUME]:
		get_tree().root.propagate_notification(what)
	_check(get_viewport().gui_get_focus_owner() == focus, "Preserve keyboard focus on " + button.text)
	_pointer(button, false)
	await _frames()


func _town_buttons() -> void:
	await _frames()
	var layer = town._overlay_layer
	var menu: Button = town._system_btn
	var opened := [0]
	var count_open := func(): opened[0] += 1
	menu.pressed.connect(count_open)
	await _interrupt_press(menu)
	_check(town.is_town_idle() and opened[0] == 0, "Old menu release ignored")
	if not town.is_town_idle():
		town.request_back()
		await _frames()
	_pointer(menu, true)
	_pointer(menu, false)
	await _frames()
	menu.pressed.disconnect(count_open)
	_check(opened[0] == 1, "One fresh menu click emits once")
	if not _check(layer.get_child_count() == 1, "First fresh menu click opens one panel"):
		return
	var panel: Control = layer.get_child(0)
	var toggles := panel.find_children("*", "Button", true, false).filter(func(b): return b.toggle_mode)
	if _check(not toggles.is_empty(), "Menu includes a settings toggle"):
		var button: Button = toggles.front()
		var scroll: ScrollContainer = panel.find_children("*", "ScrollContainer", true, false).front()
		scroll.ensure_control_visible(button)
		await _frames()
		var was_on: bool = button.button_pressed
		await _interrupt_press(button)
		_check(button.button_pressed == was_on, "Interrupted toggle keeps its setting")
		_pointer(button, true)
		_pointer(button, false)
		_check(button.button_pressed != was_on, "First fresh toggle click works")
		if button.button_pressed != was_on:
			_pointer(button, true)
			_pointer(button, false)
	var calls := [0]
	var dialog: Control = layer.confirm("确认拆除？", "测试确认操作", "拆除", func(): calls[0] += 1, true)
	await _frames()
	var accept: Button = dialog.find_children("*", "Button", true, false).back()
	accept.grab_focus()
	await _interrupt_press(accept)
	if _check(calls[0] == 0 and is_instance_valid(dialog) and layer.get_child_count() == 2, "Old dangerous confirmation release ignored"):
		_check(get_viewport().gui_get_focus_owner() == accept, "Keyboard focus stays on the confirmation button")
		_pointer(accept, true)
		_pointer(accept, false)
		await _frames()
		_check(calls[0] == 1, "One fresh confirmation runs exactly once")
	_check(layer.get_child_count() == 1 and panel.visible, "Original menu restored below confirmation")
	town.request_back()
	await _frames()


func _sequences() -> void:
	var tree := get_tree()
	_notify([RESUME, IN_FOCUS])
	_check(not tree.paused, "Ignore unsolicited foreground")
	EconomyManager.add_coins(31)
	_notify([OUT])
	_check(tree.paused and not town.can_process(), "Focus loss freezes simulation")
	_check(SaveManager.load_game().coins == EconomyManager.coins, "Focus loss saves confirmed income")
	var backup := FileAccess.get_file_as_string(SaveManager.slot_file(SaveManager.BACKUP_PATH))
	_notify([OUT, PAUSE, PAUSE, IN_FOCUS, IN_FOCUS])
	_check(tree.paused, "Focus restored before application resumes")
	_check(FileAccess.get_file_as_string(SaveManager.slot_file(SaveManager.BACKUP_PATH)) == backup, "Only one background save")
	_notify([RESUME, RESUME])
	_check(not tree.paused, "All reasons cleared")
	_notify([PAUSE, OUT, RESUME, RESUME])
	_check(tree.paused, "Resume cannot override lost focus")
	_notify([IN_FOCUS])
	_check(not tree.paused, "Reversed sequence resumes")
	tree.paused = true
	_notify([PAUSE, RESUME, IN_FOCUS])
	_check(tree.paused, "Preserve preexisting pause")
	tree.paused = false


func _in_game() -> void:
	town._launch_building_minigame(town._building_nodes[GRILL].front())
	var game = town._active_game
	game._put_fish_btn.pressed.emit()
	EconomyManager.add_coins(17)
	var coins := EconomyManager.coins
	var fish := EconomyManager.fish
	var remaining: float = game._time_left
	_notify([OUT])
	GameManager.set_process(true)
	TimeWeatherManager.set_process(true)
	var day_elapsed := TimeWeatherManager.day_elapsed_sec
	var tick: float = GameManager.runtime_to_dict().tick
	await _frames()
	_check(day_elapsed == TimeWeatherManager.day_elapsed_sec and tick == GameManager.runtime_to_dict().tick, "Background freezes day and production")
	GameManager.set_process(false)
	TimeWeatherManager.set_process(false)
	_check(get_tree().paused and not game.can_process() and game._time_left == remaining, "Live grill countdown frozen")
	_check(SaveManager.load_game().coins == coins, "In-game background commits town only")
	_cold_process(coins, fish)
	_resume_after(60, IN_FOCUS)
	await _frames()
	_check(town._active_game == game and game._session_fish_used == 1 and EconomyManager.fish == fish, "Warm resume keeps virtual stock")
	_check(game._time_left < remaining and town._overlay_layer.get_child_count() == 0, "Game resumes without popup")
	for side in 2:
		game._process(game._get_cook_time() + 0.01)
		game._stage.slot_clicked.emit(0)
	town.request_back()
	await _frames()
	_check(EconomyManager.fish == fish - 1 and not MiniGameBridge.is_in_minigame, "Resumed order debited only after serving")
	_check(town._overlay_layer.get_child_count() == 1 and not _offline_visible(), "Shift receipt has priority")
	town.request_back()
	await _frames()
	_check(_offline_visible(), "Offline notice follows receipt")
	await _close_notice()


func _resume_after(seconds: int, event := RESUME) -> void:
	# 只替换恢复事件的时间输入，不改系统时间或磁盘时间。
	town._handle_lifecycle(event, town._suspended_at + seconds)
	_notify([RESUME, IN_FOCUS, RESUME])


func _offline_visible() -> bool:
	var layer = town._overlay_layer
	return layer.get_child_count() == 1 and layer.get_child(0).get_script() == town.OFFLINE_POPUP_SCRIPT


func _close_notice() -> void:
	if _offline_visible():
		town.request_back()
		await _frames()
	_check(town.is_town_idle(), "Only one notice per interval")


func _intervals() -> void:
	GameManager.activate_fever(GRILL, 120.0)
	GameManager.harvest_cooldowns["producer_pier"] = 15.0
	var balance := EconomyManager.coins
	for seconds in [-3600, 0, 59]:
		_notify([PAUSE])
		_resume_after(seconds)
		await _frames()
		_check(EconomyManager.coins == balance and town.is_town_idle(), "No offline award at %ds" % seconds)
	_check(GameManager.fever_timers.get(GRILL) == 61 and GameManager.harvest_cooldowns.is_empty(), "Short resume ages timers only once")
	town._on_warehouse_button_pressed()
	await _frames()
	var warehouse = town._overlay_layer.get_child(0)
	var before := TimeWeatherManager.to_dict()
	var expected := GameManager.calculate_offline_earnings(28800)
	var fish := EconomyManager.fish
	var room := InventoryManager.capacity - fish
	_notify([OUT])
	var started: int = town._suspended_at
	town._handle_lifecycle(PAUSE, started + 90)
	town._handle_lifecycle(OUT, started + 200)
	town._handle_lifecycle(IN_FOCUS, started + 36000)
	_check(town._suspended_at == started and get_tree().paused and EconomyManager.coins == balance, "Mixed notifications keep first timestamp")
	_resume_after(36000)
	await _frames()
	_check(town._overlay_layer.get_child_count() == 1 and town._overlay_layer.get_child(0) == warehouse, "Warehouse preserved")
	var added := mini(room, int(expected.fish))
	_check(EconomyManager.coins == balance + expected.coins and EconomyManager.fish == fish + added, "Ten hours paid at eight hour cap")
	var disk := SaveManager.load_game()
	_check(disk.coins == EconomyManager.coins and disk.fish == EconomyManager.fish, "Warm earnings already saved behind panel")
	_check(disk.time_weather.daily_coins == before.daily_coins + expected.coins and disk.time_weather.daily_fish == before.daily_fish + added, "No duplicate ledger entries")
	_check(disk.story.offline.overflow == expected.fish - added and not GameManager.fever_timers.has(GRILL), "Overflow and expired fever")
	town.request_back()
	await _frames()
	_check(_offline_visible() and town._overlay_layer.get_child(0)._was_capped, "Queued cap notice after warehouse")
	await _close_notice()
	_notify([PAUSE])
	_resume_after(28800)
	await _frames()
	_check(_offline_visible() and not town._overlay_layer.get_child(0)._was_capped, "Exactly eight hours not over cap")
	_check(EconomyManager.coins == balance + 2 * expected.coins and SaveManager.story.offline.fish == 0, "Full warehouse, second interval independent")
	await _close_notice()
	_cold_process(EconomyManager.coins, EconomyManager.fish)


func _restart_after_kill() -> void:
	# 已提交的快照是唯一恢复来源。销毁主城后只改隔离副本中的时间，模拟后台超过上限。
	_notify([OUT, PAUSE])
	var path := SaveManager.slot_file(SaveManager.SAVE_PATH)
	var disk := SaveManager.load_game()
	var expected := GameManager.calculate_offline_earnings(28800)
	await _leave()
	_check(not get_tree().paused, "Leaving a suspended town releases its pause")
	disk.last_saved_unix = int(Time.get_unix_time_from_system()) - 36000
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(disk))
	file.close()
	_cold_process(int(disk.coins) + int(expected.coins), int(disk.fish), true)
	get_tree().change_scene_to_file("res://world/town_world.tscn")
	await _frames()
	town = get_tree().current_scene
	_check(town.is_town_idle() and EconomyManager.coins == disk.coins + expected.coins, "Second launch cannot replay capped interval")

	# 时钟回拨后再次进入后台，已付区间内即使经过一分钟也不能重领。
	var balance := EconomyManager.coins
	var paid_through := SaveManager.last_saved_unix
	town._handle_lifecycle(OUT, paid_through - 3600)
	town._handle_lifecycle(IN_FOCUS, paid_through - 120)
	await _frames()
	_check(EconomyManager.coins == balance and town.is_town_idle(), "Rollback cannot reopen a paid interval")


func _protected_save() -> void:
	var path := SaveManager.slot_file(SaveManager.SAVE_PATH)
	var backup := SaveManager.slot_file(SaveManager.BACKUP_PATH)
	for target in [path, backup]:
		var file := FileAccess.open(target, FileAccess.WRITE)
		file.store_string("{broken")
		file.close()
	var before := EconomyManager.coins
	_notify([PAUSE])
	_resume_after(3600)
	await _frames()
	_check(SaveManager.write_blocked and EconomyManager.coins == before, "Corrupt storage blocks offline credit")
	_check(FileAccess.get_file_as_string(path) == "{broken" and FileAccess.get_file_as_string(backup) == "{broken", "Damaged saves left untouched")
	_check(not get_tree().paused, "Save failure cannot strand town paused")


func _cold_process(coins: int, fish: int, offline := false) -> void:
	var output := []
	var status := OS.execute(OS.get_executable_path(), [
		"--headless", "--language", "en", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path("user://lifecycle-cold.log"),
		scene_file_path, "--", "--cold-lifecycle", str(coins), str(fish),
		"--offline" if offline else "--immediate",
	], output, true, false)
	var log := "\n".join(output)
	print(log.replace("LIFECYCLE_REGRESSION_OK", "LIFECYCLE_COLD_OK"))
	_check(status == 0 and "LIFECYCLE_REGRESSION_OK" in log, "Cold process restored confirmed progress")


func _cold(coins: int, fish: int, offline: bool) -> void:
	get_tree().change_scene_to_file("res://world/town_world.tscn")
	await _frames()
	town = get_tree().current_scene
	_check(not MiniGameBridge.is_in_minigame and town._active_game == null, "Cold restart discards incomplete shift")
	_check(EconomyManager.coins == coins and EconomyManager.fish == fish, "Exact confirmed balance after restart")
	_check(_offline_visible() == offline, "Only a new offline interval produces a notice")
	_check(not SaveManager.write_blocked and not get_tree().paused, "Cold town playable")
