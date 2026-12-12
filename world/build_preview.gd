extends Node2D

## 仅重绘占地。幽灵建筑复用正式贴图和偏移，不进入经营、寻路或存档。
const Building := preload("res://world/town_building.gd")

var building: BuildingData
var _ghost: Building
var _cells: Array[Vector2i] = []
var _valid := false


func update_preview(cells: Array[Vector2i], valid: bool, data: BuildingData) -> void:
	_cells = cells
	_valid = valid
	if building != data:
		if _ghost != null:
			_ghost.hide()
			_ghost.queue_free()
			_ghost = null
		building = data
		if data != null:
			_ghost = Building.new()
			_ghost.setup_ghost(data)
			_ghost.show_behind_parent = true
			add_child(_ghost)
	visible = not cells.is_empty()
	if visible and _ghost != null:
		_ghost.position = IsoGrid.grid_to_world_elev(cells.back(), TownMapLayout.get_elevation(cells[0]))
		_ghost.modulate = Color(1, 1, 1, 0.72) if valid else Color(1, 0.67, 0.6, 0.62)
	queue_redraw()


func contains_point(point: Vector2) -> bool:
	return visible and (_cells.has(IsoGrid.world_to_grid_smart(point)) or (_ghost != null and _ghost.contains_art(point)))


func _draw() -> void:
	var fill := Color("#8CEAC1", 0.53) if _valid else Color("#FFAA88", 0.65)
	var ink := Color("#105448") if _valid else Color("#802C33")
	for cell in _cells:
		var center := IsoGrid.grid_to_world_elev(cell, TownMapLayout.get_elevation(cell))
		var diamond := IsoGrid.diamond_points(center, 0.96)
		draw_colored_polygon(diamond, fill)
		diamond.append(diamond[0])
		draw_polyline(diamond, ink, 3, true)
		if _valid:
			draw_polyline(PackedVector2Array([center + Vector2(-12, 0), center + Vector2(-3, 9), center + Vector2(13, -10)]), ink, 5, true)
		else:
			for side in [-1, 1]:
				var offset := Vector2(10 * side, 10)
				draw_line(center - offset, center + offset, ink, 5, true)
