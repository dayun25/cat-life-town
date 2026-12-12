extends CanvasLayer

## 兼容旧的 OverlayLayer.add_child() 入口。只允许最上层接收输入。
signal blocked_changed(blocked: bool)

var _stack: Array[Control] = []
var _prepare_hooks: Dictionary = {}


func owns_focus(control: Control) -> bool:
	return _stack.is_empty() or _stack.back().is_ancestor_of(control) or _stack.back() == control


func _ready() -> void:
	child_entered_tree.connect(_on_entered)
	child_exiting_tree.connect(_on_exiting)


func _on_entered(child: Node) -> void:
	if not child is Control:
		return
	if not _stack.is_empty():
		_stack.back().hide()
	_stack.append(child)
	var hook := _prepare.bind(child)
	if child.is_node_ready():
		_prepare(child as Control)
	elif not child.ready.is_connected(hook):
		_prepare_hooks[child] = hook
		child.ready.connect(hook, CONNECT_ONE_SHOT)
	blocked_changed.emit(true)


func _on_exiting(child: Node) -> void:
	if _prepare_hooks.has(child):
		var hook: Callable = _prepare_hooks[child]
		_prepare_hooks.erase(child)
		if hook.is_valid() and child.ready.is_connected(hook):
			child.ready.disconnect(hook)
	if not _stack.has(child):
		return
	_stack.erase(child)
	if _stack.is_empty():
		blocked_changed.emit(false)
	else:
		_stack.back().show()


func _prepare(panel: Control) -> void:
	_prepare_hooks.erase(panel)
	if not panel.is_inside_tree():
		return
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# 较早的弹窗只设置 anchor，挂载到 CanvasLayer 后 offset 可能抵消屏幕宽高。
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for child in panel.get_children():
		if child is ColorRect and child.anchor_right == 1.0 and child.anchor_bottom == 1.0:
			child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for scroll in panel.find_children("*", "ScrollContainer", true, false):
		scroll.follow_focus = true
	var primary := panel.find_child("PrimaryCtaButton", true, false) as Button
	if primary != null and primary.is_visible_in_tree() and not primary.disabled:
		primary.grab_focus()


func close_top() -> bool:
	if _stack.is_empty():
		return false
	var top: Control = _stack.back()
	if top.is_queued_for_deletion():
		return true
	if top.has_method("_on_rename_cancel_pressed") and "_editing_uid" in top and not str(top.get("_editing_uid")).is_empty():
		top.call("_on_rename_cancel_pressed")
	elif top.has_method("request_back"):
		top.call("request_back")
	elif top.has_method("_close_popup"):
		top.call("_close_popup")
	elif top.has_method("_close_panel"):
		if top.get_script() == preload("res://ui/daily_ledger_panel.gd"):
			top.call("_close_panel", false)
		else:
			top.call("_close_panel")
	elif top.has_method("_on_claim_pressed"):
		top.call("_on_claim_pressed")
	else:
		top.queue_free()
	return true


func confirm(title: String, detail: String, action: String, callback: Callable, danger := false) -> Control:
	var root := ColorRect.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.color = Color("#392617", 0.55)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFF8EC"), StorybookUI.COL_INK, 4, 26, 30, 26, 8))
	center.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 24)
	card.add_child(content)
	for line in [title, detail]:
		var label := Label.new()
		label.text = line
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 32 if line == title else 26)
		label.add_theme_color_override("font_color", StorybookUI.COL_INK)
		content.add_child(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	content.add_child(row)
	var cancel := Button.new()
	var accept := Button.new()
	for button: Button in [cancel, accept]:
		button.custom_minimum_size = Vector2(0, 100)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 26)
		StorybookUI.style_cta_button(button, "cream" if button == cancel else ("danger" if danger else "gold"), 18)
		row.add_child(button)
	cancel.text = "取消"
	accept.text = action
	cancel.pressed.connect(root.queue_free)
	accept.pressed.connect(func() -> void:
		if root.is_queued_for_deletion() or _stack.back() != root:
			return
		root.queue_free()
		if callback.is_valid():
			callback.call()
	)
	var size_card := func() -> void:
		card.custom_minimum_size.x = clampf(root.size.x - 100, 360, 820)
	root.resized.connect(size_card)
	add_child(root)
	size_card.call()
	cancel.grab_focus()
	return root
