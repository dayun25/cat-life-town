extends Control

## 蓬松洗护屋完整玩法控制器（打湿 → 搓泡泡 → 冲净 → 吹蓬松抖毛 → 戴配饰收编新猫入住小镇）

var _context: MiniGameContext
var _stray_species: SpeciesData
var _finished_rescue: bool = false

@onready var _stage: Control = $RootVBox/StagePanel/GroomingStage
@onready var _status_label: Label = $RootVBox/TopBar/StatusLabel
@onready var _clean_bar: ProgressBar = $RootVBox/MeterRow/CleanBar
@onready var _fluff_bar: ProgressBar = $RootVBox/MeterRow/FluffBar
@onready var _tip_label: Label = $RootVBox/TipLabel
@onready var _step_row: HBoxContainer = $RootVBox/BottomStack/StepRow
@onready var _acc_row: HBoxContainer = $RootVBox/BottomStack/AccessoryRow
@onready var _adopt_btn: Button = $RootVBox/BottomStack/AdoptBtn
@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, $RootVBox.offset_left, $RootVBox.offset_top, $RootVBox.offset_right, $RootVBox.offset_bottom)
	_back_btn.pressed.connect(_on_back_pressed)
	_stage.progress_updated.connect(_on_progress_updated)
	_stage.stage_completed.connect(_on_stage_completed)

	$RootVBox/BottomStack/AccessoryRow/BowBtn.pressed.connect(func(): _pick_accessory("bow", "红领结"))
	$RootVBox/BottomStack/AccessoryRow/BellBtn.pressed.connect(func(): _pick_accessory("bell", "金铃铛"))
	$RootVBox/BottomStack/AccessoryRow/FlowerBtn.pressed.connect(func(): _pick_accessory("flower", "小花瓣"))
	_adopt_btn.pressed.connect(_on_adopt_confirmed)

	StorybookUI.style_cta_button(_back_btn, "wood", 16)
	StorybookUI.style_cta_button($RootVBox/BottomStack/AccessoryRow/BowBtn, "coral", 18)
	StorybookUI.style_cta_button($RootVBox/BottomStack/AccessoryRow/BellBtn, "gold", 18)
	StorybookUI.style_cta_button($RootVBox/BottomStack/AccessoryRow/FlowerBtn, "mint", 18)
	StorybookUI.style_cta_button(_adopt_btn, "mint", 20)
	_adopt_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_cat_paw.png", 42)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_finished_rescue = false
	var stray_id: String = ""
	if ctx != null and ctx.target_species_id != "" and ResidentManager.species_catalog.has(ctx.target_species_id):
		stray_id = ctx.target_species_id
	else:
		stray_id = ResidentManager.pick_next_stray_species_id()
	_stray_species = ResidentManager.species_catalog.get(stray_id) as SpeciesData
	_stage.setup_stray(_stray_species)

	_step_row.visible = true
	_acc_row.visible = false
	_adopt_btn.visible = false

	var cname := _stray_species.display_name if _stray_species else "流浪小猫"
	_status_label.text = "蓬松洗护屋  |  正在救助脏兮兮的「%s」" % cname
	_tip_label.text = "步骤 1/4：在「%s」身上拖动花洒，把毛发打湿吧~" % cname
	_highlight_step(0)


func _on_progress_updated(clean_pct: float, fluff_pct: float) -> void:
	_clean_bar.value = clean_pct * 100.0
	_fluff_bar.value = fluff_pct * 100.0


func _on_stage_completed(finished_stage_idx: int) -> void:
	match finished_stage_idx:
		0:
			_tip_label.text = "步骤 2/4：涂上香波！来回揉搓出满屏白泡泡~"
			_highlight_step(1)
		1:
			_tip_label.text = "步骤 3/4：拖动花洒冲走所有泡泡和泥点！"
			_highlight_step(2)
		2:
			_tip_label.text = "步骤 4/4：按住吹风机扫过全身，把小猫吹成圆滚滚大毛球！"
			_highlight_step(3)
		3:
			_step_row.visible = false
			_acc_row.visible = true
			_tip_label.text = "蓬松闪亮！选一件免费小配饰送给它吧~"


func _pick_accessory(acc_id: String, acc_cn: String) -> void:
	AudioManager.play_sfx("cat_happy", -1.0, 0.06)
	AudioManager.play_sfx("stage_sparkle", -2.0, 0.03)
	_stage.set_accessory(acc_id)
	_acc_row.visible = false
	_adopt_btn.visible = true
	_finished_rescue = true
	var cname := _stray_species.display_name if _stray_species else "小猫"
	_tip_label.text = "「%s」戴上%s后超级开心，决定留在你的猫咪小镇啦！" % [cname, acc_cn]


func _on_adopt_confirmed() -> void:
	AudioManager.play_sfx("coin_earn", -1.5, 0.04)
	var res := MiniGameResult.new()
	res.building_id = "shop_grooming"
	res.completed = true
	res.stars = 3
	res.coins_earned = 80
	res.rescued_species_id = _stray_species.species_id if _stray_species else "cat_orange"
	res.fever_duration_sec = 45.0
	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	if _finished_rescue:
		_on_adopt_confirmed()
		return
	var res := MiniGameResult.new()
	res.building_id = "shop_grooming"
	res.completed = false
	MiniGameBridge.finish_minigame(res)
	queue_free()


func _highlight_step(active_idx: int) -> void:
	for i in range(_step_row.get_child_count()):
		var lbl := _step_row.get_child(i) as Label
		if lbl == null:
			continue
		if i == active_idx:
			lbl.add_theme_color_override("font_color", Color("#D94E28"))
		elif i < active_idx:
			lbl.add_theme_color_override("font_color", Color("#4C9A6A"))
		else:
			lbl.add_theme_color_override("font_color", Color("#8C7A6B"))
