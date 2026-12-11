extends Node2D

## 2.5D 等距占位建筑节点（支持自动 Y-Sort、点击缩放反馈与热潮标记）
## 后期有 AI/画师正式 PNG 建筑贴图后，直接在此节点下替换 Sprite2D 即可。

signal clicked(building_node: Node2D)

var data: BuildingData
var grid_origin: Vector2i = Vector2i.ZERO
var level: int = 1
var is_fever: bool = false

var _label: Label
var _badge: Label
var _bounce_tween: Tween
var _custom_texture: Texture2D = null


func setup(b_data: BuildingData, origin_cell: Vector2i, b_level: int = 1) -> void:
	data = b_data
	grid_origin = origin_cell
	level = b_level
	# 定位到占地最前方格子的中心，确保 Y-Sort 遮挡准确
	var anchor_cell := origin_cell + Vector2i(data.footprint.x - 1, data.footprint.y - 1)
	position = IsoGrid.grid_to_world(anchor_cell)
	_custom_texture = _resolve_building_texture()
	_build_labels()
	queue_redraw()


func _resolve_building_texture() -> Texture2D:
	if data == null:
		return null
	var pack_tex := PackLoader.get_texture(data.building_id)
	if pack_tex != null:
		return pack_tex
	var fallback_paths: Array[String] = [
		"res://packs/pack_dogs/assets/%s.png" % data.building_id,
		"res://assets/textures/%s.png" % data.building_id,
	]
	for path in fallback_paths:
		if ResourceLoader.exists(path):
			return load(path) as Texture2D
	return null


func set_fever(active: bool) -> void:
	is_fever = active
	if _badge:
		_badge.visible = active


func set_level(new_level: int) -> void:
	level = new_level
	if _label and data:
		_label.text = "%s Lv.%d" % [data.display_name, level]
	play_tap_bounce()


func play_tap_bounce() -> void:
	if _bounce_tween and _bounce_tween.is_running():
		_bounce_tween.kill()
	scale = Vector2(1.08, 0.92)
	_bounce_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bounce_tween.tween_property(self, "scale", Vector2.ONE, 0.24)


func get_occupied_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if data == null:
		return cells
	for dx in range(data.footprint.x):
		for dy in range(data.footprint.y):
			cells.append(grid_origin + Vector2i(dx, dy))
	return cells


func _build_labels() -> void:
	var label_y: float = -222.0 if _custom_texture != null else -145.0
	var badge_y: float = -248.0 if _custom_texture != null else -172.0
	if _label == null:
		_label = Label.new()
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.position = Vector2(-105, label_y)
		_label.custom_minimum_size = Vector2(210, 28)
		_label.add_theme_color_override("font_color", Color("#4A3525"))
		_label.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
		_label.add_theme_constant_override("outline_size", 5)
		_label.add_theme_font_size_override("font_size", 18)
		add_child(_label)
	_label.text = "%s Lv.%d" % [data.display_name, level]

	if _badge == null:
		_badge = Label.new()
		_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_badge.position = Vector2(-80, badge_y)
		_badge.custom_minimum_size = Vector2(160, 24)
		_badge.text = "热潮 x2!"
		_badge.visible = is_fever
		_badge.add_theme_color_override("font_color", Color("#D94E28"))
		_badge.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
		_badge.add_theme_constant_override("outline_size", 4)
		_badge.add_theme_font_size_override("font_size", 16)
		add_child(_badge)


func _draw() -> void:
	if data == null:
		return
	var outline := Color("#4A3525")
	var span_x := float(data.footprint.x)
	var span_y := float(data.footprint.y)
	# 建筑底座相对锚点（最前格）的偏移
	var w_left := -IsoGrid.HALF_W * span_y
	var w_right := IsoGrid.HALF_W * span_x
	var back_y := -IsoGrid.HALF_H * (span_x + span_y)
	var wall_h: float = 52.0 if data.category == "decor" else 74.0

	var p_front := Vector2(0.0, IsoGrid.HALF_H)
	var p_left := Vector2(w_left, IsoGrid.HALF_H - IsoGrid.HALF_H * span_y)
	var p_right := Vector2(w_right, IsoGrid.HALF_H - IsoGrid.HALF_H * span_x)
	var p_back := Vector2((span_x - span_y) * IsoGrid.HALF_W, IsoGrid.HALF_H + back_y)

	# 统一脚底柔和阴影
	var shadow_offset := Vector2(0.0, 6.0)
	draw_colored_polygon(PackedVector2Array([
		p_front + shadow_offset, p_right + shadow_offset,
		p_back + shadow_offset, p_left + shadow_offset
	]), Color("#4A3525", 0.18))

	# 扩展包/正式建筑 PNG 贴图优先渲染（精确对齐 2:1 等距底座）
	if _custom_texture != null:
		var footprint_scale: float = (span_x + span_y) / 4.0
		var sprite_sz := Vector2(284.0, 284.0) * footprint_scale
		var sprite_pos := Vector2(-sprite_sz.x * 0.5, p_front.y - sprite_sz.y * 0.908)
		draw_texture_rect(_custom_texture, Rect2(sprite_pos, sprite_sz), false)
		return

	# 左右墙面（暖绘本双面明暗）
	var left_wall := PackedVector2Array([
		p_left, p_front, p_front + Vector2(0, -wall_h), p_left + Vector2(0, -wall_h)
	])
	var right_wall := PackedVector2Array([
		p_front, p_right, p_right + Vector2(0, -wall_h), p_front + Vector2(0, -wall_h)
	])
	draw_colored_polygon(left_wall, data.base_color)
	draw_colored_polygon(right_wall, data.base_color.darkened(0.10))

	# 屋顶
	var roof_pts := PackedVector2Array([
		p_front + Vector2(0, -wall_h),
		p_right + Vector2(0, -wall_h),
		p_back + Vector2(0, -wall_h),
		p_left + Vector2(0, -wall_h),
	])
	draw_colored_polygon(roof_pts, data.roof_color)

	# 屋顶小屋脊（增加立体感）
	var ridge_top := (p_front + p_back) * 0.5 + Vector2(0, -wall_h - 24.0)
	draw_colored_polygon(PackedVector2Array([
		p_left + Vector2(0, -wall_h), p_front + Vector2(0, -wall_h), ridge_top
	]), data.roof_color.lightened(0.08))
	draw_colored_polygon(PackedVector2Array([
		p_front + Vector2(0, -wall_h), p_right + Vector2(0, -wall_h), ridge_top
	]), data.roof_color.darkened(0.08))

	# 暖色小橱窗（仅店铺）
	if data.category == "shop":
		var win_center := (p_left + p_front) * 0.5 + Vector2(0, -wall_h * 0.45)
		draw_rect(Rect2(win_center - Vector2(14, 12), Vector2(28, 24)), Color("#FFF3C4"), true)
		draw_rect(Rect2(win_center - Vector2(14, 12), Vector2(28, 24)), outline, false, 2.0)

	# 深暖棕统一描边
	draw_polyline(left_wall + PackedVector2Array([left_wall[0]]), outline, 2.2, true)
	draw_polyline(right_wall + PackedVector2Array([right_wall[0]]), outline, 2.2, true)
	draw_polyline(roof_pts + PackedVector2Array([roof_pts[0]]), outline, 2.2, true)
