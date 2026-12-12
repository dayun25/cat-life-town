class_name SceneryWaterShimmer
extends MeshInstance2D

## 单 DrawCall 水面流光网格层（仅覆盖已解锁非码头水面，零每帧 CPU 重绘）
## 挂载于 TownWorld 中 IsoGround 之后、YSortObjects 之前，保证水波位于岸线/栈道/建筑/小猫下方。

const WATER_SHADER := preload("res://world/scenery_water_shimmer.gdshader")

var _shader_mat: ShaderMaterial
var _last_districts_key: String = ""
var _tile_count: int = 0
var _rebuild_count: int = 0
var _target_shimmer: Color = Color(0.95, 0.99, 1.0, 0.26)
var _target_glint: Color = Color(1.0, 0.98, 0.90, 0.36)
var _target_strength: float = 1.0
var _cur_shimmer: Color = Color(0.95, 0.99, 1.0, 0.26)
var _cur_glint: Color = Color(1.0, 0.98, 0.90, 0.36)
var _cur_strength: float = 1.0
var _cur_zoom: float = 1.0


func _ready() -> void:
	name = "SceneryWaterShimmer"
	z_index = 0
	_ensure_material()
	set_process(false)
	if TimeWeatherManager != null:
		if not TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
			TimeWeatherManager.phase_changed.connect(_on_phase_changed)
		if not TimeWeatherManager.weather_changed.is_connected(_on_weather_changed):
			TimeWeatherManager.weather_changed.connect(_on_weather_changed)
		set_phase_style(TimeWeatherManager.current_phase_id, TimeWeatherManager.current_weather, true)


func _exit_tree() -> void:
	if TimeWeatherManager != null:
		if TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
			TimeWeatherManager.phase_changed.disconnect(_on_phase_changed)
		if TimeWeatherManager.weather_changed.is_connected(_on_weather_changed):
			TimeWeatherManager.weather_changed.disconnect(_on_weather_changed)
	set_process(false)
	mesh = null
	material = null
	_shader_mat = null


func _on_phase_changed(phase_id: String, _display_name: String, _tint: Color) -> void:
	var weather_id: String = TimeWeatherManager.current_weather if TimeWeatherManager != null else "sunny"
	set_phase_style(phase_id, weather_id, false)


func _on_weather_changed(weather_id: String, _display_name: String) -> void:
	var phase_id: String = TimeWeatherManager.current_phase_id if TimeWeatherManager != null else "morning"
	set_phase_style(phase_id, weather_id, false)


func _ensure_material() -> void:
	if _shader_mat != null:
		return
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = WATER_SHADER
	_shader_mat.set_shader_parameter("shimmer_color", _cur_shimmer)
	_shader_mat.set_shader_parameter("glint_color", _cur_glint)
	_shader_mat.set_shader_parameter("shimmer_strength", _cur_strength)
	_shader_mat.set_shader_parameter("zoom_factor", _cur_zoom)
	material = _shader_mat


func _is_open_water_cell(cell: Vector2i, sorted_ids: Array[String], world_size: int) -> bool:
	if cell.x < 0 or cell.x >= world_size or cell.y < 0 or cell.y >= world_size:
		return false
	var info: Dictionary = TownMapLayout.get_cell_info(cell)
	if not bool(info.get("is_water", false)):
		return false
	if bool(info.get("is_bridge", false)):
		return false
	if str(info.get("type", "water")) == "pier":
		return false
	return TownMapLayout.is_cell_unlocked(cell, sorted_ids)


func rebuild_for_districts(unlocked_districts: Array) -> void:
	_ensure_material()
	var sorted_ids: Array[String] = ["cat_main_street"]
	for entry in unlocked_districts:
		var s: String = str(entry)
		if not s.is_empty() and not sorted_ids.has(s):
			sorted_ids.append(s)
	sorted_ids.sort()
	var key: String = ",".join(sorted_ids)
	if key == _last_districts_key and mesh != null:
		return
	_last_districts_key = key

	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var world_size: int = TownMapLayout.WORLD_SIZE
	var count: int = 0

	# 菱形 4 个顶点对应的 3 个邻格方向（0=北顶, 1=东右, 2=南底, 3=西左）
	const CORNER_NEIGHBORS: Array = [
		[Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, -1)],
		[Vector2i(0, -1), Vector2i(1, 0), Vector2i(1, -1)],
		[Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
		[Vector2i(0, 1), Vector2i(-1, 0), Vector2i(-1, 1)],
	]

	for x in range(world_size):
		for y in range(world_size):
			var cell := Vector2i(x, y)
			var info: Dictionary = TownMapLayout.get_cell_info(cell)
			if not bool(info.get("is_water", false)):
				continue
			if bool(info.get("is_bridge", false)):
				continue
			var tile_type: String = str(info.get("type", "water"))
			if tile_type == "pier":
				continue
			if not TownMapLayout.is_cell_unlocked(cell, sorted_ids):
				continue

			var elev: float = float(info.get("elev", 0.0))
			var center: Vector2 = IsoGrid.grid_to_world_elev(cell, elev)
			var pts: PackedVector2Array = IsoGrid.diamond_points(center, 1.005)

			var water_kind: float = 0.0
			var is_stream: float = 0.0
			if tile_type == "hot_stream":
				water_kind = 1.0
				is_stream = 1.0
			elif tile_type == "stream":
				water_kind = 0.5
				is_stream = 1.0

			# 逐顶点计算岸线/栈道/码头/桥体/未解锁雾区衰减权重：凡接触非开阔水面的顶点权重置 0
			var corner_weights: Array[float] = [1.0, 1.0, 1.0, 1.0]
			var has_boundary: bool = false
			for ci in range(4):
				var dirs: Array = CORNER_NEIGHBORS[ci]
				for d in dirs:
					if not _is_open_water_cell(cell + (d as Vector2i), sorted_ids, world_size):
						corner_weights[ci] = 0.0
						has_boundary = true
						break

			# 若北/西侧有岸壁，将中心点微下移避开 6~10px 岸壁与白沫线
			var has_upper_shore: bool = (
				not _is_open_water_cell(cell + Vector2i(0, -1), sorted_ids, world_size)
				or not _is_open_water_cell(cell + Vector2i(-1, 0), sorted_ids, world_size)
			)
			var mid_pt: Vector2 = center + (Vector2(0.0, 4.0) if has_upper_shore else Vector2.ZERO)
			var mid_w: float = 0.88 if has_boundary else 1.0
			var mid_col := Color(water_kind, mid_w, is_stream, 1.0)

			# 4 三角扇形划分，既保证窄溪流中轴仍有柔和流光，又让所有岸线/桥/栈道边缘平滑衰减至 0
			for edge_i in range(4):
				var next_i: int = (edge_i + 1) % 4
				var p0: Vector2 = pts[edge_i]
				var p1: Vector2 = pts[next_i]
				verts.append(mid_pt)
				uvs.append(mid_pt / 128.0)
				colors.append(mid_col)
				verts.append(p0)
				uvs.append(p0 / 128.0)
				colors.append(Color(water_kind, corner_weights[edge_i], is_stream, 1.0))
				verts.append(p1)
				uvs.append(p1 / 128.0)
				colors.append(Color(water_kind, corner_weights[next_i], is_stream, 1.0))
			count += 1

	_tile_count = count
	_rebuild_count += 1
	if verts.is_empty():
		mesh = null
		visible = false
		return

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors

	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = arr_mesh
	visible = true


func set_phase_style(phase_id: String, weather_id: String = "sunny", immediate: bool = false) -> void:
	_ensure_material()
	match phase_id:
		"morning":
			_target_shimmer = Color(0.96, 0.99, 1.0, 0.26)
			_target_glint = Color(1.0, 0.98, 0.88, 0.38)
			_target_strength = 1.0
		"afternoon":
			_target_shimmer = Color(0.94, 0.99, 1.0, 0.28)
			_target_glint = Color(1.0, 0.99, 0.92, 0.42)
			_target_strength = 1.05
		"evening":
			_target_shimmer = Color(1.0, 0.84, 0.64, 0.30)
			_target_glint = Color(1.0, 0.88, 0.56, 0.44)
			_target_strength = 1.08
		"night":
			# 夜晚叠加冷月银光，配合 CanvasModulate 后保持清透而不发灰
			_target_shimmer = Color(0.82, 0.92, 1.0, 0.24)
			_target_glint = Color(0.95, 0.98, 1.0, 0.38)
			_target_strength = 0.95
		_:
			_target_shimmer = Color(0.95, 0.99, 1.0, 0.26)
			_target_glint = Color(1.0, 0.98, 0.90, 0.36)
			_target_strength = 1.0

	if weather_id == "rainy":
		_target_strength *= 0.72
		_target_glint = _target_glint.lerp(Color(0.82, 0.90, 0.96, _target_glint.a * 0.65), 0.5)
	elif weather_id == "sakura":
		_target_glint = _target_glint.lerp(Color(1.0, 0.88, 0.92, _target_glint.a), 0.35)

	if immediate:
		_cur_shimmer = _target_shimmer
		_cur_glint = _target_glint
		_cur_strength = _target_strength
		_push_uniforms()
		set_process(false)
	else:
		set_process(true)


func set_camera_zoom(zoom_val: float) -> void:
	var clamped: float = clampf(zoom_val, 0.2, 2.0)
	if absf(clamped - _cur_zoom) <= 0.005:
		return
	_cur_zoom = clamped
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("zoom_factor", _cur_zoom)


func _process(delta: float) -> void:
	var k: float = clampf(delta * 2.0, 0.0, 1.0)
	_cur_shimmer = _cur_shimmer.lerp(_target_shimmer, k)
	_cur_glint = _cur_glint.lerp(_target_glint, k)
	_cur_strength = lerpf(_cur_strength, _target_strength, k)
	_push_uniforms()
	if (
		_cur_shimmer.is_equal_approx(_target_shimmer)
		and _cur_glint.is_equal_approx(_target_glint)
		and absf(_cur_strength - _target_strength) < 0.005
	):
		_cur_shimmer = _target_shimmer
		_cur_glint = _target_glint
		_cur_strength = _target_strength
		_push_uniforms()
		set_process(false)


func _push_uniforms() -> void:
	if _shader_mat == null:
		return
	_shader_mat.set_shader_parameter("shimmer_color", _cur_shimmer)
	_shader_mat.set_shader_parameter("glint_color", _cur_glint)
	_shader_mat.set_shader_parameter("shimmer_strength", _cur_strength)


func get_water_tile_count() -> int:
	return _tile_count


func get_rebuild_count() -> int:
	return _rebuild_count
