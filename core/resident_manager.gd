extends Node

signal resident_added(species: SpeciesData)
signal staff_assignments_changed()
signal resident_instances_changed()
signal manual_assignment_changed()
signal cat_rescued(uid: String)
signal resident_fed(uid: String)

const UNIVERSAL_STAFF_BONUS: float = 0.05
const BASE_HOUSING_CAPACITY: int = 6
const CAT_HOUSE_BEDS: int = 4
const STAMINA_DRAIN_PER_MIN: float = 1.2
const STAMINA_REST_PER_MIN: float = 4.0
const MOOD_REST_PER_MIN: float = 2.0
const MOOD_TIRED_DRAIN_PER_MIN: float = 0.6
const TIRED_STAMINA_THRESHOLD: float = 30.0
const FEED_STAMINA_GAIN: float = 20.0
const FEED_MOOD_GAIN: float = 25.0
const FEED_WORK_EXP_BASE: int = 20
const FEED_BOND_EXP_BASE: int = 16
const LUCKY_ROLL_CHANCE: float = 0.15

const Stories := preload("res://core/resident_stories.gd")
const TRAIT_ORDER: Array[String] = [
	"trait_social",
	"trait_neat",
	"trait_foodie",
	"trait_lucky",
	"trait_chill",
]

const TRAIT_DEFS: Dictionary = {
	"trait_social": {
		"id": "trait_social",
		"name": "社牛小话痨",
		"desc": "所在店铺客流与小费 +10%",
		"chat_line": "老板今天鱼真鲜！",
		"color": Color("#EE8759"),
	},
	"trait_neat": {
		"id": "trait_neat",
		"name": "强迫症洁癖",
		"desc": "体力消耗 -20%，洗护屋效率额外 +10%",
		"chat_line": "爪子擦得亮晶晶~",
		"color": Color("#5DA9A3"),
	},
	"trait_foodie": {
		"id": "trait_foodie",
		"name": "顶级干饭王",
		"desc": "喂食鲜食获得好感与工作经验 ×1.5",
		"chat_line": "下一顿吃三文鱼吗？",
		"color": Color("#E6914B"),
	},
	"trait_lucky": {
		"id": "trait_lucky",
		"name": "招财肉垫",
		"desc": "每次营业结算有 15% 概率爆双倍金币",
		"chat_line": "喵呜，掉小鱼干啦！",
		"color": Color("#D99B26"),
	},
	"trait_chill": {
		"id": "trait_chill",
		"name": "佛系躺平猫",
		"desc": "心情永不低于 70，休息回体速度 +40%",
		"chat_line": "晒太阳真舒服呀…",
		"color": Color("#6BB88A"),
	},
}

const STARTER_PROFILES: Array[Dictionary] = [
	{"species_id": "cat_orange", "nickname": "大橘座", "trait_id": "trait_social"},
	{"species_id": "cat_ragdoll", "nickname": "奶糖", "trait_id": "trait_neat"},
	{"species_id": "cat_calico", "nickname": "花卷", "trait_id": "trait_lucky"},
]

const NICKNAME_POOLS: Dictionary = {
	"capybara_yuzu": ["小柚", "柚子茶", "暖暖"],
	"capybara_onsen": ["汤圆君", "云朵", "清泉"],
	"cat_orange": ["大橘座", "橘宝", "蜜柑", "胖橘", "小橙子"],
	"cat_ragdoll": ["奶糖", "棉花糖", "糯米团", "泡芙", "云朵"],
	"cat_calico": ["花卷", "布丁", "团子", "芝麻糊", "糖葫芦"],
	"cat_tuxedo": ["奥利奥", "煤球", "燕尾", "小绅士", "豆包"],
	"cat_bsh": ["蓝莓", "雾雾", "汤圆", "毛球", "灰灰"],
	"cat_ash": ["虎子", "斑斑", "小灰", "栗子", "银团"],
	"dog_corgi": ["小短腿", "吐司", "薯条", "肉松", "蛋挞"],
	"dog_shiba": ["柴宝", "豆柴", "阿黄", "烤红薯", "年糕"],
}

const FALLBACK_NICKNAMES: Array[String] = [
	"小团子", "糯米", "布丁", "球球", "麻薯", "奶昔", "核桃", "小鱼干",
]

var species_catalog: Dictionary = {}
var residents: Array[SpeciesData] = []
var resident_instances: Array[ResidentInstance] = []
var shop_assignments: Dictionary = {} # building_id -> species_id

var _next_uid_seq: int = 1


func _ready() -> void:
	species_catalog = MvpCatalog.get_all_species()
	_init_starter_residents()


func _init_starter_residents() -> void:
	residents.clear()
	resident_instances.clear()
	shop_assignments.clear()
	_next_uid_seq = 1
	# 初始自带 3 只常驻小猫，赋予温馨昵称与不同初始性格特质
	for profile in STARTER_PROFILES:
		var initial_id: String = str(profile["species_id"])
		if species_catalog.has(initial_id):
			var sp: SpeciesData = species_catalog[initial_id] as SpeciesData
			if sp != null:
				residents.append(sp)
				var inst: ResidentInstance = _create_instance(
					initial_id,
					str(profile["nickname"]),
					str(profile["trait_id"])
				)
				resident_instances.append(inst)


func _allocate_uid() -> String:
	var uid_str: String = "res_%04d" % _next_uid_seq
	_next_uid_seq += 1
	return uid_str


func _pick_default_nickname(species_id: String) -> String:
	var used: Dictionary = {}
	for inst in resident_instances:
		used[inst.nickname] = true

	var pool_raw: Variant = NICKNAME_POOLS.get(species_id, [])
	if typeof(pool_raw) == TYPE_ARRAY:
		var pool: Array = pool_raw as Array
		for raw_name in pool:
			var candidate: String = str(raw_name)
			if not used.has(candidate):
				return candidate

	for fallback_name in FALLBACK_NICKNAMES:
		if not used.has(fallback_name):
			return fallback_name

	var sp: SpeciesData = species_catalog.get(species_id) as SpeciesData
	var base_name: String = sp.display_name if sp != null else "小猫"
	return "%s%d号" % [base_name, _next_uid_seq]


func _pick_random_trait_id() -> String:
	return TRAIT_ORDER[randi() % TRAIT_ORDER.size()]


func _create_instance(species_id: String, forced_nickname: String = "", forced_trait: String = "", restoring := false) -> ResidentInstance:
	var inst := ResidentInstance.new()
	inst.uid = _allocate_uid()
	inst.species_id = species_id
	inst.nickname = forced_nickname if not forced_nickname.is_empty() else _pick_default_nickname(species_id)
	if TRAIT_DEFS.has(forced_trait):
		inst.trait_id = forced_trait
	else:
		inst.trait_id = Stories.restored_trait(inst.uid) if restoring else _pick_random_trait_id()
	inst.level = 1
	inst.exp = 0
	inst.bond_level = 1
	inst.bond_exp = 0
	inst.stamina = 100.0
	inst.mood = 100.0
	inst.accessory_id = ""
	inst.assigned_building_id = ""
	return inst


func ensure_instances_synced() -> void:
	# 兼容外部直接修改 residents / shop_assignments（例如旧版 SaveManager 加载流程）
	var species_aligned: bool = residents.size() == resident_instances.size()
	if species_aligned:
		for i in range(residents.size()):
			if residents[i].species_id != resident_instances[i].species_id:
				species_aligned = false
				break

	if not species_aligned:
		var old_by_species: Dictionary = {} # species_id -> Array[ResidentInstance]
		for inst in resident_instances:
			if not old_by_species.has(inst.species_id):
				old_by_species[inst.species_id] = []
			(old_by_species[inst.species_id] as Array).append(inst)

		var rebuilt: Array[ResidentInstance] = []
		for sp in residents:
			var sid: String = sp.species_id
			var bucket: Array = old_by_species.get(sid, []) as Array
			if not bucket.is_empty():
				var reused: ResidentInstance = bucket.pop_front() as ResidentInstance
				rebuilt.append(reused)
			else:
				rebuilt.append(_create_instance(sid))
		resident_instances = rebuilt

	# 校验 shop_assignments 与实例 assigned_building_id 的一致性
	var active_by_bid: Dictionary = {}
	for inst in resident_instances:
		if inst.assigned_building_id != "":
			if shop_assignments.has(inst.assigned_building_id) and str(shop_assignments[inst.assigned_building_id]) == inst.species_id:
				active_by_bid[inst.assigned_building_id] = inst
			else:
				inst.assigned_building_id = ""

	for bid_key in shop_assignments.keys():
		var bid: String = str(bid_key)
		if active_by_bid.has(bid):
			continue
		var sid: String = str(shop_assignments[bid_key])
		var chosen: ResidentInstance = _find_best_unassigned_instance(sid)
		if chosen == null:
			chosen = get_instance_for_species(sid)
		if chosen != null:
			chosen.assigned_building_id = bid
			active_by_bid[bid] = chosen


func _find_best_unassigned_instance(species_id: String) -> ResidentInstance:
	var best: ResidentInstance = null
	for inst in resident_instances:
		if inst.species_id == species_id and inst.assigned_building_id == "":
			if best == null or inst.stamina > best.stamina:
				best = inst
	return best


func add_resident_by_id(species_id: String, accessory_id: String = "", rescued: bool = false) -> SpeciesData:
	ensure_instances_synced()
	if not species_catalog.has(species_id):
		return null
	var data: SpeciesData = species_catalog[species_id] as SpeciesData
	if data == null:
		return null
	residents.append(data)
	var inst: ResidentInstance = _create_instance(species_id)
	inst.accessory_id = accessory_id
	resident_instances.append(inst)
	resident_added.emit(data)
	if rescued and data.animal_group == "cat":
		cat_rescued.emit(inst.uid)
	resident_instances_changed.emit()
	return data


func get_resident_count() -> int:
	ensure_instances_synced()
	return resident_instances.size()


func get_housing_capacity(placed_buildings: Array) -> int:
	var cat_house_count: int = 0
	for entry in placed_buildings:
		if typeof(entry) == TYPE_DICTIONARY:
			var d: Dictionary = entry as Dictionary
			if str(d.get("building_id", "")) == "housing_cat_house":
				cat_house_count += 1
		elif typeof(entry) == TYPE_STRING and str(entry) == "housing_cat_house":
			cat_house_count += 1
	return BASE_HOUSING_CAPACITY + CAT_HOUSE_BEDS * cat_house_count


func has_housing_rest_bonus(placed_buildings: Array) -> bool:
	var beds := get_housing_capacity(placed_buildings)
	return beds > BASE_HOUSING_CAPACITY and residents.size() <= beds


func has_collected_species(species_id: String) -> bool:
	for r in residents:
		if r.species_id == species_id:
			return true
	return false


func get_species_count(species_id: String) -> int:
	var count: int = 0
	for r in residents:
		if r.species_id == species_id:
			count += 1
	return count


func get_collected_species_count() -> int:
	var seen: Dictionary = {}
	for r in residents:
		seen[r.species_id] = true
	return seen.size()


func get_instance_by_uid(uid: String) -> ResidentInstance:
	ensure_instances_synced()
	for inst in resident_instances:
		if inst.uid == uid:
			return inst
	return null


func get_instance_for_species(species_id: String) -> ResidentInstance:
	ensure_instances_synced()
	for inst in resident_instances:
		if inst.species_id == species_id:
			return inst
	return null


func get_instances_for_species(species_id: String) -> Array[ResidentInstance]:
	ensure_instances_synced()
	var result: Array[ResidentInstance] = []
	for inst in resident_instances:
		if inst.species_id == species_id:
			result.append(inst)
	return result


func get_assigned_instance(building_id: String) -> ResidentInstance:
	ensure_instances_synced()
	for inst in resident_instances:
		if inst.assigned_building_id == building_id:
			return inst
	if shop_assignments.has(building_id):
		var sid: String = str(shop_assignments[building_id])
		var fallback: ResidentInstance = get_instance_for_species(sid)
		if fallback != null:
			fallback.assigned_building_id = building_id
			return fallback
	return null


func get_trait_def(trait_id: String) -> Dictionary:
	if TRAIT_DEFS.has(trait_id):
		return (TRAIT_DEFS[trait_id] as Dictionary).duplicate()
	return {}


func get_trait_name(trait_id: String) -> String:
	if TRAIT_DEFS.has(trait_id):
		return str((TRAIT_DEFS[trait_id] as Dictionary).get("name", ""))
	return ""


func get_trait_desc(trait_id: String) -> String:
	if TRAIT_DEFS.has(trait_id):
		return str((TRAIT_DEFS[trait_id] as Dictionary).get("desc", ""))
	return ""


func get_trait_chat_line(trait_id: String) -> String:
	if TRAIT_DEFS.has(trait_id):
		return str((TRAIT_DEFS[trait_id] as Dictionary).get("chat_line", ""))
	return ""


func assign_staff(building_id: String, species_id: String) -> bool:
	ensure_instances_synced()
	if not GameManager.is_work_site(building_id) or species_id.is_empty():
		return false
	if not species_catalog.has(species_id) or not has_collected_species(species_id):
		return false

	# 同一物种按旧接口派驻时，优先复用该物种当前已上岗的个体，否则挑体力最充沛的空闲个体
	var target_inst: ResidentInstance = null
	var old_building: String = get_assigned_building_for_species(species_id)
	if old_building == building_id:
		return false
	if old_building != "":
		target_inst = get_assigned_instance(old_building)
	if target_inst == null or target_inst.species_id != species_id:
		target_inst = _find_best_unassigned_instance(species_id)
	if target_inst == null:
		target_inst = get_instance_for_species(species_id)

	if old_building != "" and old_building != building_id:
		shop_assignments.erase(old_building)

	# 清除目标岗位原驻守个体
	for inst in resident_instances:
		if inst.assigned_building_id == building_id and inst != target_inst:
			inst.assigned_building_id = ""

	if target_inst != null:
		target_inst.assigned_building_id = building_id

	shop_assignments[building_id] = species_id
	manual_assignment_changed.emit()
	staff_assignments_changed.emit()
	resident_instances_changed.emit()
	if SaveManager != null:
		SaveManager.save_game()
	return true


func assign_instance(building_id: String, uid: String) -> bool:
	ensure_instances_synced()
	if not GameManager.is_work_site(building_id) or uid.is_empty():
		return false
	var target_inst: ResidentInstance = get_instance_by_uid(uid)
	if target_inst == null or not species_catalog.has(target_inst.species_id):
		return false

	var prev_bid: String = target_inst.assigned_building_id
	if prev_bid == building_id:
		return false
	if prev_bid != "" and prev_bid != building_id:
		shop_assignments.erase(prev_bid)

	for inst in resident_instances:
		if inst.assigned_building_id == building_id and inst != target_inst:
			inst.assigned_building_id = ""

	target_inst.assigned_building_id = building_id
	shop_assignments[building_id] = target_inst.species_id
	manual_assignment_changed.emit()
	staff_assignments_changed.emit()
	resident_instances_changed.emit()
	if SaveManager != null:
		SaveManager.save_game()
	return true


func unassign_staff(building_id: String, manual: bool = true) -> void:
	ensure_instances_synced()
	var changed: bool = false
	if shop_assignments.has(building_id):
		shop_assignments.erase(building_id)
		changed = true
	for inst in resident_instances:
		if inst.assigned_building_id == building_id:
			inst.assigned_building_id = ""
			changed = true
	if not changed:
		return
	if manual:
		manual_assignment_changed.emit()
	staff_assignments_changed.emit()
	resident_instances_changed.emit()
	if manual and SaveManager != null:
		SaveManager.save_game()


func unassign_instance(uid: String) -> bool:
	ensure_instances_synced()
	var inst: ResidentInstance = get_instance_by_uid(uid)
	if inst == null or inst.assigned_building_id == "":
		return false
	unassign_staff(inst.assigned_building_id)
	return true


func get_assigned_species(building_id: String) -> SpeciesData:
	if not shop_assignments.has(building_id):
		return null
	var sid: String = str(shop_assignments[building_id])
	if not species_catalog.has(sid):
		return null
	return species_catalog[sid] as SpeciesData


func get_assigned_building_for_species(species_id: String) -> String:
	for bid_key in shop_assignments.keys():
		if str(shop_assignments[bid_key]) == species_id:
			return str(bid_key)
	return ""


func get_shop_talent_multiplier(building_id: String) -> float:
	ensure_instances_synced()
	var sp: SpeciesData = get_assigned_species(building_id)
	if sp == null:
		return 1.0
	var base_bonus: float = sp.talent_bonus if sp.talent_shop_id == building_id.get_slice("#", 0) else UNIVERSAL_STAFF_BONUS
	var inst: ResidentInstance = get_assigned_instance(building_id)
	var total_bonus: float = base_bonus
	if inst != null:
		total_bonus += inst.get_level_bonus()
		total_bonus += float(inst.bond_level - 1) * 0.03
		if inst.mood < 50.0:
			total_bonus *= 0.8
		if inst.trait_id == "trait_social":
			total_bonus += 0.10
		if inst.trait_id == "trait_neat" and building_id.get_slice("#", 0) == "shop_grooming":
			total_bonus += 0.10
		if inst.stamina <= TIRED_STAMINA_THRESHOLD:
			total_bonus *= 0.5
	return 1.0 + total_bonus


func roll_lucky_bonus_multiplier(building_id: String) -> float:
	var inst: ResidentInstance = get_assigned_instance(building_id)
	if inst == null or inst.trait_id != "trait_lucky":
		return 1.0
	if randf() < LUCKY_ROLL_CHANCE:
		return 2.0
	return 1.0


func rename_resident(uid: String, new_name: String) -> bool:
	ensure_instances_synced()
	var clean: String = new_name.strip_edges()
	if clean.is_empty():
		return false
	if clean.length() > 12:
		clean = clean.substr(0, 12)
	var inst: ResidentInstance = get_instance_by_uid(uid)
	if inst == null:
		return false
	inst.nickname = clean
	resident_instances_changed.emit()
	if SaveManager != null:
		SaveManager.save_game()
	return true


func _apply_work_exp_to_instance(inst: ResidentInstance, amount: int) -> bool:
	if inst == null or amount <= 0:
		return false
	var leveled_up: bool = false
	inst.exp += amount
	while inst.level < ResidentInstance.MAX_LEVEL:
		var need: int = inst.get_exp_to_next_level()
		if need <= 0 or inst.exp < need:
			break
		inst.exp -= need
		inst.level += 1
		leveled_up = true
	if inst.level >= ResidentInstance.MAX_LEVEL:
		inst.exp = 0
	return leveled_up


func _apply_bond_exp_to_instance(inst: ResidentInstance, amount: int) -> bool:
	if inst == null or amount <= 0:
		return false
	var leveled_up: bool = false
	inst.bond_exp += amount
	while inst.bond_level < ResidentInstance.MAX_BOND_LEVEL:
		var need: int = inst.get_bond_exp_to_next_level()
		if need <= 0 or inst.bond_exp < need:
			break
		inst.bond_exp -= need
		inst.bond_level += 1
		leveled_up = true
	if inst.bond_level >= ResidentInstance.MAX_BOND_LEVEL:
		inst.bond_exp = 0
	return leveled_up


func grant_work_exp(building_id: String, amount: int) -> bool:
	ensure_instances_synced()
	if amount <= 0:
		return false
	var inst: ResidentInstance = get_assigned_instance(building_id)
	if inst == null:
		return false
	var leveled_up: bool = _apply_work_exp_to_instance(inst, amount)
	resident_instances_changed.emit()
	if leveled_up:
		staff_assignments_changed.emit()
	return true


func feed_resident(uid: String, fish_cost: int = 1) -> Dictionary:
	ensure_instances_synced()
	var inst: ResidentInstance = get_instance_by_uid(uid)
	if inst == null:
		return {"ok": false, "message": "未找到该居民"}

	var cost: int = maxi(0, fish_cost)
	if cost > 0:
		if EconomyManager == null or not EconomyManager.spend_fish(cost):
			return {"ok": false, "message": "鲜鱼不足，去钓鱼码头钓几条小鱼吧~"}

	var was_tired: bool = inst.is_tired()
	inst.mood = clampf(inst.mood + FEED_MOOD_GAIN, 0.0, 100.0)
	inst.stamina = clampf(inst.stamina + FEED_STAMINA_GAIN, 0.0, 100.0)
	if inst.trait_id == "trait_chill":
		inst.mood = maxf(inst.mood, 70.0)

	var is_foodie: bool = inst.trait_id == "trait_foodie"
	var exp_mult: float = 1.5 if is_foodie else 1.0
	var work_exp_gain: int = int(round(float(FEED_WORK_EXP_BASE) * exp_mult))
	var bond_exp_gain: int = int(round(float(FEED_BOND_EXP_BASE) * exp_mult))

	var leveled_up: bool = _apply_work_exp_to_instance(inst, work_exp_gain)
	var bond_leveled_up: bool = _apply_bond_exp_to_instance(inst, bond_exp_gain)

	resident_instances_changed.emit()
	resident_fed.emit(uid)
	if leveled_up or (was_tired and not inst.is_tired()):
		staff_assignments_changed.emit()
	if SaveManager != null:
		SaveManager.save_game()

	var msg_parts: Array[String] = [
		"「%s」吃得香喷喷！心情 +25、体力 +20" % inst.nickname,
	]
	if is_foodie:
		msg_parts.append("干饭王经验×1.5")
	if leveled_up:
		msg_parts.append("升至 Lv.%d!" % inst.level)
	if bond_leveled_up:
		msg_parts.append("好感升至 %d♥!" % inst.bond_level)

	return {
		"ok": true,
		"uid": inst.uid,
		"message": " · ".join(msg_parts),
		"stamina": inst.stamina,
		"mood": inst.mood,
		"exp_gained": work_exp_gain,
		"bond_exp_gained": bond_exp_gain,
		"leveled_up": leveled_up,
		"level": inst.level,
		"bond_leveled_up": bond_leveled_up,
		"bond_level": inst.bond_level,
		"foodie_bonus": is_foodie,
	}


func tick_stamina(delta_sec: float, has_housing_bonus: bool = false, rest_multiplier: float = 1.0) -> void:
	ensure_instances_synced()
	if delta_sec <= 0.0 or resident_instances.is_empty():
		return

	var any_changed: bool = false
	var tired_state_flipped: bool = false

	for inst in resident_instances:
		var prev_stamina: float = inst.stamina
		var prev_mood: float = inst.mood
		var was_tired: bool = inst.is_tired()

		if inst.assigned_building_id != "":
			var drain: float = (STAMINA_DRAIN_PER_MIN / 60.0) * delta_sec
			if inst.trait_id == "trait_neat":
				drain *= 0.8
			inst.stamina = clampf(inst.stamina - drain, 0.0, 100.0)
			if inst.stamina <= TIRED_STAMINA_THRESHOLD:
				inst.mood = clampf(inst.mood - (MOOD_TIRED_DRAIN_PER_MIN / 60.0) * delta_sec, 20.0, 100.0)
		else:
			var regen: float = (STAMINA_REST_PER_MIN / 60.0) * delta_sec * rest_multiplier
			if has_housing_bonus:
				regen *= 2.0
			if inst.trait_id == "trait_chill":
				regen *= 1.4
			inst.stamina = clampf(inst.stamina + regen, 0.0, 100.0)
			inst.mood = clampf(inst.mood + (MOOD_REST_PER_MIN / 60.0) * delta_sec * rest_multiplier, 0.0, 100.0)

		if inst.trait_id == "trait_chill":
			inst.mood = maxf(inst.mood, 70.0)

		if absf(inst.stamina - prev_stamina) > 0.0001 or absf(inst.mood - prev_mood) > 0.0001:
			any_changed = true
		if inst.assigned_building_id != "" and was_tired != inst.is_tired():
			tired_state_flipped = true

	if any_changed:
		resident_instances_changed.emit()
	if tired_state_flipped:
		staff_assignments_changed.emit()


func to_dict() -> Dictionary:
	ensure_instances_synced()
	var serialized: Array[Dictionary] = []
	for inst in resident_instances:
		serialized.append(inst.to_dict())
	return {
		"next_uid_seq": _next_uid_seq,
		"instances": serialized,
		"shop_assignments": shop_assignments.duplicate(),
	}


func apply_dict(data: Dictionary, fallback_species_ids: Array = [], fallback_assignments: Dictionary = {}) -> void:
	var raw_instances_var: Variant = data.get("instances", [])
	var raw_instances: Array = raw_instances_var as Array if typeof(raw_instances_var) == TYPE_ARRAY else []

	if not raw_instances.is_empty():
		residents.clear()
		resident_instances.clear()
		shop_assignments.clear()
		_next_uid_seq = maxi(1, int(data.get("next_uid_seq", 1)))

		for item in raw_instances:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var inst: ResidentInstance = ResidentInstance.from_dict(item as Dictionary)
			if not species_catalog.has(inst.species_id):
				continue
			var sp: SpeciesData = species_catalog[inst.species_id] as SpeciesData
			if sp == null:
				continue
			if inst.uid.is_empty():
				inst.uid = _allocate_uid()
			else:
				_sync_uid_seq_from_uid(inst.uid)
			if inst.nickname.is_empty():
				inst.nickname = _pick_default_nickname(inst.species_id)
			if not TRAIT_DEFS.has(inst.trait_id):
				inst.trait_id = Stories.restored_trait(inst.uid)
			residents.append(sp)
			resident_instances.append(inst)
			if not inst.assigned_building_id.is_empty():
				shop_assignments[inst.assigned_building_id] = inst.species_id

		var saved_assign_var: Variant = data.get("shop_assignments", fallback_assignments)
		if typeof(saved_assign_var) == TYPE_DICTIONARY:
			var saved_assign: Dictionary = saved_assign_var as Dictionary
			for bid_key in saved_assign.keys():
				var bid: String = str(bid_key)
				if shop_assignments.has(bid):
					continue
				var sid: String = str(saved_assign[bid_key])
				var chosen: ResidentInstance = _find_best_unassigned_instance(sid)
				if chosen != null:
					chosen.assigned_building_id = bid
					shop_assignments[bid] = sid

		staff_assignments_changed.emit()
		resident_instances_changed.emit()
		return

	# v1 旧档平滑迁移路径：从 fallback_species_ids / data["residents"] 生成独立个体档案
	var species_source: Array = fallback_species_ids
	if species_source.is_empty():
		var raw_res: Variant = data.get("residents", [])
		if typeof(raw_res) == TYPE_ARRAY:
			species_source = raw_res as Array

	if not species_source.is_empty():
		residents.clear()
		resident_instances.clear()
		shop_assignments.clear()
		_next_uid_seq = 1

		var starter_used: Dictionary = {}
		for raw_sid in species_source:
			var sid: String = str(raw_sid)
			if not species_catalog.has(sid):
				continue
			var sp: SpeciesData = species_catalog[sid] as SpeciesData
			if sp == null:
				continue
			residents.append(sp)
			var forced_name: String = ""
			var forced_trait: String = ""
			if not starter_used.has(sid):
				for profile in STARTER_PROFILES:
					if str(profile["species_id"]) == sid:
						forced_name = str(profile["nickname"])
						forced_trait = str(profile["trait_id"])
						starter_used[sid] = true
						break
			resident_instances.append(_create_instance(sid, forced_name, forced_trait, true))

		var assign_source: Dictionary = fallback_assignments
		if assign_source.is_empty():
			var raw_assign: Variant = data.get("shop_assignments", {})
			if typeof(raw_assign) == TYPE_DICTIONARY:
				assign_source = raw_assign as Dictionary

		for bid_key in assign_source.keys():
			var bid: String = str(bid_key)
			var sid: String = str(assign_source[bid_key])
			if not species_catalog.has(sid):
				continue
			var chosen: ResidentInstance = _find_best_unassigned_instance(sid)
			if chosen == null:
				chosen = get_instance_for_species(sid)
			if chosen != null:
				chosen.assigned_building_id = bid
				shop_assignments[bid] = sid

		staff_assignments_changed.emit()
		resident_instances_changed.emit()


func _sync_uid_seq_from_uid(uid_str: String) -> void:
	if uid_str.begins_with("res_"):
		var num_part: String = uid_str.substr(4)
		if num_part.is_valid_int():
			_next_uid_seq = maxi(_next_uid_seq, int(num_part) + 1)


func pick_next_stray_species_id(exclude_ids: Array[String] = []) -> String:
	var cats: Array[String] = []
	var new_cats: Array[String] = []
	for key in species_catalog:
		var species := species_catalog[key] as SpeciesData
		if species.animal_group != "cat" or key in exclude_ids:
			continue
		cats.append(key)
		if not has_collected_species(key):
			new_cats.append(key)
	if cats.is_empty():
		return pick_next_stray_species_id() if not exclude_ids.is_empty() else ""
	# 雨中奇遇优先带来尚未见过的稀有花色；收齐后也能再次碰见。
	if EventManager != null and EventManager.get_active_event().get("id", "") == "rainy_rare_stray":
		var rare: Array[String] = []
		for sid in cats if new_cats.is_empty() else new_cats:
			if sid in ["cat_bsh", "cat_ash"]:
				rare.append(sid)
		if not rare.is_empty():
			return rare.pick_random()
	return cats.pick_random() if new_cats.is_empty() else new_cats[0]
