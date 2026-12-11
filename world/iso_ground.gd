extends Node2D

## 2.5D 等距地面层（草地、石板路、水渠、东侧断桥预告与建造高亮）
const MAP_SIZE: int = 14

var road_cells: Dictionary = {}
var water_cells: Dictionary = {}
var preview_cells: Array[Vector2i] = []
var preview_valid: bool = true

const COLOR_OUTLINE := Color("#4A3525", 0.25)
const COLOR_GRASS_A := Color("#A8D5A2")
const COLOR_GRASS_B := Color("#9FD098")
const COLOR_ROAD := Color("#EDE1CC")
const COLOR_WATER := Color("#7EC8E3")
const COLOR_BRIDGE := Color("#C9976B")


func _ready() -> void:
	_setup_default_terrain()
	queue_redraw()


func _setup_default_terrain() -> void:
	road_cells.clear()
	water_cells.clear()
	for x in range(MAP_SIZE):
		for y in range(MAP_SIZE):
			var c := Vector2i(x, y)
			# 底部两排为 turquoise 水渠（留给钓鱼码头）
			if y >= MAP_SIZE - 2:
				water_cells[c] = true
			# 十字商业街石板路 + 中央小广场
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


func _draw() -> void:
	for x in range(MAP_SIZE):
		for y in range(MAP_SIZE):
			var c := Vector2i(x, y)
			var center := IsoGrid.grid_to_world(c)
			var pts := IsoGrid.diamond_points(center, 1.0)
			var fill := COLOR_GRASS_A if (x + y) % 2 == 0 else COLOR_GRASS_B
			if water_cells.has(c):
				fill = COLOR_WATER
			elif road_cells.has(c):
				fill = COLOR_ROAD
			draw_colored_polygon(pts, fill)
			draw_polyline(pts + PackedVector2Array([pts[0]]), COLOR_OUTLINE, 1.2, true)

			# 水面波纹点缀
			if water_cells.has(c) and (x + y) % 2 == 0:
				draw_line(center + Vector2(-16, 0), center + Vector2(12, 0), Color(1, 1, 1, 0.45), 2.0, true)

	# 东侧断桥预告（预留未来“狗狗公园区”扩展包入口）
	var bridge_center := IsoGrid.grid_to_world(Vector2i(MAP_SIZE, 6))
	var bridge_pts := IsoGrid.diamond_points(bridge_center, 0.9)
	draw_colored_polygon(bridge_pts, COLOR_BRIDGE)
	draw_polyline(bridge_pts + PackedVector2Array([bridge_pts[0]]), Color("#4A3525"), 2.0, true)

	# 建造模式占地预览高亮
	if not preview_cells.is_empty():
		var hl := Color(0.35, 0.85, 0.45, 0.45) if preview_valid else Color(0.95, 0.35, 0.35, 0.45)
		var border := Color(0.18, 0.62, 0.28, 0.95) if preview_valid else Color(0.85, 0.2, 0.2, 0.95)
		for pc in preview_cells:
			var center := IsoGrid.grid_to_world(pc)
			var pts := IsoGrid.diamond_points(center, 0.96)
			draw_colored_polygon(pts, hl)
			draw_polyline(pts + PackedVector2Array([pts[0]]), border, 2.5, true)
