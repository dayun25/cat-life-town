extends ColorRect

## 竖屏弹窗容器。标题与返回固定，所有操作随内容滚动。
const INK := Color("#4A3525")
const LEAF := Color("#246342")
const PAPER := Color("#FFF8EB")
var _title: String
var _back: Callable
var _content: VBoxContainer
var _safe: MarginContainer
var _scroll: ScrollContainer
var _dismiss: Button


func _init(heading: String, back := Callable()) -> void:
	_title = heading
	_back = back
	color = Color("#392A21", 0.52)
	mouse_filter = Control.MOUSE_FILTER_STOP
	name = "PocketPanel"
	_safe = MarginContainer.new()
	add_child(_safe)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(PAPER, INK, 4, 46, 38, 32, 10))
	_safe.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	card.add_child(box)
	var head := row(box)
	var label := copy(heading, 46, INK, head)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_dismiss = button("返回", request_back, "cream", head)
	_dismiss.size_flags_horizontal = Control.SIZE_SHRINK_END
	_dismiss.custom_minimum_size = Vector2(170, 116)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 22)
	_scroll.add_child(_content)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.minimum_size_changed.connect(_layout)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	if not is_inside_tree():
		return
	var insets := SafeAreaHelper.get_viewport_insets(get_viewport())
	var w := minf(940, size.x - 60.0 - float(insets.left) - float(insets.right))
	var avail := size.y - float(insets.top) - float(insets.bottom)
	var height := minf(avail - 100.0, maxf(530.0, _content.get_combined_minimum_size().y + 254.0))
	var top := float(insets.top) + (avail - height) * 0.5
	var left := (size.x - w + float(insets.left) - float(insets.right)) * 0.5
	_safe.offset_left = left
	_safe.offset_right = left + w - size.x
	_safe.offset_top = top
	_safe.offset_bottom = top + height - size.y


func request_back() -> void:
	if _back.is_valid():
		_back.call()
	else:
		queue_free()


func row(parent: Control = null) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	(parent if parent != null else _content).add_child(h)
	return h


func copy(body: String, px := 33, tint := INK, parent: Control = null) -> Label:
	var label := Label.new()
	label.text = body
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_constant_override("line_spacing", 6)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else _content).add_child(label)
	return label


func picture(tex: Texture2D, height := 208, parent: Control = null) -> TextureRect:
	var img := TextureRect.new()
	img.texture = tex
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.custom_minimum_size = Vector2(height, height)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else _content).add_child(img)
	return img


func button(caption: String, action: Callable, style := "mint", parent: Control = null) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(0, 128)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 37)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	StorybookUI.style_cta_button(b, style, 30)
	b.pressed.connect(action)
	(parent if parent != null else _content).add_child(b)
	return b


func field(value: String, placeholder: String) -> LineEdit:
	var input := LineEdit.new()
	input.text = value
	input.placeholder_text = placeholder
	input.max_length = 10
	input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	input.custom_minimum_size.y = 120
	input.add_theme_font_size_override("font_size", 42)
	input.add_theme_color_override("font_color", INK)
	input.add_theme_stylebox_override("normal", StorybookUI.make_panel_box(Color.WHITE, Color("#CEAD80"), 3, 24))
	_content.add_child(input)
	return input


func add_settings() -> void:
	copy("声音与触感", 36, LEAF)
	for bus: String in ["Master", "BGM", "SFX"]:
		var line := row()
		var label := copy({"Master":"总音量", "BGM":"音乐", "SFX":"音效"}[bus], 34, INK, line)
		label.custom_minimum_size.x = 144
		label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var slider := HSlider.new()
		slider.custom_minimum_size = Vector2(300, 100)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.value = AudioManager.levels[bus] * 100
		slider.step = 5
		slider.add_theme_stylebox_override("slider", StorybookUI.make_panel_box(Color("#E6D4B5"), INK, 0, 12, 0, 10, 0))
		for state in ["grabber_area", "grabber_area_highlight"]:
			slider.add_theme_stylebox_override(state, StorybookUI.make_panel_box(LEAF, INK, 0, 12, 0, 10, 0))
		for state in ["grabber", "grabber_highlight"]:
			slider.add_theme_icon_override(state, StorybookUI.load_icon("res://assets/textures/ui/icon_cat_paw.png", 72))
		line.add_child(slider)
		var pct := copy("%d%%" % int(slider.value), 30, LEAF, line)
		pct.custom_minimum_size.x = 100
		pct.size_flags_horizontal = Control.SIZE_SHRINK_END
		slider.value_changed.connect(func(v: float) -> void:
			AudioManager.set_volume(bus, v * 0.01, false)
			pct.text = "%d%%" % int(v)
		)
		slider.drag_ended.connect(func(_changed: bool) -> void: AudioManager.save_settings())
	tree_exiting.connect(AudioManager.save_settings, CONNECT_ONE_SHOT)
	var audio := row()
	_toggle(audio, "音乐", AudioManager.bgm_enabled, AudioManager.set_bgm_enabled)
	_toggle(audio, "音效", AudioManager.sfx_enabled, AudioManager.set_sfx_enabled)
	_toggle(audio, "震动", AudioManager.vibration_enabled, func(on: bool) -> void:
		AudioManager.vibration_enabled = on
		AudioManager.save_settings()
		AudioManager.vibrate(26)
	)
	copy("当前曲目  ·  " + AudioManager.get_current_bgm_title(), 29)


func _toggle(parent: Control, caption: String, initial: bool, change: Callable) -> void:
	var b := button(caption, func(): pass, "cream", parent)
	b.toggle_mode = true
	b.button_pressed = initial
	b.add_theme_font_size_override("font_size", 32)
	var render := func(on: bool) -> void:
		b.text = caption + (" 开" if on else " 关")
		StorybookUI.style_cta_button(b, "mint" if on else "cream", 26)
	render.call(initial)
	b.toggled.connect(render)
	b.toggled.connect(change)
