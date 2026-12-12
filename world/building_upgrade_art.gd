class_name BuildingUpgradeArt
extends Node2D

## 建筑成长外观（Lv.1–Lv.4）程序绘制与轻量升级庆祝节点
## - 仅挂于可升级建筑（category == "shop" 或 "producer"），装饰/民宅与幽灵预览不启用
## - Lv.1 严格保留原画（零覆盖几何）；Lv.2 增设业务匹配招牌/陈列；Lv.3 增添遮棚/花架/暖灯饰；Lv.4 加该类专属标志与旗舰细节
## - 按各建筑贴图实际轮廓（归一化 512 基准坐标）独立定位，采用暖绘本棕线与左上受光方向，不遮挡名牌、缺料、热潮与 BuildingVisitFX
## - 升级时播放一次短而克制的庆祝（0.85s），搬迁/读档/重挂/同级通知绝不重复播放；静止后自动停用 _process，零常驻重绘、零子节点、零 PointLight2D

const UPGRADEABLE_CATEGORIES: PackedStringArray = ["shop", "producer"]
const MIN_LEVEL: int = 1
const MAX_LEVEL: int = 4

const CELEBRATE_DURATION: float = 0.85
const CELEBRATE_REDRAW_INTERVAL: float = 0.033

# 暖绘本主色板（与既有手绘建筑贴图线条、暖阳与阴影一致）
const INK := Color("#4A3525")
const INK_SOFT := Color("#5D422E")
const SHADOW := Color("#4A3525", 0.22)
const CREAM := Color("#FFF6E3")
const CREAM_SHADE := Color("#EEDBBE")
const WOOD_LIT := Color("#D1975D")
const WOOD_MID := Color("#B07642")
const WOOD_DARK := Color("#835129")
const GOLD_LIT := Color("#FFD96A")
const GOLD_MID := Color("#E6A935")
const GOLD_DARK := Color("#A86E1A")
const CORAL := Color("#E07350")
const CORAL_DARK := Color("#B85033")
const MINT := Color("#82C79A")
const MINT_DARK := Color("#4E8E67")
const SKY := Color("#8AC8DE")
const SKY_DARK := Color("#4F8CA6")
const INDIGO := Color("#486485")
const INDIGO_DARK := Color("#314660")
const PINK_SOFT := Color("#F4B3B9")
const PINK_DARK := Color("#C97984")
const YUZU := Color("#F7C43E")
const LEAF := Color("#6BA865")
const LEAF_LIT := Color("#96CC78")
const LANTERN_DAY := Color("#FFE7A0")
const LANTERN_NIGHT := Color("#FFD35C")

const PROFILE_IDS: PackedStringArray = [
	"shop_cat_meal",
	"shop_grooming",
	"shop_grilled_fish",
	"shop_massage",
	"shop_catnip_cafe",
	"shop_dog_bbq",
	"shop_capybara_onsen",
	"producer_pier",
	"producer_garden",
	"producer_supply_dock",
]

var _building_id: String = ""
var _category: String = ""
var _footprint: Vector2i = Vector2i(2, 2)
var _level: int = 1
var _has_texture: bool = true
var _is_ghost: bool = false
var _sprite_scale: float = 0.59
var _sprite_offset_y: float = 8.0
var _label_y: float = -240.0

var _is_night: bool = false
var _is_celebrating: bool = false
var _celebrate_elapsed: float = 0.0
var _celebrate_redraw_accum: float = 0.0
var _celebrate_tier: int = 1
var _celebrate_count: int = 0
var _redraw_count: int = 0
var _phase_signal_connected: bool = false

# 录制模式仅用于无头导出与量测，平时为空数组（零额外分配）
var _recording: bool = false
var _recorded_cmds: Array[Dictionary] = []
var _active_parts: PackedStringArray = []


func _init() -> void:
	z_index = 0
	set_process(false)


func _enter_tree() -> void:
	z_index = 0
	_connect_phase_signal()
	_sync_night_state(false)
	_update_visibility_and_parts()
	set_process(_is_celebrating)
	if visible:
		queue_redraw()


func _exit_tree() -> void:
	_disconnect_phase_signal()
	_stop_celebration(false)
	_update_visibility_and_parts()


func configure(
	b_id: String,
	category: String,
	b_level: int,
	has_texture: bool,
	is_ghost: bool,
	sprite_scale: float,
	sprite_offset_y: float,
	label_y: float,
	footprint: Vector2i = Vector2i(2, 2)
) -> void:
	_building_id = b_id
	_category = category
	_level = clampi(b_level, MIN_LEVEL, MAX_LEVEL)
	_has_texture = has_texture
	_is_ghost = is_ghost
	_sprite_scale = maxf(0.1, sprite_scale)
	_sprite_offset_y = sprite_offset_y
	_label_y = label_y
	_footprint = footprint

	# setup / 搬迁 / 读档 / 重设绝不触发升级庆祝
	_stop_celebration(false)
	_sync_night_state(false)
	_update_visibility_and_parts()
	_request_redraw()


func set_level(new_level: int, allow_celebrate: bool = true) -> void:
	var prev_tier: int = _level
	var next_tier: int = clampi(new_level, MIN_LEVEL, MAX_LEVEL)
	_level = next_tier

	if allow_celebrate and is_upgradeable() and not _is_ghost and next_tier > prev_tier:
		_update_visibility_and_parts()
		_start_celebration(next_tier)
		return

	if next_tier < prev_tier or not allow_celebrate or _is_ghost or not is_upgradeable():
		_stop_celebration(false)
	_update_visibility_and_parts()
	if next_tier != prev_tier:
		_request_redraw()


func is_upgradeable() -> bool:
	return UPGRADEABLE_CATEGORIES.has(_category)


func get_visual_tier() -> int:
	if _is_ghost or not is_upgradeable():
		return 1
	return _level


func is_celebrating() -> bool:
	return _is_celebrating


func reset_redraw_counter() -> void:
	_redraw_count = 0


func get_debug_state() -> Dictionary:
	var cmds := export_draw_commands()
	var bounds := _compute_bounds(cmds)
	return {
		"building_id": _building_id,
		"category": _category,
		"level": _level,
		"visual_tier": get_visual_tier(),
		"profile": _building_id if PROFILE_IDS.has(_building_id) else "generic",
		"is_upgradeable": is_upgradeable(),
		"is_ghost": _is_ghost,
		"has_texture": _has_texture,
		"visible": visible,
		"z_index": z_index,
		"is_night": _is_night,
		"is_celebrating": _is_celebrating,
		"celebrate_elapsed": _celebrate_elapsed,
		"celebrate_count": _celebrate_count,
		"is_processing": is_processing(),
		"redraw_count": _redraw_count,
		"child_count": get_child_count(),
		"command_count": cmds.size(),
		"active_parts": Array(_active_parts),
		"local_bounds": bounds,
		"label_y": _label_y,
		"clears_label": (not bounds.has_area()) or (bounds.position.y >= _label_y + 28.0),
	}


func export_draw_commands() -> Array[Dictionary]:
	_recording = true
	_recorded_cmds = []
	_render_all()
	var out: Array[Dictionary] = _recorded_cmds.duplicate(true)
	_recorded_cmds = []
	_recording = false
	return out


func _start_celebration(tier: int) -> void:
	_is_celebrating = true
	_celebrate_elapsed = 0.0
	_celebrate_redraw_accum = 0.0
	_celebrate_tier = tier
	_celebrate_count += 1
	visible = true
	set_process(true)
	_request_redraw()


func _stop_celebration(redraw_after: bool) -> void:
	var was_cel := _is_celebrating
	_is_celebrating = false
	_celebrate_elapsed = 0.0
	_celebrate_redraw_accum = 0.0
	set_process(false)
	if redraw_after and was_cel:
		_update_visibility_and_parts()
		_request_redraw()


func _update_visibility_and_parts() -> void:
	var tier := get_visual_tier()
	visible = (tier >= 2 or _is_celebrating) and not _is_ghost and is_upgradeable()
	_active_parts = _describe_parts_for(_building_id, tier)


func _connect_phase_signal() -> void:
	if _phase_signal_connected:
		return
	if TimeWeatherManager != null and not TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
		TimeWeatherManager.phase_changed.connect(_on_phase_changed)
		_phase_signal_connected = true


func _disconnect_phase_signal() -> void:
	if not _phase_signal_connected:
		return
	if TimeWeatherManager != null and TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
		TimeWeatherManager.phase_changed.disconnect(_on_phase_changed)
	_phase_signal_connected = false


func _sync_night_state(redraw_on_change: bool) -> void:
	var now_night: bool = TimeWeatherManager != null and TimeWeatherManager.current_phase_id in ["evening", "night"]
	if now_night != _is_night:
		_is_night = now_night
		if redraw_on_change and visible and get_visual_tier() >= 3:
			_request_redraw()


func _on_phase_changed(_phase_id: String, _display_name: String, _tint: Color) -> void:
	_sync_night_state(true)


func _request_redraw() -> void:
	_redraw_count += 1
	queue_redraw()


func _process(delta: float) -> void:
	if not _is_celebrating:
		set_process(false)
		return
	if not is_visible_in_tree():
		return
	if get_tree() != null and get_tree().paused:
		return
	if MiniGameBridge != null and MiniGameBridge.is_in_minigame:
		return

	var dt := clampf(delta, 0.0, 0.08)
	_celebrate_elapsed += dt
	if _celebrate_elapsed >= CELEBRATE_DURATION:
		_stop_celebration(true)
		return

	_celebrate_redraw_accum += dt
	if _celebrate_redraw_accum >= CELEBRATE_REDRAW_INTERVAL:
		_celebrate_redraw_accum = 0.0
		_request_redraw()


func _draw() -> void:
	_render_all()


func _render_all() -> void:
	if _is_ghost or not is_upgradeable():
		return
	var tier := get_visual_tier()
	if tier < 2 and not _is_celebrating:
		return

	if tier >= 2:
		match _building_id:
			"shop_cat_meal":
				_draw_shop_cat_meal(tier)
			"shop_grooming":
				_draw_shop_grooming(tier)
			"shop_grilled_fish":
				_draw_shop_grilled_fish(tier)
			"shop_massage":
				_draw_shop_massage(tier)
			"shop_catnip_cafe":
				_draw_shop_catnip_cafe(tier)
			"shop_dog_bbq":
				_draw_shop_dog_bbq(tier)
			"shop_capybara_onsen":
				_draw_shop_capybara_onsen(tier)
			"producer_pier":
				_draw_producer_pier(tier)
			"producer_garden":
				_draw_producer_garden(tier)
			"producer_supply_dock":
				_draw_producer_supply_dock(tier)
			_:
				_draw_generic_building(tier)

	if _is_celebrating:
		_draw_celebration_fx()


# ------------------------------------------------------------------------------
# 坐标映射：把 512 归一化贴图坐标 (u, v) 精确转换到 TownBuilding 局部像素坐标
# 无贴图回退时自动映射到等距占位方盒轮廓内，避免浮空
# ------------------------------------------------------------------------------
func _pt(u: float, v: float) -> Vector2:
	if _has_texture:
		var span := 512.0 * _sprite_scale
		var lx := (u - 0.5) * span
		var ly := (v - (496.0 / 512.0)) * span + IsoGrid.HALF_H + _sprite_offset_y
		return Vector2(lx, ly)
	# 无贴图等距方盒回退坐标：x in [-88..88], y in [-126..30]
	var fx := maxf(1.0, float(_footprint.x))
	var fy := maxf(1.0, float(_footprint.y))
	var half_span_x := IsoGrid.HALF_W * (fx + fy) * 0.44
	var top_y := -74.0 - IsoGrid.HALF_H * (fx + fy) * 0.42
	var bot_y := IsoGrid.HALF_H * 0.90
	return Vector2(lerpf(-half_span_x, half_span_x, u), lerpf(top_y, bot_y, v))


func _sc() -> float:
	if _has_texture:
		return _sprite_scale / 0.59
	return 0.68


func _tier_pop(target_tier: int) -> float:
	if not _is_celebrating or _celebrate_tier != target_tier:
		return 1.0
	var p := clampf(_celebrate_elapsed / 0.34, 0.0, 1.0)
	if p >= 1.0:
		return 1.0
	return 1.0 + sin(p * PI) * 0.12


func _lantern_fill() -> Color:
	return LANTERN_NIGHT if _is_night else LANTERN_DAY


# ------------------------------------------------------------------------------
# 录制 / 绘制统一原语（确保运行时绘制与无头 SVG 对照稿几何 100% 一致）
# ------------------------------------------------------------------------------
func _poly(pts: PackedVector2Array, fill: Color, stroke: Color = Color(0, 0, 0, 0), width: float = 1.8) -> void:
	if pts.size() < 3:
		return
	if _recording:
		var arr: Array = []
		for p in pts:
			arr.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
		_recorded_cmds.append({
			"t": "poly",
			"pts": arr,
			"fill": fill.to_html(true),
			"stroke": stroke.to_html(true) if stroke.a > 0.001 else "",
			"w": snappedf(width, 0.01),
		})
		return
	draw_colored_polygon(pts, fill)
	if stroke.a > 0.001:
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, stroke, width, true)


func _polyline(pts: PackedVector2Array, col: Color, width: float = 1.8) -> void:
	if pts.size() < 2:
		return
	if _recording:
		var arr: Array = []
		for p in pts:
			arr.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
		_recorded_cmds.append({
			"t": "polyline",
			"pts": arr,
			"stroke": col.to_html(true),
			"w": snappedf(width, 0.01),
		})
		return
	draw_polyline(pts, col, width, true)


func _line(a: Vector2, b: Vector2, col: Color, width: float = 1.8) -> void:
	if _recording:
		_recorded_cmds.append({
			"t": "line",
			"a": [snappedf(a.x, 0.01), snappedf(a.y, 0.01)],
			"b": [snappedf(b.x, 0.01), snappedf(b.y, 0.01)],
			"stroke": col.to_html(true),
			"w": snappedf(width, 0.01),
		})
		return
	draw_line(a, b, col, width, true)


func _circle(center: Vector2, radius: float, fill: Color, stroke: Color = Color(0, 0, 0, 0), width: float = 1.5) -> void:
	if radius <= 0.1:
		return
	if _recording:
		_recorded_cmds.append({
			"t": "circle",
			"c": [snappedf(center.x, 0.01), snappedf(center.y, 0.01)],
			"r": snappedf(radius, 0.01),
			"fill": fill.to_html(true),
			"stroke": stroke.to_html(true) if stroke.a > 0.001 else "",
			"w": snappedf(width, 0.01),
		})
		return
	draw_circle(center, radius, fill)
	if stroke.a > 0.001:
		draw_arc(center, radius, 0.0, TAU, 18, stroke, width, true)


func _ellipse_poly(center: Vector2, rx: float, ry: float, rot: float = 0.0, segs: int = 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cr := cos(rot)
	var sr := sin(rot)
	for i in range(segs):
		var ang := TAU * float(i) / float(segs)
		var lx := cos(ang) * rx
		var ly := sin(ang) * ry
		pts.append(center + Vector2(lx * cr - ly * sr, lx * sr + ly * cr))
	return pts


# ------------------------------------------------------------------------------
# 复用绘本建筑构件（保持暖棕描边、柔投影与等距透视一致）
# ------------------------------------------------------------------------------
func _draw_aframe_board(base: Vector2, k: float, face_col: Color, frame_col: Color, accent_col: Color, motif: String) -> void:
	# 脚底柔和投影
	_poly(_ellipse_poly(base + Vector2(0.0, 2.0 * k), 11.0 * k, 4.8 * k), SHADOW)
	# 后撑木脚
	_line(base + Vector2(5.0 * k, -1.0 * k), base + Vector2(9.0 * k, -21.0 * k), WOOD_DARK, 2.0 * k)
	# 倾斜等距木框看板
	var p0 := base + Vector2(-9.0 * k, -3.0 * k)
	var p1 := base + Vector2(5.5 * k, 2.0 * k)
	var p2 := base + Vector2(7.0 * k, -21.0 * k)
	var p3 := base + Vector2(-7.5 * k, -26.0 * k)
	_poly(PackedVector2Array([p0, p1, p2, p3]), frame_col, INK, 1.7 * k)
	# 内嵌粉笔/木板面
	var i0 := p0.lerp(p2, 0.14)
	var i1 := p1.lerp(p3, 0.14)
	var i2 := p2.lerp(p0, 0.14)
	var i3 := p3.lerp(p1, 0.14)
	_poly(PackedVector2Array([i0, i1, i2, i3]), face_col, INK_SOFT, 1.0 * k)
	var mid := (i0 + i1 + i2 + i3) * 0.25
	match motif:
		"fish":
			_poly(_ellipse_poly(mid + Vector2(-1.0 * k, -2.5 * k), 4.2 * k, 2.2 * k, 0.22, 10), accent_col, INK, 1.0 * k)
			_poly(PackedVector2Array([
				mid + Vector2(2.6 * k, -1.5 * k),
				mid + Vector2(5.4 * k, -3.6 * k),
				mid + Vector2(4.6 * k, 0.4 * k),
			]), accent_col, INK, 0.9 * k)
			_line(mid + Vector2(-4.2 * k, 2.8 * k), mid + Vector2(3.6 * k, 5.2 * k), CREAM, 1.3 * k)
		"coffee":
			_poly(PackedVector2Array([
				mid + Vector2(-3.4 * k, -2.5 * k),
				mid + Vector2(2.8 * k, -0.8 * k),
				mid + Vector2(1.8 * k, 3.4 * k),
				mid + Vector2(-2.6 * k, 2.0 * k),
			]), CREAM, INK, 1.0 * k)
			_line(mid + Vector2(-1.0 * k, -4.2 * k), mid + Vector2(-0.2 * k, -6.6 * k), accent_col, 1.2 * k)
			_line(mid + Vector2(1.2 * k, -3.5 * k), mid + Vector2(2.0 * k, -5.8 * k), accent_col, 1.2 * k)
		"paw":
			_circle(mid + Vector2(0.0, 1.5 * k), 2.8 * k, accent_col, INK, 0.9 * k)
			for off in [Vector2(-3.2, -2.0), Vector2(-1.0, -3.6), Vector2(1.4, -3.2), Vector2(3.4, -1.2)]:
				_circle(mid + off * k, 1.3 * k, accent_col, INK, 0.7 * k)
		"yuzu":
			_circle(mid + Vector2(0.0, -0.5 * k), 3.6 * k, accent_col, INK, 1.0 * k)
			_poly(_ellipse_poly(mid + Vector2(2.2 * k, -4.0 * k), 2.2 * k, 1.1 * k, -0.5, 8), LEAF, INK, 0.8 * k)
		"pumpkin":
			_poly(_ellipse_poly(mid + Vector2(0.0, 0.5 * k), 4.0 * k, 3.0 * k, 0.1, 10), accent_col, INK, 1.0 * k)
			_line(mid + Vector2(0.0, -2.2 * k), mid + Vector2(0.8 * k, -4.6 * k), LEAF, 1.4 * k)
		_:
			_line(mid + Vector2(-3.5 * k, -2.0 * k), mid + Vector2(3.5 * k, 0.5 * k), accent_col, 1.8 * k)
			_line(mid + Vector2(-3.5 * k, 2.0 * k), mid + Vector2(2.5 * k, 4.0 * k), CREAM, 1.4 * k)


func _draw_scalloped_awning(a: Vector2, b: Vector2, drop: Vector2, stripes: int, col_a: Color, col_b: Color, k: float) -> void:
	# 遮棚底部柔和投下阴影
	_poly(PackedVector2Array([
		a + drop * 0.25, b + drop * 0.25,
		b + drop * 1.18, a + drop * 1.18,
	]), SHADOW)
	var n := maxi(2, stripes)
	for i in range(n):
		var t0 := float(i) / float(n)
		var t1 := float(i + 1) / float(n)
		var top0 := a.lerp(b, t0)
		var top1 := a.lerp(b, t1)
		var bot0 := top0 + drop
		var bot1 := top1 + drop
		var mid_bot := bot0.lerp(bot1, 0.5) + Vector2(0.0, 3.6 * k)
		var col := col_a if (i % 2 == 0) else col_b
		_poly(PackedVector2Array([top0, top1, bot1, mid_bot, bot0]), col, INK, 1.35 * k)
	# 上缘高光边
	_line(a, b, WOOD_DARK, 2.2 * k)


func _draw_lantern_garland(a: Vector2, b: Vector2, sag: float, count: int, k: float, body_col: Color = Color(0, 0, 0, 0), is_bunting: bool = false, bunt_a: Color = CORAL, bunt_b: Color = GOLD_LIT) -> void:
	var n := maxi(2, count)
	var cord := PackedVector2Array()
	for s in range(13):
		var t := float(s) / 12.0
		cord.append(a.lerp(b, t) + Vector2(0.0, sin(t * PI) * sag * k))
	_polyline(cord, INK_SOFT, 1.4 * k)

	var fill_c := body_col if body_col.a > 0.01 else _lantern_fill()
	for i in range(n):
		var t := (float(i) + 0.5) / float(n)
		var p := a.lerp(b, t) + Vector2(0.0, sin(t * PI) * sag * k)
		if is_bunting:
			var t_l := maxf(0.0, t - 0.36 / float(n))
			var t_r := minf(1.0, t + 0.36 / float(n))
			var pl := a.lerp(b, t_l) + Vector2(0.0, sin(t_l * PI) * sag * k)
			var pr := a.lerp(b, t_r) + Vector2(0.0, sin(t_r * PI) * sag * k)
			var tip := p + Vector2(0.0, 9.0 * k)
			var bc := bunt_a if (i % 2 == 0) else bunt_b
			_poly(PackedVector2Array([pl, pr, tip]), bc, INK, 1.2 * k)
		else:
			if _is_night:
				_circle(p + Vector2(0.0, 4.5 * k), 6.2 * k, Color(GOLD_LIT.r, GOLD_LIT.g, GOLD_LIT.b, 0.24))
			_line(p, p + Vector2(0.0, 2.2 * k), INK, 1.1 * k)
			_poly(_ellipse_poly(p + Vector2(0.0, 5.2 * k), 3.6 * k, 4.4 * k, 0.0, 12), fill_c, INK, 1.2 * k)
			_circle(p + Vector2(-0.9 * k, 4.0 * k), 1.2 * k, Color(1.0, 1.0, 0.94, 0.85))


func _draw_planter_pot(base: Vector2, k: float, pot_col: Color, blossom_a: Color, blossom_b: Color) -> void:
	_poly(_ellipse_poly(base + Vector2(0.0, 2.0 * k), 10.0 * k, 4.2 * k), SHADOW)
	_poly(PackedVector2Array([
		base + Vector2(-8.0 * k, -10.0 * k),
		base + Vector2(8.0 * k, -10.0 * k),
		base + Vector2(6.0 * k, 1.5 * k),
		base + Vector2(-6.0 * k, 1.5 * k),
	]), pot_col, INK, 1.5 * k)
	_poly(PackedVector2Array([
		base + Vector2(-9.2 * k, -12.5 * k),
		base + Vector2(9.2 * k, -12.5 * k),
		base + Vector2(8.5 * k, -9.2 * k),
		base + Vector2(-8.5 * k, -9.2 * k),
	]), pot_col.lightened(0.14), INK, 1.4 * k)
	for leaf_off in [Vector2(-5.5, -15.0), Vector2(0.0, -17.5), Vector2(5.5, -15.0), Vector2(-2.2, -13.5), Vector2(2.6, -13.5)]:
		_circle(base + leaf_off * k, 4.0 * k, LEAF, INK, 1.1 * k)
	_circle(base + Vector2(-3.8 * k, -16.2 * k), 2.5 * k, blossom_a, INK, 0.9 * k)
	_circle(base + Vector2(1.0 * k, -19.2 * k), 2.7 * k, blossom_b, INK, 0.9 * k)
	_circle(base + Vector2(4.5 * k, -15.6 * k), 2.3 * k, blossom_a, INK, 0.9 * k)


func _draw_gold_emblem_badge(center: Vector2, radius: float, k: float, inner_col: Color) -> void:
	# 旗舰屋脊圆盾徽章底托（暖金双环 + 左上高光，绝不用排星）
	_circle(center + Vector2(0.0, 1.8 * k), radius * 1.04, SHADOW)
	_circle(center, radius, GOLD_MID, INK, 1.8 * k)
	_circle(center, radius * 0.78, inner_col, GOLD_DARK, 1.2 * k)
	_circle(center + Vector2(-radius * 0.28, -radius * 0.28), radius * 0.20, Color(1.0, 0.99, 0.9, 0.72))


func _draw_swallowtail_pennant(pole_base: Vector2, height: float, flag_w: float, dir: float, k: float, col_main: Color, col_stripe: Color) -> void:
	var top := pole_base + Vector2(0.0, -height * k)
	_line(pole_base, top, WOOD_DARK, 2.4 * k)
	_circle(top, 2.6 * k, GOLD_LIT, INK, 1.2 * k)
	var f0 := top + Vector2(0.0, 2.5 * k)
	var f1 := f0 + Vector2(flag_w * dir * k, 4.0 * k)
	var notch := f0 + Vector2(flag_w * 0.74 * dir * k, 8.2 * k)
	var f2 := f0 + Vector2(flag_w * dir * k, 12.2 * k)
	var f3 := f0 + Vector2(0.0, 12.6 * k)
	_poly(PackedVector2Array([f0, f1, notch, f2, f3]), col_main, INK, 1.5 * k)
	_line(f0.lerp(f3, 0.5), notch, col_stripe, 2.0 * k)


# ==============================================================================
# 1. 鲜食猫饭馆 (shop_cat_meal)
# ==============================================================================
func _draw_shop_cat_meal(tier: int) -> void:
	var k := _sc()

	# Lv.2：门口今日鲜食立牌 + 左侧餐桌加摆三文鱼鲜食汤碗陈列
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		_draw_aframe_board(_pt(0.83, 0.74), p2, Color("#4D5B4E"), WOOD_LIT, CORAL, "fish")
		# 左侧外摆桌上的暖陶鲜食汤碗（贴合原图餐桌 (0.24, 0.76)）
		var tbl := _pt(0.24, 0.735)
		_poly(_ellipse_poly(tbl + Vector2(0.0, 1.8 * p2), 6.5 * p2, 3.0 * p2), SHADOW)
		_poly(PackedVector2Array([
			tbl + Vector2(-5.5 * p2, -2.5 * p2),
			tbl + Vector2(5.5 * p2, -2.5 * p2),
			tbl + Vector2(4.0 * p2, 2.4 * p2),
			tbl + Vector2(-4.0 * p2, 2.4 * p2),
		]), CORAL, INK, 1.3 * p2)
		_poly(_ellipse_poly(tbl + Vector2(0.0, -2.5 * p2), 5.6 * p2, 2.3 * p2), CREAM, INK, 1.1 * p2)
		_circle(tbl + Vector2(-1.4 * p2, -2.7 * p2), 1.6 * p2, GOLD_LIT)
		_circle(tbl + Vector2(1.8 * p2, -2.2 * p2), 1.4 * p2, CORAL)

	# Lv.3：前右门檐暖橙条纹短遮棚 + 暖灯串 + 左侧香草花架
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		_draw_scalloped_awning(_pt(0.46, 0.585), _pt(0.86, 0.405), Vector2(4.5 * p3, 12.0 * p3), 6, CORAL, CREAM, p3)
		_draw_lantern_garland(_pt(0.47, 0.625), _pt(0.85, 0.445), 7.0, 4, p3)
		_draw_planter_pot(_pt(0.11, 0.72), p3 * 0.92, WOOD_MID, CORAL, GOLD_LIT)

	# Lv.4：屋脊猫耳金汤锅专属徽章 + 招牌金饰流苏 + 门前迎宾织毯
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		# 门前温暖迎宾垫（贴合等距地砖）
		var mat_c := _pt(0.70, 0.79)
		_poly(PackedVector2Array([
			mat_c + Vector2(-13.0 * p4, 0.0),
			mat_c + Vector2(2.0 * p4, -7.5 * p4),
			mat_c + Vector2(15.0 * p4, -1.0 * p4),
			mat_c + Vector2(0.0, 6.5 * p4),
		]), CORAL_DARK, INK, 1.3 * p4)
		_poly(PackedVector2Array([
			mat_c + Vector2(-9.0 * p4, 0.0),
			mat_c + Vector2(2.0 * p4, -5.2 * p4),
			mat_c + Vector2(11.0 * p4, -1.0 * p4),
			mat_c + Vector2(0.0, 4.2 * p4),
		]), GOLD_LIT, CORAL, 0.9 * p4)
		# 屋顶鱼形木牌两侧垂挂喜庆红金流苏
		for uv_t in [Vector2(0.555, 0.455), Vector2(0.735, 0.375)]:
			var tp := _pt(uv_t.x, uv_t.y)
			_line(tp, tp + Vector2(0.0, 9.0 * p4), GOLD_MID, 1.8 * p4)
			_poly(PackedVector2Array([
				tp + Vector2(0.0, 7.5 * p4),
				tp + Vector2(-2.6 * p4, 14.0 * p4),
				tp + Vector2(2.6 * p4, 14.0 * p4),
			]), CORAL, INK, 1.1 * p4)
		# 屋脊旗舰徽：猫耳金锅（定位在右屋脊坡顶 (0.63, 0.18)，严格低于 _label 底边）
		var crest := _pt(0.63, 0.18)
		_draw_gold_emblem_badge(crest, 12.5 * p4, p4, CREAM)
		# 两只尖尖猫耳
		_poly(PackedVector2Array([
			crest + Vector2(-9.5 * p4, -7.0 * p4),
			crest + Vector2(-6.5 * p4, -16.5 * p4),
			crest + Vector2(-1.5 * p4, -10.5 * p4),
		]), GOLD_LIT, INK, 1.5 * p4)
		_poly(PackedVector2Array([
			crest + Vector2(9.5 * p4, -7.0 * p4),
			crest + Vector2(6.5 * p4, -16.5 * p4),
			crest + Vector2(1.5 * p4, -10.5 * p4),
		]), GOLD_LIT, INK, 1.5 * p4)
		# 徽章内一只热气腾腾的暖金小鱼汤锅剪影
		_poly(PackedVector2Array([
			crest + Vector2(-6.2 * p4, -1.0 * p4),
			crest + Vector2(6.2 * p4, -1.0 * p4),
			crest + Vector2(4.6 * p4, 5.2 * p4),
			crest + Vector2(-4.6 * p4, 5.2 * p4),
		]), CORAL, INK, 1.2 * p4)
		_line(crest + Vector2(-7.0 * p4, -1.2 * p4), crest + Vector2(7.0 * p4, -1.2 * p4), GOLD_DARK, 2.0 * p4)
		_circle(crest + Vector2(0.0, -4.0 * p4), 2.0 * p4, GOLD_LIT, INK, 1.0 * p4)


# ==============================================================================
# 2. 蓬松洗护屋 (shop_grooming)
# ==============================================================================
func _draw_shop_grooming(tier: int) -> void:
	var k := _sc()

	# Lv.2：左门旁复古洗护旋彩灯柱 + 中窗下毛巾香波陈列木架
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		var pole_b := _pt(0.105, 0.65)
		_poly(_ellipse_poly(pole_b + Vector2(0.0, 2.0 * p2), 6.2 * p2, 2.8 * p2), SHADOW)
		_poly(PackedVector2Array([
			pole_b + Vector2(-4.2 * p2, -24.0 * p2),
			pole_b + Vector2(4.2 * p2, -24.0 * p2),
			pole_b + Vector2(4.2 * p2, 0.0),
			pole_b + Vector2(-4.2 * p2, 0.0),
		]), CREAM, INK, 1.5 * p2)
		for si in range(3):
			var sy := -20.0 + float(si) * 7.5
			var sc_col := SKY if (si % 2 == 0) else PINK_SOFT
			_poly(PackedVector2Array([
				pole_b + Vector2(-3.8 * p2, sy * p2),
				pole_b + Vector2(3.8 * p2, (sy - 2.6) * p2),
				pole_b + Vector2(3.8 * p2, (sy + 1.2) * p2),
				pole_b + Vector2(-3.8 * p2, (sy + 3.8) * p2),
			]), sc_col)
		_circle(pole_b + Vector2(0.0, -26.5 * p2), 4.6 * p2, SKY, INK, 1.4 * p2)
		# 中窗下折叠毛巾与洗护瓶小木架
		var caddy := _pt(0.46, 0.84)
		_poly(_ellipse_poly(caddy + Vector2(0.0, 2.0 * p2), 10.5 * p2, 4.2 * p2), SHADOW)
		_poly(PackedVector2Array([
			caddy + Vector2(-9.5 * p2, -7.5 * p2),
			caddy + Vector2(6.5 * p2, -1.0 * p2),
			caddy + Vector2(6.5 * p2, 5.0 * p2),
			caddy + Vector2(-9.5 * p2, -1.5 * p2),
		]), WOOD_LIT, INK, 1.4 * p2)
		# 蓬松粉白毛巾卷与淡蓝香波瓶
		_poly(_ellipse_poly(caddy + Vector2(-3.2 * p2, -7.2 * p2), 4.6 * p2, 2.6 * p2, 0.35, 10), PINK_SOFT, INK, 1.1 * p2)
		_poly(_ellipse_poly(caddy + Vector2(2.0 * p2, -5.0 * p2), 4.2 * p2, 2.4 * p2, 0.35, 10), CREAM, INK, 1.1 * p2)
		_poly(PackedVector2Array([
			caddy + Vector2(4.2 * p2, -12.0 * p2),
			caddy + Vector2(7.6 * p2, -10.8 * p2),
			caddy + Vector2(7.6 * p2, -4.5 * p2),
			caddy + Vector2(4.2 * p2, -5.7 * p2),
		]), SKY, INK, 1.1 * p2)

	# Lv.3：右侧拱形浴缸窗条纹遮阳棚 + 屋檐粉白花篮与柔珠灯串
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		_draw_scalloped_awning(_pt(0.67, 0.55), _pt(0.89, 0.45), Vector2(4.5 * p3, 12.5 * p3), 5, SKY, CREAM, p3)
		_draw_lantern_garland(_pt(0.63, 0.455), _pt(0.90, 0.345), 6.5, 4, p3, CREAM if not _is_night else LANTERN_NIGHT)
		_draw_planter_pot(_pt(0.90, 0.77), p3 * 0.90, SKY, PINK_SOFT, CREAM)

	# Lv.4：肉垫大招牌顶部金冠泡泡徽 + 屋顶珍珠花环 + 门角粉金蝴蝶结
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		# 肉垫招牌顶部的专属金冠泡泡徽（严格低于 label_y = -248）
		var crown := _pt(0.35, 0.195)
		_poly(PackedVector2Array([
			crown + Vector2(-11.0 * p4, 4.0 * p4),
			crown + Vector2(-12.5 * p4, -6.5 * p4),
			crown + Vector2(-5.5 * p4, -1.5 * p4),
			crown + Vector2(0.0, -10.5 * p4),
			crown + Vector2(5.5 * p4, -1.5 * p4),
			crown + Vector2(12.5 * p4, -6.5 * p4),
			crown + Vector2(11.0 * p4, 4.0 * p4),
		]), GOLD_LIT, INK, 1.7 * p4)
		_circle(crown + Vector2(0.0, -11.5 * p4), 2.5 * p4, PINK_SOFT, INK, 1.1 * p4)
		_circle(crown + Vector2(-12.5 * p4, -7.2 * p4), 2.1 * p4, SKY, INK, 1.0 * p4)
		_circle(crown + Vector2(12.5 * p4, -7.2 * p4), 2.1 * p4, SKY, INK, 1.0 * p4)
		# 招牌两侧轻盈珠光泡泡饰环
		_circle(_pt(0.18, 0.25), 5.0 * p4, Color(SKY.r, SKY.g, SKY.b, 0.45), CREAM, 1.4 * p4)
		_circle(_pt(0.51, 0.39), 5.5 * p4, Color(PINK_SOFT.r, PINK_SOFT.g, PINK_SOFT.b, 0.45), CREAM, 1.4 * p4)
		# 建筑前角温柔粉金蝴蝶结
		var bow := _pt(0.605, 0.52)
		_poly(PackedVector2Array([
			bow, bow + Vector2(-9.0 * p4, -4.5 * p4), bow + Vector2(-8.0 * p4, 4.5 * p4)
		]), PINK_SOFT, INK, 1.3 * p4)
		_poly(PackedVector2Array([
			bow, bow + Vector2(9.0 * p4, -4.5 * p4), bow + Vector2(8.0 * p4, 4.5 * p4)
		]), PINK_SOFT, INK, 1.3 * p4)
		_circle(bow, 3.2 * p4, GOLD_LIT, INK, 1.2 * p4)


# ==============================================================================
# 3. 炙烤小鱼干摊 (shop_grilled_fish)
# ==============================================================================
func _draw_shop_grilled_fish(tier: int) -> void:
	var k := _sc()

	# Lv.2：左前角和风烤鱼立幡 + 左台面竹签桶与调料罐
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		var flag_b := _pt(0.17, 0.81)
		_poly(_ellipse_poly(flag_b + Vector2(0.0, 2.0 * p2), 6.0 * p2, 2.6 * p2), SHADOW)
		_line(flag_b, flag_b + Vector2(0.0, -44.0 * p2), WOOD_DARK, 2.4 * p2)
		_line(flag_b + Vector2(0.0, -41.0 * p2), flag_b + Vector2(-15.0 * p2, -37.0 * p2), WOOD_DARK, 2.0 * p2)
		_poly(PackedVector2Array([
			flag_b + Vector2(-1.5 * p2, -40.5 * p2),
			flag_b + Vector2(-14.5 * p2, -37.0 * p2),
			flag_b + Vector2(-14.5 * p2, -13.5 * p2),
			flag_b + Vector2(-1.5 * p2, -17.0 * p2),
		]), CORAL, INK, 1.5 * p2)
		# 立幡内金色小鱼图案
		var fm := flag_b + Vector2(-8.0 * p2, -27.0 * p2)
		_poly(_ellipse_poly(fm, 2.6 * p2, 4.8 * p2, 0.08, 10), GOLD_LIT, INK, 1.0 * p2)
		_poly(PackedVector2Array([
			fm + Vector2(0.0, 4.5 * p2),
			fm + Vector2(-3.0 * p2, 8.2 * p2),
			fm + Vector2(3.0 * p2, 8.2 * p2),
		]), GOLD_LIT, INK, 0.9 * p2)
		# 左前柜台竹签桶
		var jar := _pt(0.32, 0.77)
		_poly(PackedVector2Array([
			jar + Vector2(-4.0 * p2, -8.5 * p2),
			jar + Vector2(4.0 * p2, -8.5 * p2),
			jar + Vector2(3.2 * p2, 1.0 * p2),
			jar + Vector2(-3.2 * p2, 1.0 * p2),
		]), WOOD_LIT, INK, 1.3 * p2)
		for sx in [-2.0, 0.0, 2.0]:
			_line(jar + Vector2(sx * p2, -8.5 * p2), jar + Vector2((sx * 1.4) * p2, -14.5 * p2), CREAM, 1.2 * p2)

	# Lv.3：双侧檐下暖灯笼串 + 右侧备餐小竹棚
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		_draw_lantern_garland(_pt(0.18, 0.49), _pt(0.45, 0.61), 6.5, 3, p3, CORAL if not _is_night else LANTERN_NIGHT)
		_draw_lantern_garland(_pt(0.49, 0.59), _pt(0.84, 0.43), 6.0, 4, p3)
		_draw_scalloped_awning(_pt(0.76, 0.53), _pt(0.88, 0.59), Vector2(-3.0 * p3, 9.5 * p3), 3, WOOD_LIT, CREAM, p3)

	# Lv.4：屋脊大金鱼跃瓦雕牌 + 注连绳金穗 + 右前炭火小暖炉
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		# 屋脊跃起的金色烤鱼雕牌（定位在屋脊中段 (0.49, 0.255)，严格低于 label_y = -255）
		var fish_c := _pt(0.49, 0.255)
		_line(fish_c + Vector2(-14.0 * p4, 8.0 * p4), fish_c + Vector2(14.0 * p4, -5.0 * p4), WOOD_DARK, 3.0 * p4)
		_poly(PackedVector2Array([
			fish_c + Vector2(-15.5 * p4, 2.0 * p4),
			fish_c + Vector2(-7.0 * p4, -8.0 * p4),
			fish_c + Vector2(5.0 * p4, -10.5 * p4),
			fish_c + Vector2(13.0 * p4, -4.5 * p4),
			fish_c + Vector2(6.5 * p4, 3.5 * p4),
			fish_c + Vector2(-6.0 * p4, 6.0 * p4),
		]), GOLD_LIT, INK, 1.8 * p4)
		# 鱼尾与背鳍
		_poly(PackedVector2Array([
			fish_c + Vector2(12.0 * p4, -4.5 * p4),
			fish_c + Vector2(20.5 * p4, -11.5 * p4),
			fish_c + Vector2(18.5 * p4, -1.0 * p4),
		]), GOLD_MID, INK, 1.5 * p4)
		_circle(fish_c + Vector2(-9.5 * p4, -0.5 * p4), 1.8 * p4, INK)
		# 金鳞短弧纹
		_line(fish_c + Vector2(-3.0 * p4, -3.5 * p4), fish_c + Vector2(1.0 * p4, 0.8 * p4), GOLD_DARK, 1.3 * p4)
		_line(fish_c + Vector2(2.0 * p4, -5.0 * p4), fish_c + Vector2(5.5 * p4, -0.8 * p4), GOLD_DARK, 1.3 * p4)
		# 右前角炭火陶钵暖炉
		var pot := _pt(0.86, 0.74)
		_poly(_ellipse_poly(pot + Vector2(0.0, 2.5 * p4), 7.5 * p4, 3.2 * p4), SHADOW)
		_poly(_ellipse_poly(pot + Vector2(0.0, -3.5 * p4), 7.2 * p4, 6.0 * p4, 0.0, 12), CORAL_DARK, INK, 1.4 * p4)
		_poly(_ellipse_poly(pot + Vector2(0.0, -6.5 * p4), 5.6 * p4, 2.2 * p4, 0.0, 10), GOLD_LIT if _is_night else CORAL, INK, 1.1 * p4)


# ==============================================================================
# 4. 踩奶按摩馆 (shop_massage)
# ==============================================================================
func _draw_shop_massage(tier: int) -> void:
	var k := _sc()

	# Lv.2：右侧和风肉垫立牌 + 廊台香薰毛巾小托盘
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		_draw_aframe_board(_pt(0.77, 0.78), p2, CREAM, WOOD_MID, PINK_SOFT, "paw")
		# 廊台香薰精油小陶壶（贴合左前廊台 (0.40, 0.80)）
		var tray := _pt(0.41, 0.83)
		_poly(_ellipse_poly(tray, 8.0 * p2, 3.6 * p2), WOOD_LIT, INK, 1.2 * p2)
		_circle(tray + Vector2(-2.2 * p2, -3.5 * p2), 3.0 * p2, PINK_SOFT, INK, 1.1 * p2)
		_circle(tray + Vector2(2.6 * p2, -2.5 * p2), 2.4 * p2, CREAM, INK, 1.1 * p2)

	# Lv.3：檐下樱色遮阳暖帘与风铃 + 左侧石灯笼 + 竹盆开花点缀
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		_draw_scalloped_awning(_pt(0.54, 0.535), _pt(0.81, 0.415), Vector2(3.5 * p3, 10.5 * p3), 5, PINK_SOFT, CREAM, p3)
		# 右檐下玲珑风铃
		var chime := _pt(0.825, 0.44)
		_line(chime, chime + Vector2(0.0, 6.0 * p3), INK, 1.2 * p3)
		_circle(chime + Vector2(0.0, 8.5 * p3), 3.5 * p3, SKY, INK, 1.2 * p3)
		_poly(PackedVector2Array([
			chime + Vector2(-1.6 * p3, 12.0 * p3),
			chime + Vector2(1.6 * p3, 12.0 * p3),
			chime + Vector2(2.0 * p3, 21.0 * p3),
			chime + Vector2(-2.0 * p3, 21.0 * p3),
		]), PINK_SOFT, INK, 1.0 * p3)
		# 左侧庭院暖光石灯笼
		var st := _pt(0.14, 0.74)
		_poly(_ellipse_poly(st + Vector2(0.0, 2.0 * p3), 7.5 * p3, 3.2 * p3), SHADOW)
		_poly(PackedVector2Array([
			st + Vector2(-3.5 * p3, -12.0 * p3), st + Vector2(3.5 * p3, -12.0 * p3),
			st + Vector2(5.2 * p3, 0.5 * p3), st + Vector2(-5.2 * p3, 0.5 * p3),
		]), CREAM_SHADE, INK, 1.4 * p3)
		_poly(PackedVector2Array([
			st + Vector2(-4.8 * p3, -19.5 * p3), st + Vector2(4.8 * p3, -19.5 * p3),
			st + Vector2(4.8 * p3, -12.0 * p3), st + Vector2(-4.8 * p3, -12.0 * p3),
		]), _lantern_fill(), INK, 1.3 * p3)
		_poly(PackedVector2Array([
			st + Vector2(-8.2 * p3, -19.2 * p3), st + Vector2(0.0, -25.5 * p3), st + Vector2(8.2 * p3, -19.2 * p3),
		]), CREAM_SHADE.darkened(0.08), INK, 1.5 * p3)

	# Lv.4：屋脊金铃肉垫专属徽 + 双端金脊头 + 廊台暖茶软枕升级
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		# 屋脊双端金饰脊头
		for r_uv in [Vector2(0.32, 0.305), Vector2(0.645, 0.185)]:
			var rp := _pt(r_uv.x, r_uv.y)
			_circle(rp, 4.5 * p4, GOLD_LIT, INK, 1.4 * p4)
			_circle(rp + Vector2(0.0, -3.2 * p4), 2.2 * p4, GOLD_MID, INK, 1.0 * p4)
		# 屋脊中央金铃肉垫专属徽（(0.49, 0.225)，严格低于 label_y = -238）
		var crest := _pt(0.49, 0.225)
		_draw_gold_emblem_badge(crest, 12.0 * p4, p4, CREAM)
		_circle(crest + Vector2(0.0, 2.2 * p4), 4.0 * p4, PINK_SOFT, INK, 1.1 * p4)
		for toe in [Vector2(-4.5, -2.5), Vector2(-1.6, -4.6), Vector2(1.6, -4.6), Vector2(4.5, -2.5)]:
			_circle(crest + toe * p4, 1.7 * p4, PINK_SOFT, INK, 0.9 * p4)
		# 徽章上方小巧金丝结
		_circle(crest + Vector2(0.0, -13.0 * p4), 3.0 * p4, GOLD_LIT, INK, 1.2 * p4)


# ==============================================================================
# 5. 猫薄荷咖啡馆 (shop_catnip_cafe)
# ==============================================================================
func _draw_shop_catnip_cafe(tier: int) -> void:
	var k := _sc()

	# Lv.2：门前薄荷特调黑板立牌 + 户外圆桌手冲拉花咖啡套装
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		_draw_aframe_board(_pt(0.84, 0.74), p2, Color("#2F4D3E"), MINT, MINT, "coffee")
		# 左侧圆桌 (0.34, 0.735) 上的拉花咖啡杯与小茶壶
		var cup := _pt(0.335, 0.72)
		_poly(_ellipse_poly(cup + Vector2(0.0, 2.0 * p2), 5.0 * p2, 2.2 * p2), CREAM, INK, 1.0 * p2)
		_poly(PackedVector2Array([
			cup + Vector2(-3.2 * p2, -3.5 * p2), cup + Vector2(3.2 * p2, -3.5 * p2),
			cup + Vector2(2.4 * p2, 1.6 * p2), cup + Vector2(-2.4 * p2, 1.6 * p2),
		]), CREAM, INK, 1.2 * p2)
		_poly(_ellipse_poly(cup + Vector2(0.0, -3.5 * p2), 3.2 * p2, 1.3 * p2), WOOD_MID)

	# Lv.3：左窗迷你薄荷条纹遮棚 + 檐下暖灯串 + 左侧藤蔓花拱架
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		_draw_scalloped_awning(_pt(0.24, 0.515), _pt(0.41, 0.60), Vector2(-4.0 * p3, 10.5 * p3), 4, MINT, CREAM, p3)
		_draw_lantern_garland(_pt(0.50, 0.575), _pt(0.82, 0.445), 6.5, 4, p3)
		# 左侧铁艺薄荷花盆架
		_draw_planter_pot(_pt(0.12, 0.74), p3 * 0.92, MINT_DARK, CREAM, GOLD_LIT)

	# Lv.4：屋脊金杯薄荷猫耳徽 + 户外薄荷金边遮阳伞 + 老虎窗金边饰
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		# 户外圆桌旁薄荷条纹遮阳伞（贴合左前露台 (0.24, 0.67)，不挡招牌与门）
		var u_base := _pt(0.245, 0.75)
		var u_top := _pt(0.245, 0.615)
		_line(u_base, u_top, WOOD_DARK, 2.2 * p4)
		var ribs: Array[Vector2] = [
			u_top + Vector2(-19.0 * p4, 8.5 * p4),
			u_top + Vector2(-9.5 * p4, 12.0 * p4),
			u_top + Vector2(0.0, 13.0 * p4),
			u_top + Vector2(9.5 * p4, 12.0 * p4),
			u_top + Vector2(19.0 * p4, 8.5 * p4),
		]
		for ri in range(ribs.size() - 1):
			var uc := MINT if (ri % 2 == 0) else CREAM
			_poly(PackedVector2Array([u_top, ribs[ri], ribs[ri + 1]]), uc, INK, 1.3 * p4)
		_circle(u_top, 2.8 * p4, GOLD_LIT, INK, 1.1 * p4)
		# 屋脊金杯猫薄荷专属徽（(0.49, 0.175)，严格低于 label_y = -250）
		var crest := _pt(0.49, 0.175)
		_draw_gold_emblem_badge(crest, 12.0 * p4, p4, MINT)
		# 金杯剪影与两片薄荷叶
		_poly(PackedVector2Array([
			crest + Vector2(-5.4 * p4, -2.2 * p4), crest + Vector2(5.4 * p4, -2.2 * p4),
			crest + Vector2(3.8 * p4, 4.8 * p4), crest + Vector2(-3.8 * p4, 4.8 * p4),
		]), CREAM, INK, 1.2 * p4)
		_poly(_ellipse_poly(crest + Vector2(-4.0 * p4, -9.5 * p4), 4.8 * p4, 2.2 * p4, -0.5, 10), LEAF_LIT, INK, 1.1 * p4)
		_poly(_ellipse_poly(crest + Vector2(4.0 * p4, -9.5 * p4), 4.8 * p4, 2.2 * p4, 0.5, 10), LEAF_LIT, INK, 1.1 * p4)


# ==============================================================================
# 6. 汪汪大骨头烧烤摊 (shop_dog_bbq - 扩展包)
# ==============================================================================
func _draw_shop_dog_bbq(tier: int) -> void:
	var k := _sc()

	# Lv.2：前右柜面手绘大骨价目牌 + 前左香料烤串展示框
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		# 挂在右前木栏上的等距木牌 (0.71, 0.74)
		var sp := _pt(0.71, 0.75)
		_poly(PackedVector2Array([
			sp + Vector2(-15.0 * p2, -3.5 * p2),
			sp + Vector2(13.0 * p2, -16.5 * p2),
			sp + Vector2(13.0 * p2, 3.0 * p2),
			sp + Vector2(-15.0 * p2, 16.0 * p2),
		]), WOOD_DARK, INK, 1.6 * p2)
		_poly(PackedVector2Array([
			sp + Vector2(-12.5 * p2, -2.2 * p2),
			sp + Vector2(10.5 * p2, -12.8 * p2),
			sp + Vector2(10.5 * p2, 1.2 * p2),
			sp + Vector2(-12.5 * p2, 11.8 * p2),
		]), CREAM, INK_SOFT, 1.0 * p2)
		# 价目牌上的小骨头与火苗
		_line(sp + Vector2(-6.0 * p2, 3.0 * p2), sp + Vector2(5.5 * p2, -2.2 * p2), CORAL, 2.6 * p2)
		_circle(sp + Vector2(-6.5 * p2, 2.2 * p2), 2.1 * p2, CORAL, INK, 0.8 * p2)
		_circle(sp + Vector2(-5.5 * p2, 4.4 * p2), 2.1 * p2, CORAL, INK, 0.8 * p2)
		_circle(sp + Vector2(5.2 * p2, -3.4 * p2), 2.1 * p2, CORAL, INK, 0.8 * p2)
		_circle(sp + Vector2(6.2 * p2, -1.2 * p2), 2.1 * p2, CORAL, INK, 0.8 * p2)
		# 左前柜面小烤串木盒
		var box := _pt(0.28, 0.76)
		_poly(PackedVector2Array([
			box + Vector2(-11.0 * p2, -9.0 * p2),
			box + Vector2(10.0 * p2, 1.0 * p2),
			box + Vector2(10.0 * p2, 12.0 * p2),
			box + Vector2(-11.0 * p2, 2.0 * p2),
		]), WOOD_MID, INK, 1.5 * p2)
		for bi in range(3):
			var bp := box + Vector2((-5.5 + float(bi) * 5.2) * p2, (-3.0 + float(bi) * 2.4) * p2)
			_line(bp + Vector2(0.0, -7.0 * p2), bp + Vector2(0.0, 2.5 * p2), CREAM, 1.5 * p2)
			_circle(bp + Vector2(0.0, -4.5 * p2), 2.3 * p2, CORAL, INK, 0.9 * p2)

	# Lv.3：帐篷双檐彩旗灯笼串 + 左右角暖木桶花盆
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		_draw_lantern_garland(_pt(0.11, 0.39), _pt(0.49, 0.515), 5.5, 4, p3, Color(0, 0, 0, 0), true, CORAL, GOLD_LIT)
		_draw_lantern_garland(_pt(0.51, 0.515), _pt(0.89, 0.39), 5.5, 4, p3, Color(0, 0, 0, 0), true, GOLD_LIT, CORAL)
		# 两侧檐角小暖灯笼
		for l_uv in [Vector2(0.115, 0.415), Vector2(0.885, 0.415)]:
			var lp := _pt(l_uv.x, l_uv.y)
			if _is_night:
				_circle(lp + Vector2(0.0, 7.0 * p3), 7.5 * p3, Color(GOLD_LIT.r, GOLD_LIT.g, GOLD_LIT.b, 0.24))
			_line(lp, lp + Vector2(0.0, 3.5 * p3), INK, 1.4 * p3)
			_poly(_ellipse_poly(lp + Vector2(0.0, 8.2 * p3), 4.8 * p3, 5.8 * p3, 0.0, 12), _lantern_fill(), INK, 1.4 * p3)
		_draw_planter_pot(_pt(0.11, 0.72), p3 * 0.85, WOOD_DARK, GOLD_LIT, CORAL)
		_draw_planter_pot(_pt(0.89, 0.72), p3 * 0.85, WOOD_DARK, GOLD_LIT, CORAL)

	# Lv.4：大骨看板两侧金焰月桂翼饰 + 红金柱结 + 烤炉金边升级（不向上超高，绝不碰 label_y = -248）
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		var sign_l := _pt(0.37, 0.145)
		var sign_r := _pt(0.63, 0.145)
		# 左右对称金焰徽翼，紧贴大骨招牌下侧与帐篷顶缘（严格低于 _label 底边）
		for side in [-1.0, 1.0]:
			var anchor := sign_l if side < 0.0 else sign_r
			_poly(PackedVector2Array([
				anchor + Vector2(0.0, -4.0 * p4),
				anchor + Vector2(14.0 * side * p4, -7.0 * p4),
				anchor + Vector2(10.5 * side * p4, 0.0),
				anchor + Vector2(15.0 * side * p4, 5.0 * p4),
				anchor + Vector2(0.0, 6.5 * p4),
			]), GOLD_LIT, INK, 1.5 * p4)
			_poly(PackedVector2Array([
				anchor + Vector2(2.0 * side * p4, -2.0 * p4),
				anchor + Vector2(9.5 * side * p4, -4.5 * p4),
				anchor + Vector2(8.0 * side * p4, 2.5 * p4),
			]), CORAL)
		# 前中柱顶红金流苏结
		var knot := _pt(0.50, 0.64)
		_poly(PackedVector2Array([
			knot + Vector2(-7.0 * p4, -2.5 * p4), knot + Vector2(7.0 * p4, -2.5 * p4),
			knot + Vector2(6.0 * p4, 3.0 * p4), knot + Vector2(-6.0 * p4, 3.0 * p4),
		]), CORAL, INK, 1.3 * p4)
		_circle(knot, 3.2 * p4, GOLD_LIT, INK, 1.2 * p4)
		_line(knot + Vector2(-3.0 * p4, 3.0 * p4), knot + Vector2(-5.5 * p4, 13.0 * p4), GOLD_MID, 2.0 * p4)
		_line(knot + Vector2(3.0 * p4, 3.0 * p4), knot + Vector2(5.5 * p4, 13.0 * p4), GOLD_MID, 2.0 * p4)


# ==============================================================================
# 7. 暖汤柚子温泉屋 (shop_capybara_onsen - 扩展包)
# ==============================================================================
func _draw_shop_capybara_onsen(tier: int) -> void:
	var k := _sc()

	# Lv.2：门前和风「柚子名汤」木立牌 + 池畔金柚竹篮
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		_draw_aframe_board(_pt(0.19, 0.68), p2, INDIGO, WOOD_LIT, YUZU, "yuzu")
		# 露天池畔竹篮盛满成熟金柚 (0.50, 0.74)
		var bsk := _pt(0.50, 0.74)
		_poly(_ellipse_poly(bsk + Vector2(0.0, 2.0 * p2), 8.2 * p2, 3.4 * p2), SHADOW)
		_poly(PackedVector2Array([
			bsk + Vector2(-7.5 * p2, -4.5 * p2), bsk + Vector2(7.5 * p2, -4.5 * p2),
			bsk + Vector2(5.5 * p2, 2.5 * p2), bsk + Vector2(-5.5 * p2, 2.5 * p2),
		]), WOOD_MID, INK, 1.4 * p2)
		for yo in [Vector2(-3.5, -6.2), Vector2(0.5, -7.8), Vector2(3.8, -5.8), Vector2(-0.5, -4.8)]:
			_circle(bsk + yo * p2, 2.9 * p2, YUZU, INK, 1.0 * p2)

	# Lv.3：檐下暖灯笼 + 池畔雪见石灯笼 + 竹篱后暖枫/梅枝
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		_draw_lantern_garland(_pt(0.22, 0.43), _pt(0.41, 0.515), 5.0, 3, p3)
		# 池畔前右雪见石灯笼
		var sl := _pt(0.73, 0.745)
		_poly(_ellipse_poly(sl + Vector2(0.0, 2.0 * p3), 7.5 * p3, 3.0 * p3), SHADOW)
		_poly(PackedVector2Array([
			sl + Vector2(-4.5 * p3, -9.5 * p3), sl + Vector2(4.5 * p3, -9.5 * p3),
			sl + Vector2(4.5 * p3, -2.5 * p3), sl + Vector2(-4.5 * p3, -2.5 * p3),
		]), _lantern_fill(), INK, 1.3 * p3)
		_poly(PackedVector2Array([
			sl + Vector2(-9.5 * p3, -9.2 * p3), sl + Vector2(0.0, -15.0 * p3), sl + Vector2(9.5 * p3, -9.2 * p3),
		]), CREAM_SHADE, INK, 1.5 * p3)
		# 右后竹篱外探出的暖红枫叶花枝
		var br := _pt(0.84, 0.44)
		_line(br + Vector2(10.0 * p3, 12.0 * p3), br + Vector2(-12.0 * p3, -8.0 * p3), WOOD_DARK, 2.2 * p3)
		for lo in [Vector2(-10.0, -8.0), Vector2(-3.0, -6.0), Vector2(2.0, -1.5), Vector2(-7.0, -2.0), Vector2(6.0, 3.0)]:
			_circle(br + lo * p3, 4.4 * p3, CORAL, INK, 1.1 * p3)
		_circle(br + Vector2(-6.0 * p3, -6.0 * p3), 2.5 * p3, GOLD_LIT)

	# Lv.4：青瓦屋脊金柚汤徽 + 脊端金饰 + 泉口红木小鸟居门框
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		# 泉眼竹筒上方迷你朱红木檐鸟居框
		var t_l := _pt(0.71, 0.56)
		var t_r := _pt(0.83, 0.52)
		_line(t_l, t_l + Vector2(0.0, -22.0 * p4), CORAL_DARK, 2.6 * p4)
		_line(t_r, t_r + Vector2(0.0, -22.0 * p4), CORAL_DARK, 2.6 * p4)
		_poly(PackedVector2Array([
			t_l + Vector2(-6.0 * p4, -22.0 * p4),
			t_r + Vector2(6.0 * p4, -22.0 * p4),
			t_r + Vector2(4.0 * p4, -18.0 * p4),
			t_l + Vector2(-4.0 * p4, -18.0 * p4),
		]), CORAL, INK, 1.5 * p4)
		_line(t_l + Vector2(-2.0 * p4, -14.5 * p4), t_r + Vector2(2.0 * p4, -14.5 * p4), CORAL_DARK, 2.0 * p4)
		# 青瓦屋脊金柚水豚汤徽（(0.43, 0.175)，严格低于 label_y = -250）
		var crest := _pt(0.43, 0.175)
		_draw_gold_emblem_badge(crest, 12.0 * p4, p4, INDIGO)
		_circle(crest + Vector2(0.0, 1.0 * p4), 5.4 * p4, YUZU, INK, 1.3 * p4)
		_poly(_ellipse_poly(crest + Vector2(3.2 * p4, -4.6 * p4), 3.4 * p4, 1.7 * p4, -0.5, 8), LEAF_LIT, INK, 1.0 * p4)
		# 屋脊双端金饰瓦头
		for rv in [Vector2(0.31, 0.245), Vector2(0.555, 0.145)]:
			_circle(_pt(rv.x, rv.y), 3.8 * p4, GOLD_LIT, INK, 1.3 * p4)


# ==============================================================================
# 8. 钓鱼码头 (producer_pier)
# ==============================================================================
func _draw_producer_pier(tier: int) -> void:
	var k := _sc()

	# Lv.2：左木桩红白救生圈 + 甲板满载鲜鱼木箱
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		var ring_c := _pt(0.155, 0.54)
		_circle(ring_c, 8.2 * p2, CREAM, INK, 1.6 * p2)
		for ang in [0.0, PI * 0.5, PI, PI * 1.5]:
			var dir := Vector2(cos(ang), sin(ang))
			_circle(ring_c + dir * 5.6 * p2, 2.6 * p2, CORAL)
		_circle(ring_c, 3.8 * p2, WOOD_MID, INK, 1.4 * p2)
		# 甲板中后鲜鱼货箱 (0.43, 0.52)
		var cr := _pt(0.43, 0.53)
		_poly(_ellipse_poly(cr + Vector2(0.0, 2.0 * p2), 11.0 * p2, 4.6 * p2), SHADOW)
		_poly(PackedVector2Array([
			cr + Vector2(-10.0 * p2, -6.0 * p2), cr + Vector2(2.0 * p2, -12.0 * p2),
			cr + Vector2(12.0 * p2, -6.5 * p2), cr + Vector2(0.0, -0.5 * p2),
		]), WOOD_LIT, INK, 1.4 * p2)
		_poly(PackedVector2Array([
			cr + Vector2(-10.0 * p2, -6.0 * p2), cr + Vector2(0.0, -0.5 * p2),
			cr + Vector2(0.0, 7.0 * p2), cr + Vector2(-10.0 * p2, 1.5 * p2),
		]), WOOD_MID, INK, 1.4 * p2)
		_poly(PackedVector2Array([
			cr + Vector2(0.0, -0.5 * p2), cr + Vector2(12.0 * p2, -6.5 * p2),
			cr + Vector2(12.0 * p2, 1.0 * p2), cr + Vector2(0.0, 7.0 * p2),
		]), WOOD_DARK, INK, 1.4 * p2)
		# 箱口露出两条亮银鲜鱼
		_poly(_ellipse_poly(cr + Vector2(-1.5 * p2, -7.2 * p2), 4.8 * p2, 2.0 * p2, -0.4, 10), SKY, INK, 1.1 * p2)
		_poly(_ellipse_poly(cr + Vector2(3.0 * p2, -5.8 * p2), 4.4 * p2, 1.9 * p2, -0.3, 10), CREAM, INK, 1.1 * p2)

	# Lv.3：码头后侧海蓝条纹避风渔棚 + 缆绳暖灯浮球串
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		# 两根细木支杆撑起迷你海蓝条纹遮阳棚（严格在 v >= 0.31，远离 label_y = -210）
		var p_l := _pt(0.24, 0.49)
		var p_r := _pt(0.45, 0.39)
		_line(p_l, p_l + Vector2(0.0, -28.0 * p3), WOOD_DARK, 2.4 * p3)
		_line(p_r, p_r + Vector2(0.0, -28.0 * p3), WOOD_DARK, 2.4 * p3)
		_draw_scalloped_awning(
			p_l + Vector2(-4.0 * p3, -28.0 * p3),
			p_r + Vector2(5.0 * p3, -28.0 * p3),
			Vector2(10.0 * p3, 9.5 * p3),
			5, SKY, CREAM, p3
		)
		# 从灯柱拉到右前木桩的港湾暖灯串
		_draw_lantern_garland(_pt(0.66, 0.35), _pt(0.92, 0.60), 10.0, 4, p3)

	# Lv.4：金锚港湾风向桅杆与海蓝大丰收旗 + 前桩金鲑鱼木盾牌（严格低于 label_y = -210）
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		# 渔棚后侧海蓝金边燕尾旗桅（顶在 v ≈ 0.25，安全低于 label_y = -210）
		_draw_swallowtail_pennant(_pt(0.40, 0.42), 42.0, 26.0, 1.0, p4, INDIGO, GOLD_LIT)
		# 渔棚立柱上的金锚圆徽
		var anchor_c := _pt(0.35, 0.41)
		_draw_gold_emblem_badge(anchor_c, 9.2 * p4, p4, INDIGO)
		_line(anchor_c + Vector2(0.0, -4.8 * p4), anchor_c + Vector2(0.0, 4.5 * p4), GOLD_LIT, 1.8 * p4)
		_line(anchor_c + Vector2(-3.8 * p4, -1.8 * p4), anchor_c + Vector2(3.8 * p4, -1.8 * p4), GOLD_LIT, 1.5 * p4)
		_polyline(PackedVector2Array([
			anchor_c + Vector2(-4.4 * p4, 1.8 * p4),
			anchor_c + Vector2(0.0, 5.2 * p4),
			anchor_c + Vector2(4.4 * p4, 1.8 * p4),
		]), GOLD_LIT, 1.7 * p4)


# ==============================================================================
# 9. 暖阳小菜园 (producer_garden)
# ==============================================================================
func _draw_producer_garden(tier: int) -> void:
	var k := _sc()

	# Lv.2：菜园前口丰收南瓜竹篮 + 沿石边陶土花盆陈列
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		var bsk := _pt(0.43, 0.86)
		_poly(_ellipse_poly(bsk + Vector2(0.0, 2.0 * p2), 9.5 * p2, 3.8 * p2), SHADOW)
		_poly(PackedVector2Array([
			bsk + Vector2(-8.5 * p2, -5.0 * p2), bsk + Vector2(8.5 * p2, -5.0 * p2),
			bsk + Vector2(6.5 * p2, 2.5 * p2), bsk + Vector2(-6.5 * p2, 2.5 * p2),
		]), WOOD_MID, INK, 1.4 * p2)
		_poly(_ellipse_poly(bsk + Vector2(-2.5 * p2, -6.5 * p2), 4.2 * p2, 3.2 * p2), CORAL, INK, 1.1 * p2)
		_poly(_ellipse_poly(bsk + Vector2(3.2 * p2, -6.0 * p2), 3.6 * p2, 2.8 * p2), GOLD_MID, INK, 1.1 * p2)
		_circle(bsk + Vector2(0.2 * p2, -9.2 * p2), 2.4 * p2, LEAF_LIT, INK, 0.9 * p2)
		# 前左石边两只陶土小花盆
		_draw_planter_pot(_pt(0.18, 0.78), p2 * 0.78, CORAL, GOLD_LIT, CREAM)

	# Lv.3：左篱笆鲜花藤蔓拱门花架 + 园艺棚至右篱笆暖灯串
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		# 左侧园艺花拱门
		var al := _pt(0.14, 0.62)
		var ar := _pt(0.32, 0.52)
		var arch_pts := PackedVector2Array()
		for i in range(11):
			var t := float(i) / 10.0
			arch_pts.append(al.lerp(ar, t) + Vector2(0.0, -sin(t * PI) * 28.0 * p3 - 12.0 * p3))
		_line(al, arch_pts[0], WOOD_DARK, 2.6 * p3)
		_line(ar, arch_pts[arch_pts.size() - 1], WOOD_DARK, 2.6 * p3)
		_polyline(arch_pts, WOOD_DARK, 3.0 * p3)
		for bi in [2, 4, 6, 8]:
			var bp := arch_pts[bi]
			_circle(bp, 4.5 * p3, LEAF, INK, 1.0 * p3)
			_circle(bp + Vector2(-1.2 * p3, -1.5 * p3), 2.3 * p3, GOLD_LIT if (bi % 4 == 0) else PINK_SOFT, INK, 0.8 * p3)
		# 园艺棚到右篱笆暖灯串
		_draw_lantern_garland(_pt(0.71, 0.39), _pt(0.89, 0.57), 8.0, 4, p3)

	# Lv.4：园艺棚顶向阳金风车标志 + 丰收花环 + 薄荷圃玻璃暖框
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		# 棚顶精致向阳金风车标（定位在 (0.64, 0.275)，严格低于 _label 底边）
		var wm_b := _pt(0.64, 0.355)
		var wm_c := _pt(0.64, 0.275)
		_line(wm_b, wm_c, WOOD_DARK, 2.4 * p4)
		for bi in range(4):
			var ang := float(bi) * PI * 0.5 + 0.35
			var tip := wm_c + Vector2(cos(ang), sin(ang)) * 11.5 * p4
			var perp := Vector2(-sin(ang), cos(ang)) * 3.4 * p4
			_poly(PackedVector2Array([
				wm_c,
				wm_c.lerp(tip, 0.55) + perp,
				tip,
				wm_c.lerp(tip, 0.55) - perp,
			]), GOLD_LIT if (bi % 2 == 0) else CREAM, INK, 1.2 * p4)
		_circle(wm_c, 3.2 * p4, CORAL, INK, 1.2 * p4)
		# 园艺棚山墙金丝丰收花环
		var wr := _pt(0.695, 0.39)
		_circle(wr, 6.2 * p4, LEAF, INK, 1.3 * p4)
		_circle(wr, 3.0 * p4, WOOD_MID, INK, 1.0 * p4)
		_circle(wr + Vector2(0.0, 5.2 * p4), 2.3 * p4, CORAL, INK, 0.9 * p4)
		# 右前薄荷菜畦晶透小暖框高光檐
		var gh := _pt(0.58, 0.73)
		_poly(PackedVector2Array([
			gh + Vector2(-18.0 * p4, 2.0 * p4), gh + Vector2(6.0 * p4, -10.0 * p4),
			gh + Vector2(18.0 * p4, -3.5 * p4), gh + Vector2(-6.0 * p4, 8.5 * p4),
		]), Color(SKY.r, SKY.g, SKY.b, 0.26), CREAM, 1.5 * p4)


# ==============================================================================
# 10. 海港补给站 (producer_supply_dock)
# ==============================================================================
func _draw_producer_supply_dock(tier: int) -> void:
	var k := _sc()

	# Lv.2：摊位立柱港湾货运木牌 + 右侧空托盘堆满补给货箱
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		_draw_aframe_board(_pt(0.20, 0.67), p2 * 0.92, INDIGO, WOOD_LIT, GOLD_LIT, "default")
		# 右侧原本空托盘 (0.80, 0.63) 摆上丰盈补给货箱与帆布袋
		var pal := _pt(0.80, 0.61)
		_poly(PackedVector2Array([
			pal + Vector2(-9.5 * p2, -7.0 * p2), pal + Vector2(1.5 * p2, -12.5 * p2),
			pal + Vector2(11.5 * p2, -7.5 * p2), pal + Vector2(0.5 * p2, -2.0 * p2),
		]), WOOD_LIT, INK, 1.4 * p2)
		_poly(PackedVector2Array([
			pal + Vector2(-9.5 * p2, -7.0 * p2), pal + Vector2(0.5 * p2, -2.0 * p2),
			pal + Vector2(0.5 * p2, 6.5 * p2), pal + Vector2(-9.5 * p2, 1.5 * p2),
		]), WOOD_MID, INK, 1.4 * p2)
		_poly(PackedVector2Array([
			pal + Vector2(0.5 * p2, -2.0 * p2), pal + Vector2(11.5 * p2, -7.5 * p2),
			pal + Vector2(11.5 * p2, 1.0 * p2), pal + Vector2(0.5 * p2, 6.5 * p2),
		]), WOOD_DARK, INK, 1.4 * p2)
		_line(pal + Vector2(-7.5 * p2, -5.0 * p2), pal + Vector2(-1.5 * p2, 4.0 * p2), WOOD_DARK, 1.3 * p2)
		_circle(pal + Vector2(2.0 * p2, -13.5 * p2), 4.0 * p2, CREAM, INK, 1.2 * p2)

	# Lv.3：屋顶至吊臂海港信号三角旗 + 货栈帆布遮雨棚 + 暖灯串
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		_draw_lantern_garland(_pt(0.46, 0.25), _pt(0.62, 0.16), 4.5, 4, p3, Color(0, 0, 0, 0), true, SKY, CORAL)
		_draw_lantern_garland(_pt(0.63, 0.19), _pt(0.88, 0.56), 12.0, 5, p3)
		_draw_scalloped_awning(_pt(0.58, 0.44), _pt(0.75, 0.52), Vector2(-3.0 * p3, 9.5 * p3), 4, SKY, CREAM, p3)

	# Lv.4：摊位山墙金舵徽章 + 吊臂大港湾蓝金商旗 + 吊柱铜铃（旗不高于原吊臂顶，严守 label_y = -242）
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		# 吊臂右侧飘扬蓝金海港商队旗（定位在吊柱右侧 (0.62, 0.16)，水平向右飘动且严格低于 _label 底边）
		var f0 := _pt(0.62, 0.16)
		var f1 := f0 + Vector2(24.0 * p4, 3.0 * p4)
		var notch := f0 + Vector2(18.0 * p4, 7.5 * p4)
		var f2 := f0 + Vector2(24.0 * p4, 12.0 * p4)
		var f3 := f0 + Vector2(0.0, 12.0 * p4)
		_poly(PackedVector2Array([f0, f1, notch, f2, f3]), INDIGO, INK, 1.5 * p4)
		_line(f0.lerp(f3, 0.5), notch, GOLD_LIT, 2.2 * p4)
		# 补给屋左侧山墙金舵专属徽章
		var wheel := _pt(0.23, 0.405)
		_draw_gold_emblem_badge(wheel, 10.5 * p4, p4, INDIGO)
		_circle(wheel, 5.8 * p4, INDIGO, GOLD_LIT, 1.8 * p4)
		for wi in range(6):
			var ang := float(wi) * TAU / 6.0
			_line(wheel, wheel + Vector2(cos(ang), sin(ang)) * 8.2 * p4, GOLD_LIT, 1.4 * p4)
		_circle(wheel, 2.2 * p4, GOLD_LIT, INK, 1.0 * p4)
		# 吊柱挂铜铃
		var bell := _pt(0.59, 0.32)
		_poly(PackedVector2Array([
			bell + Vector2(-2.5 * p4, -4.0 * p4), bell + Vector2(2.5 * p4, -4.0 * p4),
			bell + Vector2(4.2 * p4, 2.5 * p4), bell + Vector2(-4.2 * p4, 2.5 * p4),
		]), GOLD_LIT, INK, 1.2 * p4)
		_circle(bell + Vector2(0.0, 3.2 * p4), 1.4 * p4, GOLD_DARK)


# ==============================================================================
# 通用回退外观（兼容未来新增 shop / producer 或无贴图测试建筑）
# ==============================================================================
func _draw_generic_building(tier: int) -> void:
	var k := _sc()
	if tier >= 2:
		var p2 := k * _tier_pop(2)
		_draw_aframe_board(_pt(0.78, 0.76), p2, Color("#4D5B4E"), WOOD_LIT, GOLD_LIT, "default")
	if tier >= 3:
		var p3 := k * _tier_pop(3)
		_draw_scalloped_awning(_pt(0.46, 0.54), _pt(0.82, 0.42), Vector2(3.5 * p3, 10.5 * p3), 5, CORAL, CREAM, p3)
		_draw_lantern_garland(_pt(0.47, 0.58), _pt(0.81, 0.46), 6.0, 4, p3)
		_draw_planter_pot(_pt(0.16, 0.74), p3 * 0.85, WOOD_MID, CORAL, GOLD_LIT)
	if tier >= 4:
		var p4 := k * _tier_pop(4)
		var crest := _pt(0.52, 0.20)
		_draw_gold_emblem_badge(crest, 11.5 * p4, p4, CREAM)
		_poly(PackedVector2Array([
			crest + Vector2(-4.5 * p4, 3.5 * p4),
			crest + Vector2(0.0, -5.5 * p4),
			crest + Vector2(4.5 * p4, 3.5 * p4),
		]), GOLD_LIT, INK, 1.2 * p4)


# ==============================================================================
# 短而克制的单次升级庆祝表现（0.85s，结束后零重绘、零残留节点）
# ==============================================================================
func _draw_celebration_fx() -> void:
	var progress := clampf(_celebrate_elapsed / CELEBRATE_DURATION, 0.0, 1.0)
	if progress >= 1.0:
		return
	var k := _sc()
	var center := _pt(0.50, 0.48)

	# 1. 一圈柔和扩张的暖金庆贺光环（前 0.65 淡出，避免过曝）
	var ring_p := clampf(progress / 0.68, 0.0, 1.0)
	if ring_p < 1.0:
		var ring_a := sin(ring_p * PI) * 0.42
		var rx := (22.0 + ring_p * 56.0) * k
		var ry := (14.0 + ring_p * 34.0) * k
		_polyline(_ellipse_poly(center, rx, ry, 0.0, 24), Color(GOLD_LIT.r, GOLD_LIT.g, GOLD_LIT.b, ring_a), 2.6 * k)

	# 2. 8 枚错相轻飘暖金/奶白/薄荷小礼花与四角微芒（确定性轨迹，柔和收尾）
	var colors: Array[Color] = [GOLD_LIT, CREAM, CORAL, MINT]
	for i in range(8):
		var delay := float(i % 4) * 0.055
		var lp := clampf((progress - delay) / (1.0 - delay), 0.0, 1.0)
		if lp <= 0.0 or lp >= 1.0:
			continue
		var ang := -PI * 0.85 + (float(i) / 7.0) * PI * 0.70
		var spread := (24.0 + float(i % 3) * 14.0) * k
		var pos := center + Vector2(
			cos(ang) * spread * (0.35 + lp * 0.95),
			sin(ang) * spread * 0.65 - lp * 36.0 * k + lp * lp * 12.0 * k
		)
		var pa := sin(lp * PI) * (1.0 - lp * 0.25) * 0.88
		var base_c := colors[i % colors.size()]
		var c := Color(base_c.r, base_c.g, base_c.b, pa)
		var r := (3.2 + (1.0 - lp) * 2.2) * k
		if i % 2 == 0:
			# 暖绘本四角星芒
			_poly(PackedVector2Array([
				pos + Vector2(0.0, -r * 1.4),
				pos + Vector2(r * 0.45, -r * 0.45),
				pos + Vector2(r * 1.4, 0.0),
				pos + Vector2(r * 0.45, r * 0.45),
				pos + Vector2(0.0, r * 1.4),
				pos + Vector2(-r * 0.45, r * 0.45),
				pos + Vector2(-r * 1.4, 0.0),
				pos + Vector2(-r * 0.45, -r * 0.45),
			]), c, Color(INK.r, INK.g, INK.b, pa * 0.55), 0.9 * k)
		else:
			# 轻飘小菱形纸屑
			_poly(PackedVector2Array([
				pos + Vector2(0.0, -r),
				pos + Vector2(r * 0.85, 0.0),
				pos + Vector2(0.0, r),
				pos + Vector2(-r * 0.85, 0.0),
			]), c, Color(INK.r, INK.g, INK.b, pa * 0.5), 0.8 * k)


# ------------------------------------------------------------------------------
# 描述与边界统计（供回归断言与静态对照稿标注）
# ------------------------------------------------------------------------------
func _describe_parts_for(b_id: String, tier: int) -> PackedStringArray:
	var parts := PackedStringArray()
	if tier < 2:
		return parts
	match b_id:
		"shop_cat_meal":
			parts.append("lv2_menu_board_and_soup_bowl")
			if tier >= 3:
				parts.append("lv3_coral_awning_lanterns_planter")
			if tier >= 4:
				parts.append("lv4_cat_ear_gold_pot_crest_tassels_mat")
		"shop_grooming":
			parts.append("lv2_salon_swirl_pole_towel_caddy")
			if tier >= 3:
				parts.append("lv3_sky_window_awning_pearls_planter")
			if tier >= 4:
				parts.append("lv4_bubble_crown_finial_corner_bow")
		"shop_grilled_fish":
			parts.append("lv2_fish_noren_banner_skewer_jar")
			if tier >= 3:
				parts.append("lv3_eave_lantern_garland_side_awning")
			if tier >= 4:
				parts.append("lv4_golden_fish_roof_crest_brazier")
		"shop_massage":
			parts.append("lv2_paw_stand_aroma_tray")
			if tier >= 3:
				parts.append("lv3_sakura_awning_windchime_stone_lantern")
			if tier >= 4:
				parts.append("lv4_gilded_paw_crest_ridge_caps")
		"shop_catnip_cafe":
			parts.append("lv2_mint_chalkboard_latte_set")
			if tier >= 3:
				parts.append("lv3_mint_awning_bistro_lights_planter")
			if tier >= 4:
				parts.append("lv4_gold_cup_mint_crest_terrace_umbrella")
		"shop_dog_bbq":
			parts.append("lv2_bone_price_plaque_skewer_box")
			if tier >= 3:
				parts.append("lv3_tent_bunting_corner_lanterns_barrels")
			if tier >= 4:
				parts.append("lv4_gilded_flame_wings_pillar_tassel")
		"shop_capybara_onsen":
			parts.append("lv2_yuzu_stand_fruit_basket")
			if tier >= 3:
				parts.append("lv3_eave_lanterns_stone_lantern_maple_branch")
			if tier >= 4:
				parts.append("lv4_gold_yuzu_crest_mini_torii")
		"producer_pier":
			parts.append("lv2_lifebuoy_fresh_fish_crate")
			if tier >= 3:
				parts.append("lv3_harbor_awning_float_lights")
			if tier >= 4:
				parts.append("lv4_anchor_badge_harbor_pennant")
		"producer_garden":
			parts.append("lv2_harvest_basket_terracotta_pot")
			if tier >= 3:
				parts.append("lv3_floral_trellis_arch_string_lights")
			if tier >= 4:
				parts.append("lv4_sun_windmill_wreath_coldframe")
		"producer_supply_dock":
			parts.append("lv2_cargo_board_loaded_pallet")
			if tier >= 3:
				parts.append("lv3_signal_flags_cargo_awning_lights")
			if tier >= 4:
				parts.append("lv4_ship_wheel_crest_guild_flag_bell")
		_:
			parts.append("lv2_generic_signboard")
			if tier >= 3:
				parts.append("lv3_generic_awning_lights_planter")
			if tier >= 4:
				parts.append("lv4_generic_gold_crest")
	return parts


func _compute_bounds(cmds: Array[Dictionary]) -> Rect2:
	if cmds.is_empty():
		return Rect2()
	var min_x: float = INF
	var min_y: float = INF
	var max_x: float = -INF
	var max_y: float = -INF
	for cmd in cmds:
		var kind := str(cmd.get("t", ""))
		if kind == "poly" or kind == "polyline":
			var pts: Array = cmd.get("pts", [])
			for p in pts:
				var px := float(p[0])
				var py := float(p[1])
				min_x = minf(min_x, px)
				min_y = minf(min_y, py)
				max_x = maxf(max_x, px)
				max_y = maxf(max_y, py)
		elif kind == "line":
			var a: Array = cmd.get("a", [0.0, 0.0])
			var b: Array = cmd.get("b", [0.0, 0.0])
			min_x = minf(min_x, minf(float(a[0]), float(b[0])))
			min_y = minf(min_y, minf(float(a[1]), float(b[1])))
			max_x = maxf(max_x, maxf(float(a[0]), float(b[0])))
			max_y = maxf(max_y, maxf(float(a[1]), float(b[1])))
		elif kind == "circle":
			var c: Array = cmd.get("c", [0.0, 0.0])
			var r := float(cmd.get("r", 0.0))
			min_x = minf(min_x, float(c[0]) - r)
			min_y = minf(min_y, float(c[1]) - r)
			max_x = maxf(max_x, float(c[0]) + r)
			max_y = maxf(max_y, float(c[1]) + r)
	if min_x == INF:
		return Rect2()
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))
