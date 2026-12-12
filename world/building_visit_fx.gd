class_name BuildingVisitFX
extends Node2D

## 店铺到访时的轻量营业细节表现节点（仅挂于 category == "shop" 的 TownBuilding）
## - 先以 O(1) 检查 GameManager.visit_slots 是否存在本店预约，无预约立即返回，不扫描同级节点
## - 有预约时按 UID 缓存并核对居民到达与活动状态（优先读取共享接口 life_snapshot()，兼容回退近距离判定）
## - 仅提供克制的蒸汽或开门迎客微动效，空闲淡出后保持零重绘，绝不叠加既有热潮/灯光/缺料标签

const STEAM_SHOPS: PackedStringArray = [
	"shop_cat_meal",
	"shop_grilled_fish",
	"shop_catnip_cafe",
	"shop_dog_bbq",
	"shop_capybara_onsen",
]
const ACTIVE_SHOP_ACTIVITIES: PackedStringArray = [
	"visit",
	"work",
	"shelter",
	"rest",
]

# 每座店铺相对于建筑锚点的克制蒸汽/门铃局部坐标（全部严格低于 label_y，不遮挡名牌与热潮标签）
const SHOP_ANCHORS: Dictionary = {
	"shop_cat_meal": {"steam": Vector2(-28.0, -152.0), "door": Vector2(36.0, -48.0)},
	"shop_grilled_fish": {"steam": Vector2(-18.0, -148.0), "door": Vector2(34.0, -46.0)},
	"shop_catnip_cafe": {"steam": Vector2(24.0, -154.0), "door": Vector2(34.0, -48.0)},
	"shop_dog_bbq": {"steam": Vector2(-22.0, -150.0), "door": Vector2(36.0, -46.0)},
	"shop_capybara_onsen": {"steam": Vector2(0.0, -148.0), "door": Vector2(34.0, -46.0)},
	"shop_grooming": {"steam": Vector2(20.0, -146.0), "door": Vector2(36.0, -48.0)},
	"shop_massage": {"steam": Vector2(-16.0, -142.0), "door": Vector2(34.0, -48.0)},
}

const INK := Color("#4A3525")
const CREAM := Color("#FFF8EC")
const WARM_GOLD := Color("#FFD66B")
const SOFT_MINT := Color("#8CD3B0")
const SOFT_SKY := Color("#A8DCF0")

const POLL_INTERVAL := 0.22
const REDRAW_INTERVAL := 0.05 # ~20 FPS 轻柔营业节奏
const FADE_IN_SPEED := 3.6
const FADE_OUT_SPEED := 3.4
const FALLBACK_ARRIVE_DIST := 120.0

var _building_id: String = ""
var _has_texture: bool = true
var _steam_origin: Vector2 = Vector2(-22.0, -148.0)
var _door_origin: Vector2 = Vector2(34.0, -48.0)

var _unshaded_mat: CanvasItemMaterial
var _is_occupied: bool = false
var _visit_activity: String = ""
var _active_alpha: float = 0.0
var _time_sec: float = 0.0
var _poll_accum: float = 0.0
var _redraw_accum: float = 0.0
var _phase_offset: float = 0.0
var _redraw_count: int = 0
var _sibling_scan_count: int = 0
var _visitor_ref: WeakRef
var _visitor_uid: String = ""


func configure(b_id: String, has_texture: bool) -> void:
	_building_id = b_id
	_has_texture = has_texture
	var cfg: Dictionary = SHOP_ANCHORS.get(_building_id, {})
	if _has_texture:
		_steam_origin = cfg.get("steam", Vector2(-20.0, -148.0)) as Vector2
		_door_origin = cfg.get("door", Vector2(34.0, -48.0)) as Vector2
	else:
		_steam_origin = Vector2(-12.0, -96.0)
		_door_origin = Vector2(26.0, -34.0)
	var h: int = absi((_building_id + str(get_instance_id())).hash())
	_phase_offset = fposmod(float(h % 6283) / 1000.0 + 0.19, TAU)
	_poll_accum = fposmod(float(h % 220) / 1000.0, POLL_INTERVAL)
	_is_occupied = false
	_visit_activity = ""
	_active_alpha = 0.0
	_redraw_accum = 0.0
	_visitor_ref = null
	_visitor_uid = ""
	if is_inside_tree():
		_ensure_unshaded_material()
		refresh_visit_state(true)


func _enter_tree() -> void:
	z_index = 3
	_ensure_unshaded_material()
	_visitor_ref = null
	_visitor_uid = ""
	refresh_visit_state(true)


func _exit_tree() -> void:
	material = null
	_unshaded_mat = null
	_visitor_ref = null
	_visitor_uid = ""


func _ensure_unshaded_material() -> void:
	if _unshaded_mat == null:
		_unshaded_mat = CanvasItemMaterial.new()
		_unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = _unshaded_mat


func reset_redraw_counter() -> void:
	_redraw_count = 0
	_sibling_scan_count = 0


func is_visit_active() -> bool:
	return _is_occupied or _active_alpha > 0.01


func get_debug_state() -> Dictionary:
	return {
		"building_id": _building_id,
		"occupied": _is_occupied,
		"visit_activity": _visit_activity,
		"alpha": _active_alpha,
		"mode": "steam" if STEAM_SHOPS.has(_building_id) else "welcome",
		"redraw_count": _redraw_count,
		"sibling_scan_count": _sibling_scan_count,
		"child_count": get_child_count(),
	}


func refresh_visit_state(immediate: bool = false) -> void:
	var prev_occ := _is_occupied
	var prev_act := _visit_activity
	var res := _scan_for_active_visitor()
	_is_occupied = bool(res["occupied"])
	_visit_activity = str(res["activity"])
	if immediate:
		_active_alpha = 1.0 if _is_occupied else 0.0
		if _is_occupied or prev_occ:
			_request_redraw()
	elif prev_occ != _is_occupied or prev_act != _visit_activity:
		_request_redraw()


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

	_poll_accum += dt
	if _poll_accum >= POLL_INTERVAL:
		_poll_accum = 0.0
		refresh_visit_state(false)

	if _is_occupied:
		_active_alpha = minf(1.0, _active_alpha + dt * FADE_IN_SPEED)
	else:
		var prev_a := _active_alpha
		_active_alpha = maxf(0.0, _active_alpha - dt * FADE_OUT_SPEED)
		if prev_a > 0.0 and _active_alpha <= 0.0:
			_request_redraw()

	# 店铺空闲且淡出完成后保持零重绘。
	if _active_alpha <= 0.0:
		_redraw_accum = 0.0
		return

	_time_sec += dt
	_redraw_accum += dt
	if _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = 0.0
		_request_redraw()


func _matches_uid(node: Node2D, uid: String) -> bool:
	var res: Variant = node.get("resident")
	return res is Object and is_instance_valid(res) and str(res.get("uid")) == uid


func _scan_for_active_visitor() -> Dictionary:
	var p := get_parent() as Node2D
	if p == null or not is_instance_valid(p):
		_visitor_ref = null
		_visitor_uid = ""
		return {"occupied": false, "activity": ""}
	var iid := str(p.get("instance_id"))
	if iid.is_empty():
		_visitor_ref = null
		_visitor_uid = ""
		return {"occupied": false, "activity": ""}
	# 无本店预约时直接 O(1) 返回，避免空闲店铺反复扫描同级节点。
	if GameManager == null or not GameManager.visit_slots.has(iid):
		_visitor_ref = null
		_visitor_uid = ""
		return {"occupied": false, "activity": ""}
	var booked_uid := str(GameManager.visit_slots.get(iid, ""))
	if booked_uid.is_empty():
		_visitor_ref = null
		_visitor_uid = ""
		return {"occupied": false, "activity": ""}
	var container := p.get_parent()
	if container == null or not is_instance_valid(container):
		_visitor_ref = null
		_visitor_uid = ""
		return {"occupied": false, "activity": ""}

	var visitor: Node2D = null
	if _visitor_uid == booked_uid and _visitor_ref != null:
		var cached: Variant = _visitor_ref.get_ref()
		if cached is Node2D and is_instance_valid(cached):
			var c_node := cached as Node2D
			if not c_node.is_queued_for_deletion() and c_node.get_parent() == container and _matches_uid(c_node, booked_uid):
				visitor = c_node
			else:
				_visitor_ref = null
				_visitor_uid = ""
		else:
			_visitor_ref = null
			_visitor_uid = ""

	if visitor == null:
		_sibling_scan_count += 1
		for child in container.get_children():
			if child == p or not (child is Node2D) or not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			var sibling := child as Node2D
			if _matches_uid(sibling, booked_uid):
				visitor = sibling
				_visitor_ref = weakref(sibling)
				_visitor_uid = booked_uid
				break

	if visitor == null:
		return {"occupied": false, "activity": ""}

	if visitor.has_method("life_snapshot"):
		var raw: Variant = visitor.call("life_snapshot")
		if raw is Dictionary:
			var d := raw as Dictionary
			var act := str(d.get("activity", ""))
			if str(d.get("target_id", "")) == iid and ACTIVE_SHOP_ACTIVITIES.has(act):
				return {"occupied": true, "activity": act}
		return {"occupied": false, "activity": ""}

	if visitor.position.distance_to(p.position) <= FALLBACK_ARRIVE_DIST:
		return {"occupied": true, "activity": "visit"}
	return {"occupied": false, "activity": ""}


func _night_soften() -> float:
	if TimeWeatherManager != null and TimeWeatherManager.current_phase_id == "night":
		return 0.78
	return 1.0


func _draw() -> void:
	if _active_alpha <= 0.01:
		return
	var a := _active_alpha * _night_soften()
	var t := _time_sec + _phase_offset

	if STEAM_SHOPS.has(_building_id):
		_draw_steam_wisps(t, a)
		_draw_welcome_bell(t, a * 0.85)
	elif _building_id == "shop_grooming":
		_draw_grooming_bubbles(t, a)
		_draw_welcome_bell(t, a)
	else:
		_draw_welcome_bell(t, a)
		_draw_cozy_chime_arcs(t, a)


func _draw_steam_wisps(t: float, alpha: float) -> void:
	# 3 缕克制柔缓升起的暖白炊烟/蒸汽（绝不与顶部的店名/热潮/缺料标签重叠）
	for i in range(3):
		var life := fposmod(t * 0.42 + float(i) * 0.33, 1.0)
		var drift_x := sin(life * 4.4 + float(i) * 1.9) * 6.5 + life * 7.0
		var rise_y := -life * 34.0
		var p := _steam_origin + Vector2(drift_x + (float(i) - 1.0) * 8.0, rise_y)
		var r := 3.6 + life * 5.2
		var pa := sin(life * PI) * (1.0 - life * 0.35) * 0.34 * alpha
		if pa <= 0.01:
			continue
		draw_circle(p, r, Color(CREAM.r, CREAM.g, CREAM.b, pa))
		draw_circle(p + Vector2(-1.2, -1.0), r * 0.52, Color(1.0, 1.0, 1.0, pa * 0.65))


func _draw_grooming_bubbles(t: float, alpha: float) -> void:
	# 洗护屋到访时 2 颗极轻柔的小泡泡微光（避免喧宾夺主）
	for i in range(2):
		var life := fposmod(t * 0.48 + float(i) * 0.50, 1.0)
		var bp := _steam_origin + Vector2(sin(life * TAU + float(i)) * 7.0 + float(i) * 10.0, -life * 30.0)
		var br := 3.4 + sin(life * PI) * 1.6
		var ba := sin(life * PI) * 0.62 * alpha
		draw_circle(bp, br, Color(SOFT_SKY.r, SOFT_SKY.g, SOFT_SKY.b, ba * 0.28))
		draw_arc(bp, br, 0.0, TAU, 14, Color(CREAM.r, CREAM.g, CREAM.b, ba), 1.4, true)
		draw_circle(bp + Vector2(-br * 0.35, -br * 0.35), 1.1, Color(1.0, 1.0, 1.0, ba * 0.9))


func _draw_welcome_bell(t: float, alpha: float) -> void:
	# 门前克制的迎客铜铃与轻柔晃动（不与 AtmosphereOverlay 的暖光点叠曝）
	var sway := sin(t * 3.8) * 0.24
	var bell_pos := _door_origin + Vector2(sin(sway) * 3.5, 0.0)
	var ink := Color(INK.r, INK.g, INK.b, 0.80 * alpha)
	var gold := Color(WARM_GOLD.r, WARM_GOLD.g, WARM_GOLD.b, 0.90 * alpha)

	draw_line(_door_origin + Vector2(0.0, -7.0), bell_pos + Vector2(0.0, -3.5), ink, 1.8, true)
	draw_circle(bell_pos, 5.2, ink)
	draw_circle(bell_pos, 3.8, gold)
	draw_circle(bell_pos + Vector2(-1.2, -1.2), 1.2, Color(CREAM.r, CREAM.g, CREAM.b, 0.88 * alpha))

	# 铃旁一道小巧的迎客声波短弧
	var ring_life := fposmod(t * 0.95, 1.0)
	var ra := sin(ring_life * PI) * 0.62 * alpha
	if ra > 0.02:
		draw_arc(bell_pos, 7.5 + ring_life * 5.5, -0.75, 0.65, 10, Color(CREAM.r, CREAM.g, CREAM.b, ra), 1.6, true)


func _draw_cozy_chime_arcs(t: float, alpha: float) -> void:
	# 踩奶按摩馆等休闲店铺到访时的 2 颗轻缓柔光小音符点
	for i in range(2):
		var life := fposmod(t * 0.46 + float(i) * 0.50, 1.0)
		var pos := _door_origin + Vector2(12.0 + float(i) * 8.0 + sin(life * TAU) * 3.0, -14.0 - life * 22.0)
		var pa := sin(life * PI) * 0.72 * alpha
		draw_circle(pos, 2.8, Color(SOFT_MINT.r, SOFT_MINT.g, SOFT_MINT.b, pa))
		draw_circle(pos, 1.4, Color(CREAM.r, CREAM.g, CREAM.b, pa * 0.9))
