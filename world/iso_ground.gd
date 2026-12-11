extends Node2D

## 2.5D 暖绘本风 48×48 六阶大世界等距地面层（三层立体石砌台地、月牙海湾、双溪木桥/朱红竹桥、跨海石拱桥、六大地貌生态与未解锁柔雾云层）

const MIN_MAP_SIZE: int = TownMapLayout.WORLD_SIZE
const MAX_MAP_SIZE: int = TownMapLayout.WORLD_SIZE
const SCENIC_PAD: int = 8

const COLOR_BACKDROP := Color("#C2DCAA")
const COLOR_OCEAN_BACKDROP := Color("#6AB5D3")

# 兼容旧版 UI 静态查询（保留至版图扩建弹窗全面迁移至六阶解锁）
const EXPANSION_TIERS: Array[Dictionary] = [
	{
		"size": 24,
		"cost": 450,
		"required_mayor_level": 3,
		"title": "扩建小镇至 24×24（新增外环商业街区）",
	},
	{
		"size": 28,
		"cost": 900,
		"required_mayor_level": 5,
		"title": "扩建小镇至 28×28（海滨萌宠大都市版图）",
	},
]

var MAP_SIZE: int = TownMapLayout.WORLD_SIZE
var unlocked_districts: Array[String] = ["cat_main_street"]

var road_cells: Dictionary = {}
var water_cells: Dictionary = {}
var preview_cells: Array[Vector2i] = []
var preview_valid: bool = true

# 统一暖绘本调色板
const COLOR_OUTLINE := Color("#4A3525", 0.13)
const COLOR_GRASS_A := Color("#B5D79D")
const COLOR_GRASS_B := Color("#AED196")
const COLOR_TERRACE_A := Color("#C3DC94")
const COLOR_TERRACE_B := Color("#BBD58C")
const COLOR_DOG_A := Color("#CCE19E")
const COLOR_DOG_B := Color("#C3D994")
const COLOR_BAMBOO_A := Color("#9CC99E")
const COLOR_BAMBOO_B := Color("#93C196")
const COLOR_PENINSULA_A := Color("#AFD6A3")
const COLOR_PENINSULA_B := Color("#A6CE9A")
const COLOR_SAND_A := Color("#F1E0B9")
const COLOR_SAND_B := Color("#E9D6AC")
const COLOR_SAKURA_A := Color("#C7D8AA")
const COLOR_SAKURA_B := Color("#BED1A1")
const COLOR_FOREST_A := Color("#8FB784")
const COLOR_FOREST_B := Color("#86AF7B")
const COLOR_OUTER_GRASS_A := Color("#C2DCAA")
const COLOR_OUTER_GRASS_B := Color("#BAD6A1")

const COLOR_GRASS_TUFT := Color("#7FA966", 0.65)
const COLOR_BAMBOO_MOSS := Color("#6E9E75", 0.55)

const COLOR_ROAD_A := Color("#EFE3CE")
const COLOR_ROAD_B := Color("#E8D9BE")
const COLOR_PLAZA_A := Color("#F4E9D5")
const COLOR_PLAZA_B := Color("#ECDEC5")
const COLOR_SHRINE_ROAD_A := Color("#F5E7DF")
const COLOR_SHRINE_ROAD_B := Color("#EDDBD1")
const COLOR_ROAD_GROUT := Color("#B89F80", 0.38)
const COLOR_CURB := Color("#D8C3A0")

const COLOR_BOARDWALK_A := Color("#E2C59B")
const COLOR_BOARDWALK_B := Color("#D9BA8E")
const COLOR_BOARDWALK_SEAM := Color("#A47E52", 0.48)

const COLOR_BRIDGE_DECK := Color("#DFC49C")
const COLOR_BRIDGE_PLANK := Color("#B58E63", 0.55)
const COLOR_BRIDGE_RAIL := Color("#C49464")
const COLOR_RED_BRIDGE_DECK := Color("#E0BD95")
const COLOR_RED_RAIL := Color("#D45B47")
const COLOR_RED_RAIL_DARK := Color("#8C2D22", 0.82)
const COLOR_STONE_BRIDGE_A := Color("#EDE4D5")
const COLOR_STONE_BRIDGE_B := Color("#E4D9C7")
const COLOR_STONE_PARAPET := Color("#D6C7B0")

const COLOR_WATER_SHALLOW := Color("#84CDE2")
const COLOR_WATER_MID := Color("#74C1DA")
const COLOR_WATER_DEEP := Color("#64B3D1")
const COLOR_STREAM_A := Color("#89D0E4")
const COLOR_STREAM_B := Color("#7EC6DC")
const COLOR_HOT_STREAM_A := Color("#7CD3CF")
const COLOR_HOT_STREAM_B := Color("#70C8C5")

const COLOR_CLIFF_LIGHT := Color("#D5BF9D")
const COLOR_CLIFF_DARK := Color("#BEA481")
const COLOR_CLIFF_MORTAR := Color("#8C7254", 0.50)
const COLOR_CLIFF_INK := Color("#4A3525", 0.45)
const COLOR_STAIRS_TREAD := Color("#EDE2CE")
const COLOR_STAIRS_RISER := Color("#C9B393")
const COLOR_FENCE_OUTLINE := Color("#4A3525", 0.72)


func _ready() -> void:
	MAP_SIZE = TownMapLayout.WORLD_SIZE
	_rebuild_terrain_cache()
	queue_redraw()


func set_map_size(_new_size: int) -> void:
	MAP_SIZE = TownMapLayout.WORLD_SIZE
	_rebuild_terrain_cache()
	queue_redraw()


func set_unlocked_districts(districts: Array) -> void:
	unlocked_districts.clear()
	unlocked_districts.append("cat_main_street")
	for entry_var in districts:
		var dist_id: String = str(entry_var)
		if not dist_id.is_empty() and not unlocked_districts.has(dist_id):
			unlocked_districts.append(dist_id)
	_rebuild_terrain_cache()
	queue_redraw()


static func get_next_expansion_tier(current_size: int) -> Dictionary:
	for tier in EXPANSION_TIERS:
		if int(tier.get("size", 0)) > current_size:
			return tier
	return {}


static func count_buildable_grass(_map_size: int) -> int:
	return TownMapLayout.count_unlocked_buildable_grass(["cat_main_street"])


func _rebuild_terrain_cache() -> void:
	road_cells.clear()
	water_cells.clear()
	for x in range(MAP_SIZE):
		for y in range(MAP_SIZE):
			var c := Vector2i(x, y)
			var info: Dictionary = TownMapLayout.get_cell_info(c)
			var unlocked: bool = TownMapLayout.is_cell_unlocked(c, unlocked_districts)
			if bool(info.get("is_road", false)) and unlocked:
				road_cells[c] = true
			if bool(info.get("is_water", false)):
				water_cells[c] = true


func is_inside_map(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < MAP_SIZE and cell.y >= 0 and cell.y < MAP_SIZE


func is_road(cell: Vector2i) -> bool:
	return road_cells.has(cell)


func is_water(cell: Vector2i) -> bool:
	return water_cells.has(cell)


func is_cell_unlocked(cell: Vector2i) -> bool:
	if not is_inside_map(cell):
		return false
	return TownMapLayout.is_cell_unlocked(cell, unlocked_districts)


func is_cell_buildable(cell: Vector2i) -> bool:
	if not is_inside_map(cell):
		return false
	if not is_cell_unlocked(cell):
		return false
	var info: Dictionary = TownMapLayout.get_cell_info(cell)
	return bool(info.get("buildable", false))


func set_build_preview(cells: Array[Vector2i], valid: bool) -> void:
	preview_cells = cells
	preview_valid = valid
	queue_redraw()


func clear_build_preview() -> void:
	if preview_cells.is_empty():
		return
	preview_cells.clear()
	queue_redraw()


func _cell_hash(x: int, y: int, salt: int = 0) -> int:
	var h: int = (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	return absi(h)


func _outer_fade_factor(x: int, y: int) -> float:
	var dx: int = 0
	if x < 0:
		dx = -x
	elif x >= MAP_SIZE:
		dx = x - (MAP_SIZE - 1)
	var dy: int = 0
	if y < 0:
		dy = -y
	elif y >= MAP_SIZE:
		dy = y - (MAP_SIZE - 1)
	var dist: float = float(maxi(dx, dy))
	return clampf((dist - 2.0) / float(SCENIC_PAD - 2), 0.0, 1.0)


func _draw() -> void:
	# 1. 最底层暖阳田园与南侧远海无缝底色
	var bg_center: Vector2 = IsoGrid.grid_to_world(Vector2i(MAP_SIZE / 2, MAP_SIZE / 2))
	draw_rect(Rect2(bg_center - Vector2(11000.0, 11000.0), Vector2(22000.0, 22000.0)), COLOR_BACKDROP, true)

	# 南侧开阔远海地平线（从月牙海湾北岸向南方无限延展，消除镜头拉远时的色块断层）
	var horizon_y: int = TownMapLayout.get_bay_north(0)
	var sea_west: Vector2 = IsoGrid.grid_to_world(Vector2i(-SCENIC_PAD - 36, horizon_y))
	var sea_east: Vector2 = IsoGrid.grid_to_world(Vector2i(MAP_SIZE + SCENIC_PAD + 36, horizon_y))
	var sea_south_e: Vector2 = sea_east + Vector2(5400.0, 8200.0)
	var sea_south_w: Vector2 = sea_west + Vector2(-5400.0, 8200.0)
	draw_colored_polygon(PackedVector2Array([sea_west, sea_east, sea_south_e, sea_south_w]), COLOR_OCEAN_BACKDROP)

	# 2. 严格等距画家顺序（s = x + y 从北至南）绘制外圈远景 + 48×48 三层立体地形
	var min_coord: int = -SCENIC_PAD
	var max_coord: int = MAP_SIZE + SCENIC_PAD - 1
	var min_s: int = min_coord * 2
	var max_s: int = max_coord * 2

	for s in range(min_s, max_s + 1):
		var x_start: int = maxi(min_coord, s - max_coord)
		var x_end: int = mini(max_coord, s - min_coord)
		for x in range(x_start, x_end + 1):
			var y: int = s - x
			var c := Vector2i(x, y)
			if is_inside_map(c):
				_draw_map_tile(c)
			else:
				_draw_scenic_tile(x, y)

	# 3. 未解锁区域暖绘本半透明云雾层（可隐约望见高台、桥梁与灯塔轮廓）
	for s in range(0, (MAP_SIZE - 1) * 2 + 1):
		var x_start: int = maxi(0, s - (MAP_SIZE - 1))
		var x_end: int = mini(MAP_SIZE - 1, s)
		for x in range(x_start, x_end + 1):
			var y: int = s - x
			var c := Vector2i(x, y)
			if not is_cell_unlocked(c):
				_draw_locked_cloud_tile(c)

	# 4. 建造/移动模式高程自适应占地预览高亮
	if not preview_cells.is_empty():
		var hl: Color = Color(0.35, 0.85, 0.45, 0.46) if preview_valid else Color(0.95, 0.35, 0.35, 0.46)
		var border: Color = Color(0.18, 0.62, 0.28, 0.95) if preview_valid else Color(0.85, 0.2, 0.2, 0.95)
		for pc in preview_cells:
			var elev: float = TownMapLayout.get_elevation(pc)
			var center: Vector2 = IsoGrid.grid_to_world_elev(pc, elev)
			var pts: PackedVector2Array = IsoGrid.diamond_points(center, 0.96)
			draw_colored_polygon(pts, hl)
			draw_polyline(pts + PackedVector2Array([pts[0]]), border, 2.6, true)


func _draw_scenic_tile(x: int, y: int) -> void:
	var center: Vector2 = IsoGrid.grid_to_world(Vector2i(x, y))
	var pts: PackedVector2Array = IsoGrid.diamond_points(center, 1.015)
	var fade: float = _outer_fade_factor(x, y)
	var clamped_x: int = clampi(x, 0, MAP_SIZE - 1)
	var bay_north: int = TownMapLayout.get_bay_north(clamped_x)

	if y >= bay_north:
		var base_col: Color = COLOR_WATER_MID if (x + y) % 2 == 0 else COLOR_WATER_DEEP
		var col: Color = base_col.lerp(COLOR_OCEAN_BACKDROP, fade)
		draw_colored_polygon(pts, col)
		if fade < 0.72:
			var h: int = _cell_hash(x, y, 31)
			if h % 3 == 0:
				var alpha: float = (1.0 - fade) * 0.34
				var ox: float = float((h % 20) - 10)
				draw_line(center + Vector2(ox - 14.0, 2.0), center + Vector2(ox + 14.0, 2.0), Color(1.0, 1.0, 1.0, alpha), 1.8, true)
		return

	var grass_col: Color
	if x >= MAP_SIZE and y >= 8:
		grass_col = COLOR_DOG_A if (x + y) % 2 == 0 else COLOR_DOG_B
	elif x < 0 and y >= 8:
		grass_col = COLOR_BAMBOO_A if (x + y) % 2 == 0 else COLOR_BAMBOO_B
	elif y < 0:
		grass_col = COLOR_FOREST_A if (x + y) % 2 == 0 else COLOR_FOREST_B
	else:
		grass_col = COLOR_OUTER_GRASS_A if (x + y) % 2 == 0 else COLOR_OUTER_GRASS_B

	grass_col = grass_col.lerp(COLOR_BACKDROP, fade)
	draw_colored_polygon(pts, grass_col)

	var detail_alpha: float = 1.0 - fade * 0.9
	if detail_alpha > 0.14:
		var h: int = _cell_hash(x, y, 7)
		if h % 3 == 0:
			var gp: Vector2 = center + Vector2(float((h % 32) - 16), float(((h / 7) % 16) - 8))
			var tc := Color(COLOR_GRASS_TUFT.r, COLOR_GRASS_TUFT.g, COLOR_GRASS_TUFT.b, COLOR_GRASS_TUFT.a * detail_alpha)
			draw_line(gp, gp + Vector2(-4.0, -7.0), tc, 1.7, true)
			draw_line(gp, gp + Vector2(1.0, -9.0), tc, 1.7, true)
			draw_line(gp, gp + Vector2(5.0, -6.0), tc, 1.7, true)


func _draw_map_tile(cell: Vector2i) -> void:
	var x: int = cell.x
	var y: int = cell.y
	var info: Dictionary = TownMapLayout.get_cell_info(cell)
	var elev: float = float(info.get("elev", 0.0))
	var ctype: String = str(info.get("type", "grass"))
	var center: Vector2 = IsoGrid.grid_to_world_elev(cell, elev)
	var pts: PackedVector2Array = IsoGrid.diamond_points(center, 1.01)

	# 1. 若当前地块高于 +y 或 +x 相邻地块，绘制石砌挡土墙（Ishigaki 立体崖面）
	if elev > 0.0 and ctype != "stairs":
		var south_elev: float = TownMapLayout.get_elevation(Vector2i(x, y + 1))
		if elev > south_elev + 0.01:
			var drop_y: float = (elev - south_elev) * IsoGrid.ELEV_STEP_PX
			_draw_retaining_wall_face(pts[3], pts[2], drop_y, true, ctype)
		var east_elev: float = TownMapLayout.get_elevation(Vector2i(x + 1, y))
		if elev > east_elev + 0.01:
			var drop_x: float = (elev - east_elev) * IsoGrid.ELEV_STEP_PX
			_draw_retaining_wall_face(pts[1], pts[2], drop_x, false, ctype)

	# 2. 按地貌类型绘制地表材质与手绘细节
	match ctype:
		"stairs":
			_draw_stairs_tile(x, y, center, elev, int(info.get("stage", 2)))
		"stone_bridge":
			_draw_water_tile(x, y, center, pts, "water")
			_draw_stone_bridge_tile(x, y, center)
		"bridge":
			_draw_water_tile(x, y, center, pts, "stream")
			_draw_wood_bridge_tile(x, y, center, false)
		"red_bridge":
			_draw_water_tile(x, y, center, pts, "hot_stream")
			_draw_wood_bridge_tile(x, y, center, true)
		"pier":
			_draw_water_tile(x, y, center, pts, "water")
			_draw_pier_tile(x, y, center)
		"water", "stream", "hot_stream":
			_draw_water_tile(x, y, center, pts, ctype)
		"plaza":
			_draw_plaza_tile(x, y, center, pts)
		"shrine_road":
			_draw_shrine_road_tile(x, y, center, pts)
		"pier_walk":
			_draw_boardwalk_tile(x, y, center, pts)
		"road":
			_draw_road_tile(x, y, center, pts, elev)
		_:
			_draw_biome_ground_tile(x, y, center, pts, ctype)

	# 3. 台地崖边青草/落樱垂挂滚边，强化立体层次
	if elev > 0.0 and ctype != "stairs":
		var lip_col: Color = Color("#F5B8C8", 0.72) if ctype == "sakura" else Color("#8FB870", 0.72)
		if elev > TownMapLayout.get_elevation(Vector2i(x, y + 1)) + 0.01:
			draw_line(pts[3], pts[2], lip_col, 3.2, true)
		if elev > TownMapLayout.get_elevation(Vector2i(x + 1, y)) + 0.01:
			draw_line(pts[1], pts[2], lip_col.darkened(0.10), 3.2, true)


func _draw_retaining_wall_face(p_a: Vector2, p_b: Vector2, drop_px: float, is_sunlit: bool, ctype: String) -> void:
	var base_col: Color = COLOR_CLIFF_LIGHT if is_sunlit else COLOR_CLIFF_DARK
	if ctype == "sakura" or ctype == "shrine_road":
		base_col = base_col.lerp(Color("#DFCFC4"), 0.22)
	var b_a: Vector2 = p_a + Vector2(0.0, drop_px)
	var b_b: Vector2 = p_b + Vector2(0.0, drop_px)
	draw_colored_polygon(PackedVector2Array([p_a, p_b, b_b, b_a]), base_col)

	# 水平石层砌缝（每 12px 一层块石，双层台地自动呈 4 层石垣）
	var courses: int = maxi(1, int(round(drop_px / 12.0)))
	for i in range(1, courses):
		var frac: float = float(i) / float(courses)
		var l_a: Vector2 = p_a.lerp(b_a, frac)
		var l_b: Vector2 = p_b.lerp(b_b, frac)
		draw_line(l_a, l_b, COLOR_CLIFF_MORTAR, 1.4, true)

	# 错缝竖向石砖接缝
	var even_offsets := PackedFloat32Array([0.33, 0.68])
	var odd_offsets := PackedFloat32Array([0.20, 0.52, 0.84])
	for i in range(courses):
		var top_f: float = float(i) / float(courses)
		var bot_f: float = float(i + 1) / float(courses)
		var offsets: PackedFloat32Array = even_offsets if i % 2 == 0 else odd_offsets
		for t: float in offsets:
			var top_pt: Vector2 = p_a.lerp(p_b, t) + Vector2(0.0, drop_px * top_f)
			var bot_pt: Vector2 = p_a.lerp(p_b, t) + Vector2(0.0, drop_px * bot_f)
			draw_line(top_pt, bot_pt, COLOR_CLIFF_MORTAR, 1.3, true)

	draw_line(p_a, p_b, COLOR_CLIFF_INK, 1.7, true)
	draw_line(b_a, b_b, COLOR_CLIFF_INK, 1.6, true)


func _draw_stairs_tile(x: int, y: int, center: Vector2, elev: float, stage: int) -> void:
	# 台阶沿 +y 方向从 (elev + 0.5) 逐级下降至 (elev - 0.5)
	var half_rise: float = 0.5 * IsoGrid.ELEV_STEP_PX
	var base_pts: PackedVector2Array = IsoGrid.diamond_points(center, 1.0)
	var top_l: Vector2 = base_pts[0] + Vector2(0.0, -half_rise)
	var top_r: Vector2 = base_pts[1] + Vector2(0.0, -half_rise)
	var bot_l: Vector2 = base_pts[3] + Vector2(0.0, half_rise)
	var bot_r: Vector2 = base_pts[2] + Vector2(0.0, half_rise)

	# 底座石面衬底（防缝隙）
	var tread_col: Color = COLOR_SHRINE_ROAD_A if stage == 6 else COLOR_STAIRS_TREAD
	var riser_col: Color = Color("#D6BDB2") if stage == 6 else COLOR_STAIRS_RISER
	draw_colored_polygon(PackedVector2Array([top_l, top_r, bot_r, bot_l]), riser_col)

	var step_count: int = 4
	var step_drop: float = (IsoGrid.ELEV_STEP_PX) / float(step_count)
	for i in range(step_count):
		var t0: float = float(i) / float(step_count)
		var t1: float = float(i + 1) / float(step_count)
		var y_off: float = -half_rise + float(i) * step_drop
		var a0: Vector2 = base_pts[0].lerp(base_pts[3], t0) + Vector2(0.0, y_off)
		var b0: Vector2 = base_pts[1].lerp(base_pts[2], t0) + Vector2(0.0, y_off)
		var a1: Vector2 = base_pts[0].lerp(base_pts[3], t1) + Vector2(0.0, y_off)
		var b1: Vector2 = base_pts[1].lerp(base_pts[2], t1) + Vector2(0.0, y_off)

		# 踏面
		var col_t: Color = tread_col if i % 2 == 0 else tread_col.darkened(0.04)
		draw_colored_polygon(PackedVector2Array([a0, b0, b1, a1]), col_t)
		# 立面踢脚
		draw_colored_polygon(PackedVector2Array([
			a1, b1, b1 + Vector2(0.0, step_drop), a1 + Vector2(0.0, step_drop)
		]), riser_col)
		draw_line(a1, b1, COLOR_CLIFF_INK, 1.3, true)

	# 两侧护坡石缘（动态判定左右是否相邻石阶；六阶樱花长阶额外饰以朱红小灯柱点缀）
	var curb_col: Color = COLOR_RED_RAIL if stage == 6 else COLOR_CLIFF_DARK
	var has_left_stair: bool = str(TownMapLayout.get_cell_info(Vector2i(x - 1, y)).get("type", "")) == "stairs"
	var has_right_stair: bool = str(TownMapLayout.get_cell_info(Vector2i(x + 1, y)).get("type", "")) == "stairs"
	if not has_left_stair:
		draw_line(top_l, bot_l, curb_col, 3.2, true)
	if not has_right_stair:
		draw_line(top_r, bot_r, curb_col, 3.2, true)
	if stage == 6 and (not has_left_stair or not has_right_stair):
		var post_base: Vector2 = bot_l if not has_left_stair else bot_r
		draw_line(post_base, post_base + Vector2(0.0, -14.0), COLOR_RED_RAIL_DARK, 4.6, true)
		draw_line(post_base, post_base + Vector2(0.0, -13.0), COLOR_RED_RAIL, 2.8, true)
		draw_circle(post_base + Vector2(0.0, -15.0), 3.0, Color("#FFE2A8"))

	# 保证 elev 与 y 参数使用清晰无警告
	if elev < -99.0 and y < -99:
		return


func _draw_stone_bridge_tile(x: int, y: int, center: Vector2) -> void:
	var deck_pts: PackedVector2Array = IsoGrid.diamond_points(center + Vector2(0.0, -3.0), 0.98)
	# 桥侧厚度阴影
	var thick: float = 10.0
	draw_colored_polygon(PackedVector2Array([
		deck_pts[1], deck_pts[2], deck_pts[2] + Vector2(0.0, thick), deck_pts[1] + Vector2(0.0, thick)
	]), COLOR_CLIFF_DARK)
	draw_colored_polygon(PackedVector2Array([
		deck_pts[3], deck_pts[2], deck_pts[2] + Vector2(0.0, thick), deck_pts[3] + Vector2(0.0, thick)
	]), COLOR_CLIFF_LIGHT)

	var col: Color = COLOR_STONE_BRIDGE_A if x % 2 == 0 else COLOR_STONE_BRIDGE_B
	draw_colored_polygon(deck_pts, col)
	draw_polyline(deck_pts + PackedVector2Array([deck_pts[0]]), Color("#4A3525", 0.34), 1.5, true)

	# 桥面条石接缝
	for step: float in [0.25, 0.5, 0.75]:
		var a: Vector2 = deck_pts[3].lerp(deck_pts[0], step)
		var b: Vector2 = deck_pts[2].lerp(deck_pts[1], step)
		draw_line(a, b, COLOR_ROAD_GROUT, 1.3, true)

	# 跨海石桥双侧石砌矮护栏（动态判定桥面外缘）
	if str(TownMapLayout.get_cell_info(Vector2i(x - 1, y)).get("type", "")) != "stone_bridge":
		_draw_stone_parapet(deck_pts[0], deck_pts[3])
	if str(TownMapLayout.get_cell_info(Vector2i(x + 1, y)).get("type", "")) != "stone_bridge":
		_draw_stone_parapet(deck_pts[1], deck_pts[2])


func _draw_stone_parapet(a: Vector2, b: Vector2) -> void:
	var h: float = 11.0
	draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0.0, -h), a + Vector2(0.0, -h)]), COLOR_STONE_PARAPET)
	draw_line(a + Vector2(0.0, -h), b + Vector2(0.0, -h), COLOR_CLIFF_INK, 2.0, true)
	for t: float in [0.15, 0.5, 0.85]:
		var p: Vector2 = a.lerp(b, t)
		draw_line(p, p + Vector2(0.0, -h - 3.0), COLOR_CLIFF_INK, 4.4, true)
		draw_line(p, p + Vector2(0.0, -h - 2.0), COLOR_STONE_BRIDGE_A, 2.6, true)


func _draw_wood_bridge_tile(x: int, y: int, center: Vector2, is_red_bamboo: bool) -> void:
	var deck_pts: PackedVector2Array = IsoGrid.diamond_points(center + Vector2(0.0, -2.0), 0.98)
	var deck_col: Color = COLOR_RED_BRIDGE_DECK if is_red_bamboo else COLOR_BRIDGE_DECK
	draw_colored_polygon(deck_pts, deck_col)
	draw_polyline(deck_pts + PackedVector2Array([deck_pts[0]]), Color("#4A3525", 0.38), 1.5, true)

	# 跨溪木桥沿 +x 方向铺设横向木板
	for step: float in [0.22, 0.44, 0.66, 0.84]:
		var a: Vector2 = deck_pts[0].lerp(deck_pts[1], step)
		var b: Vector2 = deck_pts[3].lerp(deck_pts[2], step)
		draw_line(a, b, COLOR_BRIDGE_PLANK, 1.5, true)

	# 两侧护栏（自动适配单格便桥与双格主桥）
	var rail_col: Color = COLOR_RED_RAIL if is_red_bamboo else COLOR_BRIDGE_RAIL
	var rail_outline: Color = COLOR_RED_RAIL_DARK if is_red_bamboo else COLOR_FENCE_OUTLINE
	if not bool(TownMapLayout.get_cell_info(Vector2i(x, y - 1)).get("is_bridge", false)):
		_draw_bridge_railing(deck_pts[0], deck_pts[1], rail_col, rail_outline, is_red_bamboo)
	if not bool(TownMapLayout.get_cell_info(Vector2i(x, y + 1)).get("is_bridge", false)):
		_draw_bridge_railing(deck_pts[3], deck_pts[2], rail_col, rail_outline, is_red_bamboo)


func _draw_bridge_railing(a: Vector2, b: Vector2, rail_col: Color, outline_col: Color, gilded: bool) -> void:
	var h: float = 13.5
	draw_line(a + Vector2(0.0, -h * 0.5), b + Vector2(0.0, -h * 0.5), rail_col, 3.0, true)
	draw_line(a + Vector2(0.0, -h * 0.92), b + Vector2(0.0, -h * 0.92), outline_col, 4.4, true)
	draw_line(a + Vector2(0.0, -h * 0.92), b + Vector2(0.0, -h * 0.92), rail_col, 2.6, true)
	for t: float in [0.12, 0.5, 0.88]:
		var p: Vector2 = a.lerp(b, t)
		draw_line(p, p + Vector2(0.0, -h), outline_col, 4.2, true)
		draw_line(p, p + Vector2(0.0, -h + 1.0), rail_col, 2.4, true)
		if gilded:
			draw_circle(p + Vector2(0.0, -h - 1.5), 2.4, Color("#F6D07A"))


func _draw_pier_tile(x: int, y: int, center: Vector2) -> void:
	var deck_pts: PackedVector2Array = IsoGrid.diamond_points(center + Vector2(0.0, -3.0), 0.94)
	# 水下木桩支撑
	for corner: Vector2 in [deck_pts[1], deck_pts[2], deck_pts[3]]:
		draw_line(corner, corner + Vector2(0.0, 12.0), Color("#6B4E34", 0.85), 4.0, true)
	var col: Color = COLOR_BOARDWALK_A if (x + y) % 2 == 0 else COLOR_BOARDWALK_B
	draw_colored_polygon(deck_pts, col)
	draw_polyline(deck_pts + PackedVector2Array([deck_pts[0]]), Color("#5C412A", 0.55), 1.6, true)
	for step: float in [0.25, 0.5, 0.75]:
		var a: Vector2 = deck_pts[3].lerp(deck_pts[0], step)
		var b: Vector2 = deck_pts[2].lerp(deck_pts[1], step)
		draw_line(a, b, COLOR_BOARDWALK_SEAM, 1.4, true)


func _draw_water_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array, wtype: String) -> void:
	var w_col: Color
	if wtype == "hot_stream":
		w_col = COLOR_HOT_STREAM_A if (x + y) % 2 == 0 else COLOR_HOT_STREAM_B
	elif wtype == "stream":
		w_col = COLOR_STREAM_A if (x + y) % 2 == 0 else COLOR_STREAM_B
	else:
		var bay_n: int = TownMapLayout.get_bay_north(x)
		if y >= bay_n + 10:
			w_col = COLOR_WATER_DEEP
		elif y >= bay_n + 2:
			w_col = COLOR_WATER_MID if (x + y) % 2 == 0 else COLOR_WATER_DEEP
		else:
			w_col = COLOR_WATER_SHALLOW if (x + y) % 2 == 0 else COLOR_WATER_MID

	draw_colored_polygon(pts, w_col)

	# 靠北岸 / 西岸陆地接壤处绘制柔和驳岸厚度，增加临水立体感
	var north_info: Dictionary = TownMapLayout.get_cell_info(Vector2i(x, y - 1))
	if y > 0 and not bool(north_info.get("is_water", false)) and not bool(north_info.get("is_bridge", false)):
		var wall_h: float = 11.0
		var bank_col: Color = Color("#D8C29F") if str(north_info.get("type", "")) != "sand" else Color("#E2CBA0")
		draw_colored_polygon(PackedVector2Array([
			pts[0], pts[1], pts[1] + Vector2(0.0, wall_h), pts[0] + Vector2(0.0, wall_h)
		]), bank_col)
		draw_line(pts[0], pts[1], Color("#4A3525", 0.36), 1.8, true)

	var west_info: Dictionary = TownMapLayout.get_cell_info(Vector2i(x - 1, y))
	if x > 0 and not bool(west_info.get("is_water", false)) and not bool(west_info.get("is_bridge", false)):
		var wall_h_w: float = 10.0
		draw_colored_polygon(PackedVector2Array([
			pts[3], pts[0], pts[0] + Vector2(0.0, wall_h_w), pts[3] + Vector2(0.0, wall_h_w)
		]), COLOR_CLIFF_LIGHT)
		draw_line(pts[3], pts[0], Color("#4A3525", 0.34), 1.6, true)

	# 轻柔水波高光
	var h: int = _cell_hash(x, y, 1)
	if h % 2 == 0:
		var wave_off := Vector2(float((_cell_hash(x, y, 2) % 20) - 10), float((_cell_hash(x, y, 3) % 10) - 2))
		draw_line(center + wave_off + Vector2(-17.0, 3.0), center + wave_off + Vector2(13.0, 3.0), Color(1.0, 1.0, 1.0, 0.44), 1.9, true)
		draw_line(center + wave_off + Vector2(-5.0, 10.0), center + wave_off + Vector2(16.0, 10.0), Color(1.0, 1.0, 1.0, 0.26), 1.5, true)

	# 卡皮巴拉热泉溪独有袅袅暖雾
	if wtype == "hot_stream":
		if h % 2 == 0:
			var sx: float = float((h % 20) - 10)
			var sy: float = float(((h / 5) % 8) - 4)
			var sp: Vector2 = center + Vector2(sx, sy)
			draw_circle(sp + Vector2(-6.0, -5.0), 8.5, Color(1.0, 0.99, 0.96, 0.24))
			draw_circle(sp + Vector2(4.0, -10.0), 6.5, Color(1.0, 0.99, 0.96, 0.28))
			draw_circle(sp + Vector2(1.0, -16.0), 4.5, Color(1.0, 0.99, 0.96, 0.20))
	elif wtype == "water" and y < TownMapLayout.BAY_SOUTH and h % 11 == 0:
		# 月牙湾清澈水面偶尔点缀小睡莲/浮叶
		var lp: Vector2 = center + Vector2(float((h % 22) - 11), float(((h / 5) % 10) - 4))
		draw_set_transform(lp, 0.0, Vector2(1.12, 0.60))
		draw_circle(Vector2.ZERO, 9.5, Color("#73B369", 0.86))
		draw_arc(Vector2.ZERO, 9.5, 0.0, TAU, 14, Color("#4A3525", 0.42), 1.5, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if h % 22 == 0:
			draw_circle(lp + Vector2(2.0, -3.0), 3.8, Color("#F8BBD0"))
			draw_circle(lp + Vector2(2.0, -3.0), 1.5, Color("#FFE082"))


func _draw_plaza_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array) -> void:
	var col: Color = COLOR_PLAZA_A if (x + y) % 2 == 0 else COLOR_PLAZA_B
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), COLOR_ROAD_GROUT, 1.2, true)
	var inner_pts: PackedVector2Array = IsoGrid.diamond_points(center, 0.62)
	draw_polyline(inner_pts + PackedVector2Array([inner_pts[0]]), Color("#C8AF8C", 0.42), 1.2, true)


func _draw_shrine_road_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array) -> void:
	var col: Color = COLOR_SHRINE_ROAD_A if (x + y) % 2 == 0 else COLOR_SHRINE_ROAD_B
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color("#C4A59C", 0.36), 1.1, true)
	var mid_tl: Vector2 = pts[3].lerp(pts[0], 0.5)
	var mid_br: Vector2 = pts[1].lerp(pts[2], 0.5)
	draw_line(mid_tl, mid_br, Color("#C4A59C", 0.32), 1.1, true)
	# 樱花石道零星落瓣
	var h: int = _cell_hash(x, y, 41)
	if h % 2 == 0:
		var p1: Vector2 = center + Vector2(float((h % 28) - 14), float(((h / 7) % 14) - 7))
		draw_circle(p1, 2.6, Color("#F8BBD0", 0.85))
		draw_circle(p1 + Vector2(8.0, 4.0), 2.0, Color("#F48FB1", 0.72))


func _draw_boardwalk_tile(x: int, y: int, _center: Vector2, pts: PackedVector2Array) -> void:
	var col: Color = COLOR_BOARDWALK_A if (x + y) % 2 == 0 else COLOR_BOARDWALK_B
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color("#6B4E34", 0.32), 1.2, true)
	for step: float in [0.25, 0.5, 0.75]:
		var a: Vector2 = pts[0].lerp(pts[1], step)
		var b: Vector2 = pts[3].lerp(pts[2], step)
		draw_line(a, b, COLOR_BOARDWALK_SEAM, 1.3, true)


func _draw_road_tile(x: int, y: int, _center: Vector2, pts: PackedVector2Array, elev: float) -> void:
	var r_col: Color = COLOR_ROAD_A if (x + y) % 2 == 0 else COLOR_ROAD_B
	draw_colored_polygon(pts, r_col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), COLOR_ROAD_GROUT, 1.1, true)

	var mid_tl: Vector2 = pts[3].lerp(pts[0], 0.5)
	var mid_tr: Vector2 = pts[0].lerp(pts[1], 0.5)
	var mid_br: Vector2 = pts[1].lerp(pts[2], 0.5)
	var mid_bl: Vector2 = pts[2].lerp(pts[3], 0.5)
	draw_line(mid_tl, mid_br, COLOR_ROAD_GROUT, 1.2, true)
	draw_line(mid_tr, mid_bl, COLOR_ROAD_GROUT, 1.2, true)

	# 沿同高程草地边界绘制柔和路缘石
	var checks: Array[Dictionary] = [
		{"n": Vector2i(x - 1, y), "a": pts[3], "b": pts[0]},
		{"n": Vector2i(x, y - 1), "a": pts[0], "b": pts[1]},
		{"n": Vector2i(x + 1, y), "a": pts[1], "b": pts[2]},
		{"n": Vector2i(x, y + 1), "a": pts[2], "b": pts[3]},
	]
	for chk in checks:
		var nb: Vector2i = chk["n"] as Vector2i
		var n_info: Dictionary = TownMapLayout.get_cell_info(nb)
		if not bool(n_info.get("is_road", false)) and not bool(n_info.get("is_water", false)) and is_equal_approx(float(n_info.get("elev", 0.0)), elev):
			draw_line(chk["a"] as Vector2, chk["b"] as Vector2, COLOR_CURB, 3.4, true)


func _draw_biome_ground_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array, ctype: String) -> void:
	var even: bool = (x + y) % 2 == 0
	var g_col: Color
	match ctype:
		"plateau":
			g_col = COLOR_TERRACE_A if even else COLOR_TERRACE_B
		"dog":
			g_col = COLOR_DOG_A if even else COLOR_DOG_B
		"bamboo":
			g_col = COLOR_BAMBOO_A if even else COLOR_BAMBOO_B
		"peninsula":
			g_col = COLOR_PENINSULA_A if even else COLOR_PENINSULA_B
		"sand":
			g_col = COLOR_SAND_A if even else COLOR_SAND_B
		"sakura":
			g_col = COLOR_SAKURA_A if even else COLOR_SAKURA_B
		"forest_edge":
			g_col = COLOR_FOREST_A if even else COLOR_FOREST_B
		_:
			g_col = COLOR_GRASS_A if even else COLOR_GRASS_B

	draw_colored_polygon(pts, g_col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), COLOR_OUTLINE, 1.0, true)

	var h: int = _cell_hash(x, y, 7)

	# 沙滩细沙粒与小贝壳
	if ctype == "sand":
		if h % 2 == 0:
			var sp: Vector2 = center + Vector2(float((h % 30) - 15), float(((h / 5) % 14) - 7))
			draw_circle(sp, 2.0, Color("#D6BA8A", 0.72))
			draw_circle(sp + Vector2(9.0, 4.0), 1.6, Color("#FFF7E4", 0.75))
		if h % 5 == 0:
			var sh: Vector2 = center + Vector2(float(((h / 11) % 34) - 17), float(((h / 17) % 14) - 7))
			draw_circle(sh, 3.2, Color("#FFF4E0", 0.90))
			draw_arc(sh, 3.2, 0.0, PI, 8, Color("#D7A17E", 0.75), 1.4, true)
		return

	# 山脚林缘树影斑驳
	if ctype == "forest_edge":
		if h % 2 == 0:
			var fp: Vector2 = center + Vector2(float((h % 24) - 12), float(((h / 7) % 12) - 6))
			draw_circle(fp, 11.0, Color("#6F9B66", 0.42))
			draw_circle(fp + Vector2(8.0, -4.0), 8.0, Color("#7EA974", 0.45))
		return

	# 手绘草簇
	if h % 3 == 0:
		var ox: float = float((h % 36) - 18)
		var oy: float = float(((h / 7) % 18) - 9)
		var gp: Vector2 = center + Vector2(ox, oy)
		var tc: Color = COLOR_BAMBOO_MOSS if ctype == "bamboo" else COLOR_GRASS_TUFT
		draw_line(gp, gp + Vector2(-4.0, -7.0), tc, 1.8, true)
		draw_line(gp, gp + Vector2(1.0, -9.0), tc, 1.8, true)
		draw_line(gp, gp + Vector2(5.0, -6.0), tc, 1.8, true)

	# 生态专属地面点缀
	if ctype == "sakura":
		# 樱花山巅飘落的粉白花瓣
		var p_off: Vector2 = Vector2(float((h % 34) - 17), float(((h / 11) % 16) - 8))
		draw_circle(center + p_off, 3.0, Color("#F8BBD0", 0.88))
		if h % 2 == 0:
			draw_circle(center - p_off * 0.65, 2.4, Color("#FCE4EC", 0.85))
			draw_circle(center + Vector2(p_off.y, -p_off.x * 0.4), 2.2, Color("#F48FB1", 0.78))
	elif ctype == "bamboo":
		if h % 4 == 0:
			var mp: Vector2 = center + Vector2(float(((h / 13) % 34) - 17), float(((h / 19) % 14) - 7))
			draw_circle(mp, 5.5, Color("#79AD7D", 0.36))
			draw_circle(mp + Vector2(5.0, 2.0), 2.5, Color("#D8CFC0", 0.72))
	elif h % 5 == 0:
		# 暖色小野花（雏菊 / 奶油黄 / 粉樱）
		var fx: float = float(((h / 11) % 42) - 21)
		var fy: float = float(((h / 17) % 18) - 9)
		var fp: Vector2 = center + Vector2(fx, fy)
		var flower_col: Color
		if ctype == "dog" or ctype == "plateau":
			flower_col = Color("#FFE082") if (h % 2 == 0) else Color("#FFF8EC")
		else:
			flower_col = Color("#FFF8EC") if (h % 2 == 0) else (Color("#F7B7C4") if (h % 3 == 0) else Color("#FFE082"))
		draw_circle(fp, 3.5, flower_col)
		draw_circle(fp, 1.4, Color("#F2A65A"))


func _draw_locked_cloud_tile(cell: Vector2i) -> void:
	var elev: float = TownMapLayout.get_elevation(cell)
	var center: Vector2 = IsoGrid.grid_to_world_elev(cell, elev)
	var pts: PackedVector2Array = IsoGrid.diamond_points(center, 1.03)
	# 柔和暖绘本薄纱云雾，保留下方地貌轮廓的朦胧期待感
	draw_colored_polygon(pts, Color("#FFF6E8", 0.34))

	var h: int = _cell_hash(cell.x, cell.y, 73)
	if h % 2 == 0:
		var ox: float = float((h % 26) - 13)
		var oy: float = float(((h / 5) % 14) - 7)
		var cp: Vector2 = center + Vector2(ox, oy - 6.0)
		draw_circle(cp + Vector2(-14.0, 3.0), 17.0, Color("#FFFDF8", 0.28))
		draw_circle(cp + Vector2(12.0, 4.0), 16.0, Color("#FBEFD9", 0.24))
		draw_circle(cp + Vector2(0.0, -4.0), 20.0, Color("#FFFDF9", 0.32))
