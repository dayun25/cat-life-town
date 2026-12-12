extends Control

## 港湾餐车面板（原创常驻玩法 · 暖绘本竖屏弹窗）
## 仅通过 res://core/harbor_cart.gd 的 catalog/snapshot/quote/deliver 获取与提交业务状态。
## 固定节点名：HarborCartPanel、PickA/PickB/PickC、Confirm、Cancel、BackButton。

signal closed()

const HarborCart := preload("res://core/harbor_cart.gd")

const PICK_BUTTON_NAMES: Array[String] = ["PickA", "PickB", "PickC"]

const COL_WARM_CREAM := Color("#FFF8EC")
const COL_CARD_BG := Color("#FFFBF2")
const COL_CARD_SELECTED_BG := Color("#FFF1D6")
const COL_CARD_SERVED_BG := Color("#F2EFE6")
const COL_STAMP_BG := Color("#F9EBD0")
const COL_STAMP_EMPTY_BG := Color("#F3E7CF")
const COL_STAMP_FILLED_BG := Color("#F4B350")
const COL_STAMP_BONUS_BG := Color("#E87A48")
const COL_OK_GREEN := Color("#246342")
const COL_WARN_RED := Color("#B63A24")
const COL_SUBTLE_BORDER := Color("#C9A57C")
const COL_SELECTED_BORDER := Color("#C75A2A")

const CUSTOMER_PROFILES: Array[Dictionary] = [
	{
		"name": "船长阿橘",
		"tag": "爽朗渔夫",
		"portrait": "res://assets/textures/species/cat_orange.png",
		"dish_icon": "res://assets/textures/food/fish_grilled_gold.png",
		"accent": Color("#C95E26"),
		"tint_bg": Color("#FFF5E6"),
		"anim_style": "bouncy",
		"lines": {
			"idle": "刚靠岸就闻见烤鱼香，来份趁热吃！",
			"selected": "就要这份！炭火焦香配海风最绝啦！",
			"shortage": "食材差一点呀，我去码头吹风等你~",
			"served": "外酥里嫩太满足！明天靠岸再来找你！",
			"full": "今天收摊啦，明天赶早来排队！",
			"celebrate": "哇哦真香！阿橘满血复活啦！",
		},
	},
	{
		"name": "烘焙师绵绵",
		"tag": "温柔食客",
		"portrait": "res://assets/textures/species/cat_ragdoll.png",
		"dish_icon": "res://assets/textures/food/food_pumpkin.png",
		"accent": Color("#9E5E24"),
		"tint_bg": Color("#FFF7EC"),
		"anim_style": "gentle",
		"lines": {
			"idle": "吹着海风，好想捧一碗暖乎乎的南瓜盅呀。",
			"selected": "细火慢炖最暖心，我慢慢等就好~",
			"shortage": "还差一点食材呢，不急，我闻闻花香。",
			"served": "入口绵密甘甜，心里都暖起来了~",
			"full": "今日餐车满载而归，明天再来赴约呀。",
			"celebrate": "好温暖的味道，谢谢你的手艺~",
		},
	},
	{
		"name": "速递员小黑",
		"tag": "元气邮差",
		"portrait": "res://assets/textures/species/cat_tuxedo.png",
		"dish_icon": "res://assets/textures/ui/icon_bell_serve.png",
		"accent": Color("#266348"),
		"tint_bg": Color("#F3FAF5"),
		"anim_style": "brisk",
		"lines": {
			"idle": "刚送完灯塔信件，来碗蛋黄饭充充电！",
			"selected": "打包快手蛋黄饭，吃完马上再出发！",
			"shortage": "原料还没齐？我先绕港口跑一圈再来！",
			"served": "能量满格！明日信件送完再来打卡！",
			"full": "今日额度满啦，明天准点来报到！",
			"celebrate": "拌开蛋黄太香了！准点出发咯！",
		},
	},
]

var _cart: RefCounted
var _catalog: Array = []

var _selected_order_id: String = ""
var _selected_day: int = 0
var _selected_slot: int = 0
var _last_day: int = 0
var _last_slot: int = 0
var _last_write_blocked: bool = false

var _app_paused: bool = false
var _focus_lost: bool = false
var _was_ui_suspended: bool = false
var _pending_refresh: bool = false
var _deliver_busy: bool = false
var _closing: bool = false
var _ui_built: bool = false
var _backdrop_pressed: bool = false

var _last_error: String = ""
var _notice_text: String = ""
var _feedback_timer: float = 0.0
var _feedback_text: String = ""
var _feedback_is_bonus: bool = false
var _celebrate_order_id: String = ""
var _stamp_pop_index: int = -1
var _stamp_pop_timer: float = 0.0
var _anim_t: float = 0.0
var _compact_layout: bool = false

var _backdrop: ColorRect
var _safe_margin: MarginContainer
var _card_frame: PanelContainer
var _title_label: Label
var _quota_label: Label
var _back_btn: Button
var _stamp_box: PanelContainer
var _stamp_row: HBoxContainer
var _stamp_goal_label: Label
var _stamp_slots: Array[Dictionary] = []
var _stamp_goal_built: int = 0
var _scroll: ScrollContainer
var _orders_vbox: VBoxContainer
var _order_cards: Array[Dictionary] = []

var _footer_panel: PanelContainer
var _summary_label: Label
var _status_label: Label
var _cancel_btn: Button
var _confirm_btn: Button

var _coin_icon: Texture2D
var _fame_icon: Texture2D
var _paw_icon: Texture2D


func _init() -> void:
	name = "HarborCartPanel"


func _ready() -> void:
	name = "HarborCartPanel"
	if not _ui_built:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP

		_cart = HarborCart.new()
		_catalog = _cart.catalog()
		var snap: Dictionary = _cart.snapshot()
		_last_day = int(snap.get("day", TimeWeatherManager.day_number))
		_last_slot = int(snap.get("slot", SaveManager.slot))

		_coin_icon = StorybookUI.load_icon("res://assets/textures/ui/icon_coin_fish.png", 34)
		_fame_icon = StorybookUI.load_icon("res://assets/textures/ui/icon_fame_star.png", 34)
		_paw_icon = StorybookUI.load_icon("res://assets/textures/ui/icon_cat_paw.png", 44)

		_build_ui()
		_ui_built = true
		_activate_in_tree(true)

		if DisplayServer.get_name() != "headless":
			modulate.a = 0.0
			var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			tw.tween_property(self, "modulate:a", 1.0, 0.14)
	else:
		# 同一实例经 request_ready() 再次进入 _ready() 时，不重复构建 UI，仅同步最新状态。
		_refresh_view()


func _enter_tree() -> void:
	if not _ui_built:
		return
	# 同一面板节点被重新挂载：不重复构建节点，清除旧选择与旧按压，重新接通信号并同步最新日号/槽号/库存。
	_activate_in_tree(false)


func _activate_in_tree(initial: bool) -> void:
	_closing = false
	_backdrop_pressed = false
	_app_paused = false
	_focus_lost = false
	_was_ui_suspended = false
	_pending_refresh = false
	_clear_selection(false)
	_feedback_timer = 0.0
	_feedback_text = ""
	_feedback_is_bonus = false
	_celebrate_order_id = ""
	_notice_text = ""
	_cancel_panel_presses()

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not initial:
		show()
		if _safe_margin != null:
			SafeAreaHelper.apply_to_control(_safe_margin, 18.0, 36.0, -18.0, -36.0, 940.0)
	if _cart != null:
		var snap: Dictionary = _cart.snapshot()
		_last_day = int(snap.get("day", TimeWeatherManager.day_number))
		_last_slot = int(snap.get("slot", SaveManager.slot))
	_last_write_blocked = SaveManager.write_blocked if SaveManager != null else false

	_connect_signals()
	_update_responsive_metrics()
	_refresh_view()
	if not initial:
		call_deferred("_refresh_view")


func _exit_tree() -> void:
	_backdrop_pressed = false
	_cancel_panel_presses()
	_clear_selection(false)
	_feedback_timer = 0.0
	_feedback_text = ""
	_feedback_is_bonus = false
	_celebrate_order_id = ""
	_notice_text = ""
	if _confirm_btn != null and is_instance_valid(_confirm_btn):
		_confirm_btn.disabled = true
	if _cancel_btn != null and is_instance_valid(_cancel_btn):
		_cancel_btn.disabled = true
	_disconnect_signals()


func _is_active_in_tree() -> bool:
	return not _closing and not is_queued_for_deletion() and is_inside_tree() and get_tree() != null


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			_on_suspend_entered()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focus_lost = true
			_on_suspend_entered()
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
			_on_suspend_maybe_cleared()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focus_lost = false
			_on_suspend_maybe_cleared()


func _process(delta: float) -> void:
	if not _is_active_in_tree():
		return
	if _is_suspended():
		_was_ui_suspended = true
		return
	if _was_ui_suspended or _pending_refresh:
		_was_ui_suspended = false
		_pending_refresh = false
		_refresh_view()

	# 轻量检测跨日、切档或存档写保护变化（避免漏掉非信号路径导致的状态变化）
	var cur_day: int = TimeWeatherManager.day_number if TimeWeatherManager != null else _last_day
	var cur_slot: int = SaveManager.slot if SaveManager != null else _last_slot
	if cur_day != _last_day or cur_slot != _last_slot:
		_handle_context_changed(cur_day, cur_slot)
	var cur_blocked: bool = SaveManager.write_blocked if SaveManager != null else false
	if cur_blocked != _last_write_blocked:
		_last_write_blocked = cur_blocked
		if not cur_blocked:
			_last_error = ""
		_refresh_view()

	_anim_t += delta
	if _feedback_timer > 0.0:
		_feedback_timer = maxf(0.0, _feedback_timer - delta)
		if _feedback_timer <= 0.0:
			_feedback_text = ""
			_feedback_is_bonus = false
			_celebrate_order_id = ""
			_refresh_view()

	if _stamp_pop_timer > 0.0:
		_stamp_pop_timer = maxf(0.0, _stamp_pop_timer - delta)
		if _stamp_pop_timer <= 0.0:
			_stamp_pop_index = -1

	_update_character_animations()
	_update_stamp_animations()


func request_back() -> void:
	if _closing:
		return
	_closing = true
	_backdrop_pressed = false
	_cancel_panel_presses()
	_clear_selection(false)
	if _confirm_btn != null and is_instance_valid(_confirm_btn):
		_confirm_btn.disabled = true
	if _cancel_btn != null and is_instance_valid(_cancel_btn):
		_cancel_btn.disabled = true
	closed.emit()
	queue_free()


func _is_suspended() -> bool:
	if _app_paused or _focus_lost:
		return true
	if not is_inside_tree():
		return true
	var tree := get_tree()
	if tree == null or tree.paused:
		return true
	if AudioManager != null and AudioManager.has_method("is_suspended") and bool(AudioManager.call("is_suspended")):
		return true
	if TimeWeatherManager != null and TimeWeatherManager.paused:
		return true
	return false


func _on_suspend_entered() -> void:
	_backdrop_pressed = false
	_was_ui_suspended = true
	_cancel_panel_presses()
	if _is_active_in_tree() and _confirm_btn != null:
		_refresh_view()


func _on_suspend_maybe_cleared() -> void:
	if _app_paused or _focus_lost:
		return
	_pending_refresh = true
	if not _is_active_in_tree():
		return
	if not _is_suspended():
		_sync_after_resume()
	call_deferred("_sync_after_resume")


func _sync_after_resume() -> void:
	if not _is_active_in_tree():
		return
	if _is_suspended():
		_was_ui_suspended = true
		_pending_refresh = true
		return
	_was_ui_suspended = false
	_pending_refresh = false
	_refresh_view()


func _cancel_panel_presses() -> void:
	for node in find_children("*", "BaseButton", true, false):
		if node is BaseButton:
			(node as BaseButton).notification(Control.NOTIFICATION_SCROLL_BEGIN)


func _connect_signals() -> void:
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	if InventoryManager != null and not InventoryManager.inventory_changed.is_connected(_on_external_state_changed):
		InventoryManager.inventory_changed.connect(_on_external_state_changed)
	if EconomyManager != null and not EconomyManager.resources_changed.is_connected(_on_resources_changed):
		EconomyManager.resources_changed.connect(_on_resources_changed)
	if TimeWeatherManager != null:
		if not TimeWeatherManager.day_ended.is_connected(_on_day_ended):
			TimeWeatherManager.day_ended.connect(_on_day_ended)
		if not TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
			TimeWeatherManager.phase_changed.connect(_on_phase_changed)


func _disconnect_signals() -> void:
	if resized.is_connected(_on_resized):
		resized.disconnect(_on_resized)
	if InventoryManager != null and InventoryManager.inventory_changed.is_connected(_on_external_state_changed):
		InventoryManager.inventory_changed.disconnect(_on_external_state_changed)
	if EconomyManager != null and EconomyManager.resources_changed.is_connected(_on_resources_changed):
		EconomyManager.resources_changed.disconnect(_on_resources_changed)
	if TimeWeatherManager != null:
		if TimeWeatherManager.day_ended.is_connected(_on_day_ended):
			TimeWeatherManager.day_ended.disconnect(_on_day_ended)
		if TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
			TimeWeatherManager.phase_changed.disconnect(_on_phase_changed)


func _on_resized() -> void:
	if not _is_active_in_tree():
		return
	_update_responsive_metrics()


func _on_resources_changed(_coins: int, _fish: int, _fame: int) -> void:
	_on_external_state_changed()


func _on_day_ended(_summary: Dictionary) -> void:
	if not _is_active_in_tree():
		return
	var cur_day: int = TimeWeatherManager.day_number if TimeWeatherManager != null else _last_day
	var cur_slot: int = SaveManager.slot if SaveManager != null else _last_slot
	_handle_context_changed(cur_day, cur_slot)


func _on_phase_changed(_phase: String, _name: String, _tint: Color) -> void:
	if not _is_active_in_tree():
		return
	var cur_day: int = TimeWeatherManager.day_number if TimeWeatherManager != null else _last_day
	var cur_slot: int = SaveManager.slot if SaveManager != null else _last_slot
	if cur_day != _last_day or cur_slot != _last_slot:
		_handle_context_changed(cur_day, cur_slot)


func _on_external_state_changed() -> void:
	if not _is_active_in_tree():
		return
	if _deliver_busy:
		_pending_refresh = true
		return
	if _is_suspended():
		# 暂停期间（例如主城恢复时先收到离线鱼入库信号）仅记脏，等所有暂停原因解除后再一次性刷新。
		_was_ui_suspended = true
		_pending_refresh = true
		return
	_refresh_view()


func _handle_context_changed(new_day: int, new_slot: int) -> void:
	var had_selection := not _selected_order_id.is_empty()
	var day_changed := new_day != _last_day
	var slot_changed := new_slot != _last_slot
	_last_day = new_day
	_last_slot = new_slot
	_clear_selection(false)
	_feedback_timer = 0.0
	_feedback_text = ""
	_feedback_is_bonus = false
	_celebrate_order_id = ""
	_last_error = ""
	if slot_changed:
		_notice_text = "已切换到 %d 号小镇，餐车记录已更新。" % new_slot
	elif day_changed and had_selection:
		_notice_text = "迎来第 %d 天，已清除昨日未确认的选择。" % new_day
	elif day_changed:
		_notice_text = "迎来第 %d 天，港湾餐车今日可重新交餐啦！" % new_day
	if not _is_suspended():
		_refresh_view()
	else:
		_pending_refresh = true


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color("#39281D", 0.56)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_input)
	add_child(_backdrop)

	_safe_margin = MarginContainer.new()
	_safe_margin.name = "SafeMargin"
	_safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_safe_margin)
	SafeAreaHelper.apply_to_control(_safe_margin, 18.0, 36.0, -18.0, -36.0, 940.0)

	_card_frame = PanelContainer.new()
	_card_frame.name = "CartFrame"
	_card_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_frame.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(COL_WARM_CREAM, StorybookUI.COL_INK, 4, 30, 20.0, 18.0, 8)
	)
	_safe_margin.add_child(_card_frame)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 12)
	_card_frame.add_child(root_vbox)

	# 顶部标题与返回
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	_title_label = Label.new()
	_title_label.text = "港湾餐车"
	_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_title_label.add_theme_font_size_override("font_size", 36)
	title_col.add_child(_title_label)

	_quota_label = Label.new()
	_quota_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quota_label.add_theme_color_override("font_color", COL_OK_GREEN)
	_quota_label.add_theme_font_size_override("font_size", 22)
	title_col.add_child(_quota_label)

	_back_btn = Button.new()
	_back_btn.name = "BackButton"
	_back_btn.text = "返回"
	_back_btn.custom_minimum_size = Vector2(126, 78)
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_btn.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(_back_btn, "cream", 22)
	_back_btn.pressed.connect(request_back)
	header.add_child(_back_btn)

	# 六枚集章卡区域
	_stamp_box = PanelContainer.new()
	_stamp_box.name = "StampCard"
	_stamp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stamp_box.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(COL_STAMP_BG, COL_SUBTLE_BORDER, 2, 20, 14.0, 10.0, 2)
	)
	root_vbox.add_child(_stamp_box)

	var stamp_vbox := VBoxContainer.new()
	stamp_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stamp_vbox.add_theme_constant_override("separation", 8)
	_stamp_box.add_child(stamp_vbox)

	_stamp_row = HBoxContainer.new()
	_stamp_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stamp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_stamp_row.add_theme_constant_override("separation", 10)
	stamp_vbox.add_child(_stamp_row)

	_stamp_goal_label = Label.new()
	_stamp_goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stamp_goal_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_stamp_goal_label.add_theme_font_size_override("font_size", 21)
	stamp_vbox.add_child(_stamp_goal_label)

	# 中部可滚动订单区
	_scroll = ScrollContainer.new()
	_scroll.name = "OrdersScroll"
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_scroll)

	_orders_vbox = VBoxContainer.new()
	_orders_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orders_vbox.add_theme_constant_override("separation", 12)
	_scroll.add_child(_orders_vbox)

	_build_order_cards()

	# 底部固定确认与反馈栏
	_footer_panel = PanelContainer.new()
	_footer_panel.name = "ConfirmBar"
	_footer_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF3DC"), StorybookUI.COL_INK, 3, 22, 16.0, 12.0, 4)
	)
	root_vbox.add_child(_footer_panel)

	var footer_vbox := VBoxContainer.new()
	footer_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_vbox.add_theme_constant_override("separation", 8)
	_footer_panel.add_child(footer_vbox)

	_summary_label = Label.new()
	_summary_label.name = "SummaryLabel"
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_summary_label.add_theme_font_size_override("font_size", 24)
	footer_vbox.add_child(_summary_label)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_status_label.add_theme_font_size_override("font_size", 21)
	footer_vbox.add_child(_status_label)

	var action_row := HBoxContainer.new()
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_row.add_theme_constant_override("separation", 14)
	footer_vbox.add_child(action_row)

	_cancel_btn = Button.new()
	_cancel_btn.name = "Cancel"
	_cancel_btn.text = "取消"
	_cancel_btn.custom_minimum_size = Vector2(0, 76)
	_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_btn.size_flags_stretch_ratio = 0.85
	_cancel_btn.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(_cancel_btn, "cream", 22)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	action_row.add_child(_cancel_btn)

	_confirm_btn = Button.new()
	_confirm_btn.name = "Confirm"
	_confirm_btn.text = "确认交付"
	_confirm_btn.custom_minimum_size = Vector2(0, 76)
	_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_btn.size_flags_stretch_ratio = 1.45
	_confirm_btn.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(_confirm_btn, "mint", 22)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	action_row.add_child(_confirm_btn)


func _ensure_stamp_slots(goal: int) -> void:
	var target_goal := maxi(1, goal)
	if _stamp_goal_built == target_goal and _stamp_slots.size() == target_goal:
		return
	for child in _stamp_row.get_children():
		child.queue_free()
	_stamp_slots.clear()
	_stamp_goal_built = target_goal

	for i in range(target_goal):
		var slot_box := PanelContainer.new()
		slot_box.name = "StampSlot%d" % (i + 1)
		slot_box.custom_minimum_size = Vector2(72, 72)
		slot_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stamp_row.add_child(slot_box)

		var center := CenterContainer.new()
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_box.add_child(center)

		var icon := TextureRect.new()
		icon.texture = _paw_icon
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(40, 40)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(icon)

		var num := Label.new()
		num.text = str(i + 1)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.add_theme_font_size_override("font_size", 22)
		num.add_theme_color_override("font_color", Color("#A48A6D"))
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(num)

		_stamp_slots.append({
			"box": slot_box,
			"icon": icon,
			"num": num,
		})


func _build_order_cards() -> void:
	_order_cards.clear()
	for i in range(_catalog.size()):
		var order: Dictionary = _catalog[i] as Dictionary
		var order_id: String = str(order.get("id", ""))
		var profile: Dictionary = CUSTOMER_PROFILES[i % CUSTOMER_PROFILES.size()]

		var card := PanelContainer.new()
		card.name = "OrderCard_%s" % order_id
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(profile["tint_bg"] as Color, COL_SUBTLE_BORDER, 3, 24, 14.0, 12.0, 3)
		)
		_orders_vbox.add_child(card)

		var hbox := HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_theme_constant_override("separation", 14)
		card.add_child(hbox)

		# 左侧：角色立绘舞台 + 性格名牌
		var left_col := VBoxContainer.new()
		left_col.alignment = BoxContainer.ALIGNMENT_CENTER
		left_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		left_col.add_theme_constant_override("separation", 4)
		hbox.add_child(left_col)

		var stage := Control.new()
		stage.name = "AvatarStage_%s" % order_id
		stage.custom_minimum_size = Vector2(96, 96)
		stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left_col.add_child(stage)

		var avatar := TextureRect.new()
		avatar.name = "Avatar_%s" % order_id
		avatar.texture = _load_texture(str(profile["portrait"]))
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(avatar)

		var guest_name := Label.new()
		guest_name.text = str(profile["name"])
		guest_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		guest_name.add_theme_font_size_override("font_size", 20)
		guest_name.add_theme_color_override("font_color", profile["accent"] as Color)
		left_col.add_child(guest_name)

		var guest_tag := Label.new()
		guest_tag.text = str(profile["tag"])
		guest_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		guest_tag.add_theme_font_size_override("font_size", 17)
		guest_tag.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		left_col.add_child(guest_tag)

		# 右侧：餐品标题、对白、库存/需要与选单按钮
		var right_col := VBoxContainer.new()
		right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right_col.add_theme_constant_override("separation", 6)
		hbox.add_child(right_col)

		var top_row := HBoxContainer.new()
		top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_row.add_theme_constant_override("separation", 8)
		right_col.add_child(top_row)

		var dish_icon := TextureRect.new()
		dish_icon.texture = _load_texture(str(profile["dish_icon"]))
		dish_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		dish_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		dish_icon.custom_minimum_size = Vector2(36, 36)
		dish_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dish_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(dish_icon)

		var dish_title := Label.new()
		dish_title.text = str(order.get("title", order_id))
		dish_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dish_title.add_theme_font_size_override("font_size", 28)
		dish_title.add_theme_color_override("font_color", StorybookUI.COL_INK)
		top_row.add_child(dish_title)

		var reward_lbl := Label.new()
		reward_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		reward_lbl.add_theme_font_size_override("font_size", 21)
		reward_lbl.add_theme_color_override("font_color", COL_OK_GREEN)
		top_row.add_child(reward_lbl)

		var dialogue_box := PanelContainer.new()
		dialogue_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dialogue_box.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFFFFF", 0.78), Color("#E3CFAF"), 2, 14, 10.0, 6.0, 0)
		)
		right_col.add_child(dialogue_box)

		var dialogue_lbl := Label.new()
		dialogue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dialogue_lbl.add_theme_font_size_override("font_size", 20)
		dialogue_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		dialogue_box.add_child(dialogue_lbl)

		var cost_lbl := Label.new()
		cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cost_lbl.add_theme_font_size_override("font_size", 21)
		cost_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
		right_col.add_child(cost_lbl)

		var bottom_row := HBoxContainer.new()
		bottom_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bottom_row.add_theme_constant_override("separation", 10)
		right_col.add_child(bottom_row)

		var hint_lbl := Label.new()
		hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_lbl.add_theme_font_size_override("font_size", 19)
		hint_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		bottom_row.add_child(hint_lbl)

		var pick_btn := Button.new()
		pick_btn.name = PICK_BUTTON_NAMES[i] if i < PICK_BUTTON_NAMES.size() else "Pick%d" % i
		pick_btn.text = "选择此单"
		pick_btn.custom_minimum_size = Vector2(168, 66)
		pick_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pick_btn.add_theme_font_size_override("font_size", 24)
		StorybookUI.style_cta_button(pick_btn, "gold", 18)
		pick_btn.pressed.connect(_on_pick_pressed.bind(order_id))
		bottom_row.add_child(pick_btn)

		_order_cards.append({
			"index": i,
			"order_id": order_id,
			"order": order,
			"profile": profile,
			"card": card,
			"stage": stage,
			"avatar": avatar,
			"dish_icon": dish_icon,
			"dish_title": dish_title,
			"reward_lbl": reward_lbl,
			"dialogue_lbl": dialogue_lbl,
			"cost_lbl": cost_lbl,
			"hint_lbl": hint_lbl,
			"pick_btn": pick_btn,
			"guest_name": guest_name,
			"guest_tag": guest_tag,
			"state": "idle",
		})


func _update_responsive_metrics() -> void:
	if not is_inside_tree() or _title_label == null:
		return
	var vp_w: float = get_viewport_rect().size.x
	if vp_w <= 0.0:
		vp_w = size.x
	var compact := vp_w > 0.0 and vp_w < 820.0
	_compact_layout = compact

	_title_label.add_theme_font_size_override("font_size", 32 if compact else 38)
	_quota_label.add_theme_font_size_override("font_size", 20 if compact else 23)
	_back_btn.custom_minimum_size = Vector2(112 if compact else 136, 70 if compact else 82)
	_back_btn.add_theme_font_size_override("font_size", 24 if compact else 28)
	_stamp_goal_label.add_theme_font_size_override("font_size", 19 if compact else 22)
	_summary_label.add_theme_font_size_override("font_size", 22 if compact else 26)
	_status_label.add_theme_font_size_override("font_size", 19 if compact else 22)
	_cancel_btn.custom_minimum_size = Vector2(0, 68 if compact else 78)
	_confirm_btn.custom_minimum_size = Vector2(0, 68 if compact else 78)
	_cancel_btn.add_theme_font_size_override("font_size", 24 if compact else 28)
	_confirm_btn.add_theme_font_size_override("font_size", 24 if compact else 28)

	var stamp_px := 62 if compact else 76
	var icon_px := 34 if compact else 44
	for slot in _stamp_slots:
		var box: PanelContainer = slot["box"] as PanelContainer
		var ic: TextureRect = slot["icon"] as TextureRect
		box.custom_minimum_size = Vector2(stamp_px, stamp_px)
		ic.custom_minimum_size = Vector2(icon_px, icon_px)

	var avatar_px := 82 if compact else 102
	for entry in _order_cards:
		var stage: Control = entry["stage"] as Control
		stage.custom_minimum_size = Vector2(avatar_px, avatar_px)
		(entry["dish_title"] as Label).add_theme_font_size_override("font_size", 25 if compact else 29)
		(entry["reward_lbl"] as Label).add_theme_font_size_override("font_size", 19 if compact else 22)
		(entry["dialogue_lbl"] as Label).add_theme_font_size_override("font_size", 19 if compact else 21)
		(entry["cost_lbl"] as Label).add_theme_font_size_override("font_size", 19 if compact else 22)
		(entry["hint_lbl"] as Label).add_theme_font_size_override("font_size", 18 if compact else 20)
		var pick_btn: Button = entry["pick_btn"] as Button
		pick_btn.custom_minimum_size = Vector2(146 if compact else 176, 62 if compact else 70)
		pick_btn.add_theme_font_size_override("font_size", 22 if compact else 25)


func _refresh_view() -> void:
	if not _is_active_in_tree() or _cart == null:
		return
	var snap: Dictionary = _cart.snapshot()
	var day: int = int(snap.get("day", TimeWeatherManager.day_number))
	var slot: int = int(snap.get("slot", SaveManager.slot))
	if day != _last_day or slot != _last_slot:
		_handle_context_changed(day, slot)
		return

	var served: Array = snap.get("served", []) as Array
	var stamps: int = int(snap.get("stamps", 0))
	var stamp_goal: int = maxi(1, int(snap.get("stamp_goal", 6)))
	var suspended: bool = _is_suspended()
	if suspended:
		_was_ui_suspended = true

	var served_count: int = served.size()
	var daily_limit := 2
	if served_count >= daily_limit:
		_quota_label.text = "第 %d 天 · 今日已交 %d / %d 单（今日已满，明日再来）" % [day, served_count, daily_limit]
		_quota_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	else:
		_quota_label.text = "第 %d 天 · 今日已交 %d / %d 单（每种限 1 单）" % [day, served_count, daily_limit]
		_quota_label.add_theme_color_override("font_color", COL_OK_GREEN)

	_ensure_stamp_slots(stamp_goal)
	_refresh_stamps(stamps, stamp_goal)
	_refresh_order_cards(day, slot, served, stamps, stamp_goal, suspended)
	_refresh_footer(day, slot, served, stamps, stamp_goal, suspended)


func _refresh_stamps(stamps: int, stamp_goal: int) -> void:
	var celebrating_full: bool = _feedback_is_bonus and _feedback_timer > 0.0
	for i in range(_stamp_slots.size()):
		var entry: Dictionary = _stamp_slots[i]
		var box: PanelContainer = entry["box"] as PanelContainer
		var icon: TextureRect = entry["icon"] as TextureRect
		var num: Label = entry["num"] as Label
		var filled: bool = celebrating_full or i < stamps
		icon.visible = filled
		num.visible = not filled
		var bg: Color = COL_STAMP_BONUS_BG if celebrating_full else (COL_STAMP_FILLED_BG if filled else COL_STAMP_EMPTY_BG)
		var border: Color = StorybookUI.COL_INK if filled else COL_SUBTLE_BORDER
		box.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(bg, border, 3 if filled else 2, 36, 4.0, 4.0, 2 if filled else 0))

	if celebrating_full:
		_stamp_goal_label.text = "★ 满 %d 章大礼已触发！本轮集章自动归零，继续加油~" % stamp_goal
		_stamp_goal_label.add_theme_color_override("font_color", COL_SELECTED_BORDER)
	else:
		var remain := maxi(1, stamp_goal - stamps)
		if remain == 1:
			_stamp_goal_label.text = "集章 %d / %d · 下一单即满 %d 章！额外 +100 小鱼干 · +6 繁荣度（跨日保留）" % [stamps, stamp_goal, stamp_goal]
			_stamp_goal_label.add_theme_color_override("font_color", COL_SELECTED_BORDER)
		else:
			_stamp_goal_label.text = "集章 %d / %d · 再盖 %d 枚触发满章礼（+100 小鱼干 · +6 繁荣度，跨日保留）" % [stamps, stamp_goal, remain]
			_stamp_goal_label.add_theme_color_override("font_color", StorybookUI.COL_INK)


func _refresh_order_cards(day: int, slot: int, served: Array, stamps: int, stamp_goal: int, suspended: bool) -> void:
	var limit_reached: bool = served.size() >= 2
	for entry in _order_cards:
		var order_id: String = str(entry["order_id"])
		var order: Dictionary = entry["order"] as Dictionary
		var profile: Dictionary = entry["profile"] as Dictionary
		var lines: Dictionary = profile["lines"] as Dictionary
		var card: PanelContainer = entry["card"] as PanelContainer
		var reward_lbl: Label = entry["reward_lbl"] as Label
		var dialogue_lbl: Label = entry["dialogue_lbl"] as Label
		var cost_lbl: Label = entry["cost_lbl"] as Label
		var hint_lbl: Label = entry["hint_lbl"] as Label
		var pick_btn: Button = entry["pick_btn"] as Button

		var is_served: bool = served.has(order_id)
		var is_selected: bool = _selected_order_id == order_id
		var is_celebrating: bool = _celebrate_order_id == order_id and _feedback_timer > 0.0

		var base_coins: int = int(order.get("coins", 0))
		var base_fame: int = int(order.get("fame", 0))

		# 库存 / 需要明细
		var costs: Dictionary = order.get("costs", {}) as Dictionary
		var cost_parts: PackedStringArray = []
		var missing_parts: PackedStringArray = []
		for item_id_var in costs.keys():
			var item_id: String = str(item_id_var)
			var need: int = int(costs[item_id_var])
			var have: int = InventoryManager.get_count(item_id) if InventoryManager != null else 0
			var item_name: String = InventoryManager.get_item_display_name(item_id) if InventoryManager != null else item_id
			if have >= need:
				cost_parts.append("%s %d/%d ✓" % [item_name, have, need])
			else:
				var lack := need - have
				cost_parts.append("%s %d/%d（缺%d）" % [item_name, have, need, lack])
				missing_parts.append("%s缺%d" % [item_name, lack])
		cost_lbl.text = "原料：" + " · ".join(cost_parts)
		cost_lbl.add_theme_color_override("font_color", COL_WARN_RED if not missing_parts.is_empty() and not is_served else StorybookUI.COL_INK)

		var q: Dictionary = {} if suspended else _cart.quote(order_id, day, slot)
		var q_ok: bool = bool(q.get("ok", false))
		var q_reason: String = str(q.get("reason", ""))
		if q_reason == "正在结算，请稍候":
			_pending_refresh = true
		var q_bonus: bool = bool(q.get("bonus", false))
		var next_is_bonus: bool = q_bonus if q_ok else ((stamps + 1 == stamp_goal) and not is_served and not limit_reached)
		var show_coins: int = int(q.get("coins", base_coins)) if q_ok else base_coins
		var show_fame: int = int(q.get("fame", base_fame)) if q_ok else base_fame
		if next_is_bonus and q_ok:
			reward_lbl.text = "+%d 鱼干 · +%d 繁荣 ★满章" % [show_coins, show_fame]
			reward_lbl.add_theme_color_override("font_color", COL_SELECTED_BORDER)
		elif next_is_bonus:
			reward_lbl.text = "+%d 鱼干 · +%d 繁荣 ★满章礼" % [show_coins, show_fame]
			reward_lbl.add_theme_color_override("font_color", COL_SELECTED_BORDER)
		else:
			reward_lbl.text = "+%d 鱼干 · +%d 繁荣" % [show_coins, show_fame]
			reward_lbl.add_theme_color_override("font_color", COL_OK_GREEN)

		var card_bg: Color = profile["tint_bg"] as Color
		var card_border: Color = COL_SUBTLE_BORDER
		var border_w: int = 3
		var state := "idle"

		if is_celebrating:
			state = "celebrate"
			card_bg = Color("#EAF7EC")
			card_border = COL_OK_GREEN
			border_w = 4
		elif is_served:
			state = "served"
			card_bg = COL_CARD_SERVED_BG
			card_border = Color("#BFB29F")
		elif limit_reached:
			state = "full"
			card_bg = COL_CARD_SERVED_BG
			card_border = Color("#BFB29F")
		elif is_selected:
			state = "selected"
			card_bg = COL_CARD_SELECTED_BG
			card_border = COL_SELECTED_BORDER
			border_w = 4
		elif not missing_parts.is_empty():
			state = "shortage"
		else:
			state = "idle"

		entry["state"] = state
		dialogue_lbl.text = "「%s」" % str(lines.get(state, lines.get("idle", "")))
		card.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(card_bg, card_border, border_w, 24, 14.0, 12.0, 3))

		if suspended:
			pick_btn.text = "请回到游戏"
			pick_btn.disabled = true
			StorybookUI.style_cta_button(pick_btn, "cream", 18)
			hint_lbl.text = "游戏暂停中，恢复后继续点单"
			hint_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		elif is_served:
			pick_btn.text = "今日已交"
			pick_btn.disabled = true
			StorybookUI.style_cta_button(pick_btn, "cream", 18)
			hint_lbl.text = "今日已完成此客人的订单"
			hint_lbl.add_theme_color_override("font_color", COL_OK_GREEN)
		elif limit_reached:
			pick_btn.text = "今日已满"
			pick_btn.disabled = true
			StorybookUI.style_cta_button(pick_btn, "cream", 18)
			hint_lbl.text = "今日已交满 2 单，明日刷新"
			hint_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		elif not q_ok:
			pick_btn.text = "原料不足" if not missing_parts.is_empty() else "暂不可交"
			pick_btn.disabled = true
			StorybookUI.style_cta_button(pick_btn, "cream", 18)
			hint_lbl.text = q_reason if not q_reason.is_empty() else ("缺少：" + "、".join(missing_parts))
			hint_lbl.add_theme_color_override("font_color", COL_WARN_RED)
		elif is_selected:
			pick_btn.text = "已选中 ✓"
			pick_btn.disabled = false
			StorybookUI.style_cta_button(pick_btn, "coral", 18)
			hint_lbl.text = "已选中，请在下方确认或取消"
			hint_lbl.add_theme_color_override("font_color", COL_SELECTED_BORDER)
		else:
			pick_btn.text = "选择此单"
			pick_btn.disabled = false
			StorybookUI.style_cta_button(pick_btn, "gold", 18)
			hint_lbl.text = "本单可盖 1 枚章" + ("（满章加赠！）" if next_is_bonus else "")
			hint_lbl.add_theme_color_override("font_color", COL_SELECTED_BORDER if next_is_bonus else COL_OK_GREEN)


func _refresh_footer(day: int, slot: int, served: Array, stamps: int, stamp_goal: int, suspended: bool) -> void:
	if suspended:
		_summary_label.text = "游戏已暂停，恢复后自动刷新餐车状态"
		_summary_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		_status_label.text = "当前已锁定操作，避免后台误触。"
		_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		_cancel_btn.text = "取消"
		_cancel_btn.disabled = true
		_confirm_btn.text = "请回到游戏"
		_confirm_btn.disabled = true
		StorybookUI.style_cta_button(_confirm_btn, "cream", 22)
		return

	if not _selected_order_id.is_empty():
		var order := _find_order(_selected_order_id)
		var title := str(order.get("title", _selected_order_id))
		var q: Dictionary = _cart.quote(_selected_order_id, _selected_day, _selected_slot)
		var q_ok: bool = bool(q.get("ok", false))
		var q_reason: String = str(q.get("reason", ""))
		if q_reason == "正在结算，请稍候":
			_pending_refresh = true
		var q_coins: int = int(q.get("coins", 0))
		var q_fame: int = int(q.get("fame", 0))
		var q_bonus: bool = bool(q.get("bonus", false))

		_cancel_btn.text = "取消"
		_cancel_btn.disabled = false

		if q_ok:
			if q_bonus:
				_summary_label.text = "已选：%s · 合计 +%d 小鱼干 · +%d 繁荣度（★满 %d 章加赠）" % [title, q_coins, q_fame, stamp_goal]
				_summary_label.add_theme_color_override("font_color", COL_SELECTED_BORDER)
			else:
				_summary_label.text = "已选：%s · 合计 +%d 小鱼干 · +%d 繁荣度" % [title, q_coins, q_fame]
				_summary_label.add_theme_color_override("font_color", COL_OK_GREEN)

			if not _last_error.is_empty():
				_status_label.text = _last_error
				_status_label.add_theme_color_override("font_color", COL_WARN_RED)
				_confirm_btn.text = "重试交付"
			else:
				_status_label.text = "确认后将扣除对应原料并立即保存，也可随时取消。"
				_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
				_confirm_btn.text = "确认交付"
			_confirm_btn.disabled = false
			StorybookUI.style_cta_button(_confirm_btn, "coral" if q_bonus else "mint", 22)
		else:
			_summary_label.text = "已选：%s · 当前无法交付" % title
			_summary_label.add_theme_color_override("font_color", COL_WARN_RED)
			_status_label.text = _last_error if not _last_error.is_empty() else (q_reason if not q_reason.is_empty() else "条件已变化，请重新核对。")
			_status_label.add_theme_color_override("font_color", COL_WARN_RED)
			_confirm_btn.text = "确认交付"
			_confirm_btn.disabled = true
			StorybookUI.style_cta_button(_confirm_btn, "cream", 22)
		return

	# 未选单状态
	_cancel_btn.text = "取消"
	_cancel_btn.disabled = true
	_confirm_btn.text = "确认交付"
	_confirm_btn.disabled = true
	StorybookUI.style_cta_button(_confirm_btn, "mint", 22)

	if _feedback_timer > 0.0 and not _feedback_text.is_empty():
		_summary_label.text = _feedback_text
		_summary_label.add_theme_color_override("font_color", COL_SELECTED_BORDER if _feedback_is_bonus else COL_OK_GREEN)
		_status_label.text = "已自动保存到 %d 号小镇。" % slot
		_status_label.add_theme_color_override("font_color", COL_OK_GREEN)
	elif not _last_error.is_empty():
		_summary_label.text = "未能完成交付"
		_summary_label.add_theme_color_override("font_color", COL_WARN_RED)
		_status_label.text = _last_error
		_status_label.add_theme_color_override("font_color", COL_WARN_RED)
	elif served.size() >= 2:
		_summary_label.text = "今日两单已全部交付完成！"
		_summary_label.add_theme_color_override("font_color", COL_OK_GREEN)
		_status_label.text = "当前已集 %d / %d 枚章，跨日保留，明天第 %d 天继续营业。" % [stamps, stamp_goal, day + 1]
		_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	else:
		_summary_label.text = "点选一位客人的餐单查看本次合计"
		_summary_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
		if not _notice_text.is_empty():
			_status_label.text = _notice_text
			_status_label.add_theme_color_override("font_color", COL_OK_GREEN)
		else:
			_status_label.text = "仅选单不会扣料，确认交付时才扣料并盖章。"
			_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)


func _on_pick_pressed(order_id: String) -> void:
	if not _is_active_in_tree() or _deliver_busy or _is_suspended():
		return
	var snap: Dictionary = _cart.snapshot()
	var day: int = int(snap.get("day", TimeWeatherManager.day_number))
	var slot: int = int(snap.get("slot", SaveManager.slot))
	if day != _last_day or slot != _last_slot:
		_handle_context_changed(day, slot)
		return

	var q: Dictionary = _cart.quote(order_id, day, slot)
	if not bool(q.get("ok", false)):
		_last_error = str(q.get("reason", "当前不可选择此单"))
		AudioManager.play_sfx("cat_grumpy", -4.0, 0.05)
		_refresh_view()
		return

	_selected_order_id = order_id
	_selected_day = day
	_selected_slot = slot
	_last_error = ""
	_notice_text = ""
	AudioManager.play_sfx("ui_click", -2.0, 0.06)
	_refresh_view()


func _on_cancel_pressed() -> void:
	if not _is_active_in_tree() or _deliver_busy or _is_suspended():
		return
	if _selected_order_id.is_empty():
		return
	AudioManager.play_sfx("ui_click", -4.0, 0.04)
	_clear_selection(true)


func _clear_selection(refresh: bool = true) -> void:
	_selected_order_id = ""
	_selected_day = 0
	_selected_slot = 0
	_last_error = ""
	if refresh and _is_active_in_tree():
		_refresh_view()


func _on_confirm_pressed() -> void:
	if not _is_active_in_tree() or _deliver_busy or _is_suspended():
		return
	if _selected_order_id.is_empty():
		return

	var order_id: String = _selected_order_id
	var expected_day: int = _selected_day
	var expected_slot: int = _selected_slot

	_deliver_busy = true
	var res: Dictionary = _cart.deliver(order_id, expected_day, expected_slot)
	_deliver_busy = false

	if bool(res.get("ok", false)):
		var earned_coins: int = int(res.get("coins", 0))
		var earned_fame: int = int(res.get("fame", 0))
		var is_bonus: bool = bool(res.get("bonus", false))
		var snap_after: Dictionary = _cart.snapshot()
		var new_stamps: int = int(snap_after.get("stamps", 0))
		var goal: int = maxi(1, int(snap_after.get("stamp_goal", 6)))

		_selected_order_id = ""
		_selected_day = 0
		_selected_slot = 0
		_last_error = ""
		_notice_text = ""
		_celebrate_order_id = order_id
		_feedback_is_bonus = is_bonus
		_feedback_timer = 1.15 if is_bonus else 1.0
		if is_bonus:
			_feedback_text = "🎉 集满 %d 章大礼！共得 +%d 小鱼干 · +%d 繁荣度！" % [goal, earned_coins, earned_fame]
			_stamp_pop_index = goal - 1
			_stamp_pop_timer = 1.15
			AudioManager.play_sfx("stage_sparkle", -1.0, 0.04)
			AudioManager.vibrate(28)
		else:
			_feedback_text = "✓ 交付成功！获得 +%d 小鱼干 · +%d 繁荣度（印章 %d/%d）" % [earned_coins, earned_fame, new_stamps, goal]
			_stamp_pop_index = maxi(0, new_stamps - 1)
			_stamp_pop_timer = 0.65
			AudioManager.play_sfx("coin_earn", -1.0, 0.05)
			AudioManager.vibrate(16)
	else:
		var reason: String = str(res.get("reason", "交付失败，请重试"))
		_last_error = reason
		AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
		# 若是因为跨日/切档失效，清除旧选择；若为保存失败等可重试原因，保留选择方便一键重试。
		var cur_snap: Dictionary = _cart.snapshot()
		var cur_day: int = int(cur_snap.get("day", TimeWeatherManager.day_number))
		var cur_slot: int = int(cur_snap.get("slot", SaveManager.slot))
		if cur_day != expected_day or cur_slot != expected_slot:
			_last_day = cur_day
			_last_slot = cur_slot
			_selected_order_id = ""
			_selected_day = 0
			_selected_slot = 0

	_pending_refresh = false
	_refresh_view()


func _on_backdrop_input(event: InputEvent) -> void:
	if not _is_active_in_tree() or _is_suspended():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_backdrop_pressed = true
			elif _backdrop_pressed:
				_backdrop_pressed = false
				request_back()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.canceled:
			_backdrop_pressed = false
		elif st.pressed:
			_backdrop_pressed = true
		elif _backdrop_pressed:
			_backdrop_pressed = false
			request_back()


func _update_character_animations() -> void:
	for entry in _order_cards:
		var avatar: TextureRect = entry["avatar"] as TextureRect
		var stage: Control = entry["stage"] as Control
		var profile: Dictionary = entry["profile"] as Dictionary
		var style: String = str(profile.get("anim_style", "gentle"))
		var state: String = str(entry.get("state", "idle"))
		var idx: int = int(entry.get("index", 0))
		avatar.pivot_offset = stage.size * 0.5

		var y_off: float = 0.0
		var rot: float = 0.0
		var sc: Vector2 = Vector2.ONE
		var phase: float = _anim_t + float(idx) * 1.15

		if state == "celebrate":
			# 约 1 秒内的欢快庆祝动作（按角色区分）
			match style:
				"bouncy":
					y_off = -absf(sin(_anim_t * 11.0)) * 12.0
					rot = sin(_anim_t * 11.0) * 0.11
					sc = Vector2(1.08, 1.08)
				"gentle":
					y_off = sin(_anim_t * 6.5) * 6.0 - 4.0
					rot = sin(_anim_t * 5.0) * 0.12
					sc = Vector2(1.07, 1.07)
				_:
					y_off = -absf(sin(_anim_t * 9.5)) * 8.0
					rot = cos(_anim_t * 9.5) * 0.10
					sc = Vector2(1.09, 1.04)
		elif state == "selected":
			match style:
				"bouncy":
					y_off = -absf(sin(phase * 6.0)) * 6.0
					rot = sin(phase * 6.0) * 0.06
					sc = Vector2(1.06, 1.06)
				"gentle":
					y_off = sin(phase * 3.0) * 3.5 - 2.0
					rot = sin(phase * 2.6) * 0.07
					sc = Vector2(1.05, 1.05)
				_:
					y_off = -absf(sin(phase * 5.2)) * 4.5
					rot = 0.05 * sin(phase * 5.2)
					sc = Vector2(1.06, 1.03)
		elif state == "served" or state == "full":
			y_off = sin(phase * 1.6) * 1.6
			rot = sin(phase * 1.2) * 0.02
			sc = Vector2.ONE
		elif state == "shortage":
			y_off = 2.0 + sin(phase * 1.8) * 1.2
			rot = -0.04 + sin(phase * 1.5) * 0.015
			sc = Vector2(0.97, 0.97)
		else:
			# 三位客人截然不同的待机性格动效
			match style:
				"bouncy":
					y_off = -absf(sin(phase * 4.6)) * 4.5
					rot = sin(phase * 4.6) * 0.045
					sc = Vector2(1.0 + sin(phase * 4.6) * 0.025, 1.0 - sin(phase * 4.6) * 0.02)
				"gentle":
					y_off = sin(phase * 2.1) * 3.0
					rot = sin(phase * 1.6) * 0.055
					sc = Vector2(1.0 + sin(phase * 2.1) * 0.02, 1.0 + sin(phase * 2.1) * 0.02)
				_:
					var step := sin(phase * 3.8)
					y_off = -absf(step) * 3.0
					rot = clampf(step * 1.4, -1.0, 1.0) * 0.075
					sc = Vector2(1.02, 0.99) if absf(step) > 0.7 else Vector2.ONE

		avatar.position = Vector2(0.0, y_off)
		avatar.rotation = rot
		avatar.scale = sc


func _update_stamp_animations() -> void:
	var celebrating_full: bool = _feedback_is_bonus and _feedback_timer > 0.0
	for i in range(_stamp_slots.size()):
		var box: PanelContainer = _stamp_slots[i]["box"] as PanelContainer
		box.pivot_offset = box.size * 0.5
		if celebrating_full:
			var pulse := 1.0 + 0.12 * absf(sin(_anim_t * 9.0 + float(i) * 0.5))
			box.scale = Vector2(pulse, pulse)
		elif i == _stamp_pop_index and _stamp_pop_timer > 0.0:
			var pop := 1.0 + 0.22 * sin(clampf(_stamp_pop_timer / 0.65, 0.0, 1.0) * PI)
			box.scale = Vector2(pop, pop)
		else:
			box.scale = Vector2.ONE


func _find_order(order_id: String) -> Dictionary:
	for order in _catalog:
		if str((order as Dictionary).get("id", "")) == order_id:
			return order as Dictionary
	return {}


func _load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
