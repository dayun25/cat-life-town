class_name SceneryWaterShimmer
extends MeshInstance2D

## 单 DrawCall 水面流光网格层（仅覆盖已解锁非码头水面，零每帧 CPU 重绘）
## 挂载于 TownWorld 中 IsoGround 之后、YSortObjects 之前，保证水波位于岸线/栈道/建筑/小猫下方。

const WATER_SHADER := preload("res://world/scenery_water_shimmer.gdshader")

var _shader_mat: ShaderMaterial
var _last_districts_key: String = ""
var _tile_count: int = 0
var _target_shimmer: Color = Color(0.95, 0.99, 1.0, 0.26)
var _target_glint: Color = Color(1.0, 0.98, 0.90, 0.36)
var _target_strength: float = 1.0
var _cur_shimmer: Color = Color(0.95, 0.99, 1.0, 0.26)
var _cur_glint: Color = Color(1.0, 0.98, 0.90, 0.36)
var _cur_strength: float = 1.0


func _ready() -> void:
	name = "SceneryWaterShimmer"
	z_index = 0
	_ensure_material()
	set_process(false)


func _ensure_material() -> void:
	if _shader_mat != null:
		return
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = WATER_SHADER
	_shader_mat.set_shader_parameter("shimmer_color", _cur_shimmer)
	_shader_mat.set_shader_parameter("glint_color", _cur_glint)
	_shader_mat.set_shader_parameter("shimmer_strength", _cur_strength)
	material = _shader_mat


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

	for x in range(world_size):
		for y in range(world_size):
			var cell := Vector2i(x, y)
			var info: Dictionary = TownMapLayout.get_cell_info(cell)
			if not bool(info.get("is_water", false)):
				continue
			var tile_type: String = str(info.get("type", "water"))
			if tile_type == "pier":
				continue
			if not TownMapLayout.is_cell_unlocked(cell, sorted_ids):
				continue

			var elev: float = float(info.get("elev", 0.0))
			var center: Vector2 = IsoGrid.grid_to_world_elev(cell, elev)
			var pts: PackedVector2Array = IsoGrid.diamond_points(center, 1.02)

			var water_kind: float = 0.0
			var is_stream: float = 0.0
			if tile_type == "hot_stream":
				water_kind = 1.0
				is_stream = 1.0
			elif tile_type == "stream":
				water_kind = 0.5
				is_stream = 1.0

			# 靠岸边的水格稍微降低振幅，使岸线柔和自然
			var shore_w: float = 1.0
			if tile_type == "water":
				var north_info: Dictionary = TownMapLayout.get_cell_info(Vector2i(x, maxi(0, y - 1)))
				var south_info: Dictionary = TownMapLayout.get_cell_info(Vector2i(x, mini(world_size - 1, y + 1)))
				if not bool(north_info.get("is_water", false)) or not bool(south_info.get("is_water", false)):
					shore_w = 0.68

			var c := Color(water_kind, shore_w, is_stream, 1.0)
			# 菱形拆为 2 个三角形 (0,1,2) 与 (0,2,3)
			var tri_idx: Array[int] = [0, 1, 2, 0, 2, 3]
			for idx in tri_idx:
				var p: Vector2 = pts[idx]
				verts.append(p)
				uvs.append(p / 128.0)
				colors.append(c)
			count += 1

	_tile_count = count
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
		_target_strength *= 0.82

	if immediate:
		_cur_shimmer = _target_shimmer
		_cur_glint = _target_glint
		_cur_strength = _target_strength
		_push_uniforms()
		set_process(false)
	else:
		set_process(true)


func _process(delta: float) -> void:
	var k: float = clampf(delta * 2.0, 0.0, 1.0)
	_cur_shimmer = _cur_shimmer.lerp(_target_shimmer, k)
	_cur_glint = _cur_glint.lerp(_target_glint, k)
	_cur_strength = lerpf(_cur_strength, _target_strength, k)
	_push_uniforms()
	if _cur_shimmer.is_equal_approx(_target_shimmer) and absf(_cur_strength - _target_strength) < 0.005:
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
