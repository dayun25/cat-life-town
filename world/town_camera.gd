extends Camera2D

## 竖屏 2.5D 触控与鼠标相机（支持单指/左键拖屏、滚轮与双指捏合缩放、点击与拖拽区分）

signal world_tapped(world_pos: Vector2)

@export var min_zoom: float = 0.55
@export var max_zoom: float = 1.65
@export var drag_threshold_px: float = 14.0
@export var bounds_rect: Rect2 = Rect2(-980, -180, 1960, 1340)

var _touches: Dictionary = {} # index -> screen_pos
var _pinch_start_dist: float = 0.0
var _pinch_start_zoom: float = 1.0
var _mouse_down: bool = false
var _press_screen_pos: Vector2 = Vector2.ZERO
var _is_dragging: bool = false


func _unhandled_input(event: InputEvent) -> void:
	if MiniGameBridge.is_in_minigame:
		return

	# 手机多点触控（兼容 Android / iOS）
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			if _touches.size() == 1:
				_press_screen_pos = t.position
				_is_dragging = false
			elif _touches.size() == 2:
				_is_dragging = true
				var pts := _touches.values()
				_pinch_start_dist = pts[0].distance_to(pts[1])
				_pinch_start_zoom = zoom.x
		else:
			var was_single := _touches.size() == 1
			_touches.erase(t.index)
			if was_single and not _is_dragging:
				world_tapped.emit(get_global_mouse_position())
			if _touches.is_empty():
				_is_dragging = false
		return

	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() == 1:
			if d.position.distance_to(_press_screen_pos) > drag_threshold_px:
				_is_dragging = true
			if _is_dragging:
				position -= d.relative / zoom
				_clamp_position()
		elif _touches.size() == 2 and _pinch_start_dist > 10.0:
			var pts := _touches.values()
			var curr_dist: float = pts[0].distance_to(pts[1])
			var new_zoom := clampf(_pinch_start_zoom * (curr_dist / _pinch_start_dist), min_zoom, max_zoom)
			zoom = Vector2(new_zoom, new_zoom)
		return

	# 桌面端鼠标兼容（方便电脑调试）
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_down = true
				_press_screen_pos = mb.position
				_is_dragging = false
			else:
				if _mouse_down and not _is_dragging:
					world_tapped.emit(get_global_mouse_position())
				_mouse_down = false
				_is_dragging = false
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_set_zoom_scalar(zoom.x + 0.1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_set_zoom_scalar(zoom.x - 0.1)
	elif event is InputEventMouseMotion and _mouse_down:
		var mm := event as InputEventMouseMotion
		if mm.position.distance_to(_press_screen_pos) > drag_threshold_px:
			_is_dragging = true
		if _is_dragging:
			position -= mm.relative / zoom
			_clamp_position()


func _set_zoom_scalar(val: float) -> void:
	var clamped := clampf(val, min_zoom, max_zoom)
	zoom = Vector2(clamped, clamped)


func _clamp_position() -> void:
	position.x = clampf(position.x, bounds_rect.position.x, bounds_rect.end.x)
	position.y = clampf(position.y, bounds_rect.position.y, bounds_rect.end.y)
