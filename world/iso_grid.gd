class_name IsoGrid
extends RefCounted

## 2.5D 等距菱形网格坐标换算工具（标准 2:1 比例）
const TILE_W: float = 128.0
const TILE_H: float = 64.0
const HALF_W: float = 64.0
const HALF_H: float = 32.0


static func grid_to_world(cell: Vector2i) -> Vector2:
	var wx: float = float(cell.x - cell.y) * HALF_W
	var wy: float = float(cell.x + cell.y) * HALF_H
	return Vector2(wx, wy)


static func world_to_grid(pos: Vector2) -> Vector2i:
	var gx: float = (pos.x / HALF_W + pos.y / HALF_H) * 0.5
	var gy: float = (pos.y / HALF_H - pos.x / HALF_W) * 0.5
	return Vector2i(floori(gx + 0.5), floori(gy + 0.5))


static func diamond_points(center: Vector2, scale_factor: float = 1.0) -> PackedVector2Array:
	var hw := HALF_W * scale_factor
	var hh := HALF_H * scale_factor
	return PackedVector2Array([
		center + Vector2(0.0, -hh),
		center + Vector2(hw, 0.0),
		center + Vector2(0.0, hh),
		center + Vector2(-hw, 0.0),
	])
