class_name IsoGrid
extends RefCounted

## 2.5D 等距菱形网格坐标换算工具（标准 2:1 比例，支持三层立体高程投影）
const TILE_W: float = 128.0
const TILE_H: float = 64.0
const HALF_W: float = 64.0
const HALF_H: float = 32.0
const ELEV_STEP_PX: float = 24.0


static func grid_to_world(cell: Vector2i) -> Vector2:
	var wx: float = float(cell.x - cell.y) * HALF_W
	var wy: float = float(cell.x + cell.y) * HALF_H
	return Vector2(wx, wy)


static func grid_to_world_elev(cell: Vector2i, elev: float) -> Vector2:
	return grid_to_world(cell) - Vector2(0.0, elev * ELEV_STEP_PX)


static func world_to_grid(pos: Vector2) -> Vector2i:
	var gx: float = (pos.x / HALF_W + pos.y / HALF_H) * 0.5
	var gy: float = (pos.y / HALF_H - pos.x / HALF_W) * 0.5
	return Vector2i(floori(gx + 0.5), floori(gy + 0.5))


static func world_to_grid_elev(pos: Vector2, elev: float) -> Vector2i:
	return world_to_grid(pos + Vector2(0.0, elev * ELEV_STEP_PX))


static func world_to_grid_smart(pos: Vector2) -> Vector2i:
	for test_elev: float in [2.0, 1.5, 1.0, 0.5]:
		var c: Vector2i = world_to_grid_elev(pos, test_elev)
		if c.x >= 0 and c.x < TownMapLayout.WORLD_SIZE and c.y >= 0 and c.y < TownMapLayout.WORLD_SIZE:
			var info: Dictionary = TownMapLayout.get_cell_info(c)
			if is_equal_approx(float(info.get("elev", 0.0)), test_elev):
				return c
	return world_to_grid(pos)


static func world_to_grid_with_layout(pos: Vector2) -> Vector2i:
	return world_to_grid_smart(pos)


static func diamond_points(center: Vector2, scale_factor: float = 1.0) -> PackedVector2Array:
	var hw := HALF_W * scale_factor
	var hh := HALF_H * scale_factor
	return PackedVector2Array([
		center + Vector2(0.0, -hh),
		center + Vector2(hw, 0.0),
		center + Vector2(0.0, hh),
		center + Vector2(-hw, 0.0),
	])
