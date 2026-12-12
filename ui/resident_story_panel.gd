extends "res://ui/pocket_panel.gd"

const Stories := preload("res://core/resident_stories.gd")
const CARD := 4
var _validate: Callable
var _portrait: Texture2D
var _slot := 0
var _page := 0
var _generation := 0
var _paused := false
var _unfocused := false
var _notice: Label


func _init(validate: Callable, portrait: Texture2D) -> void:
	super("居民的故事")
	name = "ResidentStoryPanel"
	_validate = validate
	_portrait = portrait
	_slot = SaveManager.slot


func _ready() -> void:
	super()
	_turn(0, _generation)


func _exit_tree() -> void:
	_validate = Callable()
	_generation += 1
	queue_free()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_paused = true
		NOTIFICATION_APPLICATION_RESUMED:
			_paused = false
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_unfocused = true
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_unfocused = false
		NOTIFICATION_PAUSED, NOTIFICATION_VISIBILITY_CHANGED:
			pass
		_:
			return
	for btn in find_children("*", "BaseButton", true, false):
		btn.notification(Control.NOTIFICATION_SCROLL_BEGIN)


func _current(token: int) -> ResidentInstance:
	if token != _generation or _paused or _unfocused or not is_inside_tree() or not _validate.is_valid():
		return null
	return _validate.call(self).get("inst")


func request_back() -> void:
	if _page != 0:
		_turn(0, _generation)
	elif _current(_generation) != null:
		queue_free()


func _clear_page(page: int) -> void:
	_page = page
	_generation += 1
	for node in _content.get_children():
		_content.remove_child(node)
		node.queue_free()
	_scroll.scroll_vertical = 0


func _turn(page: int, token: int) -> void:
	var inst := _current(token)
	if inst == null:
		return
	var state := Stories.progress(inst)
	if state.is_empty():
		_clear_page(0)
		copy("这本故事暂时无法读取")
		return
	if page == CARD:
		if state.heard != 3:
			return
	elif page > state.heard and (page != state.heard + 1 or inst.bond_level < Stories.LEVELS[page - 1]):
		return
	_clear_page(page)
	var book: Dictionary = Stories.Books.BOOKS[state.trait_id]
	var species: SpeciesData = ResidentManager.species_catalog[inst.species_id]
	picture(_portrait, 190)
	copy("%s  ·  %s" % [species.display_name, inst.nickname], 32, LEAF)
	copy("《%s》" % book.title, 42)
	if page == 0:
		copy("好感 Lv.%d   ·   已听 %d / 3" % [inst.bond_level, state.heard], 32, LEAF)
		for chapter in range(1, 4):
			var level: int = Stories.LEVELS[chapter - 1]
			var heard: bool = chapter <= state.heard
			var label := "已听 · 重读" if heard else "待听 · 好感 Lv.%d" % level
			if chapter > state.heard + 1 and inst.bond_level >= level:
				label = "先听第%d章" % (state.heard + 1)
			var btn := button("第%d章    %s" % [chapter, label], _turn.bind(chapter, _generation), "cream" if heard else "mint")
			btn.name = "Chapter%d" % chapter
			btn.disabled = not heard and (chapter != state.heard + 1 or inst.bond_level < level)
		if state.heard == 3:
			button("重读纪念卡", _turn.bind(CARD, _generation), "gold").name = "ReadCard"
	elif page == CARD:
		copy("纪念卡  ·  %s 赠" % inst.nickname, 36, Color("#98471D"))
		copy(book.paths[state.choice][3], 39, LEAF)
		button("回到目录", _turn.bind(0, _generation)).name = "Contents"
	else:
		copy("第%d章" % page, 31, LEAF)
		copy("「%s」" % (book.opening if page == 1 else book.paths[state.choice][page - 1]), 37)
		if page <= state.heard:
			copy("当时的回应  ·  " + book.paths[state.choice][0], 32, LEAF)
			button("回到目录", _turn.bind(0, _generation)).name = "Contents"
		else:
			_notice = copy("选定后会记住你的回应" if page == 1 else "听完这一章了吗？", 31, Color("#98471D"))
			if page == 1:
				for i in 2:
					button(book.paths[i][0], _finish.bind(i, _generation), "gold" if i == 0 else "mint").name = "Choice%d" % i
			else:
				button("听完 · 收下纪念卡" if page == 3 else "听完这一章", _finish.bind(-1, _generation)).name = "Finish"


func _finish(choice: int, token: int) -> void:
	var inst := _current(token)
	if inst == null:
		return
	var error := Stories.finish(inst, _slot, _page, choice)
	if not error.is_empty():
		if Stories.progress(inst).is_empty():
			_turn(0, token)
			return
		_notice.text = error
		return
	_turn(CARD if _page == 3 else 0, token)
