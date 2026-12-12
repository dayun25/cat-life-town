extends Node

## 多线原料供应链与仓库管理器（v2.1）
## 管理 8 种核心食材库存，与 EconomyManager.fish 保持 fish_common 双向同步。

signal inventory_changed()

const DEFAULT_CAPACITY: int = 60

const STARTER_STOCK: Dictionary = {
	"fish_common": 12,
	"salmon": 4,
	"pumpkin": 6,
	"catnip": 3,
	"chicken": 6,
	"duck": 4,
	"egg_yolk": 6,
	"bone_prime": 4,
}

const SHOP_REQUIRED_ITEMS: Dictionary = {
	"shop_cat_meal": "salmon",
	"shop_grilled_fish": "fish_common",
	"shop_dog_bbq": "bone_prime",
	"shop_catnip_cafe": "catnip",
}

const ITEM_CATALOG: Array[Dictionary] = [
	{
		"id": "fish_common",
		"name": "鲜小鱼",
		"category": "水产",
		"source_building_id": "producer_pier",
		"source_name": "钓鱼码头",
		"color": Color("#6FB5D6"),
		"icon_path": "res://assets/textures/ui/icon_fresh_fish.png",
		"harvest_hint": "钓鱼码头自动产鱼，进店手钓一次 +3~7",
	},
	{
		"id": "salmon",
		"name": "肥美三文鱼",
		"category": "稀有水产",
		"source_building_id": "producer_pier",
		"source_name": "钓鱼码头",
		"color": Color("#F08C6A"),
		"icon_path": "res://assets/textures/food/food_salmon.png",
		"harvest_hint": "钓鱼码头 Lv.2+ 自动产出，或钓鱼小游戏钓取",
	},
	{
		"id": "pumpkin",
		"name": "蒸南瓜",
		"category": "农产",
		"source_building_id": "producer_garden",
		"source_name": "暖阳小菜园",
		"color": Color("#F2A65A"),
		"icon_path": "res://assets/textures/food/food_pumpkin.png",
		"harvest_hint": "建造「暖阳小菜园」自动生长，点击手收 +4",
	},
	{
		"id": "catnip",
		"name": "新鲜猫薄荷",
		"category": "农产",
		"source_building_id": "producer_garden",
		"source_name": "暖阳小菜园",
		"color": Color("#6BB88A"),
		"icon_path": "",
		"harvest_hint": "「暖阳小菜园」自动生长，点击手收额外 +2",
	},
	{
		"id": "chicken",
		"name": "嫩鸡胸肉",
		"category": "禽肉",
		"source_building_id": "producer_supply_dock",
		"source_name": "海港补给站",
		"color": Color("#E9B88A"),
		"icon_path": "res://assets/textures/food/food_chicken.png",
		"harvest_hint": "建造「海港补给站」自动补货，点击卸货 +5",
	},
	{
		"id": "duck",
		"name": "降火鸭肉",
		"category": "禽肉",
		"source_building_id": "producer_supply_dock",
		"source_name": "海港补给站",
		"color": Color("#D48A75"),
		"icon_path": "res://assets/textures/food/food_duck.png",
		"harvest_hint": "「海港补给站」自动补货，点击卸货 +3",
	},
	{
		"id": "egg_yolk",
		"name": "土鸡蛋黄",
		"category": "副产",
		"source_building_id": "producer_supply_dock",
		"source_name": "海港补给站",
		"color": Color("#F2B252"),
		"icon_path": "",
		"harvest_hint": "「海港补给站」自动补货，点击卸货 +4",
	},
	{
		"id": "bone_prime",
		"name": "秘制大骨头",
		"category": "肉类",
		"source_building_id": "producer_supply_dock",
		"source_name": "海港补给站",
		"color": Color("#D8B88C"),
		"icon_path": "",
		"harvest_hint": "解锁汪汪公园区后，由「海港补给站」补给",
	},
]

# 已接单时，自动营业不能抢走本局手动服务的食材。
var capacity: int = DEFAULT_CAPACITY
var stock: Dictionary = {} # item_id: String -> int

var _meta_by_id: Dictionary = {}
var _syncing_fish: bool = false


func _ready() -> void:
	for entry in ITEM_CATALOG:
		var item_id: String = str(entry["id"])
		_meta_by_id[item_id] = entry
	_init_starter_stock()
	if EconomyManager != null:
		stock["fish_common"] = clampi(EconomyManager.fish, 0, capacity)
		if not EconomyManager.resources_changed.is_connected(_on_economy_resources_changed):
			EconomyManager.resources_changed.connect(_on_economy_resources_changed)


func _init_starter_stock() -> void:
	stock.clear()
	for entry in ITEM_CATALOG:
		var item_id: String = str(entry["id"])
		var starter: int = int(STARTER_STOCK.get(item_id, 0))
		stock[item_id] = clampi(starter, 0, capacity)


func reset_to_starter() -> void:
	capacity = DEFAULT_CAPACITY
	_init_starter_stock()
	_sync_economy_fish(int(stock.get("fish_common", 0)))
	inventory_changed.emit()


func set_capacity(new_capacity: int) -> void:
	var clamped_cap: int = maxi(10, new_capacity)
	if clamped_cap == capacity:
		return
	capacity = clamped_cap
	for item_id in stock.keys():
		stock[item_id] = clampi(int(stock[item_id]), 0, capacity)
	_sync_economy_fish(int(stock.get("fish_common", 0)))
	inventory_changed.emit()


func get_catalog() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in ITEM_CATALOG:
		result.append(entry.duplicate())
	return result


func get_item_meta(item_id: String) -> Dictionary:
	if _meta_by_id.has(item_id):
		return (_meta_by_id[item_id] as Dictionary).duplicate()
	return {}


func get_count(item_id: String) -> int:
	if item_id == "fish_common" and EconomyManager != null and not _syncing_fish:
		var eco_fish: int = clampi(EconomyManager.fish, 0, capacity)
		if int(stock.get("fish_common", 0)) != eco_fish:
			stock["fish_common"] = eco_fish
	return int(stock.get(item_id, 0))


func add_item(item_id: String, amount: int) -> int:
	if amount <= 0 or not _meta_by_id.has(item_id):
		return 0
	var current: int = get_count(item_id)
	var room: int = maxi(0, capacity - current)
	var added: int = mini(amount, room)
	if added <= 0:
		return 0
	var next_val: int = current + added
	stock[item_id] = next_val
	if item_id == "fish_common":
		_sync_economy_fish(next_val)
	inventory_changed.emit()
	return added


func consume_item(item_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if not _meta_by_id.has(item_id):
		return false
	var current: int = get_count(item_id)
	if current < amount:
		return false
	var next_val: int = current - amount
	stock[item_id] = next_val
	if item_id == "fish_common":
		_sync_economy_fish(next_val)
	inventory_changed.emit()
	return true


func can_consume(costs: Dictionary) -> bool:
	for key in costs:
		if not _meta_by_id.has(key) or int(costs[key]) < 0 or get_count(key) < int(costs[key]):
			return false
	return true


func consume_batch(costs: Dictionary) -> bool:
	if not can_consume(costs):
		return false
	if costs.is_empty():
		return true
	for key in costs:
		stock[key] -= int(costs[key])
	if costs.has("fish_common"):
		_sync_economy_fish(stock["fish_common"])
	inventory_changed.emit()
	return true


func get_shop_required_item(building_id: String) -> String:
	return str(SHOP_REQUIRED_ITEMS.get(building_id, ""))


func get_item_display_name(item_id: String) -> String:
	if _meta_by_id.has(item_id):
		var meta: Dictionary = _meta_by_id[item_id] as Dictionary
		return str(meta.get("name", item_id))
	return item_id


func get_total_count() -> int:
	var total: int = 0
	for entry in ITEM_CATALOG:
		total += get_count(str(entry["id"]))
	return total


func get_max_total_capacity() -> int:
	return capacity * ITEM_CATALOG.size()


func to_dict() -> Dictionary:
	# 导出前确保 fish_common 与 EconomyManager.fish 对齐
	var snapshot: Dictionary = {}
	for entry in ITEM_CATALOG:
		var item_id: String = str(entry["id"])
		snapshot[item_id] = get_count(item_id)
	return {
		"capacity": capacity,
		"stock": snapshot,
	}


func apply_dict(data: Dictionary) -> void:
	if data.is_empty():
		capacity = DEFAULT_CAPACITY
		_init_starter_stock()
		if EconomyManager != null:
			stock["fish_common"] = clampi(EconomyManager.fish, 0, capacity)
			_sync_economy_fish(int(stock["fish_common"]))
		inventory_changed.emit()
		return

	capacity = maxi(10, int(data.get("capacity", DEFAULT_CAPACITY)))
	var raw_stock_var: Variant = data.get("stock", {})
	var saved_stock: Dictionary = raw_stock_var as Dictionary if typeof(raw_stock_var) == TYPE_DICTIONARY else {}
	# 兼容直接扁平字典格式（无 "stock" 包裹）
	if saved_stock.is_empty():
		for entry in ITEM_CATALOG:
			var item_id: String = str(entry["id"])
			if data.has(item_id):
				saved_stock[item_id] = data[item_id]

	stock.clear()
	for entry in ITEM_CATALOG:
		var item_id: String = str(entry["id"])
		var fallback: int = int(STARTER_STOCK.get(item_id, 0))
		if item_id == "fish_common" and not saved_stock.has(item_id) and EconomyManager != null:
			fallback = EconomyManager.fish
		var val: int = int(saved_stock.get(item_id, fallback))
		stock[item_id] = clampi(val, 0, capacity)

	_sync_economy_fish(int(stock.get("fish_common", 0)))
	inventory_changed.emit()


func _sync_economy_fish(new_val: int) -> void:
	if EconomyManager == null:
		return
	if EconomyManager.fish == new_val:
		return
	_syncing_fish = true
	EconomyManager.fish = new_val
	EconomyManager.resources_changed.emit(EconomyManager.coins, EconomyManager.fish, EconomyManager.fame)
	_syncing_fish = false


func _on_economy_resources_changed(_coins: int, fish: int, _fame: int) -> void:
	if _syncing_fish:
		return
	var clamped: int = clampi(fish, 0, capacity)
	var prev: int = int(stock.get("fish_common", 0))
	if prev != clamped:
		stock["fish_common"] = clamped
		inventory_changed.emit()
