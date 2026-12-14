extends Control

## 小镇新鲜事 · 独立绘本舞台表现控件
## 以零额外节点开销绘制三类事件的手绘风场景与约 1 秒轻反馈：
## - crate：海湾水波涟漪 + 漂浮杉木箱 + 开箱闪光 / 踏板木纹反馈
## - birthday：彩旗拉花 + 真实居民头像性格动效 + 烛光小蛋糕与彩带庆祝
## - letter：海港天空灯塔剪影 + 漂浮火漆信封 + 回信明信片 / 祈福签反馈

const COL_INK := Color("#4A3525")
const COL_INK_SOFT := Color("#6E533D")
const COL_WARM_SKY := Color("#FBF0D9")
const COL_SEA_DEEP := Color("#5F9DB8")
const COL_SEA_MID := Color("#7FB8CF")
const COL_SEA_LIGHT := Color("#B5DCE8")
const COL_SEA_FOAM := Color("#F5FBFC")
const COL_WOOD_DARK := Color("#8B5733")
const COL_WOOD_MID := Color("#B97A4B")
const COL_WOOD_LIGHT := Color("#DDA573")
const COL_ROPE := Color("#E5C897")
const COL_GOLD := Color("#F2B252")
const COL_CORAL := Color("#E06D49")
const COL_MINT := Color("#57A87D")
const COL_PAPER := Color("#FFFBF0")
const COL_PAPER_EDGE := Color("#DFC8A2")
const COL_WAX := Color("#C94C38")

var anim_time: float = 0.0

var _kind: String = "crate"
var _selected_option: String = ""
var _done: bool = false
var _choice: String = ""
var _celebrate_progress: float = 0.0
var _celebrate_choice: String = ""
var _trait_id: String = ""
var _compact: bool = false

var _portrait_rect: TextureRect
var _portrait_base_pos: Vector2 = Vector2.ZERO
var _portrait_base_size: Vector2 = Vector2(112.0, 112.0)

var _crate_bob_y: float = 0.0
var _crate_lid_open: float = 0.0
var _ripple_phase: float = 0.0
var _letter_sway: float = 0.0


func _init() -> void:
	name = "HappeningsStage"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	_ensure_portrait_node()
	_layout_portrait()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_portrait()
		queue_redraw()


func _ensure_portrait_node() -> void:
	if _portrait_rect != null and is_instance_valid(_portrait_rect):
		return
	_portrait_rect = TextureRect.new()
	_portrait_rect.name = "BirthdayPortrait"
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_rect.visible = false
	add_child(_portrait_rect)


func configure(state: Dictionary) -> void:
	_ensure_portrait_node()
	_kind = str(state.get("kind", "crate"))
	_selected_option = str(state.get("selected_option", ""))
	_done = bool(state.get("done", false))
	_choice = str(state.get("choice", ""))
	_celebrate_progress = clampf(float(state.get("celebrate_progress", 0.0)), 0.0, 1.0)
	_celebrate_choice = str(state.get("celebrate_choice", ""))
	_trait_id = str(state.get("trait_id", ""))
	_compact = bool(state.get("compact", false))

	var portrait_tex: Texture2D = state.get("portrait") as Texture2D
	_portrait_rect.texture = portrait_tex
	_portrait_rect.visible = (_kind == "birthday" and portrait_tex != null)
	_layout_portrait()
	_update_pose()
	queue_redraw()


func step_animation(delta: float, celebrate_progress: float = 0.0) -> void:
	if delta > 0.0:
		anim_time += delta
	_celebrate_progress = clampf(celebrate_progress, 0.0, 1.0)
	_update_pose()
	queue_redraw()


func get_visual_pose() -> Dictionary:
	return {
		"kind": _kind,
		"anim_time": anim_time,
		"crate_bob_y": _crate_bob_y,
		"crate_lid_open": _crate_lid_open,
		"ripple_phase": _ripple_phase,
		"letter_sway": _letter_sway,
		"celebrate_progress": _celebrate_progress,
		"portrait_visible": _portrait_rect != null and _portrait_rect.visible,
		"portrait_pos": _portrait_rect.position if _portrait_rect != null else Vector2.ZERO,
		"portrait_rot": _portrait_rect.rotation if _portrait_rect != null else 0.0,
		"portrait_scale": _portrait_rect.scale if _portrait_rect != null else Vector2.ONE,
	}


func _layout_portrait() -> void:
	if _portrait_rect == null or not is_instance_valid(_portrait_rect):
		return
	var h: float = maxf(120.0, size.y)
	var w: float = maxf(240.0, size.x)
	var side: float = clampf(h * (0.64 if _compact else 0.68), 86.0, 132.0)
	_portrait_base_size = Vector2(side, side)
	_portrait_base_pos = Vector2(w * 0.5 - side * 0.5 - side * 0.24, h * 0.54 - side * 0.5)
	_portrait_rect.size = _portrait_base_size
	_portrait_rect.pivot_offset = _portrait_base_size * 0.5


func _update_pose() -> void:
	var active_choice := _celebrate_choice if _celebrate_progress > 0.0 else (_choice if _done else _selected_option)
	_ripple_phase = fmod(anim_time * 0.65, 1.0)
	_crate_bob_y = sin(anim_time * 2.5) * 4.5
	if _kind == "crate":
		if _celebrate_progress > 0.0 and active_choice == "A":
			var ease_open: float = 1.0 - pow(1.0 - minf(1.0, _celebrate_progress * 1.6), 3.0)
			_crate_lid_open = ease_open
		elif _done and _choice == "A":
			_crate_lid_open = 0.85
		elif _selected_option == "A":
			_crate_lid_open = 0.24 + 0.06 * sin(anim_time * 5.0)
		else:
			_crate_lid_open = 0.0
	else:
		_crate_lid_open = 0.0

	_letter_sway = sin(anim_time * 2.2) * 0.055
	if _celebrate_progress > 0.0:
		_letter_sway += sin(_celebrate_progress * TAU * 2.0) * 0.06

	if _portrait_rect != null and _portrait_rect.visible:
		var y_off: float = 0.0
		var rot: float = 0.0
		var sc := Vector2.ONE
		if _celebrate_progress > 0.0:
			var bounce: float = absf(sin(_celebrate_progress * PI * 3.0))
			y_off = -bounce * 12.0
			rot = sin(_celebrate_progress * PI * 4.0) * 0.10
			sc = Vector2(1.0 + bounce * 0.08, 1.0 + bounce * 0.08)
		elif _selected_option != "":
			y_off = -absf(sin(anim_time * 4.5)) * 5.0
			rot = sin(anim_time * 3.5) * 0.06
			sc = Vector2(1.04, 1.04)
		else:
			match _trait_id:
				"trait_social":
					y_off = -absf(sin(anim_time * 4.2)) * 5.0
					rot = sin(anim_time * 4.2) * 0.055
				"trait_neat":
					y_off = sin(anim_time * 2.2) * 2.4
					rot = sin(anim_time * 1.8) * 0.035
				"trait_foodie":
					y_off = -absf(sin(anim_time * 3.6)) * 4.0
					sc = Vector2(1.0 + sin(anim_time * 3.6) * 0.03, 1.0 - sin(anim_time * 3.6) * 0.025)
				"trait_lucky":
					y_off = -absf(sin(anim_time * 3.2)) * 4.5
					rot = cos(anim_time * 3.2) * 0.065
				_:
					y_off = sin(anim_time * 1.8) * 3.2
					rot = sin(anim_time * 1.4) * 0.045
		_portrait_rect.position = _portrait_base_pos + Vector2(0.0, y_off)
		_portrait_rect.rotation = rot
		_portrait_rect.scale = sc


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 8.0 or h <= 8.0:
		return
	match _kind:
		"crate":
			_draw_crate_scene(w, h)
		"birthday":
			_draw_birthday_scene(w, h)
		"letter":
			_draw_letter_scene(w, h)
		_:
			_draw_crate_scene(w, h)


func _draw_crate_scene(w: float, h: float) -> void:
	# 柔和海天与水波背景
	draw_rect(Rect2(0.0, 0.0, w, h * 0.44), Color("#F8EFE0"))
	draw_rect(Rect2(0.0, h * 0.44, w, h * 0.56), COL_SEA_MID)
	draw_rect(Rect2(0.0, h * 0.44, w, h * 0.14), COL_SEA_LIGHT)

	# 远景暖阳微光
	var sun_c := Vector2(w * 0.80, h * 0.24)
	draw_circle(sun_c, minf(w, h) * 0.11, Color("#FCE09B", 0.72))
	draw_circle(sun_c, minf(w, h) * 0.068, Color("#FFF4CF", 0.92))

	# 岸边浅木码头边缘
	draw_rect(Rect2(0.0, h * 0.36, w * 0.26, h * 0.12), COL_WOOD_LIGHT)
	draw_line(Vector2(0.0, h * 0.36), Vector2(w * 0.26, h * 0.36), COL_INK, 2.5)
	draw_line(Vector2(w * 0.26, h * 0.36), Vector2(w * 0.26, h * 0.48), COL_INK, 2.5)

	# 动态海浪波纹
	for row in range(3):
		var y_base: float = h * (0.56 + float(row) * 0.15)
		var pts := PackedVector2Array()
		var segs := 18
		for s in range(segs + 1):
			var u: float = float(s) / float(segs)
			var x: float = u * w
			var wave: float = sin(u * TAU * 2.2 + anim_time * (1.8 + float(row) * 0.35) + float(row) * 1.4) * 3.5
			pts.append(Vector2(x, y_base + wave))
		draw_polyline(pts, Color(COL_SEA_FOAM, 0.42 - float(row) * 0.08), 2.4, true)

	var active_choice := _celebrate_choice if _celebrate_progress > 0.0 else (_choice if _done else _selected_option)
	var cx: float = w * 0.5
	var cy: float = h * 0.62 + _crate_bob_y

	# 围绕木箱的水波扩散涟漪（开启或修补时涟漪放大）
	for ring in range(2):
		var p: float = fmod(_ripple_phase + float(ring) * 0.5, 1.0)
		var boost: float = 1.35 if _celebrate_progress > 0.0 else 1.0
		var rx: float = (44.0 + p * 54.0) * boost
		var ry: float = (12.0 + p * 14.0) * boost
		var alpha: float = (1.0 - p) * (0.72 if _celebrate_progress > 0.0 else 0.48)
		_draw_ellipse_arc(Vector2(cx, cy + 28.0), rx, ry, Color(COL_SEA_FOAM, alpha), 2.4)

	if (_done and _choice == "B") or (_celebrate_progress > 0.25 and active_choice == "B"):
		# 分支 B：修成整洁结实的码头踏板
		var plank_w: float = minf(168.0, w * 0.42)
		var plank_h: float = 34.0
		var plank_rect := Rect2(cx - plank_w * 0.5, cy - 6.0, plank_w, plank_h)
		draw_rect(plank_rect, COL_WOOD_LIGHT)
		draw_rect(plank_rect, COL_INK, false, 3.0)
		for i in range(1, 4):
			var lx: float = plank_rect.position.x + plank_w * float(i) / 4.0
			draw_line(Vector2(lx, plank_rect.position.y + 3.0), Vector2(lx, plank_rect.end.y - 3.0), COL_WOOD_DARK, 2.0)
		# 踏板支柱与防滑钉
		draw_rect(Rect2(cx - plank_w * 0.36, plank_rect.end.y, 12.0, 22.0), COL_WOOD_DARK)
		draw_rect(Rect2(cx + plank_w * 0.36 - 12.0, plank_rect.end.y, 12.0, 22.0), COL_WOOD_DARK)
		for dx in [-0.38, -0.13, 0.13, 0.38]:
			draw_circle(Vector2(cx + plank_w * dx, cy + 11.0), 3.0, COL_INK)
		# 选中或完成时的温暖星芒
		_draw_sparkles(Vector2(cx, cy - 16.0), 5, 36.0, COL_GOLD, 1.0 if _celebrate_progress > 0.0 else 0.55)
	else:
		# 漂流杉木箱主体
		var bw: float = 96.0
		var bh: float = 64.0
		var box_rect := Rect2(cx - bw * 0.5, cy - bh * 0.42, bw, bh)
		draw_rect(box_rect, COL_WOOD_MID)
		draw_rect(Rect2(box_rect.position + Vector2(6.0, 8.0), box_rect.size - Vector2(12.0, 16.0)), COL_WOOD_LIGHT)
		draw_line(Vector2(box_rect.position.x + 6.0, cy + 4.0), Vector2(box_rect.end.x - 6.0, cy + 4.0), COL_WOOD_DARK, 2.5)
		draw_line(Vector2(box_rect.position.x + 6.0, cy + 20.0), Vector2(box_rect.end.x - 6.0, cy + 20.0), COL_WOOD_DARK, 2.5)
		# 绑箱麻绳
		draw_rect(Rect2(cx - 8.0, box_rect.position.y, 16.0, bh), COL_ROPE)
		draw_rect(box_rect, COL_INK, false, 3.0)

		# 开启箱盖光晕（选中 A 微微掀开，确认 A 欢快弹开）
		if _crate_lid_open > 0.02:
			var glow_r: float = 18.0 + _crate_lid_open * 34.0
			draw_circle(Vector2(cx, box_rect.position.y + 4.0), glow_r, Color("#FFE28A", 0.38 * _crate_lid_open))
			# 掀起的木盖
			var lift: float = _crate_lid_open * 24.0
			var tilt: float = _crate_lid_open * 12.0
			var lid_pts := PackedVector2Array([
				Vector2(box_rect.position.x - 4.0, box_rect.position.y - lift),
				Vector2(box_rect.end.x + 4.0, box_rect.position.y - lift - tilt),
				Vector2(box_rect.end.x + 4.0, box_rect.position.y - lift - tilt + 14.0),
				Vector2(box_rect.position.x - 4.0, box_rect.position.y - lift + 14.0),
			])
			draw_colored_polygon(lid_pts, COL_WOOD_DARK)
			lid_pts.append(lid_pts[0])
			draw_polyline(lid_pts, COL_INK, 2.8, true)
			# 弹出鲜鱼与南瓜象征光点
			var rise: float = _celebrate_progress * 26.0 if _celebrate_progress > 0.0 else 10.0 * _crate_lid_open
			draw_circle(Vector2(cx - 18.0, box_rect.position.y - 8.0 - rise), 9.0, Color("#73B9D7"))
			draw_circle(Vector2(cx + 18.0, box_rect.position.y - 6.0 - rise * 0.9), 9.0, Color("#EE9A49"))
			_draw_sparkles(Vector2(cx, box_rect.position.y - 18.0 - rise * 0.5), 6, 42.0, COL_GOLD, _crate_lid_open)
		else:
			var closed_lid := Rect2(box_rect.position.x - 4.0, box_rect.position.y - 10.0, bw + 8.0, 14.0)
			draw_rect(closed_lid, COL_WOOD_DARK)
			draw_rect(closed_lid, COL_INK, false, 2.8)
			if active_choice == "B":
				_draw_sparkles(Vector2(cx + 42.0, cy - 14.0), 4, 22.0, COL_GOLD, 0.8)


func _draw_birthday_scene(w: float, h: float) -> void:
	# 暖奶油派对背景与柔和聚光
	draw_rect(Rect2(0.0, 0.0, w, h), Color("#FFF5E2"))
	draw_circle(Vector2(w * 0.5, h * 0.58), minf(w, h) * 0.44, Color("#FCE7C1", 0.58))
	draw_rect(Rect2(0.0, h * 0.78, w, h * 0.22), Color("#F0D9B5"))
	draw_line(Vector2(0.0, h * 0.78), Vector2(w, h * 0.78), Color("#D2B184"), 2.0)

	# 顶部轻轻摇曳的生日彩旗
	var flag_colors: Array[Color] = [COL_CORAL, COL_GOLD, COL_MINT, Color("#73B9D7"), Color("#E690A5")]
	var sag: float = 12.0 + sin(anim_time * 2.0) * 2.0
	var rope_pts := PackedVector2Array()
	var flag_count := 7
	for i in range(flag_count + 1):
		var u: float = float(i) / float(flag_count)
		var x: float = lerpf(18.0, w - 18.0, u)
		var y: float = 14.0 + sin(u * PI) * sag
		rope_pts.append(Vector2(x, y))
	draw_polyline(rope_pts, COL_INK_SOFT, 2.2, true)
	for i in range(flag_count):
		var p0: Vector2 = rope_pts[i]
		var p1: Vector2 = rope_pts[i + 1]
		var mid: Vector2 = (p0 + p1) * 0.5
		var sway: float = sin(anim_time * 2.6 + float(i) * 0.7) * 3.0
		var tip := Vector2(mid.x + sway, mid.y + 22.0)
		draw_colored_polygon(PackedVector2Array([p0 + Vector2(4.0, 1.0), p1 - Vector2(4.0, -1.0), tip]), flag_colors[i % flag_colors.size()])

	# 寿星背景光环（头像由 BirthdayPortrait TextureRect 呈现）
	var avatar_center := _portrait_base_pos + _portrait_base_size * 0.5
	draw_circle(avatar_center, _portrait_base_size.x * 0.52, Color("#FFFBF2"))
	draw_arc(avatar_center, _portrait_base_size.x * 0.52, 0.0, TAU, 36, COL_GOLD, 3.2, true)

	# 右侧手绘小蛋糕与跳动烛光
	var cake_x: float = minf(w - 64.0, avatar_center.x + _portrait_base_size.x * 0.86)
	var cake_y: float = h * 0.64
	draw_rect(Rect2(cake_x - 32.0, cake_y, 64.0, 28.0), Color("#F6C78E"))
	draw_rect(Rect2(cake_x - 34.0, cake_y - 6.0, 68.0, 12.0), Color("#FFFDF7"))
	draw_rect(Rect2(cake_x - 32.0, cake_y, 64.0, 28.0), COL_INK, false, 2.6)
	# 蜡烛与摇曳火苗
	draw_rect(Rect2(cake_x - 4.0, cake_y - 26.0, 8.0, 20.0), COL_CORAL)
	var flame_sway: float = sin(anim_time * 9.0) * 2.2
	var flame_r: float = 6.5 + sin(anim_time * 12.0) * 1.1
	draw_circle(Vector2(cake_x + flame_sway, cake_y - 32.0), flame_r + 3.0, Color("#FFE28A", 0.45))
	draw_circle(Vector2(cake_x + flame_sway, cake_y - 32.0), flame_r, COL_GOLD)

	# 选中/庆祝礼花与温暖星点
	var active_choice := _celebrate_choice if _celebrate_progress > 0.0 else (_choice if _done else _selected_option)
	if _celebrate_progress > 0.0:
		var burst: float = sin(_celebrate_progress * PI)
		_draw_confetti(Vector2(w * 0.5, h * 0.48), 12, 34.0 + _celebrate_progress * 66.0, burst)
	elif active_choice != "":
		var tint := Color("#6FB5D6") if active_choice == "A" else COL_CORAL
		_draw_sparkles(Vector2(cake_x, cake_y - 36.0), 4, 24.0, tint, 0.85)


func _draw_letter_scene(w: float, h: float) -> void:
	# 温暖海港信笺背景 + 远方灯塔剪影
	draw_rect(Rect2(0.0, 0.0, w, h * 0.68), Color("#FAF0DC"))
	draw_rect(Rect2(0.0, h * 0.68, w, h * 0.32), Color("#8FC1D4"))
	# 远方小灯塔剪影（左侧）
	var lx: float = w * 0.16
	var ly: float = h * 0.68
	draw_colored_polygon(PackedVector2Array([
		Vector2(lx - 11.0, ly),
		Vector2(lx + 11.0, ly),
		Vector2(lx + 7.0, ly - 44.0),
		Vector2(lx - 7.0, ly - 44.0),
	]), Color("#E8D6BC"))
	draw_rect(Rect2(lx - 8.0, ly - 52.0, 16.0, 8.0), COL_CORAL)
	var beam_alpha: float = 0.20 + 0.12 * sin(anim_time * 2.4)
	draw_colored_polygon(PackedVector2Array([
		Vector2(lx + 6.0, ly - 48.0),
		Vector2(lx + 96.0, ly - 64.0),
		Vector2(lx + 96.0, ly - 32.0),
	]), Color("#FFE596", beam_alpha))

	# 远方海鸥笔画
	var gull_x: float = w * 0.78 + sin(anim_time * 1.4) * 8.0
	var gull_y: float = h * 0.24 + cos(anim_time * 1.8) * 3.0
	draw_polyline(PackedVector2Array([
		Vector2(gull_x - 14.0, gull_y + 2.0),
		Vector2(gull_x - 5.0, gull_y - 5.0),
		Vector2(gull_x, gull_y + 1.0),
		Vector2(gull_x + 5.0, gull_y - 5.0),
		Vector2(gull_x + 14.0, gull_y + 2.0),
	]), COL_INK_SOFT, 2.0, true)

	var active_choice := _celebrate_choice if _celebrate_progress > 0.0 else (_choice if _done else _selected_option)
	var cx: float = w * 0.5
	var cy: float = h * 0.52 + sin(anim_time * 2.3) * 4.0

	if (_done and _choice == "B") or (_celebrate_progress > 0.2 and active_choice == "B"):
		# 挂在祈福架上的温暖木牌与丝带
		draw_line(Vector2(cx - 72.0, h * 0.24), Vector2(cx + 72.0, h * 0.24), COL_WOOD_DARK, 5.0)
		var sway_x: float = sin(anim_time * 2.8) * 6.0
		draw_line(Vector2(cx, h * 0.24), Vector2(cx + sway_x, cy - 26.0), COL_CORAL, 2.4)
		var tag_rect := Rect2(cx - 28.0 + sway_x, cy - 26.0, 56.0, 68.0)
		draw_rect(tag_rect, Color("#F9E7C4"))
		draw_rect(tag_rect, COL_INK, false, 2.8)
		draw_circle(Vector2(cx + sway_x, cy - 14.0), 4.0, COL_CORAL)
		draw_line(Vector2(cx - 12.0 + sway_x, cy + 2.0), Vector2(cx + 12.0 + sway_x, cy + 2.0), COL_INK_SOFT, 2.4)
		draw_line(Vector2(cx - 10.0 + sway_x, cy + 14.0), Vector2(cx + 10.0 + sway_x, cy + 14.0), COL_INK_SOFT, 2.4)
		draw_line(Vector2(cx - 8.0 + sway_x, cy + 26.0), Vector2(cx + 8.0 + sway_x, cy + 26.0), COL_INK_SOFT, 2.4)
		_draw_sparkles(Vector2(cx + sway_x, cy + 4.0), 5, 44.0, COL_MINT, 1.0 if _celebrate_progress > 0.0 else 0.55)
	else:
		# 手绘火漆信封（选项 A 确认时明信片轻盈飞出）
		var fly_y: float = 0.0
		if _celebrate_progress > 0.0 and active_choice == "A":
			fly_y = -sin(_celebrate_progress * PI) * 20.0
		var ew: float = 122.0
		var eh: float = 76.0
		var env_rect := Rect2(cx - ew * 0.5, cy - eh * 0.5 + fly_y, ew, eh)
		draw_rect(env_rect, COL_PAPER)
		draw_rect(env_rect, COL_INK, false, 3.0)
		# 信封折线与火漆印
		var flap_y: float = env_rect.position.y + eh * 0.52
		if active_choice == "A" or _done:
			# 掀开封口露出明信片一角
			var card_rect := Rect2(env_rect.position.x + 12.0, env_rect.position.y - 18.0, ew - 24.0, 32.0)
			draw_rect(card_rect, Color("#FFF4D4"))
			draw_rect(card_rect, COL_INK, false, 2.2)
			draw_rect(Rect2(card_rect.end.x - 18.0, card_rect.position.y + 5.0, 12.0, 14.0), COL_CORAL)
		draw_polyline(PackedVector2Array([
			env_rect.position,
			Vector2(cx, flap_y),
			Vector2(env_rect.end.x, env_rect.position.y),
		]), COL_INK_SOFT, 2.4, true)
		draw_circle(Vector2(cx, flap_y), 11.0, COL_WAX)
		draw_circle(Vector2(cx, flap_y), 6.0, Color("#F2A689", 0.55))
		if _celebrate_progress > 0.0:
			_draw_sparkles(Vector2(cx, cy - 10.0 + fly_y), 6, 48.0, COL_GOLD, 1.0)


func _draw_ellipse_arc(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	var steps := 24
	for i in range(steps + 1):
		var a: float = (float(i) / float(steps)) * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, width, true)


func _draw_sparkles(center: Vector2, count: int, radius: float, col: Color, alpha: float) -> void:
	var a_clamped := clampf(alpha, 0.0, 1.0)
	if a_clamped <= 0.02:
		return
	for i in range(count):
		var ang: float = anim_time * 1.6 + float(i) * (TAU / float(maxi(1, count)))
		var dist: float = radius * (0.72 + 0.28 * sin(anim_time * 4.0 + float(i)))
		var p: Vector2 = center + Vector2(cos(ang) * dist, sin(ang) * dist * 0.65)
		var r: float = 4.5 + 2.0 * sin(anim_time * 5.0 + float(i) * 1.3)
		var c := Color(col, a_clamped)
		draw_line(p - Vector2(r, 0.0), p + Vector2(r, 0.0), c, 2.2)
		draw_line(p - Vector2(0.0, r), p + Vector2(0.0, r), c, 2.2)


func _draw_confetti(center: Vector2, count: int, radius: float, alpha: float) -> void:
	var a_clamped := clampf(alpha, 0.0, 1.0)
	if a_clamped <= 0.02:
		return
	var palette: Array[Color] = [COL_CORAL, COL_GOLD, COL_MINT, Color("#6FB5D6"), Color("#E690A5")]
	for i in range(count):
		var ang: float = float(i) * (TAU / float(maxi(1, count))) + 0.3
		var p: Vector2 = center + Vector2(cos(ang) * radius, sin(ang) * radius * 0.72 - 8.0)
		draw_circle(p, 4.8, Color(palette[i % palette.size()], a_clamped))
