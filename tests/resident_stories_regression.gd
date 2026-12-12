extends Node

const Stories := preload("res://core/resident_stories.gd")
const Town := preload("res://world/town_world.tscn")
var checks := 0
var failures := 0
var town


func _ready() -> void:
	var project := str(ProjectSettings.get_setting("application/config/name"))
	if not project.begins_with("CatLifeSaveTest_") or OS.get_user_data_dir().get_file() != project or ProjectSettings.get_setting("application/config/use_custom_user_dir", false):
		push_error("Refusing to run outside an isolated CatLifeSaveTest_ copy")
		get_tree().quit(2)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioManager.set_bgm_enabled(false)
	AudioManager.set_sfx_enabled(false)
	GameManager.set_process(false)
	TimeWeatherManager.set_process(false)
	EventManager.set_process(false)
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--cold":
		_restore(args[1])
		if failures == 0:
			print("STORIES_COLD_OK ", args[1], " ", checks)
	else:
		await get_tree().process_frame
		_transactions()
		_paths()
		_legacy_traits()
		await _ui(Vector2i(720, 1600), 0)
		await _ui(Vector2i(1080, 1920), 1)
		await _overlay_edges()
		await _frames()
		if failures == 0:
			print("RESIDENT_STORIES_REGRESSION_OK ", checks, " checks")
	get_tree().quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _fresh(slot: int) -> ResidentInstance:
	SaveManager.select_slot(slot)
	_check(SaveManager.reset_save(), "clear test slot")
	SaveManager.reset_all_state()
	return ResidentManager.resident_instances[0]


func _cold(stage: String) -> void:
	var output := []
	var status := OS.execute(OS.get_executable_path(), [
		"--headless", "--language", "en", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path("user://stories-" + stage + ".log"),
		scene_file_path, "--", "--cold", stage,
	], output, true, false)
	var log := "\n".join(output)
	print(log)
	_check(status == 0 and "ERROR:" not in log and "STORIES_COLD_OK " + stage in log, "cold " + stage)


func _restore(stage: String) -> void:
	if stage.begins_with("legacy-"):
		seed(int(stage.get_slice("-", 1)))
		var data := SaveManager.load_game()
		_check(SaveManager.apply_loaded_data(data), "load legacy traits")
		_check_legacy_roster()
		return
	if stage == "empty":
		_check(not SaveManager.has_save() and SaveManager.load_game().is_empty(), "failed first write absent")
		return
	for slot in range(1, 4 if stage == "slots" else 2):
		SaveManager.select_slot(slot)
		SaveManager.reset_all_state()
		_check(SaveManager.apply_loaded_data(SaveManager.load_game()), "restore %d" % slot)
		var state := Stories.progress(ResidentManager.resident_instances[0])
		if state.is_empty():
			_check(false, "unreadable story in slot %d" % slot)
			return
		_check(state.heard == (1 if stage == "prior" else [2, 1, 3][slot - 1]), "heard %d" % slot)
		_check(state.choice == slot % 2, "branch %d" % slot)


func _legacy_traits() -> void:
	var first := _fresh(1)
	var second: ResidentInstance = ResidentManager.resident_instances[1]
	var third: ResidentInstance = ResidentManager.resident_instances[2]
	# 让已选的故事与 UID 默认值不同，确保测试能识别丢失选择的情况。
	second.trait_id = "trait_foodie" if Stories.restored_trait(second.uid) != "trait_foodie" else "trait_neat"
	third.trait_id = "trait_chill"
	_check(Stories.finish(second, 1, 1, 1) == "" and Stories.finish(third, 1, 1, 0) == "", "legacy branches")
	var fixture := SaveManager._snapshot()
	var rows: Array = fixture.resident_life.instances
	rows[0].erase("trait_id")
	rows[1].trait_id = "retired"
	rows[2].trait_id = "trait_lucky"
	_check(SaveManager.save_transaction(fixture), "save isolated legacy fixture")
	var original := FileAccess.get_file_as_bytes(SaveManager.SAVE_PATH)
	var story := SaveManager.story.duplicate(true)
	var expected := ResidentManager.TRAIT_ORDER[first.uid.hash() % ResidentManager.TRAIT_ORDER.size()]
	for i in 15:
		seed(970 + i)
		var roster: Dictionary = fixture.resident_life.duplicate(true)
		roster.instances[0].nickname = "旧友%d" % i
		ResidentManager.apply_dict(roster)
		_check_legacy_roster()
		_check(Stories.progress(ResidentManager.resident_instances[0]).trait_id == expected, "same UID after rename")
	_check(SaveManager.story == story, "restore and read never record choices")
	_cold("legacy-970")
	_cold("legacy-984")
	_check(original == FileAccess.get_file_as_bytes(SaveManager.SAVE_PATH), "no rewrite during load")
	var adopted := {}
	for i in 15:
		seed(970 + i)
		ResidentManager.apply_dict({}, ["cat_orange", "cat_orange", "cat_orange", "cat_orange"])
		var last: ResidentInstance = ResidentManager.resident_instances.back()
		_check(last.trait_id == Stories.restored_trait(last.uid), "legacy species-only roster")
		ResidentManager.add_resident_by_id("cat_calico")
		adopted[ResidentManager.resident_instances.back().trait_id] = true
	_check(adopted.size() > 1, "new adoptions remain random")


func _check_legacy_roster() -> void:
	var first: ResidentInstance = ResidentManager.resident_instances[0]
	var second: ResidentInstance = ResidentManager.resident_instances[1]
	var third: ResidentInstance = ResidentManager.resident_instances[2]
	var order := ResidentManager.TRAIT_ORDER
	var expected: String = order[first.uid.hash() % order.size()]
	_check(first.trait_id == expected and Stories.progress(first).trait_id == expected and Stories.progress(first).heard == 0, "unheard stable")
	var chosen := "trait_foodie" if order[second.uid.hash() % order.size()] != "trait_foodie" else "trait_neat"
	_check(second.trait_id == chosen and Stories.progress(second) == {"trait_id": chosen, "heard": 1, "choice": 1}, "retired trait uses chosen story")
	_check(third.trait_id == "trait_lucky" and Stories.progress(third).trait_id == "trait_chill", "valid trait and earlier story both survive")


func _transactions() -> void:
	var inst := _fresh(1)
	inst.bond_level = 5
	SaveManager.story["memories"] = ["海风"]
	SaveManager.write_blocked = true
	_check(Stories.finish(inst, 1, 1, 0) != "" and not SaveManager.story.has(Stories.KEY), "write protection")
	SaveManager.write_blocked = false
	_check(Stories.finish(inst, 2, 1, 0) != "" and Stories.finish(inst, 1, 2) != "", "slot and sequence")
	_check(Stories.finish(inst, 1, 1) != "" and Stories.finish(inst, 1, 1, 2) != "", "choice required")
	for chapter in [1, 2]:
		var path := SaveManager.SAVE_PATH if chapter == 1 else SaveManager.BACKUP_TEMP_PATH
		var before := SaveManager.story.duplicate(true)
		var choice := 1 if chapter == 1 else -1
		_check(DirAccess.make_dir_absolute(path) == OK, "inject disk failure")
		_check(Stories.finish(inst, 1, chapter, choice) != "" and SaveManager.story == before, "failure atomic")
		_check(DirAccess.remove_absolute(path) == OK, "restore disk")
		_cold("empty" if chapter == 1 else "prior")
		_check(Stories.finish(inst, 1, chapter, choice) == "", "retry")
		_check(Stories.finish(inst, 1, chapter, choice) != "", "no duplicate")
	_check(SaveManager.story.memories == ["海风"], "memories retained")
	for slot in [2, 3]:
		inst = _fresh(slot)
		inst.bond_level = 5
		_check(Stories.progress(inst).heard == 0, "same uid in fresh slot")
		_check(Stories.finish(inst, slot, 1, slot % 2) == "", "first chapter")
	_check(Stories.finish(inst, 3, 2) == "" and Stories.finish(inst, 3, 3) == "", "finished")
	_cold("slots")


func _baseline() -> Array:
	return [EconomyManager.coins, EconomyManager.fish, EconomyManager.fame, InventoryManager.to_dict(),
		ResidentManager.to_dict(), QuestManager.to_dict()].duplicate(true)


func _paths() -> void:
	_check(Stories.Books.BOOKS.size() == 5, "five stories")
	for personality in Stories.Books.BOOKS:
		var paths: Array = Stories.Books.BOOKS[personality].paths
		for i in 4:
			_check(paths[0][i] != paths[1][i], "distinct choice, chapters and card")
		for branch in 2:
			var inst := _fresh(2)
			inst.trait_id = personality
			var other: ResidentInstance = ResidentManager.resident_instances[1]
			other.nickname = inst.nickname
			inst.bond_level = 1
			var before := _baseline()
			_check(Stories.finish(inst, 2, 1, branch) == "" and _baseline() == before, "choice only")
			inst.nickname = "小港"
			_check(Stories.progress(inst).choice == branch and Stories.progress(other).heard == 0, "rename and namesake")
			_check(Stories.finish(inst, 2, 1, 1 - branch) != "", "immutable choice")
			for chapter in [2, 3]:
				inst.bond_level = chapter * 2 - 2
				_check(Stories.finish(inst, 2, chapter) != "", "locked")
				inst.bond_level += 1
				before = _baseline()
				_check(Stories.finish(inst, 2, chapter) == "" and _baseline() == before, "unlock with no side effects")
			var state := Stories.progress(inst)
			_check(state.heard == 3 and state.trait_id == personality and state.choice == branch, "complete route")
	var legacy := _fresh(2)
	legacy.trait_id = ""
	var fallback := Stories.progress(legacy)
	legacy.nickname = "旧友"
	_check(fallback == Stories.progress(legacy) and Stories.Books.BOOKS.has(fallback.trait_id), "stable uid fallback")


func _frames() -> void:
	for i in 4:
		await get_tree().process_frame


func _button(id: String) -> Button:
	return town._overlay_layer.get_child(-1).find_child(id, true, false) as Button


func _mouse(pos: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	get_viewport().push_input(ev, true)


func _click(id: String) -> void:
	await _frames()
	var btn := _button(id)
	if btn == null:
		_check(false, "missing " + id)
		return
	var rect := btn.get_global_rect()
	_check(get_viewport().get_visible_rect().encloses(rect) and rect.size.y >= 80 and not btn.disabled, "accessible " + id)
	_mouse(rect.get_center(), true)
	_mouse(rect.get_center(), false)
	await _frames()


func _ui(size: Vector2i, branch: int) -> void:
	get_window().size = size
	var inst := _fresh(3)
	SaveManager.story["intro"] = "done"
	if branch == 1:
		GameManager.unlocked_districts.append("dog_park")
		_check(PackLoader.register_pack_for_district("dog_park"), "dog pack")
		_check(ResidentManager.add_resident_by_id("dog_shiba") != null, "shiba arrives")
		inst = ResidentManager.resident_instances.back()
		inst.nickname = "阿帆"
		inst.trait_id = "trait_foodie"
	inst.bond_level = 5
	town = Town.instantiate()
	town.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(town)
	await _frames()
	var agent: Node2D = town._animal_agents[0 if branch == 0 else -1]
	_check(agent.resident == inst, "intended resident")
	var layer: CanvasLayer = town._overlay_layer
	town._journey.show_resident(agent)
	await _frames()
	_check(not _button("PhotoButton").get_global_rect().intersects(_button("StoryButton").get_global_rect()), "photo separated")
	await _click("StoryButton")
	_check(layer.get_child_count() == 2 and not agent.is_processing(), "book over detail")
	if branch == 1:
		_check(_contains(layer.get_child(-1), "柴犬  ·  阿帆"), "current species and nickname")
	_check(_button("Chapter2").disabled, "sequential even at Lv5")
	_check("先听第1章" in _button("Chapter2").text and "先听第1章" in _button("Chapter3").text, "show missing prerequisite")
	await _click("Chapter1")
	town.request_back()
	await _frames()
	_check(Stories.progress(inst).heard == 0 and layer.get_child_count() == 2, "cancel choice")
	await _click("Chapter1")
	var pick := "Choice%d" % branch
	var pos := _button(pick).get_global_rect().get_center()
	_mouse(pos, true)
	for what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		get_tree().root.propagate_notification(what)
	_mouse(pos, false)
	await _frames()
	_check(Stories.progress(inst).heard == 0 and not get_tree().paused, "stale release")
	SaveManager.write_blocked = true
	await _click(pick)
	_check(Stories.progress(inst).heard == 0, "protected choice")
	SaveManager.write_blocked = false
	var blocked := SaveManager.slot_file(SaveManager.TEMP_PATH)
	_check(DirAccess.make_dir_absolute(blocked) == OK, "block UI transaction")
	await _click(pick)
	_check(Stories.progress(inst).heard == 0 and _contains(layer.get_child(-1), "再试"), "retry offered")
	_check(DirAccess.remove_absolute(blocked) == OK, "unblock UI transaction")
	var stale := _button("Choice%d" % (1 - branch))
	_mouse(pos, true)
	_mouse(pos, false)
	stale.pressed.emit()
	await _frames()
	_check(Stories.progress(inst).choice == branch, "new tap")
	_check("先听第2章" in _button("Chapter3").text, "advance prerequisite")
	await _click("Chapter1")
	_check(_button(pick) == null, "read-only replay")
	await _click("Contents")
	var route: Array = Stories.Books.BOOKS[inst.trait_id].paths[branch]
	for chapter in [2, 3]:
		await _click("Chapter%d" % chapter)
		_check(_contains(layer.get_child(-1), route[chapter - 1]), "branch response")
		await _click("Finish")
	_check(_contains(layer.get_child(-1), route[3]), "dedication")
	await _click("Contents")
	var saved := SaveManager.story.duplicate(true)
	await _click("ReadCard")
	_check(_contains(layer.get_child(-1), route[3]) and SaveManager.story == saved, "card replay")
	town.request_back()
	town.request_back()
	await _frames()
	_check(layer.get_child_count() == 1 and _button("StoryButton").is_visible_in_tree() and not agent.is_processing(), "return to detail")
	town.request_back()
	await _frames()
	_check(agent.is_processing() and town.is_town_idle(), "resume agent")

	agent = town._animal_agents[1]
	town._journey.show_resident(agent)
	await _click("StoryButton")
	await _click("Chapter1")
	var old := _button("Choice0")
	var detached := layer.get_child(-1)
	layer.remove_child(detached)
	old.pressed.emit()
	_check(SaveManager.story == saved, "detached")
	layer.add_child(detached)
	old.pressed.emit()
	await _frames()
	_check(SaveManager.story == saved and layer.get_child_count() == 1, "reattached session retired")
	await _click("StoryButton")
	await _click("Chapter1")
	old = _button("Choice0")
	var book := layer.get_child(-1)
	var detail := layer.get_child(0)
	if branch == 0:
		SaveManager.select_slot(1)
		book.request_back()
	else:
		_check(SaveManager.apply_loaded_data(SaveManager.load_game()), "hot reload")
		_check(ResidentManager.get_instance_by_uid(inst.uid) != inst, "same uid replaced")
	_check(not book.is_visible_in_tree() and not detail.is_visible_in_tree() and layer.get_child_count() == 0, "no stale overlay in same frame")
	var snapshot := SaveManager.story.duplicate(true)
	old.pressed.emit()
	await _frames()
	_check(SaveManager.story == snapshot and layer.get_child_count() == 0, "stale book dismissed")
	town.free()
	await _frames()


func _overlay_edges() -> void:
	var inst := _fresh(1)
	SaveManager.story["intro"] = "done"
	town = Town.instantiate()
	town.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(town)
	await _frames()
	var layer: CanvasLayer = town._overlay_layer
	var agent: Node2D = town._animal_agents[0]
	town._journey.show_resident(agent)
	await _click("StoryButton")
	var book := layer.get_child(-1)
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames()
	_check(get_tree().paused and layer.get_child_count() == 2 and book.is_visible_in_tree(), "ignore back while unfocused")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames()
	_check(not get_tree().paused and layer.get_child_count() == 1 and _button("StoryButton").is_visible_in_tree(), "back after resume")
	await _click("StoryButton")
	await _click("Chapter1")
	book = layer.get_child(-1)
	var old := _button("Choice0")
	SaveManager.story[Stories.KEY] = {"1": {inst.uid: {"heard": 99}}}
	var damaged := SaveManager.story.duplicate(true)
	town.request_back()
	old.pressed.emit()
	_check(book._content.get_child_count() == 1 and _contains(book, "无法读取"), "damage clears old choices")
	town.request_back()
	await _frames()
	_check(layer.get_child_count() == 1 and SaveManager.story == damaged, "damaged chapter returns safely")
	await _click("StoryButton")
	_check(layer.get_child(-1)._content.get_child_count() == 1, "damaged directory shows one notice")
	town.request_back()
	await _frames()
	SaveManager.story.erase(Stories.KEY)
	await _click("StoryButton")
	await _click("Chapter1")
	book = layer.get_child(-1)
	old = _button("Choice1")
	var before := SaveManager.story.duplicate(true)
	var cover := Control.new()
	layer.add_child(cover)
	ResidentManager.apply_dict(ResidentManager.to_dict())
	_check(layer.get_child_count() == 1 and layer.get_child(0) == cover and cover.is_visible_in_tree(), "preserve unrelated overlay")
	_check(not book.is_inside_tree() and book.is_queued_for_deletion(), "retire covered story immediately")
	old.pressed.emit()
	_check(SaveManager.story == before, "covered stale callbacks ignored")
	cover.queue_free()
	await _frames()
	_check(town.is_town_idle(), "no overlay remains under cover")
	town._schedule_neighbors(1.0)
	town._journey.show_resident(town._animal_agents[0])
	await _click("StoryButton")
	await _click("Chapter1")
	book = layer.get_child(-1)
	old = _button("Choice0")
	ResidentManager.apply_dict(ResidentManager.to_dict())
	_check(layer.get_child_count() == 0 and not book.is_visible_in_tree() and town.is_town_idle(), "same frame roster swap")
	old.pressed.emit()
	_check(SaveManager.story == before, "direct replacement ignores old choice")
	town._schedule_neighbors(1.0)
	town._journey.show_resident(town._animal_agents[0])
	await _click("StoryButton")
	await _click("Chapter1")
	book = layer.get_child(-1)
	town.free()
	await _frames()
	_check(not is_instance_valid(book) and SaveManager.story == before, "whole town exits with open chapter")


func _contains(panel: Node, phrase: String) -> bool:
	for label in panel.find_children("*", "Label", true, false):
		if phrase in label.text:
			return true
	return false
