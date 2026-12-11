class_name SafeAreaHelper
extends RefCounted

## 移动端安全区适配工具（适配 Android / iOS 竖屏挖孔屏、刘海屏、圆角与底部手势条）
## 桌面端无安全区裁切时自动返回 0 偏移，不影响桌面开发与调试。

const _META_BASE_OFFSETS := &"_safe_area_base_offsets"
const _META_BOUND_VIEWPORT := &"_safe_area_bound_viewport"


static func get_viewport_insets(viewport: Viewport) -> Dictionary:
	var zero := {
		"top": 0.0,
		"bottom": 0.0,
		"left": 0.0,
		"right": 0.0,
	}
	if viewport == null:
		return zero
	if DisplayServer.get_name() == "headless":
		return zero

	var screen_size: Vector2i = DisplayServer.screen_get_size()
	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	if screen_size.x <= 0 or screen_size.y <= 0:
		return zero
	if safe_area.size.x <= 0 or safe_area.size.y <= 0:
		return zero

	# 桌面窗口模式下，Godot 默认返回窗口自身尺寸，不应与整个显示器分辨率相减产生伪边距
	var window_size: Vector2i = DisplayServer.window_get_size()
	if not _is_mobile_platform() and safe_area.position == Vector2i.ZERO and safe_area.size == window_size:
		return zero

	var viewport_size: Vector2 = viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return zero

	var ref_size: Vector2 = Vector2(screen_size)
	if window_size.x > 0 and window_size.y > 0 and not _is_mobile_platform():
		ref_size = Vector2(window_size)

	var px_left: float = maxf(0.0, float(safe_area.position.x))
	var px_top: float = maxf(0.0, float(safe_area.position.y))
	var px_right: float = maxf(0.0, ref_size.x - float(safe_area.end.x))
	var px_bottom: float = maxf(0.0, ref_size.y - float(safe_area.end.y))

	var scale_x: float = viewport_size.x / ref_size.x
	var scale_y: float = viewport_size.y / ref_size.y

	var max_inset_x: float = viewport_size.x * 0.25
	var max_inset_y: float = viewport_size.y * 0.25

	return {
		"top": clampf(px_top * scale_y, 0.0, max_inset_y),
		"bottom": clampf(px_bottom * scale_y, 0.0, max_inset_y),
		"left": clampf(px_left * scale_x, 0.0, max_inset_x),
		"right": clampf(px_right * scale_x, 0.0, max_inset_x),
	}


static func apply_to_control(
	ctrl: Control,
	base_left: float = 0.0,
	base_top: float = 0.0,
	base_right: float = 0.0,
	base_bottom: float = 0.0
) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return

	ctrl.set_meta(_META_BASE_OFFSETS, [base_left, base_top, base_right, base_bottom])
	_apply_full_rect_offsets(ctrl)

	var viewport: Viewport = ctrl.get_viewport()
	if viewport != null and not ctrl.has_meta(_META_BOUND_VIEWPORT):
		ctrl.set_meta(_META_BOUND_VIEWPORT, true)
		viewport.size_changed.connect(func() -> void:
			if is_instance_valid(ctrl):
				_apply_full_rect_offsets(ctrl)
		)


static func apply_to_town_hud(top_bar: Control, toast_label: Control, bottom_bar: Control) -> void:
	var anchor_ctrl: Control = top_bar if top_bar != null else (bottom_bar if bottom_bar != null else toast_label)
	if anchor_ctrl == null or not is_instance_valid(anchor_ctrl):
		return

	_record_base_offsets_if_needed(top_bar)
	_record_base_offsets_if_needed(toast_label)
	_record_base_offsets_if_needed(bottom_bar)
	_apply_town_hud_offsets(top_bar, toast_label, bottom_bar)

	var viewport: Viewport = anchor_ctrl.get_viewport()
	if viewport != null and not anchor_ctrl.has_meta(_META_BOUND_VIEWPORT):
		anchor_ctrl.set_meta(_META_BOUND_VIEWPORT, true)
		viewport.size_changed.connect(func() -> void:
			_apply_town_hud_offsets(top_bar, toast_label, bottom_bar)
		)


static func _apply_full_rect_offsets(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var viewport: Viewport = ctrl.get_viewport()
	var insets: Dictionary = get_viewport_insets(viewport)
	var base: Array = ctrl.get_meta(_META_BASE_OFFSETS, [ctrl.offset_left, ctrl.offset_top, ctrl.offset_right, ctrl.offset_bottom])

	ctrl.offset_left = float(base[0]) + float(insets["left"])
	ctrl.offset_top = float(base[1]) + float(insets["top"])
	ctrl.offset_right = float(base[2]) - float(insets["right"])
	ctrl.offset_bottom = float(base[3]) - float(insets["bottom"])


static func _apply_town_hud_offsets(top_bar: Control, toast_label: Control, bottom_bar: Control) -> void:
	var ref_ctrl: Control = top_bar if is_instance_valid(top_bar) else (bottom_bar if is_instance_valid(bottom_bar) else toast_label)
	if ref_ctrl == null or not is_instance_valid(ref_ctrl):
		return
	var insets: Dictionary = get_viewport_insets(ref_ctrl.get_viewport())
	var top_inset: float = float(insets["top"])
	var bottom_inset: float = float(insets["bottom"])
	var left_inset: float = float(insets["left"])
	var right_inset: float = float(insets["right"])

	if top_bar != null and is_instance_valid(top_bar):
		var base: Array = top_bar.get_meta(_META_BASE_OFFSETS)
		top_bar.offset_left = float(base[0]) + left_inset
		top_bar.offset_top = float(base[1]) + top_inset
		top_bar.offset_right = float(base[2]) - right_inset
		top_bar.offset_bottom = float(base[3]) + top_inset

	if toast_label != null and is_instance_valid(toast_label):
		var base: Array = toast_label.get_meta(_META_BASE_OFFSETS)
		toast_label.offset_top = float(base[1]) + top_inset
		toast_label.offset_bottom = float(base[3]) + top_inset

	if bottom_bar != null and is_instance_valid(bottom_bar):
		var base: Array = bottom_bar.get_meta(_META_BASE_OFFSETS)
		bottom_bar.offset_left = float(base[0]) + left_inset
		bottom_bar.offset_top = float(base[1]) - bottom_inset
		bottom_bar.offset_right = float(base[2]) - right_inset
		bottom_bar.offset_bottom = float(base[3]) - bottom_inset


static func _record_base_offsets_if_needed(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	if not ctrl.has_meta(_META_BASE_OFFSETS):
		ctrl.set_meta(_META_BASE_OFFSETS, [ctrl.offset_left, ctrl.offset_top, ctrl.offset_right, ctrl.offset_bottom])


static func _is_mobile_platform() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
