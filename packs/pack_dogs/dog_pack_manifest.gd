class_name DogPackManifest
extends RefCounted

## 《狗狗公园区》动物扩展包清单（完全隔离于 packs/pack_dogs/，零核心硬编码）

const PACK_ID: String = "pack_dogs"
const DISTRICT_ID: String = "dog_park"
const DISPLAY_NAME: String = "汪汪公园区"
const UNLOCK_COST: int = 350
const STARTER_SPECIES_ID: String = "dog_corgi"


func get_pack_id() -> String:
	return PACK_ID


func get_district_id() -> String:
	return DISTRICT_ID


func get_display_name() -> String:
	return DISPLAY_NAME


func get_unlock_cost() -> int:
	return UNLOCK_COST


func get_starter_species_id() -> String:
	return STARTER_SPECIES_ID


func get_species() -> Dictionary:
	var result: Dictionary = {}

	var corgi := SpeciesData.new()
	corgi.species_id = "dog_corgi"
	corgi.animal_group = "dog"
	corgi.display_name = "柯基"
	corgi.primary_color = Color("#E99F52")
	corgi.secondary_color = Color("#FFF7EB")
	corgi.accent_color = Color("#D48136")
	corgi.favorite_tags = ["grilled_bone", "chicken", "meat_jerky"]
	corgi.disliked_tags = []
	corgi.patience_multiplier = 0.85
	corgi.dislike_reaction = "whine_paw"
	corgi.talent_shop_id = "shop_dog_bbq"
	corgi.talent_bonus = 0.20
	result[corgi.species_id] = corgi

	var shiba := SpeciesData.new()
	shiba.species_id = "dog_shiba"
	shiba.animal_group = "dog"
	shiba.display_name = "柴犬"
	shiba.primary_color = Color("#DC8B42")
	shiba.secondary_color = Color("#FFF4DE")
	shiba.accent_color = Color("#C2702B")
	shiba.favorite_tags = ["meat_jerky", "grilled_bone", "fish"]
	shiba.disliked_tags = []
	shiba.patience_multiplier = 0.90
	shiba.dislike_reaction = "turn_head"
	shiba.talent_shop_id = "shop_grilled_fish"
	shiba.talent_bonus = 0.15
	result[shiba.species_id] = shiba

	return result


func get_buildings() -> Dictionary:
	var result: Dictionary = {}

	var bbq := BuildingData.new()
	bbq.building_id = "shop_dog_bbq"
	bbq.display_name = "汪汪大骨头烧烤摊"
	bbq.category = "shop"
	bbq.footprint = Vector2i(2, 2)
	bbq.build_cost = 260
	bbq.coins_per_minute = 22.0
	bbq.fish_per_minute = 0.0
	bbq.base_color = Color("#F2D9B8")
	bbq.roof_color = Color("#DC6B45")
	bbq.district_id = DISTRICT_ID
	bbq.minigame_scene_path = "res://packs/pack_dogs/minigames/dog_bbq_stall/dog_bbq_stall.tscn"
	result[bbq.building_id] = bbq

	return result


func get_texture_paths() -> Dictionary:
	return {
		"dog_corgi": "res://packs/pack_dogs/assets/dog_corgi.png",
		"dog_shiba": "res://packs/pack_dogs/assets/dog_shiba.png",
		"shop_dog_bbq": "res://packs/pack_dogs/assets/shop_dog_bbq.png",
		"prop_repaired_bridge": "res://packs/pack_dogs/assets/prop_repaired_bridge.png",
	}


func get_chat_lines() -> Dictionary:
	return {
		"dog": [
			"汪呜~ 小鱼干也好香!",
			"摇尾巴~",
			"大骨头烤好了吗!",
		],
	}
