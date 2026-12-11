extends Node2D

## 2.5D 等距建筑节点（支持正式手绘 PNG 与扩展包贴图自动加载、自动 Y-Sort、点击缩放反馈与热潮标记）
## 按 res://assets/textures/buildings/<building_id>.png 或 PackLoader 注册路径自动启用。

signal clicked(building_node: Node2D)

const TEXTURE_DIR := "res://assets/textures/buildings/"

# 每座建筑的贴图缩放与微调偏移（相对于占地最前格底部顶点 p_front），保证严丝合缝踩在 2:1 菱形格上
const SPRITE_TUNING: Dictionary = {
	"shop_cat_meal": {"scale": 0.59, "offset_y": 8.0, "label_y": -250.0},
	"shop_grooming": {"scale": 0.59, "offset_y": 8.0, "label_y": -248.0},
	"shop_grilled_fish": {"scale": 0.60, "offset_y": 6.0, "label_y": -255.0},
	"shop_massage": {"scale": 0.59, "offset_y": 8.0, "label_y": -238.0},
	"shop_catnip_cafe": {"scale": 0.59, "offset_y": 8.0, "label_y": -250.0},
	"shop_dog_bbq": {"scale": 0.58, "offset_y": 8.0, "label_y": -248.0},
	"shop_capybara_onsen": {"scale": 0.59, "offset_y": 8.0, "label_y": -250.0},
	"producer_pier": {"scale": 0.62, "offset_y": 14.0, "label_y": -210.0},
	"producer_garden": {"scale": 0.60, "offset_y": 10.0, "label_y": -220.0},
	"producer_supply_dock": {"scale": 0.60, "offset_y": 10.0, "label_y": -242.0},
	"decor_cat_tree": {"scale": 0.42, "offset_y": 4.0, "label_y": -180.0},
	"housing_cat_house": {"scale": 0.59, "offset_y": 8.0, "label_y": -252.0},
}

var data: BuildingData
var grid_origin: Vector2i = Vector2i.ZERO
var level: int = 1
var is_fever: bool = false

var _sprite: Sprite2D
var _has_texture: bool = false
var _label: Label
var _badge: Label
var _shortage_badge: Label
var _shortage_text: String = ""
var _bounce_tween: Tween


func setup(b_data: BuildingData, origin_cell: Vector2i, b_level: int = 1) -> void:
	data = b_data
	grid_origin = origin_cell
	level = b_level
	# 定位到占地最前方格子的中心，并叠加地形高程（支持 +1 层梯田与 +2 层山巅），确保 Y-Sort 遮挡准确
	var anchor_cell := origin_cell + Vector2i(data.footprint.x - 1, data.footprint.y - 1)
	var elev: float = TownMapLayout.get_elevation(origin_cell)
	position = IsoGrid.grid_to_world_elev(anchor_cell, elev)
	_setup_sprite()
	_build_labels()
	queue_redraw()


func _resolve_building_texture() -> Texture2D:
	if data == null:
		return null
	var core_path := "%s%s.png" % [TEXTURE_DIR, data.building_id]
	if ResourceLoader.exists(core_path):
		return load(core_path) as Texture2D
	var pack_tex := PackLoader.get_texture(data.building_id)
	if pack_tex != null:
		return pack_tex
	var fallback_path := "res://packs/pack_dogs/assets/%s.png" % data.building_id
	if ResourceLoader.exists(fallback_path):
		return load(fallback_path) as Texture2D
	return null


func _setup_sprite() -> void:
	_has_texture = false
	var tex := _resolve_building_texture()
	if tex == null:
		return

	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.centered = false
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(_sprite)

	_sprite.texture = tex
	var tex_size := tex.get_size()
	var tune: Dictionary = SPRITE_TUNING.get(data.building_id, {})
	var base_target_w := 300.0 if data.footprint.x >= 2 else 215.0
	var s: float = float(tune.get("scale", base_target_w / maxf(1.0, tex_size.x)))
	# 若外部扩展包贴图不是 512px（如 256px），自动按 512 基准归一化缩放
	if tex_size.x > 0.0 and absf(tex_size.x - 512.0) > 16.0:
		s = (512.0 * s) / tex_size.x
	var off_y: float = float(tune.get("offset_y", 6.0))

	var bottom_pad := tex_size.y * (16.0 / 512.0)
	_sprite.offset = Vector2(-tex_size.x * 0.5, -(tex_size.y - bottom_pad))
	_sprite.position = Vector2(0.0, IsoGrid.HALF_H + off_y)
	_sprite.scale = Vector2(s, s)
	_has_texture = true


func set_fever(active: bool) -> void:
	is_fever = active
	if _badge:
		_badge.visible = active
	_refresh_shortage_badge_layout()


func set_shortage_text(text: String) -> void:
	_shortage_text = text.strip_edges()
	if _shortage_badge == null:
		return
	_shortage_badge.text = _shortage_text
	_shortage_badge.visible = not _shortage_text.is_empty()
	_refresh_shortage_badge_layout()


func _refresh_shortage_badge_layout() -> void:
	if _shortage_badge == null:
		return
	var tune: Dictionary = SPRITE_TUNING.get(data.building_id, {}) if data else {}
	var label_y: float = float(tune.get("label_y", -240.0)) if _has_texture else -145.0
	var offset_above: float = 62.0 if is_fever else 36.0
	_shortage_badge.position = Vector2(-84.0, label_y - offset_above)


func set_level(new_level: int) -> void:
	level = new_level
	if _label and data:
		_label.text = "%s Lv.%d" % [data.display_name, level]
	play_tap_bounce()


func play_tap_bounce() -> void:
	if _bounce_tween and _bounce_tween.is_running():
		_bounce_tween.kill()
	scale = Vector2(1.07, 0.93)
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
	var tune: Dictionary = SPRITE_TUNING.get(data.building_id, {}) if data else {}
	var label_y: float = float(tune.get("label_y", -240.0)) if _has_texture else -145.0

	if _label == null:
		_label = Label.new()
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.custom_minimum_size = Vector2(210, 28)
		_label.add_theme_color_override("font_color", Color("#4A3525"))
		_label.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
		_label.add_theme_constant_override("outline_size", 5)
		_label.add_theme_font_size_override("font_size", 18)
		add_child(_label)
	_label.position = Vector2(-105, label_y)
	_label.text = "%s Lv.%d" % [data.display_name, level]

	if _badge == null:
		_badge = Label.new()
		_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_badge.custom_minimum_size = Vector2(160, 24)
		_badge.text = "热潮 x2!"
		_badge.visible = is_fever
		_badge.add_theme_color_override("font_color", Color("#D94E28"))
		_badge.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
		_badge.add_theme_constant_override("outline_size", 4)
		_badge.add_theme_font_size_override("font_size", 16)
		add_child(_badge)
	_badge.position = Vector2(-80, label_y - 26.0)

	if _shortage_badge == null:
		_shortage_badge = Label.new()
		_shortage_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_shortage_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_shortage_badge.custom_minimum_size = Vector2(168.0, 30.0)
		_shortage_badge.add_theme_color_override("font_color", StorybookUI.COL_CREAM)
		_shortage_badge.add_theme_font_size_override("font_size", 16)
		var pill_sb := StorybookUI.make_panel_box(Color("#DF6B6B", 0.96), StorybookUI.COL_INK, 2, 14, 10.0, 3.0, 2)
		_shortage_badge.add_theme_stylebox_override("normal", pill_sb)
		add_child(_shortage_badge)
	_shortage_badge.text = _shortage_text
	_shortage_badge.visible = not _shortage_text.is_empty()
	_refresh_shortage_badge_layout()


func _draw() -> void:
	if data == null:
		return
	var span_x := float(data.footprint.x)
	var span_y := float(data.footprint.y)
	var w_left := -IsoGrid.HALF_W * span_y
	var w_right := IsoGrid.HALF_W * span_x
	var back_y := -IsoGrid.HALF_H * (span_x + span_y)

	var p_front := Vector2(0.0, IsoGrid.HALF_H)
	var p_left := Vector2(w_left, IsoGrid.HALF_H - IsoGrid.HALF_H * span_y)
	var p_right := Vector2(w_right, IsoGrid.HALF_H - IsoGrid.HALF_H * span_x)
	var p_back := Vector2((span_x - span_y) * IsoGrid.HALF_W, IsoGrid.HALF_H + back_y)

	# 统一脚底柔和暖棕阴影（让所有建筑自然“踩实地面”）
	if data.building_id != "producer_pier":
		var shadow_offset := Vector2(0.0, 5.0)
		draw_colored_polygon(PackedVector2Array([
			p_front + shadow_offset, p_right + shadow_offset,
			p_back + shadow_offset, p_left + shadow_offset
		]), Color("#4A3525", 0.16 if _has_texture else 0.18))

	# 若已加载正式手绘 PNG 贴图，不再绘制几何占位块
	if _has_texture:
		return

	var outline := Color("#4A3525")
	var wall_h: float = 52.0 if data.category == "decor" else 74.0

	# 左右墙面（暖绘本双面明暗兜底）
	var left_wall := PackedVector2Array([
		p_left, p_front, p_front + Vector2(0, -wall_h), p_left + Vector2(0, -wall_h)
	])
	var right_wall := PackedVector2Array([
		p_front, p_right, p_right + Vector2(0, -wall_h), p_front + Vector2(0, -wall_h)
	])
	draw_colored_polygon(left_wall, data.base_color)
	draw_colored_polygon(right_wall, data.base_color.darkened(0.10))

	# 顶部屋顶面
	var roof := PackedVector2Array([
		p_front + Vector2(0, -wall_h),
		p_right + Vector2(0, -wall_h),
		p_back + Vector2(0, -wall_h),
		p_left + Vector2(0, -wall_h),
	])
	draw_colored_polygon(roof, data.roof_color)

	# 暖棕绘本描边
	var polys: Array[PackedVector2Array] = [left_wall, right_wall, roof]
	for poly in polys:
		var closed: PackedVector2Array = poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, outline, 2.5, true)

	# 可爱小招牌/门洞点缀
	if data.category == "shop":
		var door_base := (p_front + p_right) * 0.5
		var door_rect := Rect2(door_base + Vector2(-12, -34), Vector2(24, 34))
		draw_rect(door_rect, Color("#FFF8EC"), true)
		draw_rect(door_rect, outline, false, 2.0)
	elif data.building_id == "producer_pier":
		draw_line(p_front + Vector2(-18, -wall_h), p_front + Vector2(-18, -wall_h - 32), outline, 3.0)
		draw_line(p_front + Vector2(-18, -wall_h - 32), p_front + Vector2(22, -wall_h - 14), Color("#FFF8EC"), 2.0)
