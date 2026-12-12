extends RefCounted

## JSON 数字读回后可能是 float。先验证所有会传给各模块的已知字段，再允许修改内存。
const VERSION := 3
const CURRENT_FIELDS := [
	"coins", "fish", "fame", "inventory", "residents", "resident_life", "shop_assignments",
	"buildings", "shop_levels", "unlocked_districts", "map_size", "map_layout_version",
	"time_weather", "quests", "recipes", "events", "last_saved_unix", "runtime", "story",
]

const RESIDENT := {
	"uid": "text", "species_id": "id", "nickname": "text", "trait_id": "text",
	"accessory_id": "text", "assigned_building_id": "text", "level": "int", "exp": "int",
	"bond_level": "int", "bond_exp": "int", "stamina": "number", "mood": "number",
}
const ORDER := {
	"id": "text", "title": "text", "category": "text", "metric": "text", "progress": "int",
	"target": "int", "reward_coins": "int", "reward_fame": "int", "claimed": "bool",
}
const SHAPE := {
	"coins": "int", "fish": "int", "fame": "int", "last_saved_unix": "int",
	"map_size": "int", "map_layout_version": "int", "shop_levels": {"*": "level"},
	"unlocked_districts": ["id"], "residents": ["id"], "shop_assignments": {"*": "text"},
	"resident_life": {
		"next_uid_seq": "int", "instances": [RESIDENT], "residents": ["id"],
		"shop_assignments": {"*": "text"},
	},
	"buildings": [{
		"building_id": "id", "instance_id": "id", "x": "int", "y": "int", "level": "level",
	}],
	"time_weather": {
		"day_number": "int", "day_elapsed_sec": "number", "current_weather": "text",
		"tomorrow_weather": "text", "daily_coins": "int", "daily_fish": "int",
		"prev_day_coins": "int", "daily_building_coins": {"*": "int"},
		"daily_building_fish": {"*": "int"}, "last_ledger": {
			"day": "int", "coins": "int", "fish": "int", "prev_coins": "int",
		},
	},
	"quests": {
		"version": "int", "current_day": "int", "current_milestone_index": "int",
		"claimed_milestone_ids": ["id"], "notified_milestone_ids": ["id"],
		"daily_chest_claimed": "bool", "daily_orders": [ORDER], "stats": {"*": "int"},
		"last_rollover": {"day": "int", "coins": "int", "fame": "int"},
	},
	"recipes": {"featured_recipes": {"*": "text"}, "shop_reputation_points": {"*": "int"}},
	"events": {
		"next_event_timer": "number", "last_scheduled_event_id": "text",
		"active_event": {
			"id": "text", "title": "text", "target_shop_id": "text", "target_shop_name": "text",
			"vip_name": "text", "vip_species_id": "text", "remaining_sec": "number",
			"duration_sec": "number", "income_multiplier": "number",
		},
	},
	"runtime": {
		"fever": {"*": "number"}, "cooldowns": {"*": "number"}, "tick": "number",
		"built": {"*": "bool"}, "next_branch": {"*": "int"}, "coins": {"*": "number"},
		"produce": {"*": "number"}, "consume": {"*": "number"},
	},
	"story": {},
}


static func _matches(value: Variant, shape: Variant) -> bool:
	if shape is Dictionary:
		if not value is Dictionary:
			return false
		for key in value:
			if shape.has("*"):
				if not _matches(value[key], shape["*"]):
					return false
			elif shape.has(key) and not _matches(value[key], shape[key]):
				return false
		return true
	if shape is Array:
		if not value is Array:
			return false
		for item in value:
			if not _matches(item, shape[0]):
				return false
		return true
	match shape:
		"number":
			return (value is int or value is float) and is_finite(value)
		"int", "level":
			if not _matches(value, "number") or absf(value) > 9007199254740991.0 or value != int(value):
				return false
			return shape != "level" or value >= 1
		"text":
			return value is String
		"id":
			return value is String and not value.strip_edges().is_empty()
		"bool":
			return value is bool
	return false


static func check(data: Dictionary) -> String:
	# 最早的未编号存档按 v1 结构读取，不能把任意合法 JSON 当作新档。
	var version: Variant = data.get("version", 1)
	if not _matches(version, "int"):
		return "corrupt"
	if version < 1 or version > VERSION:
		return "incompatible"
	if _matches(data.get("map_layout_version", 0), "int") and data.get("map_layout_version", 0) > 4:
		return "incompatible"
	if not data.has_all(["coins", "buildings"]) or not _matches(data, SHAPE):
		return "corrupt"
	if version == VERSION and not data.has_all(CURRENT_FIELDS):
		return "corrupt"
	var inventory: Variant = data.get("inventory", {})
	if not inventory is Dictionary:
		return "corrupt"
	if inventory.has("stock"):
		if not _matches(inventory, {"capacity": "int", "stock": {"*": "int"}}):
			return "corrupt"
	elif not _matches(inventory, {"*": "int"}):
		return "corrupt"
	var unlocked: Variant = data.get("recipes", {}).get("unlocked_recipes", [])
	if not _matches(unlocked, ["id"]) and not _matches(unlocked, {"*": "bool"}):
		return "corrupt"
	var uids := {}
	for resident in data.get("resident_life", {}).get("instances", []):
		if not resident.has("species_id"):
			return "corrupt"
		var uid: String = resident.get("uid", "")
		if not uid.is_empty():
			if uids.has(uid):
				return "corrupt"
			uids[uid] = true
	var seen := {}
	for entry in data.buildings:
		if not entry.has_all(["building_id", "x", "y"]):
			return "corrupt"
		if version == VERSION and not entry.has_all(["instance_id", "level"]):
			return "corrupt"
		if entry.has("instance_id"):
			var iid: String = entry.instance_id
			if seen.has(iid) or iid.get_slice("#", 0) != entry.building_id:
				return "corrupt"
			if iid != entry.building_id:
				var suffix := iid.get_slice("#", 1)
				if iid.count("#") != 1 or suffix.to_int() < 2 or str(suffix.to_int()) != suffix:
					return "corrupt"
			seen[iid] = true
	return "ok"


## 已有编号在拆迁后也不能重排。旧版分店共享等级，复制到每个新实例。
static func migrate(data: Dictionary) -> void:
	var levels: Dictionary = data.get("shop_levels", {})
	var used := {}
	var next := {}
	var built := {}
	for entry in data.buildings:
		if entry.has("instance_id"):
			used[entry.instance_id] = true
	for entry in data.buildings:
		var bid: String = entry.building_id
		built[bid] = true
		if not entry.has("instance_id"):
			var n: int = next.get(bid, 1)
			var candidate := bid if n == 1 else "%s#%d" % [bid, n]
			while used.has(candidate):
				n += 1
				candidate = "%s#%d" % [bid, n]
			entry.instance_id = candidate
			used[candidate] = true
			next[bid] = n + 1
		var iid: String = entry.instance_id
		var level: int = int(entry.get("level", levels.get(bid, 1)))
		if int(data.get("version", 1)) < VERSION:
			level = maxi(level, int(levels.get(iid, levels.get(bid, 1))))
		entry.level = level
		levels[iid] = level
	data.shop_levels = levels
	if int(data.get("version", 1)) < VERSION:
		var runtime: Dictionary = data.get("runtime", {})
		# 已拆除的建筑仍可能留有等级记录，也应视为领过首次建造奖励。
		for iid in levels:
			built[str(iid).get_slice("#", 0)] = true
		if not runtime.has("built"):
			runtime.built = built
		data.runtime = runtime

	# 在记录历史首建资格之后清除已拆门店。旧版的个体和两个兼容派驻表都可能保留旧键。
	var life: Dictionary = data.get("resident_life", {})
	for table in [levels, data.get("shop_assignments", {}), life.get("shop_assignments", {})]:
		for iid in table.keys():
			if not used.has(iid):
				table.erase(iid)
	for resident in life.get("instances", []):
		if not used.has(resident.get("assigned_building_id", "")):
			resident.assigned_building_id = ""
