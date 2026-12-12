class_name ResidentLifeFX
extends Node2D

## 绘本居民日常生活动态表现节点（挂于 AnimalAgent 下的单个低开销绘制子节点）
## - 仅通过父节点只读方法 life_snapshot() 读取活动状态，兼容无此方法、未绑定或未就绪状态
## - 绝不修改父节点位置、_body_pivot、道路、计时、对话或点击状态，不新增子节点
## - 空闲/漫步状态淡出后保持零重绘，降低多居民同屏开销

const VALID_ACTIVITIES: PackedStringArray = [
	"walk", "idle", "sun", "butterfly", "shelter", "rest", "work", "greet", "visit",
]
const ACTIVE_ACTIVITIES: PackedStringArray = [
	"sun", "butterfly", "shelter", "rest", "work", "greet", "visit",
]

const INK := Color("#4A3525")
const CREAM := Color("#FFF8EC")
const SUN_GOLD := Color("#FFD66B")
const CORAL := Color("#F28476")
const MINT := Color("#78C7A1")
const SKY := Color("#88CBE8")
const BUTTERFLY_PALETTES: Array[Array] = [
	[Color("#FFE082"), Color("#FFB74D")],
	[Color("#FFB3C6"), Color("#FF8FAB")],
	[Color("#B5EAD7"), Color("#78C7A1")],
	[Color("#A8D8EA"), Color("#72B6D6")],
]

const REDRAW_INTERVAL := 0.045 # ~22 FPS 柔和绘本节奏
const FADE_OUT_SPEED := 4.5
const FADE_IN_SPEED := 5.5
const PARTNER_SCAN_INTERVAL := 0.35
const PULSE_DURATION := 1.15

var _unshaded_mat: CanvasItemMaterial
var _activity: String = "idle"
var _render_activity: String = "idle"
var _elapsed: float = 0.0
var _partner_uid: String = ""
var _target_id: String = ""
var _facing: float = 1.0
var _speaking: bool = false

var _local_time: float = 0.0
var _redraw_accum: float = 0.0
var _active_alpha: float = 0.0
var _phase_offset: float = 0.0
var _speed_scale: float = 1.0
var _palette_index: int = 0
var _seed_uid: String = ""

var _partner_ref: WeakRef
var _partner_scan_cd: float = 0.0
var _partner_dir: float = 1.0
var _partner_dist: float = 0.0
var _is_responder: bool = false

var _pulse_kind: String = ""
var _pulse_timer: float = 0.0

var _redraw_count: int = 0
var _last_visual_offset: Vector2 = Vector2.ZERO


func _enter_tree() -> void:
	z_index = 4
	_ensure_unshaded_material()
	_refresh_seed_from_parent()
	_partner_ref = null
	_partner_scan_cd = 0.0
	_sync_snapshot(0.0, true)


func _exit_tree() -> void:
	material = null
	_unshaded_mat = null
	_partner_ref = null


func _ready() -> void:
	_ensure_unshaded_material()
	_refresh_seed_from_parent()
	_sync_snapshot(0.0, true)


func _ensure_unshaded_material() -> void:
	if _unshaded_mat == null:
		_unshaded_mat = CanvasItemMaterial.new()
		_unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = _unshaded_mat


func _refresh_seed_from_parent() -> void:
	var uid := _read_parent_uid()
	if uid == _seed_uid and _phase_offset > 0.0:
		return
	_seed_uid = uid
	var h: int = uid.hash() if not uid.is_empty() else int(get_instance_id())
	var pos_h: int = absi(h)
	_phase_offset = fposmod(float(pos_h % 6283) / 1000.0 + 0.37, TAU)
	_speed_scale = 0.90 + float(pos_h % 23) * 0.01
	_palette_index = pos_h % BUTTERFLY_PALETTES.size()


func _read_parent_uid() -> String:
	var p := get_parent()
	if p == null or not is_instance_valid(p):
		return ""
	var res: Variant = p.get("resident")
	if res is Object and is_instance_valid(res):
		var uid_val: Variant = res.get("uid")
		if typeof(uid_val) == TYPE_STRING:
			return str(uid_val)
	return ""


func _read_snapshot() -> Dictionary:
	var fallback := {
		"activity": "idle",
		"elapsed": 0.0,
		"partner_uid": "",
		"target_id": "",
		"facing": 1.0,
		"speaking": false,
	}
	var p := get_parent()
	if p == null or not is_instance_valid(p):
		return fallback
	if not p.has_method("life_snapshot"):
		return fallback
	var raw: Variant = p.call("life_snapshot")
	if typeof(raw) != TYPE_DICTIONARY:
		return fallback
	var d := raw as Dictionary
	var act := str(d.get("activity", "idle"))
	if not VALID_ACTIVITIES.has(act):
		act = "idle"
	return {
		"activity": act,
		"elapsed": maxf(0.0, float(d.get("elapsed", 0.0))),
		"partner_uid": str(d.get("partner_uid", "")),
		"target_id": str(d.get("target_id", "")),
		"facing": -1.0 if float(d.get("facing", 1.0)) < 0.0 else 1.0,
		"speaking": bool(d.get("speaking", false)),
	}


func _read_visual_anchor_offset() -> Vector2:
	var p := get_parent()
	if p == null or not is_instance_valid(p):
		return Vector2.ZERO
	var pivot: Variant = p.get("_body_pivot")
	if pivot is Node2D and is_instance_valid(pivot):
		var pos: Vector2 = (pivot as Node2D).position
		return Vector2(clampf(pos.x, -26.0, 26.0), clampf(pos.y, -78.0, 10.0))
	return Vector2.ZERO


func play_interaction_pulse(kind: String = "pat") -> void:
	if kind != "pat" and kind != "feed":
		return
	_pulse_kind = kind
	_pulse_timer = PULSE_DURATION
	_request_redraw()


func reset_redraw_counter() -> void:
	_redraw_count = 0


func get_debug_state() -> Dictionary:
	return {
		"activity": _activity,
		"render_activity": _render_activity,
		"active": is_effect_active(),
		"alpha": _active_alpha,
		"elapsed": _elapsed,
		"partner_uid": _partner_uid,
		"is_responder": _is_responder,
		"partner_dir": _partner_dir,
		"target_id": _target_id,
		"facing": _facing,
		"speaking": _speaking,
		"phase_offset": _phase_offset,
		"speed_scale": _speed_scale,
		"redraw_count": _redraw_count,
		"pulse_kind": _pulse_kind,
		"pulse_timer": _pulse_timer,
		"child_count": get_child_count(),
	}


func is_effect_active() -> bool:
	return _active_alpha > 0.01 or _pulse_timer > 0.0


func _request_redraw() -> void:
	_redraw_count += 1
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if get_tree() != null and get_tree().paused:
		return
	if MiniGameBridge != null and MiniGameBridge.is_in_minigame:
		return
	var dt := clampf(delta, 0.0, 0.08)
	_sync_snapshot(dt, false)


func _sync_snapshot(dt: float, immediate: bool) -> void:
	_refresh_seed_from_parent()
	var snap := _read_snapshot()
	var next_act: String = snap["activity"]
	var next_partner: String = snap["partner_uid"]
	var next_target: String = snap["target_id"]
	var next_facing: float = snap["facing"]
	var next_speaking: bool = snap["speaking"]
	_elapsed = snap["elapsed"]

	var changed := (
		next_act != _activity
		or next_partner != _partner_uid
		or next_target != _target_id
		or not is_equal_approx(next_facing, _facing)
		or next_speaking != _speaking
	)

	_activity = next_act
	_partner_uid = next_partner
	_target_id = next_target
	_facing = next_facing
	_speaking = next_speaking

	var wants_fx := ACTIVE_ACTIVITIES.has(_activity)
	if wants_fx:
		_render_activity = _activity
		_active_alpha = 1.0 if immediate else minf(1.0, _active_alpha + dt * FADE_IN_SPEED)
	else:
		var prev_alpha := _active_alpha
		_active_alpha = 0.0 if immediate else maxf(0.0, _active_alpha - dt * FADE_OUT_SPEED)
		if prev_alpha > 0.0 and _active_alpha <= 0.0:
			_render_activity = "idle"
			_request_redraw()

	if _pulse_timer > 0.0:
		_pulse_timer = maxf(0.0, _pulse_timer - dt)
		if _pulse_timer <= 0.0:
			_pulse_kind = ""
			_request_redraw()

	# 仅在有活动表现或互动脉冲时更新计时和重绘；空闲/漫步稳态保持零重绘。
	if _active_alpha <= 0.0 and _pulse_timer <= 0.0:
		_partner_ref = null
		_redraw_accum = 0.0
		return

	_local_time += dt * _speed_scale
	_last_visual_offset = _read_visual_anchor_offset()

	if _render_activity == "greet":
		_update_partner_context(dt, changed or immediate)
	else:
		_partner_ref = null

	if changed or immediate:
		_redraw_accum = 0.0
		_request_redraw()
		return

	_redraw_accum += dt
	if _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = 0.0
		_request_redraw()


func _update_partner_context(dt: float, force_scan: bool) -> void:
	var my_uid := _read_parent_uid()
	_is_responder = not my_uid.is_empty() and not _partner_uid.is_empty() and my_uid > _partner_uid
	_partner_dir = _facing
	_partner_dist = 0.0
	if _partner_uid.is_empty():
		_partner_ref = null
		return

	var partner: Node2D = null
	if _partner_ref != null:
		var obj: Variant = _partner_ref.get_ref()
		if obj is Node2D and is_instance_valid(obj):
			partner = obj as Node2D
			var p_res: Variant = partner.get("resident")
			if not (p_res is Object and is_instance_valid(p_res) and str(p_res.get("uid")) == _partner_uid):
				partner = null
				_partner_ref = null

	_partner_scan_cd -= dt
	if partner == null and (force_scan or _partner_scan_cd <= 0.0):
		_partner_scan_cd = PARTNER_SCAN_INTERVAL
		partner = _find_partner_sibling(_partner_uid)
		_partner_ref = weakref(partner) if partner != null else null

	var parent_node := get_parent() as Node2D
	if partner != null and parent_node != null:
		var delta_vec := partner.position - parent_node.position
		_partner_dist = delta_vec.length()
		if absf(delta_vec.x) > 4.0:
			_partner_dir = 1.0 if delta_vec.x >= 0.0 else -1.0


func _find_partner_sibling(uid: String) -> Node2D:
	var p := get_parent()
	if p == null or not is_instance_valid(p):
		return null
	var container := p.get_parent()
	if container == null or not is_instance_valid(container):
		return null
	for child in container.get_children():
		if child == p or not (child is Node2D) or not is_instance_valid(child):
			continue
		var res: Variant = child.get("resident")
		if res is Object and is_instance_valid(res) and str(res.get("uid")) == uid:
			return child as Node2D
	return null


func _night_soften() -> float:
	if TimeWeatherManager != null and TimeWeatherManager.current_phase_id == "night":
		return 0.88
	return 1.0


func _draw() -> void:
	var soften := _night_soften()
	var anchor := _last_visual_offset
	if _active_alpha > 0.01:
		var a := _active_alpha * soften
		match _render_activity:
			"butterfly":
				_draw_butterfly(anchor, a)
			"sun":
				_draw_sun(anchor, a)
			"rest":
				_draw_rest(anchor, a)
			"shelter":
				_draw_shelter(anchor, a)
			"work":
				_draw_work(anchor, a)
			"greet":
				_draw_greet(anchor, a)
			"visit":
				_draw_visit(anchor, a)

	if _pulse_timer > 0.0:
		_draw_interaction_pulse(anchor, soften)


func _draw_butterfly(anchor: Vector2, alpha: float) -> void:
	var t := _local_time + _phase_offset
	var dir := _facing
	var max_y := -104.0 if _speaking else -112.0
	var base := anchor + Vector2(dir * 48.0, -78.0)

	# 3 颗柔和轨迹微光点（保持在面朝一侧，绝不遮挡面部与名牌）
	for i in range(3, 0, -1):
		var pt_t := t - float(i) * 0.14
		var trail_pos := base + Vector2(
			dir * (14.0 * sin(pt_t * 1.8)),
			clampf(14.0 * sin(pt_t * 3.6), max_y - base.y, 18.0)
		)
		var ta := alpha * (0.42 - float(i) * 0.10)
		draw_circle(trail_pos, 2.2 - float(i) * 0.35, Color(SUN_GOLD.r, SUN_GOLD.g, SUN_GOLD.b, ta))

	# 蝴蝶本体：8 字轻盈飞行 + 真实振翅缩放
	var pos := base + Vector2(
		dir * (14.0 * sin(t * 1.8)),
		clampf(14.0 * sin(t * 3.6), max_y - base.y, 18.0)
	)
	var flap := 0.28 + 0.72 * absf(sin(t * 13.5))
	var tilt := dir * (0.18 + 0.16 * cos(t * 1.8))
	var pal: Array = BUTTERFLY_PALETTES[_palette_index]
	var wing_top: Color = pal[0]
	var wing_bot: Color = pal[1]
	wing_top.a = 0.92 * alpha
	wing_bot.a = 0.88 * alpha
	var ink := Color(INK.r, INK.g, INK.b, 0.86 * alpha)

	draw_set_transform(pos, tilt, Vector2(1.0, 1.0))
	for side in [-1.0, 1.0]:
		var wx: float = side * 8.2 * flap
		var upper := PackedVector2Array([
			Vector2(0.0, -1.0),
			Vector2(wx * 1.15, -7.8),
			Vector2(wx * 1.25, -1.2),
			Vector2(wx * 0.35, 1.2),
		])
		var lower := PackedVector2Array([
			Vector2(0.0, 0.5),
			Vector2(wx * 0.95, 1.0),
			Vector2(wx * 0.75, 6.2),
			Vector2(0.0, 3.5),
		])
		draw_colored_polygon(upper, wing_top)
		draw_colored_polygon(lower, wing_bot)
		draw_polyline(upper + PackedVector2Array([upper[0]]), ink, 1.6, true)
		draw_polyline(lower + PackedVector2Array([lower[0]]), ink, 1.5, true)
	draw_line(Vector2(0.0, -4.5), Vector2(0.0, 4.5), ink, 2.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_sun(anchor: Vector2, alpha: float) -> void:
	var t := _local_time + _phase_offset
	var dir := _facing
	var pulse := 0.78 + 0.22 * sin(t * 1.9)

	# 1. 角色外侧两缕克制的斜射暖阳（避开面部中心，极低透明不发白）
	for i in range(2):
		var sx: float = dir * (40.0 + float(i) * 14.0)
		var top_y: float = -104.0 if _speaking else -118.0
		var p_top := anchor + Vector2(sx + dir * 10.0, top_y)
		var p_bot := anchor + Vector2(sx - dir * 8.0, -24.0 + float(i) * 6.0)
		var ray_w := (8.5 - float(i) * 2.0) * pulse
		var ray_col := Color(SUN_GOLD.r, SUN_GOLD.g, SUN_GOLD.b, (0.14 - float(i) * 0.03) * alpha)
		draw_line(p_top, p_bot, ray_col, ray_w, true)

	# 2. 侧上方 3 颗缓升暖光尘点（节制自然，不盖脸）
	for j in range(3):
		var life := fposmod(t * 0.36 + float(j) * 0.33, 1.0)
		var mx := dir * (38.0 + float(j) * 9.0 + sin(life * TAU + float(j)) * 4.5)
		var my := -34.0 - life * (62.0 if _speaking else 74.0)
		var ma := sin(life * PI) * 0.75 * alpha
		var pt := anchor + Vector2(mx, my)
		draw_circle(pt, 3.6, Color(SUN_GOLD.r, SUN_GOLD.g, SUN_GOLD.b, ma * 0.35))
		draw_circle(pt, 1.8, Color(CREAM.r, CREAM.g, CREAM.b, ma))

	# 3. 爪旁地面一抹柔暖光边（位于脚侧上方，绝不盖名牌）
	draw_set_transform(anchor + Vector2(dir * 34.0, -5.0), 0.0, Vector2(1.3, 0.45))
	draw_arc(Vector2.ZERO, 13.0 * pulse, 0.0, TAU, 18, Color(SUN_GOLD.r, SUN_GOLD.g, SUN_GOLD.b, 0.30 * alpha), 1.8, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_rest(anchor: Vector2, alpha: float) -> void:
	var t := _local_time + _phase_offset
	var dir := _facing
	var max_rise := 28.0 if _speaking else 42.0

	# 2 个错相飘起的绘本手绘 Z（纯向量折线，零字体依赖、缩放清晰、深棕描边+奶白内芯）
	for i in range(2):
		var life := fposmod(t * 0.42 + float(i) * 0.50, 1.0)
		var zx := dir * (38.0 + life * 18.0 + sin(life * PI * 2.0) * 3.0)
		var zy := -76.0 - life * max_rise
		var sz := 4.4 + life * 2.8
		var za := sin(life * PI) * 0.90 * alpha
		if za <= 0.02:
			continue
		var c := anchor + Vector2(zx, zy)
		var pts := PackedVector2Array([
			c + Vector2(-sz, -sz),
			c + Vector2(sz, -sz),
			c + Vector2(-sz, sz),
			c + Vector2(sz, sz),
		])
		draw_polyline(pts, Color(INK.r, INK.g, INK.b, za), 3.6, true)
		draw_polyline(pts, Color(CREAM.r, CREAM.g, CREAM.b, za), 1.8, true)

	# 角色侧边一颗缓慢呼吸的小睡点
	var breath := 0.55 + 0.45 * sin(t * 2.0)
	draw_circle(anchor + Vector2(dir * 36.0, -56.0), 2.5 * breath + 1.0, Color(SKY.r, SKY.g, SKY.b, 0.48 * alpha))


func _draw_shelter(anchor: Vector2, alpha: float) -> void:
	var t := _local_time + _phase_offset
	var dir := _facing
	var eave_y := -104.0 if _speaking else -112.0

	# 1. 侧上方轻柔屋檐弧线提示（极淡暖木色，表示“檐下避雨”而不喧宾夺主）
	var eave_pts := PackedVector2Array([
		anchor + Vector2(dir * 26.0, eave_y + 4.0),
		anchor + Vector2(dir * 46.0, eave_y),
		anchor + Vector2(dir * 64.0, eave_y + 5.0),
	])
	draw_polyline(eave_pts, Color(INK.r, INK.g, INK.b, 0.34 * alpha), 2.6, true)
	draw_polyline(eave_pts, Color(CREAM.r, CREAM.g, CREAM.b, 0.46 * alpha), 1.4, true)

	# 2. 屋檐外侧落下的 3 丝细雨（落在身侧地面，不盖角色）
	for i in range(3):
		var life := fposmod(t * 1.45 + float(i) * 0.33, 1.0)
		var rx := dir * (44.0 + float(i) * 9.0) - life * 8.0
		var ry := lerpf(eave_y + 6.0, -4.0, life)
		var ra := sin(life * PI) * 0.78 * alpha
		var p1 := anchor + Vector2(rx, ry)
		var p2 := p1 + Vector2(-3.2, 11.0)
		draw_line(p1, p2, Color(SKY.r, SKY.g, SKY.b, ra), 1.8, true)

	# 3. 脚侧地面两圈极细雨滴涟漪（避开名牌）
	for k in range(2):
		var rl := fposmod(t * 1.10 + float(k) * 0.50, 1.0)
		var gp := anchor + Vector2(dir * (40.0 + float(k) * 14.0), -3.0)
		draw_set_transform(gp, 0.0, Vector2(1.0, 0.44))
		draw_arc(Vector2.ZERO, 3.0 + rl * 8.5, 0.0, TAU, 14, Color(SKY.r, SKY.g, SKY.b, (1.0 - rl) * 0.58 * alpha), 1.5, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_work(anchor: Vector2, alpha: float) -> void:
	var t := _local_time + _phase_offset
	var dir := _facing
	var bob := sin(t * 2.8) * 3.2
	var badge_pos := anchor + Vector2(dir * 45.0, (-86.0 if _speaking else -92.0) + bob)

	# 1. 小巧的绘本值班铜铃徽记（暖金+深棕描边，清晰代表值班服务）
	var ink := Color(INK.r, INK.g, INK.b, 0.88 * alpha)
	var gold := Color(SUN_GOLD.r, SUN_GOLD.g, SUN_GOLD.b, 0.94 * alpha)
	draw_circle(badge_pos, 7.6, ink)
	draw_circle(badge_pos, 5.8, gold)
	draw_line(badge_pos + Vector2(-5.5, 4.5), badge_pos + Vector2(5.5, 4.5), ink, 2.2, true)
	draw_circle(badge_pos + Vector2(-1.8, -1.8), 1.6, Color(CREAM.r, CREAM.g, CREAM.b, 0.90 * alpha))

	# 2. 两颗交替轻闪的值班星芒（自然慢节奏，绝不频闪）
	for i in range(2):
		var s_pulse := maxf(0.0, sin(t * 2.4 + float(i) * PI))
		if s_pulse < 0.15:
			continue
		var sp := badge_pos + Vector2(dir * (11.0 if i == 0 else -10.0), -9.0 if i == 0 else 8.0)
		_draw_sparkle(sp, 3.8 * s_pulse, Color(CREAM.r, CREAM.g, CREAM.b, s_pulse * 0.85 * alpha), ink)


func _draw_greet(anchor: Vector2, alpha: float) -> void:
	var t := _local_time + _phase_offset
	var dir := _partner_dir if not _partner_uid.is_empty() else _facing
	var base_y := -88.0 if _speaking else -96.0
	# 双方错相呼应：先手发暖粉爱心，后手约 0.42s 后回以青金音符星芒，绝不盖脸
	var phase_shift := 0.42 if _is_responder else 0.0
	var beat := fposmod((_elapsed if _elapsed > 0.0 else _local_time) + phase_shift, 1.8) / 1.8
	var lift := sin(beat * PI) * 8.0
	var emblem_pos := anchor + Vector2(dir * 45.0, base_y - lift)
	var ink := Color(INK.r, INK.g, INK.b, 0.86 * alpha)

	if not _is_responder:
		var heart_col := Color(CORAL.r, CORAL.g, CORAL.b, (0.72 + 0.25 * sin(beat * PI)) * alpha)
		_draw_mini_heart(emblem_pos, 5.5 + sin(beat * PI) * 1.1, heart_col, ink)
	else:
		var note_col := Color(MINT.r, MINT.g, MINT.b, (0.76 + 0.22 * sin(beat * PI)) * alpha)
		_draw_music_note(emblem_pos, 6.2, note_col, ink)
		_draw_sparkle(emblem_pos + Vector2(dir * 10.0, -7.0), 3.4, Color(SUN_GOLD.r, SUN_GOLD.g, SUN_GOLD.b, 0.85 * alpha), ink)

	# 朝向伙伴方向的 3 颗轻柔呼应虚点弧（限制最大外延 36px，不会跨屏拉线）
	var reach := 34.0 if _partner_uid.is_empty() else clampf(_partner_dist * 0.26, 20.0, 36.0)
	for i in range(3):
		var u := (float(i) + 1.0) / 4.0
		var dot_wave := 0.45 + 0.55 * sin(t * 3.4 - float(i) * 0.8 + phase_shift * 3.0)
		var dp := anchor + Vector2(dir * (34.0 + u * reach), base_y + 8.0 - sin(u * PI) * 7.0)
		var dc := CORAL if not _is_responder else MINT
		draw_circle(dp, 2.3, Color(dc.r, dc.g, dc.b, dot_wave * 0.72 * alpha))


func _draw_visit(anchor: Vector2, alpha: float) -> void:
	var t := _local_time + _phase_offset
	var dir := _facing
	var base_y := -82.0 if _speaking else -90.0
	var tid := _target_id.get_slice("#", 0)
	var accent := SUN_GOLD
	if tid in ["shop_cat_meal", "shop_grilled_fish", "shop_catnip_cafe", "shop_dog_bbq", "shop_capybara_onsen"]:
		accent = CREAM
	elif tid in ["decor_flowers", "shop_grooming", "shop_massage"]:
		accent = CORAL

	# 2 缕柔和到访愉悦轻烟/小星芒（置于面朝一侧，克制不盖脸）
	for i in range(2):
		var life := fposmod(t * 0.52 + float(i) * 0.50, 1.0)
		var px := dir * (40.0 + float(i) * 9.0 + sin(life * TAU) * 3.5)
		var py := base_y - life * (20.0 if _speaking else 28.0)
		var pa := sin(life * PI) * 0.82 * alpha
		var pt := anchor + Vector2(px, py)
		if accent == CREAM:
			draw_circle(pt, 3.2 + life * 2.2, Color(CREAM.r, CREAM.g, CREAM.b, pa * 0.65))
		else:
			_draw_sparkle(pt, 3.6 + life * 1.2, Color(accent.r, accent.g, accent.b, pa), Color(INK.r, INK.g, INK.b, pa * 0.75))


func _draw_interaction_pulse(anchor: Vector2, soften: float) -> void:
	var progress := 1.0 - (_pulse_timer / PULSE_DURATION)
	var fade := sin(clampf(progress, 0.0, 1.0) * PI) * soften
	var dir := _facing
	var ink := Color(INK.r, INK.g, INK.b, 0.85 * fade)
	var base_y := -86.0 if _speaking else -98.0
	for i in range(2):
		var side := dir if i == 0 else -dir
		var p := anchor + Vector2(side * (38.0 + progress * 10.0), base_y - progress * 24.0 + float(i) * 8.0)
		if _pulse_kind == "pat":
			_draw_mini_heart(p, 5.2 - float(i) * 0.8, Color(CORAL.r, CORAL.g, CORAL.b, fade), ink)
		else:
			_draw_sparkle(p, 5.0 - float(i) * 0.8, Color(SUN_GOLD.r, SUN_GOLD.g, SUN_GOLD.b, fade), ink)


func _draw_mini_heart(center: Vector2, r: float, fill: Color, outline: Color) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.0, r * 0.95),
		center + Vector2(-r * 0.98, -r * 0.05),
		center + Vector2(-r * 0.55, -r * 0.78),
		center + Vector2(0.0, -r * 0.28),
		center + Vector2(r * 0.55, -r * 0.78),
		center + Vector2(r * 0.98, -r * 0.05),
	])
	draw_colored_polygon(pts, fill)
	draw_polyline(pts + PackedVector2Array([pts[0]]), outline, 1.6, true)


func _draw_music_note(center: Vector2, sz: float, fill: Color, outline: Color) -> void:
	var head := center + Vector2(-sz * 0.35, sz * 0.35)
	var stem_top := head + Vector2(sz * 0.35, -sz * 1.15)
	var flag_end := stem_top + Vector2(sz * 0.65, sz * 0.35)
	draw_line(head + Vector2(sz * 0.35, 0.0), stem_top, outline, 2.2, true)
	draw_line(stem_top, flag_end, outline, 2.2, true)
	draw_circle(head, sz * 0.42, outline)
	draw_circle(head, sz * 0.28, fill)


func _draw_sparkle(center: Vector2, r: float, fill: Color, outline: Color) -> void:
	if r <= 0.5:
		return
	var inner := r * 0.34
	var pts := PackedVector2Array([
		center + Vector2(0.0, -r),
		center + Vector2(inner, -inner),
		center + Vector2(r, 0.0),
		center + Vector2(inner, inner),
		center + Vector2(0.0, r),
		center + Vector2(-inner, inner),
		center + Vector2(-r, 0.0),
		center + Vector2(-inner, -inner),
	])
	draw_colored_polygon(pts, fill)
	draw_polyline(pts + PackedVector2Array([pts[0]]), outline, 1.3, true)
