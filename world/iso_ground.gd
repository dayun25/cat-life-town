extends Node2D

## 2.5D 暖绘本风等距地面层（草地与小花草簇、暖石板路与路缘石、带 2.5D 驳岸厚度的水渠与建造高亮）
const MAP_SIZE: int = 14

var road_cells: Dictionary = {}
var water_cells: Dictionary = {}
var preview_cells: Array[Vector2i] = []
var preview_valid: bool = true

const COLOR_OUTLINE := Color("#4A3525", 0.16)
const COLOR_GRASS_A := Color("#B5D79D")
const COLOR_GRASS_B := Color("#AED196")
const COLOR_GRASS_TUFT := Color("#88B270", 0.65)
const COLOR_ROAD_A := Color("#EFE3CE")
const COLOR_ROAD_B := Color("#E8D9BE")
const COLOR_ROAD_GROUT := Color("#B89F80", 0.42)
const COLOR_CURB := Color("#D8C3A0")
const COLOR_WATER_A := Color("#83CBE0")
const COLOR_WATER_B := Color("#78C3DA")
const COLOR_WALL_STONE := Color("#C9B08E")
const COLOR_WALL_DARK := Color("#A88D6C")


func _ready() -> void:
	_setup_default_terrain()
	queue_redraw()


func _setup_default_terrain() -> void:
	road_cells.clear()
	water_cells.clear()
	for x in range(MAP_SIZE):
		for y in range(MAP_SIZE):
			var c := Vector2i(x, y)
			# 底部两排为清透暖蓝水渠（留给钓鱼码头）
			if y >= MAP_SIZE - 2:
				water_cells[c] = true
			# 十字商业街石板路 + 中央喷泉小广场
			elif x == 6 or x == 7 or y == 6 or y == 7:
				road_cells[c] = true


func is_inside_map(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < MAP_SIZE and cell.y >= 0 and cell.y < MAP_SIZE


func is_road(cell: Vector2i) -> bool:
	return road_cells.has(cell)


func is_water(cell: Vector2i) -> bool:
	return water_cells.has(cell)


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


func _draw() -> void:
	# 1. 宽广暖阳草坪与延伸水渠远景底板（在 20:9 / 21:9 修长手机屏与平板屏下都无生硬留白）
	var bg_center := IsoGrid.grid_to_world(Vector2i(MAP_SIZE / 2, MAP_SIZE / 2))
	draw_rect(Rect2(bg_center - Vector2(2600, 2600), Vector2(5200, 5200)), Color("#E5EDCE"), true)

	var map_top := IsoGrid.grid_to_world(Vector2i(0, 0)) + Vector2(0, -IsoGrid.HALF_H * 4.5)
	var map_right := IsoGrid.grid_to_world(Vector2i(MAP_SIZE - 1, 0)) + Vector2(IsoGrid.HALF_W * 4.5, 0)
	var map_bottom := IsoGrid.grid_to_world(Vector2i(MAP_SIZE - 1, MAP_SIZE - 1)) + Vector2(0, IsoGrid.HALF_H * 4.5)
	var map_left := IsoGrid.grid_to_world(Vector2i(0, MAP_SIZE - 1)) + Vector2(-IsoGrid.HALF_W * 4.5, 0)
	draw_colored_polygon(PackedVector2Array([map_top, map_right, map_bottom, map_left]), Color("#CFE2B5", 0.72))

	# 水渠沿西南与东南方向柔和延伸，避免水渠在边缘突然截断
	var canal_nw := IsoGrid.grid_to_world(Vector2i(-6, MAP_SIZE - 2)) + Vector2(0, -IsoGrid.HALF_H)
	var canal_ne := IsoGrid.grid_to_world(Vector2i(MAP_SIZE + 5, MAP_SIZE - 2)) + Vector2(IsoGrid.HALF_W, 0)
	var canal_se := IsoGrid.grid_to_world(Vector2i(MAP_SIZE + 5, MAP_SIZE + 4)) + Vector2(0, IsoGrid.HALF_H)
	var canal_sw := IsoGrid.grid_to_world(Vector2i(-6, MAP_SIZE + 4)) + Vector2(-IsoGrid.HALF_W, 0)
	draw_colored_polygon(PackedVector2Array([canal_nw, canal_ne, canal_se, canal_sw]), Color("#8ACDE0", 0.55))

	# 2. 按等距顺序绘制每一格地砖
	for x in range(MAP_SIZE):
		for y in range(MAP_SIZE):
			var c := Vector2i(x, y)
			var center := IsoGrid.grid_to_world(c)
			var pts := IsoGrid.diamond_points(center, 1.0)

			if water_cells.has(c):
				var w_col := COLOR_WATER_A if (x + y) % 2 == 0 else COLOR_WATER_B
				draw_colored_polygon(pts, w_col)
				# 水渠上边缘绘制 2.5D 石砌驳岸立面（让岸边立刻有层次感）
				if y == MAP_SIZE - 2:
					var wall_h := 16.0
					var top_pt := pts[0]
					var right_pt := pts[1]
					var wall_poly := PackedVector2Array([
						top_pt,
						right_pt,
						right_pt + Vector2(0, wall_h),
						top_pt + Vector2(0, wall_h),
					])
					draw_colored_polygon(wall_poly, COLOR_WALL_STONE)
					draw_polyline(PackedVector2Array([top_pt, right_pt]), Color("#4A3525", 0.45), 2.0, true)
					draw_polyline(PackedVector2Array([top_pt + Vector2(0, wall_h), right_pt + Vector2(0, wall_h)]), Color("#4A3525", 0.30), 1.6, true)
					# 驳岸石缝
					var mid_top := top_pt.lerp(right_pt, 0.5)
					draw_line(mid_top, mid_top + Vector2(0, wall_h), COLOR_WALL_DARK, 1.5)
				# 轻柔水波高光
				if _cell_hash(x, y, 1) % 2 == 0:
					var wave_off := Vector2(float((_cell_hash(x, y, 2) % 20) - 10), float((_cell_hash(x, y, 3) % 10) - 2))
					draw_line(center + wave_off + Vector2(-18, 4), center + wave_off + Vector2(14, 4), Color(1, 1, 1, 0.48), 2.2, true)
					draw_line(center + wave_off + Vector2(-6, 11), center + wave_off + Vector2(18, 11), Color(1, 1, 1, 0.32), 1.8, true)

			elif road_cells.has(c):
				var r_col := COLOR_ROAD_A if (x + y) % 2 == 0 else COLOR_ROAD_B
				draw_colored_polygon(pts, r_col)
				draw_polyline(pts + PackedVector2Array([pts[0]]), COLOR_ROAD_GROUT, 1.2, true)
				# 石板路内部十字/交错暖棕砖缝（绘本石板质感）
				var mid_tl := pts[3].lerp(pts[0], 0.5)
				var mid_tr := pts[0].lerp(pts[1], 0.5)
				var mid_br := pts[1].lerp(pts[2], 0.5)
				var mid_bl := pts[2].lerp(pts[3], 0.5)
				draw_line(mid_tl, mid_br, COLOR_ROAD_GROUT, 1.3, true)
				draw_line(mid_tr, mid_bl, COLOR_ROAD_GROUT, 1.3, true)
				# 路缘石柔边（紧邻草地时画浅暖木色边框）
				if not road_cells.has(Vector2i(x - 1, y)) and not water_cells.has(Vector2i(x - 1, y)):
					draw_line(pts[3], pts[0], COLOR_CURB, 4.0, true)
				if not road_cells.has(Vector2i(x, y - 1)) and not water_cells.has(Vector2i(x, y - 1)):
					draw_line(pts[0], pts[1], COLOR_CURB, 4.0, true)
				if not road_cells.has(Vector2i(x + 1, y)) and not water_cells.has(Vector2i(x + 1, y)):
					draw_line(pts[1], pts[2], COLOR_CURB, 4.0, true)
				if not road_cells.has(Vector2i(x, y + 1)) and not water_cells.has(Vector2i(x, y + 1)):
					draw_line(pts[2], pts[3], COLOR_CURB, 4.0, true)

			else:
				var g_col := COLOR_GRASS_A if (x + y) % 2 == 0 else COLOR_GRASS_B
				draw_colored_polygon(pts, g_col)
				draw_polyline(pts + PackedVector2Array([pts[0]]), COLOR_OUTLINE, 1.0, true)
				# 手绘小草簇与零星粉/黄/白小花点缀
				var h := _cell_hash(x, y, 7)
				if h % 3 == 0:
					var ox := float((h % 36) - 18)
					var oy := float(((h / 7) % 18) - 9)
					var gp := center + Vector2(ox, oy)
					draw_line(gp, gp + Vector2(-4, -7), COLOR_GRASS_TUFT, 1.8, true)
					draw_line(gp, gp + Vector2(1, -9), COLOR_GRASS_TUFT, 1.8, true)
					draw_line(gp, gp + Vector2(5, -6), COLOR_GRASS_TUFT, 1.8, true)
				if h % 5 == 0:
					var fx := float(((h / 11) % 44) - 22)
					var fy := float(((h / 17) % 20) - 10)
					var fp := center + Vector2(fx, fy)
					var flower_col := Color("#FFF8EC") if (h % 2 == 0) else (Color("#F7B7C4") if (h % 3 == 0) else Color("#FFE082"))
					draw_circle(fp, 3.4, flower_col)
					draw_circle(fp, 1.4, Color("#F2A65A"))

	# 3. 建造模式占地预览高亮
	if not preview_cells.is_empty():
		var hl := Color(0.35, 0.85, 0.45, 0.45) if preview_valid else Color(0.95, 0.35, 0.35, 0.45)
		var border := Color(0.18, 0.62, 0.28, 0.95) if preview_valid else Color(0.85, 0.2, 0.2, 0.95)
		for pc in preview_cells:
			var center := IsoGrid.grid_to_world(pc)
			var pts := IsoGrid.diamond_points(center, 0.96)
			draw_colored_polygon(pts, hl)
			draw_polyline(pts + PackedVector2Array([pts[0]]), border, 2.5, true)
