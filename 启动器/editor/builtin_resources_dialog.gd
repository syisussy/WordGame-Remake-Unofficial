extends AcceptDialog
## 内核内置资源浏览器：只读中文查找表 + 复制中文名 + 试听。
## play_se / play_bgm / play_animation 吃的就是这个中文名，
## 路径（sounds/se 下的文件）只是给它找个实体，填进脚本的永远不是路径。

const Builtin = preload('res://editor/builtin_resources.gd')

const KIND_TABS: Array = ['se', 'bgm', 'animations']
const TAB_TITLES: Dictionary = {'se': '音效 · play_se', 'bgm': '音乐 · play_bgm', 'animations': '动画 · play_animation'}
const ID_HINTS: Dictionary = {
	'se': 'play_se 的第一个参数填这个中文名',
	'bgm': 'play_bgm 的第一个参数填这个中文名',
	'animations': 'play_animation 的第二个参数填这个中文名',
}
const EMPTY_HINT := 'play_se / play_bgm / play_animation 填的是下面的中文名；路径只用于试听，不要抄进脚本。'

var _data: Dictionary = {}
var _project_root := ''
var _parsed_from_kernel := false
var _tabs: TabContainer
var _lists: Dictionary = {}
var _tab_index: Dictionary = {}
var _search: LineEdit
var _details: Label
var _copy_button: Button
var _play_button: Button
var _status: Label
var _source_label: Label
var _audio: AudioStreamPlayer
var _playing_id := ''

func _ready() -> void:
	title = '内核内置资源'
	min_size = Vector2i(920, 600)
	theme = EditorTheme.create_theme()
	EditorTheme.style_dialog(self)
	get_ok_button().text = '关闭'

	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(880, 460)
	root.add_theme_constant_override('separation', 9)
	add_child(root)

	var head := HBoxContainer.new()
	head.add_theme_constant_override('separation', 10)
	root.add_child(head)
	_source_label = CompBase.mk_label('', CompBase.ui_font(), 11, EditorTheme.C_MUTED)
	_source_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_source_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_source_label)
	var rescan := _mini_button('重新扫描', 'ghost')
	rescan.tooltip_text = '重新读取内核的中文查找表'
	rescan.pressed.connect(_reload)
	head.add_child(rescan)

	_search = LineEdit.new()
	_search.placeholder_text = '搜索中文名或背后的文件…'
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0, 30)
	_search.text_changed.connect(func(_t): _fill_current())
	root.add_child(_search)

	var hint := CompBase.mk_label(EMPTY_HINT, CompBase.ui_font(), 10, EditorTheme.C_FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_tabs()
	_tabs.tab_changed.connect(_on_tab_changed)
	root.add_child(_tabs)
	for kind in KIND_TABS:
		_build_page(kind)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override('separation', 6)
	root.add_child(bar)
	_details = CompBase.mk_label('', CompBase.ui_font(), 11, EditorTheme.C_MUTED)
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(_details)
	_play_button = _mini_button('试听', 'ghost')
	_play_button.disabled = true
	_play_button.pressed.connect(_toggle_audio)
	bar.add_child(_play_button)
	_copy_button = _mini_button('复制中文名', 'accent')
	_copy_button.disabled = true
	_copy_button.pressed.connect(_copy_selected)
	bar.add_child(_copy_button)
	var copy_all := _mini_button('复制全部', 'ghost')
	copy_all.pressed.connect(_copy_all)
	bar.add_child(copy_all)

	_status = CompBase.mk_label('', CompBase.ui_font(), 11, EditorTheme.C_MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, 22)
	root.add_child(_status)

	_audio = AudioStreamPlayer.new()
	add_child(_audio)
	_audio.finished.connect(_stop_audio)

func _style_tabs() -> void:
	_tabs.add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 6, 8))
	_tabs.add_theme_stylebox_override('tab_selected', EditorTheme.sb(EditorTheme.C_PANEL_RAISED, EditorTheme.C_TEAL, 1, 6, 8))
	_tabs.add_theme_stylebox_override('tab_unselected', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 6, 8))
	_tabs.add_theme_stylebox_override('tab_hovered', EditorTheme.sb(EditorTheme.C_PANEL_RAISED, EditorTheme.C_BORDER, 1, 6, 8))
	_tabs.add_theme_color_override('font_selected_color', EditorTheme.C_TEXT)
	_tabs.add_theme_color_override('font_unselected_color', EditorTheme.C_MUTED)
	_tabs.add_theme_color_override('font_hovered_color', EditorTheme.C_TEXT)
	_tabs.add_theme_font_override('font', EditorTheme.ui_font())
	_tabs.add_theme_font_size_override('font_size', 12)

func _build_page(kind: String) -> void:
	var page := VBoxContainer.new()
	page.name = str(TAB_TITLES.get(kind, kind))
	page.add_theme_constant_override('separation', 6)
	_tabs.add_child(page)
	_tab_index[kind] = _tabs.get_tab_count() - 1
	var hint := CompBase.mk_label(str(ID_HINTS.get(kind, '')), CompBase.ui_font(), 10, EditorTheme.C_FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(hint)
	var list := ItemList.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.allow_reselect = true
	list.add_theme_font_override('font', CompBase.ui_font())
	list.add_theme_font_size_override('font_size', 12)
	list.item_selected.connect(_on_item_selected.bind(kind))
	list.item_activated.connect(func(_i): _copy_selected())
	page.add_child(list)
	_lists[kind] = list

# ---------- 打开 / 载入 ----------

func open_browser() -> void:
	_reload()
	# AcceptDialog 在这套 150% 缩放下会被内容最小尺寸撑到整屏，按钮挤出可见区；
	# 弹一次后等布局完成再钉尺寸并重新居中（同资源管理窗的修法）
	popup_centered(Vector2i(920, 660))
	await get_tree().process_frame
	_pin_size()

func _reload() -> void:
	_project_root = _launcher_project()
	_data = Builtin.collect(_project_root, true)
	_parsed_from_kernel = Builtin.game_data_path(_project_root) != ''
	if _parsed_from_kernel:
		_source_label.text = '来源：内核中文查找表 · global_singleton/game_data.gd'
	else:
		_source_label.text = '来源：随启动器附带的中文查找表快照（未找到内核项目，无法试听）'
	for kind in KIND_TABS:
		_fill(kind)
	_set_status('选中后复制中文名；音效 / 音乐可试听。', EditorTheme.C_MUTED)

## 钉死窗口尺寸并居中。这里必须走 popup_centered 的逻辑坐标；
## 不能用 DisplayServer.window_get_size()（物理像素），否则 150% 缩放下会偏移。
func _pin_size() -> void:
	var target := Vector2i(920, 660)
	size = target
	popup_centered(target)

func _launcher_project() -> String:
	var launcher := get_node_or_null('/root/Launcher')
	if launcher == null:
		return ''
	return str(launcher.get('game_project')).strip_edges().replace('\\', '/')

# ---------- 列表 ----------

func _fill(kind: String) -> void:
	var list: ItemList = _lists[kind]
	list.clear()
	var filter := _search.text.strip_edges().to_lower()
	var entries: Array = _entries_for(kind)
	var shown := 0
	for entry in entries:
		if not _matches(entry, filter):
			continue
		var idx := list.add_item(_row_text(entry))
		list.set_item_metadata(idx, entry)
		list.set_item_tooltip(idx, _tooltip_for(kind, entry))
		shown += 1
	_tabs.set_tab_title(int(_tab_index[kind]), '%s · %d' % [TAB_TITLES[kind], entries.size()])
	if shown == 0:
		var empty_idx := list.add_item('（没有匹配项）' if filter != '' else '（查找表为空）')
		list.set_item_disabled(empty_idx, true)
	_reset_selection()

func _fill_current() -> void:
	_fill(_current_kind())

func _entries_for(kind: String) -> Array:
	var rows = _data.get(kind, [])
	return rows if rows is Array else []

## 列表只列中文名：路径不是填进脚本的东西，放 tooltip / 详情栏里就够
func _row_text(entry: Dictionary) -> String:
	return str(entry.get('id', ''))

func _entry_path(kind: String, entry: Dictionary) -> String:
	if kind == 'animations':
		return str(entry.get('target', ''))
	var rel := str(entry.get('path', ''))
	return (Builtin.SE_REL if kind == 'se' else Builtin.BGM_REL).path_join(rel)

func _matches(entry: Dictionary, filter: String) -> bool:
	if filter == '':
		return true
	if str(entry.get('id', '')).to_lower().contains(filter):
		return true
	return str(entry.get('path', '')).to_lower().contains(filter)

func _tooltip_for(kind: String, entry: Dictionary) -> String:
	var lines: PackedStringArray = []
	if kind == 'animations':
		lines.append('%s → %s' % [str(entry.get('id', '')), str(entry.get('target', ''))])
	else:
		lines.append(_entry_path(kind, entry))
		lines.append(_kind_text(entry))
	lines.append('双击复制中文名')
	return '\n'.join(lines)

func _kind_text(entry: Dictionary) -> String:
	if bool(entry.get('dir', false)):
		var files = entry.get('files', [])
		var count: int = (files as Array).size() if files is Array else 0
		if count > 0:
			return '文件夹 · 随机播 %d 条' % count
		return '文件夹 · 未找到音频文件'
	var absolute := str(entry.get('absolute_path', ''))
	if absolute != '':
		return '单文件'
	return '单文件 · 未找到音频文件'

func _on_tab_changed(_index: int) -> void:
	_reset_selection()
	# 切页内容最小尺寸会变，窗口会被重新撑高 —— 等布局完钉回来
	await get_tree().process_frame
	_pin_size()

func _reset_selection() -> void:
	_stop_audio()
	# 建页时 TabContainer 会先发一次 tab_changed，此时底部控件还没建出来
	if _details == null:
		return
	_details.text = ''
	_copy_button.disabled = true
	_play_button.disabled = true

func _current_kind() -> String:
	var idx := _tabs.current_tab
	for kind in KIND_TABS:
		if int(_tab_index.get(kind, -1)) == idx:
			return kind
	return 'se'

func _on_item_selected(_index: int, kind: String) -> void:
	var entry := _selected_entry(kind)
	if entry.is_empty():
		_copy_button.disabled = true
		_play_button.disabled = true
		_details.text = ''
		return
	var id := str(entry.get('id', ''))
	if kind == 'animations':
		_details.text = '%s   →   %s' % [id, str(entry.get('target', ''))]
		_copy_button.disabled = false
		_play_button.disabled = true
		return
	_details.text = '%s   ·   %s   ·   %s' % [id, _kind_text(entry), _entry_path(kind, entry)]
	_copy_button.disabled = false
	_play_button.disabled = Builtin.audio_file(entry) == ''

func _selected_entry(kind: String) -> Dictionary:
	var list: ItemList = _lists.get(kind, null)
	if list == null:
		return {}
	var selected := list.get_selected_items()
	if selected.is_empty():
		return {}
	var data = list.get_item_metadata(selected[0])
	return data if data is Dictionary else {}

# ---------- 操作 ----------

func _copy_selected() -> void:
	var kind := _current_kind()
	var entry := _selected_entry(kind)
	if entry.is_empty():
		return
	var id := str(entry.get('id', ''))
	DisplayServer.clipboard_set(id)
	_set_status('已复制「%s」—— %s' % [id, str(ID_HINTS.get(kind, ''))], EditorTheme.C_TEAL)

func _copy_all() -> void:
	var kind := _current_kind()
	var filter := _search.text.strip_edges().to_lower()
	var lines: PackedStringArray = []
	for entry in _entries_for(kind):
		if not _matches(entry, filter):
			continue
		lines.append(str(entry.get('id', '')))
	if lines.is_empty():
		_set_status('没有可复制的中文名。', EditorTheme.C_YELLOW)
		return
	DisplayServer.clipboard_set('\n'.join(lines))
	_set_status('已复制 %d 个中文名（每行一条）' % lines.size(), EditorTheme.C_TEAL)

func _toggle_audio() -> void:
	var kind := _current_kind()
	var entry := _selected_entry(kind)
	if entry.is_empty():
		return
	var id := str(entry.get('id', ''))
	if _playing_id == id and _audio.playing:
		_stop_audio()
		return
	var path := Builtin.audio_file(entry)
	if path == '':
		_set_status('找不到音频文件：请先在启动器设置里填「游戏项目路径」', EditorTheme.C_DANGER)
		return
	var stream := Builtin.load_audio(path)
	if stream == null:
		_set_status('无法读取音频：' + path.get_file(), EditorTheme.C_DANGER)
		return
	_stop_audio()
	_audio.stream = stream
	_audio.play()
	_playing_id = id
	_play_button.text = '停止'
	_play_button.add_theme_color_override('font_color', EditorTheme.C_TEAL)
	_set_status('试听中：%s（%s）' % [id, path.get_file()], EditorTheme.C_MUTED)

func _stop_audio() -> void:
	if _audio != null and _audio.playing:
		_audio.stop()
	_playing_id = ''
	if _play_button != null and is_instance_valid(_play_button):
		_play_button.text = '试听'
		_play_button.remove_theme_color_override('font_color')

# ---------- 杂项 ----------

func _mini_button(text: String, style: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 28)
	EditorTheme.style_button(button, style)
	button.add_theme_font_size_override('font_size', 11)
	return button

func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override('font_color', color)
