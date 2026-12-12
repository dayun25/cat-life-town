extends Camera2D

## 竖屏 2.5D 触控与鼠标相机（支持单指/左键惯性拖屏、双指中点捏合平滑缩放、高 DPI 防误触点击判定）

signal world_tapped(world_pos: Vector2)
signal world_hovered(world_pos: Vector2)
signal placement_dragged(world_pos: Vector2)

var input_blocked := false:
	set(value):
		if input_blocked != value:
			_reset_input_state()
		input_blocked = value

# 由主城仅在按住幽灵时返回拖拽锚点，保留指尖与占地原点之间的偏移。
var placement_anchor: Callable
var _dragging_preview := false
var _anchor_offset := Vector2.ZERO

const MOUSE_POINTER := -2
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
var _press_screen_pos: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _had_multi_touch: bool = false
var _pan_velocity: Vector2 = Vector2.ZERO
var _last_drag_time_usec: int = 0
var _target_zoom: float = 1.0
var _zoom_anchor_screen: Vector2 = Vector2.ZERO
var _has_zoom_anchor: bool = false
var _app_paused: bool = false
var _window_unfocused: bool = false
var _ignored_keys: Dictionary = {}

const MOVE_KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]


func is_input_suspended() -> bool:
	return _app_paused or _window_unfocused


func _is_move_key_active(key: Key) -> bool:
	if not Input.is_key_pressed(key):
		_ignored_keys.erase(key)
		return false
	return not _ignored_keys.has(key)


func _capture_stuck_keys() -> void:
	_ignored_keys.clear()
	for key in MOVE_KEYS:
		if Input.is_key_pressed(key):
			_ignored_keys[key] = true


func _ready() -> void:
	_target_zoom = clampf(zoom.x, min_zoom, max_zoom)
	zoom = Vector2(_target_zoom, _target_zoom)


func _process(delta: float) -> void:
	if input_blocked or is_input_suspended() or MiniGameBridge.is_in_minigame:
		if not _touches.is_empty() or _pan_velocity != Vector2.ZERO or _has_zoom_anchor:
			_reset_input_state()
		return

	var focus := get_viewport().gui_get_focus_owner()
	if _touches.is_empty() and not (focus is LineEdit or focus is TextEdit):
		var direction := Vector2(
			int(_is_move_key_active(KEY_D)) - int(_is_move_key_active(KEY_A)),
			int(_is_move_key_active(KEY_S)) - int(_is_move_key_active(KEY_W))
		)
		if focus == null:
			direction += Vector2(
				int(_is_move_key_active(KEY_RIGHT)) - int(_is_move_key_active(KEY_LEFT)),
				int(_is_move_key_active(KEY_DOWN)) - int(_is_move_key_active(KEY_UP))
			)
		if direction != Vector2.ZERO:
			_pan_velocity = Vector2.ZERO
			position += direction.normalized() * 740.0 * delta / zoom
			_clamp_position()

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
	if _touches.is_empty():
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


# 从地图开始的手势由相机跟踪至松开（即使手指滑过 HUD）。
# 仅在 GUI 未消费按下事件时开始，排除 Godot 双向模拟产生的重复事件。
func _input(event: InputEvent) -> void:
	if input_blocked or is_input_suspended() or MiniGameBridge.is_in_minigame or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch and not event.pressed:
		_release(event.index, event.position, event.canceled)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_release(MOUSE_POINTER, event.position, event.canceled)
	elif event is InputEventMouseMotion:
		_drag(MOUSE_POINTER, event.position)


func _unhandled_input(event: InputEvent) -> void:
	if input_blocked or is_input_suspended() or MiniGameBridge.is_in_minigame or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch and event.pressed:
		_press(event.index, event.position)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_set_zoom_target(_target_zoom * 1.15, event.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				_set_zoom_target(_target_zoom / 1.15, event.position)
			MOUSE_BUTTON_LEFT:
				_press(MOUSE_POINTER, event.position)
	elif event is InputEventMouseMotion and _touches.is_empty():
		world_hovered.emit(_screen_to_world(event.position))


func _press(id: int, point: Vector2) -> void:
	_touches[id] = point
	_pan_velocity = Vector2.ZERO
	_last_drag_time_usec = 0
	if _touches.size() == 1:
		_press_screen_pos = point
		_is_dragging = false
		_had_multi_touch = false
		var world := _screen_to_world(point)
		var anchor: Variant = placement_anchor.call(world) if placement_anchor.is_valid() else null
		_dragging_preview = anchor is Vector2
		if _dragging_preview:
			_anchor_offset = anchor - world
	elif _touches.size() == 2:
		_is_dragging = true
		_had_multi_touch = true
		_dragging_preview = false
		_start_pinch()


func _start_pinch() -> void:
	var pts := _touches.values()
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	_pinch_start_dist = a.distance_to(b)
	_pinch_start_zoom = _target_zoom
	_pinch_last_midpoint = (a + b) * 0.5
	_zoom_anchor_screen = _pinch_last_midpoint
	_has_zoom_anchor = true


func _release(id: int, point: Vector2, canceled: bool) -> void:
	if not _touches.has(id):
		return
	_touches.erase(id)
	if _touches.size() == 2:
		_start_pinch()
	elif _touches.size() == 1:
		_press_screen_pos = _touches.values()[0]
		_pan_velocity = Vector2.ZERO
		_last_drag_time_usec = 0
	elif _touches.is_empty():
		var tapped := not canceled and not _is_dragging and not _had_multi_touch and point.distance_to(_press_screen_pos) <= drag_threshold_px
		if canceled or _had_multi_touch or not _is_dragging or _is_drag_stale():
			_pan_velocity = Vector2.ZERO
		_is_dragging = false
		_had_multi_touch = false
		_dragging_preview = false
		_last_drag_time_usec = 0
		if tapped:
			world_tapped.emit(_screen_to_world(point))


func _drag(id: int, point: Vector2) -> void:
	if not _touches.has(id):
		return
	var previous: Vector2 = _touches[id]
	_touches[id] = point
	if _touches.size() == 1:
		if point.distance_to(_press_screen_pos) > drag_threshold_px:
			_is_dragging = true
		if not _is_dragging:
			return
		if _dragging_preview:
			placement_dragged.emit(_screen_to_world(point) + _anchor_offset)
		else:
			var world_delta := (previous - point) / zoom
			position += world_delta
			_clamp_position()
			_record_drag_velocity(world_delta)
	elif _touches.size() == 2:
		var pts := _touches.values()
		var a: Vector2 = pts[0]
		var b: Vector2 = pts[1]
		var midpoint := (a + b) * 0.5
		position -= (midpoint - _pinch_last_midpoint) / zoom
		_pinch_last_midpoint = midpoint
		if _pinch_start_dist > 10.0:
			_set_zoom_target(_pinch_start_zoom * a.distance_to(b) / _pinch_start_dist, midpoint)
		_clamp_position()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			_reset_input_state()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_unfocused = true
			_reset_input_state()
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
			if not is_input_suspended():
				_capture_stuck_keys()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_unfocused = false
			if not is_input_suspended():
				_capture_stuck_keys()


func has_active_gesture() -> bool:
	return not _touches.is_empty()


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
	_dragging_preview = false
	_is_dragging = false
	_had_multi_touch = false
	_pan_velocity = Vector2.ZERO
	_last_drag_time_usec = 0
	_pinch_start_dist = 0.0
	_pinch_last_midpoint = Vector2.ZERO
	_press_screen_pos = Vector2.ZERO
	_target_zoom = clampf(zoom.x, min_zoom, max_zoom)
	_pinch_start_zoom = _target_zoom
	_has_zoom_anchor = false


func _clamp_position() -> void:
	position.x = clampf(position.x, bounds_rect.position.x, bounds_rect.end.x)
	position.y = clampf(position.y, bounds_rect.position.y, bounds_rect.end.y)
