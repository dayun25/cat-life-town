extends Control

## 汪汪大骨头烧烤摊可视化舞台（P2-05/P3-01/P3-08）
## 特色：柯基/柴犬/真实贴图串门大橘（含 VIP 金冠）+ 炭火大烤架 + 熟度偏好温度条 + 刷酱节拍光环

const OUTLINE := Color("#4A3525")

var heat: float = 22.0 # 0..100 炭火活力
var bone_progress: Array[float] = [0.0, 0.0, 0.0] # 0..100 熟度
var bone_done: Array[bool] = [false, false, false]
var bone_glaze_layers: Array[int] = [0, 0, 0]
var bone_glazed_flash: Array[float] = [0.0, 0.0, 0.0]
var active_bone_idx: int = 0
var is_fanning: bool = false
var glaze_rhythm_good: bool = false
var glaze_rhythm_phase: float = 0.0
var is_festival: bool = false

var guests_info: Array[Dictionary] = [] # [{name, species_id, recipe_name, pref_label, target_min, target_max, is_vip, is_featured}]

var _anim_t: float = 0.0
var _puff_timer: float = 0.0
var _flip_timer: float = 0.0
var _serve_flash: Array[float] = [0.0, 0.0, 0.0]
var _pop_texts: Array[Dictionary] = []
var _tex_cache: Dictionary = {}
var _app_paused: bool = false
var _window_unfocused: bool = false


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


func trigger_fan_puff() -> void:
	_puff_timer = 0.35


func trigger_flip_anim() -> void:
	_flip_timer = 0.34


func trigger_glaze_flash(idx: int, popup: String = "") -> void:
	if idx >= 0 and idx < bone_glazed_flash.size():
		bone_glazed_flash[idx] = 0.85
	if not popup.is_empty():
		var cx := size.x * (0.20 + float(idx) * 0.30)
		_pop_texts.append({
			"pos": Vector2(cx, size.y * 0.50),
			"text": popup,
			"life": 0.9,
			"max_life": 0.9,
			"col": Color("#B8660C"),
		})


func trigger_serve_celebration(idx: int, popup: String = "") -> void:
	if idx >= 0 and idx < _serve_flash.size():
		_serve_flash[idx] = 1.6
	if not popup.is_empty():
		var cx := size.x * (0.22 + float(idx) * 0.28)
		_pop_texts.append({
			"pos": Vector2(cx, size.y * 0.26),
			"text": popup,
			"life": 1.05,
			"max_life": 1.05,
			"col": Color("#C2441E"),
		})


func _process(delta: float) -> void:
	if _app_paused or _window_unfocused:
		return
	_anim_t += delta
	if _puff_timer > 0.0:
		_puff_timer = maxf(0.0, _puff_timer - delta)
	if _flip_timer > 0.0:
		_flip_timer = maxf(0.0, _flip_timer - delta)
	for i in range(3):
		if bone_glazed_flash[i] > 0.0:
			bone_glazed_flash[i] = maxf(0.0, bone_glazed_flash[i] - delta)
		if _serve_flash[i] > 0.0:
			_serve_flash[i] = maxf(0.0, _serve_flash[i] - delta)
	for i in range(_pop_texts.size() - 1, -1, -1):
		var pt: Dictionary = _pop_texts[i]
		pt["life"] = float(pt["life"]) - delta
		if float(pt["life"]) <= 0.0:
			_pop_texts.remove_at(i)
		else:
			pt["pos"] = (pt["pos"] as Vector2) + Vector2(0.0, -36.0 * delta)
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 24.0 or h < 24.0:
		return

	var font: Font = MiniGameHelper.get_stage_font(self)

	# 1. 暖奶油墙面 + 顶部红白遮阳篷
	draw_rect(Rect2(Vector2.ZERO, size), Color("#FFF6E5"), true)
	var awning_h: float = clampf(h * 0.068, 22.0, 48.0)
	var stripe_count: int = 10
	var stripe_w: float = w / float(stripe_count)
	for s in range(stripe_count):
		var col := Color("#DC6B45") if s % 2 == 0 else Color("#FFF4DF")
		draw_rect(Rect2(Vector2(float(s) * stripe_w, 0.0), Vector2(stripe_w + 1.0, awning_h)), col, true)
		draw_circle(Vector2((float(s) + 0.5) * stripe_w, awning_h), stripe_w * 0.38, col)
	draw_line(Vector2(0.0, awning_h), Vector2(w, awning_h), OUTLINE, 3.0)

	if is_festival:
		for l_i in range(4):
			var lx: float = w * (0.14 + float(l_i) * 0.24)
			var ly: float = awning_h + 12.0 + sin(_anim_t * 2.5 + float(l_i)) * 2.0
			draw_circle(Vector2(lx, ly), 11.0, Color("#FF7448"))
			draw_arc(Vector2(lx, ly), 11.0, 0.0, TAU, 14, OUTLINE, 2.2, true)

	# 2. 木质柜台分界
	var counter_y: float = h * 0.39
	draw_rect(Rect2(Vector2(0.0, counter_y), Vector2(w, h - counter_y)), Color("#EED7B7"), true)
	draw_line(Vector2(0.0, counter_y), Vector2(w, counter_y), OUTLINE, 3.5)

	# 3. 3 位跨区顾客（柯基、柴犬、真实贴图串门大橘 / VIP）
	_draw_customers(w, awning_h, counter_y, font)

	# 4. 中央炭火烧烤炉 + 3 份菜品 + 刷酱节拍环
	var grill_rect := Rect2(Vector2(w * 0.06, h * 0.43), Vector2(w * 0.88, h * 0.37))
	_draw_charcoal_grill(grill_rect, font)

	# 5. 底部：当前菜品的【熟度偏好仪】（替代旧双控温条，显示该顾客专属目标熟度区间！）
	var gauge_rect := Rect2(Vector2(w * 0.07, h * 0.855), Vector2(w * 0.86, clampf(h * 0.095, 36.0, 56.0)))
	_draw_doneness_gauge(gauge_rect, font)

	# 6. 飘字
	for pt in _pop_texts:
		var a: float = clampf(float(pt["life"]) / maxf(0.01, float(pt["max_life"])), 0.0, 1.0)
		var col: Color = pt["col"] as Color
		col.a = a
		var p: Vector2 = pt["pos"] as Vector2
		draw_string(font, p - Vector2(100.0, 0.0), str(pt["text"]), HORIZONTAL_ALIGNMENT_CENTER, 200.0, 22, col)


func _draw_customers(w: float, awning_h: float, counter_y: float, font: Font) -> void:
	var xs: Array[float] = [w * 0.18, w * 0.50, w * 0.82]
	var card_w: float = w * 0.30
	var avail_h: float = maxf(140.0, counter_y - awning_h - 24.0)
	var card_h: float = clampf(avail_h * 0.84, 150.0, 310.0)
	var card_top: float = counter_y - card_h - 10.0
	var sprite_sz: float = clampf(minf(card_w * 0.58, card_h * 0.56), 72.0, 154.0)

	for i in range(3):
		var g: Dictionary = guests_info[i] if i < guests_info.size() else {
			"name": "顾客", "species_id": "cat_orange", "recipe_name": "炭烤大骨",
			"pref_label": "八分多汁", "target_min": 60.0, "target_max": 85.0, "is_vip": false
		}
		var cx: float = xs[i]
		var is_active: bool = (i == active_bone_idx and not bone_done[i])
		var bounce: float = 0.0
		if bone_done[i] or _serve_flash[i] > 0.0:
			bounce = -absf(sin(_anim_t * 10.0 + float(i))) * 11.0
		elif is_active:
			bounce = -absf(sin(_anim_t * 5.0)) * 5.0
		else:
			bounce = sin(_anim_t * 2.5 + float(i) * 1.4) * 2.5

		# 当前焦点顾客高亮托卡（紧贴顾客区域，不在长竖屏上拉成过长空框）
		if is_active:
			var hi := Rect2(Vector2(cx - card_w * 0.49, card_top), Vector2(card_w * 0.98, card_h))
			draw_rect(hi, Color("#FFF9E2", 0.86), true)
			draw_rect(hi, Color("#D9822B"), false, 3.5)

		var text_block_h: float = 64.0
		var sprite_bottom_y: float = counter_y - text_block_h + bounce
		var base := Vector2(cx, sprite_bottom_y)
		var sp_id: String = str(g.get("species_id", "cat_orange"))
		var tex: Texture2D = _get_species_tex(sp_id)

		if tex != null:
			var rect := Rect2(base + Vector2(-sprite_sz * 0.5, -sprite_sz), Vector2(sprite_sz, sprite_sz))
			draw_texture_rect(tex, rect, false)
		else:
			draw_circle(base + Vector2(0.0, -sprite_sz * 0.45), sprite_sz * 0.34, Color("#F2A65A"))
			draw_arc(base + Vector2(0.0, -sprite_sz * 0.45), sprite_sz * 0.34, 0.0, TAU, 24, OUTLINE, 3.0, true)

		if bool(g.get("is_vip", false)):
			var cr := base + Vector2(0.0, -sprite_sz - 2.0)
			draw_colored_polygon(PackedVector2Array([
				cr + Vector2(-15, 6), cr + Vector2(-12, -8), cr + Vector2(-4, 0),
				cr + Vector2(0, -12), cr + Vector2(4, 0), cr + Vector2(12, -8), cr + Vector2(15, 6)
			]), Color("#FFD147"))
			draw_polyline(PackedVector2Array([
				cr + Vector2(-15, 6), cr + Vector2(-12, -8), cr + Vector2(-4, 0),
				cr + Vector2(0, -12), cr + Vector2(4, 0), cr + Vector2(12, -8), cr + Vector2(15, 6), cr + Vector2(-15, 6)
			]), OUTLINE, 2.0, true)

		# 顾客标签 + 熟度偏好文字（与柜台黑线留足安全距离）
		var title_line := str(g.get("name", "小伙伴"))
		if bool(g.get("is_vip", false)):
			title_line = "★VIP " + title_line
		var pref_line := "✓ 已满足" if bone_done[i] else "%s · %s" % [str(g.get("recipe_name", "烤骨")), str(g.get("pref_label", ""))]
		draw_string(font, Vector2(cx - card_w * 0.48, counter_y - 40.0), title_line, HORIZONTAL_ALIGNMENT_CENTER, card_w * 0.96, 19, OUTLINE)
		draw_string(font, Vector2(cx - card_w * 0.48, counter_y - 16.0), pref_line, HORIZONTAL_ALIGNMENT_CENTER, card_w * 0.96, 18, Color("#2E7A4B") if bone_done[i] else Color("#B54B1F"))

		if bone_done[i] or _serve_flash[i] > 0.0:
			for k in range(3):
				var hy: float = -sprite_sz * 0.72 - fmod(_anim_t * 44.0 + float(k) * 18.0, 38.0)
				var hx: float = -22.0 + float(k) * 22.0
				draw_circle(base + Vector2(hx, hy), 6.0, Color("#F47C98", 0.9))


func _draw_charcoal_grill(rect: Rect2, font: Font) -> void:
	draw_rect(rect, Color("#7A5C4D"), true)
	draw_rect(rect, OUTLINE, false, 4.0)

	var inner := rect.grow(-12.0)
	var heat_ratio: float = clampf(heat / 100.0, 0.0, 1.0)
	var ember_col := Color("#4C3D36").lerp(Color("#E65C2E"), heat_ratio)
	draw_rect(inner, ember_col, true)
	draw_rect(inner, OUTLINE, false, 3.0)

	# 炭块与火苗（零扇风时炭火暗淡，一目了然！）
	var flame_cols: int = 7
	var step_x: float = inner.size.x / float(flame_cols + 1)
	for f in range(flame_cols):
		var fx: float = inner.position.x + step_x * float(f + 1)
		var base_y: float = inner.end.y - 12.0
		draw_circle(Vector2(fx, base_y), 12.0, Color("#3A2C26"))
		if heat_ratio > 0.15:
			draw_circle(Vector2(fx, base_y), 9.0, Color("#FF7A3D", heat_ratio * 0.8))
			var sway: float = sin(_anim_t * (6.0 + heat_ratio * 9.0) + float(f) * 1.3) * 7.0
			var flame_h: float = (12.0 + heat_ratio * (inner.size.y * 0.50)) * (0.85 + 0.15 * sin(_anim_t * 11.0 + float(f)))
			draw_colored_polygon(PackedVector2Array([
				Vector2(fx - 15.0, base_y - 3.0),
				Vector2(fx + sway, base_y - flame_h),
				Vector2(fx + 15.0, base_y - 3.0),
			]), Color("#FF8C3B", 0.82))
			draw_colored_polygon(PackedVector2Array([
				Vector2(fx - 7.0, base_y - 3.0),
				Vector2(fx + sway * 0.6, base_y - flame_h * 0.55),
				Vector2(fx + 7.0, base_y - 3.0),
			]), Color("#FFE270", 0.90))

	# 烤网
	var grate_top: float = inner.position.y + inner.size.y * 0.16
	var grate_bot: float = inner.end.y - inner.size.y * 0.24
	for bar_i in range(5):
		var gy: float = lerpf(grate_top, grate_bot, float(bar_i) / 4.0)
		draw_line(Vector2(inner.position.x + 6.0, gy), Vector2(inner.end.x - 6.0, gy), Color("#4A3525", 0.78), 3.5)

	# 鼓风气流
	if is_fanning or _puff_timer > 0.0:
		var alpha: float = 0.78 if is_fanning else (_puff_timer / 0.35) * 0.78
		for w_idx in range(3):
			var wy: float = inner.end.y - 22.0 - float(w_idx) * 18.0
			var shift: float = fmod(_anim_t * 220.0 + float(w_idx) * 38.0, 90.0)
			draw_line(
				Vector2(inner.position.x + 10.0 + shift, wy),
				Vector2(inner.position.x + 54.0 + shift, wy - 7.0),
				Color(1.0, 0.98, 0.88, alpha), 4.0, true
			)

	var bone_y: float = (grate_top + grate_bot) * 0.5
	var bone_xs: Array[float] = [
		inner.position.x + inner.size.x * 0.20,
		inner.position.x + inner.size.x * 0.50,
		inner.position.x + inner.size.x * 0.80,
	]
	var bone_scale: float = clampf(inner.size.x / 580.0, 0.70, 1.30)
	for i in range(3):
		var flip_lift: float = sin((_flip_timer / 0.34) * PI) * 24.0 if _flip_timer > 0.0 and i == active_bone_idx and not bone_done[i] else 0.0
		var pos := Vector2(bone_xs[i], bone_y - flip_lift)
		var g: Dictionary = guests_info[i] if i < guests_info.size() else {"target_min": 55.0, "target_max": 80.0}
		_draw_savory_bone(
			pos, bone_scale, bone_progress[i] / 100.0, bone_done[i], i == active_bone_idx,
			bone_glazed_flash[i], bone_glaze_layers[i],
			float(g.get("target_min", 55.0)) / 100.0, float(g.get("target_max", 80.0)) / 100.0, font
		)


func _draw_savory_bone(
	center: Vector2, sc: float, prog: float, done: bool, is_active: bool,
	glaze_flash: float, glaze_layers: int, t_min: float, t_max: float, font: Font
) -> void:
	var p: float = clampf(prog, 0.0, 1.0)
	var raw_col := Color("#F4DFC8")
	var mid_col := Color("#DA8345")
	var done_col := Color("#B84F24")
	var burnt_col := Color("#4A362E")
	var meat_col := raw_col.lerp(mid_col, minf(p * 1.8, 1.0)) if p < 0.55 else mid_col.lerp(done_col, minf((p - 0.55) / 0.40, 1.0))
	if p > 0.96:
		meat_col = meat_col.lerp(burnt_col, clampf((p - 0.96) / 0.04, 0.0, 1.0))
	if glaze_flash > 0.0:
		meat_col = meat_col.lerp(Color("#FFD15C"), glaze_flash * 0.55)

	var rot: float = -0.16 + (sin(_anim_t * 9.0) * 0.04 if is_active and not done and heat >= 30.0 else 0.0)
	draw_set_transform(center, rot, Vector2(sc, sc))

	# 刷酱节拍光环（当前聚焦骨头且处于可刷酱阶段时出现脉动金环！）
	if is_active and not done:
		var pulse_r: float = lerpf(78.0, 52.0, glaze_rhythm_phase)
		var ring_col := Color("#FFD44D", 0.85) if glaze_rhythm_good else Color("#FFF8EC", 0.30)
		draw_arc(Vector2.ZERO, pulse_r, 0.0, TAU, 28, ring_col, 5.0 if glaze_rhythm_good else 2.5, true)

	var bone_white := Color("#FFF6E6")
	for ep in [Vector2(-50, -13), Vector2(-50, 12), Vector2(50, -13), Vector2(50, 12)]:
		draw_circle(ep, 15.0, bone_white)
		draw_arc(ep, 15.0, 0.0, TAU, 16, OUTLINE, 3.2, true)
	draw_rect(Rect2(Vector2(-46, -10), Vector2(92, 20)), bone_white, true)
	draw_rect(Rect2(Vector2(-46, -10), Vector2(92, 20)), OUTLINE, false, 2.8)

	var meat_rect := Rect2(Vector2(-36, -22), Vector2(72, 44))
	draw_rect(meat_rect, meat_col, true)
	draw_rect(meat_rect, OUTLINE, false, 3.8)
	if p > 0.25:
		var mark_a: float = clampf((p - 0.25) / 0.5, 0.0, 0.85)
		for g in range(-1, 2):
			var gx: float = float(g) * 18.0
			draw_line(Vector2(gx - 7.0, -16.0), Vector2(gx + 7.0, 16.0), Color("#4A3525", mark_a), 3.6, true)
	if glaze_layers > 0:
		draw_line(Vector2(-22.0, -12.0), Vector2(18.0, -12.0), Color("#FFE278", 0.85), 5.0, true)

	if done:
		for s in range(3):
			var ang: float = _anim_t * 2.5 + float(s) * TAU / 3.0
			draw_circle(Vector2(cos(ang) * 42.0, sin(ang) * 30.0), 5.5, Color("#FFE47A"))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 骨头下方独立熟度条（标注该客人的目标绿区！）
	var bar_w: float = 110.0 * sc
	var bar_h: float = 13.0
	var bar_pos := center + Vector2(-bar_w * 0.5, 48.0 * sc)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color("#FFF8EC"), true)
	draw_rect(Rect2(bar_pos + Vector2(bar_w * t_min, 0.0), Vector2(bar_w * (t_max - t_min), bar_h)), Color("#A9E2B6"), true)
	var fill_col := Color("#3E9E5B") if (done or (p >= t_min and p <= t_max)) else Color("#F2A640")
	draw_rect(Rect2(bar_pos, Vector2(bar_w * p, bar_h)), fill_col, true)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), OUTLINE, false, 2.2)

	if glaze_layers > 0 and not done:
		draw_string(font, center + Vector2(-36.0, -34.0 * sc), "蜜汁×%d" % glaze_layers, HORIZONTAL_ALIGNMENT_CENTER, 72.0, 15, Color("#FFF4B8"))


func _draw_doneness_gauge(rect: Rect2, font: Font) -> void:
	var idx: int = clampi(active_bone_idx, 0, 2)
	var g: Dictionary = guests_info[idx] if idx < guests_info.size() else {"target_min": 55.0, "target_max": 80.0, "pref_label": "八分多汁"}
	var t_min: float = clampf(float(g.get("target_min", 55.0)) / 100.0, 0.1, 0.9)
	var t_max: float = clampf(float(g.get("target_max", 80.0)) / 100.0, t_min + 0.08, 0.98)
	var cur_p: float = clampf(bone_progress[idx] / 100.0, 0.0, 1.0)

	var raw_w: float = rect.size.x * t_min
	var target_w: float = rect.size.x * (t_max - t_min)
	var over_w: float = rect.size.x - raw_w - target_w

	draw_rect(Rect2(rect.position, Vector2(raw_w, rect.size.y)), Color("#E8D3B7"), true)
	draw_rect(Rect2(rect.position + Vector2(raw_w, 0.0), Vector2(target_w, rect.size.y)), Color("#6EC786"), true)
	draw_rect(Rect2(rect.position + Vector2(raw_w + target_w, 0.0), Vector2(over_w, rect.size.y)), Color("#D9624B"), true)

	draw_rect(Rect2(rect.position + Vector2(raw_w, 0.0), Vector2(target_w, rect.size.y)), Color("#FFF9E6"), false, 3.0)
	draw_rect(rect, OUTLINE, false, 3.5)

	# 清晰色盲友好文字标记（未熟 / ★目标熟度★ / 过焦）
	draw_string(font, Vector2(rect.position.x + 18.0, rect.get_center().y + 7.0), "未熟", HORIZONTAL_ALIGNMENT_LEFT, 68.0, 19, OUTLINE)
	draw_string(font, Vector2(rect.position.x + raw_w, rect.get_center().y + 7.0), "★ %s ★" % str(g.get("pref_label", "目标区")), HORIZONTAL_ALIGNMENT_CENTER, target_w, 20, OUTLINE)
	if over_w > 54.0:
		draw_string(font, Vector2(rect.end.x - 56.0, rect.get_center().y + 7.0), "过焦", HORIZONTAL_ALIGNMENT_RIGHT, 48.0, 19, Color("#FFFDF8"))

	# 顶部炭火活力小标
	draw_string(font, Vector2(rect.position.x, rect.position.y - 12.0), "炭火活力: %d%% %s" % [int(round(heat)), "(旺火炙烤!)" if heat >= 30.0 else "(偏暗，请按住鼓风!)"], HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, 19, OUTLINE)

	# 当前熟度指针
	var px: float = rect.position.x + rect.size.x * cur_p
	draw_line(Vector2(px, rect.position.y - 8.0), Vector2(px, rect.end.y + 8.0), OUTLINE, 5.5, true)
	draw_circle(Vector2(px, rect.get_center().y), 10.0, Color("#FFF8EC"))
	draw_arc(Vector2(px, rect.get_center().y), 10.0, 0.0, TAU, 16, OUTLINE, 3.2, true)
