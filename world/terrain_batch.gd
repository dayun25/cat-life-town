extends RefCounted

## 将按画家顺序提交的地表笔画烘成单个二维三角网格。坐标与 IsoGrid 保持一致。
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func finish() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if _points.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _vertex(point: Vector2, color: Color) -> void:
	_points.append(point)
	_colors.append(color)


func _triangle(a: int, b: int, c: int) -> void:
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)


## 地砖、挡墙和木板都是凸多边形。
func polygon(points: PackedVector2Array, color: Color) -> void:
	var start := _points.size()
	for p in points:
		_vertex(p, color)
	for i in range(2, points.size()):
		_triangle(start, start + i - 1, start + i)


func gradient_tile(points: PackedVector2Array, colors: PackedColorArray) -> void:
	var start := _points.size()
	for i in 4:
		_vertex(points[i], colors[i])
	_triangle(start, start + 1, start + 2)
	_triangle(start, start + 2, start + 3)


func line(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var half := (b - a).orthogonal().normalized() * (width * 0.5)
	var rim := half.normalized() * 0.85
	var clear := Color(color, 0.0)
	var start := _points.size()
	_vertex(a - half - rim, clear)
	_vertex(b - half - rim, clear)
	_vertex(a - half, color)
	_vertex(b - half, color)
	_vertex(a + half, color)
	_vertex(b + half, color)
	_vertex(a + half + rim, clear)
	_vertex(b + half + rim, clear)
	for i in range(start, start + 6, 2):
		_triangle(i, i + 1, i + 2)
		_triangle(i + 1, i + 3, i + 2)


func polyline(points: PackedVector2Array, color: Color, width: float) -> void:
	for i in range(1, points.size()):
		line(points[i - 1], points[i], color, width)


func circle(center: Vector2, radius: float, color: Color) -> void:
	oval(center, Vector2(radius, radius), color)


func oval(center: Vector2, radii: Vector2, color: Color, soft := false) -> void:
	var start := _points.size()
	var side_count := 8 if radii.x <= 5.0 else 14
	var edge := Color(color, 0.0) if soft else color
	_vertex(center, color)
	for i in side_count:
		_vertex(center + Vector2.from_angle(TAU * i / side_count) * radii, edge)
		_triangle(start, start + 1 + i, start + 1 + (i + 1) % side_count)


func arc(center: Vector2, radii: Vector2, angle: float, sides: int, color: Color, width: float) -> void:
	var last := center + Vector2(radii.x, 0)
	for i in range(1, sides + 1):
		var point := center + Vector2.from_angle(angle * i / sides) * radii
		line(last, point, color, width)
		last = point
