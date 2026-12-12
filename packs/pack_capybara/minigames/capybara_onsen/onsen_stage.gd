extends Control

## 暖汤柚子温泉屋可视化舞台（P2-05/P3-04/P3-08）
## 全新独立玩法视觉：桧木静谧温泉池 + 3 只姿态各异的水豚 + 漂浮可点击柚子分配 + 温泉纪念合照相框演出
## 舞台字体统一通过 MiniGameHelper.get_stage_font(self) 读取全局绘本字体。

signal yuzu_tapped(world_pos: Vector2)
signal capybara_tapped(capy_idx: int)

const OUTLINE := Color("#4A3525")
const MAX_FLOATING_YUZUS: int = 4
const MAX_VISIBLE_STACK: int = 5

var capybaras: Array[Dictionary] = [] # [{name, species_id, mood_need, yuzus, serenity, happy_t, is_vip}]
var is_running: bool = false
var is_festival: bool = false
var photo_flash: float = 0.0 # >0 时展示拍立得纪念合照定格演出

var _anim_t: float = 0.0
var _spawn_timer: float = 0.7
var _floating_yuzus: Array[Dictionary] = []
var _flying_yuzus: Array[Dictionary] = []
var _sparkles: Array[Dictionary] = []
var _pop_texts: Array[Dictionary] = []
var _ladle_fx: Array[Dictionary] = [] # {pos, kind, life, max_life}
var _next_yuzu_id: int = 1
var _tex_cache: Dictionary = {}
var _app_paused: bool = false
var _window_unfocused: bool = false


func _is_suspended() -> bool:
	return _app_paused or _window_unfocused


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_unfocused = true
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_unfocused = false


func _get_species_tex(sp_id: String) -> Texture2D:
	var key := "species:" + sp_id
	if _tex_cache.has(key):
		return _tex_cache[key] as Texture2D
	var t := MiniGameHelper.load_species_texture(sp_id)
	_tex_cache[key] = t
	return t


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	reset_stage()


func reset_stage() -> void:
	photo_flash = 0.0
	_spawn_timer = 0.5
	_floating_yuzus.clear()
	_flying_yuzus.clear()
	_sparkles.clear()
	_pop_texts.clear()
	_ladle_fx.clear()
	for _i in range(3):
		_spawn_floating_yuzu()
	queue_redraw()


func trigger_care_fx(capy_idx: int, care_kind: String, popup_text: String, from_pos: Vector2 = Vector2.ZERO) -> void:
	var target: Vector2 = _get_capy_pos(capy_idx)
	if care_kind == "yuzu_stack":
		var start_p := from_pos if from_pos != Vector2.ZERO else Vector2(size.x * 0.5, size.y * 0.80)
		var stack_cnt: int = int(capybaras[capy_idx].get("yuzus", 1)) if capy_idx < capybaras.size() else 1
		var head_p := _get_head_stack_pos(capy_idx, mini(maxi(0, stack_cnt - 1), MAX_VISIBLE_STACK - 1))
		_flying_yuzus.append({"start": start_p, "target": head_p, "t": 0.0, "dur": 0.30})
		_emit_sparkles(head_p, Color("#FFD44D"), 10)
	else:
		_ladle_fx.append({"pos": target, "kind": care_kind, "life": 0.65, "max_life": 0.65})
		var col := Color("#FFB75E") if care_kind == "warm_ladle" else Color("#8CE6FF")
		_emit_sparkles(target + Vector2(0.0, -24.0), col, 9)

	_pop_texts.append({
		"pos": target + Vector2(0.0, -68.0),
		"text": popup_text,
		"life": 0.95,
		"max_life": 0.95,
		"col": Color("#2E6E46") if not popup_text.begins_with("嗯") else Color("#B54B2E"),
	})


func trigger_photo_flash() -> void:
	photo_flash = 1.0
	for i in range(3):
		_emit_sparkles(_get_capy_pos(i) + Vector2(0.0, -30.0), Color("#FFE278"), 10)


func _process(delta: float) -> void:
	if _is_suspended():
		return
	_anim_t += delta
	if photo_flash > 0.0:
		photo_flash = maxf(0.0, photo_flash - delta * 1.4)

	if is_running:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0 and _floating_yuzus.size() < MAX_FLOATING_YUZUS:
			_spawn_floating_yuzu()
			_spawn_timer = randf_range(1.3, 2.0)

	for item in _floating_yuzus:
		var nx: float = float(item["nx"]) + float(item["vx"]) * delta
		if nx < 0.10:
			nx = 0.10
			item["vx"] = absf(float(item["vx"]))
		elif nx > 0.90:
			nx = 0.90
			item["vx"] = -absf(float(item["vx"]))
		item["nx"] = nx

	for i in range(_flying_yuzus.size() - 1, -1, -1):
		var fy: Dictionary = _flying_yuzus[i]
		fy["t"] = float(fy["t"]) + delta
		if float(fy["t"]) >= float(fy["dur"]):
			_flying_yuzus.remove_at(i)

	for i in range(_ladle_fx.size() - 1, -1, -1):
		var lf: Dictionary = _ladle_fx[i]
		lf["life"] = float(lf["life"]) - delta
		if float(lf["life"]) <= 0.0:
			_ladle_fx.remove_at(i)

	for j in range(_sparkles.size() - 1, -1, -1):
		var sp: Dictionary = _sparkles[j]
		sp["life"] = float(sp["life"]) - delta
		if float(sp["life"]) <= 0.0:
			_sparkles.remove_at(j)
		else:
			sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * delta
			sp["vel"] = (sp["vel"] as Vector2) * 0.94

	for k in range(_pop_texts.size() - 1, -1, -1):
		var pt: Dictionary = _pop_texts[k]
		pt["life"] = float(pt["life"]) - delta
		if float(pt["life"]) <= 0.0:
			_pop_texts.remove_at(k)
		else:
			pt["pos"] = (pt["pos"] as Vector2) + Vector2(0.0, -38.0 * delta)

	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _is_suspended() or MiniGameHelper.is_emulated_mouse(event):
		return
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

	# 1. 优先检测是否点击了漂浮柚子
	var hit_idx: int = _find_hit_yuzu(tap_pos)
	if hit_idx >= 0:
		var hit_pos: Vector2 = _get_floating_yuzu_pos(_floating_yuzus[hit_idx])
		_floating_yuzus.remove_at(hit_idx)
		yuzu_tapped.emit(hit_pos)
		accept_event()
		if _floating_yuzus.size() < 2:
			_spawn_timer = minf(_spawn_timer, 0.5)
		return

	# 2. 否则检测是否直接点击某只水豚或其头顶心愿气泡进行快捷照料
	for c_i in range(3):
		var cpos: Vector2 = _get_capy_pos(c_i)
		var bubble_r: Rect2 = _get_wish_bubble_rect(c_i).grow(12.0)
		if tap_pos.distance_to(cpos) <= clampf(size.x * 0.14, 62.0, 118.0) or bubble_r.has_point(tap_pos):
			accept_event()
			capybara_tapped.emit(c_i)
			return


func _find_hit_yuzu(tap_pos: Vector2) -> int:
	var best_idx: int = -1
	var best_dist: float = 999999.0
	for idx in range(_floating_yuzus.size()):
		var y_pos: Vector2 = _get_floating_yuzu_pos(_floating_yuzus[idx])
		var hit_r: float = float(_floating_yuzus[idx]["radius"]) * 1.9
		var d: float = tap_pos.distance_to(y_pos)
		if d <= hit_r and d < best_dist:
			best_dist = d
			best_idx = idx
	return best_idx


func _spawn_floating_yuzu() -> void:
	var nx: float = randf_range(0.12, 0.88)
	var ny: float = randf_range(0.74, 0.88)
	var vx: float = randf_range(0.025, 0.055) * (1.0 if randf() > 0.5 else -1.0)
	_floating_yuzus.append({
		"id": _next_yuzu_id,
		"nx": nx,
		"ny": ny,
		"phase": randf() * TAU,
		"vx": vx,
		"radius": 24.0,
	})
	_next_yuzu_id += 1


func _emit_sparkles(center: Vector2, col: Color, count: int) -> void:
	for _i in range(count):
		var ang: float = randf() * TAU
		var spd: float = randf_range(45.0, 130.0)
		_sparkles.append({
			"pos": center,
			"vel": Vector2(cos(ang), sin(ang)) * spd + Vector2(0.0, -30.0),
			"life": randf_range(0.35, 0.65),
			"max_life": 0.65,
			"col": col,
			"r": randf_range(4.0, 7.5),
		})


func _get_pool_rect() -> Rect2:
	var w: float = maxf(size.x, 260.0)
	var h: float = maxf(size.y, 260.0)
	return Rect2(Vector2(w * 0.05, h * 0.20), Vector2(w * 0.90, h * 0.74))


func _get_capy_pos(idx: int) -> Vector2:
	var pool := _get_pool_rect()
	var xs: Array[float] = [0.22, 0.50, 0.78]
	var ys: Array[float] = [0.46, 0.42, 0.46]
	var ci := clampi(idx, 0, 2)
	return Vector2(pool.position.x + pool.size.x * xs[ci], pool.position.y + pool.size.y * ys[ci])


func _get_capy_size() -> float:
	var inner := _get_pool_rect().grow(-16.0)
	return clampf(minf(inner.size.x * 0.26, inner.size.y * 0.46), 88.0, 164.0)


func _get_wish_bubble_rect(idx: int) -> Rect2:
	var pool := _get_pool_rect()
	var center: Vector2 = _get_capy_pos(idx)
	var capy_sz: float = _get_capy_size()
	var yuzus: int = int(capybaras[idx].get("yuzus", 0)) if idx < capybaras.size() else 0
	var stack_lift: float = float(mini(yuzus, MAX_VISIBLE_STACK)) * 16.0
	var b_w: float = 122.0
	var b_h: float = 44.0
	var by: float = maxf(pool.position.y + 22.0, center.y - capy_sz * 0.74 - stack_lift - b_h * 0.5)
	return Rect2(Vector2(center.x - b_w * 0.5, by), Vector2(b_w, b_h))


func _get_head_stack_pos(capy_idx: int, stack_idx: int) -> Vector2:
	var pool := _get_pool_rect()
	var capy_sz: float = clampf(minf(pool.size.x * 0.24, pool.size.y * 0.44), 92.0, 168.0)
	var center: Vector2 = _get_capy_pos(capy_idx)
	var sway: float = sin(_anim_t * 2.4 + float(stack_idx) * 0.45 + float(capy_idx)) * (2.0 + float(stack_idx) * 0.7)
	return Vector2(center.x + sway, center.y - capy_sz * 0.42 - float(stack_idx) * 19.0)


func _get_floating_yuzu_pos(item: Dictionary) -> Vector2:
	var pool := _get_pool_rect()
	var inner := pool.grow(-16.0)
	var bob: float = sin(_anim_t * 3.0 + float(item["phase"])) * 4.5
	return Vector2(
		inner.position.x + inner.size.x * float(item["nx"]),
		inner.position.y + inner.size.y * float(item["ny"]) + bob
	)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 24.0 or h < 24.0:
		return

	var font: Font = MiniGameHelper.get_stage_font(self)

	# 1. 暖桧木温泉壁面
	draw_rect(Rect2(Vector2.ZERO, size), Color("#FAF0DF"), true)
	var plank_count: int = 12
	var plank_w: float = w / float(plank_count)
	for p in range(1, plank_count):
		draw_line(Vector2(float(p) * plank_w, 0.0), Vector2(float(p) * plank_w, h), Color("#E8D4B6", 0.55), 2.0)

	# 2. 顶部蓝白温泉暖帘
	_draw_noren_header(w, clampf(h * 0.13, 48.0, 82.0))

	# 3. 桧木温泉大池 + 3 只泡汤水豚 + 漂浮柚子
	var pool_rect := _get_pool_rect()
	_draw_onsen_pool(pool_rect, font)

	# 4. 飞行柚子 + 照料水花/凉巾特效 + 星光 + 飘字
	for fy in _flying_yuzus:
		var t: float = clampf(float(fy["t"]) / maxf(float(fy["dur"]), 0.01), 0.0, 1.0)
		var cur: Vector2 = (fy["start"] as Vector2).lerp(fy["target"] as Vector2, t)
		cur.y -= sin(t * PI) * 75.0
		_draw_yuzu_fruit(cur, lerpf(21.0, 14.0, t), false)

	for lf in _ladle_fx:
		var a: float = clampf(float(lf["life"]) / maxf(0.01, float(lf["max_life"])), 0.0, 1.0)
		var p: Vector2 = lf["pos"] as Vector2
		if str(lf["kind"]) == "warm_ladle":
			draw_arc(p + Vector2(0.0, 10.0), lerpf(24.0, 62.0, 1.0 - a), 0.0, TAU, 24, Color("#FFE2A8", a * 0.85), 4.0, true)
		else:
			# 凉巾折叠白色小方巾落在头顶
			var tw_r := Rect2(p + Vector2(-24.0, -56.0), Vector2(48.0, 18.0))
			draw_rect(tw_r, Color("#FFFFFF", a * 0.92), true)
			draw_rect(tw_r, Color("#7AB8D6", a), false, 2.5)

	for sp in _sparkles:
		var a: float = clampf(float(sp["life"]) / maxf(float(sp["max_life"]), 0.01), 0.0, 1.0)
		var c: Color = sp["col"] as Color
		c.a = a
		draw_circle(sp["pos"] as Vector2, float(sp["r"]) * (0.5 + 0.5 * a), c)

	for pt in _pop_texts:
		var a: float = clampf(float(pt["life"]) / maxf(float(pt["max_life"]), 0.01), 0.0, 1.0)
		var c: Color = pt["col"] as Color
		c.a = a
		var p: Vector2 = pt["pos"] as Vector2
		draw_string(font, p - Vector2(95.0, 0.0), str(pt["text"]), HORIZONTAL_ALIGNMENT_CENTER, 190.0, 21, c)

	# 5. 纪念合照拍立得白光与边框定格
	if photo_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.99, 0.95, photo_flash * 0.65), true)
		draw_rect(Rect2(Vector2(14.0, 14.0), size - Vector2(28.0, 28.0)), Color("#FFFDF8"), false, 14.0)
		draw_string(font, Vector2(0.0, size.y - 26.0), "★ 暖汤柚子温泉纪念合照 ★", HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, OUTLINE)


func _draw_noren_header(w: float, banner_h: float) -> void:
	draw_line(Vector2(14.0, 12.0), Vector2(w - 14.0, 12.0), Color("#7D5234"), 9.0, true)
	draw_line(Vector2(14.0, 12.0), Vector2(w - 14.0, 12.0), OUTLINE, 2.8, true)

	var panels: int = 5
	var gap: float = 8.0
	var pw: float = (w - 40.0 - gap * float(panels - 1)) / float(panels)
	for i in range(panels):
		var sway: float = sin(_anim_t * 1.9 + float(i) * 0.8) * 2.5
		var rx: float = 20.0 + float(i) * (pw + gap)
		var rect := Rect2(Vector2(rx, 14.0), Vector2(pw, banner_h - 12.0 + sway))
		var pcol := Color("#C95C42") if (is_festival and i % 2 == 0) else Color("#497B9D")
		draw_rect(rect, pcol, true)
		draw_rect(rect, OUTLINE, false, 3.0)
		var c := rect.get_center()
		if i == 2:
			draw_circle(c + Vector2(0.0, 2.0), 12.0, Color("#F8C842"))
			draw_arc(c + Vector2(0.0, 2.0), 12.0, 0.0, TAU, 16, Color("#FFF7E6"), 2.5, true)
		else:
			draw_arc(c + Vector2(0.0, 5.0), 12.0, PI * 1.15, PI * 1.85, 10, Color("#FFF7E6", 0.9), 2.5, true)


func _draw_onsen_pool(pool_rect: Rect2, font: Font) -> void:
	draw_rect(pool_rect, Color("#C6915E"), true)
	draw_rect(pool_rect, OUTLINE, false, 4.5)
	draw_rect(pool_rect.grow(-7.0), Color("#D8A878"), false, 3.5)

	var inner := pool_rect.grow(-16.0)
	var water_col := Color("#78D0E0")
	draw_rect(inner, water_col, true)
	draw_rect(inner, OUTLINE, false, 3.2)
	draw_rect(Rect2(inner.position, Vector2(inner.size.x, 16.0)), Color("#4C98B0", 0.30), true)

	# 静谧温泉蒸汽
	for s_i in range(6):
		var sx: float = inner.position.x + inner.size.x * (0.12 + float(s_i) * 0.15)
		var rise: float = fmod(_anim_t * (22.0 + float(s_i % 3) * 6.0) + float(s_i) * 24.0, 74.0)
		var sy: float = inner.position.y + inner.size.y * 0.25 - rise
		var alpha: float = sin((rise / 74.0) * PI) * 0.55
		var sway_x: float = sin(_anim_t * 1.8 + float(s_i) * 1.4) * 8.0
		draw_polyline(PackedVector2Array([
			Vector2(sx + sway_x * 0.4, sy + 20.0),
			Vector2(sx - sway_x * 0.5, sy + 10.0),
			Vector2(sx + sway_x * 0.6, sy),
		]), Color(1.0, 1.0, 1.0, alpha), 5.0, true)

	# 3 只姿态各异的水豚！
	var capy_sz: float = _get_capy_size()
	for i in range(3):
		var c: Dictionary = capybaras[i] if i < capybaras.size() else {
			"name": "水豚", "species_id": "capybara_yuzu", "mood_need": "bliss", "yuzus": 0, "happy_t": 0.0, "is_vip": false
		}
		_draw_capybara_guest(i, c, capy_sz, font)

	# 前景柔和波光水面（让水豚安稳泡在池中）
	var front_y: float = inner.position.y + inner.size.y * 0.54
	var front_h: float = maxf(0.0, inner.end.y - front_y)
	if front_h > 4.0:
		draw_rect(Rect2(Vector2(inner.position.x + 2.0, front_y), Vector2(inner.size.x - 4.0, front_h - 2.0)), Color(water_col.r, water_col.g, water_col.b, 0.42), true)
		var wave_pts := PackedVector2Array()
		for s in range(25):
			var tx: float = float(s) / 24.0
			wave_pts.append(Vector2(lerpf(inner.position.x + 6.0, inner.end.x - 6.0, tx), front_y + sin(_anim_t * 2.6 + tx * 12.0) * 3.0))
		draw_polyline(wave_pts, Color(0.94, 0.99, 1.0, 0.85), 3.0, true)

	# 名字标签置于前景水波之上，确保三只水豚名牌在任意比例下清晰一致
	for i in range(3):
		var c: Dictionary = capybaras[i] if i < capybaras.size() else {
			"name": "水豚", "species_id": "capybara_yuzu", "mood_need": "bliss", "yuzus": 0, "happy_t": 0.0, "is_vip": false
		}
		_draw_capybara_name_tag(i, c, capy_sz, font)

	# 前池漂浮柚子（可点击直接分配给正在打盹想要柚子的水豚！）
	var any_wants_yuzu := false
	for c in capybaras:
		if str(c.get("mood_need", "")) == "yuzu_stack":
			any_wants_yuzu = true
			break
	for item in _floating_yuzus:
		_draw_floating_yuzu_item(item, any_wants_yuzu)


func _draw_capybara_guest(idx: int, c: Dictionary, capy_sz: float, font: Font) -> void:
	var center: Vector2 = _get_capy_pos(idx)
	var need: String = str(c.get("mood_need", "bliss"))
	var yuzus: int = int(c.get("yuzus", 0))
	var happy_t: float = float(c.get("happy_t", 0.0))

	# 根据心愿状态呈现鲜明肢体姿态（静音+色盲均可轻松读懂！）
	var bob: float = sin(_anim_t * 2.0 + float(idx)) * 3.5
	var shiver_x: float = 0.0
	var tint := Color.WHITE
	var scale_v := Vector2.ONE
	if need == "warm_ladle":
		shiver_x = sin(_anim_t * 28.0) * 3.5 # 微微缩肩发抖
		scale_v = Vector2(0.95, 0.96)
		tint = Color(0.90, 0.95, 1.0, 1.0)
	elif need == "cool_towel":
		tint = Color(1.0, 0.88, 0.85, 1.0) # 泡热脸红
		bob = sin(_anim_t * 5.0) * 4.5
	elif need == "yuzu_stack":
		scale_v = Vector2(1.03, 0.97) # 慵懒打盹
	if happy_t > 0.0:
		bob -= absf(sin(_anim_t * 12.0)) * 7.0

	var draw_pos := center + Vector2(shiver_x, bob)

	# 池水涟漪
	draw_set_transform(center + Vector2(0.0, capy_sz * 0.25), 0.0, Vector2(1.0, 0.34))
	draw_arc(Vector2.ZERO, capy_sz * 0.48, 0.0, TAU, 24, Color(0.95, 1.0, 1.0, 0.55), 2.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var tex := _get_species_tex(str(c.get("species_id", "capybara_yuzu")))
	draw_set_transform(draw_pos, 0.0, scale_v)
	if tex != null:
		draw_texture_rect(tex, Rect2(-Vector2(capy_sz, capy_sz) * 0.5, Vector2(capy_sz, capy_sz)), false, tint)
	else:
		draw_circle(Vector2.ZERO, capy_sz * 0.30, Color("#B88152"))
		draw_arc(Vector2.ZERO, capy_sz * 0.30, 0.0, TAU, 24, OUTLINE, 3.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 头顶已分配的柚子塔
	for s_i in range(mini(yuzus, MAX_VISIBLE_STACK)):
		_draw_yuzu_fruit(_get_head_stack_pos(idx, s_i) + Vector2(shiver_x, bob), 13.5, false)

	# 心愿气泡（明确图文提示：淋暖汤 / 敷凉巾 / 叠柚子）
	if need != "bliss":
		var b_rect := _get_wish_bubble_rect(idx)
		var b_bg := Color("#E4F2FC") if need == "warm_ladle" else (Color("#FCE8E2") if need == "cool_towel" else Color("#FFF6D6"))
		var b_border := Color("#3E779E") if need == "warm_ladle" else (Color("#C95036") if need == "cool_towel" else Color("#C48A18"))
		draw_rect(b_rect, b_bg, true)
		draw_rect(b_rect, b_border, false, 3.0)
		var label_txt: String = "淋暖汤" if need == "warm_ladle" else ("敷凉巾" if need == "cool_towel" else "叠柚子")
		draw_string(font, Vector2(b_rect.position.x + 4.0, b_rect.position.y + 30.0), label_txt, HORIZONTAL_ALIGNMENT_CENTER, b_rect.size.x - 8.0, 20, OUTLINE)
	elif happy_t > 0.0 or yuzus > 0:
		for h_i in range(2):
			var rise: float = fmod(_anim_t * 28.0 + float(h_i) * 24.0, 44.0)
			draw_circle(center + Vector2(-24.0 + float(h_i) * 48.0, -capy_sz * 0.42 - rise), 6.0, Color("#F47C98", sin((rise / 44.0) * PI)))


func _draw_capybara_name_tag(idx: int, c: Dictionary, capy_sz: float, font: Font) -> void:
	var center: Vector2 = _get_capy_pos(idx)
	var yuzus: int = int(c.get("yuzus", 0))
	var name_txt := str(c.get("name", "水豚"))
	if bool(c.get("is_vip", false)):
		name_txt = "★VIP " + name_txt
	var full_tag := "%s (柚×%d)" % [name_txt, yuzus]
	var tag_w: float = clampf(_get_pool_rect().size.x * 0.29, 150.0, 268.0)
	var tag_rect := Rect2(Vector2(center.x - tag_w * 0.5, center.y + capy_sz * 0.46), Vector2(tag_w, 30.0))
	draw_rect(tag_rect, Color("#FFF9EC", 0.94), true)
	draw_rect(tag_rect, Color("#C9976B", 0.90), false, 2.0)
	draw_string(font, Vector2(tag_rect.position.x + 4.0, tag_rect.position.y + 22.0), full_tag, HORIZONTAL_ALIGNMENT_CENTER, tag_rect.size.x - 8.0, 17, OUTLINE)


func _draw_floating_yuzu_item(item: Dictionary, highlight: bool) -> void:
	var pos: Vector2 = _get_floating_yuzu_pos(item)
	var r: float = float(item["radius"])
	var ring_r: float = r * (1.20 + 0.14 * sin(_anim_t * 4.2 + float(item["phase"])))
	draw_set_transform(pos + Vector2(0.0, r * 0.42), 0.0, Vector2(1.0, 0.36))
	draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 20, Color(0.95, 1.0, 1.0, 0.78), 2.8, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_yuzu_fruit(pos, r, highlight)


func _draw_yuzu_fruit(pos: Vector2, r: float, glow: bool) -> void:
	if glow:
		draw_circle(pos, r * 1.32, Color("#FFE787", 0.38))
	draw_circle(pos, r, Color("#F7C43E"))
	draw_arc(pos, r, 0.0, TAU, 20, OUTLINE, 3.2, true)
	draw_circle(pos + Vector2(-r * 0.30, -r * 0.26), r * 0.22, Color("#FFF7C8", 0.85))
	var leaf_pts := PackedVector2Array([
		pos + Vector2(0.0, -r * 0.86),
		pos + Vector2(r * 0.56, -r * 1.20),
		pos + Vector2(r * 0.68, -r * 0.70),
	])
	draw_colored_polygon(leaf_pts, Color("#6FB86B"))
	draw_polyline(leaf_pts + PackedVector2Array([leaf_pts[0]]), OUTLINE, 2.4, true)
