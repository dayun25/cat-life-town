extends Control

## 小镇新鲜事面板（每日一件可选小事 · 暖色绘本风竖屏弹窗）
## 严格通过 res://core/town_happenings.gd 的 snapshot/quote/resolve 读取状态、预览净变化与提交结算。
## 固定节点名：TownHappeningsPanel、OptionA、OptionB、Confirm、Cancel、BackButton。

signal closed()

const TownHappenings := preload("res://core/town_happenings.gd")
const HappeningsStage := preload("res://ui/town_happenings_stage.gd")

const COL_WARM_CREAM := Color("#FFF8EC")
const COL_CARD_BG := Color("#FFFBF2")
const COL_CARD_SELECTED_BG := Color("#FFF1D6")
const COL_CARD_DONE_BG := Color("#EAF7EC")
const COL_CARD_MUTED_BG := Color("#F2EFE6")
const COL_STORY_BG := Color("#FFF6E4")
const COL_OK_GREEN := Color("#246342")
const COL_WARN_RED := Color("#B63A24")
const COL_SUBTLE_BORDER := Color("#C9A57C")
const COL_SELECTED_BORDER := Color("#C75A2A")
const COL_MUTED_BORDER := Color("#BFB29F")

const CELEBRATE_DURATION_SEC: float = 1.05

const CRATE_VARIANTS: Array[Dictionary] = [
	{
		"tag": "清晨潮汐 · 码头石阶旁",
		"title": "潮汐送来的漂流木箱",
		"story": "退潮时，一只系着旧麻绳的杉木箱轻轻搁在码头石阶旁。掀开盖角能闻见海盐和甜南瓜的香气，厚实的箱板也刚好适合修补岸边踏板。",
		"opt_a_title": "打开木箱",
		"opt_a_sub": "取出箱里的海港补给，需仓库能全部放下",
		"opt_b_title": "修成踏板",
		"opt_b_sub": "钉成防滑码头踏板，换取渔夫们的修缮谢礼",
		"res_a": "你解开浸湿的麻绳掀开木盖，把新鲜补给整齐收进了仓库。水波轻晃，像港湾道了声早安。",
		"res_b": "你把结实的杉木板刨平钉稳在码头边。归航的船夫踩上去连连夸赞，留下了暖心谢礼。",
	},
	{
		"tag": "海湾浪花 · 拴船桩边",
		"title": "浪花推来的旧木箱",
		"story": "海浪轻拍防波堤，一只圆角货箱随水波晃到了拴船桩边。晃一晃里头装着渔船多出的补给，厚木箱壁拿来垫稳滑溜的木梯也很合适。",
		"opt_a_title": "打开木箱",
		"opt_a_sub": "收下漂来的新鲜食材，仓库需留足空位",
		"opt_b_title": "修成踏板",
		"opt_b_sub": "把木箱改造成稳当踏板，收获码头修缮费",
		"res_a": "箱盖咔嗒一声掀开，海风裹着新鲜食材的香气扑面而来，已全部稳稳装进小镇仓库。",
		"res_b": "新修好的木踏板严丝合缝，路过的小猫踩着它跑向码头，船夫也递来了修缮谢礼。",
	},
	{
		"tag": "内湾拾遗 · 浅滩岸边",
		"title": "港湾拾遗木箱",
		"story": "海风把一只漆面微白的漂流木箱送进了内湾。既能趁鲜打开收进仓库备用，也能拆板修成一块结实的码头踏板。",
		"opt_a_title": "打开木箱",
		"opt_a_sub": "打开查看并收齐箱中食材，放不下可腾位后重试",
		"opt_b_title": "修成踏板",
		"opt_b_sub": "巧手修补码头木板，换一笔踏实的小鱼干",
		"res_a": "你细心清点好漂流箱里的补给，一份不落收进了仓库，海面只剩一圈圈柔和的涟漪。",
		"res_b": "一块崭新的杉木踏板稳稳接上了老栈桥，船工们笑着送上了修缮酬劳。",
	},
]

const BIRTHDAY_TRAIT_COPY: Dictionary = {
	"trait_social": {
		"story": "今天是「%s」的生日！爱热闹的它一早就站在喷泉边朝路过的邻居挥爪，尾巴翘得像面小旗子：「今天能和你一起过生日吗？」",
		"res_a": "「%s」捧着你送的鲜鱼笑弯了眼，逢猫就夸你的心意，整条街都被它的欢呼声带热闹了！",
		"res_b": "你认真向「%s」道了生日快乐。它开心地转了两圈，说最喜欢和大家一起晒太阳聊天啦。",
	},
	"trait_neat": {
		"story": "今天是「%s」的生日！它早早把胡须和毛尖理得一丝不苟，在橱窗前轻轻挥爪：「谢谢你还记得今天的日子呀。」",
		"res_a": "「%s」小心把鲜鱼摆进擦得发亮的小碟里，连声夸你挑得真讲究，小街的口碑也更暖和了。",
		"res_b": "你递上轻声的生日祝福。「%s」腼腆地整理好领结，说这份清清爽爽的心意刚刚好。",
	},
	"trait_foodie": {
		"story": "今天是「%s」的生日！它正盯着空气里飘过的鱼香咽口水，眼睛亮晶晶望过来：「过生日的话，是不是可以加个小菜呀？」",
		"res_a": "「%s」一口咬下鲜美的小鱼，幸福得连胡须都在发颤，大声宣布这是小镇最棒的一天！",
		"res_b": "你笑着送上生日祝福。「%s」摇摇尾巴说，光是被你记挂着，心里就像喝了暖汤一样甜。",
	},
	"trait_lucky": {
		"story": "今天是「%s」的生日！它举起软软的招财肉垫晃了晃，笑眯眯把好心情分给街坊：「听说寿星许的愿特别灵哦！」",
		"res_a": "「%s」接过鲜鱼后郑重拍了拍你的手背，把满满的好运祝愿留在了小镇的街角。",
		"res_b": "你向「%s」送上暖心祝福。它眯起眼睛回赠了一个招财手势，愿小镇往后每天都顺顺当当。",
	},
	"trait_chill": {
		"story": "今天是「%s」的生日！它正缩在向阳的石阶边慢悠悠伸懒腰，听见脚步才抬起耳朵：「今天不用忙，慢慢陪我吹会儿海风吧。」",
		"res_a": "「%s」接过鲜鱼满足地呼噜起来，把半缕暖阳分给街上的路人，小镇显得格外惬意。",
		"res_b": "你陪「%s」安静说了声生日快乐。它把尾巴搭在膝头，说这样悠闲的一天就是最好的礼物。",
	},
}

const LETTER_VARIANTS: Array[Dictionary] = [
	{
		"sender": "灯塔守望员老陈",
		"origin": "北岬旧灯塔",
		"title": "北岬灯塔的来信",
		"story": "「近来夜雾淡了，我在灯塔顶总能看见你们港湾一排暖黄的灯火。替我向喷泉边的小猫们问个好吧——真想看看小镇如今的模样。」",
		"res_a": "你在明信片上画下灯火与海湾寄往北岬，老陈托邮船捎回了留给小镇的小谢礼。",
		"res_b": "你将老陈的问候认真抄在木牌上挂上祈福架，路过的居民和游客读罢都露出了笑意。",
	},
	{
		"sender": "远航水手阿浪",
		"origin": "白鸥号商船",
		"title": "白鸥号寄来的海风信",
		"story": "「船过南礁时托邮船捎了这封信。还记得上次靠岸喝到的热鱼汤，在海上吹风时总忍不住想起你们热闹又温柔的小街。」",
		"res_a": "你给阿浪回寄了一张盖着港湾邮戳的明信片，商船水手欢喜地留下了回信谢礼。",
		"res_b": "你替阿浪在码头祈福架挂上平安祝福签，海风吹得木牌叮咚轻响，街坊们纷纷点赞。",
	},
	{
		"sender": "海角画师苏苏",
		"origin": "青石画室",
		"title": "夹着干花的港湾来信",
		"story": "「信封里压着一朵海角风铃草。上次写生画下了你们的红屋顶和晒太阳的猫，很想知道风车坡的花最近开得怎么样了。」",
		"res_a": "你挑了张印着风车与樱花的明信片寄去青石画室，苏苏托邮差送来了画稿润笔小礼。",
		"res_b": "你把干花和苏苏的心愿一起挂上祈福架，淡淡花香引来不少路人驻足拍照。",
	},
	{
		"sender": "旧船厂木匠周伯",
		"origin": "松木船坞",
		"title": "松木船坞的问候信",
		"story": "「听邮差说你们把老码头拾掇得越来越有生气啦！我这儿还留着当年造渡船的刨花香，祝愿小镇四季平安、海不扬波。」",
		"res_a": "你画下焕然一新的码头栈桥寄回松木船坞，周伯乐呵呵地托邮差送来一份谢礼。",
		"res_b": "你替周伯把「海不扬波」的祝福高高挂在街角，整条海港街都洋溢着安稳暖意。",
	},
	{
		"sender": "海风邮差铃铛",
		"origin": "群岛驿站",
		"title": "群岛驿站的明信片信封",
		"story": "「跑遍三个海湾，还是你们港湾的铃铛声最温柔。驿站墙上贴满了各岛寄来的祝福，今年也想留一张属于猫咪小镇的。」",
		"res_a": "你寄出一张写满猫爪印的小镇明信片贴上驿站墙，铃铛当场递来了驿站纪念谢礼。",
		"res_b": "你替铃铛把群岛的问候挂上祈福架，海风翻动木牌，让远方的故事传遍小镇。",
	},
]

var _core: RefCounted

var _selected_option: String = ""
var _selected_event_id: String = ""
var _selected_day: int = 0
var _selected_slot: int = 0
var _selected_story_ref: Dictionary = {}

var _last_day: int = 0
var _last_slot: int = 0
var _last_event_id: String = ""
var _last_uid: String = ""
var _last_done: bool = false
var _last_write_blocked: bool = false
var _last_story_ref: Dictionary = {}

var _app_paused: bool = false
var _focus_lost: bool = false
var _was_ui_suspended: bool = false
var _was_topmost_visible: bool = true
var _pending_refresh: bool = false
var _resolve_busy: bool = false
var _closing: bool = false
var _ui_built: bool = false
var _backdrop_pressed: bool = false

var _last_error: String = ""
var _notice_text: String = ""
var _feedback_timer: float = 0.0
var _feedback_text: String = ""
var _celebrate_choice: String = ""
var _compact_layout: bool = false

var _backdrop: ColorRect
var _safe_margin: MarginContainer
var _card_frame: PanelContainer
var _title_label: Label
var _status_badge_label: Label
var _back_btn: Button

var _scroll: ScrollContainer
var _body_vbox: VBoxContainer
var _stage_frame: PanelContainer
var _stage: Control
var _story_card: PanelContainer
var _event_title_label: Label
var _event_meta_label: Label
var _story_label: Label
var _outcome_banner: PanelContainer
var _outcome_label: Label

var _option_cards: Dictionary = {} # "A" / "B" -> Dictionary of controls

var _footer_panel: PanelContainer
var _summary_label: Label
var _status_label: Label
var _cancel_btn: Button
var _confirm_btn: Button


func _init() -> void:
	name = "TownHappeningsPanel"


func _ready() -> void:
	name = "TownHappeningsPanel"
	if not _ui_built:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		_core = TownHappenings.new()
		_build_ui()
		_ui_built = true
		_activate_in_tree(true)
	else:
		# 同一实例经 request_ready() 再次进入 _ready() 时，不重复构建节点，仅同步最新状态。
		_refresh_view()


func _enter_tree() -> void:
	if not _ui_built:
		return
	# 同一节点移出后重新挂回场景树：不重建 UI，清旧选择/按压，重连信号并同步最新状态。
	_activate_in_tree(false)


func _activate_in_tree(initial: bool) -> void:
	_closing = false
	_backdrop_pressed = false
	_app_paused = false
	_focus_lost = false
	_was_ui_suspended = false
	_was_topmost_visible = true
	_pending_refresh = false
	_clear_selection(false)
	_feedback_timer = 0.0
	_feedback_text = ""
	_celebrate_choice = ""
	_notice_text = ""
	_last_error = ""
	_cancel_panel_presses()

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not initial:
		show()
		if _safe_margin != null:
			SafeAreaHelper.apply_to_control(_safe_margin, 18.0, 34.0, -18.0, -34.0, 940.0)

	if _core == null:
		_core = TownHappenings.new()
	var snap: Dictionary = _core.snapshot()
	_sync_context_baseline(snap)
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
	_celebrate_choice = ""
	_notice_text = ""
	_last_error = ""
	if _confirm_btn != null and is_instance_valid(_confirm_btn):
		_confirm_btn.disabled = true
	if _cancel_btn != null and is_instance_valid(_cancel_btn):
		_cancel_btn.disabled = true
	_disconnect_signals()


func _sync_context_baseline(snap: Dictionary) -> void:
	_last_day = int(snap.get("day", TimeWeatherManager.day_number if TimeWeatherManager != null else 1))
	_last_slot = int(snap.get("slot", SaveManager.slot if SaveManager != null else 1))
	_last_event_id = str(snap.get("id", ""))
	_last_uid = str(snap.get("uid", ""))
	_last_done = bool(snap.get("done", false))
	_last_story_ref = SaveManager.story if SaveManager != null else {}


func _is_active_in_tree() -> bool:
	return not _closing and not is_queued_for_deletion() and is_inside_tree() and get_tree() != null


func _is_topmost_active() -> bool:
	if not _is_active_in_tree():
		return false
	if not is_visible_in_tree():
		return false
	if MiniGameBridge != null and MiniGameBridge.is_in_minigame:
		return false
	if not StorybookUI.is_topmost_overlay(self):
		return false
	var parent := get_parent()
	if parent != null and parent.has_method("owns_focus"):
		if not bool(parent.call("owns_focus", self)):
			return false
	return true


func _is_interactive() -> bool:
	return _is_topmost_active() and not _is_suspended() and not _resolve_busy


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
		NOTIFICATION_VISIBILITY_CHANGED:
			if _ui_built and is_inside_tree():
				if not is_visible_in_tree():
					_on_occluded_or_hidden()
				else:
					_pending_refresh = true
					if not _is_suspended():
						call_deferred("_sync_after_resume")


func _process(delta: float) -> void:
	if not _is_active_in_tree():
		return

	var topmost_now := _is_topmost_active()
	if not topmost_now:
		if _was_topmost_visible or not _selected_option.is_empty():
			_on_occluded_or_hidden()
		_was_topmost_visible = false
		return
	if not _was_topmost_visible:
		_was_topmost_visible = true
		_pending_refresh = true

	if _is_suspended():
		_was_ui_suspended = true
		return

	var ctx_changed := _detect_context_change()
	if _was_ui_suspended or _pending_refresh or ctx_changed:
		_was_ui_suspended = false
		_pending_refresh = false
		_refresh_view()

	var cur_blocked: bool = SaveManager.write_blocked if SaveManager != null else false
	if cur_blocked != _last_write_blocked:
		_last_write_blocked = cur_blocked
		if not cur_blocked:
			_last_error = ""
		_refresh_view()

	var celebrate_progress: float = 0.0
	if _feedback_timer > 0.0:
		_feedback_timer = maxf(0.0, _feedback_timer - delta)
		celebrate_progress = 1.0 - clampf(_feedback_timer / CELEBRATE_DURATION_SEC, 0.0, 1.0)
		if _feedback_timer <= 0.0:
			_feedback_text = ""
			_celebrate_choice = ""
			celebrate_progress = 0.0
			_refresh_view()

	if _stage != null and is_instance_valid(_stage):
		_stage.call("step_animation", delta, celebrate_progress)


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


func _on_occluded_or_hidden() -> void:
	_backdrop_pressed = false
	_cancel_panel_presses()
	if not _selected_option.is_empty():
		_clear_selection(false)
	if _confirm_btn != null and is_instance_valid(_confirm_btn):
		_confirm_btn.disabled = true
	if _cancel_btn != null and is_instance_valid(_cancel_btn):
		_cancel_btn.disabled = true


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
	if not _is_topmost_active():
		_on_occluded_or_hidden()
		return
	if _is_suspended():
		_was_ui_suspended = true
		_pending_refresh = true
		return
	_was_ui_suspended = false
	_pending_refresh = false
	_detect_context_change()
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
	if ResidentManager != null and not ResidentManager.resident_instances_changed.is_connected(_on_external_state_changed):
		ResidentManager.resident_instances_changed.connect(_on_external_state_changed)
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
	if ResidentManager != null and ResidentManager.resident_instances_changed.is_connected(_on_external_state_changed):
		ResidentManager.resident_instances_changed.disconnect(_on_external_state_changed)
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
	_on_external_state_changed()


func _on_phase_changed(_phase: String, _name: String, _tint: Color) -> void:
	if not _is_active_in_tree():
		return
	if _detect_context_change():
		if not _is_suspended() and _is_topmost_active():
			_refresh_view()
		else:
			_pending_refresh = true


func _on_external_state_changed() -> void:
	if not _is_active_in_tree():
		return
	if _resolve_busy:
		_pending_refresh = true
		return
	if _is_suspended() or not _is_topmost_active():
		# 暂停或被遮盖期间先清掉可能已过期的上下文选择，仅记脏，等所有原因解除后再重算按钮状态。
		_detect_context_change()
		if _is_suspended():
			_was_ui_suspended = true
		_pending_refresh = true
		return
	_detect_context_change()
	_refresh_view()


func _detect_context_change() -> bool:
	if _core == null:
		return false
	var snap: Dictionary = _core.snapshot()
	var cur_day: int = int(snap.get("day", TimeWeatherManager.day_number if TimeWeatherManager != null else _last_day))
	var cur_slot: int = int(snap.get("slot", SaveManager.slot if SaveManager != null else _last_slot))
	var cur_id: String = str(snap.get("id", ""))
	var cur_uid: String = str(snap.get("uid", ""))
	var cur_done: bool = bool(snap.get("done", false))
	var story_reloaded: bool = SaveManager != null and not is_same(SaveManager.story, _last_story_ref)

	var changed := story_reloaded or cur_day != _last_day or cur_slot != _last_slot or cur_id != _last_event_id or cur_uid != _last_uid or (not _resolve_busy and cur_done != _last_done)
	if not changed:
		return false

	var had_selection := not _selected_option.is_empty()
	var slot_changed := cur_slot != _last_slot
	var day_changed := cur_day != _last_day

	_sync_context_baseline(snap)
	_cancel_panel_presses()
	_clear_selection(false)
	_feedback_timer = 0.0
	_feedback_text = ""
	_celebrate_choice = ""
	_last_error = ""

	if slot_changed:
		_notice_text = "已切换到 %d 号小镇，今日新鲜事已更新。" % cur_slot
	elif story_reloaded:
		_notice_text = "存档已重新读取，已刷新今日新鲜事状态。"
	elif day_changed and had_selection:
		_notice_text = "迎来第 %d 天，已清除昨日未确认的选择。" % cur_day
	elif day_changed:
		_notice_text = "迎来第 %d 天，小镇又有新的小事发生啦！" % cur_day
	else:
		_notice_text = "今日新鲜事状态已更新，请重新确认。"
	return true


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
	SafeAreaHelper.apply_to_control(_safe_margin, 18.0, 34.0, -18.0, -34.0, 940.0)

	_card_frame = PanelContainer.new()
	_card_frame.name = "HappeningsFrame"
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

	# 顶部标题与返回按钮
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	_title_label = Label.new()
	_title_label.text = "小镇新鲜事"
	_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_title_label.add_theme_font_size_override("font_size", 36)
	title_col.add_child(_title_label)

	_status_badge_label = Label.new()
	_status_badge_label.name = "DayStatusLabel"
	_status_badge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_badge_label.add_theme_color_override("font_color", COL_OK_GREEN)
	_status_badge_label.add_theme_font_size_override("font_size", 21)
	title_col.add_child(_status_badge_label)

	_back_btn = Button.new()
	_back_btn.name = "BackButton"
	_back_btn.text = "返回"
	_back_btn.custom_minimum_size = Vector2(126, 78)
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_btn.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(_back_btn, "cream", 22)
	_back_btn.pressed.connect(request_back)
	header.add_child(_back_btn)

	# 中部可滚动绘本内容区
	_scroll = ScrollContainer.new()
	_scroll.name = "HappeningsScroll"
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_scroll)

	_body_vbox = VBoxContainer.new()
	_body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_vbox.add_theme_constant_override("separation", 12)
	_scroll.add_child(_body_vbox)

	# 绘本插画舞台
	_stage_frame = PanelContainer.new()
	_stage_frame.name = "StageFrame"
	_stage_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_frame.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFFDF7"), COL_SUBTLE_BORDER, 3, 22, 6.0, 6.0, 3)
	)
	_body_vbox.add_child(_stage_frame)

	_stage = HappeningsStage.new()
	_stage.custom_minimum_size = Vector2(0, 176)
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_frame.add_child(_stage)

	# 故事卡片
	_story_card = PanelContainer.new()
	_story_card.name = "StoryCard"
	_story_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(COL_STORY_BG, COL_SUBTLE_BORDER, 2, 22, 16.0, 14.0, 2)
	)
	_body_vbox.add_child(_story_card)

	var story_vbox := VBoxContainer.new()
	story_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_vbox.add_theme_constant_override("separation", 6)
	_story_card.add_child(story_vbox)

	_event_title_label = Label.new()
	_event_title_label.name = "EventTitleLabel"
	_event_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_event_title_label.add_theme_font_size_override("font_size", 30)
	story_vbox.add_child(_event_title_label)

	_event_meta_label = Label.new()
	_event_meta_label.name = "EventMetaLabel"
	_event_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_meta_label.add_theme_color_override("font_color", COL_SELECTED_BORDER)
	_event_meta_label.add_theme_font_size_override("font_size", 20)
	story_vbox.add_child(_event_meta_label)

	_story_label = Label.new()
	_story_label.name = "StoryLabel"
	_story_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story_label.add_theme_constant_override("line_spacing", 5)
	_story_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_story_label.add_theme_font_size_override("font_size", 23)
	story_vbox.add_child(_story_label)

	_outcome_banner = PanelContainer.new()
	_outcome_banner.name = "OutcomeBanner"
	_outcome_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outcome_banner.visible = false
	_outcome_banner.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(COL_CARD_DONE_BG, COL_OK_GREEN, 2, 16, 12.0, 8.0, 0)
	)
	story_vbox.add_child(_outcome_banner)

	_outcome_label = Label.new()
	_outcome_label.name = "OutcomeLabel"
	_outcome_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_outcome_label.add_theme_color_override("font_color", COL_OK_GREEN)
	_outcome_label.add_theme_font_size_override("font_size", 21)
	_outcome_banner.add_child(_outcome_label)

	# 两个分支选项卡片（OptionA / OptionB）
	_option_cards.clear()
	_option_cards["A"] = _build_option_card("A", "OptionA")
	_option_cards["B"] = _build_option_card("B", "OptionB")

	# 底部固定净变化预览 + 取消 / 确认栏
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
	_status_label.add_theme_font_size_override("font_size", 20)
	footer_vbox.add_child(_status_label)

	var action_row := HBoxContainer.new()
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_row.add_theme_constant_override("separation", 14)
	footer_vbox.add_child(action_row)

	_cancel_btn = Button.new()
	_cancel_btn.name = "Cancel"
	_cancel_btn.text = "取消"
	_cancel_btn.custom_minimum_size = Vector2(0, 74)
	_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_btn.size_flags_stretch_ratio = 0.85
	_cancel_btn.add_theme_font_size_override("font_size", 27)
	StorybookUI.style_cta_button(_cancel_btn, "cream", 22)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	action_row.add_child(_cancel_btn)

	_confirm_btn = Button.new()
	_confirm_btn.name = "Confirm"
	_confirm_btn.text = "确认选择"
	_confirm_btn.custom_minimum_size = Vector2(0, 74)
	_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_btn.size_flags_stretch_ratio = 1.45
	_confirm_btn.add_theme_font_size_override("font_size", 27)
	StorybookUI.style_cta_button(_confirm_btn, "mint", 22)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	action_row.add_child(_confirm_btn)


func _build_option_card(option_key: String, button_name: String) -> Dictionary:
	var card := PanelContainer.new()
	card.name = "OptionCard%s" % option_key
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(COL_CARD_BG, COL_SUBTLE_BORDER, 3, 22, 14.0, 12.0, 3)
	)
	_body_vbox.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	var title_lbl := Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	title_lbl.add_theme_font_size_override("font_size", 27)
	top_row.add_child(title_lbl)

	var delta_lbl := Label.new()
	delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	delta_lbl.add_theme_color_override("font_color", COL_OK_GREEN)
	delta_lbl.add_theme_font_size_override("font_size", 22)
	top_row.add_child(delta_lbl)

	var sub_lbl := Label.new()
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	sub_lbl.add_theme_font_size_override("font_size", 20)
	vbox.add_child(sub_lbl)

	var bottom_row := HBoxContainer.new()
	bottom_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_theme_constant_override("separation", 10)
	vbox.add_child(bottom_row)

	var stock_lbl := Label.new()
	stock_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stock_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stock_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	stock_lbl.add_theme_font_size_override("font_size", 19)
	bottom_row.add_child(stock_lbl)

	var btn := Button.new()
	btn.name = button_name
	btn.text = "选择此项"
	btn.custom_minimum_size = Vector2(168, 66)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 23)
	StorybookUI.style_cta_button(btn, "gold", 18)
	btn.pressed.connect(_on_option_pressed.bind(option_key))
	bottom_row.add_child(btn)

	return {
		"key": option_key,
		"card": card,
		"title_lbl": title_lbl,
		"delta_lbl": delta_lbl,
		"sub_lbl": sub_lbl,
		"stock_lbl": stock_lbl,
		"button": btn,
	}


func _update_responsive_metrics() -> void:
	if not is_inside_tree() or _title_label == null:
		return
	var vp_w: float = get_viewport_rect().size.x
	if vp_w <= 0.0:
		vp_w = size.x
	var compact := vp_w > 0.0 and vp_w < 820.0
	_compact_layout = compact

	_title_label.add_theme_font_size_override("font_size", 32 if compact else 38)
	_status_badge_label.add_theme_font_size_override("font_size", 19 if compact else 22)
	_back_btn.custom_minimum_size = Vector2(112 if compact else 134, 68 if compact else 80)
	_back_btn.add_theme_font_size_override("font_size", 24 if compact else 28)

	if _stage != null:
		_stage.custom_minimum_size = Vector2(0, 152 if compact else 188)

	_event_title_label.add_theme_font_size_override("font_size", 27 if compact else 32)
	_event_meta_label.add_theme_font_size_override("font_size", 18 if compact else 21)
	_story_label.add_theme_font_size_override("font_size", 21 if compact else 24)
	_outcome_label.add_theme_font_size_override("font_size", 19 if compact else 22)

	_summary_label.add_theme_font_size_override("font_size", 21 if compact else 25)
	_status_label.add_theme_font_size_override("font_size", 18 if compact else 21)
	_cancel_btn.custom_minimum_size = Vector2(0, 68 if compact else 78)
	_confirm_btn.custom_minimum_size = Vector2(0, 68 if compact else 78)
	_cancel_btn.add_theme_font_size_override("font_size", 24 if compact else 28)
	_confirm_btn.add_theme_font_size_override("font_size", 24 if compact else 28)

	for key in _option_cards:
		var entry: Dictionary = _option_cards[key] as Dictionary
		(entry["title_lbl"] as Label).add_theme_font_size_override("font_size", 24 if compact else 28)
		(entry["delta_lbl"] as Label).add_theme_font_size_override("font_size", 19 if compact else 22)
		(entry["sub_lbl"] as Label).add_theme_font_size_override("font_size", 18 if compact else 21)
		(entry["stock_lbl"] as Label).add_theme_font_size_override("font_size", 17 if compact else 20)
		var btn: Button = entry["button"] as Button
		btn.custom_minimum_size = Vector2(146 if compact else 178, 62 if compact else 70)
		btn.add_theme_font_size_override("font_size", 21 if compact else 24)


func _refresh_view() -> void:
	if not _is_active_in_tree() or _core == null:
		return
	var snap: Dictionary = _core.snapshot()
	var day: int = int(snap.get("day", TimeWeatherManager.day_number if TimeWeatherManager != null else 1))
	var slot: int = int(snap.get("slot", SaveManager.slot if SaveManager != null else 1))
	var event_id: String = str(snap.get("id", ""))
	var kind: String = str(snap.get("kind", "crate"))
	var uid: String = str(snap.get("uid", ""))
	var done: bool = bool(snap.get("done", false))
	var choice: String = str(snap.get("choice", ""))
	var suspended: bool = _is_suspended()
	if suspended:
		_was_ui_suspended = true

	var copy: Dictionary = _build_event_copy(snap)
	var quote_a: Dictionary = _core.quote(event_id, "A", day, slot)
	var quote_b: Dictionary = _core.quote(event_id, "B", day, slot)
	var quotes := {"A": quote_a, "B": quote_b}

	if str(quote_a.get("reason", "")) == "正在结算，请稍候" or str(quote_b.get("reason", "")) == "正在结算，请稍候":
		_pending_refresh = true

	# 顶部当天状态条
	if done:
		var chosen_title := str(copy.get("opt_%s_title" % choice.to_lower(), choice))
		_status_badge_label.text = "第 %d 天 · 今日已办（已选：%s · 明日刷新）" % [day, chosen_title]
		_status_badge_label.add_theme_color_override("font_color", COL_OK_GREEN)
	else:
		_status_badge_label.text = "第 %d 天 · 今日待办理（两选一 · 全天可做）" % day
		_status_badge_label.add_theme_color_override("font_color", COL_SELECTED_BORDER)

	# 舞台表现更新
	if _stage != null and is_instance_valid(_stage):
		var celebrate_progress: float = 0.0
		if _feedback_timer > 0.0:
			celebrate_progress = 1.0 - clampf(_feedback_timer / CELEBRATE_DURATION_SEC, 0.0, 1.0)
		_stage.call("configure", {
			"kind": kind,
			"selected_option": _selected_option,
			"done": done,
			"choice": choice,
			"celebrate_progress": celebrate_progress,
			"celebrate_choice": _celebrate_choice,
			"portrait": copy.get("portrait"),
			"trait_id": str(copy.get("trait_id", "")),
			"compact": _compact_layout,
		})

	# 故事与结果区
	_event_title_label.text = str(copy.get("title", "今日新鲜事"))
	_event_meta_label.text = str(copy.get("meta", ""))
	_event_meta_label.visible = not _event_meta_label.text.is_empty()
	if done and choice in ["A", "B"]:
		var chosen_key := "res_%s" % choice.to_lower()
		_story_label.text = str(copy.get(chosen_key, copy.get("story", "")))
		var chosen_q: Dictionary = quotes.get(choice, {}) as Dictionary
		var chosen_title := str(copy.get("opt_%s_title" % choice.to_lower(), choice))
		_outcome_label.text = "今日记录 · 已选「%s」 · 净变化：%s（可随时回看，不再重复发放）" % [
			chosen_title,
			_format_net_change(chosen_q),
		]
		_outcome_banner.visible = true
	else:
		_story_label.text = str(copy.get("story", ""))
		_outcome_banner.visible = false

	# 两个选项卡片
	for opt in ["A", "B"]:
		_refresh_option_card(opt, copy, quotes[opt] as Dictionary, done, choice, suspended)

	# 底部预览与确认栏
	_refresh_footer(snap, copy, quotes, suspended)


func _refresh_option_card(
	opt: String,
	copy: Dictionary,
	q: Dictionary,
	done: bool,
	choice: String,
	suspended: bool
) -> void:
	var entry: Dictionary = _option_cards[opt] as Dictionary
	var card: PanelContainer = entry["card"] as PanelContainer
	var title_lbl: Label = entry["title_lbl"] as Label
	var delta_lbl: Label = entry["delta_lbl"] as Label
	var sub_lbl: Label = entry["sub_lbl"] as Label
	var stock_lbl: Label = entry["stock_lbl"] as Label
	var btn: Button = entry["button"] as Button

	var opt_lower := opt.to_lower()
	title_lbl.text = "%s · %s" % [opt, str(copy.get("opt_%s_title" % opt_lower, opt))]
	sub_lbl.text = str(copy.get("opt_%s_sub" % opt_lower, ""))
	delta_lbl.text = _format_net_change(q)

	var q_ok: bool = bool(q.get("ok", false))
	var q_reason: String = str(q.get("reason", ""))
	var q_items: Dictionary = q.get("items", {}) as Dictionary
	var is_selected: bool = not done and _selected_option == opt
	var is_chosen_done: bool = done and choice == opt
	var stock_info: Dictionary = _describe_item_readiness(q_items)
	var stock_warn: bool = bool(stock_info.get("warn", false))
	var stock_text: String = str(stock_info.get("text", ""))

	var card_bg := COL_CARD_BG
	var card_border := COL_SUBTLE_BORDER
	var border_w := 3

	if is_chosen_done:
		card_bg = COL_CARD_DONE_BG
		card_border = COL_OK_GREEN
		border_w = 4
	elif done:
		card_bg = COL_CARD_MUTED_BG
		card_border = COL_MUTED_BORDER
	elif is_selected:
		card_bg = COL_CARD_SELECTED_BG
		card_border = COL_SELECTED_BORDER
		border_w = 4
	elif stock_warn and not suspended:
		card_border = COL_WARN_RED

	card.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(card_bg, card_border, border_w, 22, 14.0, 12.0, 3))
	delta_lbl.add_theme_color_override("font_color", COL_WARN_RED if (stock_warn and not done) else COL_OK_GREEN)

	if suspended:
		btn.text = "请回到游戏"
		btn.disabled = true
		StorybookUI.style_cta_button(btn, "cream", 18)
		stock_lbl.text = "游戏暂停中，恢复后自动重新检查"
		stock_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	elif is_chosen_done:
		btn.text = "今日已选 ✓"
		btn.disabled = true
		StorybookUI.style_badge_button(btn, COL_CARD_DONE_BG, COL_OK_GREEN, COL_OK_GREEN, 18)
		stock_lbl.text = "已于今日办妥，不可重复领取"
		stock_lbl.add_theme_color_override("font_color", COL_OK_GREEN)
	elif done:
		btn.text = "未选择"
		btn.disabled = true
		StorybookUI.style_cta_button(btn, "cream", 18)
		stock_lbl.text = "今日已选择另一分支，明日迎来新事件"
		stock_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	elif not q_ok:
		var short_btn := "暂不可选"
		if "空间不足" in q_reason or "腾出位置" in q_reason:
			short_btn = "空位不足"
		elif "不足" in q_reason:
			short_btn = "原料不足"
		btn.text = short_btn
		btn.disabled = true
		StorybookUI.style_cta_button(btn, "cream", 18)
		if stock_warn and not stock_text.is_empty():
			stock_lbl.text = "%s · %s" % [q_reason, stock_text] if not q_reason.is_empty() else stock_text
		else:
			stock_lbl.text = q_reason if not q_reason.is_empty() else stock_text
		stock_lbl.add_theme_color_override("font_color", COL_WARN_RED)
	elif is_selected:
		btn.text = "已选中 ✓"
		btn.disabled = false
		StorybookUI.style_cta_button(btn, "coral", 18)
		stock_lbl.text = "已选中，请在下方确认或取消" + (" · " + stock_text if not stock_text.is_empty() else "")
		stock_lbl.add_theme_color_override("font_color", COL_SELECTED_BORDER)
	else:
		btn.text = "选择此项"
		btn.disabled = false
		StorybookUI.style_cta_button(btn, "gold", 18)
		stock_lbl.text = stock_text
		stock_lbl.add_theme_color_override("font_color", COL_OK_GREEN if not stock_warn else COL_WARN_RED)


func _refresh_footer(snap: Dictionary, copy: Dictionary, quotes: Dictionary, suspended: bool) -> void:
	var day: int = int(snap.get("day", 1))
	var slot: int = int(snap.get("slot", 1))
	var done: bool = bool(snap.get("done", false))
	var choice: String = str(snap.get("choice", ""))

	if suspended:
		_summary_label.text = "游戏已暂停，恢复后自动重新检查新鲜事状态"
		_summary_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		_status_label.text = "当前已锁定按钮，避免后台切回时误触。"
		_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		_cancel_btn.text = "取消"
		_cancel_btn.disabled = true
		_confirm_btn.text = "请回到游戏"
		_confirm_btn.disabled = true
		StorybookUI.style_cta_button(_confirm_btn, "cream", 22)
		return

	if not done and _selected_option in ["A", "B"]:
		var opt_title := str(copy.get("opt_%s_title" % _selected_option.to_lower(), _selected_option))
		var q: Dictionary = quotes.get(_selected_option, {}) as Dictionary
		var q_ok: bool = bool(q.get("ok", false))
		var q_reason: String = str(q.get("reason", ""))
		var net_str := _format_net_change(q)

		_cancel_btn.text = "取消"
		_cancel_btn.disabled = false

		if q_ok:
			_summary_label.text = "已选：%s · 预计净变化：%s" % [opt_title, net_str]
			_summary_label.add_theme_color_override("font_color", COL_OK_GREEN)
			if not _last_error.is_empty():
				_status_label.text = _last_error
				_status_label.add_theme_color_override("font_color", COL_WARN_RED)
				_confirm_btn.text = "重试确认"
			else:
				_status_label.text = "仅预览尚未扣发，点击确认后生效并立即保存到 %d 号小镇。" % slot
				_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
				_confirm_btn.text = "确认选择"
			_confirm_btn.disabled = false
			StorybookUI.style_cta_button(_confirm_btn, "mint", 22)
		else:
			_summary_label.text = "已选：%s · 预计净变化：%s（暂不可确认）" % [opt_title, net_str]
			_summary_label.add_theme_color_override("font_color", COL_WARN_RED)
			_status_label.text = _last_error if not _last_error.is_empty() else (q_reason if not q_reason.is_empty() else "条件已变化，请调整后再确认。")
			_status_label.add_theme_color_override("font_color", COL_WARN_RED)
			_confirm_btn.text = "确认选择"
			_confirm_btn.disabled = true
			StorybookUI.style_cta_button(_confirm_btn, "cream", 22)
		return

	# 未选中或已完成状态
	_cancel_btn.text = "取消"
	_cancel_btn.disabled = true
	_confirm_btn.disabled = true

	if _feedback_timer > 0.0 and not _feedback_text.is_empty():
		_summary_label.text = _feedback_text
		_summary_label.add_theme_color_override("font_color", COL_OK_GREEN)
		_status_label.text = "已自动保存到 %d 号小镇。" % slot
		_status_label.add_theme_color_override("font_color", COL_OK_GREEN)
		_confirm_btn.text = "今日已办"
		StorybookUI.style_cta_button(_confirm_btn, "cream", 22)
	elif done:
		var chosen_title := str(copy.get("opt_%s_title" % choice.to_lower(), choice))
		_summary_label.text = "今日已选择「%s」，明天第 %d 天迎来新事件" % [chosen_title, day + 1]
		_summary_label.add_theme_color_override("font_color", COL_OK_GREEN)
		_status_label.text = "当日只能办理一次，可随时回来重读今天的记录。"
		_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		_confirm_btn.text = "今日已办"
		StorybookUI.style_cta_button(_confirm_btn, "cream", 22)
	elif not _last_error.is_empty():
		_summary_label.text = "暂未能完成办理"
		_summary_label.add_theme_color_override("font_color", COL_WARN_RED)
		_status_label.text = _last_error
		_status_label.add_theme_color_override("font_color", COL_WARN_RED)
		_confirm_btn.text = "确认选择"
		StorybookUI.style_cta_button(_confirm_btn, "mint", 22)
	else:
		_summary_label.text = "请点选上方一个分支，预览今日净变化"
		_summary_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
		if not _notice_text.is_empty():
			_status_label.text = _notice_text
			_status_label.add_theme_color_override("font_color", COL_OK_GREEN)
		else:
			_status_label.text = "两选一且不可双领；选择后确认才会结算。"
			_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		_confirm_btn.text = "确认选择"
		StorybookUI.style_cta_button(_confirm_btn, "mint", 22)


func _on_option_pressed(option_key: String) -> void:
	if not _is_topmost_active():
		_on_occluded_or_hidden()
		return
	if not _is_interactive():
		return
	if _detect_context_change():
		_refresh_view()
		return
	var snap: Dictionary = _core.snapshot()
	var day: int = int(snap.get("day", TimeWeatherManager.day_number))
	var slot: int = int(snap.get("slot", SaveManager.slot))
	var event_id: String = str(snap.get("id", ""))
	if bool(snap.get("done", false)):
		_refresh_view()
		return

	var q: Dictionary = _core.quote(event_id, option_key, day, slot)
	if not bool(q.get("ok", false)):
		_last_error = str(q.get("reason", "当前不可选择此项"))
		AudioManager.play_sfx("cat_grumpy", -4.0, 0.05)
		_refresh_view()
		return

	_selected_option = option_key
	_selected_event_id = event_id
	_selected_day = day
	_selected_slot = slot
	_selected_story_ref = SaveManager.story if SaveManager != null else {}
	_last_error = ""
	_notice_text = ""
	AudioManager.play_sfx("ui_click", -2.0, 0.06)
	_refresh_view()


func _on_cancel_pressed() -> void:
	if not _is_interactive():
		return
	if _selected_option.is_empty():
		return
	AudioManager.play_sfx("ui_click", -4.0, 0.04)
	_clear_selection(true)


func _clear_selection(refresh: bool = true) -> void:
	_selected_option = ""
	_selected_event_id = ""
	_selected_day = 0
	_selected_slot = 0
	_selected_story_ref = {}
	_last_error = ""
	if refresh and _is_active_in_tree():
		_refresh_view()


func _on_confirm_pressed() -> void:
	if not _is_topmost_active():
		_on_occluded_or_hidden()
		return
	if not _is_interactive():
		return
	if _selected_option not in ["A", "B"] or _selected_event_id.is_empty():
		return

	# 确认前先校验是否发生热读档、跨日、换槽或事件身份变动，旧选择绝不成交。
	if SaveManager != null and not is_same(SaveManager.story, _selected_story_ref):
		_detect_context_change()
		_refresh_view()
		return
	var pre_snap: Dictionary = _core.snapshot()
	if str(pre_snap.get("id", "")) != _selected_event_id \
			or int(pre_snap.get("day", -1)) != _selected_day \
			or int(pre_snap.get("slot", -1)) != _selected_slot \
			or bool(pre_snap.get("done", false)):
		_detect_context_change()
		_refresh_view()
		return

	var ev_id: String = _selected_event_id
	var opt: String = _selected_option
	var exp_day: int = _selected_day
	var exp_slot: int = _selected_slot

	_resolve_busy = true
	var res: Dictionary = _core.resolve(ev_id, opt, exp_day, exp_slot)
	_resolve_busy = false

	if bool(res.get("ok", false)):
		var post_snap: Dictionary = _core.snapshot()
		_sync_context_baseline(post_snap)
		_selected_option = ""
		_selected_event_id = ""
		_selected_day = 0
		_selected_slot = 0
		_selected_story_ref = {}
		_last_error = ""
		_notice_text = ""
		_celebrate_choice = opt
		_feedback_timer = CELEBRATE_DURATION_SEC
		_feedback_text = "✓ 已完成！本次净变化：%s" % _format_net_change(res)
		var kind := str(post_snap.get("kind", ""))
		if kind == "birthday":
			AudioManager.play_sfx("stage_sparkle", -1.0, 0.05)
			AudioManager.vibrate(24)
		elif kind == "crate" and opt == "A":
			AudioManager.play_sfx("water_splash", -2.0, 0.06)
			AudioManager.vibrate(18)
		else:
			AudioManager.play_sfx("coin_earn", -1.0, 0.05)
			AudioManager.vibrate(16)
	else:
		_last_error = str(res.get("reason", "办理失败，请重试"))
		AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
		var cur_snap: Dictionary = _core.snapshot()
		if str(cur_snap.get("id", "")) != ev_id \
				or int(cur_snap.get("day", -1)) != exp_day \
				or int(cur_snap.get("slot", -1)) != exp_slot \
				or bool(cur_snap.get("done", false)):
			_sync_context_baseline(cur_snap)
			_clear_selection(false)

	_pending_refresh = false
	_refresh_view()


func _on_backdrop_input(event: InputEvent) -> void:
	if not _is_interactive():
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


func _format_net_change(q: Dictionary) -> String:
	var parts: PackedStringArray = []
	var items: Dictionary = q.get("items", {}) as Dictionary
	var keys := items.keys()
	keys.sort()
	for item_key in keys:
		var item_id := str(item_key)
		var delta := int(items[item_key])
		if delta == 0:
			continue
		var item_name := InventoryManager.get_item_display_name(item_id) if InventoryManager != null else item_id
		parts.append("%s %+d" % [item_name, delta])
	var coins := int(q.get("coins", 0))
	if coins != 0:
		parts.append("小鱼干 %+d" % coins)
	var fame := int(q.get("fame", 0))
	if fame != 0:
		parts.append("繁荣度 %+d" % fame)
	if parts.is_empty():
		return "无资源变动"
	return " · ".join(parts)


func _describe_item_readiness(items: Dictionary) -> Dictionary:
	if items.is_empty():
		return {"text": "零原料消耗 · 无需仓库空位", "warn": false}
	var parts: PackedStringArray = []
	var has_warn := false
	var keys := items.keys()
	keys.sort()
	var cap: int = InventoryManager.capacity if InventoryManager != null else 60
	for item_key in keys:
		var item_id := str(item_key)
		var delta := int(items[item_key])
		if delta == 0:
			continue
		var have: int = InventoryManager.get_count(item_id) if InventoryManager != null else 0
		var item_name: String = InventoryManager.get_item_display_name(item_id) if InventoryManager != null else item_id
		if delta < 0:
			var need := -delta
			if have >= need:
				parts.append("%s %d/%d ✓" % [item_name, have, need])
			else:
				has_warn = true
				parts.append("%s %d/%d（缺 %d）" % [item_name, have, need, need - have])
		else:
			var free := maxi(0, cap - have)
			if free >= delta:
				parts.append("%s %d/%d（空位充足）" % [item_name, have, cap])
			else:
				has_warn = true
				parts.append("%s %d/%d（需空 %d 格，差 %d 格）" % [item_name, have, cap, delta, delta - free])
	return {"text": " · ".join(parts), "warn": has_warn}


func _build_event_copy(snap: Dictionary) -> Dictionary:
	var kind := str(snap.get("kind", "crate"))
	var event_id := str(snap.get("id", ""))
	var uid := str(snap.get("uid", ""))
	var idx := _stable_index(event_id, 997)

	match kind:
		"birthday":
			var inst: ResidentInstance = ResidentManager.get_instance_by_uid(uid) if (ResidentManager != null and not uid.is_empty()) else null
			var nickname := inst.nickname if inst != null else "小镇居民"
			var trait_id := inst.trait_id if inst != null else "trait_chill"
			var trait_name := ResidentManager.get_trait_name(trait_id) if ResidentManager != null else ""
			var species_name := ""
			var portrait: Texture2D = null
			if inst != null and ResidentManager != null:
				var sp: SpeciesData = ResidentManager.species_catalog.get(inst.species_id) as SpeciesData
				if sp != null:
					species_name = sp.display_name
				portrait = _load_portrait(inst.species_id)
			var trait_pack: Dictionary = BIRTHDAY_TRAIT_COPY.get(trait_id, BIRTHDAY_TRAIT_COPY["trait_chill"]) as Dictionary
			var meta_parts: PackedStringArray = ["今日寿星 · %s" % nickname]
			if not species_name.is_empty():
				meta_parts.append(species_name)
			if not trait_name.is_empty():
				meta_parts.append(trait_name)
			return {
				"title": "%s 的小镇生日" % nickname,
				"meta": "  ·  ".join(meta_parts),
				"story": str(trait_pack["story"]) % nickname,
				"opt_a_title": "送鲜鱼贺寿",
				"opt_a_sub": "为「%s」送上一份鲜美生日小礼" % nickname,
				"opt_b_title": "送免费祝福",
				"opt_b_sub": "给「%s」送上温暖的生日问候（零消耗）" % nickname,
				"res_a": str(trait_pack["res_a"]) % nickname,
				"res_b": str(trait_pack["res_b"]) % nickname,
				"portrait": portrait,
				"trait_id": trait_id,
			}
		"letter":
			var letter: Dictionary = LETTER_VARIANTS[idx % LETTER_VARIANTS.size()] as Dictionary
			return {
				"title": str(letter["title"]),
				"meta": "寄件人：%s  ·  来自 %s" % [str(letter["sender"]), str(letter["origin"])],
				"story": str(letter["story"]),
				"opt_a_title": "回一张明信片",
				"opt_a_sub": "寄出港湾风景明信片给%s" % str(letter["sender"]),
				"opt_b_title": "挂上祝福签",
				"opt_b_sub": "替%s在街角祈福架挂上心愿" % str(letter["sender"]),
				"res_a": str(letter["res_a"]),
				"res_b": str(letter["res_b"]),
				"portrait": null,
				"trait_id": "",
			}
		_:
			var crate: Dictionary = CRATE_VARIANTS[idx % CRATE_VARIANTS.size()] as Dictionary
			return {
				"title": str(crate["title"]),
				"meta": str(crate["tag"]),
				"story": str(crate["story"]),
				"opt_a_title": str(crate["opt_a_title"]),
				"opt_a_sub": str(crate["opt_a_sub"]),
				"opt_b_title": str(crate["opt_b_title"]),
				"opt_b_sub": str(crate["opt_b_sub"]),
				"res_a": str(crate["res_a"]),
				"res_b": str(crate["res_b"]),
				"portrait": null,
				"trait_id": "",
			}


static func _stable_index(seed_text: String, modulo: int) -> int:
	if modulo <= 1:
		return 0
	var h: int = 2166136261
	var bytes := seed_text.to_utf8_buffer()
	for b in bytes:
		h = int((h ^ int(b)) * 16777619) & 0x7fffffff
	return h % modulo


func _load_portrait(species_id: String) -> Texture2D:
	if species_id.is_empty():
		return null
	var file := "res://assets/textures/species/%s.png" % species_id
	if ResourceLoader.exists(file):
		return load(file) as Texture2D
	if PackLoader != null and PackLoader.has_method("get_texture"):
		return PackLoader.get_texture(species_id)
	return null
