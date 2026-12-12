class_name SafeAreaHelper
extends RefCounted

## 移动端多分辨率 / 多比例自适应与安全区布局工具
## - 修复桌面端 DisplayServer.get_display_safe_area() 返回显示器工作区坐标导致 UI 右偏的问题
## - 在 Android / iOS 真机上精确换算刘海屏、挖孔屏、圆角与底部手势条安全区
## - 支持 16:9、19.5:9、20:9、21:9 全面屏及折叠屏/平板居中限宽（防止宽屏按钮拉变形）
## - 绑定控件生命周期，节点离开场景树时自动断开 viewport.size_changed，避免已释放对象回调报错与连接泄漏

const _META_BASE_OFFSETS := &"_safe_area_base_offsets"
const _META_MAX_WIDTH := &"_safe_area_max_width"
const _META_MAX_HEIGHT := &"_safe_area_max_height"
const _META_BOUND_VIEWPORT := &"_safe_area_bound_viewport"
const _META_BINDING_REF := &"_safe_area_binding_ref"

const DEFAULT_MINIGAME_MAX_W: float = 1040.0
const DEFAULT_HUD_MAX_W: float = 980.0


class _ControlResizeBinding extends RefCounted:
	var ctrl_ref: WeakRef
	var vp_ref: WeakRef

	func _init(ctrl: Control, vp: Viewport) -> void:
		ctrl_ref = weakref(ctrl)
		vp_ref = weakref(vp)

	func on_viewport_resized() -> void:
		var ctrl: Control = ctrl_ref.get_ref() as Control
		if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
			detach()
			return
		SafeAreaHelper._apply_full_rect_offsets(ctrl)

	func on_ctrl_exiting() -> void:
		detach()

	func detach() -> void:
		var vp: Viewport = vp_ref.get_ref() as Viewport
		if vp != null and is_instance_valid(vp):
			if vp.size_changed.is_connected(on_viewport_resized):
				vp.size_changed.disconnect(on_viewport_resized)
		var ctrl: Control = ctrl_ref.get_ref() as Control
		if ctrl != null and is_instance_valid(ctrl):
			if ctrl.tree_exiting.is_connected(on_ctrl_exiting):
				ctrl.tree_exiting.disconnect(on_ctrl_exiting)
			if ctrl.has_meta(SafeAreaHelper._META_BOUND_VIEWPORT):
				ctrl.remove_meta(SafeAreaHelper._META_BOUND_VIEWPORT)
			if ctrl.has_meta(SafeAreaHelper._META_BINDING_REF):
				ctrl.remove_meta(SafeAreaHelper._META_BINDING_REF)


class _HudResizeBinding extends RefCounted:
	var anchor_ref: WeakRef
	var vp_ref: WeakRef
	var top_bar_ref: WeakRef
	var toast_ref: WeakRef
	var bottom_bar_ref: WeakRef
	var extra_top_refs: Array[WeakRef] = []
	var extra_bottom_refs: Array[WeakRef] = []
	var max_width: float = SafeAreaHelper.DEFAULT_HUD_MAX_W

	func _init(
		anchor_ctrl: Control,
		vp: Viewport,
		top_bar: Control,
		toast_label: Control,
		bottom_bar: Control,
		extra_bottom_controls: Array[Control],
		p_max_width: float,
		extra_top_controls: Array[Control]
	) -> void:
		anchor_ref = weakref(anchor_ctrl)
		vp_ref = weakref(vp)
		top_bar_ref = weakref(top_bar) if top_bar != null else null
		toast_ref = weakref(toast_label) if toast_label != null else null
		bottom_bar_ref = weakref(bottom_bar) if bottom_bar != null else null
		max_width = p_max_width
		for c in extra_top_controls:
			if c != null:
				extra_top_refs.append(weakref(c))
		for c in extra_bottom_controls:
			if c != null:
				extra_bottom_refs.append(weakref(c))

	func on_viewport_resized() -> void:
		var anchor: Control = anchor_ref.get_ref() as Control
		if anchor == null or not is_instance_valid(anchor) or not anchor.is_inside_tree():
			detach()
			return
		var top_bar: Control = top_bar_ref.get_ref() as Control if top_bar_ref != null else null
		var toast_label: Control = toast_ref.get_ref() as Control if toast_ref != null else null
		var bottom_bar: Control = bottom_bar_ref.get_ref() as Control if bottom_bar_ref != null else null
		var extra_top: Array[Control] = []
		for r in extra_top_refs:
			var c: Control = r.get_ref() as Control
			if c != null and is_instance_valid(c):
				extra_top.append(c)
		var extra_bottom: Array[Control] = []
		for r in extra_bottom_refs:
			var c: Control = r.get_ref() as Control
			if c != null and is_instance_valid(c):
				extra_bottom.append(c)
		SafeAreaHelper._apply_town_hud_offsets(top_bar, toast_label, bottom_bar, extra_bottom, max_width, extra_top)

	func on_anchor_exiting() -> void:
		detach()

	func detach() -> void:
		var vp: Viewport = vp_ref.get_ref() as Viewport
		if vp != null and is_instance_valid(vp):
			if vp.size_changed.is_connected(on_viewport_resized):
				vp.size_changed.disconnect(on_viewport_resized)
		var anchor: Control = anchor_ref.get_ref() as Control
		if anchor != null and is_instance_valid(anchor):
			if anchor.tree_exiting.is_connected(on_anchor_exiting):
				anchor.tree_exiting.disconnect(on_anchor_exiting)
			if anchor.has_meta(SafeAreaHelper._META_BOUND_VIEWPORT):
				anchor.remove_meta(SafeAreaHelper._META_BOUND_VIEWPORT)
			if anchor.has_meta(SafeAreaHelper._META_BINDING_REF):
				anchor.remove_meta(SafeAreaHelper._META_BINDING_REF)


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


## 计算在当前视口高度下，为保证居中弹窗不超过 max_height 而需要增加的上下对称留白
static func _compute_vertical_center_pad(viewport: Viewport, top_pad: float, bottom_pad: float, max_height: float) -> float:
	if viewport == null or max_height <= 0.0:
		return 0.0
	var vp_h: float = viewport.get_visible_rect().size.y
	var usable_h: float = vp_h - top_pad - bottom_pad
	if usable_h > max_height:
		return (usable_h - max_height) * 0.5
	return 0.0


## 适用于全屏容器（小游戏 RootVBox / 弹窗容器）：同时应用全屏锚点、安全区与宽屏/超长屏居中限宽/限高
static func apply_to_control(
	ctrl: Control,
	base_left: float = 20.0,
	base_top: float = 20.0,
	base_right: float = -20.0,
	base_bottom: float = -20.0,
	max_width: float = DEFAULT_MINIGAME_MAX_W,
	max_height: float = 0.0
) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return

	# 确保目标控件具备全屏锚点，避免动态节点未重置锚点/偏移时塌陷为 0x0
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0

	ctrl.set_meta(_META_BASE_OFFSETS, [base_left, base_top, base_right, base_bottom])
	ctrl.set_meta(_META_MAX_WIDTH, max_width)
	ctrl.set_meta(_META_MAX_HEIGHT, max_height)
	_apply_full_rect_offsets(ctrl)

	var viewport: Viewport = ctrl.get_viewport()
	if viewport != null and not ctrl.has_meta(_META_BOUND_VIEWPORT):
		var binding := _ControlResizeBinding.new(ctrl, viewport)
		ctrl.set_meta(_META_BOUND_VIEWPORT, true)
		ctrl.set_meta(_META_BINDING_REF, weakref(binding))
		viewport.size_changed.connect(binding.on_viewport_resized)
		ctrl.tree_exiting.connect(binding.on_ctrl_exiting, Object.CONNECT_ONE_SHOT)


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
	if viewport != null:
		# 若重复调用则先清理旧绑定，确保不会堆积重复连接
		if anchor_ctrl.has_meta(_META_BINDING_REF):
			var old_ref: Variant = anchor_ctrl.get_meta(_META_BINDING_REF)
			if old_ref is WeakRef:
				var old_binding: Variant = (old_ref as WeakRef).get_ref()
				if old_binding != null and old_binding.has_method("detach"):
					old_binding.call("detach")

		var binding := _HudResizeBinding.new(
			anchor_ctrl,
			viewport,
			top_bar,
			toast_label,
			bottom_bar,
			extra_bottom_controls,
			max_width,
			extra_top_controls
		)
		anchor_ctrl.set_meta(_META_BOUND_VIEWPORT, true)
		anchor_ctrl.set_meta(_META_BINDING_REF, weakref(binding))
		viewport.size_changed.connect(binding.on_viewport_resized)
		anchor_ctrl.tree_exiting.connect(binding.on_anchor_exiting, Object.CONNECT_ONE_SHOT)


static func _apply_full_rect_offsets(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var viewport: Viewport = ctrl.get_viewport()
	var insets: Dictionary = get_viewport_insets(viewport)
	var base: Array = ctrl.get_meta(_META_BASE_OFFSETS, [ctrl.offset_left, ctrl.offset_top, ctrl.offset_right, ctrl.offset_bottom])
	var max_w: float = float(ctrl.get_meta(_META_MAX_WIDTH, DEFAULT_MINIGAME_MAX_W))
	var max_h: float = float(ctrl.get_meta(_META_MAX_HEIGHT, 0.0))

	var base_l: float = float(base[0])
	var base_t: float = float(base[1])
	var base_r_pad: float = absf(float(base[2]))
	var base_b_pad: float = absf(float(base[3]))

	# 短屏/窄屏窗口自适应收缩基础边距，避免边距挤占内容与关闭按钮空间
	if viewport != null:
		var vp_size: Vector2 = viewport.get_visible_rect().size
		if vp_size.x > 0.0 and vp_size.x < 520.0:
			base_l = minf(base_l, 12.0)
			base_r_pad = minf(base_r_pad, 12.0)
		if vp_size.y > 0.0 and vp_size.y < 1000.0:
			var max_v_pad: float = maxf(16.0, vp_size.y * 0.045)
			base_t = minf(base_t, max_v_pad)
			base_b_pad = minf(base_b_pad, max_v_pad)

	var eff_left: float = base_l + float(insets["left"])
	var eff_right_pad: float = base_r_pad + float(insets["right"])
	var eff_top: float = base_t + float(insets["top"])
	var eff_bottom_pad: float = base_b_pad + float(insets["bottom"])
	var extra_h: float = _compute_horizontal_center_pad(viewport, eff_left, eff_right_pad, max_w)
	var extra_v: float = _compute_vertical_center_pad(viewport, eff_top, eff_bottom_pad, max_h)

	ctrl.offset_left = eff_left + extra_h
	ctrl.offset_top = eff_top + extra_v
	ctrl.offset_right = -(eff_right_pad + extra_h)
	ctrl.offset_bottom = -(eff_bottom_pad + extra_v)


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
		if not is_instance_valid(ctrl) or not ctrl.has_meta(_META_BASE_OFFSETS):
			continue
		var base: Array = ctrl.get_meta(_META_BASE_OFFSETS)
		var eff_l: float = float(base[0]) + left_inset
		var eff_r: float = absf(float(base[2])) + right_inset
		var extra_h: float = _compute_horizontal_center_pad(viewport, eff_l, eff_r, max_width)
		ctrl.offset_left = eff_l + extra_h
		ctrl.offset_top = float(base[1]) + top_inset
		ctrl.offset_right = -(eff_r + extra_h)
		ctrl.offset_bottom = float(base[3]) + top_inset

	if toast_label != null and is_instance_valid(toast_label) and toast_label.has_meta(_META_BASE_OFFSETS):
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
		if not is_instance_valid(ctrl) or not ctrl.has_meta(_META_BASE_OFFSETS):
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
	if not ctrl.has_meta(_META_BASE_OFFSETS):
		ctrl.set_meta(_META_BASE_OFFSETS, [ctrl.offset_left, ctrl.offset_top, ctrl.offset_right, ctrl.offset_bottom])


static func _is_mobile_platform() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
