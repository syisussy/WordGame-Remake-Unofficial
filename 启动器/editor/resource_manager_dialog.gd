extends AcceptDialog
## 外置音频、单图动画与序列帧目录的浏览 / 导入 / 删除面板。
## 行卡片直接给出「复制路径」（相对地图包的写法，可原样粘进积木参数）、
## 「打开所在文件夹」「试听 / 预览」和删除；窗口支持拖入文件导入。

signal resources_changed

const Resources = preload('res://editor/external_resources.gd')
const KIND_TABS: Array = ['se', 'bgm', 'animations', 'shaders']
const TAB_TITLES: Dictionary = {'se': '音效 · SE', 'bgm': '音乐 · BGM', 'animations': '动画 / 图片', 'shaders': '着色器 · Shader'}
const BADGE_TEXT: Dictionary = {'se': 'SE', 'bgm': 'BGM', 'animations': 'IMG', 'shaders': 'SHD'}
const BADGE_COLOR: Dictionary = {
	'se': Color('35c8c6'),
	'bgm': Color('f2d15c'),
	'animations': Color('8ad2a0'),
	'shaders': Color('c084fc'),
}

var _pack_path := ''
var _entries: Dictionary = {'se': [], 'bgm': [], 'animations': [], 'shaders': []}
var _lists: Dictionary = {}
var _empties: Dictionary = {}
var _counts: Dictionary = {}
var _tab_index: Dictionary = {}
var _tabs: TabContainer
var _search: LineEdit
var _status: Label
var _header_sub: Label

var _file_dialog: FileDialog
var _dialog_kind := 'se'
var _delete_dialog: ConfirmationDialog
var _delete_kind := ''
var _delete_entry: Dictionary = {}

var _preview_dialog: AcceptDialog
var _preview_tex: TextureRect
var _preview_name: Label
var _audio: AudioStreamPlayer
var _playing_path := ''
var _playing_button: Button

var _sizes: Dictionary = {}

func _ready() -> void:
	title = '外置资源'
	min_size = Vector2i(920, 640)
	theme = EditorTheme.create_theme()
	EditorTheme.style_dialog(self)
	get_ok_button().text = '完成'
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(880, 380)
	root.add_theme_constant_override('separation', 10)
	add_child(root)
	_build_header(root)
	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override('separation', 8)
	root.add_child(search_row)
	_search = LineEdit.new()
	_search.placeholder_text = '搜索名称或路径…'
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(300, 30)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_text): _rebuild_rows())
	search_row.add_child(_search)
	var drop_hint := CompBase.mk_label('可直接把文件拖进本窗口导入', CompBase.ui_font(), 10, EditorTheme.C_FAINT)
	search_row.add_child(drop_hint)
	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_tabs()
	root.add_child(_tabs)
	for kind in KIND_TABS:
		_build_page(kind)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override('separation', 8)
	root.add_child(footer)
	## 内置资源（中文名查找表）的入口已挪到地图控制台「外置资源」下方，
	## 不再藏在这个窗口的按钮栏里 —— 这里只留一句指路
	var builtin_hint := CompBase.mk_label('本窗口只管外置资源。内核内置资源（中文名查找表）在地图控制台「外置资源」下方单独打开，只引用、不导入。', CompBase.ui_font(), 10, EditorTheme.C_FAINT)
	builtin_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	builtin_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(builtin_hint)

	_status = CompBase.mk_label('', CompBase.ui_font(), 11, EditorTheme.C_MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, 26)
	root.add_child(_status)

	_files_ready()
	_dialogs_ready()
	_audio = AudioStreamPlayer.new()
	add_child(_audio)
	_audio.finished.connect(_on_audio_finished)
	files_dropped.connect(_on_files_dropped)

func _build_header(root: VBoxContainer) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override('separation', 12)
	root.add_child(head)
	_header_sub = CompBase.mk_label('', CompBase.ui_font(), 12, EditorTheme.C_MUTED)
	_header_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_header_sub)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var open_folder := _mini_button('打开资源目录', 'ghost')
	open_folder.tooltip_text = '在系统的文件管理器里打开当前地图包的外置资源目录'
	open_folder.pressed.connect(_open_resource_root)
	head.add_child(open_folder)
	var rescan := _mini_button('重新扫描', 'ghost')
	rescan.tooltip_text = '重新读取磁盘，刷新列表与占用大小'
	rescan.pressed.connect(_refresh)
	head.add_child(rescan)

func _style_tabs() -> void:
	_tabs.add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 6, 8))
	_tabs.add_theme_stylebox_override('tab_selected', EditorTheme.sb(EditorTheme.C_PANEL_RAISED, EditorTheme.C_TEAL, 1, 6, 8))
	_tabs.add_theme_stylebox_override('tab_unselected', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 6, 8))
	_tabs.add_theme_stylebox_override('tab_hovered', EditorTheme.sb(EditorTheme.C_PANEL_RAISED, EditorTheme.C_BORDER, 1, 6, 8))
	_tabs.add_theme_stylebox_override('tab_disabled', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 6, 8))
	_tabs.add_theme_color_override('font_selected_color', EditorTheme.C_TEXT)
	_tabs.add_theme_color_override('font_unselected_color', EditorTheme.C_MUTED)
	_tabs.add_theme_color_override('font_hovered_color', EditorTheme.C_TEXT)
	_tabs.add_theme_font_override('font', EditorTheme.ui_font())
	_tabs.add_theme_font_size_override('font_size', 12)

func _build_page(kind: String) -> void:
	var page := VBoxContainer.new()
	page.name = str(TAB_TITLES.get(kind, kind))
	page.add_theme_constant_override('separation', 8)
	_tabs.add_child(page)
	_tab_index[kind] = _tabs.get_tab_count() - 1

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override('separation', 6)
	page.add_child(bar)
	var import_text := '导入着色器…' if kind == 'shaders' else ('导入图片…' if kind == 'animations' else '导入音频…')
	var import_button := _mini_button(import_text, 'accent')
	bar.add_child(import_button)
	if kind == 'animations':
		var frames_button := _mini_button('导入序列帧文件夹…', 'default')
		frames_button.pressed.connect(_show_folder_import)
		bar.add_child(frames_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_counts[kind] = CompBase.mk_label('', CompBase.ui_font(), 10, EditorTheme.C_FAINT)
	_counts[kind].size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_counts[kind])
	var copy_all := _mini_button('复制全部路径', 'ghost')
	copy_all.tooltip_text = '把本页所有资源的相对路径复制到剪贴板（每行一条）'
	copy_all.pressed.connect(_copy_all.bind(kind))
	bar.add_child(copy_all)
	var open_dir := _mini_button('打开目录', 'ghost')
	open_dir.pressed.connect(_open_kind_dir.bind(kind))
	bar.add_child(open_dir)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override('separation', 4)
	scroll.add_child(list)
	_lists[kind] = list

	var empty := CompBase.mk_label('', CompBase.ui_font(), 12, EditorTheme.C_FAINT)
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.custom_minimum_size = Vector2(0, 56)
	empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(empty)
	_empties[kind] = empty

func _files_ready() -> void:
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = true
	_file_dialog.files_selected.connect(_on_files_selected)
	_file_dialog.dir_selected.connect(_on_animation_dir_selected)
	add_child(_file_dialog)

func _dialogs_ready() -> void:
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = '删除外置资源'
	_delete_dialog.get_ok_button().text = '删除'
	_delete_dialog.get_cancel_button().text = '取消'
	_delete_dialog.confirmed.connect(_commit_delete)
	_delete_dialog.theme = EditorTheme.create_theme()
	add_child(_delete_dialog)

	_preview_dialog = AcceptDialog.new()
	_preview_dialog.title = '图片预览'
	_preview_dialog.min_size = Vector2i(560, 460)
	_preview_dialog.theme = EditorTheme.create_theme()
	_preview_dialog.get_ok_button().text = '关闭'
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(520, 380)
	box.add_theme_constant_override('separation', 6)
	_preview_dialog.add_child(box)
	_preview_name = CompBase.mk_label('', CompBase.ui_font(), 12, EditorTheme.C_MUTED)
	_preview_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(_preview_name)
	_preview_tex = TextureRect.new()
	_preview_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_tex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_tex.custom_minimum_size = Vector2(520, 340)
	box.add_child(_preview_tex)
	add_child(_preview_dialog)

# ---------- 对外接口 ----------

func open_pack(pack_path: String) -> void:
	_pack_path = pack_path
	_refresh()
	_set_status('可复制路径直接粘进积木参数；拖入文件也能导入。', EditorTheme.C_MUTED)
	popup_centered(Vector2i(920, 392))

# ---------- 扫描与渲染 ----------

func _refresh() -> void:
	_sizes.clear()
	_entries = Resources.scan(_pack_path)
	_rebuild_rows()
	var total := 0
	var bytes := 0
	for kind in KIND_TABS:
		var entries: Array = _entries.get(kind, [])
		total += entries.size()
		for entry in entries:
			bytes += _entry_size(entry)
	var pack_label := _pack_path.get_file() if _pack_path != '' else '未打开地图包'
	_header_sub.text = '%s · 外置资源 %d 项 · %s' % [pack_label, total, _fmt_size(bytes)]

func _rebuild_rows() -> void:
	var filter := _search.text.strip_edges().to_lower() if _search != null else ''
	for kind in KIND_TABS:
		var list: VBoxContainer = _lists[kind]
		var empty: Label = _empties[kind]
		for child in list.get_children():
			if child != empty:
				child.queue_free()
		var entries: Array = _entries.get(kind, [])
		var shown := 0
		for entry in entries:
			if filter != '' and not _matches(entry, filter):
				continue
			list.add_child(_make_row(kind, entry))
			shown += 1
		var total: int = entries.size()
		_tabs.set_tab_title(int(_tab_index[kind]), '%s · %d' % [TAB_TITLES[kind], total])
		_counts[kind].visible = filter != ''
		_counts[kind].text = '筛选 %d / %d' % [shown, total]
		empty.visible = shown == 0
		if shown == 0:
			empty.text = '没有匹配「%s」的资源' % filter if filter != '' else _empty_text(kind)

func _matches(entry: Dictionary, filter: String) -> bool:
	return str(entry.get('name', '')).to_lower().contains(filter) \
		or str(entry.get('path', '')).to_lower().contains(filter)

func _empty_text(kind: String) -> String:
	match kind:
		'se': return '还没有音效。点「导入音频…」或把 wav / ogg / mp3 拖进窗口。'
		'bgm': return '还没有外置音乐。点「导入音频…」或把文件拖进窗口。'
		'animations': return '还没有图片。可导入单张图片，或整目录导入序列帧。'
		'shaders': return '还没有着色器。点「导入着色器…」或把 .gdshader 文件拖进窗口。'
	return '暂无资源。'

func _make_row(kind: String, entry: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override('panel', _row_style(false))
	card.mouse_entered.connect(func(): card.add_theme_stylebox_override('panel', _row_style(true)))
	card.mouse_exited.connect(func(): card.add_theme_stylebox_override('panel', _row_style(false)))
	card.gui_input.connect(_on_row_input.bind(kind, entry))
	card.tooltip_text = '%s\n双击复制路径' % str(entry.get('absolute_path', ''))

	var row := HBoxContainer.new()
	row.add_theme_constant_override('separation', 10)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(row)

	var badge := PanelContainer.new()
	var badge_box := EditorTheme.sb(_badge_bg(kind), Color(0, 0, 0, 0), 0, 4, 4)
	badge.add_theme_stylebox_override('panel', badge_box)
	badge.custom_minimum_size = Vector2(46, 0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var badge_text := CompBase.mk_label(str(BADGE_TEXT.get(kind, '?')), EditorTheme.ui_font(), 10, BADGE_COLOR[kind])
	badge_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(badge_text)
	row.add_child(badge)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override('separation', 1)
	info.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(info)
	var name_label := CompBase.mk_label(_display_name(kind, entry), EditorTheme.ui_font(), 13, EditorTheme.C_TEXT)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	info.add_child(name_label)
	var path_label := CompBase.mk_label(str(entry.get('path', '')), EditorTheme.ui_font(), 10, EditorTheme.C_FAINT)
	path_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	path_label.mouse_filter = Control.MOUSE_FILTER_PASS
	info.add_child(path_label)

	var meta := HBoxContainer.new()
	meta.add_theme_constant_override('separation', 4)
	row.add_child(meta)
	var size_text := _entry_size_text(entry)
	if size_text != '':
		var size_label := CompBase.mk_label(size_text, EditorTheme.ui_font(), 10, EditorTheme.C_MUTED)
		size_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meta.add_child(size_label)

	var copy := _mini_button('复制路径', 'ghost')
	copy.add_theme_color_override('font_color', EditorTheme.C_TEAL)
	copy.add_theme_color_override('font_hover_color', Color('7fe4e2'))
	copy.tooltip_text = '复制「%s」，可直接粘贴到指令的路径参数' % str(entry.get('path', ''))
	copy.pressed.connect(_copy_path.bind(kind, entry))
	row.add_child(copy)
	var reveal := _mini_button('定位', 'ghost')
	reveal.tooltip_text = '在文件管理器中显示该文件或文件夹'
	reveal.pressed.connect(_reveal.bind(entry))
	row.add_child(reveal)
	if kind == 'animations':
		var preview := _mini_button('预览', 'ghost')
		preview.pressed.connect(_preview_image.bind(kind, entry))
		row.add_child(preview)
	elif kind == 'shaders':
		var view := _mini_button('查看', 'ghost')
		view.tooltip_text = '用系统默认程序打开着色器源码'
		view.pressed.connect(_open_source.bind(entry))
		row.add_child(view)
	else:
		var play := _mini_button('试听', 'ghost')
		play.toggle_mode = false
		play.pressed.connect(_toggle_audio.bind(kind, entry, play))
		row.add_child(play)
	var del := _mini_button('删除', 'ghost')
	del.add_theme_color_override('font_color', EditorTheme.C_DANGER)
	del.add_theme_color_override('font_hover_color', Color('ffb0b0'))
	del.pressed.connect(_request_delete.bind(kind, entry))
	row.add_child(del)
	return card


## 用系统默认程序打开着色器源码（Windows 记事本 / macOS 文本编辑 / 编辑器）
func _open_source(entry: Dictionary) -> void:
	var abs := str(entry.get('absolute_path', ''))
	if abs != '':
		OS.shell_open(abs)


func _row_style(hovered: bool) -> StyleBoxFlat:
	var bg := Color('22323c') if hovered else EditorTheme.C_PANEL_RAISED
	var border := EditorTheme.C_TEAL_HOVER if hovered else EditorTheme.C_BORDER_SOFT
	return EditorTheme.sb(bg, border, 1, 5, 6)

func _badge_bg(kind: String) -> Color:
	var c: Color = BADGE_COLOR.get(kind, Color.WHITE)
	return Color(c.r, c.g, c.b, 0.22)

func _display_name(kind: String, entry: Dictionary) -> String:
	var name := str(entry.get('name', ''))
	if kind == 'shaders':
		return name + '.gdshader' if not name.ends_with('.gdshader') else name
	if kind != 'animations':
		return name
	if str(entry.get('kind', '')) == 'sequence':
		return '%s（序列帧 · %d 帧）' % [name, int(entry.get('frames', 0))]
	return name + '（单张图片）'

func _on_row_input(event: InputEvent, kind: String, entry: Dictionary) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
		_copy_path(kind, entry)

# ---------- 路径相关 ----------

func _copy_path(kind: String, entry: Dictionary) -> void:
	var path := str(entry.get('path', ''))
	DisplayServer.clipboard_set(path)
	var hint := '已复制「%s」，可直接粘贴为指令路径' % path
	if kind == 'animations' and str(entry.get('kind', '')) == 'sequence':
		hint = '已复制序列帧目录「%s」，指令里传它即整段播放' % path
	_set_status(hint, EditorTheme.C_TEAL)

func _copy_all(kind: String) -> void:
	var lines: PackedStringArray = []
	var filter := _search.text.strip_edges().to_lower() if _search != null else ''
	for entry in _entries.get(kind, []):
		if filter == '' or _matches(entry, filter):
			lines.append(str(entry.get('path', '')))
	if lines.is_empty():
		_set_status('本页没有可复制的路径。', EditorTheme.C_YELLOW)
		return
	DisplayServer.clipboard_set('\n'.join(lines))
	_set_status('已复制 %d 条路径（每行一条）' % lines.size(), EditorTheme.C_TEAL)

func _open_resource_root() -> void:
	if _pack_path == '':
		return
	var dir := _pack_path.path_join('外置资源')
	DirAccess.make_dir_recursive_absolute(dir)
	OS.shell_show_in_file_manager(dir)

func _open_kind_dir(kind: String) -> void:
	if _pack_path == '':
		return
	var dir := Resources.kind_root(_pack_path, kind)
	DirAccess.make_dir_recursive_absolute(dir)
	OS.shell_show_in_file_manager(dir)

func _reveal(entry: Dictionary) -> void:
	var abs := str(entry.get('absolute_path', ''))
	if abs != '':
		OS.shell_show_in_file_manager(abs)

# ---------- 大小 ----------

func _entry_size(entry: Dictionary) -> int:
	var abs := str(entry.get('absolute_path', ''))
	if abs.is_empty():
		return 0
	if _sizes.has(abs):
		return int(_sizes[abs])
	var total := 0
	if str(entry.get('kind', '')) == 'sequence':
		var dir := DirAccess.open(abs)
		if dir != null:
			dir.list_dir_begin()
			var f := dir.get_next()
			while f != '':
				if not dir.current_is_dir():
					total += _file_size(abs.path_join(f))
				f = dir.get_next()
			dir.list_dir_end()
	else:
		total = _file_size(abs)
	_sizes[abs] = total
	return total

func _file_size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return 0
	var length := file.get_length()
	file.close()
	return length

func _entry_size_text(entry: Dictionary) -> String:
	return _fmt_size(_entry_size(entry))

static func _fmt_size(bytes: int) -> String:
	if bytes >= 1048576:
		return '%.1f MB' % (bytes / 1048576.0)
	if bytes >= 1024:
		return '%.0f KB' % (bytes / 1024.0)
	return '%d B' % bytes

# ---------- 音频试听 ----------

func _toggle_audio(_kind: String, entry: Dictionary, button: Button) -> void:
	var abs := str(entry.get('absolute_path', ''))
	if abs == '':
		return
	if _playing_path == abs and _audio.playing:
		_stop_audio()
		return
	var stream := _load_audio(abs)
	if stream == null:
		_set_status('无法读取音频：' + abs.get_file(), EditorTheme.C_DANGER)
		return
	_stop_audio()
	_audio.stream = stream
	_audio.play()
	_playing_path = abs
	_playing_button = button
	button.text = '停止'
	button.add_theme_color_override('font_color', EditorTheme.C_TEAL)
	_set_status('试听中：' + abs.get_file(), EditorTheme.C_MUTED)

func _stop_audio() -> void:
	if _audio != null and _audio.playing:
		_audio.stop()
	if _playing_button != null and is_instance_valid(_playing_button):
		_playing_button.text = '试听'
		_playing_button.remove_theme_color_override('font_color')
	_playing_button = null
	_playing_path = ''

func _on_audio_finished() -> void:
	_stop_audio()

func _load_audio(path: String) -> AudioStream:
	match path.get_extension().to_lower():
		'ogg':
			return AudioStreamOggVorbis.load_from_file(path)
		'mp3':
			return AudioStreamMP3.load_from_file(path)
		'wav':
			return AudioStreamWAV.load_from_file(path)
	return null

# ---------- 图片预览 ----------

func _preview_image(kind: String, entry: Dictionary) -> void:
	var path := _preview_source(entry)
	if path == '':
		_set_status('找不到可预览的图片。', EditorTheme.C_YELLOW)
		return
	var img := Image.load_from_file(path)
	if img == null:
		_set_status('无法读取图片：' + path.get_file(), EditorTheme.C_DANGER)
		return
	_preview_tex.texture = ImageTexture.create_from_image(img)
	_preview_name.text = '%s  ·  %d × %d  ·  %s' % [
		str(entry.get('name', '')), img.get_width(), img.get_height(), _fmt_size(_entry_size(entry))
	]
	_preview_dialog.title = '图片预览 · ' + str(BADGE_TEXT.get(kind, ''))
	_preview_dialog.popup_centered(Vector2i(600, 500))

func _preview_source(entry: Dictionary) -> String:
	var abs := str(entry.get('absolute_path', ''))
	if str(entry.get('kind', '')) != 'sequence':
		return abs
	var frames := _list_frames(abs)
	return frames[0] if not frames.is_empty() else ''

func _list_frames(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != '':
		if not dir.current_is_dir() and f.get_extension().to_lower() in Resources.IMAGE_EXTENSIONS:
			out.append(dir_path.path_join(f))
		f = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out

# ---------- 导入 ----------

func _show_file_import(kind: String) -> void:
	_dialog_kind = kind
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	match kind:
		'animations':
			_file_dialog.title = '选择要导入的图片'
			_file_dialog.filters = PackedStringArray(['*.png,*.jpg,*.jpeg,*.webp ; 图片文件'])
		'shaders':
			_file_dialog.title = '选择要导入的着色器'
			_file_dialog.filters = PackedStringArray(['*.gdshader ; 着色器文件'])
		_:
			_file_dialog.title = '选择要导入的音频'
			_file_dialog.filters = PackedStringArray(['*.wav,*.ogg,*.mp3 ; 音频文件'])
	_file_dialog.popup_centered_ratio(0.8)

func _show_folder_import() -> void:
	_dialog_kind = 'animations'
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_file_dialog.title = '选择序列帧文件夹（直接子图片按文件名排序）'
	_file_dialog.filters = PackedStringArray()
	_file_dialog.popup_centered_ratio(0.8)

func _on_files_selected(paths: PackedStringArray) -> void:
	var result := Resources.import_files(_pack_path, _dialog_kind, paths)
	_after_import(result)

func _on_animation_dir_selected(path: String) -> void:
	var result := Resources.import_animation_folder(_pack_path, path)
	_after_import(result)

func _on_files_dropped(files: PackedStringArray) -> void:
	if _pack_path == '' or files.is_empty():
		return
	var audio: Array[String] = []
	var images: Array[String] = []
	var shaders: Array[String] = []
	var dirs: Array[String] = []
	for path in files:
		if DirAccess.dir_exists_absolute(path):
			dirs.append(path)
		elif path.get_extension().to_lower() in Resources.AUDIO_EXTENSIONS:
			audio.append(path)
		elif path.get_extension().to_lower() in Resources.SHADER_EXTENSIONS:
			shaders.append(path)
		elif path.get_extension().to_lower() in Resources.IMAGE_EXTENSIONS:
			images.append(path)
	var messages: Array[String] = []
	if not audio.is_empty():
		var kind := 'bgm' if _current_kind() == 'bgm' else 'se'
		var result := Resources.import_files(_pack_path, kind, PackedStringArray(audio))
		messages.append(_summarize(result, '音频'))
	if not shaders.is_empty():
		var result := Resources.import_files(_pack_path, 'shaders', PackedStringArray(shaders))
		messages.append(_summarize(result, '着色器'))
	if not images.is_empty():
		var result := Resources.import_files(_pack_path, 'animations', PackedStringArray(images))
		messages.append(_summarize(result, '图片'))
	if not dirs.is_empty():
		var result := Resources.import_animation_folder(_pack_path, dirs[0])
		messages.append(_summarize(result, '序列帧'))
	_refresh()
	if not messages.is_empty():
		_set_status(' / '.join(messages), EditorTheme.C_TEAL)
		resources_changed.emit()

func _summarize(result: Dictionary, label: String) -> String:
	var imported: Array = result.get('imported', [])
	var errors: Array = result.get('errors', [])
	if not errors.is_empty() and imported.is_empty():
		return '%s导入失败：%s' % [label, str(errors[0])]
	var text := '%s %d 个' % [label, imported.size()]
	if not errors.is_empty():
		text += '（%d 个失败）' % errors.size()
	return text

func _current_kind() -> String:
	var idx := _tabs.current_tab
	for kind in KIND_TABS:
		if int(_tab_index.get(kind, -1)) == idx:
			return kind
	return 'se'

func _after_import(result: Dictionary) -> void:
	var imported: Array = result.get('imported', [])
	var errors: Array = result.get('errors', [])
	var message := '已导入 %d 个文件。' % imported.size()
	if not errors.is_empty():
		message += '\n' + '\n'.join(errors.slice(0, mini(errors.size(), 3)))
	_set_status(message, EditorTheme.C_TEAL if errors.is_empty() and not imported.is_empty() else EditorTheme.C_YELLOW)
	_refresh()
	if not imported.is_empty():
		resources_changed.emit()

# ---------- 删除 ----------

func _request_delete(kind: String, entry: Dictionary) -> void:
	_delete_kind = kind
	_delete_entry = entry
	var kind_text := '序列帧文件夹及其中的全部帧图' if str(entry.get('kind', '')) == 'sequence' else '资源文件'
	_delete_dialog.dialog_text = '确定删除%s「%s」？\n磁盘文件会被移除，且无法在编辑器内撤销。' % [kind_text, str(entry.get('name', ''))]
	_delete_dialog.popup_centered(Vector2i(460, 170))

func _commit_delete() -> void:
	var result := Resources.delete_entry(_pack_path, _delete_kind, _delete_entry)
	if bool(result.get('ok', false)):
		_set_status('已删除外置资源。请检查仍引用它的行为积木。', EditorTheme.C_YELLOW)
		resources_changed.emit()
	else:
		_set_status('删除失败：' + str(result.get('error', '未知错误')), EditorTheme.C_DANGER)
	_delete_kind = ''
	_delete_entry = {}
	_refresh()

# ---------- 杂项 ----------

func _mini_button(text: String, style: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 26)
	EditorTheme.style_button(button, style)
	button.add_theme_font_size_override('font_size', 10)
	return button

func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override('font_color', color)
