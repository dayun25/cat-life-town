extends RefCounted

const Books := preload("res://data/resident_stories.gd")
const KEY := "resident_stories"
const LEVELS := [1, 3, 5]


# 读档时先保留已选路线，未选择的居民按 UID 取固定性格，不消耗随机数。
static func restored_trait(uid: String) -> String:
	var saved: Variant = _record(uid)
	if saved is Dictionary and not saved.is_empty():
		return saved.trait_id
	return ResidentManager.TRAIT_ORDER[uid.hash() % ResidentManager.TRAIT_ORDER.size()]


static func progress(inst: ResidentInstance) -> Dictionary:
	var saved: Variant = _record(inst.uid)
	if saved != null:
		return saved
	var trait_id := inst.trait_id
	if not Books.BOOKS.has(trait_id):
		trait_id = restored_trait(inst.uid)
	return {"trait_id": trait_id, "heard": 0, "choice": -1}


# null 表示尚未选择，空字典表示记录异常，不允许覆盖。
static func _record(uid: String) -> Variant:
	var slots: Variant = SaveManager.story.get(KEY, {})
	if not slots is Dictionary:
		return {}
	var residents: Variant = slots.get(str(SaveManager.slot), {})
	if not residents is Dictionary:
		return {}
	if not residents.has(uid):
		return null
	var saved: Variant = residents[uid]
	if not saved is Dictionary or not Books.BOOKS.has(saved.get("trait_id")):
		return {}
	# JSON 数字读回为浮点，拒绝小数、字符串或越界记录。
	if not _whole(saved.get("heard"), 1, 3) or not _whole(saved.get("choice"), 0, 1):
		return {}
	return {"trait_id": saved.trait_id, "heard": int(saved.heard), "choice": int(saved.choice)}


static func _whole(value: Variant, low: int, high: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low and value <= high and value == int(value)


# chapter 从 1 开始。重读不进入写入路径，也不允许用新选择覆盖第一章。
static func finish(inst: ResidentInstance, slot: int, chapter: int, choice := -1) -> String:
	if slot != SaveManager.slot or inst == null or inst.uid.is_empty() or ResidentManager.get_instance_by_uid(inst.uid) != inst:
		return "居民已离开，请重新打开故事"
	if SaveManager.write_blocked:
		return "当前存档受保护，暂时无法记录"
	var state := progress(inst)
	if state.is_empty() or chapter < 1 or chapter > LEVELS.size() or chapter != state.heard + 1 or inst.bond_level < LEVELS[chapter - 1]:
		return "请按顺序听故事，留意好感等级"
	if chapter == 1:
		if choice not in [0, 1]:
			return "请选择一种回应"
		state.choice = choice
	elif choice != -1:
		return "第一章的回应已记录"
	state.heard = chapter
	var candidate := SaveManager._snapshot()
	var slots: Dictionary = candidate.story.get(KEY, {})
	var residents: Dictionary = slots.get(str(slot), {})
	residents[inst.uid] = state
	slots[str(slot)] = residents
	candidate.story[KEY] = slots
	if not SaveManager.save_transaction(candidate):
		return "没能保存，请再试一次"
	SaveManager.story[KEY] = slots
	return ""
