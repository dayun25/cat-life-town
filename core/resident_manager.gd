extends Node

signal resident_added(species: SpeciesData)

var species_catalog: Dictionary = {}
var residents: Array[SpeciesData] = []


func _ready() -> void:
	species_catalog = MvpCatalog.get_all_species()
	# 初始自带 3 只常驻小猫，打开即有烟火气
	for initial_id in ["cat_orange", "cat_ragdoll", "cat_calico"]:
		if species_catalog.has(initial_id):
			residents.append(species_catalog[initial_id])


func add_resident_by_id(species_id: String) -> SpeciesData:
	if not species_catalog.has(species_id):
		return null
	var data: SpeciesData = species_catalog[species_id]
	residents.append(data)
	resident_added.emit(data)
	return data


func pick_next_stray_species_id() -> String:
	var owned_ids: Dictionary = {}
	for r in residents:
		owned_ids[r.species_id] = true
	for id in species_catalog.keys():
		if not owned_ids.has(id):
			return id
	# 全部收集后随机再领养一只
	var keys := species_catalog.keys()
	return keys[randi() % keys.size()]
