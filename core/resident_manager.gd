extends Node

signal resident_added(species: SpeciesData)
signal staff_assignments_changed()

const UNIVERSAL_STAFF_BONUS: float = 0.05

var species_catalog: Dictionary = {}
var residents: Array[SpeciesData] = []
var shop_assignments: Dictionary = {} # building_id -> species_id


func _ready() -> void:
	species_catalog = MvpCatalog.get_all_species()
	# 初始自带 3 只常驻小猫，打开即有烟火气
	for initial_id in ["cat_orange", "cat_ragdoll", "cat_calico"]:
		if species_catalog.has(initial_id):
			var sp: SpeciesData = species_catalog[initial_id] as SpeciesData
			if sp != null:
				residents.append(sp)


func add_resident_by_id(species_id: String) -> SpeciesData:
	if not species_catalog.has(species_id):
		return null
	var data: SpeciesData = species_catalog[species_id] as SpeciesData
	if data == null:
		return null
	residents.append(data)
	resident_added.emit(data)
	return data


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


func assign_staff(building_id: String, species_id: String) -> bool:
	if building_id == "" or species_id == "":
		return false
	if not species_catalog.has(species_id) or not has_collected_species(species_id):
		return false
	# 同一物种同一时间仅驻守一个工作点，自动从旧岗位换岗
	var old_building: String = get_assigned_building_for_species(species_id)
	if old_building != "" and old_building != building_id:
		shop_assignments.erase(old_building)
	shop_assignments[building_id] = species_id
	staff_assignments_changed.emit()
	SaveManager.save_game()
	return true


func unassign_staff(building_id: String) -> void:
	if not shop_assignments.has(building_id):
		return
	shop_assignments.erase(building_id)
	staff_assignments_changed.emit()
	SaveManager.save_game()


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
	var sp: SpeciesData = get_assigned_species(building_id)
	if sp == null:
		return 1.0
	if sp.talent_shop_id == building_id:
		return 1.0 + sp.talent_bonus
	return 1.0 + UNIVERSAL_STAFF_BONUS


func pick_next_stray_species_id(exclude_ids: Array[String] = []) -> String:
	var owned_ids: Dictionary = {}
	for r in residents:
		owned_ids[r.species_id] = true
	for id_key in species_catalog.keys():
		var sid: String = str(id_key)
		if not owned_ids.has(sid) and not (sid in exclude_ids):
			return sid
	for id_key in species_catalog.keys():
		var sid: String = str(id_key)
		if not owned_ids.has(sid):
			return sid
	# 全部收集后优先挑街头未出现的物种，否则随机
	var candidates: Array[String] = []
	for id_key in species_catalog.keys():
		var sid: String = str(id_key)
		if not (sid in exclude_ids):
			candidates.append(sid)
	if not candidates.is_empty():
		return candidates[randi() % candidates.size()]
	var keys: Array = species_catalog.keys()
	return str(keys[randi() % keys.size()])
