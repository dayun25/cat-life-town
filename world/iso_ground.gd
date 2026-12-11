extends Node2D

## 2.5D 暖绘本风等距地面层（支持 14×14 → 16×16 → 18×18 阶梯扩城 + 四周无缝田园远景：北西林间草坡与木栅栏、东侧溪流与汪汪区远岸、南侧运河睡莲与跨河石桥南岸街区）
const MIN_MAP_SIZE: int = 14
const MAX_MAP_SIZE: int = 18
const CANAL_Y_START: int = 12
const CANAL_Y_END: int = 13
const SCENIC_PAD: int = 16
const COLOR_BACKDROP := Color("#C2DCAA")

const EXPANSION_TIERS: Array[Dictionary] = [
	{
		"size": 16,
		"cost": 450,
		"required_mayor_level": 3,
		"title": "扩建小镇至 16×16（新增外环街区）",
	},
	{
		"size": 18,
		"cost": 900,
		"required_mayor_level": 5,
		"title": "扩建小镇至 18×18（海滨大都市版图）",
	},
]

var MAP_SIZE: int = MIN_MAP_SIZE

var road_cells: Dictionary = {}
var water_cells: Dictionary = {}
var preview_cells: Array[Vector2i] = []
var preview_valid: bool = true

const COLOR_OUTLINE := Color("#4A3525", 0.14)
const COLOR_GRASS_A := Color("#B5D79D")
const COLOR_GRASS_B := Color("#AED196")
const COLOR_OUTER_GRASS_A := Color("#C2DCAA")
const COLOR_OUTER_GRASS_B := Color("#BAD6A1")
const COLOR_DOG_MEADOW_A := Color("#CAE0A4")
const COLOR_DOG_MEADOW_B := Color("#C1D99A")
const COLOR_GRASS_TUFT := Color("#7FA966", 0.65)
const COLOR_ROAD_A := Color("#EFE3CE")
const COLOR_ROAD_B := Color("#E8D9BE")
const COLOR_ROAD_GROUT := Color("#B89F80", 0.40)
const COLOR_CURB := Color("#D8C3A0")
const COLOR_BRIDGE_DECK := Color("#DFC49C")
const COLOR_BRIDGE_PLANK := Color("#B58E63", 0.55)
const COLOR_BRIDGE_RAIL := Color("#C49464")
const COLOR_WATER_A := Color("#83CBE0")
const COLOR_WATER_B := Color("#78C3DA")
const COLOR_WATER_DEEP := Color("#6FBBD3")
const COLOR_WALL_STONE := Color("#C9B08E")
const COLOR_WALL_DARK := Color("#A88D6C")
const COLOR_FENCE_WOOD := Color("#C49464")
const COLOR_FENCE_OUTLINE := Color("#4A3525", 0.72)


func _ready() -> void:
	_setup_default_terrain()
	queue_redraw()


func set_map_size(new_size: int) -> void:
	var target_size: int = MIN_MAP_SIZE
	if new_size >= 18:
		target_size = 18
	elif new_size >= 16:
		target_size = 16
	else:
		target_size = 14
	MAP_SIZE = target_size
	_setup_default_terrain()
	queue_redraw()


static func get_next_expansion_tier(current_size: int) -> Dictionary:
	for tier in EXPANSION_TIERS:
		if int(tier.get("size", 0)) > current_size:
			return tier
	return {}


static func count_buildable_grass(map_size: int) -> int:
	var clamped: int = 18 if map_size >= 18 else (16 if map_size >= 16 else 14)
	var has_south_bank: bool = clamped > MIN_MAP_SIZE
	var count: int = 0
	for x in range(clamped):
		for y in range(clamped):
			var is_canal_row: bool = y >= CANAL_Y_START and y <= CANAL_Y_END
			if is_canal_row:
				continue
			if x == 6 or x == 7 or y == 6 or y == 7:
				continue
			if not has_south_bank and y > CANAL_Y_END:
				continue
			count += 1
	return count


func _setup_default_terrain() -> void:
	road_cells.clear()
	water_cells.clear()
	var has_south_bank: bool = MAP_SIZE > MIN_MAP_SIZE
	for x in range(MAP_SIZE):
		for y in range(MAP_SIZE):
			var c := Vector2i(x, y)
			# y in [12, 13] 始终保留为清透暖蓝水渠（确保初始 (3, 12) 钓鱼码头永不失效）
			if y >= CANAL_Y_START and y <= CANAL_Y_END:
				# 扩城至 16×16 / 18×18 时，在中央商业街 x in [6, 7] 架设跨河石板木桥连通南岸草坪
				if has_south_bank and (x == 6 or x == 7):
					road_cells[c] = true
				else:
					water_cells[c] = true
			# 十字商业街石板路 + 中央喷泉小广场（随地图扩建无缝延伸至东环与南岸）
			elif x == 6 or x == 7 or y == 6 or y == 7:
				road_cells[c] = true


func is_inside_map(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < MAP_SIZE and cell.y >= 0 and cell.y < MAP_SIZE


func is_road(cell: Vector2i) -> bool:
	return road_cells.has(cell)


func is_water(cell: Vector2i) -> bool:
	return water_cells.has(cell)


func is_canal_bridge(cell: Vector2i) -> bool:
	return MAP_SIZE > MIN_MAP_SIZE and (cell.x == 6 or cell.x == 7) and cell.y >= CANAL_Y_START and cell.y <= CANAL_Y_END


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


func _is_scenic_water(x: int, y: int) -> bool:
	# 南侧宽运河：14×14 时保持 y = 12..14（向左右无限延伸）；扩城后保持 y = 12..13 与城内运河及南岸草坪齐平
	var canal_max_y: int = CANAL_Y_END + 1 if MAP_SIZE == MIN_MAP_SIZE else CANAL_Y_END
	if y >= CANAL_Y_START and y <= canal_max_y:
		return true
	# 东侧穿桥小溪（x == MAP_SIZE, y < 12），让东侧断桥/修好木桥真实跨过溪流通向汪汪公园区
	if x == MAP_SIZE and y < CANAL_Y_START:
		return true
	return false


func _is_scenic_road(x: int, y: int) -> bool:
	# 北侧与西侧延伸出的乡间石板路，以及过东桥后进入汪汪公园区的暖石小道
	if (x == 6 or x == 7) and y < 0:
		return true
	if (y == 6 or y == 7) and x < 0:
		return true
	if (y == 6 or y == 7) and x > MAP_SIZE:
		return true
	# 扩城至南岸后，中央大道继续向南延伸至远景田园
	if MAP_SIZE > MIN_MAP_SIZE and (x == 6 or x == 7) and y >= MAP_SIZE:
		return true
	return false


func _draw() -> void:
	# 1. 最底层柔和暖阳田园底色（与远景外圈柔化草坪同色，彻底消除任何边界断层）
	var bg_center := IsoGrid.grid_to_world(Vector2i(MAP_SIZE / 2, MAP_SIZE / 2))
	draw_rect(Rect2(bg_center - Vector2(6800, 6800), Vector2(13600, 13600)), COLOR_BACKDROP, true)

	# 2. 按等距顺序绘制扩展远景 + 核心小镇地砖
	for x in range(-SCENIC_PAD, MAP_SIZE + SCENIC_PAD + 1):
		for y in range(-SCENIC_PAD, MAP_SIZE + SCENIC_PAD + 1):
			var c := Vector2i(x, y)
			var inside := is_inside_map(c)
			var center := IsoGrid.grid_to_world(c)
			var pts := IsoGrid.diamond_points(center, 1.01)

			if inside and is_canal_bridge(c):
				_draw_canal_bridge_tile(x, y, center, pts)
			elif water_cells.has(c) or (not inside and _is_scenic_water(x, y)):
				_draw_water_tile(x, y, center, pts)
			elif road_cells.has(c) or (not inside and _is_scenic_road(x, y)):
				_draw_road_tile(x, y, center, pts, inside)
			else:
				_draw_grass_tile(x, y, center, pts, inside)

	# 3. 可建造城镇北边与西边绘制柔和矮木栅栏（既温馨又清晰界定建设范围）
	_draw_town_perimeter_fences()

	# 4. 建造模式占地预览高亮
	if not preview_cells.is_empty():
		var hl := Color(0.35, 0.85, 0.45, 0.45) if preview_valid else Color(0.95, 0.35, 0.35, 0.45)
		var border := Color(0.18, 0.62, 0.28, 0.95) if preview_valid else Color(0.85, 0.2, 0.2, 0.95)
		for pc in preview_cells:
			var center := IsoGrid.grid_to_world(pc)
			var pts := IsoGrid.diamond_points(center, 0.96)
			draw_colored_polygon(pts, hl)
			draw_polyline(pts + PackedVector2Array([pts[0]]), border, 2.5, true)


func _draw_canal_bridge_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array) -> void:
	# 底层先绘清澈水渠，再铺设跨河石板木桥与双侧木扶手，使桥体自然凌驾于河面上
	_draw_water_tile(x, y, center, pts)
	var deck_pts := IsoGrid.diamond_points(center, 0.98)
	draw_colored_polygon(deck_pts, COLOR_BRIDGE_DECK)
	draw_polyline(deck_pts + PackedVector2Array([deck_pts[0]]), Color("#4A3525", 0.36), 1.6, true)

	# 桥面横向木板纹理（垂直于 y 轴行进方向）
	for step in [0.25, 0.5, 0.75]:
		var a := deck_pts[3].lerp(deck_pts[2], step)
		var b := deck_pts[0].lerp(deck_pts[1], step)
		draw_line(a, b, COLOR_BRIDGE_PLANK, 1.5, true)

	# 桥体两侧木护栏（x == 6 绘左上侧护栏，x == 7 绘右下侧护栏）
	if x == 6:
		_draw_bridge_railing(deck_pts[3], deck_pts[0])
	elif x == 7:
		_draw_bridge_railing(deck_pts[1], deck_pts[2])


func _draw_bridge_railing(a: Vector2, b: Vector2) -> void:
	var h := 13.0
	draw_line(a + Vector2(0, -h * 0.5), b + Vector2(0, -h * 0.5), COLOR_BRIDGE_RAIL, 3.2, true)
	draw_line(a + Vector2(0, -h * 0.9), b + Vector2(0, -h * 0.9), COLOR_FENCE_OUTLINE, 4.4, true)
	draw_line(a + Vector2(0, -h * 0.9), b + Vector2(0, -h * 0.9), COLOR_BRIDGE_RAIL, 2.6, true)
	for t in [0.12, 0.5, 0.88]:
		var p := a.lerp(b, t)
		draw_line(p, p + Vector2(0, -h), COLOR_FENCE_OUTLINE, 4.2, true)
		draw_line(p, p + Vector2(0, -h + 1.0), COLOR_BRIDGE_RAIL, 2.4, true)


func _draw_water_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array) -> void:
	var w_col := COLOR_WATER_A if (x + y) % 2 == 0 else COLOR_WATER_B
	if (MAP_SIZE == MIN_MAP_SIZE and y == CANAL_Y_END + 1) or (MAP_SIZE > MIN_MAP_SIZE and y == CANAL_Y_END):
		w_col = COLOR_WATER_DEEP
	draw_colored_polygon(pts, w_col)

	# 北岸（y == 12）与东溪左岸（x == MAP_SIZE）绘制 2.5D 石砌驳岸厚度
	var wall_h := 16.0
	if y == CANAL_Y_START and x != MAP_SIZE:
		var top_pt := pts[0]
		var right_pt := pts[1]
		draw_colored_polygon(PackedVector2Array([
			top_pt, right_pt, right_pt + Vector2(0, wall_h), top_pt + Vector2(0, wall_h)
		]), COLOR_WALL_STONE)
		draw_line(top_pt, right_pt, Color("#4A3525", 0.42), 2.0, true)
		draw_line(top_pt + Vector2(0, wall_h), right_pt + Vector2(0, wall_h), Color("#4A3525", 0.28), 1.5, true)
		var mid_top := top_pt.lerp(right_pt, 0.5)
		draw_line(mid_top, mid_top + Vector2(0, wall_h), COLOR_WALL_DARK, 1.4)
	elif x == MAP_SIZE and y < CANAL_Y_START:
		var left_pt := pts[3]
		var top_pt := pts[0]
		draw_colored_polygon(PackedVector2Array([
			left_pt, top_pt, top_pt + Vector2(0, 12.0), left_pt + Vector2(0, 12.0)
		]), COLOR_WALL_STONE)
		draw_line(left_pt, top_pt, Color("#4A3525", 0.36), 1.8, true)

	# 轻柔水波高光
	var h := _cell_hash(x, y, 1)
	if h % 2 == 0:
		var wave_off := Vector2(float((_cell_hash(x, y, 2) % 20) - 10), float((_cell_hash(x, y, 3) % 10) - 2))
		draw_line(center + wave_off + Vector2(-18, 4), center + wave_off + Vector2(14, 4), Color(1, 1, 1, 0.45), 2.0, true)
		draw_line(center + wave_off + Vector2(-6, 11), center + wave_off + Vector2(18, 11), Color(1, 1, 1, 0.28), 1.6, true)

	# 运河远离码头的清澈水面点缀几片可爱绿睡莲与粉荷花苞
	var deep_lily_row: int = CANAL_Y_END + 1 if MAP_SIZE == MIN_MAP_SIZE else CANAL_Y_END
	if (y == deep_lily_row or x < 1 or x > 7) and h % 9 == 0:
		var lp := center + Vector2(float((h % 26) - 13), float(((h / 5) % 12) - 4))
		draw_set_transform(lp, 0.0, Vector2(1.15, 0.62))
		draw_circle(Vector2.ZERO, 11.0, Color("#73B369", 0.90))
		draw_arc(Vector2.ZERO, 11.0, 0.0, TAU, 16, Color("#4A3525", 0.45), 1.6, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if h % 18 == 0:
			draw_circle(lp + Vector2(2, -3), 4.2, Color("#F8BBD0"))
			draw_circle(lp + Vector2(2, -3), 1.6, Color("#FFE082"))


func _draw_road_tile(x: int, y: int, _center: Vector2, pts: PackedVector2Array, inside: bool) -> void:
	var r_col := COLOR_ROAD_A if (x + y) % 2 == 0 else COLOR_ROAD_B
	if not inside:
		r_col = r_col.lerp(COLOR_OUTER_GRASS_A, 0.14)
	draw_colored_polygon(pts, r_col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), COLOR_ROAD_GROUT, 1.1, true)

	var mid_tl := pts[3].lerp(pts[0], 0.5)
	var mid_tr := pts[0].lerp(pts[1], 0.5)
	var mid_br := pts[1].lerp(pts[2], 0.5)
	var mid_bl := pts[2].lerp(pts[3], 0.5)
	draw_line(mid_tl, mid_br, COLOR_ROAD_GROUT, 1.2, true)
	draw_line(mid_tr, mid_bl, COLOR_ROAD_GROUT, 1.2, true)

	if inside:
		if not road_cells.has(Vector2i(x - 1, y)) and not water_cells.has(Vector2i(x - 1, y)):
			draw_line(pts[3], pts[0], COLOR_CURB, 4.0, true)
		if not road_cells.has(Vector2i(x, y - 1)) and not water_cells.has(Vector2i(x, y - 1)):
			draw_line(pts[0], pts[1], COLOR_CURB, 4.0, true)
		if not road_cells.has(Vector2i(x + 1, y)) and not water_cells.has(Vector2i(x + 1, y)):
			draw_line(pts[1], pts[2], COLOR_CURB, 4.0, true)
		if not road_cells.has(Vector2i(x, y + 1)) and not water_cells.has(Vector2i(x, y + 1)):
			draw_line(pts[2], pts[3], COLOR_CURB, 4.0, true)


func _outer_fade_factor(x: int, y: int) -> float:
	# 计算距离核心小镇的切比雪夫外扩距离，越往远景越柔和融入底色（0 = 近景清晰，1 = 完全融入雾气草地）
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
	var dist := float(maxi(dx, dy))
	return clampf((dist - 5.0) / 8.0, 0.0, 1.0)


func _draw_grass_tile(x: int, y: int, center: Vector2, pts: PackedVector2Array, inside: bool) -> void:
	var fade := 0.0 if inside else _outer_fade_factor(x, y)
	var g_col: Color
	if inside:
		g_col = COLOR_GRASS_A if (x + y) % 2 == 0 else COLOR_GRASS_B
	elif x > MAP_SIZE and y < CANAL_Y_START:
		# 东侧汪汪公园区远景暖阳草坪
		g_col = COLOR_DOG_MEADOW_A if (x + y) % 2 == 0 else COLOR_DOG_MEADOW_B
	else:
		g_col = COLOR_OUTER_GRASS_A if (x + y) % 2 == 0 else COLOR_OUTER_GRASS_B

	if fade > 0.0:
		g_col = g_col.lerp(COLOR_BACKDROP, fade)

	draw_colored_polygon(pts, g_col)
	if inside:
		draw_polyline(pts + PackedVector2Array([pts[0]]), COLOR_OUTLINE, 1.0, true)

	# 南侧对岸草坪边缘柔和石块/青苔滚边（14×14 在 y=15，扩城后南岸首排在 y=14）
	var south_bank_y: int = CANAL_Y_END + 2 if MAP_SIZE == MIN_MAP_SIZE else CANAL_Y_END + 1
	if y == south_bank_y:
		draw_line(pts[3], pts[0], Color("#8BAE6E", 0.55 * (1.0 - fade)), 3.0, true)
		draw_line(pts[0], pts[1], Color("#8BAE6E", 0.55 * (1.0 - fade)), 3.0, true)

	# 手绘草簇与暖色野花点缀（随远景距离自然淡出，消除格子切割感）
	var detail_alpha := 1.0 - fade * 0.85
	if detail_alpha <= 0.12:
		return
	var h := _cell_hash(x, y, 7)
	var tuft_mod := 3 if inside else 2
	if h % tuft_mod == 0:
		var ox := float((h % 36) - 18)
		var oy := float(((h / 7) % 18) - 9)
		var gp := center + Vector2(ox, oy)
		var tc := Color(COLOR_GRASS_TUFT.r, COLOR_GRASS_TUFT.g, COLOR_GRASS_TUFT.b, COLOR_GRASS_TUFT.a * detail_alpha)
		draw_line(gp, gp + Vector2(-4, -7), tc, 1.8, true)
		draw_line(gp, gp + Vector2(1, -9), tc, 1.8, true)
		draw_line(gp, gp + Vector2(5, -6), tc, 1.8, true)
	var flower_mod := 5 if inside else 4
	if h % flower_mod == 0:
		var fx := float(((h / 11) % 44) - 22)
		var fy := float(((h / 17) % 20) - 10)
		var fp := center + Vector2(fx, fy)
		var flower_col := Color("#FFF8EC") if (h % 2 == 0) else (Color("#F7B7C4") if (h % 3 == 0) else Color("#FFE082"))
		flower_col.a = detail_alpha
		draw_circle(fp, 3.6, flower_col)
		draw_circle(fp, 1.4, Color("#F2A65A", detail_alpha))


func _draw_town_perimeter_fences() -> void:
	# 北侧边界 (y = 0, x = 0..MAP_SIZE-1 避开道路 x=6,7)
	for x in range(MAP_SIZE):
		if x == 6 or x == 7:
			continue
		var center := IsoGrid.grid_to_world(Vector2i(x, 0))
		var pts := IsoGrid.diamond_points(center, 1.0)
		_draw_fence_segment(pts[3], pts[0])

	# 西侧边界 (x = 0, y = 0..MAP_SIZE-1 避开道路 y=6,7 与水渠 y=12,13)
	for y in range(MAP_SIZE):
		if y == 6 or y == 7 or (y >= CANAL_Y_START and y <= CANAL_Y_END):
			continue
		var center := IsoGrid.grid_to_world(Vector2i(0, y))
		var pts := IsoGrid.diamond_points(center, 1.0)
		_draw_fence_segment(pts[3], pts[2])


func _draw_fence_segment(a: Vector2, b: Vector2) -> void:
	var h := 14.0
	draw_line(a + Vector2(0, -h * 0.45), b + Vector2(0, -h * 0.45), COLOR_FENCE_WOOD, 3.6, true)
	draw_line(a + Vector2(0, -h * 0.85), b + Vector2(0, -h * 0.85), COLOR_FENCE_WOOD, 3.6, true)
	for t in [0.15, 0.5, 0.85]:
		var p := a.lerp(b, t)
		draw_line(p, p + Vector2(0, -h), COLOR_FENCE_OUTLINE, 4.6, true)
		draw_line(p, p + Vector2(0, -h + 1.0), COLOR_FENCE_WOOD, 2.8, true)
