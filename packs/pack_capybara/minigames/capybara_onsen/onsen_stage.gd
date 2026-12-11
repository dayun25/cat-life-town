extends Control

## 暖汤柚子温泉屋可视化舞台（暖绘本风桧木温泉池 + 水豚泡汤 + 漂浮可点击柚子 + 头顶叠柚子 + 温度仪）

signal yuzu_tapped(world_pos: Vector2)

const OUTLINE := Color("#4A3525")
const TEMP_MIN: float = 34.0
const TEMP_MAX: float = 46.0
const SWEET_MIN: float = 39.0
const SWEET_MAX: float = 42.0
const MAX_FLOATING_YUZUS: int = 4
const MAX_VISIBLE_STACK: int = 8

var water_temp: float = 40.5
var stacked_yuzus: int = 0
var combo_count: int = 0
var is_running: bool = false

var _anim_t: float = 0.0
var _hot_pour_timer: float = 0.0
var _cold_splash_timer: float = 0.0
var _capy_happy_timer: float = 0.0
var _spawn_timer: float = 0.6

var _tex_capybara: Texture2D
var _floating_yuzus: Array[Dictionary] = [] # {id, nx, ny, phase, vx, radius, scale}
var _flying_yuzus: Array[Dictionary] = [] # {start, target, t, dur}
var _sparkles: Array[Dictionary] = [] # {pos, vel, life, max_life, col, r}
var _pop_texts: Array[Dictionary] = [] # {pos, text, life, max_life, col}
var _next_yuzu_id: int = 1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_textures()
	reset_stage()


func _load_textures() -> void:
	_tex_capybara = PackLoader.get_texture("capybara_yuzu")
	if _tex_capybara == null and ResourceLoader.exists("res://packs/pack_capybara/assets/capybara_yuzu.png"):
		_tex_capybara = load("res://packs/pack_capybara/assets/capybara_yuzu.png") as Texture2D


func reset_stage() -> void:
	water_temp = 40.5
	stacked_yuzus = 0
	combo_count = 0
	_hot_pour_timer = 0.0
	_cold_splash_timer = 0.0
	_capy_happy_timer = 0.0
	_spawn_timer = 0.5
	_floating_yuzus.clear()
	_flying_yuzus.clear()
	_sparkles.clear()
	_pop_texts.clear()
	for _i in range(3):
		_spawn_floating_yuzu()
	queue_redraw()


func trigger_hot_pour() -> void:
	_hot_pour_timer = 0.55
	var pool := _get_pool_rect()
	_emit_sparkles(Vector2(pool.position.x + pool.size.x * 0.18, pool.position.y + pool.size.y * 0.34), Color("#FFB75E"), 7)


func trigger_cold_splash() -> void:
	_cold_splash_timer = 0.55
	var pool := _get_pool_rect()
	_emit_sparkles(Vector2(pool.end.x - pool.size.x * 0.18, pool.position.y + pool.size.y * 0.34), Color("#8CE6FF"), 7)


func trigger_yuzu_stacked(from_pos: Vector2, bonus_text: String, is_sweet_bonus: bool) -> void:
	_capy_happy_timer = 0.95
	var target: Vector2 = _get_head_stack_pos(mini(stacked_yuzus, MAX_VISIBLE_STACK - 1))
	_flying_yuzus.append({
		"start": from_pos,
		"target": target,
		"t": 0.0,
		"dur": 0.28,
	})
	var col := Color("#FFD44D") if is_sweet_bonus else Color("#FFF4C2")
	_emit_sparkles(from_pos, col, 10)
	_emit_sparkles(target, Color("#FF9EB5") if is_sweet_bonus else col, 8)
	_pop_texts.append({
		"pos": from_pos + Vector2(0.0, -18.0),
		"text": bonus_text,
		"life": 0.85,
		"max_life": 0.85,
		"col": Color("#D96B1E") if is_sweet_bonus else Color("#4A3525"),
	})


func _process(delta: float) -> void:
	_anim_t += delta
	if _hot_pour_timer > 0.0:
		_hot_pour_timer = maxf(0.0, _hot_pour_timer - delta)
	if _cold_splash_timer > 0.0:
		_cold_splash_timer = maxf(0.0, _cold_splash_timer - delta)
	if _capy_happy_timer > 0.0:
		_capy_happy_timer = maxf(0.0, _capy_happy_timer - delta)

	if is_running:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0 and _floating_yuzus.size() < MAX_FLOATING_YUZUS:
			_spawn_floating_yuzu()
			_spawn_timer = randf_range(1.15, 1.85)

	# 漂浮柚子缓慢荡漾漂移
	for item in _floating_yuzus:
		var nx: float = float(item["nx"]) + float(item["vx"]) * delta
		if nx < 0.11:
			nx = 0.11
			item["vx"] = absf(float(item["vx"]))
		elif nx > 0.89:
			nx = 0.89
			item["vx"] = -absf(float(item["vx"]))
		# 避开中央水豚身体区域，保持柚子清晰可点
		var ny: float = float(item["ny"])
		if absf(nx - 0.50) < 0.17 and ny > 0.28 and ny < 0.68:
			if nx < 0.50:
				nx = 0.32
				item["vx"] = -absf(float(item["vx"]))
			else:
				nx = 0.68
				item["vx"] = absf(float(item["vx"]))
		item["nx"] = nx

	# 飞向头顶的柚子动画
	var i: int = _flying_yuzus.size() - 1
	while i >= 0:
		var fy: Dictionary = _flying_yuzus[i]
		fy["t"] = float(fy["t"]) + delta
		if float(fy["t"]) >= float(fy["dur"]):
			_flying_yuzus.remove_at(i)
		i -= 1

	# 星光粒子
	var j: int = _sparkles.size() - 1
	while j >= 0:
		var sp: Dictionary = _sparkles[j]
		sp["life"] = float(sp["life"]) - delta
		if float(sp["life"]) <= 0.0:
			_sparkles.remove_at(j)
		else:
			sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * delta
			sp["vel"] = (sp["vel"] as Vector2) * 0.94
		j -= 1

	# 飘字
	var k: int = _pop_texts.size() - 1
	while k >= 0:
		var pt: Dictionary = _pop_texts[k]
		pt["life"] = float(pt["life"]) - delta
		if float(pt["life"]) <= 0.0:
			_pop_texts.remove_at(k)
		else:
			pt["pos"] = (pt["pos"] as Vector2) + Vector2(0.0, -42.0 * delta)
		k -= 1

	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not is_running:
		return
	var tap_pos := Vector2(-9999.0, -9999.0)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			tap_pos = mb.position
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			tap_pos = st.position
	else:
		return

	if tap_pos.x < -1000.0:
		return

	var hit_idx: int = _find_hit_yuzu(tap_pos)
	if hit_idx >= 0:
		var hit_pos: Vector2 = _get_floating_yuzu_pos(_floating_yuzus[hit_idx])
		_floating_yuzus.remove_at(hit_idx)
		yuzu_tapped.emit(hit_pos)
		accept_event()
		if _floating_yuzus.size() < 2:
			_spawn_timer = minf(_spawn_timer, 0.45)


func _find_hit_yuzu(tap_pos: Vector2) -> int:
	var best_idx: int = -1
	var best_dist: float = 999999.0
	for idx in range(_floating_yuzus.size()):
		var y_pos: Vector2 = _get_floating_yuzu_pos(_floating_yuzus[idx])
		var hit_r: float = float(_floating_yuzus[idx]["radius"]) * 1.85
		var d: float = tap_pos.distance_to(y_pos)
		if d <= hit_r and d < best_dist:
			best_dist = d
			best_idx = idx
	return best_idx


func _spawn_floating_yuzu() -> void:
	# 均匀分布在左池、右池和前池，避免与水豚正中心重叠
	var slot: int = randi() % 3
	var nx: float = 0.22
	var ny: float = 0.56
	match slot:
		0:
			nx = randf_range(0.13, 0.30)
			ny = randf_range(0.36, 0.78)
		1:
			nx = randf_range(0.70, 0.87)
			ny = randf_range(0.36, 0.78)
		_:
			nx = randf_range(0.24, 0.76)
			ny = randf_range(0.74, 0.86)

	var vx: float = randf_range(0.03, 0.065) * (1.0 if randf() > 0.5 else -1.0)
	_floating_yuzus.append({
		"id": _next_yuzu_id,
		"nx": nx,
		"ny": ny,
		"phase": randf() * TAU,
		"vx": vx,
		"radius": 28.0,
	})
	_next_yuzu_id += 1


func _emit_sparkles(center: Vector2, col: Color, count: int) -> void:
	for _i in range(count):
		var ang: float = randf() * TAU
		var spd: float = randf_range(55.0, 155.0)
		_sparkles.append({
			"pos": center,
			"vel": Vector2(cos(ang), sin(ang)) * spd + Vector2(0.0, -35.0),
			"life": randf_range(0.35, 0.65),
			"max_life": 0.65,
			"col": col,
			"r": randf_range(4.5, 8.5),
		})


func _get_pool_rect() -> Rect2:
	var w: float = maxf(size.x, 300.0)
	var h: float = maxf(size.y, 300.0)
	return Rect2(
		Vector2(w * 0.06, h * 0.22),
		Vector2(w * 0.88, h * 0.58)
	)


func _get_capybara_center() -> Vector2:
	var pool := _get_pool_rect()
	return Vector2(pool.get_center().x, pool.position.y + pool.size.y * 0.44)


func _get_head_stack_pos(stack_idx: int) -> Vector2:
	var pool := _get_pool_rect()
	var capy_sz: float = clampf(minf(pool.size.x * 0.34, pool.size.y * 0.62), 140.0, 240.0)
	var center: Vector2 = _get_capybara_center()
	var sway: float = sin(_anim_t * 2.6 + float(stack_idx) * 0.45) * (2.5 + float(stack_idx) * 0.9)
	return Vector2(
		center.x + capy_sz * 0.12 + sway,
		center.y - capy_sz * 0.40 - float(stack_idx) * 24.0
	)


func _get_floating_yuzu_pos(item: Dictionary) -> Vector2:
	var pool := _get_pool_rect()
	var inner := pool.grow(-18.0)
	var bob: float = sin(_anim_t * 3.4 + float(item["phase"])) * 5.5
	return Vector2(
		inner.position.x + inner.size.x * float(item["nx"]),
		inner.position.y + inner.size.y * float(item["ny"]) + bob
	)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 24.0 or h < 24.0:
		return

	# 1. 暖桧木温泉壁面背景
	draw_rect(Rect2(Vector2.ZERO, size), Color("#FAF0DF"), true)
	# 背景木板纵纹
	var plank_count: int = 12
	var plank_w: float = w / float(plank_count)
	for p in range(1, plank_count):
		var px: float = float(p) * plank_w
		draw_line(Vector2(px, 0.0), Vector2(px, h), Color("#E8D4B6", 0.55), 2.0)

	# 2. 顶部蓝白温泉暖帘（Noren）
	_draw_noren_header(w, clampf(h * 0.13, 56.0, 96.0))

	# 3. 中央桧木温泉池
	var pool_rect := _get_pool_rect()
	_draw_onsen_pool(pool_rect)

	# 4. 底部温度仪表盘（34°C - 46°C，高亮 39°C–42°C 黄金泡汤区）
	var gauge_rect := Rect2(
		Vector2(w * 0.07, h * 0.855),
		Vector2(w * 0.86, clampf(h * 0.09, 38.0, 60.0))
	)
	_draw_temperature_gauge(gauge_rect)

	# 5. 飞行中的柚子 + 星光粒子 + 飘字
	for fy in _flying_yuzus:
		var t: float = clampf(float(fy["t"]) / maxf(float(fy["dur"]), 0.01), 0.0, 1.0)
		var p0: Vector2 = fy["start"] as Vector2
		var p1: Vector2 = fy["target"] as Vector2
		var cur: Vector2 = p0.lerp(p1, t)
		cur.y -= sin(t * PI) * 85.0
		_draw_yuzu_fruit(cur, lerpf(24.0, 16.0, t), false)

	for sp in _sparkles:
		var a: float = clampf(float(sp["life"]) / maxf(float(sp["max_life"]), 0.01), 0.0, 1.0)
		var c: Color = sp["col"] as Color
		c.a = a
		draw_circle(sp["pos"] as Vector2, float(sp["r"]) * (0.5 + 0.5 * a), c)

	var font: Font = ThemeDB.fallback_font
	for pt in _pop_texts:
		var a: float = clampf(float(pt["life"]) / maxf(float(pt["max_life"]), 0.01), 0.0, 1.0)
		var c: Color = pt["col"] as Color
		c.a = a
		draw_string(font, pt["pos"] as Vector2, str(pt["text"]), HORIZONTAL_ALIGNMENT_CENTER, 160.0, 24, c)


func _draw_noren_header(w: float, banner_h: float) -> void:
	# 横木杆
	draw_line(Vector2(16.0, 14.0), Vector2(w - 16.0, 14.0), Color("#7D5234"), 10.0, true)
	draw_line(Vector2(16.0, 14.0), Vector2(w - 16.0, 14.0), OUTLINE, 3.0, true)

	var panels: int = 5
	var gap: float = 10.0
	var usable_w: float = w - 48.0 - gap * float(panels - 1)
	var pw: float = usable_w / float(panels)
	for i in range(panels):
		var sway: float = sin(_anim_t * 1.9 + float(i) * 0.8) * 3.0
		var rx: float = 24.0 + float(i) * (pw + gap)
		var rect := Rect2(Vector2(rx, 16.0), Vector2(pw, banner_h - 14.0 + sway))
		draw_rect(rect, Color("#497B9D"), true)
		draw_rect(rect, OUTLINE, false, 3.5)
		var cx: float = rect.get_center().x
		var cy: float = rect.get_center().y
		if i == 2:
			# 中央暖帘绘制柚子徽章
			draw_circle(Vector2(cx, cy + 2.0), 14.0, Color("#F8C842"))
			draw_arc(Vector2(cx, cy + 2.0), 14.0, 0.0, TAU, 18, Color("#FFF7E6"), 3.0, true)
		else:
			# 两侧温泉波纹
			draw_arc(Vector2(cx, cy + 6.0), 14.0, PI * 1.15, PI * 1.85, 10, Color("#FFF7E6", 0.9), 3.0, true)


func _draw_onsen_pool(pool_rect: Rect2) -> void:
	var in_sweet: bool = water_temp >= SWEET_MIN and water_temp <= SWEET_MAX
	var too_cold: bool = water_temp < SWEET_MIN
	var too_hot: bool = water_temp > SWEET_MAX

	# 桧木池外框（圆润木框质感）
	draw_rect(pool_rect, Color("#C6915E"), true)
	draw_rect(pool_rect, OUTLINE, false, 5.0)
	# 木纹边角点缀
	draw_rect(pool_rect.grow(-8.0), Color("#D8A878"), false, 4.0)

	# 池内水色随温度微微变化
	var inner := pool_rect.grow(-18.0)
	var water_col := Color("#78CCE0")
	if too_cold:
		var cold_t: float = clampf((SWEET_MIN - water_temp) / 5.0, 0.0, 1.0)
		water_col = water_col.lerp(Color("#88B4D8"), cold_t * 0.7)
	elif too_hot:
		var hot_t: float = clampf((water_temp - SWEET_MAX) / 4.0, 0.0, 1.0)
		water_col = water_col.lerp(Color("#E89B82"), hot_t * 0.55)
	elif in_sweet:
		water_col = Color("#7AD4E2")

	draw_rect(inner, water_col, true)
	draw_rect(inner, OUTLINE, false, 3.5)

	# 池水上沿柔和阴影 + 黄金区光晕
	draw_rect(Rect2(inner.position, Vector2(inner.size.x, 18.0)), Color("#4C98B0", 0.35), true)
	if in_sweet:
		draw_rect(inner.grow(-3.0), Color("#FFF3B0", 0.45), false, 4.0)

	# 柔和同心水波纹
	var capy_center: Vector2 = _get_capybara_center()
	for r_i in range(3):
		var phase: float = fmod(_anim_t * 0.55 + float(r_i) * 0.33, 1.0)
		var rx: float = lerpf(62.0, inner.size.x * 0.42, phase)
		var ry: float = rx * 0.36
		var alpha: float = (1.0 - phase) * 0.55
		draw_set_transform(capy_center + Vector2(0.0, 34.0), 0.0, Vector2(1.0, ry / maxf(rx, 1.0)))
		draw_arc(Vector2.ZERO, rx, 0.0, TAU, 36, Color(0.95, 1.0, 1.0, alpha), 3.2, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 左侧竹筒添热汤出水口 + 右侧兑凉水木瓢提示
	_draw_water_spouts(inner)

	# 池中漂浮的柚子（上半池位于水豚后方）
	for item in _floating_yuzus:
		if float(item["ny"]) < 0.54:
			_draw_floating_yuzu_item(item, in_sweet)

	# 中央泡汤的柚子水豚！
	_draw_soaking_capybara(inner, in_sweet, too_cold, too_hot)

	# 前半池水面柔和波光覆盖（让水豚真的像泡在水里）
	var front_water_y: float = capy_center.y + 22.0
	var front_h: float = maxf(0.0, inner.end.y - front_water_y)
	if front_h > 4.0:
		draw_rect(Rect2(Vector2(inner.position.x + 2.0, front_water_y), Vector2(inner.size.x - 4.0, front_h - 2.0)), Color(water_col.r, water_col.g, water_col.b, 0.46), true)
		# 水面波浪线
		var wave_pts := PackedVector2Array()
		var segs: int = 24
		for s in range(segs + 1):
			var tx: float = float(s) / float(segs)
			var wx: float = lerpf(inner.position.x + 6.0, inner.end.x - 6.0, tx)
			var wy: float = front_water_y + sin(_anim_t * 3.0 + tx * 12.0) * 3.5
			wave_pts.append(Vector2(wx, wy))
		draw_polyline(wave_pts, Color(0.93, 0.99, 1.0, 0.85), 3.5, true)

	# 池中漂浮的柚子（下半池位于水豚前方）
	for item in _floating_yuzus:
		if float(item["ny"]) >= 0.54:
			_draw_floating_yuzu_item(item, in_sweet)

	# 袅袅上升的温泉蒸气
	var steam_density: int = 6 if not too_cold else 3
	for s_i in range(steam_density):
		var sx: float = inner.position.x + inner.size.x * (0.14 + float(s_i) * 0.145)
		var rise: float = fmod(_anim_t * (28.0 + float(s_i % 3) * 8.0) + float(s_i) * 26.0, 88.0)
		var sy: float = inner.position.y + inner.size.y * 0.28 - rise
		var alpha: float = sin((rise / 88.0) * PI) * (0.62 if not too_hot else 0.85)
		var sway_x: float = sin(_anim_t * 2.2 + float(s_i) * 1.4) * 10.0
		var steam_pts := PackedVector2Array([
			Vector2(sx + sway_x * 0.4, sy + 24.0),
			Vector2(sx - sway_x * 0.5, sy + 12.0),
			Vector2(sx + sway_x * 0.6, sy),
		])
		draw_polyline(steam_pts, Color(1.0, 1.0, 1.0, alpha), 6.0, true)


func _draw_water_spouts(inner: Rect2) -> void:
	# 左上：桧木竹筒热汤口
	var spout_base := Vector2(inner.position.x - 8.0, inner.position.y + 42.0)
	var spout_tip := Vector2(inner.position.x + 58.0, inner.position.y + 62.0)
	draw_line(spout_base, spout_tip, OUTLINE, 18.0, true)
	draw_line(spout_base, spout_tip, Color("#7BB368"), 11.0, true)
	if _hot_pour_timer > 0.0:
		var a: float = clampf(_hot_pour_timer / 0.55, 0.0, 1.0)
		var stream_pts := PackedVector2Array([
			spout_tip,
			spout_tip + Vector2(18.0, 26.0),
			spout_tip + Vector2(24.0, 68.0),
		])
		draw_polyline(stream_pts, Color("#FFE2A8", a * 0.92), 11.0, true)
		draw_circle(spout_tip + Vector2(24.0, 68.0), 16.0 * (1.2 - a * 0.4), Color(1.0, 0.96, 0.85, a * 0.7))

	# 右上：清凉山泉水花
	if _cold_splash_timer > 0.0:
		var ca: float = clampf(_cold_splash_timer / 0.55, 0.0, 1.0)
		var c_pos := Vector2(inner.end.x - 68.0, inner.position.y + 84.0)
		draw_arc(c_pos, lerpf(16.0, 52.0, 1.0 - ca), 0.0, TAU, 24, Color("#D8F8FF", ca * 0.9), 4.5, true)
		for d in range(5):
			var ang: float = -PI * 0.85 + float(d) * 0.35
			var dp := c_pos + Vector2(cos(ang), sin(ang)) * lerpf(12.0, 44.0, 1.0 - ca)
			draw_circle(dp, 6.0 * ca, Color("#B4F0FF", ca))


func _draw_soaking_capybara(inner: Rect2, in_sweet: bool, too_cold: bool, too_hot: bool) -> void:
	var capy_sz: float = clampf(minf(inner.size.x * 0.36, inner.size.y * 0.64), 144.0, 240.0)
	var center: Vector2 = _get_capybara_center()
	var bob: float = sin(_anim_t * 2.2) * 4.5
	if _capy_happy_timer > 0.0:
		bob -= absf(sin(_anim_t * 14.0)) * 7.0
	var shiver_x: float = sin(_anim_t * 32.0) * 3.5 if too_cold else 0.0
	var draw_pos := center + Vector2(shiver_x, bob)

	if _tex_capybara != null:
		var rect := Rect2(draw_pos + Vector2(-capy_sz * 0.5, -capy_sz * 0.56), Vector2(capy_sz, capy_sz))
		var tint := Color.WHITE
		if too_hot:
			tint = Color(1.0, 0.90, 0.88, 1.0)
		elif too_cold:
			tint = Color(0.90, 0.96, 1.0, 1.0)
		draw_texture_rect(_tex_capybara, rect, false, tint)
	else:
		# 兜底绘本水豚
		draw_circle(draw_pos, capy_sz * 0.28, Color("#B88152"))
		draw_arc(draw_pos, capy_sz * 0.28, 0.0, TAU, 24, OUTLINE, 4.0, true)

	# 额外叠在头顶的柚子塔（原本贴图已有 1 颗招牌柚子，每叠 1 颗向上稳稳累加！）
	var visible_stack: int = mini(stacked_yuzus, MAX_VISIBLE_STACK)
	for s_i in range(visible_stack):
		var stack_p: Vector2 = _get_head_stack_pos(s_i) + Vector2(shiver_x, bob)
		_draw_yuzu_fruit(stack_p, 16.5, false)

	# 舒适泡汤冒泡爱心 / 过热过冷情绪提示
	if in_sweet or _capy_happy_timer > 0.0:
		for h_i in range(2):
			var rise: float = fmod(_anim_t * 32.0 + float(h_i) * 28.0, 56.0)
			var hx: float = draw_pos.x + (-capy_sz * 0.38 if h_i == 0 else capy_sz * 0.36)
			var hy: float = draw_pos.y - capy_sz * 0.28 - rise
			var a: float = sin((rise / 56.0) * PI)
			draw_circle(Vector2(hx, hy), 7.5, Color("#F47C98", a * 0.9))
	elif too_hot:
		var puff_y: float = draw_pos.y - capy_sz * 0.42 - fmod(_anim_t * 38.0, 30.0)
		draw_circle(Vector2(draw_pos.x + capy_sz * 0.32, puff_y), 9.0, Color("#EF6C57", 0.78))
	elif too_cold:
		var drop_y: float = draw_pos.y - capy_sz * 0.28 + fmod(_anim_t * 28.0, 22.0)
		draw_circle(Vector2(draw_pos.x - capy_sz * 0.32, drop_y), 7.0, Color("#6BB4E6", 0.85))


func _draw_floating_yuzu_item(item: Dictionary, in_sweet: bool) -> void:
	var pos: Vector2 = _get_floating_yuzu_pos(item)
	var r: float = float(item["radius"])
	# 水面小涟漪圈
	var ring_r: float = r * (1.22 + 0.14 * sin(_anim_t * 4.5 + float(item["phase"])))
	draw_set_transform(pos + Vector2(0.0, r * 0.45), 0.0, Vector2(1.0, 0.38))
	draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 20, Color(0.95, 1.0, 1.0, 0.78), 3.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_yuzu_fruit(pos, r, in_sweet)


func _draw_yuzu_fruit(pos: Vector2, r: float, glow: bool) -> void:
	if glow:
		draw_circle(pos, r * 1.32, Color("#FFE787", 0.34))
	draw_circle(pos, r, Color("#F7C43E"))
	draw_arc(pos, r, 0.0, TAU, 20, OUTLINE, 3.8, true)
	# 高光
	draw_circle(pos + Vector2(-r * 0.32, -r * 0.28), r * 0.24, Color("#FFF7C8", 0.85))
	# 绿叶
	var leaf_pts := PackedVector2Array([
		pos + Vector2(0.0, -r * 0.88),
		pos + Vector2(r * 0.58, -r * 1.24),
		pos + Vector2(r * 0.72, -r * 0.72),
	])
	draw_colored_polygon(leaf_pts, Color("#6FB86B"))
	draw_polyline(leaf_pts + PackedVector2Array([leaf_pts[0]]), OUTLINE, 2.8, true)


func _draw_temperature_gauge(rect: Rect2) -> void:
	var span: float = TEMP_MAX - TEMP_MIN
	var cold_ratio: float = (SWEET_MIN - TEMP_MIN) / span
	var sweet_ratio: float = (SWEET_MAX - SWEET_MIN) / span

	var cold_w: float = rect.size.x * cold_ratio
	var sweet_w: float = rect.size.x * sweet_ratio
	var hot_w: float = rect.size.x - cold_w - sweet_w

	# 三色温区：微凉蓝 / 黄金暖汤区 / 过烫珊瑚红
	draw_rect(Rect2(rect.position, Vector2(cold_w, rect.size.y)), Color("#8EBAD9"), true)
	draw_rect(Rect2(rect.position + Vector2(cold_w, 0.0), Vector2(sweet_w, rect.size.y)), Color("#F7CA57"), true)
	draw_rect(Rect2(rect.position + Vector2(cold_w + sweet_w, 0.0), Vector2(hot_w, rect.size.y)), Color("#E6755B"), true)

	# 黄金区边界高亮框
	draw_rect(Rect2(rect.position + Vector2(cold_w, 0.0), Vector2(sweet_w, rect.size.y)), Color("#FFF9E8"), false, 3.5)
	draw_rect(rect, OUTLINE, false, 4.0)

	# 刻度文字 39°C / 42°C
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(rect.position.x + cold_w - 22.0, rect.position.y - 8.0), "39°C", HORIZONTAL_ALIGNMENT_LEFT, 60.0, 18, OUTLINE)
	draw_string(font, Vector2(rect.position.x + cold_w + sweet_w - 22.0, rect.position.y - 8.0), "42°C", HORIZONTAL_ALIGNMENT_LEFT, 60.0, 18, OUTLINE)
	draw_string(font, Vector2(rect.position.x + cold_w + sweet_w * 0.5 - 42.0, rect.get_center().y + 7.0), "★ 黄金暖汤 ★", HORIZONTAL_ALIGNMENT_LEFT, 120.0, 18, OUTLINE)

	# 实时温度指针
	var norm: float = clampf((water_temp - TEMP_MIN) / span, 0.0, 1.0)
	var px: float = rect.position.x + rect.size.x * norm
	draw_line(Vector2(px, rect.position.y - 10.0), Vector2(px, rect.end.y + 10.0), OUTLINE, 6.0, true)
	draw_circle(Vector2(px, rect.get_center().y), 12.0, Color("#FFF8EC"))
	draw_arc(Vector2(px, rect.get_center().y), 12.0, 0.0, TAU, 18, OUTLINE, 3.5, true)
