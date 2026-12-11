extends Node

## 本地 JSON 存档管理器（兼容 Android / iOS / 桌面，保存在 user://save_v1.json）

const SAVE_PATH: String = "user://save_v1.json"
const SAVE_VERSION: int = 2


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> bool:
	var resident_ids: Array[String] = []
	for s in ResidentManager.residents:
		resident_ids.append(s.species_id)

	var buildings_data: Array[Dictionary] = []
	for entry in GameManager.placed_buildings:
		var cell: Vector2i = entry["cell"]
		buildings_data.append({
			"building_id": entry["building_id"],
			"x": cell.x,
			"y": cell.y,
			"level": entry.get("level", 1),
		})

	var payload := {
		"version": SAVE_VERSION,
		"coins": EconomyManager.coins,
		"fish": EconomyManager.fish,
		"fame": EconomyManager.fame,
		"inventory": InventoryManager.to_dict(),
		"residents": resident_ids,
		"shop_assignments": ResidentManager.shop_assignments.duplicate(),
		"resident_life": ResidentManager.to_dict(),
		"buildings": buildings_data,
		"shop_levels": GameManager.shop_levels.duplicate(),
		"unlocked_districts": GameManager.unlocked_districts.duplicate(),
		"map_size": TownMapLayout.WORLD_SIZE,
		"map_layout_version": 4,
		"time_weather": TimeWeatherManager.to_dict() if TimeWeatherManager != null else {},
		"quests": QuestManager.to_dict() if QuestManager != null else {},
		"recipes": RecipeManager.to_dict() if RecipeManager != null else {},
		"events": EventManager.to_dict() if EventManager != null else {},
		"last_saved_unix": int(Time.get_unix_time_from_system()),
	}

	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: 无法写入存档 %s" % SAVE_PATH)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


func load_game() -> Dictionary:
	if not has_save():
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


func apply_loaded_data(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	if QuestManager != null:
		QuestManager.set_loading_state(true)

	EconomyManager.coins = int(data.get("coins", 300))
	EconomyManager.fish = int(data.get("fish", 12))
	EconomyManager.fame = int(data.get("fame", 10))
	EconomyManager.resources_changed.emit(EconomyManager.coins, EconomyManager.fish, EconomyManager.fame)

	var raw_inventory: Variant = data.get("inventory", {})
	var inv_dict: Dictionary = raw_inventory as Dictionary if typeof(raw_inventory) == TYPE_DICTIONARY else {}
	InventoryManager.apply_dict(inv_dict)

	var saved_residents: Array = data.get("residents", [])
	var raw_assignments: Variant = data.get("shop_assignments", {})
	var saved_assignments: Dictionary = raw_assignments as Dictionary if typeof(raw_assignments) == TYPE_DICTIONARY else {}
	var raw_resident_life: Variant = data.get("resident_life", {})
	var resident_life_dict: Dictionary = raw_resident_life as Dictionary if typeof(raw_resident_life) == TYPE_DICTIONARY else {}
	ResidentManager.apply_dict(resident_life_dict, saved_residents, saved_assignments)

	var saved_levels: Dictionary = data.get("shop_levels", {})
	GameManager.shop_levels.clear()
	for bid in saved_levels.keys():
		GameManager.shop_levels[str(bid)] = int(saved_levels[bid])

	var saved_districts: Array = data.get("unlocked_districts", ["cat_main_street"])
	GameManager.unlocked_districts.clear()
	for d in saved_districts:
		var d_str: String = str(d)
		if not d_str.is_empty() and not GameManager.unlocked_districts.has(d_str):
			GameManager.unlocked_districts.append(d_str)
	if not GameManager.unlocked_districts.has("cat_main_street"):
		GameManager.unlocked_districts.insert(0, "cat_main_street")

	GameManager.map_size = TownMapLayout.WORLD_SIZE

	if TimeWeatherManager != null:
		var raw_tw: Variant = data.get("time_weather", {})
		if typeof(raw_tw) == TYPE_DICTIONARY and not (raw_tw as Dictionary).is_empty():
			TimeWeatherManager.apply_dict(raw_tw as Dictionary)

	if RecipeManager != null:
		var raw_recipes: Variant = data.get("recipes", {})
		var r_dict: Dictionary = raw_recipes as Dictionary if typeof(raw_recipes) == TYPE_DICTIONARY else {}
		RecipeManager.apply_dict(r_dict)

	if EventManager != null:
		var raw_events: Variant = data.get("events", {})
		var e_dict: Dictionary = raw_events as Dictionary if typeof(raw_events) == TYPE_DICTIONARY else {}
		EventManager.apply_dict(e_dict)

	if QuestManager != null:
		var raw_quests: Variant = data.get("quests", {})
		var q_dict: Dictionary = raw_quests as Dictionary if typeof(raw_quests) == TYPE_DICTIONARY else {}
		QuestManager.apply_dict(q_dict)

	return true


func reset_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
