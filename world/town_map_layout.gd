class_name TownMapLayout
extends RefCounted

## 48×48 宽敞六阶渐进解锁大世界地图统一地形真源（固定地形锚点 × 六大宽敞自由建造沙盒 × 环形散步路网 × 三层立体高差）

const WORLD_SIZE: int = 48
const BAY_SOUTH: int = 37
const ELEV_STEP_PX: float = 24.0

const STAGE_DEFS: Array[Dictionary] = [
	{
		"stage": 1,
		"district_id": "cat_main_street",
		"title": "渔港初心商街",
		"req_level": 1,
		"cost": 0,
		"signpost_cell": Vector2i(22, 22),
		"elev": 0.0,
		"summary": "6×6 中央喷泉广场、环形林荫步道、月牙渔港湾与滨海木栈道，宽敞开放的核心街区。",
	},
	{
		"stage": 2,
		"district_id": "north_terrace",
		"title": "北坡暖阳梯田",
		"req_level": 2,
		"cost": 250,
		"signpost_cell": Vector2i(22, 15),
		"elev": 1.0,
		"summary": "+1 层石砌高台、四处石阶与环山风车观景道，俯瞰渔港海湾的大片暖阳田园沙盒。",
	},
	{
		"stage": 3,
		"district_id": "dog_park",
		"title": "汪汪公园与东港",
		"req_level": 3,
		"cost": 350,
		"signpost_cell": Vector2i(35, 22),
		"elev": 0.0,
		"summary": "跨东溪双木桥进入开阔阳光草坡、环园慢跑道与东渔港货栈，迎接柯基与柴犬伙伴。",
	},
	{
		"stage": 4,
		"district_id": "capybara_onsen",
		"title": "卡皮巴拉竹林温泉谷",
		"req_level": 5,
		"cost": 500,
		"signpost_cell": Vector2i(10, 22),
		"elev": 0.0,
		"summary": "跨西溪朱红竹桥进入幽静青苔竹林、环谷石板路与冒雾热泉溪，迎来水豚疗愈谷。",
	},
	{
		"stage": 5,
		"district_id": "south_lighthouse",
		"title": "南岬灯塔与海鲜半岛",
		"req_level": 7,
		"cost": 850,
		"signpost_cell": Vector2i(22, 33),
		"elev": 0.0,
		"summary": "跨海石拱桥连通开阔三面环海沙滩半岛与海滨长廊，夜晚灯塔光束照耀全城夜市。",
	},
	{
		"stage": 6,
		"district_id": "sakura_shrine",
		"title": "云端樱花神社山巅",
		"req_level": 9,
		"cost": 1400,
		"signpost_cell": Vector2i(22, 7),
		"elev": 2.0,
		"summary": "+2 层最高落樱台地、朱红鸟居长阶与云端观景长廊，招财猫神社祈福全城营业额。",
	},
]

const ANCHOR_DEFS: Array[Dictionary] = [
	{
		"id": "producer_pier",
		"building_id": "producer_pier",
		"title": "钓鱼码头",
		"kind": "building",
		"stage": 1,
		"district_id": "cat_main_street",
		"cell": Vector2i(15, 31),
		"origin": Vector2i(15, 31),
		"footprint": Vector2i(2, 2),
		"elev": 0.0,
	},
	{
		"id": "prop_fish_fountain",
		"building_id": "prop_fish_fountain",
		"title": "鱼形喷泉广场",
		"kind": "prop",
		"stage": 1,
		"district_id": "cat_main_street",
		"cell": Vector2i(22, 22),
		"origin": Vector2i(22, 22),
		"footprint": Vector2i(2, 2),
		"elev": 0.0,
	},
	{
		"id": "prop_windmill_tower",
		"building_id": "prop_windmill_tower",
		"title": "山坡风车水塔",
		"kind": "prop",
		"stage": 2,
		"district_id": "north_terrace",
		"cell": Vector2i(22, 9),
		"origin": Vector2i(22, 9),
		"footprint": Vector2i(2, 2),
		"elev": 1.0,
	},
	{
		"id": "producer_supply_dock",
		"building_id": "producer_supply_dock",
		"title": "海港补给船埠",
		"kind": "building",
		"stage": 3,
		"district_id": "dog_park",
		"cell": Vector2i(31, 31),
		"origin": Vector2i(31, 31),
		"footprint": Vector2i(2, 2),
		"elev": 0.0,
	},
	{
		"id": "prop_dog_frisbee_plaza",
		"building_id": "prop_dog_frisbee_plaza",
		"title": "汪汪飞盘广场",
		"kind": "prop",
		"stage": 3,
		"district_id": "dog_park",
		"cell": Vector2i(41, 18),
		"origin": Vector2i(41, 18),
		"footprint": Vector2i(2, 2),
		"elev": 0.0,
	},
	{
		"id": "prop_hot_spring_source",
		"building_id": "prop_hot_spring_source",
		"title": "天然露天热泉眼",
		"kind": "prop",
		"stage": 4,
		"district_id": "capybara_onsen",
		"cell": Vector2i(4, 17),
		"origin": Vector2i(4, 17),
		"footprint": Vector2i(2, 2),
		"elev": 0.0,
	},
	{
		"id": "prop_coastal_lighthouse",
		"building_id": "prop_coastal_lighthouse",
		"title": "暖光海滨灯塔",
		"kind": "prop",
		"stage": 5,
		"district_id": "south_lighthouse",
		"cell": Vector2i(32, 42),
		"origin": Vector2i(32, 42),
		"footprint": Vector2i(2, 2),
		"elev": 0.0,
	},
	{
		"id": "anchor_festival_stage",
		"building_id": "anchor_festival_stage",
		"title": "海滨鱼干节庆典舞台",
		"kind": "prop",
		"stage": 5,
		"district_id": "south_lighthouse",
		"cell": Vector2i(15, 41),
		"origin": Vector2i(15, 41),
		"footprint": Vector2i(2, 2),
		"elev": 0.0,
	},
	{
		"id": "prop_sakura_shrine",
		"building_id": "prop_sakura_shrine",
		"title": "招财猫樱花神社",
		"kind": "prop",
		"stage": 6,
		"district_id": "sakura_shrine",
		"cell": Vector2i(22, 1),
		"origin": Vector2i(22, 1),
		"footprint": Vector2i(2, 2),
		"elev": 2.0,
	},
]


static func get_bay_north(x: int) -> int:
	# 对称月牙湾岸线：中心微微内凹至 y=31，东西渔港码头落于 y=32，东西岬角延展至 y=33
	return 32 - int(round(cos(float(x - 23.5) * 0.18) * 1.1))


static func _make_info(
	stage: int,
	district_id: String,
	cell_type: String,
	elev: float,
	buildable: bool,
	is_road: bool,
	is_water: bool,
	is_bridge: bool,
	is_stairs: bool,
	zone_name: String
) -> Dictionary:
	return {
		"stage": stage,
		"district_id": district_id,
		"type": cell_type,
		"elev": elev,
		"buildable": buildable,
		"is_road": is_road,
		"is_water": is_water,
		"is_bridge": is_bridge,
		"is_stairs": is_stairs,
		"zone_name": zone_name,
	}


static func get_cell_info(cell: Vector2i) -> Dictionary:
	var x: int = cell.x
	var y: int = cell.y
	if x < 0 or x >= WORLD_SIZE or y < 0 or y >= WORLD_SIZE:
		return _make_info(0, "", "outer", 0.0, false, false, false, false, false, "")

	# 1. Stage 6: 云端樱花神社山巅 (x: 13..32, y: 0..7, elev = 2.0, stairs elev = 1.5)
	if y <= 7 and x >= 13 and x <= 32:
		if y == 7 and (x == 22 or x == 23):
			return _make_info(6, "sakura_shrine", "stairs", 1.5, false, true, false, false, true, "云端樱花神社山巅")
		if (x == 22 or x == 23) and y >= 1:
			return _make_info(6, "sakura_shrine", "shrine_road", 2.0, false, true, false, false, false, "云端樱花神社山巅")
		if y == 5 and x >= 15 and x <= 30:
			return _make_info(6, "sakura_shrine", "shrine_road", 2.0, false, true, false, false, false, "云端樱花神社山巅")
		return _make_info(6, "sakura_shrine", "sakura", 2.0, true, false, false, false, false, "云端樱花神社山巅")

	# 2. Stage 2: 北坡暖阳梯田 (x: 11..34, y: 8..15, elev = 1.0, stairs elev = 0.5)
	if y >= 8 and y <= 15 and x >= 11 and x <= 34:
		if y == 15 and (x == 14 or x == 22 or x == 23 or x == 31):
			return _make_info(2, "north_terrace", "stairs", 0.5, false, true, false, false, true, "北坡暖阳梯田")
		# 环绕风车水塔 (22..23, 9..10) 的小观景石板圈，让猫咪可绕行风车直通樱花长阶
		if x >= 21 and x <= 24 and y >= 8 and y <= 11:
			return _make_info(2, "north_terrace", "road", 1.0, false, true, false, false, false, "北坡暖阳梯田")
		if x == 22 or x == 23:
			return _make_info(2, "north_terrace", "road", 1.0, false, true, false, false, false, "北坡暖阳梯田")
		if y == 13 and x >= 14 and x <= 31:
			return _make_info(2, "north_terrace", "road", 1.0, false, true, false, false, false, "北坡暖阳梯田")
		if (x == 14 or x == 31) and y >= 13 and y <= 14:
			return _make_info(2, "north_terrace", "road", 1.0, false, true, false, false, false, "北坡暖阳梯田")
		return _make_info(2, "north_terrace", "plateau", 1.0, true, false, false, false, false, "北坡暖阳梯田")

	# 3. Crescent Ocean Bay (y in [bay_north, BAY_SOUTH))
	var bay_north: int = get_bay_north(x)
	var in_bay: bool = y >= bay_north and y < BAY_SOUTH
	if in_bay:
		if x == 22 or x == 23:
			return _make_info(5, "south_lighthouse", "stone_bridge", 0.0, false, true, false, true, false, "南岬灯塔与海鲜半岛")
		if (x == 15 or x == 16) and y <= bay_north + 1:
			return _make_info(1, "cat_main_street", "pier", 0.0, false, false, true, false, false, "渔港初心商街")
		if (x == 31 or x == 32) and y <= bay_north + 1:
			return _make_info(3, "dog_park", "pier", 0.0, false, false, true, false, false, "汪汪公园与东港")
		return _make_info(1, "cat_main_street", "water", 0.0, false, false, true, false, false, "月牙渔港湾")

	# 4. Stage 5: 南岬灯塔与海鲜半岛 & 南侧远海 (y >= BAY_SOUTH)
	if y >= BAY_SOUTH:
		var dist_c: int = absi(x - 23)
		var max_w: int = 14 if y <= 43 else (11 if y == 44 else (8 if y == 45 else 5))
		if dist_c <= max_w and y <= 46:
			if (x == 22 or x == 23) and y <= 44:
				return _make_info(5, "south_lighthouse", "pier_walk", 0.0, false, true, false, false, false, "南岬灯塔与海鲜半岛")
			if y == 40 and x >= 12 and x <= 34:
				return _make_info(5, "south_lighthouse", "pier_walk", 0.0, false, true, false, false, false, "南岬灯塔与海鲜半岛")
			var is_shore_border: bool = (
				dist_c == max_w
				or y == BAY_SOUTH
				or y == 46
				or (y == 43 and dist_c > 11)
				or (y == 44 and dist_c > 8)
				or (y == 45 and dist_c > 5)
			)
			if is_shore_border:
				return _make_info(5, "south_lighthouse", "sand", 0.0, true, false, false, false, false, "南岬灯塔与海鲜半岛")
			return _make_info(5, "south_lighthouse", "peninsula", 0.0, true, false, false, false, false, "南岬灯塔与海鲜半岛")
		return _make_info(1, "cat_main_street", "water", 0.0, false, false, true, false, false, "南岬海域")

	# 5. Stage 4: 西侧热泉溪与卡皮巴拉竹林温泉谷 (x <= 10, 另含山巅西侧林缘 x in 11..12, y <= 7)
	if x == 10:
		if y >= 9 and y < bay_north:
			if y == 22 or y == 23 or y == 17:
				return _make_info(4, "capybara_onsen", "red_bridge", 0.0, false, true, false, true, false, "卡皮巴拉竹林温泉谷")
			return _make_info(4, "capybara_onsen", "hot_stream", 0.0, false, false, true, false, false, "卡皮巴拉竹林温泉谷")
		return _make_info(4, "capybara_onsen", "forest_edge", 0.0, false, false, false, false, false, "卡皮巴拉竹林温泉谷")

	if x <= 9:
		if y < 8:
			return _make_info(4, "capybara_onsen", "forest_edge", 0.0, false, false, false, false, false, "卡皮巴拉竹林温泉谷")
		# 竹林温泉谷环路与双桥连接道
		if (y == 22 or y == 23) and x >= 2:
			return _make_info(4, "capybara_onsen", "road", 0.0, false, true, false, false, false, "卡皮巴拉竹林温泉谷")
		if y == 17 and x >= 7:
			return _make_info(4, "capybara_onsen", "road", 0.0, false, true, false, false, false, "卡皮巴拉竹林温泉谷")
		if (x == 2 or x == 7) and y >= 13 and y <= 28:
			return _make_info(4, "capybara_onsen", "road", 0.0, false, true, false, false, false, "卡皮巴拉竹林温泉谷")
		if (y == 13 or y == 28) and x >= 2 and x <= 7:
			return _make_info(4, "capybara_onsen", "road", 0.0, false, true, false, false, false, "卡皮巴拉竹林温泉谷")
		return _make_info(4, "capybara_onsen", "bamboo", 0.0, true, false, false, false, false, "卡皮巴拉竹林温泉谷")

	if (x == 11 or x == 12) and y <= 7:
		return _make_info(4, "capybara_onsen", "forest_edge", 0.0, false, false, false, false, false, "卡皮巴拉竹林温泉谷")

	# 6. Stage 3: 东溪与汪汪公园 (x >= 35, 另含山巅东侧林缘 x in 33..34, y <= 7)
	if x == 35:
		if y >= 9 and y < bay_north:
			if y == 22 or y == 23 or y == 17:
				return _make_info(3, "dog_park", "bridge", 0.0, false, true, false, true, false, "汪汪公园与东港")
			return _make_info(3, "dog_park", "stream", 0.0, false, false, true, false, false, "汪汪公园与东港")
		return _make_info(3, "dog_park", "forest_edge", 0.0, false, false, false, false, false, "汪汪公园与东港")

	if x >= 36:
		if y < 8:
			return _make_info(3, "dog_park", "forest_edge", 0.0, false, false, false, false, false, "汪汪公园与东港")
		# 汪汪公园大草坡环园慢跑道与双桥连接道
		if (y == 22 or y == 23) and x <= 45:
			return _make_info(3, "dog_park", "road", 0.0, false, true, false, false, false, "汪汪公园与东港")
		if y == 17 and x <= 38:
			return _make_info(3, "dog_park", "road", 0.0, false, true, false, false, false, "汪汪公园与东港")
		if (x == 38 or x == 45) and y >= 13 and y <= 28:
			return _make_info(3, "dog_park", "road", 0.0, false, true, false, false, false, "汪汪公园与东港")
		if (y == 13 or y == 28) and x >= 38 and x <= 45:
			return _make_info(3, "dog_park", "road", 0.0, false, true, false, false, false, "汪汪公园与东港")
		return _make_info(3, "dog_park", "dog", 0.0, true, false, false, false, false, "汪汪公园与东港")

	if (x == 33 or x == 34) and y <= 7:
		return _make_info(3, "dog_park", "forest_edge", 0.0, false, false, false, false, false, "汪汪公园与东港")

	# 7. Stage 1: 中央渔港初心商街 (x: 11..34, y: 16..bay_north-1)
	# 6×6 中央喷泉广场
	if x >= 20 and x <= 25 and y >= 20 and y <= 25:
		return _make_info(1, "cat_main_street", "plaza", 0.0, false, true, false, false, false, "渔港初心商街")
	# 十字主干道
	if x == 22 or x == 23 or y == 22 or y == 23:
		return _make_info(1, "cat_main_street", "road", 0.0, false, true, false, false, false, "渔港初心商街")
	# 商街外环林荫散步路网（连通北坡四石阶、东西双桥与滨海栈道，猫猫活动空间极其宽敞）
	if y == 17:
		return _make_info(1, "cat_main_street", "road", 0.0, false, true, false, false, false, "渔港初心商街")
	if x == 14 and y >= 16 and y < bay_north:
		return _make_info(1, "cat_main_street", "road", 0.0, false, true, false, false, false, "渔港初心商街")
	if x == 31 and y >= 16 and y <= 28:
		return _make_info(1, "cat_main_street", "road", 0.0, false, true, false, false, false, "渔港初心商街")
	if y == 28 and x >= 14 and x <= 31:
		return _make_info(1, "cat_main_street", "road", 0.0, false, true, false, false, false, "渔港初心商街")
	# 滨海木栈道（随月牙湾岸线自然转折，带 L 形转角衔接保证 100% 四向连通；西段一阶开放，东港船埠段随三阶解锁）
	if x >= 12 and x <= 33:
		var left_bn: int = get_bay_north(maxi(12, x - 1))
		var right_bn: int = get_bay_north(mini(33, x + 1))
		var walk_top: int = mini(bay_north, mini(left_bn, right_bn)) - 1
		if y >= walk_top and y <= bay_north - 1:
			if x >= 30:
				return _make_info(3, "dog_park", "pier_walk", 0.0, false, true, false, false, false, "汪汪公园与东港")
			return _make_info(1, "cat_main_street", "pier_walk", 0.0, false, true, false, false, false, "渔港初心商街")
	# 东渔港货栈区（三阶解锁）
	if x >= 30 and y >= 29:
		return _make_info(3, "dog_park", "grass", 0.0, true, false, false, false, false, "汪汪公园与东港")
	return _make_info(1, "cat_main_street", "grass", 0.0, true, false, false, false, false, "渔港初心商街")


static func get_elevation(cell: Vector2i) -> float:
	return float(get_cell_info(cell).get("elev", 0.0))


static func is_cell_unlocked(cell: Vector2i, unlocked_districts: Array) -> bool:
	if cell.x < 0 or cell.x >= WORLD_SIZE or cell.y < 0 or cell.y >= WORLD_SIZE:
		return false
	var info: Dictionary = get_cell_info(cell)
	var dist_id: String = str(info.get("district_id", ""))
	if dist_id == "cat_main_street" or int(info.get("stage", 0)) <= 1:
		return true
	return unlocked_districts.has(dist_id)


static func is_anchor_cell(cell: Vector2i, exclude_building_id: String = "") -> Dictionary:
	for anchor in ANCHOR_DEFS:
		var aid: String = str(anchor.get("id", ""))
		if exclude_building_id != "" and aid == exclude_building_id:
			continue
		var origin: Vector2i = anchor["origin"] as Vector2i
		var fp: Vector2i = anchor["footprint"] as Vector2i
		if cell.x >= origin.x and cell.x < origin.x + fp.x and cell.y >= origin.y and cell.y < origin.y + fp.y:
			return anchor
	return {}


static func get_stage_def(district_id: String) -> Dictionary:
	for stage_def in STAGE_DEFS:
		if str(stage_def.get("district_id", "")) == district_id:
			return stage_def
	return {}


static func count_unlocked_buildable_grass(unlocked_districts: Array) -> int:
	var count: int = 0
	for x in range(WORLD_SIZE):
		for y in range(WORLD_SIZE):
			var c := Vector2i(x, y)
			var info: Dictionary = get_cell_info(c)
			if bool(info.get("buildable", false)) and is_cell_unlocked(c, unlocked_districts):
				if is_anchor_cell(c).is_empty():
					count += 1
	return count


static func find_nearest_free_stage1_cell(preferred: Vector2i, footprint: Vector2i, occupied: Dictionary) -> Vector2i:
	var fp_x: int = maxi(1, footprint.x)
	var fp_y: int = maxi(1, footprint.y)
	var best_cell := Vector2i(-1, -1)
	var best_dist_sq: int = 1 << 30
	var best_manhattan: int = 1 << 30

	for y in range(WORLD_SIZE - fp_y + 1):
		for x in range(WORLD_SIZE - fp_x + 1):
			var origin := Vector2i(x, y)
			var valid: bool = true
			for dx in range(fp_x):
				for dy in range(fp_y):
					var c := Vector2i(x + dx, y + dy)
					if occupied.has(c):
						valid = false
						break
					var info: Dictionary = get_cell_info(c)
					if int(info.get("stage", 0)) != 1 or not bool(info.get("buildable", false)):
						valid = false
						break
					if not is_anchor_cell(c).is_empty():
						valid = false
						break
				if not valid:
					break
			if not valid:
				continue
			var d_x: int = origin.x - preferred.x
			var d_y: int = origin.y - preferred.y
			var dist_sq: int = d_x * d_x + d_y * d_y
			var manhattan: int = absi(d_x) + absi(d_y)
			if dist_sq < best_dist_sq or (dist_sq == best_dist_sq and manhattan < best_manhattan):
				best_dist_sq = dist_sq
				best_manhattan = manhattan
				best_cell = origin

	return best_cell
