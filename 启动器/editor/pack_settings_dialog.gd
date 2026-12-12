extends AcceptDialog
## 地图包设置：元数据基础字段 + 自定义状态声明（元数据 new_settings）。
##
## 自定义状态格式与内核一致：{"状态名": ["档位1", "档位2", ...]}。
## 状态名最多 6 个字，菜单里显示成「状态名：当前档位」；官方四项
## （設定音效音量 / 設定音樂音量 / 設定畫面亮度 / 簡體輔助功能）固定存在、
## 不可被自定义状态占用。
##
## 对话框只编辑副本：确认时把整份元数据通过 settings_saved(meta) 交回
## editor_shell，由它记录撤销并落盘，避免这里绕过编辑器的时间线。

signal settings_saved(meta: Dictionary)

## 与内核 GameData.OFFICIAL_SETTINGS 同名同序；改内核必须同步这里
const OFFICIAL_NAMES: Array = ['設定音效音量', '設定音樂音量', '設定畫面亮度', '簡體輔助功能']
const NAME_MAX := 6
const C_TEAL := EditorTheme.C_TEAL
const C_DANGER := EditorTheme.C_DANGER
const C_MUTED := EditorTheme.C_MUTED
const C_FAINT := EditorTheme.C_FAINT

var _meta: Dictionary = {}
var _name_edit: LineEdit
var _version_edit: LineEdit
var _author_edit: LineEdit
var _main_edit: LineEdit
var _intro_edit: TextEdit
var _rows_box: VBoxContainer
var _settings_rows: Array = []
var _status: Label

func _ready() -> void:
	title = '地图包设置'
	min_size = Vector2i(780, 640)
	theme = EditorTheme.create_theme()
	EditorTheme.style_dialog(self)
	# OK 不自动关：校验失败要把对话框留在原地给出提示
	dialog_hide_on_ok = false
	get_ok_button().text = '保存'
	confirmed.connect(_on_confirm)

	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(740, 560)
	root.add_theme_constant_override('separation', 10)
	add_child(root)

	root.add_child(CompBase.mk_label('地图包元数据', CompBase.ui_font(), 12, C_TEAL))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override('h_separation', 10)
	grid.add_theme_constant_override('v_separation', 6)
	root.add_child(grid)
	_name_edit = _field(grid, '名称')
	_version_edit = _field(grid, '版本')
	_author_edit = _field(grid, '作者')
	_main_edit = _field(grid, '入口关卡')
	grid.add_child(CompBase.mk_label('介绍', CompBase.ui_font(), 11, C_MUTED))
	_intro_edit = TextEdit.new()
	_intro_edit.custom_minimum_size = Vector2(0, 72)
	_intro_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	grid.add_child(_intro_edit)

	root.add_child(HSeparator.new())
	root.add_child(CompBase.mk_label('自定义状态（游戏中出现在 Esc 菜单「想調整狀態」里）', CompBase.ui_font(), 12, C_TEAL))
	var hint := CompBase.mk_label(
		'状态名 ≤%d 字，菜单显示为「状态名：档位」。官方四项固定存在、不可占用：%s。'
		% [NAME_MAX, ' / '.join(OFFICIAL_NAMES)],
		CompBase.ui_font(), 10, C_FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override('separation', 6)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 210)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(_rows_box)
	root.add_child(scroll)

	var add_row := Button.new()
	add_row.text = '添加状态'
	add_row.focus_mode = Control.FOCUS_NONE
	add_row.custom_minimum_size = Vector2(110, 30)
	EditorTheme.style_button(add_row, 'ghost')
	add_row.pressed.connect(func(): _add_row())
	var add_wrap := HBoxContainer.new()
	add_wrap.add_child(add_row)
	root.add_child(add_wrap)

	_status = CompBase.mk_label('', CompBase.ui_font(), 11, C_MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, 24)
	root.add_child(_status)

func _field(grid: GridContainer, label_text: String) -> LineEdit:
	grid.add_child(CompBase.mk_label(label_text, CompBase.ui_font(), 11, C_MUTED))
	var edit := LineEdit.new()
	edit.custom_minimum_size = Vector2(0, 30)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(edit)
	return edit

## 打开面板：pack_path 目前只用于缺省名称提示；meta 是 editor_shell 的副本
func open_pack(pack_path: String, meta: Dictionary) -> void:
	_meta = meta.duplicate(true)
	var fallback_name := str(pack_path).replace('\\', '/').get_file()
	_name_edit.text = str(_meta.get('name', fallback_name))
	_version_edit.text = str(_meta.get('version', ''))
	_author_edit.text = str(_meta.get('author', ''))
	_main_edit.text = str(_meta.get('main', ''))
	_intro_edit.text = str(_meta.get('intro', ''))
	for entry in _settings_rows:
		entry['row'].queue_free()
	_settings_rows.clear()
	var defs = _meta.get('new_settings', {})
	if defs is Dictionary:
		for key in defs:
			var options = defs[key]
			var parts: Array = []
			if options is Array:
				for o in options:
					parts.append(str(o))
			_add_row(str(key), ','.join(parts))
	if _settings_rows.is_empty():
		_add_row()
	_set_status('', C_MUTED)
	popup_centered()

## 一行 = 状态名输入 + 档位输入 + 删除
func _add_row(name_text := '', options_text := '') -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override('separation', 8)
	_rows_box.add_child(row)
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = '状态名（≤%d字）' % NAME_MAX
	name_edit.max_length = NAME_MAX     # Godot 按字符数截断，中文算 1 个字
	name_edit.custom_minimum_size = Vector2(150, 30)
	name_edit.text = name_text
	row.add_child(name_edit)
	var options_edit := LineEdit.new()
	options_edit.placeholder_text = '档位，用逗号分隔，如：低,中,高'
	options_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options_edit.custom_minimum_size = Vector2(300, 30)
	options_edit.text = options_text
	row.add_child(options_edit)
	var del := Button.new()
	del.text = '删除'
	del.focus_mode = Control.FOCUS_NONE
	del.custom_minimum_size = Vector2(64, 30)
	EditorTheme.style_button(del, 'ghost')
	row.add_child(del)
	var entry := {'row': row, 'name': name_edit, 'options': options_edit}
	_settings_rows.append(entry)
	del.pressed.connect(func():
		_settings_rows.erase(entry)
		row.queue_free())

func _on_confirm() -> void:
	var defs: Dictionary = {}
	var seen: Dictionary = {}
	for entry in _settings_rows:
		var name: String = entry['name'].text.strip_edges()
		var option_text: String = entry['options'].text.strip_edges()
		if name.is_empty() and option_text.is_empty():
			continue    # 整行空的当没填
		if not _validate_name(name, seen):
			return
		var options := _split_options(option_text)
		if options.is_empty():
			_set_status('状态「%s」没有填写档位' % name, C_DANGER)
			return
		seen[name] = true
		defs[name] = options
	var out := _meta.duplicate(true)
	out['name'] = _name_edit.text.strip_edges()
	out['version'] = _version_edit.text.strip_edges()
	out['author'] = _author_edit.text.strip_edges()
	out['main'] = _main_edit.text.strip_edges()
	out['intro'] = _intro_edit.text
	if defs.is_empty():
		out.erase('new_settings')    # 没自定义就不留空字典
	else:
		out['new_settings'] = defs
	settings_saved.emit(out)
	hide()

func _validate_name(name: String, seen: Dictionary) -> bool:
	if name.is_empty():
		_set_status('状态名不能为空（整行都空会被忽略）', C_DANGER)
		return false
	if name.length() > NAME_MAX:
		_set_status('状态名「%s」超过 %d 个字' % [name, NAME_MAX], C_DANGER)
		return false
	if OFFICIAL_NAMES.has(name):
		_set_status('「%s」是官方状态名，换一个' % name, C_DANGER)
		return false
	if seen.has(name):
		_set_status('状态名「%s」重复' % name, C_DANGER)
		return false
	if name.contains('：') or name.contains(':') or name.contains('\n'):
		_set_status('状态名「%s」不能含全角/半角冒号或换行' % name, C_DANGER)
		return false
	return true

## 档位分隔：半角逗号 / 全角逗号 / 顿号 / 竖线都认，空项丢掉
func _split_options(text: String) -> Array:
	var normalized := text.replace('，', ',').replace('、', ',').replace('|', ',')
	var out: Array = []
	for part in normalized.split(',', false):
		var s := str(part).strip_edges()
		if not s.is_empty():
			out.append(s)
	return out

func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override('font_color', color)
