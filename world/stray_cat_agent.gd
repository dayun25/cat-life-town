extends Node2D

## 街角脏兮兮流浪猫 Agent（使用正式物种贴图 + 泥点污渍覆盖 + 漂浮求助气泡，点击直达洗护屋定向救助）

const TEXTURE_DIR := "res://assets/textures/species/"
const HELP_LINES: Array[String] = ["求洗澡喵~", "好脏呀...", "身上都是泥...", "带我洗澡吧~"]

var species: SpeciesData
var astar: AStarGrid2D
var walkable_cells: Array[Vector2i] = []
var current_cell: Vector2i = Vector2i(6, 6)

var _path: Array[Vector2i] = []
var _move_speed: float = 46.0
var _wait_timer: float = 1.8
var _anim_time: float = 0.0
var _facing_dir: float = 1.0
var _is_moving: bool = false

var _body_pivot: Node2D
var _sprite: Sprite2D
var _mud_overlay: MudOverlay
var _has_texture: bool = false

var _bubble_panel: PanelContainer
var _bubble_label: Label
var _bubble_cycle_timer: float = 3.5
var _bubble_line_idx: int = 0
var _bounce_tween: Tween


class MudOverlay extends Node2D:
	var spots: Array[Dictionary] = []

	func _init() -> void:
		spots = [
			{"pos": Vector2(-14.0, -46.0), "rx": 8.0, "ry": 5.5, "col": Color("#6B4E37", 0.78)},
			{"pos": Vector2(10.0, -52.0), "rx": 6.5, "ry": 4.8, "col": Color("#5E432E", 0.72)},
			{"pos": Vector2(-4.0, -28.0), "rx": 10.0, "ry": 6.0, "col": Color("#6B4E37", 0.80)},
			{"pos": Vector2(14.0, -22.0), "rx": 7.5, "ry": 5.0, "col": Color("#543B28", 0.75)},
			{"pos": Vector2(-16.0, -16.0), "rx": 6.0, "ry": 4.2, "col": Color("#785940", 0.72)},
			{"pos": Vector2(2.0, -60.0), "rx": 5.0, "ry": 3.5, "col": Color("#5E432E", 0.68)},
		]

	func _draw() -> void:
		for s in spots:
			var p: Vector2 = s["pos"] as Vector2
			var rx: float = float(s["rx"])
			var ry: float = float(s["ry"])
			var col: Color = s["col"] as Color
			draw_set_transform(p, 0.2, Vector2(1.0, ry / maxf(rx, 0.1)))
			draw_circle(Vector2.ZERO, rx, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func setup(s_data: SpeciesData, grid_astar: AStarGrid2D, road_list: Array[Vector2i], start_cell: Vector2i) -> void:
	species = s_data
	astar = grid_astar
	walkable_cells = road_list
	current_cell = start_cell
	position = IsoGrid.grid_to_world_elev(start_cell, TownMapLayout.get_elevation(start_cell))
	_anim_time = randf() * TAU
	_wait_timer = randf_range(2.2, 4.5)
	_bubble_line_idx = randi() % HELP_LINES.size()
	_setup_sprite()
	_create_bubble()
	queue_redraw()


func _setup_sprite() -> void:
	_has_texture = false
	if species == null:
		return
	var tex_path: String = "%s%s.png" % [TEXTURE_DIR, species.species_id]
	if not ResourceLoader.exists(tex_path):
		return
	var tex := load(tex_path) as Texture2D
	if tex == null:
		return

	if _body_pivot == null:
		_body_pivot = Node2D.new()
		add_child(_body_pivot)
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.centered = false
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_body_pivot.add_child(_sprite)

	_sprite.texture = tex
	var tex_size: Vector2 = tex.get_size()
	_sprite.offset = Vector2(-tex_size.x * 0.5, -(tex_size.y - 12.0))
	_sprite.scale = Vector2(0.34, 0.34)
	# 灰扑扑的脏色调，与干净居民小猫形成鲜明对比
	_sprite.modulate = Color(0.76, 0.68, 0.59, 1.0)
	_has_texture = true

	if _mud_overlay == null:
		_mud_overlay = MudOverlay.new()
		_body_pivot.add_child(_mud_overlay)


func _create_bubble() -> void:
	if _bubble_panel != null:
		return
	_bubble_panel = PanelContainer.new()
	_bubble_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style := StyleBoxFlat.new()
	style.bg_color = Color("#FFF8EC", 0.96)
	style.border_color = Color("#D97A54")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	_bubble_panel.add_theme_stylebox_override("panel", style)

	_bubble_label = Label.new()
	_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble_label.text = HELP_LINES[_bubble_line_idx]
	_bubble_label.add_theme_color_override("font_color", Color("#4A3525"))
	_bubble_label.add_theme_font_size_override("font_size", 16)
	_bubble_panel.add_child(_bubble_label)

	_bubble_panel.position = Vector2(-64.0, -118.0)
	_bubble_panel.custom_minimum_size = Vector2(128.0, 30.0)
	add_child(_bubble_panel)


func is_point_inside(world_pos: Vector2) -> bool:
	var body_center: Vector2 = global_position + Vector2(0.0, -32.0)
	if world_pos.distance_to(body_center) <= 56.0:
		return true
	var tapped_cell: Vector2i = IsoGrid.world_to_grid_smart(world_pos)
	return tapped_cell == current_cell


func play_tap_bounce() -> void:
	if _bounce_tween != null and _bounce_tween.is_running():
		_bounce_tween.kill()
	scale = Vector2(1.14, 0.88)
	_bounce_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bounce_tween.tween_property(self, "scale", Vector2.ONE, 0.22)


func _process(delta: float) -> void:
	_anim_time += delta
	_bubble_cycle_timer -= delta
	if _bubble_cycle_timer <= 0.0:
		_bubble_cycle_timer = randf_range(3.2, 4.8)
		_bubble_line_idx = (_bubble_line_idx + 1) % HELP_LINES.size()
		if _bubble_label != null:
			_bubble_label.text = HELP_LINES[_bubble_line_idx]

	if _bubble_panel != null:
		var bob_y: float = sin(_anim_time * 3.4) * 4.0
		_bubble_panel.position = Vector2(-64.0, -118.0 + bob_y)

	if _path.is_empty():
		_is_moving = false
		_wait_timer -= delta
		if _wait_timer <= 0.0:
			_pick_next_destination()
	else:
		_is_moving = true
		var next_cell: Vector2i = _path[0]
		var target_pos: Vector2 = IsoGrid.grid_to_world_elev(next_cell, TownMapLayout.get_elevation(next_cell))
		var diff: Vector2 = target_pos - position
		if absf(diff.x) > 1.0:
			_facing_dir = 1.0 if diff.x >= 0.0 else -1.0
		var step: float = _move_speed * delta
		if diff.length() <= step:
			position = target_pos
			current_cell = next_cell
			_path.remove_at(0)
			if _path.is_empty():
				_wait_timer = randf_range(3.0, 5.8)
		else:
			position += diff.normalized() * step

	if _has_texture and _body_pivot != null:
		var bounce_y: float = -absf(sin(_anim_time * 8.0)) * 4.5 if _is_moving else 0.0
		# 蹲在街角时微微发抖，增加“求救助”的可怜感
		var shiver_x: float = sin(_anim_time * 18.0) * 1.1 if (not _is_moving and fmod(_anim_time, 4.0) < 0.7) else 0.0
		var squash: float = 1.0 + (sin(_anim_time * 16.0) * 0.045 if _is_moving else sin(_anim_time * 2.6) * 0.025)
		var tilt: float = sin(_anim_time * 8.0) * 0.04 if _is_moving else sin(_anim_time * 2.0) * 0.015
		_body_pivot.position = Vector2(shiver_x, bounce_y)
		_body_pivot.scale = Vector2(_facing_dir / squash, squash)
		_body_pivot.rotation = tilt

	queue_redraw()


func _pick_next_destination() -> void:
	if astar == null or walkable_cells.is_empty():
		_wait_timer = 3.0
		return
	var dest: Vector2i = walkable_cells[randi() % walkable_cells.size()]
	if dest == current_cell:
		_wait_timer = 2.0
		return
	var id_path: Array[Vector2i] = astar.get_id_path(current_cell, dest)
	_path.clear()
	# 流浪猫在附近街角小范围溜达（最多走 4 格）
	var limit: int = mini(id_path.size(), 5)
	for i in range(1, limit):
		_path.append(id_path[i])


func _draw() -> void:
	if species == null:
		return

	# 1. 柔和脉动求助光环，方便手机竖屏一眼认出可点击的流浪猫
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 4.0)
	draw_set_transform(Vector2(0.0, -1.0), 0.0, Vector2(1.35, 0.52))
	draw_arc(Vector2.ZERO, 24.0 + pulse * 4.0, 0.0, TAU, 28, Color("#E58E4A", 0.35 + pulse * 0.35), 2.8, true)
	draw_circle(Vector2.ZERO, 22.0, Color("#4A3525", 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 漂浮的小灰尘点点
	for i in range(3):
		var angle: float = _anim_time * 1.4 + float(i) * 2.1
		var dust_pos := Vector2(cos(angle) * 26.0, -34.0 - float(i) * 12.0 + sin(angle * 1.7) * 5.0)
		draw_circle(dust_pos, 2.8, Color("#8C735B", 0.55))

	if _has_texture:
		return

	# 兜底几何脏小猫绘制
	var outline := Color("#4A3525")
	var dirty_primary: Color = species.primary_color.lerp(Color("#7C6552"), 0.42)
	draw_circle(Vector2(0.0, -16.0), 15.0, dirty_primary)
	draw_arc(Vector2(0.0, -16.0), 15.0, 0.0, TAU, 24, outline, 2.2, true)
	draw_circle(Vector2(2.0, -34.0), 13.0, dirty_primary)
	draw_arc(Vector2(2.0, -34.0), 13.0, 0.0, TAU, 24, outline, 2.2, true)
	draw_circle(Vector2(-5.0, -18.0), 5.0, Color("#5E432E", 0.78))
	draw_circle(Vector2(7.0, -30.0), 4.0, Color("#5E432E", 0.75))
