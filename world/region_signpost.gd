class_name RegionSignpost
extends Node2D

## 大世界未解锁区域桥头/石阶木质路标（暖绘本手绘风格）
## 矗立于未开放区域入口处：手绘木桩与交叉指路牌 + 漂浮圆角状态徽章 + 轻柔上下浮动，
## 当镇长等级与小鱼干均达标时切换为金色微光「✨ 点击解锁」态，点击触发弹性回弹动画。

const HIT_RADIUS_PX: float = 78.0
const HIT_CENTER_OFFSET: Vector2 = Vector2(0.0, -48.0)
const BADGE_BASE_Y: float = -126.0
const BADGE_MIN_WIDTH: float = 176.0

var district_id: String = ""
var stage_title: String = ""
var req_level: int = 1
var unlock_cost: int = 0

var _can_unlock: bool = false
var _mayor_level: int = 1
var _current_coins: int = 0
var _anim_time: float = 0.0

var _badge_panel: PanelContainer
var _badge_label: Label
var _bounce_tween: Tween


func setup(p_district_id: String, p_title: String, p_req_level: int, p_cost: int, world_pos: Vector2) -> void:
	district_id = p_district_id
	stage_title = p_title
	req_level = maxi(1, p_req_level)
	unlock_cost = maxi(0, p_cost)
	position = world_pos
	_anim_time = randf() * TAU
	_can_unlock = false
	_ensure_badge()
	_update_badge_visuals()
	queue_redraw()


func refresh_affordability(mayor_level: int, coins: int) -> void:
	_mayor_level = maxi(1, mayor_level)
	_current_coins = maxi(0, coins)
	_can_unlock = (_mayor_level >= req_level) and (_current_coins >= unlock_cost)
	_ensure_badge()
	_update_badge_visuals()
	queue_redraw()


func is_affordable() -> bool:
	return _can_unlock


func get_badge_text() -> String:
	if _badge_label == null:
		return ""
	return _badge_label.text


func is_point_inside(world_pos: Vector2) -> bool:
	var hit_center: Vector2 = global_position + HIT_CENTER_OFFSET
	return world_pos.distance_to(hit_center) <= HIT_RADIUS_PX


func play_tap_bounce() -> void:
	if _bounce_tween != null and _bounce_tween.is_running():
		_bounce_tween.kill()
	scale = Vector2(1.16, 0.86)
	_bounce_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bounce_tween.tween_property(self, "scale", Vector2.ONE, 0.24)


func _process(delta: float) -> void:
	_anim_time += delta
	_position_badge()
	queue_redraw()


func _draw() -> void:
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 3.8)
	var outline: Color = StorybookUI.COL_INK

	# 1. Ground shadow & golden affordance glow ring
	draw_set_transform(Vector2(0.0, 2.0), 0.0, Vector2(1.45, 0.52))
	if _can_unlock:
		draw_circle(Vector2.ZERO, 34.0 + pulse * 6.0, Color("#F6C94C", 0.20 + pulse * 0.16))
		draw_arc(Vector2.ZERO, 33.0 + pulse * 6.0, 0.0, TAU, 32, Color("#F2B252", 0.62 + pulse * 0.32), 3.4, true)
		draw_arc(Vector2.ZERO, 24.0 + pulse * 3.0, 0.0, TAU, 28, Color("#FFE89A", 0.70 + pulse * 0.24), 2.0, true)
	draw_circle(Vector2.ZERO, 22.0, Color("#4A3525", 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. Small grass tufts & stones anchoring the wooden post
	draw_circle(Vector2(-11.0, 1.0), 5.0, Color("#88B874"))
	draw_circle(Vector2(12.0, 2.0), 4.5, Color("#7CAE69"))
	draw_circle(Vector2(-6.0, 3.0), 3.2, Color("#C4B299"))
	draw_circle(Vector2(7.0, 4.0), 2.8, Color("#B4A188"))

	# 3. Hand-drawn warm wooden vertical stake
	var post_poly := PackedVector2Array([
		Vector2(-6.0, 2.0),
		Vector2(-5.2, -56.0),
		Vector2(0.0, -61.0),
		Vector2(5.2, -56.0),
		Vector2(6.0, 2.0),
	])
	draw_colored_polygon(post_poly, Color("#B97E4C"))

	# Subtle sunlit wood highlight on left side & deeper shade on right side
	var post_hi := PackedVector2Array([
		Vector2(-5.4, 1.0),
		Vector2(-4.8, -55.0),
		Vector2(-1.0, -58.5),
		Vector2(-1.2, 1.0),
	])
	draw_colored_polygon(post_hi, Color("#D49C68", 0.65))

	var post_shade := PackedVector2Array([
		Vector2(1.5, 1.0),
		Vector2(1.8, -57.5),
		Vector2(4.8, -55.0),
		Vector2(5.5, 1.0),
	])
	draw_colored_polygon(post_shade, Color("#8F5A31", 0.55))
	draw_polyline(post_poly + PackedVector2Array([post_poly[0]]), outline, 2.3, true)

	# 4. Lower crossed secondary wooden plank (tilted gently to the left)
	var back_board := PackedVector2Array([
		Vector2(-28.0, -25.0),
		Vector2(-20.0, -32.0),
		Vector2(20.0, -28.0),
		Vector2(19.0, -18.0),
		Vector2(-21.0, -21.0),
	])
	draw_colored_polygon(back_board, Color("#CE9B66"))
	draw_polyline(back_board + PackedVector2Array([back_board[0]]), outline, 2.0, true)

	# 5. Main crossed arrow signboard (warm storybook wood plank pointing right-up)
	var board_fill: Color = Color("#F5CE7E") if _can_unlock else Color("#E4B980")
	var main_board := PackedVector2Array([
		Vector2(-26.0, -49.0),
		Vector2(22.0, -53.0),
		Vector2(32.0, -44.0),
		Vector2(22.0, -34.0),
		Vector2(-25.0, -35.0),
	])
	draw_colored_polygon(main_board, board_fill)

	# Top bevel highlight & wood grain line
	draw_line(Vector2(-22.0, -46.5), Vector2(20.0, -49.8), Color("#FFF3D4", 0.65), 1.8, true)
	draw_line(Vector2(-16.0, -41.0), Vector2(15.0, -42.5), Color("#A67444", 0.45), 1.4, true)
	draw_polyline(main_board + PackedVector2Array([main_board[0]]), outline, 2.3, true)

	# Iron nails attaching planks to post
	draw_circle(Vector2(-2.0, -44.0), 2.1, outline)
	draw_circle(Vector2(2.5, -39.5), 1.8, outline)
	draw_circle(Vector2(0.0, -25.0), 1.8, outline)

	# 6. Center emblem on signboard: sparkling gold star if affordable, small lock icon if locked
	if _can_unlock:
		var glow_r: float = 7.0 + pulse * 2.5
		draw_circle(Vector2(13.0, -43.0), glow_r, Color("#FFE27A", 0.45 + pulse * 0.30))
		draw_circle(Vector2(13.0, -43.0), 3.8, Color("#FFF9DE", 0.95))
		# Floating golden sparkles around signpost
		for i: int in range(3):
			var angle: float = _anim_time * 1.9 + float(i) * (TAU / 3.0)
			var sp_pos := Vector2(
				cos(angle) * 34.0,
				-44.0 + sin(angle * 1.5) * 14.0
			)
			var sp_alpha: float = 0.50 + 0.45 * sin(_anim_time * 4.8 + float(i) * 1.7)
			var sp_r: float = 2.6 + 1.0 * sin(_anim_time * 3.5 + float(i))
			draw_circle(sp_pos, sp_r, Color("#FFE17A", sp_alpha))
			draw_circle(sp_pos, sp_r * 0.45, Color("#FFFDF4", sp_alpha))
	else:
		# Subtle iron padlock emblem on the signboard
		draw_arc(Vector2(13.0, -45.5), 3.6, PI, TAU, 12, outline, 1.8, true)
		var lock_body := Rect2(Vector2(8.5, -45.0), Vector2(9.0, 7.5))
		draw_rect(lock_body, Color("#C9976B"), true)
		draw_rect(lock_body, outline, false, 1.6)


func _ensure_badge() -> void:
	if _badge_panel != null:
		return
	_badge_panel = PanelContainer.new()
	_badge_panel.name = "SignpostBadge"
	_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_panel.custom_minimum_size = Vector2(BADGE_MIN_WIDTH, 48.0)

	_badge_label = Label.new()
	_badge_label.name = "SignpostBadgeLabel"
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_label.add_theme_font_size_override("font_size", 15)
	_badge_panel.add_child(_badge_label)

	add_child(_badge_panel)


func _update_badge_visuals() -> void:
	if _badge_panel == null or _badge_label == null:
		return
	var display_name: String = stage_title if not stage_title.is_empty() else district_id
	var cost_str: String = "免费" if unlock_cost <= 0 else "%d 小鱼干" % unlock_cost

	if _can_unlock:
		_badge_panel.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFF3C4", 0.98), StorybookUI.COL_GOLD_DARK, 3, 15, 12.0, 6.0, 4)
		)
		_badge_label.add_theme_color_override("font_color", Color("#7A4908"))
		_badge_label.text = "✨ 点击解锁 %s\n%s" % [display_name, cost_str]
	else:
		_badge_panel.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFF8EC", 0.95), StorybookUI.COL_WOOD, 2, 15, 12.0, 6.0, 3)
		)
		_badge_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
		_badge_label.text = "🔒 Lv.%d %s\n%s" % [req_level, display_name, cost_str]

	_badge_panel.reset_size()
	_position_badge()


func _position_badge() -> void:
	if _badge_panel == null:
		return
	var bob_y: float = sin(_anim_time * 2.6) * 4.0
	var badge_w: float = maxf(BADGE_MIN_WIDTH, _badge_panel.size.x)
	_badge_panel.position = Vector2(-badge_w * 0.5, BADGE_BASE_Y + bob_y)
