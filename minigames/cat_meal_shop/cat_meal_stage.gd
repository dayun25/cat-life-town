extends Control

## 鲜食猫饭馆可视化舞台：绘制顾客小猫演出、左侧可滑动切菜砧板、中央层叠猫碗

signal meat_chopped(meat_id: String)

var customer_species: SpeciesData
var reaction_state: String = "waiting" # "waiting" | "sniff" | "happy" | "catnip" | "bury"
var reaction_time: float = 0.0

var board_meat: String = "" # "" | "salmon" | "chicken" | "duck"
var chop_count: int = 0
const CHOPS_REQUIRED: int = 2
var _last_slash_time: float = -1.0
var _slash_points: PackedVector2Array = PackedVector2Array()
var _slash_fade: float = 0.0
var _is_swiping: bool = false

var bowl_items: Array[String] = [] # e.g. ["salmon", "egg_yolk", "cat_strip", "catnip"]
var squeeze_progress: float = 0.0 # 0..1 长按挤猫条实时视觉

var _anim_t: float = 0.0
const OUTLINE := Color("#4A3525")


func set_customer(species: SpeciesData) -> void:
	customer_species = species
	reaction_state = "waiting"
	reaction_time = 0.0
	queue_redraw()


func play_reaction(state: String) -> void:
	reaction_state = state
	reaction_time = 0.0
	queue_redraw()


func put_meat_on_board(meat_id: String) -> void:
	board_meat = meat_id
	chop_count = 0
	queue_redraw()


func set_bowl_items(items: Array[String]) -> void:
	bowl_items = items.duplicate()
	queue_redraw()


func clear_stage() -> void:
	board_meat = ""
	chop_count = 0
	bowl_items.clear()
	squeeze_progress = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_anim_t += delta
	if reaction_state != "waiting":
		reaction_time += delta
	if _slash_fade > 0.0:
		_slash_fade = maxf(0.0, _slash_fade - delta * 2.8)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if board_meat == "" or reaction_state != "waiting":
		return
	var board_rect := _get_board_rect()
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
			if mm.relative.length() > 10.0 and (_anim_t - _last_slash_time) > 0.16:
				_register_chop()
	elif event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and board_rect.has_point(t.position):
			_is_swiping = true
			_slash_points = PackedVector2Array([t.position])
			_slash_fade = 1.0
		elif not t.pressed:
			_is_swiping = false
	elif event is InputEventScreenDrag and _is_swiping:
		var d := event as InputEventScreenDrag
		if board_rect.has_point(d.position):
			_slash_points.append(d.position)
			if _slash_points.size() > 14:
				_slash_points.remove_at(0)
			_slash_fade = 1.0
			if d.relative.length() > 10.0 and (_anim_t - _last_slash_time) > 0.16:
				_register_chop()


func _register_chop() -> void:
	_last_slash_time = _anim_t
	chop_count += 1
	Input.vibrate_handheld(15)
	if chop_count >= CHOPS_REQUIRED:
		var finished_meat := board_meat
		board_meat = ""
		chop_count = 0
		_is_swiping = false
		meat_chopped.emit(finished_meat)


func _get_board_rect() -> Rect2:
	return Rect2(Vector2(36, size.y * 0.44), Vector2(size.x * 0.40, size.y * 0.48))


func _get_bowl_center() -> Vector2:
	return Vector2(size.x * 0.72, size.y * 0.69)


func _draw() -> void:
	# 背景暖色台面
	draw_rect(Rect2(Vector2.ZERO, size), Color("#FFF6E5"), true)
	var counter_y := size.y * 0.40
	draw_rect(Rect2(Vector2(0, counter_y), Vector2(size.x, size.y - counter_y)), Color("#EED7B7"), true)
	draw_line(Vector2(0, counter_y), Vector2(size.x, counter_y), OUTLINE, 3.0)

	# 1. 上半区：顾客小猫
	_draw_customer_cat(Vector2(size.x * 0.22, counter_y - 12.0))

	# 2. 左下区：木质切菜砧板
	_draw_cutting_board(_get_board_rect())

	# 3. 右下区：陶瓷猫耳碗 + 层叠食材
	_draw_cat_bowl(_get_bowl_center())

	# 4. 滑动切肉刀光轨迹
	if _slash_fade > 0.0 and _slash_points.size() >= 2:
		draw_polyline(_slash_points, Color(1.0, 0.96, 0.75, _slash_fade), 6.0, true)


func _draw_customer_cat(base_pos: Vector2) -> void:
	var primary := customer_species.primary_color if customer_species else Color("#F5EFE6")
	var secondary := customer_species.secondary_color if customer_species else Color("#8C7362")
	var offset := Vector2.ZERO
	var rot: float = 0.0

	match reaction_state:
		"waiting":
			offset.y = sin(_anim_t * 2.5) * 4.0
		"sniff":
			offset.y = 14.0
		"happy":
			offset.y = -absf(sin(reaction_time * 12.0)) * 12.0
		"catnip":
			rot = PI # 翻肚皮打滚！
			offset.y = -18.0 + sin(reaction_time * 14.0) * 6.0
		"bury":
			offset.x = -24.0 # 嫌弃后退

	draw_set_transform(base_pos + offset, rot, Vector2.ONE)
	# 身体露半截在窗口
	draw_circle(Vector2(0, -18), 44.0, primary)
	draw_circle(Vector2(0, -14), 24.0, secondary)
	draw_arc(Vector2(0, -18), 44.0, 0.0, TAU, 32, OUTLINE, 3.0, true)

	# 头部与双耳
	var hp := Vector2(0, -68)
	var el := PackedVector2Array([hp + Vector2(-36, -12), hp + Vector2(-32, -56), hp + Vector2(-6, -26)])
	var er := PackedVector2Array([hp + Vector2(36, -12), hp + Vector2(32, -56), hp + Vector2(6, -26)])
	draw_colored_polygon(el, primary)
	draw_colored_polygon(er, primary)
	draw_polyline(el + PackedVector2Array([el[0]]), OUTLINE, 3.0, true)
	draw_polyline(er + PackedVector2Array([er[0]]), OUTLINE, 3.0, true)

	draw_circle(hp, 40.0, primary)
	draw_arc(hp, 40.0, 0.0, TAU, 32, OUTLINE, 3.0, true)

	# 表情切换
	if reaction_state == "happy" or reaction_state == "catnip":
		# 开心弯弯眼 / 星星眼
		draw_arc(hp + Vector2(-14, -4), 8.0, PI, TAU, 12, OUTLINE, 3.0, true)
		draw_arc(hp + Vector2(14, -4), 8.0, PI, TAU, 12, OUTLINE, 3.0, true)
		draw_circle(hp + Vector2(-24, 6), 5.0, Color("#F497A9", 0.7))
		draw_circle(hp + Vector2(24, 6), 5.0, Color("#F497A9", 0.7))
	elif reaction_state == "bury":
		# 嫌弃 >< 眼
		draw_line(hp + Vector2(-20, -10), hp + Vector2(-8, -2), OUTLINE, 3.0)
		draw_line(hp + Vector2(-20, 4), hp + Vector2(-8, -2), OUTLINE, 3.0)
		draw_line(hp + Vector2(20, -10), hp + Vector2(8, -2), OUTLINE, 3.0)
		draw_line(hp + Vector2(20, 4), hp + Vector2(8, -2), OUTLINE, 3.0)
	else:
		draw_circle(hp + Vector2(-14, -4), 4.5, OUTLINE)
		draw_circle(hp + Vector2(14, -4), 4.5, OUTLINE)

	draw_circle(hp + Vector2(0, 5), 3.5, Color("#E88C8C"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 埋屎小爪子动画 / 开心爱心浮起
	if reaction_state == "bury":
		var scratch_x := sin(reaction_time * 24.0) * 18.0
		var paw_pos := base_pos + Vector2(46.0 + scratch_x, -6.0)
		draw_circle(paw_pos, 14.0, primary)
		draw_arc(paw_pos, 14.0, 0.0, TAU, 16, OUTLINE, 2.5, true)
	elif reaction_state == "happy" or reaction_state == "catnip":
		for i in range(3):
			var hy := -95.0 - fmod(reaction_time * 55.0 + i * 24.0, 75.0)
			var hx := -30.0 + i * 30.0
			draw_circle(base_pos + Vector2(hx, hy), 7.0, Color("#F47C98", 0.85))


func _draw_cutting_board(rect: Rect2) -> void:
	draw_rect(rect, Color("#D6A77A"), true)
	draw_rect(rect, OUTLINE, false, 3.0)
	# 木纹线
	draw_line(rect.position + Vector2(16, 26), rect.position + Vector2(rect.size.x - 16, 26), Color("#B88557", 0.5), 2.0)
	draw_line(rect.position + Vector2(16, rect.size.y - 24), rect.position + Vector2(rect.size.x - 16, rect.size.y - 24), Color("#B88557", 0.5), 2.0)

	if board_meat != "":
		var mc := rect.get_center()
		var col := _meat_color(board_meat)
		# 绘制生肉块（切 1 刀后裂开缝隙）
		var r := Rect2(mc - Vector2(64, 34), Vector2(128, 68))
		draw_rect(r, col, true)
		draw_rect(r, OUTLINE, false, 3.0)
		if board_meat == "salmon":
			for k in range(3):
				draw_line(r.position + Vector2(22 + k * 34, 6), r.position + Vector2(12 + k * 34, 62), Color("#FFF5EC", 0.8), 4.0)
		if chop_count >= 1:
			draw_line(mc + Vector2(0, -36), mc + Vector2(0, 36), Color("#FFF8EC"), 5.0)


func _draw_cat_bowl(center: Vector2) -> void:
	# 脚底椭圆阴影
	draw_set_transform(center + Vector2(0, 44), 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, 96.0, Color("#4A3525", 0.16))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 陶瓷碗身与碗口
	draw_circle(center + Vector2(0, 14), 84.0, Color("#F4B6C2"))
	draw_arc(center + Vector2(0, 14), 84.0, 0.0, TAU, 36, OUTLINE, 3.0, true)
	draw_circle(center, 74.0, Color("#FFFBF4"))
	draw_arc(center, 74.0, 0.0, TAU, 36, OUTLINE, 2.5, true)

	# 层叠渲染碗里已放食材
	for idx in range(bowl_items.size()):
		var item: String = bowl_items[idx]
		var ang := float(idx) * 1.15
		var pos := center + Vector2(cos(ang), sin(ang)) * (26.0 if idx > 0 else 0.0)
		match item:
			"salmon", "chicken", "duck":
				var mc := _meat_color(item)
				for k in range(3):
					var p := pos + Vector2(-14 + k * 14, -8 + (k % 2) * 12)
					draw_rect(Rect2(p - Vector2(10, 8), Vector2(20, 16)), mc, true)
					draw_rect(Rect2(p - Vector2(10, 8), Vector2(20, 16)), OUTLINE, false, 2.0)
			"pumpkin":
				draw_circle(pos, 18.0, Color("#F2A640"))
				draw_arc(pos, 18.0, 0.0, TAU, 16, OUTLINE, 2.0, true)
			"egg_yolk":
				draw_circle(pos, 16.0, Color("#FFD24C"))
				draw_arc(pos, 16.0, 0.0, TAU, 16, OUTLINE, 2.0, true)
			"carrot":
				draw_rect(Rect2(pos - Vector2(12, 12), Vector2(24, 24)), Color("#EB6E34"), true)
				draw_rect(Rect2(pos - Vector2(12, 12), Vector2(24, 24)), OUTLINE, false, 2.0)
			"cat_strip":
				# 肉泥猫条螺旋挤花
				var spiral := PackedVector2Array()
				for s in range(28):
					var t := float(s) / 27.0
					var a := t * TAU * 2.2
					var rad := t * 38.0
					spiral.append(center + Vector2(cos(a) * rad, sin(a) * rad))
				draw_polyline(spiral, Color("#E7A87C"), 7.0, true)
			"freeze_dried":
				for d in range(6):
					var dp := center + Vector2(-34 + d * 13, -18 + (d % 3) * 14)
					draw_rect(Rect2(dp, Vector2(8, 8)), Color("#F5E2C8"), true)
			"catnip":
				for n in range(5):
					var np := center + Vector2(-28 + n * 14, 10 - (n % 2) * 20)
					draw_circle(np, 6.0, Color("#66B366"))

	# 长按挤猫条实时反馈弧
	if squeeze_progress > 0.0:
		draw_arc(center, 88.0, -PI * 0.5, -PI * 0.5 + TAU * squeeze_progress, 24, Color("#E7A87C"), 6.0, true)


func _meat_color(meat_id: String) -> Color:
	match meat_id:
		"salmon": return Color("#F58A6E")
		"chicken": return Color("#F7E5C8")
		"duck": return Color("#C97A68")
		_: return Color("#E7B89C")
