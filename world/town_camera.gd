extends Camera2D

## 竖屏 2.5D 触控与鼠标相机（支持单指/左键惯性拖屏、双指中点捏合平滑缩放、高 DPI 防误触点击判定）

signal world_tapped(world_pos: Vector2)

const BASE_MAP_SIZE: int = 48
const BASE_BOUNDS_RECT := Rect2(-3250.0, -140.0, 6500.0, 3360.0)

@export var min_zoom: float = 0.28
@export var max_zoom: float = 1.65
@export var drag_threshold_px: float = 18.0
@export var bounds_rect: Rect2 = BASE_BOUNDS_RECT
@export var drag_inertia_damping: float = 8.0
@export var max_inertia_speed: float = 2400.0
@export var inertia_stop_speed: float = 12.0
@export var zoom_lerp_speed: float = 14.0

var _touches: Dictionary = {} # int -> Vector2 (screen_pos)
var _pinch_start_dist: float = 0.0
var _pinch_start_zoom: float = 1.0
var _pinch_last_midpoint: Vector2 = Vector2.ZERO
var _mouse_down: bool = false
var _press_screen_pos: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _had_multi_touch: bool = false
var _pan_velocity: Vector2 = Vector2.ZERO
var _last_drag_time_usec: int = 0
var _target_zoom: float = 1.0
var _zoom_anchor_screen: Vector2 = Vector2.ZERO
var _has_zoom_anchor: bool = false
var _emulate_touch_from_mouse: bool = false


func _ready() -> void:
	_target_zoom = clampf(zoom.x, min_zoom, max_zoom)
	zoom = Vector2(_target_zoom, _target_zoom)
	_emulate_touch_from_mouse = bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false))


func _process(delta: float) -> void:
	if MiniGameBridge.is_in_minigame:
		if not _touches.is_empty() or _mouse_down or _pan_velocity != Vector2.ZERO:
			_reset_input_state()
		return

	# 平滑缩放插值，保持捏合中点（或鼠标指针）对应的世界坐标稳定
	if absf(zoom.x - _target_zoom) > 0.0005:
		var old_zoom: float = zoom.x
		var weight: float = 1.0 - exp(-zoom_lerp_speed * delta)
		var next_zoom: float = lerpf(old_zoom, _target_zoom, weight)
		if _has_zoom_anchor and old_zoom > 0.001 and next_zoom > 0.001:
			var viewport_center: Vector2 = get_viewport_rect().size * 0.5
			var anchor_offset: Vector2 = _zoom_anchor_screen - viewport_center
			position += anchor_offset * (1.0 / old_zoom - 1.0 / next_zoom)
		zoom = Vector2(next_zoom, next_zoom)
		_clamp_position()
	elif zoom.x != _target_zoom:
		zoom = Vector2(_target_zoom, _target_zoom)
		_has_zoom_anchor = false

	# 松手后的单指拖屏惯性与指数阻尼
	if _touches.is_empty() and not _mouse_down:
		if _pan_velocity.length_squared() > inertia_stop_speed * inertia_stop_speed:
			var prev_pos: Vector2 = position
			position += _pan_velocity * delta
			_clamp_position()
			if is_equal_approx(position.x, bounds_rect.position.x) or is_equal_approx(position.x, bounds_rect.end.x):
				if is_equal_approx(position.x, prev_pos.x):
					_pan_velocity.x = 0.0
			if is_equal_approx(position.y, bounds_rect.position.y) or is_equal_approx(position.y, bounds_rect.end.y):
				if is_equal_approx(position.y, prev_pos.y):
					_pan_velocity.y = 0.0
			_pan_velocity *= exp(-drag_inertia_damping * delta)
		else:
			_pan_velocity = Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if MiniGameBridge.is_in_minigame:
		return

	# 手机多点触控（兼容 Android / iOS 真机）
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			_pan_velocity = Vector2.ZERO
			_last_drag_time_usec = 0
			if _touches.size() == 1:
				_press_screen_pos = t.position
				_is_dragging = false
				_had_multi_touch = false
			elif _touches.size() == 2:
				_is_dragging = true
				_had_multi_touch = true
				var pts: Array = _touches.values()
				var p0: Vector2 = pts[0]
				var p1: Vector2 = pts[1]
				_pinch_start_dist = p0.distance_to(p1)
				_pinch_start_zoom = _target_zoom
				_pinch_last_midpoint = (p0 + p1) * 0.5
				_zoom_anchor_screen = _pinch_last_midpoint
				_has_zoom_anchor = true
		else:
			var was_single: bool = _touches.size() == 1
			_touches.erase(t.index)
			if was_single and not _is_dragging and not _had_multi_touch:
				world_tapped.emit(_screen_to_world(t.position))
			elif _touches.size() == 1:
				# 双指松开一指后平滑退回单指，防止画面跳变
				var remaining: Vector2 = _touches.values()[0]
				_press_screen_pos = remaining
				_pan_velocity = Vector2.ZERO
				_last_drag_time_usec = 0
			if _touches.is_empty():
				if _had_multi_touch or not _is_dragging or _is_drag_stale():
					_pan_velocity = Vector2.ZERO
				_is_dragging = false
				_had_multi_touch = false
				_last_drag_time_usec = 0
		return

	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() == 1:
			if d.position.distance_to(_press_screen_pos) > drag_threshold_px:
				_is_dragging = true
			if _is_dragging:
				var world_delta: Vector2 = -d.relative / zoom
				position += world_delta
				_clamp_position()
				_record_drag_velocity(world_delta)
		elif _touches.size() == 2:
			var pts: Array = _touches.values()
			var p0: Vector2 = pts[0]
			var p1: Vector2 = pts[1]
			var curr_midpoint: Vector2 = (p0 + p1) * 0.5
			var mid_delta: Vector2 = curr_midpoint - _pinch_last_midpoint
			position -= mid_delta / zoom
			_pinch_last_midpoint = curr_midpoint
			if _pinch_start_dist > 10.0:
				var curr_dist: float = p0.distance_to(p1)
				_target_zoom = clampf(_pinch_start_zoom * (curr_dist / _pinch_start_dist), min_zoom, max_zoom)
			_zoom_anchor_screen = curr_midpoint
			_has_zoom_anchor = true
			_clamp_position()
		return

	# 桌面端鼠标兼容（滚轮平滑缩放；若未启用 emulate_touch_from_mouse 则兼顾左键拖拽与点击）
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_set_zoom_target(_target_zoom + 0.12, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_set_zoom_target(_target_zoom - 0.12, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT and not _emulate_touch_from_mouse:
			if mb.pressed:
				_mouse_down = true
				_press_screen_pos = mb.position
				_is_dragging = false
				_pan_velocity = Vector2.ZERO
				_last_drag_time_usec = 0
			else:
				if _mouse_down and not _is_dragging:
					world_tapped.emit(_screen_to_world(mb.position))
				elif not _is_dragging or _is_drag_stale():
					_pan_velocity = Vector2.ZERO
				_mouse_down = false
				_is_dragging = false
				_last_drag_time_usec = 0
	elif event is InputEventMouseMotion and _mouse_down and not _emulate_touch_from_mouse:
		var mm := event as InputEventMouseMotion
		if mm.position.distance_to(_press_screen_pos) > drag_threshold_px:
			_is_dragging = true
		if _is_dragging:
			var world_delta: Vector2 = -mm.relative / zoom
			position += world_delta
			_clamp_position()
			_record_drag_velocity(world_delta)


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func set_target_zoom_immediate(val: float) -> void:
	_target_zoom = clampf(val, min_zoom, max_zoom)
	zoom = Vector2(_target_zoom, _target_zoom)
	_has_zoom_anchor = false


func update_bounds_for_map_size(map_size: int) -> void:
	var clamped_size: int = clampi(map_size, BASE_MAP_SIZE, 64)
	var extra_tiles: float = float(clamped_size - BASE_MAP_SIZE)
	var half_w_expand: float = extra_tiles * IsoGrid.HALF_W
	var h_expand: float = extra_tiles * IsoGrid.TILE_H
	bounds_rect = Rect2(
		BASE_BOUNDS_RECT.position.x - half_w_expand,
		BASE_BOUNDS_RECT.position.y,
		BASE_BOUNDS_RECT.size.x + half_w_expand * 2.0,
		BASE_BOUNDS_RECT.size.y + h_expand
	)
	_clamp_position()


func _set_zoom_target(val: float, anchor_screen: Vector2) -> void:
	_target_zoom = clampf(val, min_zoom, max_zoom)
	_zoom_anchor_screen = anchor_screen
	_has_zoom_anchor = true


func _record_drag_velocity(world_delta: Vector2) -> void:
	var now_usec: int = Time.get_ticks_usec()
	if _last_drag_time_usec > 0:
		var dt: float = clampf(float(now_usec - _last_drag_time_usec) / 1000000.0, 0.004, 0.1)
		var inst_vel: Vector2 = world_delta / dt
		_pan_velocity = _pan_velocity.lerp(inst_vel, 0.45).limit_length(max_inertia_speed)
	_last_drag_time_usec = now_usec


func _is_drag_stale() -> bool:
	if _last_drag_time_usec == 0:
		return true
	return (Time.get_ticks_usec() - _last_drag_time_usec) > 90000


func _reset_input_state() -> void:
	_touches.clear()
	_mouse_down = false
	_is_dragging = false
	_had_multi_touch = false
	_pan_velocity = Vector2.ZERO
	_last_drag_time_usec = 0
	_has_zoom_anchor = false


func _clamp_position() -> void:
	position.x = clampf(position.x, bounds_rect.position.x, bounds_rect.end.x)
	position.y = clampf(position.y, bounds_rect.position.y, bounds_rect.end.y)
