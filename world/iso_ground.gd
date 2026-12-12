extends Node2D

## 2.5D 暖绘本风 48×48 六阶大世界等距地面层（三层立体石砌台地、月牙海湾、双溪木桥/朱红竹桥、跨海石拱桥、六大地貌生态与未解锁柔雾云层）

const MIN_MAP_SIZE: int = TownMapLayout.WORLD_SIZE
const MAX_MAP_SIZE: int = TownMapLayout.WORLD_SIZE
const SCENIC_PAD: int = 8
const CHUNK_SIZE := 8
const Batch := preload("res://world/terrain_batch.gd")
const PAPER := preload("res://world/terrain_paper.gdshader")

var _batch: Batch
var _fog_by_district: Dictionary = {}
var _terrain := Node2D.new()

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
var _preview := preload("res://world/build_preview.gd").new()
var preview_cells: Array[Vector2i] = []
var preview_valid: bool = true

# 统一暖绘本调色板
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
	_preview.name = "BuildPreview"
	_preview.z_index = 10
	_terrain.name = "Terrain"
	add_child(_terrain)
	add_child(_preview)
	MAP_SIZE = TownMapLayout.WORLD_SIZE
	_rebuild_terrain_cache()
	_build_terrain()


func set_map_size(_new_size: int) -> void:
	if MAP_SIZE == TownMapLayout.WORLD_SIZE:
		return
	MAP_SIZE = TownMapLayout.WORLD_SIZE
	_rebuild_terrain_cache()
	_build_terrain()


func set_unlocked_districts(districts: Array) -> void:
	var next: Array[String] = ["cat_main_street"]
	for entry in districts:
		var key := str(entry)
		if not key.is_empty() and not next.has(key):
			next.append(key)
	if next == unlocked_districts:
		return
	unlocked_districts = next
	_rebuild_terrain_cache()
	_sync_fog()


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


func set_build_preview(cells: Array[Vector2i], valid: bool, data: BuildingData = null) -> void:
	if cells == preview_cells and valid == preview_valid and data == _preview.building:
		return
	preview_cells = cells.duplicate()
	preview_valid = valid
	_preview.update_preview(preview_cells, valid, data)


func clear_build_preview() -> void:
	if not preview_cells.is_empty():
		set_build_preview([], false)


func preview_contains(point: Vector2) -> bool:
	return _preview.contains_point(point)


func _cell_hash(x: int, y: int, salt: int = 0) -> int:
	# 避免低位随 x + y 奇偶交替，尤其是成排的水纹、花簇。
	return absi(hash(Vector3i(x, y, salt)))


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


func _build_terrain() -> void:
	for old in _terrain.get_children():
		old.hide()
		old.queue_free()
	_fog_by_district.clear()
	var noise := FastNoiseLite.new()
	noise.seed = 317
	noise.frequency = 0.063
	noise.fractal_octaves = 5
	var image := noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	var paint := ShaderMaterial.new()
	paint.shader = PAPER
	paint.set_shader_parameter("pigment", ImageTexture.create_from_image(image))

	# 先按分块的 x+y，再按块内 x+y 排序。所有东、南邻接面仍从后向前覆盖。
	var side := ceili(float(MAP_SIZE + 2 * SCENIC_PAD) / CHUNK_SIZE)
	for diagonal in range(2 * side - 1):
		for cx in range(maxi(0, diagonal - side + 1), mini(diagonal + 1, side)):
			var corner := Vector2i(cx, diagonal - cx) * CHUNK_SIZE - Vector2i.ONE * SCENIC_PAD
			_batch = Batch.new()
			for row in range(2 * CHUNK_SIZE - 1):
				for dx in range(maxi(0, row - CHUNK_SIZE + 1), mini(row + 1, CHUNK_SIZE)):
					var cell := corner + Vector2i(dx, row - dx)
					if is_inside_map(cell):
						_draw_map_tile(cell)
					else:
						_draw_scenic_tile(cell.x, cell.y)
			_add_mesh(paint)

	# 先铺完相邻水面，再统一画驳岸的立面和水线，以免水格截断立面。
	_batch = Batch.new()
	for cell: Vector2i in water_cells:
		if TownMapLayout.get_cell_info(cell).type != "pier":
			_draw_shore(cell)
	_add_mesh(paint)

	# 云层分区预生成，解锁只切换可见性，不重建静态地形。
	var fog := {}
	for x in MAP_SIZE:
		for y in MAP_SIZE:
			var cell := Vector2i(x, y)
			var id := str(TownMapLayout.get_cell_info(cell).district_id)
			if id == "cat_main_street":
				continue
			if not fog.has(id):
				fog[id] = Batch.new()
			_batch = fog[id]
			_draw_locked_cloud_tile(cell)
	for id in fog:
		_batch = fog[id]
		_fog_by_district[id] = _add_mesh(null)
	_batch = null
	_sync_fog()
	queue_redraw()


func _add_mesh(paint: Material) -> MeshInstance2D:
	var instance := MeshInstance2D.new()
	instance.mesh = _batch.finish()
	instance.material = paint
	_terrain.add_child(instance)
	return instance


func _sync_fog() -> void:
	for id in _fog_by_district:
		_fog_by_district[id].visible = not unlocked_districts.has(id)


func _draw_scenic_tile(x: int, y: int) -> void:
	var center: Vector2 = IsoGrid.grid_to_world(Vector2i(x, y))
	var pts: PackedVector2Array = IsoGrid.diamond_points(center, 1.015)
	var fade: float = _outer_fade_factor(x, y)
	var clamped_x: int = clampi(x, 0, MAP_SIZE - 1)
	var bay_north: int = TownMapLayout.get_bay_north(clamped_x)

	if y >= bay_north:
		_sea_wash(pts)
		if fade < 0.72:
			var h: int = _cell_hash(x, y, 31)
			if h % 3 == 0:
				var alpha: float = (1.0 - fade) * 0.34
				var ox: float = float((h % 20) - 10)
				_batch.line(center + Vector2(ox - 14.0, 2.0), center + Vector2(ox + 14.0, 2.0), Color(1.0, 1.0, 1.0, alpha), 1.8)
		return

	var grass_col: Color
	if x >= MAP_SIZE and y >= 8:
		grass_col = COLOR_DOG_A.lerp(COLOR_DOG_B, 0.48)
	elif x < 0 and y >= 8:
		grass_col = COLOR_BAMBOO_A.lerp(COLOR_BAMBOO_B, 0.48)
	elif y < 0:
		grass_col = COLOR_FOREST_A.lerp(COLOR_FOREST_B, 0.48)
	else:
		grass_col = COLOR_OUTER_GRASS_A.lerp(COLOR_OUTER_GRASS_B, 0.48)

	grass_col = grass_col.lerp(COLOR_BACKDROP, fade)
	_batch.polygon(pts, grass_col)

	var detail_alpha: float = 1.0 - fade * 0.9
	if detail_alpha > 0.14:
		var h: int = _cell_hash(x, y, 7)
		if h % 3 == 0:
			var gp: Vector2 = center + Vector2(float((h % 32) - 16), float(((h / 7) % 16) - 8))
			var tc := Color(COLOR_GRASS_TUFT.r, COLOR_GRASS_TUFT.g, COLOR_GRASS_TUFT.b, COLOR_GRASS_TUFT.a * detail_alpha)
			_batch.line(gp, gp + Vector2(-4.0, -7.0), tc, 1.7)
			_batch.line(gp, gp + Vector2(1.0, -9.0), tc, 1.7)
			_batch.line(gp, gp + Vector2(5.0, -6.0), tc, 1.7)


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
			_draw_stairs_tile(x, y, center, int(info.get("stage", 2)))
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
			_batch.line(pts[3], pts[2], lip_col, 3.2)
		if elev > TownMapLayout.get_elevation(Vector2i(x + 1, y)) + 0.01:
			_batch.line(pts[1], pts[2], lip_col.darkened(0.10), 3.2)


func _draw_retaining_wall_face(p_a: Vector2, p_b: Vector2, drop_px: float, is_sunlit: bool, ctype: String) -> void:
	var base_col: Color = COLOR_CLIFF_LIGHT if is_sunlit else COLOR_CLIFF_DARK
	if ctype == "sakura" or ctype == "shrine_road":
		base_col = base_col.lerp(Color("#DFCFC4"), 0.22)
	var b_a: Vector2 = p_a + Vector2(0.0, drop_px)
	var b_b: Vector2 = p_b + Vector2(0.0, drop_px)
	_batch.polygon(PackedVector2Array([p_a, p_b, b_b, b_a]), base_col)

	# 水平石层砌缝（每 12px 一层块石，双层台地自动呈 4 层石垣）
	var courses: int = maxi(1, int(round(drop_px / 12.0)))
	for i in range(1, courses):
		var frac: float = float(i) / float(courses)
		var l_a: Vector2 = p_a.lerp(b_a, frac)
		var l_b: Vector2 = p_b.lerp(b_b, frac)
		_batch.line(l_a, l_b, COLOR_CLIFF_MORTAR, 1.4)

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
			_batch.line(top_pt, bot_pt, COLOR_CLIFF_MORTAR, 1.3)

	_batch.line(p_a, p_b, COLOR_CLIFF_INK, 1.7)
	_batch.line(b_a, b_b, COLOR_CLIFF_INK, 1.6)


func _draw_stairs_tile(x: int, y: int, center: Vector2, stage: int) -> void:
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
	_batch.polygon(PackedVector2Array([top_l, top_r, bot_r, bot_l]), riser_col)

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
		_batch.polygon(PackedVector2Array([a0, b0, b1, a1]), col_t)
		# 立面踢脚
		_batch.polygon(PackedVector2Array([
			a1, b1, b1 + Vector2(0.0, step_drop), a1 + Vector2(0.0, step_drop)
		]), riser_col)
		_batch.line(a1, b1, COLOR_CLIFF_INK, 1.3)

	# 两侧护坡石缘（动态判定左右是否相邻石阶；六阶樱花长阶额外饰以朱红小灯柱点缀）
	var curb_col: Color = COLOR_RED_RAIL if stage == 6 else COLOR_CLIFF_DARK
	var has_left_stair: bool = str(TownMapLayout.get_cell_info(Vector2i(x - 1, y)).get("type", "")) == "stairs"
	var has_right_stair: bool = str(TownMapLayout.get_cell_info(Vector2i(x + 1, y)).get("type", "")) == "stairs"
	if not has_left_stair:
		_batch.line(top_l, bot_l, curb_col, 3.2)
	if not has_right_stair:
		_batch.line(top_r, bot_r, curb_col, 3.2)
	if stage == 6 and (not has_left_stair or not has_right_stair):
		var post_base: Vector2 = bot_l if not has_left_stair else bot_r
		_batch.line(post_base, post_base + Vector2(0.0, -14.0), COLOR_RED_RAIL_DARK, 4.6)
		_batch.line(post_base, post_base + Vector2(0.0, -13.0), COLOR_RED_RAIL, 2.8)
		_batch.circle(post_base + Vector2(0.0, -15.0), 3.0, Color("#FFE2A8"))


func _draw_stone_bridge_tile(x: int, y: int, center: Vector2) -> void:
	var deck_pts: PackedVector2Array = IsoGrid.diamond_points(center + Vector2(0.0, -3.0), 0.98)
	# 桥侧厚度阴影
	var thick: float = 10.0
	_batch.polygon(PackedVector2Array([
		deck_pts[1], deck_pts[2], deck_pts[2] + Vector2(0.0, thick), deck_pts[1] + Vector2(0.0, thick)
	]), COLOR_CLIFF_DARK)
	_batch.polygon(PackedVector2Array([
		deck_pts[3], deck_pts[2], deck_pts[2] + Vector2(0.0, thick), deck_pts[3] + Vector2(0.0, thick)
	]), COLOR_CLIFF_LIGHT)

	var col: Color = COLOR_STONE_BRIDGE_A if x % 2 == 0 else COLOR_STONE_BRIDGE_B
	_batch.polygon(deck_pts, col)
	_batch.polyline(deck_pts + PackedVector2Array([deck_pts[0]]), Color("#4A3525", 0.34), 1.5)

	# 桥面条石接缝
	for step: float in [0.25, 0.5, 0.75]:
		var a: Vector2 = deck_pts[3].lerp(deck_pts[0], step)
		var b: Vector2 = deck_pts[2].lerp(deck_pts[1], step)
		_batch.line(a, b, COLOR_ROAD_GROUT, 1.3)

	# 跨海石桥双侧石砌矮护栏（动态判定桥面外缘）
	if str(TownMapLayout.get_cell_info(Vector2i(x - 1, y)).get("type", "")) != "stone_bridge":
		_draw_stone_parapet(deck_pts[0], deck_pts[3])
	if str(TownMapLayout.get_cell_info(Vector2i(x + 1, y)).get("type", "")) != "stone_bridge":
		_draw_stone_parapet(deck_pts[1], deck_pts[2])


func _draw_stone_parapet(a: Vector2, b: Vector2) -> void:
	var h: float = 11.0
	_batch.polygon(PackedVector2Array([a, b, b + Vector2(0.0, -h), a + Vector2(0.0, -h)]), COLOR_STONE_PARAPET)
	_batch.line(a + Vector2(0.0, -h), b + Vector2(0.0, -h), COLOR_CLIFF_INK, 2.0)
	for t: float in [0.15, 0.5, 0.85]:
		var p: Vector2 = a.lerp(b, t)
		_batch.line(p, p + Vector2(0.0, -h - 3.0), COLOR_CLIFF_INK, 4.4)
		_batch.line(p, p + Vector2(0.0, -h - 2.0), COLOR_STONE_BRIDGE_A, 2.6)


func _draw_wood_bridge_tile(x: int, y: int, center: Vector2, is_red_bamboo: bool) -> void:
	var deck_pts: PackedVector2Array = IsoGrid.diamond_points(center + Vector2(0.0, -2.0), 0.98)
	var deck_col: Color = COLOR_RED_BRIDGE_DECK if is_red_bamboo else COLOR_BRIDGE_DECK
	_batch.polygon(deck_pts, deck_col)
	_batch.polyline(deck_pts + PackedVector2Array([deck_pts[0]]), Color("#4A3525", 0.38), 1.5)

	# 跨溪木桥沿 +x 方向铺设横向木板
	for step: float in [0.22, 0.44, 0.66, 0.84]:
		var a: Vector2 = deck_pts[0].lerp(deck_pts[1], step)
		var b: Vector2 = deck_pts[3].lerp(deck_pts[2], step)
		_batch.line(a, b, COLOR_BRIDGE_PLANK, 1.5)

	# 两侧护栏（自动适配单格便桥与双格主桥）
	var rail_col: Color = COLOR_RED_RAIL if is_red_bamboo else COLOR_BRIDGE_RAIL
	var rail_outline: Color = COLOR_RED_RAIL_DARK if is_red_bamboo else COLOR_FENCE_OUTLINE
	if not bool(TownMapLayout.get_cell_info(Vector2i(x, y - 1)).get("is_bridge", false)):
		_draw_bridge_railing(deck_pts[0], deck_pts[1], rail_col, rail_outline, is_red_bamboo)
	if not bool(TownMapLayout.get_cell_info(Vector2i(x, y + 1)).get("is_bridge", false)):
		_draw_bridge_railing(deck_pts[3], deck_pts[2], rail_col, rail_outline, is_red_bamboo)


func _draw_bridge_railing(a: Vector2, b: Vector2, rail_col: Color, outline_col: Color, gilded: bool) -> void:
	var h: float = 13.5
	_batch.line(a + Vector2(0.0, -h * 0.5), b + Vector2(0.0, -h * 0.5), rail_col, 3.0)
	_batch.line(a + Vector2(0.0, -h * 0.92), b + Vector2(0.0, -h * 0.92), outline_col, 4.4)
	_batch.line(a + Vector2(0.0, -h * 0.92), b + Vector2(0.0, -h * 0.92), rail_col, 2.6)
	for t: float in [0.12, 0.5, 0.88]:
		var p: Vector2 = a.lerp(b, t)
		_batch.line(p, p + Vector2(0.0, -h), outline_col, 4.2)
		_batch.line(p, p + Vector2(0.0, -h + 1.0), rail_col, 2.4)
		if gilded:
			_batch.circle(p + Vector2(0.0, -h - 1.5), 2.4, Color("#F6D07A"))


func _draw_pier_tile(x: int, y: int, center: Vector2) -> void:
	var deck_pts: PackedVector2Array = IsoGrid.diamond_points(center + Vector2(0.0, -3.0), 0.94)
	# 水下木桩支撑
	for corner: Vector2 in [deck_pts[1], deck_pts[2], deck_pts[3]]:
		_batch.line(corner, corner + Vector2(0.0, 12.0), Color("#6B4E34", 0.85), 4.0)
	var col: Color = COLOR_BOARDWALK_A.lerp(COLOR_BOARDWALK_B, 0.48)
	_batch.polygon(deck_pts, col)
	_batch.polyline(deck_pts + PackedVector2Array([deck_pts[0]]), Color("#5C412A", 0.55), 1.6)
	for step: float in [0.25, 0.5, 0.75]:
		var a: Vector2 = deck_pts[3].lerp(deck_pts[0], step)
		var b: Vector2 = deck_pts[2].lerp(deck_pts[1], step)
		_batch.line(a, b, COLOR_BOARDWALK_SEAM, 1.4)


func _sea_wash(points: PackedVector2Array) -> void:
	# 在共享顶点估计到两岸的距离，相邻地砖的深浅连续。
	var colors := PackedColorArray()
	for point in points:
		var x := (point.y / IsoGrid.HALF_H + point.x / IsoGrid.HALF_W) * 0.5
		var y := (point.y / IsoGrid.HALF_H - point.x / IsoGrid.HALF_W) * 0.5
		var shore := 32.0 - cos((x - 23.5) * 0.18) * 1.1
		var cape := maxf(absf(x - 23.0) - 13.5 + maxf(0, y - 42) * 1.8, absf(y - 41.5) - 5.0)
		var depth := minf(y - shore + 0.5, cape)
		var tint := COLOR_WATER_SHALLOW.lerp(COLOR_WATER_MID, smoothstep(0.0, 2.8, depth))
		tint = tint.lerp(COLOR_WATER_DEEP, smoothstep(2.0, 7.0, depth))
		var outside := maxf(absf(x - 23.5), absf(y - 23.5)) - 24.0
		colors.append(tint.lerp(COLOR_OCEAN_BACKDROP, smoothstep(1.0, SCENIC_PAD, outside)))
	_batch.gradient_tile(points, colors)


func _draw_shore(cell: Vector2i) -> void:
	var points := IsoGrid.diamond_points(IsoGrid.grid_to_world(cell))
	for side in [Vector2i.UP, Vector2i.LEFT]:
		var neighbor: Vector2i = cell + side
		if not is_inside_map(neighbor):
			continue
		var info := TownMapLayout.get_cell_info(neighbor)
		if info.is_water or info.is_bridge:
			continue
		var north: bool = side == Vector2i.UP
		var sand: bool = info.type == "sand"
		var a := points[0]
		var b := points[1 if north else 3]
		var drop := Vector2(0, 6 if sand else 10)
		var bank := Color("#E3CA9E") if sand else COLOR_CLIFF_LIGHT
		var edge := Color("#FFFBE5", 0.66) if north else Color("#D6FFFA", 0.55)
		_batch.polygon(PackedVector2Array([a, b, b + drop, a + drop]), bank if north else bank.darkened(0.08))
		_batch.line(a, b, Color("#715732", 0.35), 1.5)
		_batch.line(a + drop, b + drop, edge, 2.0)
		var shift := float(_cell_hash(cell.x, cell.y, 3) % 30) * 0.01
		var below := drop + Vector2(0, 5)
		_batch.line(a.lerp(b, 0.06 + shift) + below, a.lerp(b, 0.52 + shift) + below, Color(edge, 0.35), 1.2)


func _draw_water_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array, wtype: String) -> void:
	if wtype == "hot_stream":
		_batch.polygon(pts, COLOR_HOT_STREAM_A.lerp(COLOR_HOT_STREAM_B, 0.48))
	elif wtype == "stream":
		_batch.polygon(pts, COLOR_STREAM_A.lerp(COLOR_STREAM_B, 0.48))
	else:
		_sea_wash(pts)

	# 轻柔水波高光
	var h: int = _cell_hash(x, y, 1)
	if h % 2 == 0:
		var glint := center + Vector2(float(h % 39 - 19), float(h / 39 % 21 - 10))
		var length := 7.0 + float(h / 83 % 14)
		_batch.oval(glint, Vector2(length * 1.7, 6), Color("#C0FFFF", 0.23), true)
		_batch.oval(glint, Vector2(length, 1.5), Color("#F1FFFA", 0.55))
		_batch.oval(glint + Vector2(8, 6), Vector2(length * 0.43, 1.0), Color("#DDFBFA", 0.60))

	# 卡皮巴拉热泉溪独有袅袅暖雾
	if wtype == "hot_stream":
		if h % 2 == 0:
			var sx: float = float((h % 20) - 10)
			var sy: float = float(((h / 5) % 8) - 4)
			var sp: Vector2 = center + Vector2(sx, sy)
			_batch.circle(sp + Vector2(-6.0, -5.0), 8.5, Color(1.0, 0.99, 0.96, 0.24))
			_batch.circle(sp + Vector2(4.0, -10.0), 6.5, Color(1.0, 0.99, 0.96, 0.28))
			_batch.circle(sp + Vector2(1.0, -16.0), 4.5, Color(1.0, 0.99, 0.96, 0.20))
	elif wtype == "water" and y < TownMapLayout.BAY_SOUTH and h % 11 == 0:
		# 月牙湾清澈水面偶尔点缀小睡莲/浮叶
		var lp: Vector2 = center + Vector2(float((h % 22) - 11), float(((h / 5) % 10) - 4))
		var radii := Vector2(1.12, 0.60) * 9.5
		_batch.oval(lp, radii, Color("#73B369", 0.86))
		_batch.arc(lp, radii, TAU, 14, Color("#4A3525", 0.42), 1.5)
		if h % 22 == 0:
			_batch.circle(lp + Vector2(2.0, -3.0), 3.8, Color("#F8BBD0"))
			_batch.circle(lp + Vector2(2.0, -3.0), 1.5, Color("#FFE082"))


func _draw_plaza_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array) -> void:
	var col: Color = COLOR_PLAZA_A.lerp(COLOR_PLAZA_B, 0.48)
	_batch.polygon(pts, col)
	_batch.polyline(pts + PackedVector2Array([pts[0]]), COLOR_ROAD_GROUT, 1.2)
	var inner_pts: PackedVector2Array = IsoGrid.diamond_points(center, 0.62)
	_batch.polyline(inner_pts + PackedVector2Array([inner_pts[0]]), Color("#C8AF8C", 0.42), 1.2)


func _draw_shrine_road_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array) -> void:
	var col: Color = COLOR_SHRINE_ROAD_A.lerp(COLOR_SHRINE_ROAD_B, 0.48)
	_batch.polygon(pts, col)
	_batch.polyline(pts + PackedVector2Array([pts[0]]), Color("#C4A59C", 0.36), 1.1)
	var mid_tl: Vector2 = pts[3].lerp(pts[0], 0.5)
	var mid_br: Vector2 = pts[1].lerp(pts[2], 0.5)
	_batch.line(mid_tl, mid_br, Color("#C4A59C", 0.32), 1.1)
	# 樱花石道零星落瓣
	var h: int = _cell_hash(x, y, 41)
	if h % 2 == 0:
		var p1: Vector2 = center + Vector2(float((h % 28) - 14), float(((h / 7) % 14) - 7))
		_batch.circle(p1, 2.6, Color("#F8BBD0", 0.85))
		_batch.circle(p1 + Vector2(8.0, 4.0), 2.0, Color("#F48FB1", 0.72))


func _draw_boardwalk_tile(x: int, y: int, _center: Vector2, pts: PackedVector2Array) -> void:
	var col: Color = COLOR_BOARDWALK_A.lerp(COLOR_BOARDWALK_B, 0.48)
	_batch.polygon(pts, col)
	_batch.polyline(pts + PackedVector2Array([pts[0]]), Color("#6B4E34", 0.32), 1.2)
	for step: float in [0.25, 0.5, 0.75]:
		var a: Vector2 = pts[0].lerp(pts[1], step)
		var b: Vector2 = pts[3].lerp(pts[2], step)
		_batch.line(a, b, COLOR_BOARDWALK_SEAM, 1.3)


func _draw_road_tile(x: int, y: int, _center: Vector2, pts: PackedVector2Array, elev: float) -> void:
	var h := _cell_hash(x, y, 24)
	var r_col := COLOR_ROAD_A.lerp(COLOR_ROAD_B, 0.15 + 0.1 * (h % 7))
	_batch.polygon(pts, r_col)
	# 石板接缝错开，避免长街形成贯穿全图的规则十字。
	var grout := Color(COLOR_ROAD_GROUT, 0.24)
	_batch.polyline(pts + PackedVector2Array([pts[0]]), grout, 0.85)
	var ratio := 0.36 + float(h % 8) * 0.04
	var a := pts[3].lerp(pts[0], ratio)
	var b := pts[2].lerp(pts[1], ratio)
	_batch.line(a, b, grout, 1.05)
	var offset := 0.25 + float(h / 8 % 10) * 0.05
	_batch.line(a.lerp(b, offset), pts[0].lerp(pts[1], offset), grout, 0.9)
	_batch.line(a.lerp(b, 1.0 - offset), pts[3].lerp(pts[2], 1.0 - offset), grout, 0.9)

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
			_batch.line(chk["a"] as Vector2, chk["b"] as Vector2, COLOR_CURB, 3.4)


func _draw_biome_ground_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array, ctype: String) -> void:
	var g_col: Color
	match ctype:
		"plateau":
			g_col = COLOR_TERRACE_A.lerp(COLOR_TERRACE_B, 0.48)
		"dog":
			g_col = COLOR_DOG_A.lerp(COLOR_DOG_B, 0.48)
		"bamboo":
			g_col = COLOR_BAMBOO_A.lerp(COLOR_BAMBOO_B, 0.48)
		"peninsula":
			g_col = COLOR_PENINSULA_A.lerp(COLOR_PENINSULA_B, 0.48)
		"sand":
			g_col = COLOR_SAND_A.lerp(COLOR_SAND_B, 0.48)
		"sakura":
			g_col = COLOR_SAKURA_A.lerp(COLOR_SAKURA_B, 0.48)
		"forest_edge":
			g_col = COLOR_FOREST_A.lerp(COLOR_FOREST_B, 0.48)
		_:
			g_col = COLOR_GRASS_A.lerp(COLOR_GRASS_B, 0.48)

	_batch.polygon(pts, g_col)

	var h: int = _cell_hash(x, y, 7)

	# 沙滩细沙粒与小贝壳
	if ctype == "sand":
		if h % 2 == 0:
			var sp: Vector2 = center + Vector2(float((h % 30) - 15), float(((h / 5) % 14) - 7))
			_batch.circle(sp, 2.0, Color("#D6BA8A", 0.72))
			_batch.circle(sp + Vector2(9.0, 4.0), 1.6, Color("#FFF7E4", 0.75))
		if h % 5 == 0:
			var sh: Vector2 = center + Vector2(float(((h / 11) % 34) - 17), float(((h / 17) % 14) - 7))
			_batch.circle(sh, 3.2, Color("#FFF4E0", 0.90))
			_batch.arc(sh, Vector2.ONE * 3.2, PI, 8, Color("#D7A17E", 0.75), 1.4)
		return

	# 山脚林缘树影斑驳
	if ctype == "forest_edge":
		if h % 2 == 0:
			var fp: Vector2 = center + Vector2(float((h % 24) - 12), float(((h / 7) % 12) - 6))
			_batch.circle(fp, 11.0, Color("#6F9B66", 0.42))
			_batch.circle(fp + Vector2(8.0, -4.0), 8.0, Color("#7EA974", 0.45))
		return

	# 手绘草簇
	if h % 3 == 0:
		var ox: float = float((h % 36) - 18)
		var oy: float = float(((h / 7) % 18) - 9)
		var gp: Vector2 = center + Vector2(ox, oy)
		var tc: Color = COLOR_BAMBOO_MOSS if ctype == "bamboo" else COLOR_GRASS_TUFT
		_batch.oval(gp, Vector2(18, 6), Color(tc, 0.43), true)
		var lean := float(h % 11) - 5.0
		for i in range(-1, 2):
			var tip := gp + Vector2(lean + 6 * i, -7.0 - (h / 9) % 6 + absf(i) * 3)
			_batch.polygon(PackedVector2Array([gp - Vector2(2, 0), tip, gp + Vector2(2, 1)]), tc)
		_batch.line(gp + Vector2(1, 0), gp + Vector2(lean + 3, -6), Color("#F9F8AB", 0.58), 1.0)

	# 生态专属地面点缀
	if ctype == "sakura":
		# 樱花山巅飘落的粉白花瓣
		var p_off: Vector2 = Vector2(float((h % 34) - 17), float(((h / 11) % 16) - 8))
		_batch.circle(center + p_off, 3.0, Color("#F8BBD0", 0.88))
		if h % 2 == 0:
			_batch.circle(center - p_off * 0.65, 2.4, Color("#FCE4EC", 0.85))
			_batch.circle(center + Vector2(p_off.y, -p_off.x * 0.4), 2.2, Color("#F48FB1", 0.78))
	elif ctype == "bamboo":
		if h % 4 == 0:
			var mp: Vector2 = center + Vector2(float(((h / 13) % 34) - 17), float(((h / 19) % 14) - 7))
			_batch.circle(mp, 5.5, Color("#79AD7D", 0.36))
			_batch.circle(mp + Vector2(5.0, 2.0), 2.5, Color("#D8CFC0", 0.72))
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
		_batch.oval(fp + Vector2(1, 3), Vector2(11, 5), Color("#759D62", 0.55), true)
		for i in 5:
			var petal := Vector2.from_angle(TAU * i / 5.0) * Vector2(3.5, 2.6)
			_batch.circle(fp + petal, 2.4, flower_col)
		_batch.circle(fp, 1.9, Color("#E89B4F"))
		_batch.circle(fp + Vector2(9, -4), 2.0, Color("#FFFAE5", 0.93))


func _draw_locked_cloud_tile(cell: Vector2i) -> void:
	var elev: float = TownMapLayout.get_elevation(cell)
	var center: Vector2 = IsoGrid.grid_to_world_elev(cell, elev)
	var pts := IsoGrid.diamond_points(center)
	_batch.polygon(pts, Color("#FFF5EA", 0.38))
	var h := _cell_hash(cell.x, cell.y, 73)
	if h % 17 == 0:
		var cp := center + Vector2(float(h % 29) - 14.0, -10.0)
		_batch.oval(cp, Vector2(78, 33), Color("#FFF9EF", 0.55), true)
		_batch.oval(cp + Vector2(18, -11), Vector2(35, 29), Color("#FFFFFF", 0.42), true)
