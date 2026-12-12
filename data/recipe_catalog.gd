class_name RecipeCatalog
extends RefCounted

## 店铺配方。可在解锁温泉前预览配方，温泉服务由扩展包定义。

const SHOP_ORDER: Array[String] = [
	"shop_cat_meal",
	"shop_grilled_fish",
	"shop_grooming",
	"shop_dog_bbq",
	"shop_capybara_onsen",
]

const SHOP_NAMES: Dictionary = {
	"shop_cat_meal": "鲜食猫饭馆",
	"shop_grilled_fish": "炙烤小鱼干摊",
	"shop_grooming": "蓬松洗护屋",
	"shop_dog_bbq": "汪汪大骨头烧烤摊",
	"shop_capybara_onsen": "暖汤柚子温泉屋",
}

const SHOP_SHORT_NAMES: Dictionary = {
	"shop_cat_meal": "猫饭馆",
	"shop_grilled_fish": "烤鱼摊",
	"shop_grooming": "洗护屋",
	"shop_dog_bbq": "汪汪烧烤",
	"shop_capybara_onsen": "暖汤屋",
}

const RECIPES: Array[Dictionary] = [
	# ===== 1. 鲜食猫饭馆（shop_cat_meal，5 道） =====
	{
		"id": "meal_salmon_yolk",
		"shop_id": "shop_cat_meal",
		"name": "经典三文鱼蛋黄碗",
		"starter": true,
		"price": 75,
		"bonus": 0.0,
		"req_lv": 1,
		"cost_coins": 0,
		"req_item": "",
		"req_qty": 0,
		"desc": "鲜嫩三文鱼拌入绵密土鸡蛋黄，猫咪进店必点的招牌美毛鲜食。",
	},
	{
		"id": "meal_chicken_pumpkin",
		"shop_id": "shop_cat_meal",
		"name": "发腮鸡胸南瓜泥",
		"starter": true,
		"price": 80,
		"bonus": 0.0,
		"req_lv": 1,
		"cost_coins": 0,
		"req_item": "",
		"req_qty": 0,
		"desc": "手撕嫩鸡胸配清甜蒸南瓜泥，暖胃好消化，小圆脸最爱。",
	},
	{
		"id": "meal_duck_platter",
		"shop_id": "shop_cat_meal",
		"name": "清火鸭肉冻干拼盘",
		"starter": false,
		"price": 105,
		"bonus": 0.15,
		"req_lv": 1,
		"cost_coins": 120,
		"req_item": "duck",
		"req_qty": 3,
		"desc": "精选降火鸭肉配酥脆肉干小拼盘，清爽不油腻，回头客大增。",
	},
	{
		"id": "meal_catnip_souffle",
		"shop_id": "shop_cat_meal",
		"name": "猫薄荷梦幻舒芙蕾",
		"starter": false,
		"price": 145,
		"bonus": 0.22,
		"req_lv": 2,
		"cost_coins": 240,
		"req_item": "catnip",
		"req_qty": 4,
		"desc": "点缀新鲜猫薄荷叶的云朵舒芙蕾，香气飘满整条暖木街。",
	},
	{
		"id": "meal_tuna_feast",
		"shop_id": "shop_cat_meal",
		"name": "海皇金枪鱼满汉碗",
		"starter": false,
		"price": 210,
		"bonus": 0.35,
		"req_lv": 3,
		"cost_coins": 420,
		"req_item": "salmon",
		"req_qty": 6,
		"desc": "厚切海鲜盛宴搭配秘制鱼汤冻，连美食家布偶都赞不绝口！",
	},

	# ===== 2. 炙烤小鱼干摊（shop_grilled_fish，4 道） =====
	{
		"id": "grill_classic_dried",
		"shop_id": "shop_grilled_fish",
		"name": "原味炭烤小鱼干",
		"starter": true,
		"price": 65,
		"bonus": 0.0,
		"req_lv": 1,
		"cost_coins": 0,
		"req_item": "",
		"req_qty": 0,
		"desc": "果木炭火慢烤出的金黄脆小鱼，街角最治愈的烟火香气。",
	},
	{
		"id": "grill_seaweed_secret",
		"shop_id": "shop_grilled_fish",
		"name": "海苔秘制烤鱼",
		"starter": false,
		"price": 95,
		"bonus": 0.15,
		"req_lv": 1,
		"cost_coins": 110,
		"req_item": "fish_common",
		"req_qty": 5,
		"desc": "裹上脆海苔碎与海盐秘汁的焦香烤鱼，夜市排队爆款。",
	},
	{
		"id": "grill_honey_yuzu",
		"shop_id": "shop_grilled_fish",
		"name": "蜂蜜柚子烤鱼串",
		"starter": false,
		"price": 135,
		"bonus": 0.25,
		"req_lv": 2,
		"cost_coins": 220,
		"req_item": "pumpkin",
		"req_qty": 4,
		"desc": "刷上清甜南瓜蜜柚酱的炭烤鱼串，甜香解腻、客单价飙升。",
	},
	{
		"id": "grill_golden_salmon",
		"shop_id": "shop_grilled_fish",
		"name": "黄金三文鱼骨脆",
		"starter": false,
		"price": 190,
		"bonus": 0.35,
		"req_lv": 3,
		"cost_coins": 380,
		"req_item": "salmon",
		"req_qty": 5,
		"desc": "炙烤至酥脆掉渣的黄金三文鱼腩与鱼骨脆，招牌镇店美味。",
	},

	# ===== 3. 蓬松洗护屋（shop_grooming，4 道） =====
	{
		"id": "groom_bubble_bath",
		"shop_id": "shop_grooming",
		"name": "基础泡泡浴",
		"starter": true,
		"price": 70,
		"bonus": 0.0,
		"req_lv": 1,
		"cost_coins": 0,
		"req_item": "",
		"req_qty": 0,
		"desc": "温和绵密的暖水泡泡浴，把脏兮兮的小爪子洗得香喷喷。",
	},
	{
		"id": "groom_catnip_spa",
		"shop_id": "shop_grooming",
		"name": "猫薄荷舒缓 SPA",
		"starter": false,
		"price": 105,
		"bonus": 0.18,
		"req_lv": 1,
		"cost_coins": 130,
		"req_item": "catnip",
		"req_qty": 3,
		"desc": "加入新鲜猫薄荷草本精油的温热泡澡，边洗边打呼噜。",
	},
	{
		"id": "groom_sakura_fluff",
		"shop_id": "shop_grooming",
		"name": "樱花柔顺蓬松护理",
		"starter": false,
		"price": 145,
		"bonus": 0.25,
		"req_lv": 2,
		"cost_coins": 250,
		"req_item": "egg_yolk",
		"req_qty": 4,
		"desc": "蛋黄卵磷脂与樱花护毛素双重滋养，吹完像棉花糖一样蓬松。",
	},
	{
		"id": "groom_royal_style",
		"shop_id": "shop_grooming",
		"name": "皇家美容造型",
		"starter": false,
		"price": 200,
		"bonus": 0.35,
		"req_lv": 3,
		"cost_coins": 400,
		"req_item": "catnip",
		"req_qty": 6,
		"desc": "精致修毛与领结配饰定制服务，走出店门就是全街焦点！",
	},

	# ===== 4. 汪汪大骨头烧烤摊（shop_dog_bbq，4 道） =====
	{
		"id": "dog_classic_bone",
		"shop_id": "shop_dog_bbq",
		"name": "经典炭烤大骨",
		"starter": true,
		"price": 90,
		"bonus": 0.0,
		"req_lv": 1,
		"cost_coins": 0,
		"req_item": "",
		"req_qty": 0,
		"desc": "外焦里嫩的招牌炭烤大棒骨，汪汪公园区的第一口满足。",
	},
	{
		"id": "dog_honey_ribs",
		"shop_id": "shop_dog_bbq",
		"name": "秘制蜜汁肋排",
		"starter": false,
		"price": 130,
		"bonus": 0.18,
		"req_lv": 1,
		"cost_coins": 160,
		"req_item": "bone_prime",
		"req_qty": 3,
		"desc": "低温慢熏刷上焦糖蜜汁的香嫩肋排，柯基和柴犬疯狂摇尾巴。",
	},
	{
		"id": "dog_chicken_skewer",
		"shop_id": "shop_dog_bbq",
		"name": "香烤嫩鸡肉串",
		"starter": false,
		"price": 165,
		"bonus": 0.24,
		"req_lv": 2,
		"cost_coins": 260,
		"req_item": "chicken",
		"req_qty": 5,
		"desc": "厚切鸡胸炭烤成焦香肉串，肉汁满满、跨区游客抢着买。",
	},
	{
		"id": "dog_surf_turf",
		"shop_id": "shop_dog_bbq",
		"name": "跨区海陆双拼骨鱼盘",
		"starter": false,
		"price": 230,
		"bonus": 0.38,
		"req_lv": 2,
		"cost_coins": 420,
		"req_item": "bone_prime",
		"req_qty": 5,
		"desc": "大骨与烤鱼的梦幻联动拼盘，猫狗顾客双倍好评的传奇名菜！",
	},
]


const SPRING := preload("res://packs/pack_capybara/capybara_pack_manifest.gd")


static func get_shop_ids() -> Array[String]:
	var result: Array[String] = []
	for sid in SHOP_ORDER:
		result.append(sid)
	return result


static func get_shop_display_name(shop_id: String) -> String:
	return str(SHOP_NAMES.get(shop_id, shop_id))


static func get_shop_short_name(shop_id: String) -> String:
	return str(SHOP_SHORT_NAMES.get(shop_id, get_shop_display_name(shop_id)))


static func get_recipes_for_shop(shop_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in RECIPES + SPRING.SERVICES:
		if str(entry.get("shop_id", "")) == shop_id:
			result.append(entry.duplicate(true))
	return result


static func get_recipe(recipe_id: String) -> Dictionary:
	for entry in RECIPES + SPRING.SERVICES:
		if str(entry.get("id", "")) == recipe_id:
			return entry.duplicate(true)
	return {}


static func get_all_recipes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in RECIPES + SPRING.SERVICES:
		result.append(entry.duplicate(true))
	return result


static func get_starter_recipe_ids() -> Array[String]:
	var result: Array[String] = []
	for entry in RECIPES + SPRING.SERVICES:
		if bool(entry.get("starter", false)):
			result.append(str(entry.get("id", "")))
	return result
