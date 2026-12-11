class_name SafeAreaHelper
extends RefCounted

## 移动端多分辨率 / 多比例自适应与安全区布局工具
## - 修复桌面端 DisplayServer.get_display_safe_area() 返回显示器工作区坐标导致 UI 右偏的问题
## - 在 Android / iOS 真机上精确换算刘海屏、挖孔屏、圆角与底部手势条安全区
## - 支持 16:9、19.5:9、20:9、21:9 全面屏及折叠屏/平板居中限宽（防止宽屏按钮拉变形）

const _META_BASE_OFFSETS := &"_safe_area_base_offsets"
const _META_MAX_WIDTH := &"_safe_area_max_width"
const _META_BOUND_VIEWPORT := &"_safe_area_bound_viewport"

const DEFAULT_MINIGAME_MAX_W: float = 1040.0
const DEFAULT_HUD_MAX_W: float = 980.0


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
	# 桌面端窗口模式不存在手机刘海/手势条，直接返回 0（避免把窗口屏幕坐标误算为左偏移）
	if not _is_mobile_platform():
		return zero

	var window_size: Vector2i = DisplayServer.window_get_size()
	var screen_size: Vector2i = DisplayServer.screen_get_size()
	var ref_i: Vector2i = window_size if (window_size.x > 0 and window_size.y > 0) else screen_size
	if ref_i.x <= 0 or ref_i.y <= 0:
		return zero

	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	if safe_area.size.x <= 0 or safe_area.size.y <= 0:
		return zero

	var viewport_size: Vector2 = viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return zero

	var ref_size := Vector2(ref_i)
	var px_left: float = maxf(0.0, float(safe_area.position.x))
	var px_top: float = maxf(0.0, float(safe_area.position.y))
	var px_right: float = maxf(0.0, ref_size.x - float(safe_area.end.x))
	var px_bottom: float = maxf(0.0, ref_size.y - float(safe_area.end.y))

	var scale_x: float = viewport_size.x / ref_size.x
	var scale_y: float = viewport_size.y / ref_size.y

	var max_inset_x: float = viewport_size.x * 0.18
	var max_inset_y: float = viewport_size.y * 0.18

	return {
		"top": clampf(px_top * scale_y, 0.0, max_inset_y),
		"bottom": clampf(px_bottom * scale_y, 0.0, max_inset_y),
		"left": clampf(px_left * scale_x, 0.0, max_inset_x),
		"right": clampf(px_right * scale_x, 0.0, max_inset_x),
	}


## 计算在当前视口宽度下，为保证内容不超过 max_width 而需要增加的左右对称居中留白
static func _compute_horizontal_center_pad(viewport: Viewport, left_pad: float, right_pad: float, max_width: float) -> float:
	if viewport == null or max_width <= 0.0:
		return 0.0
	var vp_w: float = viewport.get_visible_rect().size.x
	var usable_w: float = vp_w - left_pad - right_pad
	if usable_w > max_width:
		return (usable_w - max_width) * 0.5
	return 0.0


## 适用于全屏容器（小游戏 RootVBox / 弹窗容器）：同时应用安全区 + 宽屏/折叠屏居中限宽
static func apply_to_control(
	ctrl: Control,
	base_left: float = 20.0,
	base_top: float = 20.0,
	base_right: float = -20.0,
	base_bottom: float = -20.0,
	max_width: float = DEFAULT_MINIGAME_MAX_W
) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return

	ctrl.set_meta(_META_BASE_OFFSETS, [base_left, base_top, base_right, base_bottom])
	ctrl.set_meta(_META_MAX_WIDTH, max_width)
	_apply_full_rect_offsets(ctrl)

	var viewport: Viewport = ctrl.get_viewport()
	if viewport != null and not ctrl.has_meta(_META_BOUND_VIEWPORT):
		ctrl.set_meta(_META_BOUND_VIEWPORT, true)
		viewport.size_changed.connect(func() -> void:
			if is_instance_valid(ctrl):
				_apply_full_rect_offsets(ctrl)
		)


## 适用于主城顶部/底部浮动栏（支持动态多个顶部/底部控件同步响应窗口尺寸与比例变化）
static func apply_to_town_hud(
	top_bar: Control,
	toast_label: Control,
	bottom_bar: Control,
	extra_bottom_controls: Array[Control] = [],
	max_width: float = DEFAULT_HUD_MAX_W,
	extra_top_controls: Array[Control] = []
) -> void:
	var anchor_ctrl: Control = top_bar if top_bar != null else (bottom_bar if bottom_bar != null else toast_label)
	if anchor_ctrl == null or not is_instance_valid(anchor_ctrl):
		return

	_record_base_offsets(top_bar)
	_record_base_offsets(toast_label)
	_record_base_offsets(bottom_bar)
	for ctrl in extra_top_controls:
		_record_base_offsets(ctrl)
	for ctrl in extra_bottom_controls:
		_record_base_offsets(ctrl)

	_apply_town_hud_offsets(top_bar, toast_label, bottom_bar, extra_bottom_controls, max_width, extra_top_controls)

	var viewport: Viewport = anchor_ctrl.get_viewport()
	if viewport != null and not anchor_ctrl.has_meta(_META_BOUND_VIEWPORT):
		anchor_ctrl.set_meta(_META_BOUND_VIEWPORT, true)
		viewport.size_changed.connect(func() -> void:
			_apply_town_hud_offsets(top_bar, toast_label, bottom_bar, extra_bottom_controls, max_width, extra_top_controls)
		)


static func _apply_full_rect_offsets(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var viewport: Viewport = ctrl.get_viewport()
	var insets: Dictionary = get_viewport_insets(viewport)
	var base: Array = ctrl.get_meta(_META_BASE_OFFSETS, [ctrl.offset_left, ctrl.offset_top, ctrl.offset_right, ctrl.offset_bottom])
	var max_w: float = float(ctrl.get_meta(_META_MAX_WIDTH, DEFAULT_MINIGAME_MAX_W))

	var eff_left: float = float(base[0]) + float(insets["left"])
	var eff_right_pad: float = absf(float(base[2])) + float(insets["right"])
	var extra_h: float = _compute_horizontal_center_pad(viewport, eff_left, eff_right_pad, max_w)

	ctrl.offset_left = eff_left + extra_h
	ctrl.offset_top = float(base[1]) + float(insets["top"])
	ctrl.offset_right = -(eff_right_pad + extra_h)
	ctrl.offset_bottom = float(base[3]) - float(insets["bottom"])


static func _apply_town_hud_offsets(
	top_bar: Control,
	toast_label: Control,
	bottom_bar: Control,
	extra_bottom_controls: Array[Control],
	max_width: float,
	extra_top_controls: Array[Control] = []
) -> void:
	var ref_ctrl: Control = top_bar if is_instance_valid(top_bar) else (bottom_bar if is_instance_valid(bottom_bar) else toast_label)
	if ref_ctrl == null or not is_instance_valid(ref_ctrl):
		return
	var viewport: Viewport = ref_ctrl.get_viewport()
	var insets: Dictionary = get_viewport_insets(viewport)
	var top_inset: float = float(insets["top"])
	var bottom_inset: float = float(insets["bottom"])
	var left_inset: float = float(insets["left"])
	var right_inset: float = float(insets["right"])

	var top_list: Array[Control] = []
	if top_bar != null:
		top_list.append(top_bar)
	for c in extra_top_controls:
		if c != null:
			top_list.append(c)

	for ctrl in top_list:
		if not is_instance_valid(ctrl):
			continue
		var base: Array = ctrl.get_meta(_META_BASE_OFFSETS)
		var eff_l: float = float(base[0]) + left_inset
		var eff_r: float = absf(float(base[2])) + right_inset
		var extra_h: float = _compute_horizontal_center_pad(viewport, eff_l, eff_r, max_width)
		ctrl.offset_left = eff_l + extra_h
		ctrl.offset_top = float(base[1]) + top_inset
		ctrl.offset_right = -(eff_r + extra_h)
		ctrl.offset_bottom = float(base[3]) + top_inset

	if toast_label != null and is_instance_valid(toast_label):
		var base: Array = toast_label.get_meta(_META_BASE_OFFSETS)
		var eff_l: float = float(base[0]) + left_inset
		var eff_r: float = absf(float(base[2])) + right_inset
		var extra_h: float = _compute_horizontal_center_pad(viewport, eff_l, eff_r, max_width - 20.0)
		toast_label.offset_left = eff_l + extra_h
		toast_label.offset_top = float(base[1]) + top_inset
		toast_label.offset_right = -(eff_r + extra_h)
		toast_label.offset_bottom = float(base[3]) + top_inset

	var bottom_list: Array[Control] = []
	if bottom_bar != null:
		bottom_list.append(bottom_bar)
	for c in extra_bottom_controls:
		if c != null:
			bottom_list.append(c)

	for ctrl in bottom_list:
		if not is_instance_valid(ctrl):
			continue
		var base: Array = ctrl.get_meta(_META_BASE_OFFSETS)
		var eff_l: float = float(base[0]) + left_inset
		var eff_r: float = absf(float(base[2])) + right_inset
		var extra_h: float = _compute_horizontal_center_pad(viewport, eff_l, eff_r, max_width)
		ctrl.offset_left = eff_l + extra_h
		ctrl.offset_top = float(base[1]) - bottom_inset
		ctrl.offset_right = -(eff_r + extra_h)
		ctrl.offset_bottom = float(base[3]) - bottom_inset


static func _record_base_offsets(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	ctrl.set_meta(_META_BASE_OFFSETS, [ctrl.offset_left, ctrl.offset_top, ctrl.offset_right, ctrl.offset_bottom])


static func _is_mobile_platform() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
