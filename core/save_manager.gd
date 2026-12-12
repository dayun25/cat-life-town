extends Node

## 同步保存。返回 true 时整份快照已提交；失败时可重试 save_game()，无需重放结算。
const Schema := preload("res://core/save_schema.gd")
const SAVE_PATH := "user://save_v1.json"
const SAVE_VERSION := Schema.VERSION
const TEMP_PATH := SAVE_PATH + ".tmp"
const TRANSACTION_PATH := TEMP_PATH + ".pending"
const BACKUP_PATH := SAVE_PATH + ".bak"
const BACKUP_TEMP_PATH := BACKUP_PATH + ".tmp"

var story: Dictionary = {}
var last_error: String = ""
var write_blocked: bool = false
## 启动提示独立保留，避免主场景加载后的第一次自动保存清除回滚信息。
var recovery_message: String = ""
var load_status: String = "none"
## 当前栏最近一次读取或成功提交的时间。热恢复不能重算回拨前已结算的时段。
var last_saved_unix := 0

var _busy := false
var _extra_fields := {}


# 第一栏沿用旧版文件，切换存档只在标题页执行。
var slot: int = 1


func select_slot(number: int) -> void:
	slot = clampi(number, 1, 3)
	last_saved_unix = 0
	write_blocked = false
	last_error = ""
	recovery_message = ""
	load_status = "none"


func slot_file(path: String, number: int = 0) -> String:
	var selected := slot if number == 0 else number
	if selected == 1:
		return path
	return path.replace("user://", "user://town_%d_" % selected)


func slot_summary(number: int) -> String:
	var path := slot_file(SAVE_PATH, number)
	var snapshot := _read_slot(path)
	match snapshot.status:
		"ok":
			var data: Dictionary = snapshot.data
			var day := int(data.get("time_weather", {}).get("day_number", 1))
			return "第 %d 天    ·    %d 位居民    ·    繁荣 %d" % [day, data.get("residents", []).size(), int(data.get("fame", 10))]
		"none":
			if not FileAccess.file_exists(slot_file(BACKUP_PATH, number)) and not FileAccess.file_exists(slot_file(TEMP_PATH, number)):
				return "空地    ·    新建小镇"
	return "需要检查存档或恢复备份"


func reset_all_state() -> void:
	# 仅重置内存，不删除任何文件。离开旧场景后再调用，以免触发旧面板的回调。
	story.clear()
	_extra_fields.clear()
	QuestManager.set_loading_state(true)
	MiniGameBridge.current = null
	MiniGameBridge.is_in_minigame = false
	GameManager.reset_town()
	PackLoader.reset_catalogs()
	ResidentManager._init_starter_residents()
	EconomyManager.coins = 300
	EconomyManager.fame = 10
	InventoryManager.reset_to_starter()
	TimeWeatherManager.paused = false
	TimeWeatherManager.apply_dict({"day_number": 1})
	EventManager.apply_dict({})
	RecipeManager.reset_to_defaults()
	QuestManager.reset_town()
	SynergyManager.recalculate(GameManager.placed_buildings)
	select_slot(slot)


func has_save() -> bool:
	return FileAccess.file_exists(slot_file(SAVE_PATH)) or FileAccess.file_exists(slot_file(BACKUP_PATH)) or FileAccess.file_exists(slot_file(TEMP_PATH))


func _read_slot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"status": "none"}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"status": "unreadable"}
	var length := file.get_length()
	var bytes := file.get_buffer(length)
	file.close()
	if bytes.size() != length:
		return {"status": "unreadable"}
	var content := bytes.get_string_from_utf8()
	var json := JSON.new()
	if bytes != content.to_utf8_buffer() or json.parse(content) != OK or not json.data is Dictionary:
		return {"status": "corrupt"}
	return {"status": Schema.check(json.data), "data": json.data, "content": content}


func _block(status: String) -> void:
	write_blocked = true
	load_status = status
	match status:
		"incompatible":
			last_error = "存档版本不兼容，已暂停保存。请使用兼容版本打开，或确认清除存档后重新开始。"
		"unreadable":
			last_error = "无法读取存档，已暂停保存。请检查存储权限后重试。"
		"missing_species":
			last_error = "无法完整恢复居民，已保留原档并暂停保存。请检查扩展包后重试。"
		_:
			last_error = "存档损坏，已保留原件并暂停保存。请恢复备份，或确认清除存档后重新开始。"
	recovery_message = last_error


func load_game() -> Dictionary:
	last_error = ""
	recovery_message = ""
	write_blocked = false
	var main := _read_slot(slot_file(SAVE_PATH))
	var backup := _read_slot(slot_file(BACKUP_PATH))
	var temp := _read_slot(slot_file(TEMP_PATH))
	for slot in [main, backup, temp, _read_slot(slot_file(BACKUP_TEMP_PATH))]:
		if slot.status in ["incompatible", "unreadable"]:
			_block(slot.status)
			return {}

	var source := main
	load_status = "ok"
	if main.status != "ok":
		if backup.status == "ok":
			source = backup
			load_status = "recovered"
			recovery_message = "主存档损坏或缺失，已恢复上一次备份，请核对进度。"
		elif main.status == "none" and backup.status == "none":
			# 首次保存写完临时文件后进程退出，尚无已提交的快照。
			source = temp
			if source.status == "none":
				load_status = "none"
				return {}
			if source.status != "ok":
				_block(source.status)
				return {}
			load_status = "recovered"
			recovery_message = "上次保存中断，已从临时存档恢复，请核对进度。"
		else:
			_block("corrupt")
			return {}
	last_error = recovery_message
	Schema.migrate(source.data)
	return source.data


func _snapshot() -> Dictionary:
	var life := ResidentManager.to_dict()
	var resident_ids: Array[String] = []
	for resident in ResidentManager.residents:
		resident_ids.append(resident.species_id)

	var buildings: Array[Dictionary] = []
	for entry in GameManager.placed_buildings:
		var cell: Vector2i = entry.cell
		var item := {
			"building_id": entry.building_id, "x": cell.x, "y": cell.y,
			"level": entry.get("level", 1),
		}
		if entry.has("instance_id"):
			item.instance_id = entry.instance_id
		buildings.append(item)

	var payload := {
		"version": SAVE_VERSION,
		"coins": EconomyManager.coins,
		"fish": EconomyManager.fish,
		"fame": EconomyManager.fame,
		"inventory": InventoryManager.to_dict(),
		"residents": resident_ids,
		"shop_assignments": ResidentManager.shop_assignments.duplicate(),
		"resident_life": life,
		"buildings": buildings,
		"shop_levels": GameManager.shop_levels.duplicate(),
		"unlocked_districts": GameManager.unlocked_districts.duplicate(),
		"map_size": TownMapLayout.WORLD_SIZE,
		"map_layout_version": 4,
		"time_weather": TimeWeatherManager.to_dict(),
		"quests": QuestManager.to_dict(),
		"recipes": RecipeManager.to_dict(),
		"events": EventManager.to_dict(),
		"runtime": GameManager.call("runtime_to_dict") if GameManager.has_method("runtime_to_dict") else {},
		"story": story.duplicate(true),
		"last_saved_unix": int(Time.get_unix_time_from_system()),
	}
	payload.merge(_extra_fields)
	Schema.migrate(payload)
	return payload


func _write_file(path: String, content: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_string(content)
	file.flush()
	var error := file.get_error()
	file.close()
	return stored and error == OK


func _write_checked(path: String, content: String) -> bool:
	if not _write_file(path, content):
		return false
	var result := _read_slot(path)
	return result.status == "ok" and result.content == content


func _failed(reason: String) -> bool:
	last_error = reason + "，请检查存储空间和权限后重试保存。"
	return false


func save_game() -> bool:
	return _save({})


## 同步提交尚未发布到内存的交易。失败时不能让 load_game 恢复候选快照。
func save_transaction(candidate: Dictionary) -> bool:
	if candidate.is_empty():
		return false
	return _save(candidate)


func _save(candidate: Dictionary) -> bool:
	if write_blocked or _busy:
		return false
	_busy = true
	var staging := slot_file(TEMP_PATH if candidate.is_empty() else TRANSACTION_PATH)
	var success := _commit(candidate, staging)
	if not success and not candidate.is_empty() and FileAccess.file_exists(staging):
		DirAccess.remove_absolute(staging)
	_busy = false
	if success:
		last_error = ""
	return success


func _commit(candidate: Dictionary, staging: String) -> bool:
	# 即使某个自动保存入口早于 load_game，也不能用默认值覆盖损坏或高版本存档。
	var main := _read_slot(slot_file(SAVE_PATH))
	var backup := _read_slot(slot_file(BACKUP_PATH))
	var temp := _read_slot(slot_file(TEMP_PATH))
	for slot in [main, backup, temp, _read_slot(slot_file(BACKUP_TEMP_PATH))]:
		if slot.status == "incompatible":
			_block(slot.status)
			return false
		if slot.status == "unreadable":
			return _failed("无法核对原存档")
	if main.status != "ok" and backup.status != "ok":
		if main.status != "none" or backup.status != "none":
			_block("corrupt")
			return false
		if temp.status == "ok":
			# 不截断首次中断后唯一的可读副本。
			if candidate.is_empty() and DirAccess.rename_absolute(slot_file(TEMP_PATH), slot_file(BACKUP_PATH)) != OK:
				return _failed("无法保留临时存档")
		elif temp.status != "none":
			_block(temp.status)
			return false
	elif main.status != "ok" and load_status != "recovered":
		return _failed("请先重新读取备份")

	# 回拨时保存进度，但不能把已结算过的离线起点退回过去。
	var snapshot := _snapshot() if candidate.is_empty() else candidate
	var previous := main if main.status == "ok" else (backup if backup.status == "ok" else temp)
	if previous.status == "ok":
		snapshot.last_saved_unix = maxi(snapshot.last_saved_unix, int(previous.data.get("last_saved_unix", 0)))
	var content := JSON.stringify(snapshot, "", true, true)
	if not candidate.is_empty() and DirAccess.dir_exists_absolute(slot_file(TEMP_PATH)):
		return _failed("临时存档路径不可用")
	if not _write_checked(staging, content):
		if temp.status == "none" and FileAccess.file_exists(staging):
			DirAccess.remove_absolute(staging)
		return _failed("临时存档写入或校验失败")
	# 交易从唯一的 .tmp 恢复时，先校验并提交其备份，主档成功前不动原件。
	var preserve_temp: bool = not candidate.is_empty() and main.status == "none" and backup.status == "none" and temp.status == "ok"
	var defer_backup: bool = not candidate.is_empty() and main.status == "ok" and backup.status == "ok"
	if main.status == "ok" or preserve_temp:
		if not _write_checked(slot_file(BACKUP_TEMP_PATH), previous.content):
			return _failed("备份写入或校验失败")
		if not defer_backup and DirAccess.rename_absolute(slot_file(BACKUP_TEMP_PATH), slot_file(BACKUP_PATH)) != OK:
			return _failed("备份替换失败")
	if DirAccess.rename_absolute(staging, slot_file(SAVE_PATH)) != OK:
		if preserve_temp:
			DirAccess.remove_absolute(slot_file(BACKUP_PATH))
		return _failed("主存档替换失败")
	if preserve_temp and DirAccess.remove_absolute(slot_file(TEMP_PATH)) != OK:
		push_warning("主存档和备份已提交，未能清理旧临时存档")
	# 已有可读备份的交易推迟轮换，主档失败时保留原备份。提交后轮换失败不能重放交易。
	if defer_backup:
		if DirAccess.rename_absolute(slot_file(BACKUP_TEMP_PATH), slot_file(BACKUP_PATH)) != OK:
			push_warning("主存档已提交，未能更新备份")
	last_saved_unix = snapshot.last_saved_unix
	return true


func _can_restore_residents(data: Dictionary) -> bool:
	# ResidentManager 对缺少资源的居民会直接跳过，必须在清空现有居民前发现。
	var life: Dictionary = data.get("resident_life", {})
	var instances: Array = life.get("instances", [])
	if not instances.is_empty():
		for resident in instances:
			if ResidentManager.species_catalog.get(resident.species_id) == null:
				return false
	else:
		var ids: Array = data.get("residents", [])
		if ids.is_empty():
			ids = life.get("residents", [])
		for id in ids:
			if ResidentManager.species_catalog.get(id) == null:
				return false
	return true


func apply_loaded_data(data: Dictionary) -> bool:
	if data.is_empty() or _busy or write_blocked:
		return false
	var status := Schema.check(data)
	if status != "ok":
		_block(status)
		return false
	_busy = true
	PackLoader.sync_unlocked_districts(data.get("unlocked_districts", []))
	if not _can_restore_residents(data):
		_block("missing_species")
		_busy = false
		return false
	Schema.migrate(data)
	_extra_fields = data.duplicate()
	for key in Schema.CURRENT_FIELDS:
		_extra_fields.erase(key)
	_extra_fields.erase("version")
	story = data.get("story", {}).duplicate(true)
	QuestManager.set_loading_state(true)
	EconomyManager.coins = int(data.coins)
	EconomyManager.fish = int(data.get("fish", 12))
	EconomyManager.fame = int(data.get("fame", 10))
	EconomyManager.resources_changed.emit(EconomyManager.coins, EconomyManager.fish, EconomyManager.fame)
	InventoryManager.apply_dict(data.get("inventory", {}))
	ResidentManager.apply_dict(data.get("resident_life", {}), data.get("residents", []), data.get("shop_assignments", {}))

	GameManager.shop_levels.clear()
	for iid in data.shop_levels:
		GameManager.shop_levels[iid] = int(data.shop_levels[iid])
	GameManager.unlocked_districts.clear()
	for district in data.get("unlocked_districts", []):
		if not GameManager.unlocked_districts.has(district):
			GameManager.unlocked_districts.append(district)
	if not GameManager.unlocked_districts.has("cat_main_street"):
		GameManager.unlocked_districts.insert(0, "cat_main_street")
	GameManager.map_size = TownMapLayout.WORLD_SIZE

	var saved := int(data.get("last_saved_unix", 0))
	last_saved_unix = saved
	var elapsed := maxi(0, int(Time.get_unix_time_from_system()) - saved) if saved > 0 else 0
	if GameManager.has_method("apply_runtime_dict"):
		GameManager.call("apply_runtime_dict", data.get("runtime", {}), elapsed)
	TimeWeatherManager.apply_dict(data.get("time_weather", {}))
	RecipeManager.apply_dict(data.get("recipes", {}))
	EventManager.apply_dict(data.get("events", {}))
	QuestManager.apply_dict(data.get("quests", {}))
	_busy = false
	return true


## 仅供玩家明确确认重置时调用。先清理备用槽，避免重启重新捡回旧进度。
func reset_save() -> bool:
	if _busy:
		return false
	for path in [slot_file(TRANSACTION_PATH), slot_file(BACKUP_TEMP_PATH), slot_file(TEMP_PATH), slot_file(BACKUP_PATH), slot_file(SAVE_PATH)]:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			_block("unreadable")
			last_error = "清除存档失败，请检查存储权限后重试。"
			recovery_message = last_error
			return false
	for index in range(40):
		var photo := slot_file("user://snapshot_%02d.webp" % index)
		if FileAccess.file_exists(photo):
			DirAccess.remove_absolute(photo)
	story.clear()
	_extra_fields.clear()
	write_blocked = false
	last_saved_unix = 0
	last_error = ""
	recovery_message = ""
	load_status = "none"
	return true
