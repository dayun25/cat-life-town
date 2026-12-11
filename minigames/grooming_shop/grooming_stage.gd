extends Control

## 蓬松洗护屋可视化舞台：大木浴盆、脏流浪猫、16点污渍/泡泡擦除（85%自动吸附）、吹蓬松抖毛与配饰展示

signal progress_updated(clean_pct: float, fluff_pct: float)
signal stage_completed(stage_index: int)

enum Stage { WET, SOAP, RINSE, DRY, ACCESSORY, DONE }

var species: SpeciesData
var current_stage: Stage = Stage.WET
var selected_accessory: String = "" # "" | "bow" | "bell" | "flower"

# 16 个检测点用于精准又不卡死角的覆盖率判定（>= 85% 自动吸附 100%）
var _spots: Array[Dictionary] = [] # { offset: Vector2, wet: bool, soap: bool, rinsed: bool, dry: float }
var _bubbles: Array[Dictionary] = [] # { pos: Vector2, radius: float, alpha: float }
var _water_drops: Array[Dictionary] = [] # { pos: Vector2, vel: Vector2, life: float }
var _sparkles: Array[Dictionary] = [] # { pos: Vector2, life: float }

var _is_dragging: bool = false
var _pointer_pos: Vector2 = Vector2.ZERO
var _anim_t: float = 0.0
var _shake_timer: float = 0.0
var _vibe_cd: float = 0.0
var _clean_pct: float = 0.0
var _fluff_pct: float = 0.0

const OUTLINE := Color("#4A3525")
const SNAP_THRESHOLD: float = 0.85


func setup_stray(s_data: SpeciesData) -> void:
	species = s_data
	current_stage = Stage.WET
	selected_accessory = ""
	_clean_pct = 0.0
	_fluff_pct = 0.0
	_shake_timer = 0.0
	_bubbles.clear()
	_water_drops.clear()
	_sparkles.clear()
	_init_spots()
	progress_updated.emit(0.0, 0.0)
	queue_redraw()


func set_accessory(acc_id: String) -> void:
	selected_accessory = acc_id
	current_stage = Stage.DONE
	_spawn_sparkles(_get_cat_center(), 14)
	Input.vibrate_handheld(30)
	queue_redraw()


func _init_spots() -> void:
	_spots.clear()
	# 在小猫头部与身体区域分布 16 个污渍/护理检测点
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


func _process(delta: float) -> void:
	_anim_t += delta
	if _vibe_cd > 0.0:
		_vibe_cd -= delta
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)

	# 更新水滴与星光粒子
	for i in range(_water_drops.size() - 1, -1, -1):
		var d: Dictionary = _water_drops[i]
		d["pos"] += d["vel"] * delta
		d["vel"].y += 420.0 * delta
		d["life"] -= delta
		if d["life"] <= 0.0:
			_water_drops.remove_at(i)

	for i in range(_sparkles.size() - 1, -1, -1):
		var sp: Dictionary = _sparkles[i]
		sp["pos"].y -= 45.0 * delta
		sp["life"] -= delta
		if sp["life"] <= 0.0:
			_sparkles.remove_at(i)

	# 吹风机持续按住时自动生效
	if _is_dragging and current_stage == Stage.DRY:
		_apply_tool_at(_pointer_pos, delta)

	queue_redraw()


func _gui_input(event: InputEvent) -> void:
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
		_is_dragging = t.pressed
		_pointer_pos = t.position
		if t.pressed:
			_apply_tool_at(t.position, 0.08)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_pointer_pos = d.position
		_apply_tool_at(d.position, 0.05)


func _apply_tool_at(pos: Vector2, dt: float) -> void:
	var center := _get_cat_center()
	var brush_r: float = 78.0
	var touched_any := false

	match current_stage:
		Stage.WET:
			_spawn_water_drop(pos)
			for s in _spots:
				if not s["wet"] and (center + s["offset"]).distance_to(pos) <= brush_r:
					s["wet"] = true
					touched_any = true
			_evaluate_wet()
		Stage.SOAP:
			for s in _spots:
				if not s["soap"] and (center + s["offset"]).distance_to(pos) <= brush_r:
					s["soap"] = true
					touched_any = true
					_spawn_bubble(center + s["offset"] + Vector2(randf_range(-16, 16), randf_range(-16, 16)))
			if touched_any or center.distance_to(pos) <= 130.0:
				if _bubbles.size() < 42 and randf() < 0.35:
					_spawn_bubble(pos + Vector2(randf_range(-18, 18), randf_range(-18, 18)))
			_evaluate_soap()
		Stage.RINSE:
			_spawn_water_drop(pos)
			for s in _spots:
				if not s["rinsed"] and (center + s["offset"]).distance_to(pos) <= brush_r:
					s["rinsed"] = true
					touched_any = true
			# 冲破附近的泡泡
			for i in range(_bubbles.size() - 1, -1, -1):
				if _bubbles[i]["pos"].distance_to(pos) <= brush_r + 12.0:
					_bubbles.remove_at(i)
					touched_any = true
			_evaluate_rinse()
		Stage.DRY:
			for s in _spots:
				if s["dry"] < 1.0 and (center + s["offset"]).distance_to(pos) <= brush_r + 22.0:
					s["dry"] = minf(1.0, s["dry"] + dt * 2.8)
					touched_any = true
			_evaluate_dry()

	if touched_any and _vibe_cd <= 0.0:
		Input.vibrate_handheld(10)
		_vibe_cd = 0.14


func _evaluate_wet() -> void:
	var count := 0
	for s in _spots:
		if s["wet"]:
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
		if s["soap"]:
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
		if s["rinsed"]:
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
		_shake_timer = 0.55 # 吹干瞬间开心抖毛！
		_advance_stage(Stage.ACCESSORY)
	progress_updated.emit(_clean_pct, _fluff_pct)


func _advance_stage(next_stage: Stage) -> void:
	var finished_idx := int(current_stage)
	current_stage = next_stage
	_is_dragging = false
	_spawn_sparkles(_get_cat_center(), 10)
	Input.vibrate_handheld(28)
	stage_completed.emit(finished_idx)


func _spawn_bubble(pos: Vector2) -> void:
	_bubbles.append({
		"pos": pos,
		"radius": randf_range(14.0, 28.0),
		"alpha": randf_range(0.72, 0.94),
	})


func _spawn_water_drop(pos: Vector2) -> void:
	if _water_drops.size() > 36:
		return
	for _i in range(2):
		_water_drops.append({
			"pos": pos + Vector2(randf_range(-24, 24), randf_range(-10, 10)),
			"vel": Vector2(randf_range(-40, 40), randf_range(60, 150)),
			"life": 0.45,
		})


func _spawn_sparkles(center: Vector2, count: int) -> void:
	for _i in range(count):
		_sparkles.append({
			"pos": center + Vector2(randf_range(-130, 130), randf_range(-140, 80)),
			"life": randf_range(0.5, 1.0),
		})


func _get_cat_center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.54)


func _draw() -> void:
	# 温暖浴室背景瓷砖
	draw_rect(Rect2(Vector2.ZERO, size), Color("#EAF6F5"), true)
	for gx in range(0, int(size.x), 80):
		draw_line(Vector2(gx, 0), Vector2(gx, size.y), Color("#D2EAE8", 0.55), 1.5)
	for gy in range(0, int(size.y), 80):
		draw_line(Vector2(0, gy), Vector2(size.x, gy), Color("#D2EAE8", 0.55), 1.5)

	var center := _get_cat_center()

	# 1. 大木浴盆（后半边）
	var tub_pos := center + Vector2(0, 74)
	draw_set_transform(tub_pos, 0.0, Vector2(1.0, 0.36))
	draw_circle(Vector2.ZERO, 210.0, Color("#C9976B"))
	draw_arc(Vector2.ZERO, 210.0, 0.0, TAU, 48, OUTLINE, 4.0, true)
	draw_circle(Vector2.ZERO, 188.0, Color("#98D9EC"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 浴盆里的小猫（随洁净与蓬松度从湿塌塌渐变圆滚滚大毛球！）
	_draw_grooming_cat(center)

	# 3. 污渍泥点（冲净阶段后消失）
	for s in _spots:
		if not s["rinsed"]:
			var mud_alpha := 0.78 if not s["soap"] else 0.30
			var mp: Vector2 = center + s["offset"]
			draw_circle(mp, 16.0, Color("#7A5C43", mud_alpha))
			draw_circle(mp + Vector2(8, -6), 9.0, Color("#634832", mud_alpha))

	# 4. Q 弹白泡泡
	for b in _bubbles:
		var bp: Vector2 = b["pos"]
		var br: float = b["radius"]
		draw_circle(bp, br, Color(1.0, 1.0, 1.0, b["alpha"]))
		draw_arc(bp, br, 0.0, TAU, 20, Color("#9ACCE0", 0.8), 2.0, true)
		draw_circle(bp + Vector2(-br * 0.32, -br * 0.32), br * 0.22, Color(1, 1, 1, 0.95))

	# 5. 浴盆前沿遮挡边
	var front_rect := Rect2(tub_pos + Vector2(-204, 8), Vector2(408, 72))
	draw_rect(front_rect, Color("#D6A77A"), true)
	draw_rect(front_rect, OUTLINE, false, 3.5)
	draw_line(front_rect.position + Vector2(0, 26), front_rect.position + Vector2(front_rect.size.x, 26), Color("#A6784E"), 3.0)

	# 6. 水滴与星光粒子
	for d in _water_drops:
		draw_circle(d["pos"], 5.5, Color("#62BCE0", clampf(d["life"] * 2.2, 0.0, 1.0)))
	for sp in _sparkles:
		var a := clampf(sp["life"] * 1.4, 0.0, 1.0)
		var p: Vector2 = sp["pos"]
		draw_line(p + Vector2(-9, 0), p + Vector2(9, 0), Color("#FFD24C", a), 3.0)
		draw_line(p + Vector2(0, -9), p + Vector2(0, 9), Color("#FFD24C", a), 3.0)

	# 7. 拖动中的工具光标视觉提示（花洒 / 香波 / 吹风机热风）
	if _is_dragging:
		match current_stage:
			Stage.WET, Stage.RINSE:
				draw_arc(_pointer_pos, 42.0, 0.0, TAU, 24, Color("#62BCE0", 0.75), 3.0, true)
			Stage.SOAP:
				draw_arc(_pointer_pos, 46.0, 0.0, TAU, 24, Color("#F4B6C2", 0.85), 3.5, true)
			Stage.DRY:
				for k in range(3):
					var wy := -18.0 + k * 18.0
					draw_line(_pointer_pos + Vector2(-55, wy), _pointer_pos + Vector2(22, wy), Color("#FFCB77", 0.85), 4.0, true)


func _draw_grooming_cat(center: Vector2) -> void:
	var primary := species.primary_color if species else Color("#F2A65A")
	var secondary := species.secondary_color if species else Color("#FFF4E0")
	# 湿润时颜色略深、略瘦；吹干时变亮变圆蓬松！
	var is_wet := current_stage == Stage.SOAP or current_stage == Stage.RINSE or (current_stage == Stage.DRY and _fluff_pct < 0.5)
	var body_col := primary.darkened(0.12) if is_wet else primary
	var fluff_scale := lerpf(0.90, 1.15, _fluff_pct)
	var shake_x := sin(_shake_timer * 48.0) * 14.0 if _shake_timer > 0.0 else 0.0
	var breathe := sin(_anim_t * 2.8) * 3.0

	draw_set_transform(center + Vector2(shake_x, breathe), 0.0, Vector2(fluff_scale, 1.0 + _fluff_pct * 0.08))

	# 吹蓬松后的外圈毛茸茸云朵边
	if _fluff_pct > 0.35:
		var puff_r := 32.0 * _fluff_pct
		for a_idx in range(10):
			var ang := float(a_idx) * (TAU / 10.0)
			var pp := Vector2(cos(ang) * 76.0, 18.0 + sin(ang) * 62.0)
			draw_circle(pp, puff_r, body_col)

	# 身体
	draw_circle(Vector2(0, 18), 80.0, body_col)
	draw_circle(Vector2(0, 26), 46.0, secondary)
	draw_arc(Vector2(0, 18), 80.0, 0.0, TAU, 36, OUTLINE, 3.2, true)

	# 头部与双耳
	var hp := Vector2(0, -78)
	var el := PackedVector2Array([hp + Vector2(-62, -16), hp + Vector2(-56, -86), hp + Vector2(-12, -44)])
	var er := PackedVector2Array([hp + Vector2(62, -16), hp + Vector2(56, -86), hp + Vector2(12, -44)])
	draw_colored_polygon(el, body_col)
	draw_colored_polygon(er, body_col)
	draw_polyline(el + PackedVector2Array([el[0]]), OUTLINE, 3.2, true)
	draw_polyline(er + PackedVector2Array([er[0]]), OUTLINE, 3.2, true)

	draw_circle(hp, 66.0, body_col)
	draw_arc(hp, 66.0, 0.0, TAU, 36, OUTLINE, 3.2, true)

	# 表情：洗干净或戴配饰后变成超级开心眯眯眼！
	if current_stage == Stage.ACCESSORY or current_stage == Stage.DONE:
		draw_arc(hp + Vector2(-24, -6), 12.0, PI, TAU, 14, OUTLINE, 3.5, true)
		draw_arc(hp + Vector2(24, -6), 12.0, PI, TAU, 14, OUTLINE, 3.5, true)
		draw_circle(hp + Vector2(-40, 10), 8.0, Color("#F497A9", 0.72))
		draw_circle(hp + Vector2(40, 10), 8.0, Color("#F497A9", 0.72))
	else:
		draw_circle(hp + Vector2(-24, -6), 7.0, OUTLINE)
		draw_circle(hp + Vector2(24, -6), 7.0, OUTLINE)
		draw_circle(hp + Vector2(-26, -8), 2.5, Color.WHITE)
		draw_circle(hp + Vector2(22, -8), 2.5, Color.WHITE)

	# 鼻子与小嘴
	draw_circle(hp + Vector2(0, 8), 5.0, Color("#E88C8C"))
	draw_arc(hp + Vector2(-8, 16), 8.0, 0.0, PI, 10, OUTLINE, 2.5, true)
	draw_arc(hp + Vector2(8, 16), 8.0, 0.0, PI, 10, OUTLINE, 2.5, true)

	# 免费小配饰（红领结 / 金铃铛 / 小花瓣）
	match selected_accessory:
		"bow":
			var np := Vector2(0, -14)
			draw_colored_polygon(PackedVector2Array([np, np + Vector2(-24, -12), np + Vector2(-24, 12)]), Color("#E65C6E"))
			draw_colored_polygon(PackedVector2Array([np, np + Vector2(24, -12), np + Vector2(24, 12)]), Color("#E65C6E"))
			draw_circle(np, 8.0, Color("#C43E52"))
		"bell":
			var np := Vector2(0, -12)
			draw_line(Vector2(-44, -20), Vector2(44, -20), Color("#E65C6E"), 8.0, true)
			draw_circle(np, 14.0, Color("#FFD24C"))
			draw_arc(np, 14.0, 0.0, TAU, 18, OUTLINE, 2.5, true)
		"flower":
			var fp := hp + Vector2(42, -46)
			for p_idx in range(5):
				var a := float(p_idx) * (TAU / 5.0)
				draw_circle(fp + Vector2(cos(a), sin(a)) * 11.0, 9.0, Color("#FFB5C5"))
			draw_circle(fp, 7.0, Color("#FFD24C"))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
