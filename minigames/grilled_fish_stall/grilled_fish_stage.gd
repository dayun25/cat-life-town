extends Control

## 炙烤小鱼干摊手绘动态舞台（P2-05/P1-11/P2-06/P3-08）
## 绘制暖绘本炭火烤架、火焰与厨烟粒子、4 格可点击烤位（含翻面抛起动画、熟度与焦糊倒计时条）
## 以及柜台后排队的 3 位小猫顾客（含 VIP 评审金冠演出与海滨鱼干节灯笼）。

signal slot_clicked(slot_idx: int)
signal customer_clicked(cust_idx: int)

const OUTLINE := Color("#4A3525")

var slots_data: Array[Dictionary] = []
var customers_data: Array[Dictionary] = []
var is_festival: bool = false
var is_vip: bool = false
var shop_level: int = 1
var combo_count: int = 0

var _anim_t: float = 0.0
var _flip_anims: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _serve_flash: Array[float] = [0.0, 0.0, 0.0]
var _sparks: Array[Dictionary] = [] # {pos, vel, life, max_life, col, r}
var _smokes: Array[Dictionary] = [] # {pos, vel, life, max_life, r, dark}
var _pop_texts: Array[Dictionary] = [] # {pos, text, life, max_life, col}
var _tex_cache: Dictionary = {}
var _smoke_cd: float = 0.0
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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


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


func trigger_flip_anim(slot_idx: int) -> void:
	if slot_idx >= 0 and slot_idx < _flip_anims.size():
		_flip_anims[slot_idx] = 0.36
		var rect := _get_slot_rect(slot_idx)
		_emit_sparks(rect.get_center(), Color("#FFE275"), 8)


func trigger_season_sparkle(slot_idx: int, col: Color) -> void:
	if slot_idx >= 0 and slot_idx < 4:
		var rect := _get_slot_rect(slot_idx)
		_emit_sparks(rect.get_center(), col, 10)


func trigger_serve_effect(cust_idx: int, slot_idx: int, popup_text: String) -> void:
	if cust_idx >= 0 and cust_idx < _serve_flash.size():
		_serve_flash[cust_idx] = 1.0
	var pos := _get_slot_rect(slot_idx).get_center() if (slot_idx >= 0 and slot_idx < 4) else Vector2(size.x * 0.5, size.y * 0.55)
	_emit_sparks(pos, Color("#FFD654"), 12)
	_pop_texts.append({
		"pos": pos + Vector2(0.0, -24.0),
		"text": popup_text,
		"life": 0.95,
		"max_life": 0.95,
		"col": Color("#C24D18"),
	})


func _emit_sparks(center: Vector2, col: Color, count: int) -> void:
	for _i in range(count):
		if _sparks.size() > 48:
			_sparks.remove_at(0)
		var ang := randf() * TAU
		var spd := randf_range(50.0, 145.0)
		_sparks.append({
			"pos": center + Vector2(randf_range(-16.0, 16.0), randf_range(-12.0, 12.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd + Vector2(0.0, -35.0),
			"life": randf_range(0.32, 0.62),
			"max_life": 0.62,
			"col": col,
			"r": randf_range(3.5, 6.5),
		})


func _process(delta: float) -> void:
	if _is_suspended():
		return
	_anim_t += delta
	for i in range(_flip_anims.size()):
		if _flip_anims[i] > 0.0:
			_flip_anims[i] = maxf(0.0, _flip_anims[i] - delta)
	for i in range(_serve_flash.size()):
		if _serve_flash[i] > 0.0:
			_serve_flash[i] = maxf(0.0, _serve_flash[i] - delta)

	_smoke_cd -= delta
	if _smoke_cd <= 0.0 and size.x > 40.0:
		_smoke_cd = 0.22
		for i in range(mini(slots_data.size(), 4)):
			var st: int = int(slots_data[i].get("state", 0))
			if st >= 2: # COOK_A..BURNT
				var r := _get_slot_rect(i)
				var is_burnt: bool = (st == 7)
				if _smokes.size() > 32:
					_smokes.remove_at(0)
				_smokes.append({
					"pos": r.get_center() + Vector2(randf_range(-24.0, 24.0), -10.0),
					"vel": Vector2(randf_range(-12.0, 12.0), randf_range(-46.0, -24.0)),
					"life": randf_range(0.55, 0.95),
					"max_life": 0.95,
					"r": randf_range(9.0, 18.0) if not is_burnt else randf_range(14.0, 24.0),
					"dark": is_burnt,
				})

	for i in range(_sparks.size() - 1, -1, -1):
		var s: Dictionary = _sparks[i]
		s["life"] = float(s["life"]) - delta
		if float(s["life"]) <= 0.0:
			_sparks.remove_at(i)
		else:
			s["pos"] = (s["pos"] as Vector2) + (s["vel"] as Vector2) * delta
			s["vel"] = (s["vel"] as Vector2) * 0.93

	for i in range(_smokes.size() - 1, -1, -1):
		var sm: Dictionary = _smokes[i]
		sm["life"] = float(sm["life"]) - delta
		if float(sm["life"]) <= 0.0:
			_smokes.remove_at(i)
		else:
			sm["pos"] = (sm["pos"] as Vector2) + (sm["vel"] as Vector2) * delta
			sm["r"] = float(sm["r"]) + 8.0 * delta

	for i in range(_pop_texts.size() - 1, -1, -1):
		var pt: Dictionary = _pop_texts[i]
		pt["life"] = float(pt["life"]) - delta
		if float(pt["life"]) <= 0.0:
			_pop_texts.remove_at(i)
		else:
			pt["pos"] = (pt["pos"] as Vector2) + Vector2(0.0, -38.0 * delta)

	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _is_suspended() or MiniGameHelper.is_emulated_mouse(event):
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

	for i in range(4):
		if _get_slot_rect(i).has_point(tap_pos):
			accept_event()
			slot_clicked.emit(i)
			return

	for c_i in range(3):
		if _get_customer_card_rect(c_i).has_point(tap_pos):
			accept_event()
			customer_clicked.emit(c_i)
			return


func _get_counter_y() -> float:
	return size.y * 0.40


func _get_customer_card_rect(idx: int) -> Rect2:
	var pad_x: float = clampf(size.x * 0.03, 10.0, 24.0)
	var gap: float = clampf(size.x * 0.02, 8.0, 16.0)
	var card_w: float = (size.x - pad_x * 2.0 - gap * 2.0) / 3.0
	var top_y: float = clampf(size.y * 0.075, 28.0, 58.0)
	var card_h: float = maxf(96.0, _get_counter_y() - top_y - 10.0)
	return Rect2(Vector2(pad_x + float(idx) * (card_w + gap), top_y), Vector2(card_w, card_h))


func _get_grill_bed_rect() -> Rect2:
	var pad_x: float = clampf(size.x * 0.04, 14.0, 32.0)
	var top_y: float = _get_counter_y() + 14.0
	var h: float = maxf(140.0, size.y - top_y - 14.0)
	return Rect2(Vector2(pad_x, top_y), Vector2(size.x - pad_x * 2.0, h))


func _get_slot_rect(idx: int) -> Rect2:
	var bed := _get_grill_bed_rect().grow(-14.0)
	var gap_x: float = clampf(bed.size.x * 0.03, 10.0, 20.0)
	var gap_y: float = clampf(bed.size.y * 0.04, 10.0, 18.0)
	var col: int = idx % 2
	var row: int = idx / 2
	var sw: float = (bed.size.x - gap_x) * 0.5
	var sh: float = (bed.size.y - gap_y) * 0.5
	return Rect2(
		Vector2(bed.position.x + float(col) * (sw + gap_x), bed.position.y + float(row) * (sh + gap_y)),
		Vector2(sw, sh)
	)


func _draw() -> void:
	if size.x < 24.0 or size.y < 24.0:
		return

	var font: Font = MiniGameHelper.get_stage_font(self)

	# 1. 暖木小摊背景与红白遮阳棚
	draw_rect(Rect2(Vector2.ZERO, size), Color("#FFF6E6"), true)
	var awning_h: float = clampf(size.y * 0.065, 24.0, 48.0)
	var stripes: int = 10
	var sw: float = size.x / float(stripes)
	for i in range(stripes):
		var col := Color("#D86C42") if i % 2 == 0 else Color("#FFF3DC")
		draw_rect(Rect2(Vector2(float(i) * sw, 0.0), Vector2(sw + 1.0, awning_h)), col, true)
		draw_circle(Vector2((float(i) + 0.5) * sw, awning_h), sw * 0.36, col)
	draw_line(Vector2(0.0, awning_h), Vector2(size.x, awning_h), OUTLINE, 3.0)

	# 海滨鱼干节暖金灯笼装饰
	if is_festival:
		for l_i in range(4):
			var lx: float = size.x * (0.14 + float(l_i) * 0.24)
			var ly: float = awning_h + 14.0 + sin(_anim_t * 2.5 + float(l_i)) * 2.5
			draw_circle(Vector2(lx, ly), 13.0, Color("#FF7448"))
			draw_arc(Vector2(lx, ly), 13.0, 0.0, TAU, 16, OUTLINE, 2.5, true)
			draw_circle(Vector2(lx, ly), 6.0, Color("#FFE47A", 0.8))

	# 2. 暖木柜台分界
	var cy := _get_counter_y()
	draw_rect(Rect2(Vector2(0.0, cy), Vector2(size.x, size.y - cy)), Color("#E9CEA9"), true)
	draw_rect(Rect2(Vector2(0.0, cy), Vector2(size.x, 12.0)), Color("#D3AD7E"), true)
	draw_line(Vector2(0.0, cy), Vector2(size.x, cy), OUTLINE, 3.5)

	# 3. 顾客区（3 位排队小猫，含 VIP 金冠）
	_draw_customers(font)

	# 4. 炭火大烤炉底床与跃动火苗
	var bed := _get_grill_bed_rect()
	draw_rect(Rect2(bed.position + Vector2(3.0, 6.0), bed.size), Color("#4A3525", 0.18), true)
	draw_rect(bed, Color("#6D4E3D"), true)
	draw_rect(bed, OUTLINE, false, 4.0)
	var inner_bed := bed.grow(-10.0)
	draw_rect(inner_bed, Color("#4A3229"), true)

	# 炉底跳动红炭与火苗
	for f_i in range(8):
		var fx: float = inner_bed.position.x + inner_bed.size.x * (float(f_i) + 0.5) / 8.0
		var fy: float = inner_bed.end.y - 10.0
		var glow := 0.55 + 0.35 * sin(_anim_t * 5.2 + float(f_i) * 1.1)
		draw_circle(Vector2(fx, fy), 16.0, Color("#FF6E35", glow * 0.45))
		var fh: float = 16.0 + 12.0 * absf(sin(_anim_t * 7.5 + float(f_i) * 1.7))
		draw_colored_polygon(PackedVector2Array([
			Vector2(fx - 12.0, fy),
			Vector2(fx + sin(_anim_t * 9.0 + float(f_i)) * 5.0, fy - fh),
			Vector2(fx + 12.0, fy),
		]), Color("#FFA838", 0.65))

	# 5. 4 格独立炭烤网位
	for idx in range(4):
		var sdata: Dictionary = slots_data[idx] if idx < slots_data.size() else {"state": 0}
		_draw_grill_slot(idx, sdata, font)

	# 6. 厨烟、星火与飘字
	for sm in _smokes:
		var a: float = clampf(float(sm["life"]) / maxf(0.01, float(sm["max_life"])), 0.0, 1.0)
		var scol := Color("#3E3530", a * 0.55) if bool(sm["dark"]) else Color("#FFF8EE", a * 0.48)
		draw_circle(sm["pos"] as Vector2, float(sm["r"]), scol)

	for sp in _sparks:
		var a: float = clampf(float(sp["life"]) / maxf(0.01, float(sp["max_life"])), 0.0, 1.0)
		var col: Color = sp["col"] as Color
		col.a = a
		draw_circle(sp["pos"] as Vector2, float(sp["r"]) * (0.4 + 0.6 * a), col)

	for pt in _pop_texts:
		var a: float = clampf(float(pt["life"]) / maxf(0.01, float(pt["max_life"])), 0.0, 1.0)
		var col: Color = pt["col"] as Color
		col.a = a
		var p: Vector2 = pt["pos"] as Vector2
		draw_string(font, p - Vector2(90.0, 0.0), str(pt["text"]), HORIZONTAL_ALIGNMENT_CENTER, 180.0, 24, col)


func _draw_customers(font: Font) -> void:
	for i in range(3):
		var rect := _get_customer_card_rect(i)
		var c: Dictionary = customers_data[i] if i < customers_data.size() else {"active": false}
		var active: bool = bool(c.get("active", false))
		var cust_is_vip: bool = bool(c.get("is_vip", false))
		var featured: bool = bool(c.get("is_featured", false))
		var out_of_stock: bool = bool(c.get("out_of_stock", false))

		var bg_col := Color("#FFF9EE", 0.96)
		var border_col := OUTLINE
		if cust_is_vip and active:
			bg_col = Color("#FFF4CE", 0.98)
			border_col = Color("#C98314")
		elif not active:
			bg_col = Color("#F5E8D5", 0.72)
		draw_rect(rect, bg_col, true)
		draw_rect(rect, border_col, false, 3.5 if cust_is_vip else 2.5)

		if not active:
			draw_string(font, Vector2(rect.position.x + 4.0, rect.get_center().y + 6.0), "等待下一位顾客...", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8.0, 18, Color("#8A7058"))
			continue

		var sp_id: String = str(c.get("species_id", "cat_orange"))
		var tex := _get_species_tex(sp_id)
		var icon_sz: float = clampf(minf(rect.size.x * 0.56, rect.size.y * 0.44), 56.0, 148.0)
		var bounce: float = sin(_anim_t * 3.0 + float(i) * 1.3) * 2.5
		if _serve_flash[i] > 0.0:
			bounce = -absf(sin(_anim_t * 16.0)) * 10.0
		var content_h: float = icon_sz + (78.0 if out_of_stock else 56.0)
		var safe_top: float = maxf(rect.position.y + 12.0, 114.0 if rect.size.y > 260.0 else rect.position.y + 8.0)
		var usable_h: float = maxf(content_h, (rect.end.y - 24.0) - safe_top)
		var av_center := Vector2(rect.get_center().x, safe_top + (usable_h - content_h) * 0.5 + icon_sz * 0.5 + bounce)
		if tex != null:
			draw_texture_rect(tex, Rect2(av_center - Vector2(icon_sz * 0.5, icon_sz * 0.5), Vector2(icon_sz, icon_sz)), false)
		else:
			draw_circle(av_center, icon_sz * 0.36, Color("#F2A65A"))

		if cust_is_vip:
			# VIP 金皇冠徽章
			var cr := av_center + Vector2(0.0, -icon_sz * 0.48)
			draw_colored_polygon(PackedVector2Array([
				cr + Vector2(-14, 6), cr + Vector2(-12, -8), cr + Vector2(-4, 0),
				cr + Vector2(0, -11), cr + Vector2(4, 0), cr + Vector2(12, -8), cr + Vector2(14, 6)
			]), Color("#FFD147"))
			draw_polyline(PackedVector2Array([
				cr + Vector2(-14, 6), cr + Vector2(-12, -8), cr + Vector2(-4, 0),
				cr + Vector2(0, -11), cr + Vector2(4, 0), cr + Vector2(12, -8), cr + Vector2(14, 6), cr + Vector2(-14, 6)
			]), OUTLINE, 2.0, true)

		var name_str: String = str(c.get("name", "小猫"))
		if cust_is_vip:
			name_str = "★VIP " + name_str
		var order_str: String = str(c.get("order_label", "原味烤鱼"))
		if featured:
			order_str = "招牌·" + order_str

		var text_y: float = av_center.y + icon_sz * 0.50 + 22.0
		draw_string(font, Vector2(rect.position.x + 6.0, text_y), name_str, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 12.0, 20, Color("#8A4E10") if cust_is_vip else OUTLINE)
		var ord_col := Color("#B83B3B") if out_of_stock else Color("#B54B1F")
		draw_string(font, Vector2(rect.position.x + 6.0, text_y + 26.0), order_str, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 12.0, 21, ord_col)
		if out_of_stock:
			draw_string(font, Vector2(rect.position.x + 6.0, text_y + 48.0), "点此换单", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 12.0, 18, Color("#B83B3B"))

		# 耐心条（色盲友好：低耐心带闪烁边框）
		var pat: float = float(c.get("patience", 10.0))
		var max_pat: float = maxf(1.0, float(c.get("max_patience", 17.0)))
		var ratio: float = clampf(pat / max_pat, 0.0, 1.0)
		var bar_rect := Rect2(Vector2(rect.position.x + 10.0, rect.end.y - 18.0), Vector2(rect.size.x - 20.0, 11.0))
		draw_rect(bar_rect, Color("#E5D5BC"), true)
		var p_col := Color("#4B9C6B") if ratio > 0.45 else (Color("#E5A235") if ratio > 0.22 else Color("#D1443A"))
		draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * ratio, bar_rect.size.y)), p_col, true)
		draw_rect(bar_rect, OUTLINE, false, 1.8)


func _draw_grill_slot(idx: int, s: Dictionary, font: Font) -> void:
	var rect := _get_slot_rect(idx)
	var state: int = int(s.get("state", 0))
	var fish_kind: String = str(s.get("fish_kind", "fish_common"))
	var seasoning: String = str(s.get("seasoning", "plain"))
	var cook_ratio: float = clampf(float(s.get("cook_ratio", 0.0)), 0.0, 1.0)
	var safe_ratio: float = clampf(float(s.get("safe_ratio", 1.0)), 0.0, 1.0)

	# 烤位铁网底板
	var bg := Color("#5D4438") if state != 0 else Color("#4A3A32", 0.72)
	if state == 3: # FLIP_READY
		bg = Color("#876335")
	elif state == 5 or state == 6: # READY
		bg = Color("#5A784B") if safe_ratio > 0.32 else Color("#8F4E34")
	elif state == 7: # BURNT
		bg = Color("#3A3230")
	draw_rect(rect, bg, true)

	# 铁丝烤格线
	var grates: int = 4
	for g in range(1, grates):
		var gy: float = rect.position.y + rect.size.y * (float(g) / float(grates))
		draw_line(Vector2(rect.position.x + 6.0, gy), Vector2(rect.end.x - 6.0, gy), Color("#2E2019", 0.65), 3.0)

	var border_col := Color("#FFE07A") if (state == 3 or state == 5 or state == 6) else OUTLINE
	draw_rect(rect, border_col, false, 3.5 if border_col != OUTLINE else 2.5)

	# 烤位编号标
	draw_string(font, rect.position + Vector2(12.0, 28.0), "#%d" % (idx + 1), HORIZONTAL_ALIGNMENT_LEFT, 48.0, 20, Color("#FFF3DC", 0.85))

	var center := rect.get_center() + Vector2(0.0, -8.0)
	var flip_t: float = _flip_anims[idx]
	var flip_lift: float = sin((flip_t / 0.36) * PI) * 28.0 if flip_t > 0.0 else 0.0
	var flip_sy: float = cos((flip_t / 0.36) * PI) if flip_t > 0.0 else 1.0
	if absf(flip_sy) < 0.25:
		flip_sy = 0.25

	var status_text: String = ""
	var sub_text: String = ""
	var bar_ratio: float = 0.0
	var bar_col := Color("#F4B844")

	match state:
		0: # LOCKED
			var unlock_lv: int = 2 if idx == 2 else 3
			status_text = "🔒 Lv.%d 解锁烤位" % unlock_lv
			sub_text = "升级店铺扩大炉位"
		1: # EMPTY
			status_text = "空烤网"
			sub_text = "点击放鲜鱼上炉"
		2: # COOK_A
			_draw_fish_on_grate(center - Vector2(0.0, flip_lift), rect.size, fish_kind, "plain", 0.25 + cook_ratio * 0.25, flip_sy, false)
			status_text = "A 面滋滋烤制..."
			bar_ratio = cook_ratio
			bar_col = Color("#F4B844")
		3: # FLIP_READY
			_draw_fish_on_grate(center - Vector2(0.0, flip_lift), rect.size, fish_kind, "plain", 0.60, flip_sy, false)
			status_text = "★ 金黄！点击翻面 ★" if safe_ratio > 0.35 else "⚠ 快焦啦！速翻面！"
			bar_ratio = safe_ratio
			bar_col = Color("#72D687") if safe_ratio > 0.35 else Color("#E8523F")
		4: # COOK_B
			_draw_fish_on_grate(center - Vector2(0.0, flip_lift), rect.size, fish_kind, "plain", 0.65 + cook_ratio * 0.30, flip_sy, false)
			status_text = "B 面锁汁中..."
			bar_ratio = cook_ratio
			bar_col = Color("#F59B38")
		5, 6: # READY_PLAIN / READY_SEASONED
			_draw_fish_on_grate(center - Vector2(0.0, flip_lift), rect.size, fish_kind, seasoning, 1.0, flip_sy, false)
			var label_map: Dictionary = {
				"plain": "原味熟透！点此出餐",
				"seaweed": "海苔秘制！点此出餐",
				"honey_yuzu": "蜜柚烤串！点此出餐",
				"salmon_gold": "黄金三文鱼！点此出餐",
			}
			status_text = str(label_map.get(seasoning, "熟透！点此出餐"))
			if safe_ratio <= 0.32:
				status_text = "⚠ 快焦！" + status_text
			bar_ratio = safe_ratio
			bar_col = Color("#62D489") if safe_ratio > 0.32 else Color("#E8523F")
		7: # BURNT
			_draw_fish_on_grate(center, rect.size, fish_kind, "plain", 1.0, 1.0, true)
			status_text = "✖ 烤焦冒烟！"
			sub_text = "点击清理空出烤网"
			bar_ratio = 0.0

	var label_y: float = rect.end.y - 42.0 if not sub_text.is_empty() else rect.end.y - 36.0
	draw_string(font, Vector2(rect.position.x + 6.0, label_y), status_text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 12.0, 23, Color("#FFF8EC"))
	if not sub_text.is_empty():
		draw_string(font, Vector2(rect.position.x + 6.0, label_y + 26.0), sub_text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 12.0, 19, Color("#E7D2B8"))
	elif state >= 2 and state <= 6:
		var bar_r := Rect2(Vector2(rect.position.x + 14.0, rect.end.y - 22.0), Vector2(rect.size.x - 28.0, 14.0))
		draw_rect(bar_r, Color("#2E2019", 0.75), true)
		draw_rect(Rect2(bar_r.position, Vector2(bar_r.size.x * bar_ratio, bar_r.size.y)), bar_col, true)
		draw_rect(bar_r, Color("#FFF8EC", 0.8), false, 1.8)


func _draw_fish_on_grate(center: Vector2, slot_sz: Vector2, fish_kind: String, seasoning: String, cook_t: float, sy: float, is_burnt: bool) -> void:
	var tex_path: String = "res://assets/textures/food/food_salmon.png" if fish_kind == "salmon" else "res://assets/textures/food/fish_grilled_gold.png"
	var tex := _get_tex(tex_path)
	var sz: float = clampf(minf(slot_sz.x * 0.48, slot_sz.y * 0.56), 62.0, 126.0)
	var tint := Color.WHITE
	if is_burnt:
		tint = Color(0.28, 0.24, 0.22, 1.0)
	elif cook_t < 0.5:
		tint = Color(0.86, 0.92, 0.98, 1.0)
	elif cook_t < 0.85:
		tint = Color(1.0, 0.95, 0.80, 1.0)
	else:
		tint = Color(1.0, 0.92, 0.72, 1.0)

	var sizzle_x: float = sin(_anim_t * 28.0) * 1.4 if not is_burnt else 0.0
	draw_set_transform(center + Vector2(sizzle_x, 0.0), 0.0, Vector2(1.0, sy))
	if tex != null:
		draw_texture_rect(tex, Rect2(-Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, tint)
	else:
		draw_circle(Vector2.ZERO, sz * 0.32, tint)

	# 调味视觉覆盖（海苔碎 / 蜜柚金光 / 三文鱼酥金星）
	if not is_burnt:
		if seasoning == "seaweed":
			for k in range(6):
				var sx := -22.0 + float(k) * 8.5
				var sy_p := -6.0 + float(k % 2) * 12.0
				draw_rect(Rect2(Vector2(sx, sy_p), Vector2(7.0, 7.0)), Color("#2D6B44"), true)
		elif seasoning == "honey_yuzu":
			draw_circle(Vector2.ZERO, sz * 0.28, Color("#FFD954", 0.34))
			draw_circle(Vector2(14.0, -10.0), 9.0, Color("#F7C43E"))
			draw_arc(Vector2(14.0, -10.0), 9.0, 0.0, TAU, 12, OUTLINE, 2.0, true)
		elif seasoning == "salmon_gold":
			draw_circle(Vector2.ZERO, sz * 0.30, Color("#FFE278", 0.32))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
