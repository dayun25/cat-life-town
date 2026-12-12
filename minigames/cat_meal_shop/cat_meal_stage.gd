extends Control

## 鲜食猫饭馆可视化舞台：正式绘本顾客小猫演出、木质切菜砧板 + 手绘食材、陶瓷猫耳碗层叠呈现

signal meat_chopped(meat_id: String)

var customer_species: SpeciesData
var customer_is_vip: bool = false
var is_festival: bool = false
var reaction_state: String = "waiting" # "waiting" | "sniff" | "happy" | "catnip" | "confused" | "bury"
var reaction_time: float = 0.0

var board_meat: String = "" # "" | "salmon" | "chicken" | "duck"
var chop_count: int = 0
var chops_required: int = 2
var _last_slash_time: float = -1.0
var _slash_points: PackedVector2Array = PackedVector2Array()
var _slash_fade: float = 0.0
var _is_swiping: bool = false
var _active_touch_idx: int = -1
var _app_paused: bool = false
var _window_unfocused: bool = false

var bowl_items: Array[String] = [] # e.g. ["salmon", "egg_yolk", "cat_strip", "catnip"]
var squeeze_progress: float = 0.0 # 0..1 长按挤猫条实时视觉

var _anim_t: float = 0.0
var _tex_cache: Dictionary = {}
const OUTLINE := Color("#4A3525")


func _get_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		_tex_cache[path] = t
		return t
	_tex_cache[path] = null
	return null


func _get_species_tex(sp_id: String) -> Texture2D:
	var key := "species:" + sp_id
	if _tex_cache.has(key):
		return _tex_cache[key] as Texture2D
	var t := MiniGameHelper.load_species_texture(sp_id)
	_tex_cache[key] = t
	return t


func _is_suspended() -> bool:
	return _app_paused or _window_unfocused


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			_is_swiping = false
			_active_touch_idx = -1
			_slash_points = PackedVector2Array()
			_slash_fade = 0.0
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_unfocused = true
			_is_swiping = false
			_active_touch_idx = -1
			_slash_points = PackedVector2Array()
			_slash_fade = 0.0
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_unfocused = false


func set_customer(species: SpeciesData, is_vip: bool = false) -> void:
	customer_species = species
	customer_is_vip = is_vip
	reaction_state = "waiting"
	reaction_time = 0.0
	queue_redraw()


func chop_once_from_keyboard() -> void:
	if board_meat == "" or reaction_state != "waiting":
		return
	var br := _get_board_rect()
	_slash_points = PackedVector2Array([
		br.get_center() + Vector2(-42.0, -34.0),
		br.get_center() + Vector2(42.0, 34.0),
	])
	_slash_fade = 1.0
	_register_chop()


func play_reaction(state: String) -> void:
	reaction_state = state
	reaction_time = 0.0
	queue_redraw()


func put_meat_on_board(meat_id: String) -> void:
	board_meat = meat_id
	chop_count = 0
	_is_swiping = false
	_active_touch_idx = -1
	queue_redraw()


func set_bowl_items(items: Array[String]) -> void:
	bowl_items = items.duplicate()
	queue_redraw()


func clear_stage() -> void:
	board_meat = ""
	chop_count = 0
	_is_swiping = false
	_active_touch_idx = -1
	bowl_items.clear()
	squeeze_progress = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if _is_suspended():
		return
	_anim_t += delta
	if reaction_state != "waiting":
		reaction_time += delta
	if _slash_fade > 0.0:
		_slash_fade = maxf(0.0, _slash_fade - delta * 2.8)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _is_suspended() or MiniGameHelper.is_emulated_mouse(event):
		return
	if board_meat == "" or reaction_state != "waiting":
		return
	var board_rect := _get_board_rect().grow(18.0)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and board_rect.has_point(mb.position):
				_is_swiping = true
				_slash_points = PackedVector2Array([mb.position])
				_slash_fade = 1.0
			else:
				_is_swiping = false
	elif event is InputEventMouseMotion and _is_swiping:
		var mm := event as InputEventMouseMotion
		if board_rect.has_point(mm.position):
			_slash_points.append(mm.position)
			if _slash_points.size() > 14:
				_slash_points.remove_at(0)
			_slash_fade = 1.0
			if mm.relative.length() > 8.0 and (_anim_t - _last_slash_time) > 0.16:
				_register_chop()
	elif event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if (_active_touch_idx == -1 or _active_touch_idx == t.index) and board_rect.has_point(t.position):
				_active_touch_idx = t.index
				_is_swiping = true
				_slash_points = PackedVector2Array([t.position])
				_slash_fade = 1.0
		elif t.index == _active_touch_idx:
			_active_touch_idx = -1
			_is_swiping = false
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _is_swiping and d.index == _active_touch_idx and board_rect.has_point(d.position):
			_slash_points.append(d.position)
			if _slash_points.size() > 14:
				_slash_points.remove_at(0)
			_slash_fade = 1.0
			if d.relative.length() > 8.0 and (_anim_t - _last_slash_time) > 0.16:
				_register_chop()


func _register_chop() -> void:
	_last_slash_time = _anim_t
	chop_count += 1
	MiniGameHelper.play_sfx_safe("chop_meat", -1.5, 0.09)
	AudioManager.vibrate(15)
	if chop_count >= chops_required:
		var finished_meat := board_meat
		board_meat = ""
		chop_count = 0
		_is_swiping = false
		_active_touch_idx = -1
		meat_chopped.emit(finished_meat)


func _stage_scale() -> float:
	return clampf(minf(size.x / 720.0, size.y / 620.0), 0.56, 1.15)


func _get_board_rect() -> Rect2:
	var pad := clampf(size.x * 0.035, 14.0, 28.0)
	return Rect2(Vector2(pad, size.y * 0.45), Vector2(size.x * 0.43, size.y * 0.40))


func _get_bowl_center() -> Vector2:
	return Vector2(size.x * 0.74, size.y * 0.65)


func _draw() -> void:
	# 背景暖色墙面与木台面
	draw_rect(Rect2(Vector2.ZERO, size), Color("#FFF6E5"), true)
	# 柔和竖条壁纸纹理
	for wx in range(0, int(size.x), 56):
		draw_rect(Rect2(Vector2(wx, 0), Vector2(28, size.y * 0.40)), Color("#FCEFD8", 0.55), true)

	var counter_y := size.y * 0.42
	draw_rect(Rect2(Vector2(0, counter_y), Vector2(size.x, size.y - counter_y)), Color("#EBD2AF"), true)
	draw_rect(Rect2(Vector2(0, counter_y), Vector2(size.x, 12)), Color("#D8B488"), true)
	draw_line(Vector2(0, counter_y), Vector2(size.x, counter_y), OUTLINE, 3.0)

	# 1. 上半区：正式绘本顾客小猫（含 VIP 金冠）
	_draw_customer_cat(Vector2(size.x * 0.165, counter_y - 4.0))

	# 2. 左下区：木质切菜砧板
	_draw_cutting_board(_get_board_rect())

	# 3. 右下区：陶瓷猫耳碗 + 层叠食材
	_draw_cat_bowl(_get_bowl_center())

	# 4. 滑动切肉刀光轨迹
	if _slash_fade > 0.0 and _slash_points.size() >= 2:
		draw_polyline(_slash_points, Color(1.0, 0.96, 0.75, _slash_fade), 6.0, true)


func _draw_customer_cat(base_pos: Vector2) -> void:
	var offset := Vector2.ZERO
	var rot: float = 0.0
	var sx: float = 1.0
	var sy: float = 1.0

	match reaction_state:
		"waiting":
			offset.y = sin(_anim_t * 2.5) * 4.0
			sy = 1.0 + sin(_anim_t * 2.5) * 0.025
		"sniff":
			offset.y = 16.0
			rot = 0.12
		"happy":
			offset.y = -absf(sin(reaction_time * 12.0)) * 18.0
			sy = 1.0 + sin(reaction_time * 24.0) * 0.06
		"catnip":
			rot = PI + sin(reaction_time * 16.0) * 0.18 # 翻肚皮打滚！
			offset.y = -32.0 + sin(reaction_time * 14.0) * 8.0
		"confused":
			rot = sin(reaction_time * 10.0) * 0.16 # 歪头疑惑（加了奇怪多余配料）
			offset.y = -4.0
		"bury":
			offset.x = -24.0 # 嫌弃后退
			rot = -0.10

	var sp_id := customer_species.species_id if customer_species else "cat_ragdoll"
	var cat_tex := _get_species_tex(sp_id)
	var sc := _stage_scale()

	if cat_tex != null:
		var draw_size := Vector2(188.0, 188.0) * sc
		var pivot := base_pos + Vector2(0, -draw_size.y * 0.42) + offset
		draw_set_transform(pivot, rot, Vector2(sx, sy))
		var dest := Rect2(-draw_size * 0.5, draw_size)
		draw_texture_rect(cat_tex, dest, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if customer_is_vip:
			var cr := pivot + Vector2(0.0, -draw_size.y * 0.46)
			draw_colored_polygon(PackedVector2Array([
				cr + Vector2(-18, 8), cr + Vector2(-14, -10), cr + Vector2(-5, 0),
				cr + Vector2(0, -14), cr + Vector2(5, 0), cr + Vector2(14, -10), cr + Vector2(18, 8)
			]), Color("#FFD147"))
			draw_polyline(PackedVector2Array([
				cr + Vector2(-18, 8), cr + Vector2(-14, -10), cr + Vector2(-5, 0),
				cr + Vector2(0, -14), cr + Vector2(5, 0), cr + Vector2(14, -10), cr + Vector2(18, 8), cr + Vector2(-18, 8)
			]), OUTLINE, 2.5, true)
	else:
		# 缺省几何兜底
		var primary := customer_species.primary_color if customer_species else Color("#F5EFE6")
		draw_set_transform(base_pos + offset, rot, Vector2(sx, sy))
		draw_circle(Vector2(0, -64.0 * sc), 40.0 * sc, primary)
		draw_arc(Vector2(0, -64.0 * sc), 40.0 * sc, 0.0, TAU, 32, OUTLINE, 3.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if reaction_state == "confused":
		var q_font: Font = MiniGameHelper.get_stage_font(self)
		draw_string(q_font, base_pos + Vector2(36.0 * sc, -135.0 * sc), "？", HORIZONTAL_ALIGNMENT_LEFT, 40.0, 32, Color("#C26A18"))

	# 情绪粒子与演出贴纸
	if reaction_state == "bury":
		var scratch_x := sin(reaction_time * 24.0) * 20.0 * sc
		var paw_pos := base_pos + Vector2(68.0 * sc + scratch_x, -16.0 * sc)
		var primary := customer_species.primary_color if customer_species else Color("#F5EFE6")
		draw_circle(paw_pos, 15.0 * sc, primary)
		draw_arc(paw_pos, 15.0 * sc, 0.0, TAU, 16, OUTLINE, 2.5, true)
		# 嫌弃井字/生气质感标记
		var ang_p := base_pos + Vector2(64.0 * sc, -152.0 * sc)
		draw_line(ang_p + Vector2(-10, -4), ang_p + Vector2(10, -4), Color("#D94E28"), 3.5)
		draw_line(ang_p + Vector2(-10, 4), ang_p + Vector2(10, 4), Color("#D94E28"), 3.5)
		draw_line(ang_p + Vector2(-4, -10), ang_p + Vector2(-4, 10), Color("#D94E28"), 3.5)
		draw_line(ang_p + Vector2(4, -10), ang_p + Vector2(4, 10), Color("#D94E28"), 3.5)
	elif reaction_state == "happy" or reaction_state == "catnip":
		for i in range(4):
			var hy := -135.0 - fmod(reaction_time * 62.0 + i * 24.0, 86.0)
			var hx := -48.0 + i * 32.0
			var hp := base_pos + Vector2(hx, hy)
			draw_circle(hp + Vector2(-5, 0), 6.5, Color("#F47C98", 0.9))
			draw_circle(hp + Vector2(5, 0), 6.5, Color("#F47C98", 0.9))
			draw_colored_polygon(PackedVector2Array([hp + Vector2(-11, 2), hp + Vector2(11, 2), hp + Vector2(0, 14)]), Color("#F47C98", 0.9))


func _draw_cutting_board(rect: Rect2) -> void:
	# 圆润暖木砧板 + 阴影
	draw_rect(Rect2(rect.position + Vector2(4, 7), rect.size), Color("#4A3525", 0.16), true)
	draw_rect(rect, Color("#D9AC7E"), true)
	draw_rect(Rect2(rect.position + Vector2(8, 8), rect.size - Vector2(16, 16)), Color("#E3BC92"), true)
	draw_rect(rect, OUTLINE, false, 3.2)
	# 木纹线
	draw_line(rect.position + Vector2(18, 28), rect.position + Vector2(rect.size.x - 18, 28), Color("#B88557", 0.45), 2.0)
	draw_line(rect.position + Vector2(18, rect.size.y - 26), rect.position + Vector2(rect.size.x - 18, rect.size.y - 26), Color("#B88557", 0.45), 2.0)

	if board_meat != "":
		var mc := rect.get_center()
		var meat_tex := _get_tex("res://assets/textures/food/food_%s.png" % board_meat)
		var m_sz: float = clampf(minf(rect.size.x * 0.62, rect.size.y * 0.78), 86.0, 168.0)
		if meat_tex != null:
			var sz := Vector2(m_sz, m_sz)
			if chop_count >= 1:
				draw_texture_rect(meat_tex, Rect2(mc - sz * 0.5 + Vector2(-8, 0), sz), false)
				draw_line(mc + Vector2(0, -m_sz * 0.34), mc + Vector2(0, m_sz * 0.34), Color("#FFF8EC"), 5.5)
			else:
				draw_texture_rect(meat_tex, Rect2(mc - sz * 0.5, sz), false)
		else:
			var col := _meat_color(board_meat)
			var r := Rect2(mc - Vector2(56, 30), Vector2(112, 60))
			draw_rect(r, col, true)
			draw_rect(r, OUTLINE, false, 3.0)
			if chop_count >= 1:
				draw_line(mc + Vector2(0, -34), mc + Vector2(0, 34), Color("#FFF8EC"), 5.0)


func _draw_cat_bowl(center: Vector2) -> void:
	var sc := _stage_scale()
	# 脚底椭圆阴影
	draw_set_transform(center + Vector2(0, 48.0 * sc), 0.0, Vector2(1.0, 0.34))
	draw_circle(Vector2.ZERO, 96.0 * sc, Color("#4A3525", 0.16))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var bowl_tex := _get_tex("res://assets/textures/props/prop_cat_bowl.png")
	if bowl_tex != null:
		var b_sz := Vector2(224.0, 224.0) * sc
		draw_texture_rect(bowl_tex, Rect2(center - b_sz * 0.5 + Vector2(0, 4), b_sz), false)
	else:
		draw_circle(center + Vector2(0, 12.0 * sc), 76.0 * sc, Color("#F4B6C2"))
		draw_arc(center + Vector2(0, 12.0 * sc), 76.0 * sc, 0.0, TAU, 36, OUTLINE, 3.0, true)
		draw_circle(center, 66.0 * sc, Color("#FFFBF4"))
		draw_arc(center, 66.0 * sc, 0.0, TAU, 36, OUTLINE, 2.5, true)

	# 层叠渲染碗里已放食材（在碗口奶油区域内整齐呈现）
	var food_center := center + Vector2(0, -14.0 * sc)
	for idx in range(bowl_items.size()):
		var item: String = bowl_items[idx]
		var ang := float(idx) * 1.35
		var pos := food_center + Vector2(cos(ang) * 28.0 * sc, sin(ang) * 16.0 * sc) if idx > 0 else food_center
		match item:
			"salmon", "chicken", "duck", "pumpkin":
				var ftex := _get_tex("res://assets/textures/food/food_%s.png" % item)
				if ftex != null:
					var fsz := Vector2(72, 72) * sc
					draw_texture_rect(ftex, Rect2(pos - fsz * 0.5, fsz), false)
				else:
					draw_circle(pos, 18.0 * sc, _meat_color(item))
					draw_arc(pos, 18.0 * sc, 0.0, TAU, 16, OUTLINE, 2.0, true)
			"egg_yolk":
				draw_circle(pos, 17.0 * sc, Color("#FFD24C"))
				draw_circle(pos + Vector2(-5, -5) * sc, 5.0 * sc, Color("#FFF6CC", 0.85))
				draw_arc(pos, 17.0 * sc, 0.0, TAU, 18, OUTLINE, 2.2, true)
			"carrot":
				draw_rect(Rect2(pos - Vector2(13, 13) * sc, Vector2(26, 26) * sc), Color("#EB6E34"), true)
				draw_rect(Rect2(pos - Vector2(13, 13) * sc, Vector2(26, 26) * sc), OUTLINE, false, 2.2)
			"cat_strip":
				var spiral := PackedVector2Array()
				for s in range(28):
					var t := float(s) / 27.0
					var a := t * TAU * 2.2
					var rad := t * 38.0 * sc
					spiral.append(food_center + Vector2(cos(a) * rad, sin(a) * rad * 0.65))
				draw_polyline(spiral, Color("#E7A87C"), 7.5 * sc, true)
			"freeze_dried":
				for d in range(6):
					var dp := food_center + Vector2((-34 + d * 13) * sc, (-12 + (d % 3) * 11) * sc)
					draw_rect(Rect2(dp, Vector2(9, 9) * sc), Color("#F5E2C8"), true)
					draw_rect(Rect2(dp, Vector2(9, 9) * sc), OUTLINE, false, 1.4)
			"catnip":
				for n in range(5):
					var np := food_center + Vector2((-28 + n * 14) * sc, (6 - (n % 2) * 16) * sc)
					draw_circle(np, 6.5 * sc, Color("#66B366"))
					draw_arc(np, 6.5 * sc, 0.0, TAU, 12, OUTLINE, 1.4, true)

	# 长按挤猫条实时反馈弧
	if squeeze_progress > 0.0:
		draw_arc(center, 102.0 * sc, -PI * 0.5, -PI * 0.5 + TAU * squeeze_progress, 28, Color("#E7A87C"), 7.0, true)


func _meat_color(meat_id: String) -> Color:
	match meat_id:
		"salmon": return Color("#F58A6E")
		"chicken": return Color("#F7E5C8")
		"duck": return Color("#C97A68")
		_: return Color("#F2A640")
