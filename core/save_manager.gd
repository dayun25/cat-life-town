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
		"buildings": buildings_data,
		"shop_levels": GameManager.shop_levels.duplicate(),
		"unlocked_districts": GameManager.unlocked_districts.duplicate(),
		"time_weather": TimeWeatherManager.to_dict() if TimeWeatherManager != null else {},
		"quests": QuestManager.to_dict() if QuestManager != null else {},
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
	if not saved_residents.is_empty():
		ResidentManager.residents.clear()
		for sid in saved_residents:
			var key := str(sid)
			if ResidentManager.species_catalog.has(key):
				var sp: SpeciesData = ResidentManager.species_catalog[key] as SpeciesData
				if sp != null:
					ResidentManager.residents.append(sp)

	ResidentManager.shop_assignments.clear()
	var raw_assignments: Variant = data.get("shop_assignments", {})
	if typeof(raw_assignments) == TYPE_DICTIONARY:
		var saved_assignments: Dictionary = raw_assignments as Dictionary
		for bid_key in saved_assignments.keys():
			var bid: String = str(bid_key)
			var assigned_sid: String = str(saved_assignments[bid_key])
			if ResidentManager.species_catalog.has(assigned_sid) and ResidentManager.has_collected_species(assigned_sid):
				ResidentManager.shop_assignments[bid] = assigned_sid
	ResidentManager.staff_assignments_changed.emit()

	var saved_levels: Dictionary = data.get("shop_levels", {})
	GameManager.shop_levels.clear()
	for bid in saved_levels.keys():
		GameManager.shop_levels[str(bid)] = int(saved_levels[bid])

	var saved_districts: Array = data.get("unlocked_districts", ["cat_main_street"])
	GameManager.unlocked_districts.clear()
	for d in saved_districts:
		GameManager.unlocked_districts.append(str(d))

	if TimeWeatherManager != null:
		var raw_tw: Variant = data.get("time_weather", {})
		if typeof(raw_tw) == TYPE_DICTIONARY and not (raw_tw as Dictionary).is_empty():
			TimeWeatherManager.apply_dict(raw_tw as Dictionary)

	if QuestManager != null:
		var raw_quests: Variant = data.get("quests", {})
		var q_dict: Dictionary = raw_quests as Dictionary if typeof(raw_quests) == TYPE_DICTIONARY else {}
		QuestManager.apply_dict(q_dict)

	return true


func reset_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
