class_name MvpCatalog
extends RefCounted

## MVP 初始建筑与猫咪物种目录（代码化配置，便于后期无痛迁移到 .tres 或 packs/ 扩展包）

static func get_all_species() -> Dictionary:
	var result: Dictionary = {}
	result["cat_orange"] = _make_species("cat_orange", "大橘", Color("#F2A65A"), Color("#FFF4E0"), Color("#D47A2A"), ["chicken", "fish"], [], 1.0, "shop_grilled_fish", 0.15)
	result["cat_ragdoll"] = _make_species("cat_ragdoll", "布偶", Color("#F5EFE6"), Color("#8C7362"), Color("#6B9AC4"), ["salmon", "egg_yolk"], ["carrot"], 0.9, "shop_cat_meal", 0.20)
	result["cat_calico"] = _make_species("cat_calico", "三花", Color("#FFF8F0"), Color("#E6914B"), Color("#4A3B32"), ["catnip", "fish"], [], 1.1, "producer_pier", 0.20)
	result["cat_tuxedo"] = _make_species("cat_tuxedo", "奶牛猫", Color("#3E3A37"), Color("#FFFDF8"), Color("#E89B9B"), ["freeze_dried", "fish"], [], 0.95, "shop_grilled_fish", 0.10)
	result["cat_bsh"] = _make_species("cat_bsh", "英短蓝猫", Color("#8E9AA8"), Color("#C5CED8"), Color("#E2B15B"), ["duck", "pumpkin"], [], 1.3, "shop_grooming", 0.20)
	result["cat_ash"] = _make_species("cat_ash", "美短虎斑", Color("#B9B4AC"), Color("#5B5854"), Color("#7FA67A"), ["fish"], ["carrot"], 1.0, "shop_grilled_fish", 0.15)
	return result


static func get_all_buildings() -> Dictionary:
	var result: Dictionary = {}
	result["producer_pier"] = _make_building(
		"producer_pier", "钓鱼码头", "producer", Vector2i(2, 2), 0,
		0.0, 2.0, Color("#C9976B"), Color("#7EC8E3"), "res://minigames/fishing_pier/fishing_pier.tscn"
	)
	result["producer_garden"] = _make_building(
		"producer_garden", "暖阳小菜园", "producer", Vector2i(2, 2), 180,
		0.0, 0.0, Color("#D8C19A"), Color("#8AC68D"), ""
	)
	result["producer_supply_dock"] = _make_building(
		"producer_supply_dock", "海港补给站", "producer", Vector2i(2, 2), 240,
		0.0, 0.0, Color("#C9976B"), Color("#7EC8E3"), ""
	)
	result["shop_cat_meal"] = _make_building(
		"shop_cat_meal", "鲜食猫饭馆", "shop", Vector2i(2, 2), 100,
		12.0, 0.0, Color("#F3DFC1"), Color("#D97A54"), "res://minigames/cat_meal_shop/cat_meal_shop.tscn"
	)
	result["shop_grooming"] = _make_building(
		"shop_grooming", "蓬松洗护屋", "shop", Vector2i(2, 2), 150,
		8.0, 0.0, Color("#E9F4F2"), Color("#89C9B8"), "res://minigames/grooming_shop/grooming_shop.tscn"
	)
	result["shop_grilled_fish"] = _make_building(
		"shop_grilled_fish", "炙烤小鱼干摊", "shop", Vector2i(2, 2), 200,
		15.0, 0.0, Color("#F6DEC6"), Color("#E06D53"), "res://minigames/grilled_fish_stall/grilled_fish_stall.tscn"
	)
	result["shop_massage"] = _make_building(
		"shop_massage", "踩奶按摩馆", "shop", Vector2i(2, 2), 280,
		36.0, 0.0, Color("#F4E4CE"), Color("#D88C68"), "",
		"软萌肉垫踩奶理疗馆：营业赚取小鱼干，并让全城小猫休息回体效率额外 +50%！"
	)
	result["shop_catnip_cafe"] = _make_building(
		"shop_catnip_cafe", "猫薄荷咖啡馆", "shop", Vector2i(2, 2), 320,
		48.0, 0.0, Color("#E8F5EB"), Color("#7CC492"), "",
		"人气网红猫薄荷特调馆：消耗新鲜猫薄荷提供超高客单价自动营业收益！"
	)
	result["decor_cat_tree"] = _make_building(
		"decor_cat_tree", "猫爬架广场", "decor", Vector2i(1, 1), 80,
		4.0, 0.0, Color("#D8B88C"), Color("#9ED8BE"), ""
	)
	result["decor_bench"] = _make_building(
		"decor_bench", "晒太阳长椅", "decor", Vector2i.ONE, 90, 0.0, 0.0, Color("#DEA677"), Color("#EFA960"), "",
		"空闲的居民会在长椅歇脚，夜里也能在这里打盹。"
	)
	result["decor_flowers"] = _make_building(
		"decor_flowers", "蝴蝶花箱", "decor", Vector2i.ONE, 120, 0.0, 0.0, Color("#EF9B72"), Color("#6CA987"), "",
		"花香引来蝴蝶，爱玩的居民会停下脚步扑蝶。"
	)
	result["decor_lanterns"] = _make_building(
		"decor_lanterns", "暖灯小径", "decor", Vector2i.ONE, 160, 0.0, 0.0, Color("#E79A60"), Color("#FBD381"), "",
		"夜间居民会来赏灯，附近的店铺享有夜市加成。"
	)
	result["housing_cat_house"] = _make_building(
		"housing_cat_house", "猫窝民宅", "housing", Vector2i(2, 2), 180,
		0.0, 0.0, Color("#F3DFC1"), Color("#D97A54"), "",
		"温馨双层猫耳木屋：+4 居民床位，并让休息中的小猫体力恢复翻倍！"
	)
	return result


static func _make_species(
	id: String, name_cn: String, c1: Color, c2: Color, c3: Color,
	favs: Array[String], dislikes: Array[String], patience: float,
	talent_shop: String, bonus: float
) -> SpeciesData:
	var s := SpeciesData.new()
	s.species_id = id
	s.display_name = name_cn
	s.primary_color = c1
	s.secondary_color = c2
	s.accent_color = c3
	s.favorite_tags = favs
	s.disliked_tags = dislikes
	s.patience_multiplier = patience
	s.talent_shop_id = talent_shop
	s.talent_bonus = bonus
	return s


static func _make_building(
	id: String, name_cn: String, cat: String, size: Vector2i, cost: int,
	cpm: float, fpm: float, base_c: Color, roof_c: Color, mg_path: String,
	desc: String = ""
) -> BuildingData:
	var b := BuildingData.new()
	b.building_id = id
	b.display_name = name_cn
	b.category = cat
	b.footprint = size
	b.build_cost = cost
	b.coins_per_minute = cpm
	b.fish_per_minute = fpm
	b.base_color = base_c
	b.roof_color = roof_c
	b.minigame_scene_path = mg_path
	b.description = desc
	return b
