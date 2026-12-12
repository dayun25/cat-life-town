extends Control

## 蓬松洗护屋可视化舞台
## 整改要点：
## - P1-08：接入 MiniGameHelper.load_species_texture（含 PackLoader 回退），展示红领结/金铃铛/小花瓣/皇家皇冠配饰
## - P1-11：过滤模拟鼠标事件防止移动端触控+鼠标重复输入
## - P2-05：打湿/搓泡/冲净/吹干四阶段拥有差异化手绘工具光标、水流/彩虹泡泡/芳香花瓣/暖风丝带与抖毛反馈
## - P3-07/P3-08：支持空格键盘辅助轻扫工具 + 随容器尺寸等比例缩放坐标与检测点

signal progress_updated(clean_pct: float, fluff_pct: float)
signal stage_completed(stage_index: int)

enum Stage { WET, SOAP, RINSE, DRY, ACCESSORY, DONE }

var species: SpeciesData
var current_stage: Stage = Stage.WET
var selected_accessory: String = "" # "" | "bow" | "bell" | "flower" | "crown"
var spa_theme: String = "bubble" # "bubble" | "catnip" | "sakura" | "royal"
var brush_radius_mult: float = 1.0
var is_festival: bool = false
var is_vip: bool = false

var _spots: Array[Dictionary] = [] # { offset: Vector2, wet: bool, soap: bool, rinsed: bool, dry: float }
var _bubbles: Array[Dictionary] = [] # { pos: Vector2, radius: float, alpha: float, tint: Color }
var _water_drops: Array[Dictionary] = [] # { pos: Vector2, vel: Vector2, life: float }
var _sparkles: Array[Dictionary] = [] # { pos: Vector2, life: float, col: Color }
var _petals: Array[Dictionary] = [] # { pos: Vector2, vel: Vector2, life: float, col: Color }

var _is_dragging: bool = false
var _active_touch_idx: int = -1
var _key_sweeping: bool = false
var _app_paused: bool = false
var _window_unfocused: bool = false
var _pointer_pos: Vector2 = Vector2.ZERO
var _anim_t: float = 0.0
var _shake_timer: float = 0.0
var _vibe_cd: float = 0.0
var _clean_pct: float = 0.0
var _fluff_pct: float = 0.0
var _tex_cache: Dictionary = {}

const OUTLINE := Color("#4A3525")
const SNAP_THRESHOLD: float = 0.85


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
			_is_dragging = false
			_active_touch_idx = -1
			_key_sweeping = false
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_unfocused = true
			_is_dragging = false
			_active_touch_idx = -1
			_key_sweeping = false
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_unfocused = false


func setup_stray(s_data: SpeciesData) -> void:
	species = s_data
	current_stage = Stage.WET
	selected_accessory = ""
	_clean_pct = 0.0
	_fluff_pct = 0.0
	_shake_timer = 0.0
	_is_dragging = false
	_active_touch_idx = -1
	_key_sweeping = false
	_bubbles.clear()
	_water_drops.clear()
	_sparkles.clear()
	_petals.clear()
	_init_spots()
	progress_updated.emit(0.0, 0.0)
	queue_redraw()


func set_spa_theme(theme_id: String) -> void:
	spa_theme = theme_id
	queue_redraw()


func set_key_sweeping(active: bool) -> void:
	_key_sweeping = active


func set_accessory(acc_id: String) -> void:
	selected_accessory = acc_id
	current_stage = Stage.DONE
	_spawn_sparkles(_get_cat_center(), 16, Color("#FFD24C"))
	AudioManager.vibrate(30)
	queue_redraw()


func _init_spots() -> void:
	_spots.clear()
	var offsets: Array[Vector2] = [
		Vector2(-52, -108), Vector2(0, -118), Vector2(52, -108),
		Vector2(-68, -68), Vector2(-22, -74), Vector2(24, -74), Vector2(68, -68),
		Vector2(-58, -22), Vector2(0, -28), Vector2(58, -22),
		Vector2(-74, 24), Vector2(-24, 18), Vector2(24, 18), Vector2(74, 24),
		Vector2(-42, 62), Vector2(42, 62),
	]
	for off in offsets:
		_spots.append({
			"offset": off,
			"wet": false,
			"soap": false,
			"rinsed": false,
			"dry": 0.0,
		})


func _stage_scale() -> float:
	return clampf(minf(size.x / 640.0, size.y / 680.0), 0.56, 1.15)


func _get_cat_center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.52)


func _get_spot_world_pos(spot: Dictionary) -> Vector2:
	return _get_cat_center() + (spot["offset"] as Vector2) * _stage_scale()


func _process(delta: float) -> void:
	if _is_suspended():
		return
	_anim_t += delta
	if _vibe_cd > 0.0:
		_vibe_cd -= delta
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)

	for i in range(_water_drops.size() - 1, -1, -1):
		var d: Dictionary = _water_drops[i]
		d["pos"] = (d["pos"] as Vector2) + (d["vel"] as Vector2) * delta
		var vel: Vector2 = d["vel"] as Vector2
		vel.y += 420.0 * delta
		d["vel"] = vel
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0:
			_water_drops.remove_at(i)

	for i in range(_sparkles.size() - 1, -1, -1):
		var sp: Dictionary = _sparkles[i]
		sp["pos"] = (sp["pos"] as Vector2) + Vector2(0.0, -45.0 * delta)
		sp["life"] = float(sp["life"]) - delta
		if float(sp["life"]) <= 0.0:
			_sparkles.remove_at(i)

	for i in range(_petals.size() - 1, -1, -1):
		var pt: Dictionary = _petals[i]
		pt["pos"] = (pt["pos"] as Vector2) + (pt["vel"] as Vector2) * delta
		pt["life"] = float(pt["life"]) - delta
		if float(pt["life"]) <= 0.0:
			_petals.remove_at(i)

	# 键盘按住空格辅助轻扫（无障碍支持 P3-07）
	if _key_sweeping and current_stage != Stage.ACCESSORY and current_stage != Stage.DONE:
		var target := _find_next_uncleaned_pos()
		_pointer_pos = target + Vector2(sin(_anim_t * 14.0) * 18.0, cos(_anim_t * 11.0) * 14.0)
		_apply_tool_at(_pointer_pos, delta * 1.4)
	elif _is_dragging and current_stage == Stage.DRY:
		_apply_tool_at(_pointer_pos, delta)

	queue_redraw()


func _find_next_uncleaned_pos() -> Vector2:
	for s in _spots:
		match current_stage:
			Stage.WET:
				if not bool(s["wet"]):
					return _get_spot_world_pos(s)
			Stage.SOAP:
				if not bool(s["soap"]):
					return _get_spot_world_pos(s)
			Stage.RINSE:
				if not bool(s["rinsed"]):
					return _get_spot_world_pos(s)
			Stage.DRY:
				if float(s["dry"]) < 1.0:
					return _get_spot_world_pos(s)
	return _get_cat_center()


func _gui_input(event: InputEvent) -> void:
	if _is_suspended() or MiniGameHelper.is_emulated_mouse(event):
		return
	if current_stage == Stage.ACCESSORY or current_stage == Stage.DONE:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_dragging = mb.pressed
			_pointer_pos = mb.position
			if mb.pressed:
				_apply_tool_at(mb.position, 0.08)
	elif event is InputEventMouseMotion and _is_dragging:
		var mm := event as InputEventMouseMotion
		_pointer_pos = mm.position
		_apply_tool_at(mm.position, 0.05)
	elif event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _active_touch_idx == -1 or _active_touch_idx == t.index:
				_active_touch_idx = t.index
				_is_dragging = true
				_pointer_pos = t.position
				_apply_tool_at(t.position, 0.08)
		elif t.index == _active_touch_idx:
			_active_touch_idx = -1
			_is_dragging = false
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _is_dragging and d.index == _active_touch_idx:
			_pointer_pos = d.position
			_apply_tool_at(d.position, 0.05)


func _apply_tool_at(pos: Vector2, dt: float) -> void:
	var sc := _stage_scale()
	var brush_r: float = 78.0 * sc * brush_radius_mult
	var touched_any := false

	match current_stage:
		Stage.WET:
			_spawn_water_drop(pos)
			MiniGameHelper.play_sfx_safe("water_splash", -5.0, 0.08, 0.34)
			for s in _spots:
				if not bool(s["wet"]) and _get_spot_world_pos(s).distance_to(pos) <= brush_r:
					s["wet"] = true
					touched_any = true
			_evaluate_wet()
		Stage.SOAP:
			for s in _spots:
				if not bool(s["soap"]) and _get_spot_world_pos(s).distance_to(pos) <= brush_r:
					s["soap"] = true
					touched_any = true
					_spawn_bubble(_get_spot_world_pos(s) + Vector2(randf_range(-14, 14), randf_range(-14, 14)))
					MiniGameHelper.play_sfx_safe("bubble_pop", -4.0, 0.14, 0.12)
			if touched_any or _get_cat_center().distance_to(pos) <= 130.0 * sc:
				if _bubbles.size() < 42 and randf() < 0.35:
					_spawn_bubble(pos + Vector2(randf_range(-16, 16), randf_range(-16, 16)))
					MiniGameHelper.play_sfx_safe("bubble_pop", -5.0, 0.15, 0.16)
				if spa_theme != "bubble" and randf() < 0.25:
					_spawn_aroma_petal(pos)
			_evaluate_soap()
		Stage.RINSE:
			_spawn_water_drop(pos)
			MiniGameHelper.play_sfx_safe("water_splash", -4.5, 0.10, 0.30)
			for s in _spots:
				if not bool(s["rinsed"]) and _get_spot_world_pos(s).distance_to(pos) <= brush_r:
					s["rinsed"] = true
					touched_any = true
			for i in range(_bubbles.size() - 1, -1, -1):
				if (_bubbles[i]["pos"] as Vector2).distance_to(pos) <= brush_r + 12.0 * sc:
					var bpos: Vector2 = _bubbles[i]["pos"] as Vector2
					_bubbles.remove_at(i)
					_spawn_sparkles(bpos, 1, Color("#9AE6FF"))
					touched_any = true
					MiniGameHelper.play_sfx_safe("bubble_pop", -5.0, 0.18, 0.10)
			_evaluate_rinse()
		Stage.DRY:
			MiniGameHelper.play_sfx_safe("dryer_wind", -4.0, 0.04, 0.40)
			for s in _spots:
				if float(s["dry"]) < 1.0 and _get_spot_world_pos(s).distance_to(pos) <= brush_r + 22.0 * sc:
					s["dry"] = minf(1.0, float(s["dry"]) + dt * 2.9)
					touched_any = true
			if touched_any and spa_theme == "sakura" and randf() < 0.28:
				_spawn_aroma_petal(pos)
			_evaluate_dry()

	if touched_any and _vibe_cd <= 0.0:
		AudioManager.vibrate(10)
		_vibe_cd = 0.14


func _evaluate_wet() -> void:
	var count := 0
	for s in _spots:
		if bool(s["wet"]):
			count += 1
	var ratio := float(count) / float(_spots.size())
	_clean_pct = ratio * 0.25
	if ratio >= SNAP_THRESHOLD:
		for s in _spots:
			s["wet"] = true
		_clean_pct = 0.25
		_advance_stage(Stage.SOAP)
	progress_updated.emit(_clean_pct, _fluff_pct)


func _evaluate_soap() -> void:
	var count := 0
	for s in _spots:
		if bool(s["soap"]):
			count += 1
	var ratio := float(count) / float(_spots.size())
	_clean_pct = 0.25 + ratio * 0.35
	if ratio >= SNAP_THRESHOLD:
		for s in _spots:
			s["soap"] = true
		_clean_pct = 0.60
		_advance_stage(Stage.RINSE)
	progress_updated.emit(_clean_pct, _fluff_pct)


func _evaluate_rinse() -> void:
	var count := 0
	for s in _spots:
		if bool(s["rinsed"]):
			count += 1
	var ratio := float(count) / float(_spots.size())
	_clean_pct = 0.60 + ratio * 0.40
	if ratio >= SNAP_THRESHOLD:
		for s in _spots:
			s["rinsed"] = true
		_bubbles.clear()
		_clean_pct = 1.0
		_advance_stage(Stage.DRY)
	progress_updated.emit(_clean_pct, _fluff_pct)


func _evaluate_dry() -> void:
	var sum := 0.0
	for s in _spots:
		sum += float(s["dry"])
	var ratio := sum / float(_spots.size())
	_fluff_pct = ratio
	if ratio >= SNAP_THRESHOLD:
		for s in _spots:
			s["dry"] = 1.0
		_fluff_pct = 1.0
		_shake_timer = 0.60
		_advance_stage(Stage.ACCESSORY)
	progress_updated.emit(_clean_pct, _fluff_pct)


func _advance_stage(next_stage: Stage) -> void:
	var finished_idx := int(current_stage)
	current_stage = next_stage
	_is_dragging = false
	_active_touch_idx = -1
	_spawn_sparkles(_get_cat_center(), 12, Color("#FFD24C"))
	MiniGameHelper.play_sfx_safe("stage_sparkle", -2.5, 0.04)
	if next_stage == Stage.ACCESSORY:
		MiniGameHelper.play_sfx_safe("cat_happy", -2.0, 0.06)
	AudioManager.vibrate(28)
	stage_completed.emit(finished_idx)


func _spawn_bubble(pos: Vector2) -> void:
	var tint := Color(1.0, 1.0, 1.0)
	if spa_theme == "catnip":
		tint = Color("#E8FAEC")
	elif spa_theme == "sakura":
		tint = Color("#FFF0F4")
	elif spa_theme == "royal":
		tint = Color("#FFF8DF")
	_bubbles.append({
		"pos": pos,
		"radius": randf_range(13.0, 26.0) * _stage_scale(),
		"alpha": randf_range(0.75, 0.94),
		"tint": tint,
	})


func _spawn_aroma_petal(pos: Vector2) -> void:
	if _petals.size() > 28:
		_petals.remove_at(0)
	var col := Color("#74C285") if spa_theme == "catnip" else (Color("#FFB7C8") if spa_theme == "sakura" else Color("#FFE07D"))
	_petals.append({
		"pos": pos + Vector2(randf_range(-20, 20), randf_range(-20, 20)),
		"vel": Vector2(randf_range(-26, 26), randf_range(-52, -18)),
		"life": randf_range(0.6, 1.1),
		"col": col,
	})


func _spawn_water_drop(pos: Vector2) -> void:
	if _water_drops.size() > 36:
		return
	for _i in range(2):
		_water_drops.append({
			"pos": pos + Vector2(randf_range(-22, 22), randf_range(-8, 8)),
			"vel": Vector2(randf_range(-40, 40), randf_range(60, 150)),
			"life": 0.45,
		})


func _spawn_sparkles(center: Vector2, count: int, col: Color = Color("#FFD24C")) -> void:
	for _i in range(count):
		_sparkles.append({
			"pos": center + Vector2(randf_range(-115, 115) * _stage_scale(), randf_range(-125, 70) * _stage_scale()),
			"life": randf_range(0.5, 1.0),
			"col": col,
		})


func _draw() -> void:
	if size.x < 24.0 or size.y < 24.0:
		return
	var sc := _stage_scale()

	# 温暖浴室背景瓷砖
	var wall_col := Color("#EAF6F5")
	if spa_theme == "sakura":
		wall_col = Color("#FAF0F3")
	elif spa_theme == "royal":
		wall_col = Color("#FBF5E6")
	draw_rect(Rect2(Vector2.ZERO, size), wall_col, true)
	for gx in range(0, int(size.x), 76):
		draw_line(Vector2(gx, 0), Vector2(gx, size.y), Color("#D2EAE8", 0.50), 1.5)
	for gy in range(0, int(size.y), 76):
		draw_line(Vector2(0, gy), Vector2(size.x, gy), Color("#D2EAE8", 0.50), 1.5)

	var center := _get_cat_center()
	var tub_tex := _get_tex("res://assets/textures/props/prop_wooden_tub.png")

	# 1. 大木浴盆
	var tub_pos := center + Vector2(0.0, 88.0 * sc)
	if tub_tex != null:
		draw_set_transform(tub_pos + Vector2(0.0, 66.0 * sc), 0.0, Vector2(1.0, 0.25))
		draw_circle(Vector2.ZERO, 220.0 * sc, Color("#4A3525", 0.14))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var t_sz := Vector2(510.0, 368.0) * sc
		draw_texture_rect(tub_tex, Rect2(tub_pos - Vector2(t_sz.x * 0.5, t_sz.y * 0.52), t_sz), false)
	else:
		draw_set_transform(tub_pos, 0.0, Vector2(1.0, 0.36))
		draw_circle(Vector2.ZERO, 196.0 * sc, Color("#C9976B"))
		draw_arc(Vector2.ZERO, 196.0 * sc, 0.0, TAU, 48, OUTLINE, 4.0, true)
		draw_circle(Vector2.ZERO, 174.0 * sc, Color("#98D9EC"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 浴盆里的小猫
	_draw_grooming_cat(center + Vector2(0.0, -10.0 * sc), sc)

	# 3. 污渍泥点（打湿变深，搓泡淡化，冲净消失）
	for s in _spots:
		if not bool(s["rinsed"]):
			var mud_alpha := 0.80 if not bool(s["soap"]) else 0.28
			var mp: Vector2 = _get_spot_world_pos(s)
			var mud_col := Color("#614833", mud_alpha) if bool(s["wet"]) else Color("#7A5C43", mud_alpha)
			draw_circle(mp, 15.0 * sc, mud_col)
			draw_circle(mp + Vector2(7.0, -5.0) * sc, 8.5 * sc, Color("#563E2A", mud_alpha))

	# 4. Q 弹白泡泡（带虹彩高光）
	for b in _bubbles:
		var bp: Vector2 = b["pos"] as Vector2
		var br: float = float(b["radius"])
		var bcol: Color = b["tint"] as Color
		bcol.a = float(b["alpha"])
		draw_circle(bp, br, bcol)
		draw_arc(bp, br, 0.0, TAU, 20, Color("#8CC8DF", 0.85), 2.0, true)
		draw_circle(bp + Vector2(-br * 0.32, -br * 0.32), br * 0.22, Color(1, 1, 1, 0.95))

	# 5. 芳香花瓣 / 猫薄荷叶 / 水滴 / 星光
	for pt in _petals:
		var a := clampf(float(pt["life"]), 0.0, 1.0)
		var col: Color = pt["col"] as Color
		col.a = a
		draw_circle(pt["pos"] as Vector2, 6.5 * sc, col)
	for d in _water_drops:
		draw_circle(d["pos"] as Vector2, 5.2 * sc, Color("#5AB8DE", clampf(float(d["life"]) * 2.2, 0.0, 1.0)))
	for sp in _sparkles:
		var a := clampf(float(sp["life"]) * 1.4, 0.0, 1.0)
		var p: Vector2 = sp["pos"] as Vector2
		var scol: Color = sp["col"] as Color
		scol.a = a
		draw_line(p + Vector2(-8, 0), p + Vector2(8, 0), scol, 3.0)
		draw_line(p + Vector2(0, -8), p + Vector2(0, 8), scol, 3.0)

	# 6. 四阶段差异化工具光标
	if _is_dragging or _key_sweeping:
		_draw_active_tool_cursor(_pointer_pos, sc)


func _draw_active_tool_cursor(pos: Vector2, sc: float) -> void:
	match current_stage:
		Stage.WET, Stage.RINSE:
			# 手绘暖色花洒喷头 + 扇形水柱
			draw_circle(pos + Vector2(16, -24) * sc, 18.0 * sc, Color("#E7C8A0") if current_stage == Stage.WET else Color("#D6E8F2"))
			draw_arc(pos + Vector2(16, -24) * sc, 18.0 * sc, 0.0, TAU, 20, OUTLINE, 2.8, true)
			for k in range(-2, 3):
				var p1 := pos + Vector2(10 + k * 5, -10) * sc
				var p2 := pos + Vector2(-6 + k * 11, 24) * sc
				draw_line(p1, p2, Color("#5BBBE0", 0.85), 3.0, true)
		Stage.SOAP:
			# 柔软泡泡海绵
			var sp_rect := Rect2(pos - Vector2(28, 20) * sc, Vector2(56, 40) * sc)
			draw_rect(sp_rect, Color("#FFD6DF", 0.92), true)
			draw_rect(sp_rect, OUTLINE, false, 3.0)
			draw_circle(pos + Vector2(-10, -4) * sc, 4.0 * sc, Color("#F2A8B9"))
			draw_circle(pos + Vector2(12, 6) * sc, 3.5 * sc, Color("#F2A8B9"))
		Stage.DRY:
			# 吹风机喷口 + 波动暖风丝带
			var dryer_r := Rect2(pos + Vector2(20, -16) * sc, Vector2(36, 32) * sc)
			draw_rect(dryer_r, Color("#F4B65E"), true)
			draw_rect(dryer_r, OUTLINE, false, 3.0)
			for k in range(3):
				var wy := (-16.0 + float(k) * 16.0) * sc
				var wave := sin(_anim_t * 22.0 + float(k) * 1.4) * 5.0 * sc
				draw_line(pos + Vector2(-58.0 * sc, wy + wave), pos + Vector2(18.0 * sc, wy), Color("#FFCB77", 0.88), 4.0, true)


func _draw_grooming_cat(center: Vector2, sc: float) -> void:
	var primary := species.primary_color if species else Color("#F2A65A")
	var secondary := species.secondary_color if species else Color("#FFF4E0")
	var is_wet := current_stage == Stage.SOAP or current_stage == Stage.RINSE or (current_stage == Stage.DRY and _fluff_pct < 0.5)
	var fluff_scale := lerpf(0.90, 1.16, _fluff_pct)
	var shake_x := sin(_shake_timer * 48.0) * 16.0 * sc if _shake_timer > 0.0 else 0.0
	var breathe := sin(_anim_t * 2.8) * 3.5 * sc

	draw_set_transform(center + Vector2(shake_x, breathe), 0.0, Vector2(fluff_scale, 1.0 + _fluff_pct * 0.09))

	var sp_id := species.species_id if species else "cat_orange"
	var cat_tex := _get_species_tex(sp_id)
	if cat_tex != null:
		if _fluff_pct > 0.45:
			draw_circle(Vector2(0.0, -10.0 * sc), 126.0 * sc * _fluff_pct, Color("#FFF8EC", 0.34 * _fluff_pct))
		var tint := Color(0.84, 0.89, 0.95, 1.0) if is_wet else Color.WHITE
		var c_sz := Vector2(296.0, 296.0) * sc
		draw_texture_rect(cat_tex, Rect2(-c_sz * 0.5 + Vector2(0.0, -16.0 * sc), c_sz), false, tint)
		if current_stage == Stage.ACCESSORY or current_stage == Stage.DONE:
			for h_idx in range(3):
				var hy := (-118.0 - fmod(_anim_t * 36.0 + float(h_idx) * 26.0, 64.0)) * sc
				var hx := (-52.0 + float(h_idx) * 52.0) * sc
				draw_circle(Vector2(hx, hy), 7.0 * sc, Color("#F47C98", 0.85))
	else:
		var body_col := primary.darkened(0.12) if is_wet else primary
		draw_circle(Vector2(0, 18 * sc), 76.0 * sc, body_col)
		draw_circle(Vector2(0, 26 * sc), 44.0 * sc, secondary)
		draw_arc(Vector2(0, 18 * sc), 76.0 * sc, 0.0, TAU, 36, OUTLINE, 3.2, true)
		var hp := Vector2(0, -74 * sc)
		draw_circle(hp, 62.0 * sc, body_col)
		draw_arc(hp, 62.0 * sc, 0.0, TAU, 36, OUTLINE, 3.2, true)

	# 配饰渲染（红领结 / 金铃铛 / 小花瓣 / 皇家皇冠）
	match selected_accessory:
		"bow":
			var np := Vector2(36, 26) * sc if cat_tex != null else Vector2(0, -14) * sc
			draw_colored_polygon(PackedVector2Array([np, np + Vector2(-22, -11) * sc, np + Vector2(-22, 11) * sc]), Color("#E65C6E"))
			draw_colored_polygon(PackedVector2Array([np, np + Vector2(22, -11) * sc, np + Vector2(22, 11) * sc]), Color("#E65C6E"))
			draw_circle(np, 7.5 * sc, Color("#C43E52"))
		"bell":
			var np := Vector2(42, 32) * sc if cat_tex != null else Vector2(0, -12) * sc
			draw_line(np + Vector2(-34, -9) * sc, np + Vector2(34, -9) * sc, Color("#E65C6E"), 6.5 * sc, true)
			draw_circle(np, 12.5 * sc, Color("#FFD24C"))
			draw_arc(np, 12.5 * sc, 0.0, TAU, 18, OUTLINE, 2.5, true)
		"flower":
			var fp := Vector2(78, -98) * sc if cat_tex != null else Vector2(40, -118) * sc
			for p_idx in range(5):
				var a := float(p_idx) * (TAU / 5.0)
				draw_circle(fp + Vector2(cos(a), sin(a)) * 10.5 * sc, 8.5 * sc, Color("#FFB5C5"))
			draw_circle(fp, 6.5 * sc, Color("#FFD24C"))
		"crown":
			var cp := Vector2(10, -124) * sc if cat_tex != null else Vector2(0, -134) * sc
			var pts := PackedVector2Array([
				cp + Vector2(-24, 10) * sc, cp + Vector2(-20, -14) * sc, cp + Vector2(-7, -2) * sc,
				cp + Vector2(0, -20) * sc, cp + Vector2(7, -2) * sc, cp + Vector2(20, -14) * sc, cp + Vector2(24, 10) * sc
			])
			draw_colored_polygon(pts, Color("#FFD24C"))
			draw_polyline(pts + PackedVector2Array([pts[0]]), OUTLINE, 2.8, true)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
