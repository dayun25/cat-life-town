class_name CapybaraPackManifest
extends RefCounted

## 《卡皮巴拉温泉街》第二模块化动物扩展包清单（完全隔离于 packs/pack_capybara/，零核心硬编码）

const PACK_ID: String = "pack_capybara"
const DISTRICT_ID: String = "capybara_onsen"
const DISPLAY_NAME: String = "卡皮巴拉温泉街"
const UNLOCK_COST: int = 500
const STARTER_SPECIES_ID: String = "capybara_yuzu"
const SERVICES := [
	{
		"id":"spring_yuzu", "shop_id":"shop_capybara_onsen", "name":"暖柚初汤",
		"starter":true, "price":60, "bonus":0.0, "req_lv":1, "cost_coins":0,
		"req_item":"", "req_qty":0, "desc":"把成熟的柚子送到客人身边，让香气慢慢散开。"
	},
	{
		"id":"spring_herbs", "shop_id":"shop_capybara_onsen", "name":"薄荷清泉",
		"starter":false, "price":80, "bonus":0.16, "req_lv":1, "cost_coins":160,
		"req_item":"catnip", "req_qty":3, "desc":"热气里带一丝薄荷香。设为主打后，每次完整照料多收 20 小鱼干。"
	},
	{
		"id":"spring_autumn", "shop_id":"shop_capybara_onsen", "name":"金秋南瓜汤包",
		"starter":false, "price":100, "bonus":0.24, "req_lv":2, "cost_coins":320,
		"req_item":"pumpkin", "req_qty":5, "desc":"泡汤后给水豚端上温热小点。设为主打后，每次完整照料多收 40 小鱼干。"
	}
]


func get_shop_features() -> Dictionary:
	return {"shop_capybara_onsen": {"vip": true, "rain": 1.3, "services": SERVICES}}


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

	var yuzu := SpeciesData.new()
	yuzu.species_id = "capybara_yuzu"
	yuzu.animal_group = "capybara"
	yuzu.display_name = "柚子水豚"
	yuzu.primary_color = Color("#B58052")
	yuzu.secondary_color = Color("#DFB990")
	yuzu.accent_color = Color("#F5C43D")
	yuzu.favorite_tags = ["yuzu", "warm_tea", "veggie", "fish"]
	yuzu.disliked_tags = []
	yuzu.patience_multiplier = 1.35
	yuzu.dislike_reaction = "stare_calmly"
	yuzu.talent_shop_id = "shop_capybara_onsen"
	yuzu.talent_bonus = 0.25
	yuzu.personality = "情绪稳定 · 泡汤大师"
	result[yuzu.species_id] = yuzu

	var onsen := SpeciesData.new()
	onsen.species_id = "capybara_onsen"
	onsen.animal_group = "capybara"
	onsen.display_name = "温泉水豚"
	onsen.primary_color = Color("#A87449")
	onsen.secondary_color = Color("#F5EFE2")
	onsen.accent_color = Color("#7EC8D9")
	onsen.favorite_tags = ["warm_tea", "yuzu", "towel", "fish"]
	onsen.disliked_tags = []
	onsen.patience_multiplier = 1.30
	onsen.dislike_reaction = "sigh_warmly"
	onsen.talent_shop_id = "shop_grooming"
	onsen.talent_bonus = 0.20
	onsen.personality = "治愈温泉汤主"
	result[onsen.species_id] = onsen

	return result


func get_buildings() -> Dictionary:
	var result: Dictionary = {}

	var onsen_shop := BuildingData.new()
	onsen_shop.building_id = "shop_capybara_onsen"
	onsen_shop.display_name = "暖汤柚子温泉屋"
	onsen_shop.category = "shop"
	onsen_shop.footprint = Vector2i(2, 2)
	onsen_shop.build_cost = 340
	onsen_shop.coins_per_minute = 55.0
	onsen_shop.fish_per_minute = 0.0
	onsen_shop.base_color = Color("#E7C59C")
	onsen_shop.roof_color = Color("#4B7B9C")
	onsen_shop.district_id = DISTRICT_ID
	onsen_shop.minigame_scene_path = "res://packs/pack_capybara/minigames/capybara_onsen/capybara_onsen.tscn"
	onsen_shop.description = "卡皮巴拉温泉街招牌汤屋：泡柚子暖汤放松身心，猫狗水豚共同光顾！"
	result[onsen_shop.building_id] = onsen_shop

	return result


func get_texture_paths() -> Dictionary:
	return {
		"capybara_yuzu": "res://packs/pack_capybara/assets/capybara_yuzu.png",
		"capybara_onsen": "res://packs/pack_capybara/assets/capybara_onsen.png",
		"shop_capybara_onsen": "res://packs/pack_capybara/assets/shop_capybara_onsen.png",
	}


func get_chat_lines() -> Dictionary:
	return {
		"capybara": [
			"咕噜噜…水温刚刚好",
			"头顶的柚子绝不能掉~",
			"和猫猫狗狗一起泡汤吧!",
			"蒸气暖呼呼的~",
			"来一盏热麦茶吗？",
			"泡完毛茸茸的！",
		],
		"capybara_yuzu": [
			"咕噜噜…水温刚刚好",
			"头顶的柚子绝不能掉~",
			"和猫猫狗狗一起泡汤吧!",
		],
		"capybara_onsen": [
			"蒸气暖呼呼的~",
			"来一盏热麦茶吗？",
			"泡完毛茸茸的！",
		],
	}
