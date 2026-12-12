extends Node

## 模块化动物扩展包加载器（自动发现 res://packs/*/*_manifest.gd，按解锁区域动态注册物种、建筑与贴图）

signal pack_unlocked(pack_id: String)
signal pack_registered(pack_id: String)

const PACKS_ROOT: String = "res://packs"
const KNOWN_MANIFEST_PATHS: Array[String] = [
	"res://packs/pack_dogs/dog_pack_manifest.gd",
	"res://packs/pack_capybara/capybara_pack_manifest.gd",
]

var _manifests_by_district: Dictionary = {} # district_id -> RefCounted manifest
var _manifests_by_pack: Dictionary = {} # pack_id -> RefCounted manifest
var _shop_features: Dictionary = {}
var _registered_packs: Dictionary = {} # pack_id -> bool
var _texture_paths: Dictionary = {} # asset_id -> res://...png
var _texture_cache: Dictionary = {} # asset_id -> Texture2D
var _group_chat_lines: Dictionary = {} # animal_group -> Array[String]


func _ready() -> void:
	_discover_manifests()
	sync_unlocked_packs()


func reset_catalogs() -> void:
	_registered_packs.clear()
	_shop_features.clear()
	_texture_paths.clear()
	_texture_cache.clear()
	_group_chat_lines.clear()
	ResidentManager.species_catalog = MvpCatalog.get_all_species()
	GameManager.building_catalog = MvpCatalog.get_all_buildings()


func _discover_manifests() -> void:
	var candidate_paths: Array[String] = []
	for fallback_path in KNOWN_MANIFEST_PATHS:
		if ResourceLoader.exists(fallback_path) and not candidate_paths.has(fallback_path):
			candidate_paths.append(fallback_path)

	var root_dir := DirAccess.open(PACKS_ROOT)
	if root_dir != null:
		root_dir.list_dir_begin()
		var sub_name := root_dir.get_next()
		while sub_name != "":
			if root_dir.current_is_dir() and not sub_name.begins_with("."):
				var sub_path := "%s/%s" % [PACKS_ROOT, sub_name]
				var sub_dir := DirAccess.open(sub_path)
				if sub_dir != null:
					sub_dir.list_dir_begin()
					var file_name := sub_dir.get_next()
					while file_name != "":
						if not sub_dir.current_is_dir() and file_name.ends_with("_manifest.gd"):
							var full_path := "%s/%s" % [sub_path, file_name]
							if not candidate_paths.has(full_path):
								candidate_paths.append(full_path)
						file_name = sub_dir.get_next()
					sub_dir.list_dir_end()
			sub_name = root_dir.get_next()
		root_dir.list_dir_end()

	for manifest_path in candidate_paths:
		_load_manifest(manifest_path)


func _load_manifest(script_path: String) -> void:
	var script_res := load(script_path) as Script
	if script_res == null:
		push_warning("PackLoader: 无法加载扩展包清单 %s" % script_path)
		return
	var manifest: Variant = script_res.new()
	if manifest == null or not manifest.has_method("get_pack_id") or not manifest.has_method("get_district_id"):
		push_warning("PackLoader: 扩展包清单接口不完整 %s" % script_path)
		return
	var pack_id: String = str(manifest.call("get_pack_id"))
	var district_id: String = str(manifest.call("get_district_id"))
	_manifests_by_pack[pack_id] = manifest
	_manifests_by_district[district_id] = manifest


func sync_unlocked_packs() -> void:
	for district_id in GameManager.unlocked_districts:
		register_pack_for_district(district_id)


func sync_unlocked_districts(districts: Array) -> void:
	for entry in districts:
		register_pack_for_district(str(entry))


func register_pack_for_district(district_id: String) -> bool:
	if not _manifests_by_district.has(district_id):
		return false
	var manifest: Object = _manifests_by_district[district_id]
	var pack_id: String = str(manifest.call("get_pack_id"))
	if _registered_packs.get(pack_id, false):
		return true

	if manifest.has_method("get_species"):
		var species_dict: Dictionary = manifest.call("get_species")
		for sid in species_dict.keys():
			var s_data := species_dict[sid] as SpeciesData
			if s_data != null:
				ResidentManager.species_catalog[str(sid)] = s_data

	if manifest.has_method("get_buildings"):
		var building_dict: Dictionary = manifest.call("get_buildings")
		for bid in building_dict.keys():
			var b_data := building_dict[bid] as BuildingData
			if b_data != null:
				GameManager.building_catalog[str(bid)] = b_data

	if manifest.has_method("get_texture_paths"):
		var tex_dict: Dictionary = manifest.call("get_texture_paths")
		for asset_id in tex_dict.keys():
			_texture_paths[str(asset_id)] = str(tex_dict[asset_id])

	if manifest.has_method("get_chat_lines"):
		var chat_dict: Dictionary = manifest.call("get_chat_lines")
		for group_key in chat_dict.keys():
			var key_str: String = str(group_key)
			var lines_raw: Array = chat_dict[group_key]
			var typed_lines: Array[String] = []
			if _group_chat_lines.has(key_str):
				for existing_line in _group_chat_lines[key_str]:
					typed_lines.append(str(existing_line))
			for line in lines_raw:
				var line_str: String = str(line)
				if not typed_lines.has(line_str):
					typed_lines.append(line_str)
			_group_chat_lines[key_str] = typed_lines

	if manifest.has_method("get_shop_features"):
		_shop_features.merge(manifest.call("get_shop_features"), true)
	_registered_packs[pack_id] = true
	pack_registered.emit(pack_id)
	return true


func shop_features(bid: String) -> Dictionary:
	return _shop_features.get(bid, {})


func unlock_dog_park() -> bool:
	return unlock_district("dog_park")


func unlock_capybara_onsen() -> bool:
	return unlock_district("capybara_onsen")


func unlock_district(district_id: String) -> bool:
	if not _manifests_by_district.has(district_id):
		return false
	var manifest: Object = _manifests_by_district[district_id]
	var pack_id: String = str(manifest.call("get_pack_id"))

	if is_district_unlocked(district_id):
		register_pack_for_district(district_id)
		return false

	var rule := TownMapLayout.get_stage_def(district_id)
	if QuestManager.get_mayor_rank_level() < int(rule.get("req_level", 1)):
		return false
	var cost: int = get_district_unlock_cost(district_id)
	if not EconomyManager.spend_coins(cost):
		return false

	GameManager.unlocked_districts.append(district_id)
	register_pack_for_district(district_id)

	if manifest.has_method("get_starter_species_id"):
		var starter_id: String = str(manifest.call("get_starter_species_id"))
		if starter_id != "" and not _has_resident(starter_id):
			ResidentManager.add_resident_by_id(starter_id)

	SaveManager.save_game()
	pack_unlocked.emit(pack_id)
	return true


func is_district_unlocked(district_id: String) -> bool:
	return GameManager.unlocked_districts.has(district_id)


func is_pack_unlocked(pack_id: String) -> bool:
	return bool(_registered_packs.get(pack_id, false))


func get_district_unlock_cost(district_id: String) -> int:
	if not _manifests_by_district.has(district_id):
		return 0
	var manifest: Object = _manifests_by_district[district_id]
	if manifest.has_method("get_unlock_cost"):
		return int(manifest.call("get_unlock_cost"))
	return 0


func get_district_display_name(district_id: String) -> String:
	if not _manifests_by_district.has(district_id):
		return district_id
	var manifest: Object = _manifests_by_district[district_id]
	if manifest.has_method("get_display_name"):
		return str(manifest.call("get_display_name"))
	return district_id


func get_all_district_ids() -> Array[String]:
	var out: Array[String] = []
	for d_key in _manifests_by_district.keys():
		out.append(str(d_key))
	return out


func get_all_pack_ids() -> Array[String]:
	var out: Array[String] = []
	for p_key in _manifests_by_pack.keys():
		out.append(str(p_key))
	return out


func get_unlocked_pack_buildings() -> Array[BuildingData]:
	var out: Array[BuildingData] = []
	var seen: Dictionary = {}
	for pack_id in _registered_packs.keys():
		if not _registered_packs[pack_id]:
			continue
		var manifest: Object = _manifests_by_pack.get(pack_id)
		if manifest != null and manifest.has_method("get_buildings"):
			var b_dict: Dictionary = manifest.call("get_buildings")
			for bid in b_dict.keys():
				var bid_str: String = str(bid)
				if seen.has(bid_str):
					continue
				var b_data: BuildingData = GameManager.building_catalog.get(bid_str) as BuildingData
				if b_data == null:
					b_data = b_dict[bid] as BuildingData
				if b_data != null:
					seen[bid_str] = true
					out.append(b_data)
	return out


func get_unlocked_pack_species() -> Array[SpeciesData]:
	var out: Array[SpeciesData] = []
	for pack_id in _registered_packs.keys():
		if not _registered_packs[pack_id]:
			continue
		var manifest: Object = _manifests_by_pack.get(pack_id)
		if manifest != null and manifest.has_method("get_species"):
			var s_dict: Dictionary = manifest.call("get_species")
			for sid in s_dict.keys():
				var s_data := s_dict[sid] as SpeciesData
				if s_data != null:
					out.append(s_data)
	return out


func get_texture_path(asset_id: String) -> String:
	if _texture_paths.has(asset_id):
		return str(_texture_paths[asset_id])
	return ""


func get_texture(asset_id: String) -> Texture2D:
	if _texture_cache.has(asset_id):
		return _texture_cache[asset_id] as Texture2D
	var path: String = get_texture_path(asset_id)
	if path == "" or not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex != null:
		_texture_cache[asset_id] = tex
	return tex


func get_chat_lines(animal_group: String) -> Array[String]:
	var out: Array[String] = []
	if _group_chat_lines.has(animal_group):
		for line in _group_chat_lines[animal_group]:
			out.append(str(line))
	return out


func _has_resident(species_id: String) -> bool:
	for s in ResidentManager.residents:
		if s.species_id == species_id:
			return true
	return false
