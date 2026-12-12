extends Control

## 离线挂机收益结算弹窗（竖屏 1080×1920 暖绘本风格）
## 保持 setup 兼容，末尾新增可选参数 overflow_fish: int = 0 以区分「实际入库」与「满仓溢出」。

signal closed()

const COLOR_CREAM := StorybookUI.COL_CREAM
const COLOR_INK := StorybookUI.COL_INK
const COLOR_MUTED := StorybookUI.COL_INK_SOFT
const COLOR_BORDER := StorybookUI.COL_WOOD_LIGHT
const COLOR_GOLD := Color("#8F5208")
const COLOR_FISH := Color("#1E6382")

var _elapsed_sec: int = 0
var _coins_earned: int = 0
var _fish_earned: int = 0
var _was_capped: bool = false
var _overflow_fish: int = 0

var _subtitle_label: Label
var _coins_label: Label
var _fish_label: Label
var _overflow_label: Label
var _bonus_note_label: Label
var _portrait_rect: TextureRect
var _built: bool = false
var _closing: bool = false


func setup(
	elapsed_sec: int,
	coins_earned: int,
	fish_earned: int,
	was_capped: bool = false,
	overflow_fish: int = 0
) -> void:
	_elapsed_sec = maxi(0, elapsed_sec)
	_coins_earned = maxi(0, coins_earned)
	_fish_earned = maxi(0, fish_earned)
	_was_capped = was_capped
	_overflow_fish = maxi(0, overflow_fish)
	if _built:
		_apply_values()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_built = true
	_apply_values()
	if DisplayServer.get_name() != "headless":
		modulate.a = 0.0
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(self, "modulate:a", 1.0, 0.16)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closing and StorybookUI.is_topmost_overlay(self):
		_on_claim_pressed()


func _unhandled_input(event: InputEvent) -> void:
	if _closing or not StorybookUI.is_topmost_overlay(self):
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_on_claim_pressed()


func _make_box(bg: Color, border: Color, border_w: int = 2, radius: int = 18, pad_h: float = 20.0, pad_v: float = 16.0) -> StyleBoxFlat:
	return StorybookUI.make_panel_box(bg, border, border_w, radius, pad_h, pad_v, 0)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	var safe_margin := MarginContainer.new()
	safe_margin.name = "SafeMargin"
	safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(safe_margin)
	SafeAreaHelper.apply_to_control(safe_margin, 24.0, 96.0, -24.0, -96.0, 860.0, 820.0)

	var card := PanelContainer.new()
	card.name = "OfflineEarningsCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(COLOR_CREAM, StorybookUI.COL_INK, 4, 28, 26.0, 24.0, 8))
	safe_margin.add_child(card)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vbox.add_theme_constant_override("separation", 18)
	card.add_child(outer_vbox)

	var scroll := ScrollContainer.new()
	scroll.name = "OfflineScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	outer_vbox.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 16)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	scroll.add_child(vbox)

	# 顶部小猫迎接头像
	var avatar_holder := CenterContainer.new()
	vbox.add_child(avatar_holder)

	var avatar_bg := PanelContainer.new()
	avatar_bg.custom_minimum_size = Vector2(140.0, 140.0)
	avatar_bg.add_theme_stylebox_override("panel", _make_box(Color("#F8ECDA"), COLOR_BORDER, 3, 70, 10.0, 10.0))
	avatar_holder.add_child(avatar_bg)

	_portrait_rect = TextureRect.new()
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.custom_minimum_size = Vector2(114.0, 114.0)
	avatar_bg.add_child(_portrait_rect)

	var title_lbl := Label.new()
	title_lbl.text = "欢迎回来，镇长喵！"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.add_theme_color_override("font_color", COLOR_INK)
	title_lbl.add_theme_font_size_override("font_size", 36)
	vbox.add_child(title_lbl)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_color_override("font_color", COLOR_MUTED)
	_subtitle_label.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_subtitle_label)

	# 收益汇总暖色面板
	var reward_box := PanelContainer.new()
	reward_box.add_theme_stylebox_override("panel", _make_box(Color("#F6E9D3"), COLOR_BORDER, 2, 20, 20.0, 18.0))
	vbox.add_child(reward_box)

	var reward_vbox := VBoxContainer.new()
	reward_vbox.add_theme_constant_override("separation", 10)
	reward_box.add_child(reward_vbox)

	_coins_label = Label.new()
	_coins_label.name = "CoinsEarnedLabel"
	_coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coins_label.add_theme_color_override("font_color", COLOR_GOLD)
	_coins_label.add_theme_font_size_override("font_size", 34)
	reward_vbox.add_child(_coins_label)

	_fish_label = Label.new()
	_fish_label.name = "FishEarnedLabel"
	_fish_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fish_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fish_label.add_theme_color_override("font_color", COLOR_FISH)
	_fish_label.add_theme_font_size_override("font_size", 30)
	reward_vbox.add_child(_fish_label)

	_overflow_label = Label.new()
	_overflow_label.name = "OverflowFishLabel"
	_overflow_label.visible = false
	_overflow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overflow_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overflow_label.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)
	_overflow_label.add_theme_font_size_override("font_size", 22)
	reward_vbox.add_child(_overflow_label)

	_bonus_note_label = Label.new()
	_bonus_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bonus_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bonus_note_label.add_theme_color_override("font_color", COLOR_MUTED)
	_bonus_note_label.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_bonus_note_label)

	# 底部固定收下按钮（适配窄屏，高对比度 WCAG AA）
	var claim_btn := Button.new()
	claim_btn.name = "ClaimButton"
	claim_btn.text = "开心收下！"
	claim_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	claim_btn.custom_minimum_size = Vector2(220.0, 86.0)
	claim_btn.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(claim_btn, "coral", 20)
	claim_btn.pressed.connect(_on_claim_pressed)
	outer_vbox.add_child(claim_btn)


func _apply_values() -> void:
	var welcome_id: String = "cat_orange"
	if ResidentManager != null and not ResidentManager.residents.is_empty():
		welcome_id = ResidentManager.residents[0].species_id
	var tex: Texture2D = _resolve_species_texture(welcome_id)
	if tex != null:
		_portrait_rect.texture = tex

	var duration_text: String = _format_duration(_elapsed_sec)
	if _was_capped:
		_subtitle_label.text = "你离开的 %s 里（已按上限 8 小时计算），小猫们努力看店帮你赚了：" % duration_text
	else:
		_subtitle_label.text = "你离开的 %s 里，小猫们努力看店帮你赚了：" % duration_text

	_coins_label.text = "+%d 小鱼干" % _coins_earned
	_coins_label.visible = _coins_earned > 0

	if _overflow_fish > 0:
		_fish_label.visible = true
		if _fish_earned > 0:
			_fish_label.text = "+%d 鲜鱼（实际入库）" % _fish_earned
		else:
			_fish_label.text = "0 鲜鱼入库（仓库已满）"
		_overflow_label.visible = true
		_overflow_label.text = "⚠ 满仓溢出 %d 条鲜鱼未入库（建议消耗鲜鱼或清理库存）" % _overflow_fish
	else:
		_fish_label.text = "+%d 鲜鱼" % _fish_earned
		_fish_label.visible = _fish_earned > 0
		_overflow_label.visible = false

	var eff_pct: int = 10
	if GameManager != null:
		var raw_eff: Variant = GameManager.get("OFFLINE_EFFICIENCY")
		if typeof(raw_eff) == TYPE_FLOAT or typeof(raw_eff) == TYPE_INT:
			eff_pct = int(round(float(raw_eff) * 100.0))

	var staff_count: int = ResidentManager.shop_assignments.size() if ResidentManager != null else 0
	if staff_count > 0:
		_bonus_note_label.text = "离线收益按 %d%% 挂机效率结算 · 当前 %d 只驻守猫咪的天赋加成已生效！" % [eff_pct, staff_count]
	else:
		_bonus_note_label.text = "离线收益按 %d%% 挂机效率结算 · 去「猫咪图鉴」派驻小猫可提高收益哦~" % eff_pct


func _resolve_species_texture(species_id: String) -> Texture2D:
	var tex_path: String = "res://assets/textures/species/%s.png" % species_id
	if ResourceLoader.exists(tex_path):
		return load(tex_path) as Texture2D
	if PackLoader != null:
		var pack_tex: Texture2D = PackLoader.get_texture(species_id)
		if pack_tex != null:
			return pack_tex
	var fallback_path: String = "res://assets/textures/species/cat_orange.png"
	if ResourceLoader.exists(fallback_path):
		return load(fallback_path) as Texture2D
	return null


func _format_duration(sec: int) -> String:
	var total_min: int = maxi(1, int(sec / 60))
	if total_min < 60:
		return "%d 分钟" % total_min
	var hours: int = int(total_min / 60)
	var mins: int = total_min % 60
	if mins == 0:
		return "%d 小时" % hours
	return "%d 小时 %d 分钟" % [hours, mins]


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		accept_event()


func _on_claim_pressed() -> void:
	if _closing:
		return
	_closing = true
	if AudioManager != null:
		AudioManager.play_sfx("coin_earn", -1.0, 0.04)
	closed.emit()
	queue_free()
