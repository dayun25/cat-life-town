extends Node2D

## 通用 2.5D 动物逛街 Agent（采用部件拼装 + Q 弹补间思路，读取 SpeciesData 驱动）

var species: SpeciesData
var astar: AStarGrid2D
var walkable_cells: Array[Vector2i] = []

var _path: Array[Vector2i] = []
var _current_cell: Vector2i = Vector2i(6, 6)
var _move_speed: float = 95.0
var _wait_timer: float = 0.0
var _anim_time: float = 0.0
var _facing_dir: float = 1.0
var _is_moving: bool = false

var _bubble: Label
var _bubble_timer: float = 0.0
var _custom_texture: Texture2D = null
const CHAT_LINES: Array[String] = ["喵呜~", "想吃三文鱼!", "呼噜噜", "今天好暖和", "哪里有猫薄荷?"]
const DOG_CHAT_LINES: Array[String] = ["汪呜~ 小鱼干也好香!", "摇尾巴~", "大骨头烤好了吗!"]


func setup(s_data: SpeciesData, grid_astar: AStarGrid2D, road_list: Array[Vector2i], start_cell: Vector2i) -> void:
	species = s_data
	astar = grid_astar
	walkable_cells = road_list
	_current_cell = start_cell
	position = IsoGrid.grid_to_world(start_cell)
	_anim_time = randf() * 6.28
	_wait_timer = randf_range(0.4, 2.0)
	_custom_texture = _resolve_species_texture()
	_create_bubble()
	queue_redraw()


func _resolve_species_texture() -> Texture2D:
	if species == null:
		return null
	var pack_tex := PackLoader.get_texture(species.species_id)
	if pack_tex != null:
		return pack_tex
	var fallback_paths: Array[String] = [
		"res://packs/pack_dogs/assets/%s.png" % species.species_id,
		"res://assets/textures/%s.png" % species.species_id,
	]
	for path in fallback_paths:
		if ResourceLoader.exists(path):
			return load(path) as Texture2D
	return null


func _create_bubble() -> void:
	_bubble = Label.new()
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.position = Vector2(-60, -82)
	_bubble.custom_minimum_size = Vector2(120, 22)
	_bubble.visible = false
	_bubble.add_theme_color_override("font_color", Color("#4A3525"))
	_bubble.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_bubble.add_theme_constant_override("outline_size", 4)
	_bubble.add_theme_font_size_override("font_size", 14)
	add_child(_bubble)


func _process(delta: float) -> void:
	_anim_time += delta
	if _bubble_timer > 0.0:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0 and _bubble:
			_bubble.visible = false

	if _path.is_empty():
		_is_moving = false
		_wait_timer -= delta
		if _wait_timer <= 0.0:
			_pick_next_destination()
	else:
		_is_moving = true
		var next_cell: Vector2i = _path[0]
		var target_pos := IsoGrid.grid_to_world(next_cell)
		var diff := target_pos - position
		if absf(diff.x) > 1.0:
			_facing_dir = 1.0 if diff.x >= 0.0 else -1.0
		var step := _move_speed * delta
		if diff.length() <= step:
			position = target_pos
			_current_cell = next_cell
			_path.remove_at(0)
			if _path.is_empty():
				_wait_timer = randf_range(1.2, 3.2)
				if randf() < 0.35:
					_show_random_chat()
		else:
			position += diff.normalized() * step

	queue_redraw()


func _pick_next_destination() -> void:
	if astar == null or walkable_cells.is_empty():
		_wait_timer = 2.0
		return
	var dest: Vector2i = walkable_cells[randi() % walkable_cells.size()]
	if dest == _current_cell:
		_wait_timer = 1.0
		return
	var id_path := astar.get_id_path(_current_cell, dest)
	_path.clear()
	for i in range(1, id_path.size()):
		_path.append(id_path[i])


func _show_random_chat() -> void:
	if _bubble == null:
		return
	var pool: Array[String] = CHAT_LINES
	if species != null:
		var pack_lines := PackLoader.get_chat_lines(species.animal_group)
		if not pack_lines.is_empty():
			pool = pack_lines
		elif species.animal_group == "dog":
			pool = DOG_CHAT_LINES
	_bubble.text = pool[randi() % pool.size()]
	_bubble.visible = true
	_bubble_timer = 2.2


func _draw() -> void:
	if species == null:
		return
	var outline := Color("#4A3525")
	# Q 弹走路弹跳 & 待机呼吸形变
	var bounce_y: float = -absf(sin(_anim_time * 10.0)) * 7.0 if _is_moving else 0.0
	var squash: float = 1.0 + (sin(_anim_time * 20.0) * 0.07 if _is_moving else sin(_anim_time * 3.0) * 0.03)
	var tail_swing: float = sin(_anim_time * 6.0) * 7.0

	# 1. 统一脚底椭圆投影
	draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, 18.0, Color("#4A3525", 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 身体与头部（支持左右翻转朝向；扩展包贴图优先）
	draw_set_transform(Vector2(0, bounce_y), 0.0, Vector2(_facing_dir / squash, squash))

	if _custom_texture != null:
		draw_texture_rect(_custom_texture, Rect2(Vector2(-36.0, -68.0), Vector2(72.0, 72.0)), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	# 尾巴
	draw_line(Vector2(-12, -12), Vector2(-24, -22 + tail_swing), species.primary_color, 6.0, true)
	draw_line(Vector2(-12, -12), Vector2(-24, -22 + tail_swing), outline, 1.8, true)

	# 圆团身体
	draw_circle(Vector2(0, -14), 15.0, species.primary_color)
	draw_circle(Vector2(2, -12), 9.0, species.secondary_color)
	draw_arc(Vector2(0, -14), 15.0, 0.0, TAU, 24, outline, 2.2, true)

	# 猫咪头部 + 左右耳
	var head_pos := Vector2(2, -32)
	var ear_l := PackedVector2Array([head_pos + Vector2(-12, -6), head_pos + Vector2(-10, -21), head_pos + Vector2(-2, -11)])
	var ear_r := PackedVector2Array([head_pos + Vector2(12, -6), head_pos + Vector2(10, -21), head_pos + Vector2(2, -11)])
	draw_colored_polygon(ear_l, species.primary_color)
	draw_colored_polygon(ear_r, species.primary_color)
	draw_polyline(ear_l + PackedVector2Array([ear_l[0]]), outline, 2.0, true)
	draw_polyline(ear_r + PackedVector2Array([ear_r[0]]), outline, 2.0, true)

	draw_circle(head_pos, 14.0, species.primary_color)
	draw_arc(head_pos, 14.0, 0.0, TAU, 24, outline, 2.2, true)

	# 可爱五官
	draw_circle(head_pos + Vector2(-3, -1), 2.1, outline)
	draw_circle(head_pos + Vector2(6, -1), 2.1, outline)
	draw_circle(head_pos + Vector2(1.5, 2.5), 1.6, Color("#E88C8C"))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
