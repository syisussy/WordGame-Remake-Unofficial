extends CanvasLayer
## 编辑器顶栏菜单系统（editor_shell.tscn 根脚本）。
##
## 顶栏四个按钮 → 点击弹出 Godot 编辑器样式下拉菜单：
##   深色面板 / 白字菜单项 / 右侧灰色快捷键 / 细分隔线 / 禁用项变灰 /
##   悬停蓝灰高亮 / 子菜单右箭头 / 顶栏标题打开态 / 悬停切换菜单 / 点外部关闭。
##
## 菜单条目全部集中在 MENUS 常量表，增删只改这一张表。
## 接线的项 on=true 并在 _do_action 里补分支；依赖检查器 / 数据层、
## 目前尚未实现的项以 on=false 禁用态呈现（与 Godot 菜单一致），
## 接好一块就把对应项点亮即可。

signal action_requested(action: String)

const ExternalResources = preload('res://editor/external_resources.gd')

# ---------- 菜单数据 ----------
# 每项：{label 显示名, key 快捷键(同时用于显示与真绑定), act 动作 id, on 是否可用}
#       特殊项：{sep: true} 分隔线；{arrow: true} 子菜单项（右侧显示 →）
# 快捷键写法：Ctrl / Shift / Alt + 键名（键名走 OS.find_keycode_from_string）
const MENUS: Array = [
	{
		'title': '返回',
		'items': [
			{'label': '返回启动器', 'key': 'Ctrl+W', 'act': 'back_home', 'on': true},
			{'label': '打开地图包目录', 'key': 'Ctrl+Shift+O', 'act': 'open_pack_dir', 'on': true},
			{'sep': true},
			{'label': '退出', 'key': 'Ctrl+Q', 'act': 'quit', 'on': true},
		]
	},
	{
		'title': '地图',
		'items': [
			{'label': '新建地图包', 'key': 'Ctrl+N', 'act': 'new_pack', 'on': false},
			{'label': '打开地图包...', 'key': 'Ctrl+O', 'act': 'open_pack', 'on': false},
			{'label': '最近打开', 'arrow': true, 'act': 'recent', 'on': false},
			{'sep': true},
			{'label': '保存', 'key': 'Ctrl+S', 'act': 'save', 'on': true},
			{'label': '另存为...', 'key': 'Ctrl+Shift+S', 'act': 'save_as', 'on': false},
			{'label': '保存所有', 'key': 'Ctrl+Alt+Shift+S', 'act': 'save_all', 'on': true},
			{'sep': true},
			{'label': '导入 ZIP 地图包...', 'act': 'import_zip', 'on': false},
			{'label': '导出为...', 'arrow': true, 'act': 'export', 'on': false},
			{'sep': true},
			{'label': '地图包设置', 'act': 'pack_settings', 'on': false},
		]
	},
	{
		'title': '运行',
		'items': [
			{'label': '运行游戏', 'key': 'F5', 'act': 'run_game', 'on': true},
			{'label': '以发布模式运行', 'key': 'Ctrl+F5', 'act': 'run_release', 'on': true},
			{'label': '以当前地图运行游戏', 'act': 'run_current_map', 'on': true},
			{'label': '打开地图包目录', 'key': 'Ctrl+Shift+O', 'act': 'open_pack_dir', 'on': true},
			{'sep': true},
			{'label': '运行当前关卡', 'key': 'F7', 'act': 'run_level', 'on': false},
		]
	},
	{
		'title': '编辑',
		'items': [
			{'label': '撤销', 'key': 'Ctrl+Z', 'act': 'undo', 'on': false},
			{'label': '重做', 'key': 'Ctrl+Shift+Z', 'act': 'redo', 'on': false},
			{'sep': true},
			{'label': '剪切', 'key': 'Ctrl+X', 'act': 'cut', 'on': true},
			{'label': '复制', 'key': 'Ctrl+C', 'act': 'copy', 'on': true},
			{'label': '粘贴', 'key': 'Ctrl+V', 'act': 'paste', 'on': true},
			{'label': '删除', 'key': 'Delete', 'act': 'delete', 'on': true},
			{'sep': true},
			{'label': '全选', 'key': 'Ctrl+A', 'act': 'select_all', 'on': false}
		]
	},
]

# ---------- 配色（弹层与工作区共用一套主题） ----------
const C_PANEL := EditorTheme.C_PANEL_RAISED
const C_BORDER := EditorTheme.C_BORDER
const C_TEXT := EditorTheme.C_TEXT
const C_KEY := EditorTheme.C_MUTED
const C_DISABLED := EditorTheme.C_FAINT
const C_SEP := EditorTheme.C_BORDER
const C_HOVER := EditorTheme.C_TEAL_HOVER
const MENU_WIDTH := 232.0
const ROW_HEIGHT := 28.0
# 重叠物件浮层：每行固定高度（单行摘要），物件多时整体限高并内部滚动
const OVERLAP_ROW_H := 32.0
const OVERLAP_MAX_H := 320.0
const OVERLAP_GLYPH_W := 96.0

const PALETTE_GROUPS: Array = [
	{'title': '基础物件', 'items': ['citizen', 'stone']},
	{'title': '文字互动', 'items': ['pushable', 'deletable', 'split', 'group', 'sentence', 'sentence_bad']},
	{'title': '打字机', 'items': ['typewriter', 'clear_typewriter']},
	{'title': '演出效果', 'items': ['loop_light', 'audio', 'effect', 'dissolve', 'del_item', 'fade_out']},
	{'title': '高级物件', 'items': ['advanced', 'program', 'var_number', 'var_bool', 'var_const']},
]

var _buttons: Array[Button] = []
var _popups: Array[PopupPanel] = []
var _title_normal: Array[StyleBox] = []
var _open: int = -1
var _ui_font: Font

# ---------- 放置系统 / 选中 / 右键菜单 / 重叠浮层 ----------
const C_TOOL_SEL := EditorTheme.C_YELLOW

var _tool := ''
var _items: Array = []
var _palette_buttons: Array[Button] = []
var _stage: Control
var _selection: Array = []
## 剪贴板：数组，每项是一个物件字典（复制时 duplicate(true) 深拷贝）。
## 多选可一次复制多个，粘贴时保持它们的相对坐标。
var _clipboard: Array = []
var _menu_cell := Vector2i(-9999, -9999)
## 画布当前悬停格（鼠标位置）。给纯键盘粘贴当默认落点用。
var _hover_cell := Vector2i(-9999, -9999)
var _next_id := 1
var _ctx_menu: PopupPanel
var _overlap_menu: PopupPanel
var _panel: InspectorPanel
var _ins_item_id := -1
## _open_inspector 正在 flush 待提交值：期间的递归重建请求直接跳过
var _inspector_flushing := false
var _object_list: ItemList
var _object_count: Label
var _status_cell: Label
var _status_tool: Label
var _status_selection: Label
var _zoom_button: Button
var _refreshing_list := false
var _list_selection_pending := false
var _rename_dialog: ConfirmationDialog
var _rename_edit: LineEdit
var _rename_id := -1
var _scene_dialog: ConfirmationDialog
var _scene_edit: LineEdit
var _scene_mode := ''
var _scene_target := ''
var _scene_delete_dialog: ConfirmationDialog
var _scene_delete_id := ''
var _resource_dialog
var _builtin_dialog
var _dragging := false
var _drag_origins: Dictionary = {}
var _drag_delta := Vector2i.ZERO
## 拖拽 / 放置允许越出地图边界的格数（画布外那圈灰色余量的可视范围）
const DRAG_MARGIN := 64

# ---------- 地图包 / 玩家 ----------
const PLAYER_ID := 0
const AUTO_SAVE_ITEM_NAME := '__auto_save_off'
const AUTO_SAVE_COMMAND := 'on_start:\n\toff_save\n\treturn'
const DEFAULT_HINTS := {
	'null': {
		'level_name': '未知場景',
		'title': '一個在故事外的場景，在無邊的宇宙中被拾起。',
		'hint_1': '看著這些文字，卻什麼也沒想起。'
	}
}

var _pack_path := ''
var _has_pack := false
var _meta: Dictionary = {}
var _hints: Dictionary = {}
var _level: Dictionary = {}
var _level_id := ''
var _level_ids: Array = []
var _player: Dictionary = {}
var _auto_save := true

# ---------- 工作区 / 放置系统 / 选中 ----------

func _setup_workspace_style() -> void:
	var workspace := get_node('ColorRect') as VBoxContainer
	workspace.theme = EditorTheme.create_theme()
	(workspace.get_node('顶栏') as PanelContainer).add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 0, 7))
	(workspace.get_node('物件栏') as PanelContainer).add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 0, 0))
	(workspace.get_node('HBoxContainer/物件列表') as PanelContainer).add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 0, 11))
	(workspace.get_node('HBoxContainer/检查器') as PanelContainer).add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 0, 0))
	(workspace.get_node('HBoxContainer/画布区/状态栏') as PanelContainer).add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 0, 3))
	var title := workspace.get_node('顶栏/HBoxContainer/产品名') as Label
	title.add_theme_font_size_override('font_size', 15)
	title.add_theme_color_override('font_color', EditorTheme.C_TEXT)
	var badge := workspace.get_node('顶栏/HBoxContainer/编辑器标记') as Label
	badge.add_theme_font_size_override('font_size', 11)
	badge.add_theme_color_override('font_color', EditorTheme.C_TEAL)
	var spec := workspace.get_node('顶栏/HBoxContainer/画布规格') as Label
	spec.add_theme_font_size_override('font_size', 11)
	spec.add_theme_color_override('font_color', EditorTheme.C_MUTED)
	var hint := workspace.get_node('HBoxContainer/物件列表/VBoxContainer/提示') as Label
	hint.add_theme_font_size_override('font_size', 10)
	hint.add_theme_color_override('font_color', EditorTheme.C_FAINT)
	_object_count = workspace.get_node('HBoxContainer/物件列表/VBoxContainer/标题栏/数量') as Label
	_object_count.add_theme_color_override('font_color', EditorTheme.C_TEAL)
	_status_cell = workspace.get_node('HBoxContainer/画布区/状态栏/HBoxContainer/坐标') as Label
	_status_tool = workspace.get_node('HBoxContainer/画布区/状态栏/HBoxContainer/工具提示') as Label
	_status_selection = workspace.get_node('HBoxContainer/画布区/状态栏/HBoxContainer/选中') as Label
	_status_cell.add_theme_color_override('font_color', EditorTheme.C_MUTED)
	_status_tool.add_theme_color_override('font_color', EditorTheme.C_MUTED)
	_status_selection.add_theme_color_override('font_color', EditorTheme.C_MUTED)
	for node_name in ['缩小', '缩放', '放大', '适应']:
		var b := workspace.get_node('HBoxContainer/画布区/状态栏/HBoxContainer/' + node_name) as Button
		EditorTheme.style_button(b, 'ghost')
		b.focus_mode = Control.FOCUS_NONE
	_zoom_button = workspace.get_node('HBoxContainer/画布区/状态栏/HBoxContainer/缩放') as Button

func _build_palette() -> void:
	var root := get_node_or_null('ColorRect/物件栏/ScrollContainer/MarginContainer/分栏') as HBoxContainer
	if root == null:
		return
	for group in PALETTE_GROUPS:
		var box := VBoxContainer.new()
		box.add_theme_constant_override('separation', 5)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		root.add_child(box)
		var title := Label.new()
		title.text = str(group['title'])
		title.add_theme_font_size_override('font_size', 10)
		title.add_theme_color_override('font_color', EditorTheme.C_MUTED)
		box.add_child(title)
		var buttons := HBoxContainer.new()
		buttons.add_theme_constant_override('separation', 5)
		box.add_child(buttons)
		for item_type in group['items']:
			var preset: Dictionary = ItemTypes.PRESETS.get(str(item_type), {})
			if preset.is_empty():
				continue
			var b := PaletteItemButton.new()
			b.item_type = str(item_type)
			b.display_text = str(preset.get('char', '物'))
			b.display_color = preset.get('color', Color.WHITE)
			b.custom_minimum_size = Vector2(56, 56)
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = str(preset.get('label', '物件')) + '\n单击后放置，或拖到画布\nShift 连放 · 右键取消'
			EditorTheme.style_button(b, 'palette')
			var content := VBoxContainer.new()
			content.set_anchors_preset(Control.PRESET_FULL_RECT)
			content.offset_left = 2
			content.offset_right = -2
			content.offset_top = 4
			content.offset_bottom = -4
			content.alignment = BoxContainer.ALIGNMENT_CENTER
			content.add_theme_constant_override('separation', 0)
			content.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(content)
			var glyph := Label.new()
			glyph.text = b.display_text
			glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			glyph.add_theme_font_override('font', EditorTheme.zpix_font())
			glyph.add_theme_font_size_override('font_size', 25 if glyph.text.length() == 1 else 20)
			glyph.add_theme_color_override('font_color', b.display_color)
			glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
			content.add_child(glyph)
			var name_label := Label.new()
			name_label.text = str(preset.get('label', ''))
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_label.add_theme_font_size_override('font_size', 9)
			name_label.add_theme_color_override('font_color', EditorTheme.C_MUTED)
			name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			content.add_child(name_label)
			buttons.add_child(b)
		if group != PALETTE_GROUPS.back():
			var sep := VSeparator.new()
			sep.size_flags_vertical = Control.SIZE_EXPAND_FILL
			root.add_child(sep)

func _setup_placement() -> void:
	_build_palette()
	_stage = get_node_or_null('ColorRect/HBoxContainer/画布区/舞台') as Control
	if _stage == null:
		push_warning('editor_shell: 舞台节点缺失，跳过接线')
		return
	var root := get_node_or_null('ColorRect/物件栏/ScrollContainer/MarginContainer/分栏')
	if root != null:
		_collect_palette(root)
	if _palette_buttons.is_empty():
		push_warning('editor_shell: 物件栏没有可放置按钮')
	for b in _palette_buttons:
		var t := str((b as PaletteItemButton).item_type)
		if t == '':
			continue
		b.pressed.connect(_select_tool.bind(t))
	if _stage.has_signal('place_requested'):
		_stage.connect('place_requested', _on_place)
	if _stage.has_signal('cell_left'):
		_stage.connect('cell_left', _on_cell_left)
	if _stage.has_signal('cell_right'):
		_stage.connect('cell_right', _on_cell_right)
	if _stage.has_signal('tool_cancelled'):
		_stage.connect('tool_cancelled', _cancel_tool)
	if _stage.has_signal('item_drag_started'):
		_stage.connect('item_drag_started', _on_item_drag_started)
		_stage.connect('item_drag_preview_requested', _on_item_drag_preview)
		_stage.connect('item_drag_commit_requested', _on_item_drag_commit)
		_stage.connect('item_drag_cancelled', _on_item_drag_cancel)
	if _stage.has_signal('frame_select'):
		_stage.connect('frame_select', _on_frame_select)
	_refresh_tool_buttons()

## 递归收集分栏下所有 PaletteItemButton
func _collect_palette(node: Node) -> void:
	for c in node.get_children():
		if c is PaletteItemButton:
			_palette_buttons.append(c as Button)
		elif not (c is Button):
			_collect_palette(c)

## 点按钮 = 进放置状态（再点同一个 / Esc / 舞台右键取消）；
## 按住按钮拖到舞台 = 直接落格（PaletteItemButton _get_drag_data）。
func _select_tool(t: String) -> void:
	if _tool == t:
		_cancel_tool()
		return
	_tool = t
	if _stage != null:
		_stage.call('set_tool', _tool)
	_refresh_tool_buttons()

func _cancel_tool() -> void:
	_tool = ''
	if _stage != null:
		_stage.call('set_tool', '')
	_refresh_tool_buttons()

func _refresh_tool_buttons() -> void:
	for b in _palette_buttons:
		var t := str((b as PaletteItemButton).item_type)
		var selected := t == _tool and t != ''
		var border := C_TOOL_SEL if selected else EditorTheme.C_BORDER_SOFT
		var bg := EditorTheme.C_TEAL_DARK if selected else EditorTheme.C_INPUT
		b.add_theme_stylebox_override('normal', EditorTheme.sb(bg, border, 2 if selected else 1, 5, 7))
		b.add_theme_stylebox_override('hover', EditorTheme.sb(EditorTheme.C_PANEL_RAISED, C_TOOL_SEL if selected else EditorTheme.C_TEAL, 1, 5, 7))
		b.add_theme_stylebox_override('pressed', EditorTheme.sb(EditorTheme.C_TEAL_DARK, border, 2 if selected else 1, 5, 7))
	_refresh_status()

func _setup_object_list() -> void:
	_object_list = get_node_or_null('ColorRect/HBoxContainer/物件列表/VBoxContainer/列表') as ItemList
	if _object_list == null:
		return
	_object_list.item_selected.connect(_on_object_item_selected)
	_object_list.multi_selected.connect(_on_object_multi_selected)

func _on_object_item_selected(_index: int) -> void:
	_queue_object_list_selection()

func _on_object_multi_selected(_index: int, _selected: bool) -> void:
	_queue_object_list_selection()

func _queue_object_list_selection() -> void:
	if _refreshing_list or _list_selection_pending:
		return
	_list_selection_pending = true
	call_deferred('_apply_object_list_selection')

func _apply_object_list_selection() -> void:
	_list_selection_pending = false
	if _refreshing_list or _object_list == null:
		return
	var next: Array = []
	for index in _object_list.get_selected_items():
		var id := int(_object_list.get_item_metadata(index))
		if id >= 0:
			next.append(id)
	_selection = next
	_refresh_selection()
	_open_inspector()
	if _selection.size() == 1 and _stage != null:
		var it := _item_by_id(int(_selection[0]))
		var pos: Array = it.get('pos', [0, 0])
		_stage.call('focus_cell', Vector2i(int(pos[0]), int(pos[1])))

func _refresh_object_list() -> void:
	if _object_list == null:
		return
	_refreshing_list = true
	_object_list.clear()
	var objects := _all_objects()
	for it in objects:
		var pos: Array = it.get('pos', [0, 0])
		var is_player := _is_player_id(int(it.get('id', -1)))
		var glyph := str(it.get('text', '物')).replace('\n', ' ')
		if glyph.is_empty():
			glyph = '·'
		var title := '玩家 player' if is_player else str(it.get('name', '未命名物件'))
		_object_list.add_item('%s  %s   ·  %d, %d' % [glyph, title, int(pos[0]), int(pos[1])])
		var index := _object_list.item_count - 1
		_object_list.set_item_metadata(index, int(it.get('id', -1)))
		var col := Color.WHITE
		if Color.html_is_valid(str(it.get('text_color', '#FFFFFFFF'))):
			col = Color.html(str(it.get('text_color', '#FFFFFFFF')))
		if is_player:
			col = EditorTheme.C_YELLOW
		_object_list.set_item_custom_fg_color(index, col)
		_object_list.set_item_tooltip(index, '%s\n字面：%s\n列 %d · 栏 %d\n图层：%s' % [title, glyph, int(pos[0]), int(pos[1]), str(it.get('layer', 'mid'))])
	_sync_object_list_selection()
	_refreshing_list = false

func _sync_object_list_selection() -> void:
	if _object_list == null:
		return
	_refreshing_list = true
	_object_list.deselect_all()
	for i in _object_list.item_count:
		var id := int(_object_list.get_item_metadata(i))
		if id >= 0 and _selection.has(id):
			_object_list.select(i, false)
	_refreshing_list = false

func _setup_canvas_controls() -> void:
	if _stage == null:
		return
	_stage.connect('hover_changed', _on_stage_hover)
	_stage.connect('zoom_changed', _on_stage_zoom)
	var base := 'ColorRect/HBoxContainer/画布区/状态栏/HBoxContainer/'
	(get_node(base + '缩小') as Button).pressed.connect(func(): _stage.call('zoom_at', _stage.size * 0.5, 1.0 / 1.1))
	(get_node(base + '放大') as Button).pressed.connect(func(): _stage.call('zoom_at', _stage.size * 0.5, 1.1))
	(get_node(base + '适应') as Button).pressed.connect(func(): _stage.call('fit_view'))
	_zoom_button.pressed.connect(_reset_zoom)
	_on_stage_zoom(float(_stage.get('zoom')))

func _reset_zoom() -> void:
	if _stage == null:
		return
	var current := float(_stage.get('zoom'))
	if current > 0.0:
		_stage.call('zoom_at', _stage.size * 0.5, 1.0 / current)

func _on_stage_hover(cell: Vector2i) -> void:
	_hover_cell = cell
	if _status_cell == null:
		return
	if cell.x < 0 or cell.y < 0 or cell.x >= _map_cols() or cell.y >= _map_rows():
		_status_cell.text = '列 —  栏 —'
	else:
		_status_cell.text = '列 %02d  栏 %02d' % [cell.x, cell.y]

func _on_stage_zoom(value: float) -> void:
	if _zoom_button != null:
		_zoom_button.text = '%d%%' % roundi(value * 100.0)
		_zoom_button.tooltip_text = '恢复 100% 缩放 · 滚轮以光标为中心缩放'

func _refresh_status() -> void:
	if _object_count != null:
		_object_count.text = str(_all_objects().size())
	if _status_selection != null:
		if _selection.is_empty():
			_status_selection.text = '未选中'
		elif _selection.size() == 1 and _is_player_id(int(_selection[0])):
			_status_selection.text = '玩家'
		else:
			_status_selection.text = '1 个物件' if _selection.size() == 1 else '%d 个物件' % _selection.size()
	if _status_tool != null:
		if _dragging:
			_status_tool.text = '拖动 %d 个物件 · 位移 %d, %d · Esc 取消' % [_drag_origins.size(), _drag_delta.x, _drag_delta.y]
			_status_tool.add_theme_color_override('font_color', EditorTheme.C_YELLOW)
		elif _tool != '':
			var preset: Dictionary = ItemTypes.PRESETS.get(_tool, {})
			_status_tool.text = '放置：%s  ·  单击落格 / Shift 连放 / 右键或 Esc 取消' % str(preset.get('label', _tool))
			_status_tool.add_theme_color_override('font_color', EditorTheme.C_YELLOW)
		else:
			_status_tool.text = '未选中 · 地图控制台' if _selection.is_empty() else '单击选择 · 拖动物件移动（可拖出地图）· Ctrl 多选 · 右键更多操作'
			_status_tool.add_theme_color_override('font_color', EditorTheme.C_MUTED)

func _on_place(x: int, y: int, keep_tool: bool, item_type: String) -> void:
	# 与拖拽一致：允许落在地图外扩 DRAG_MARGIN 格内（画布 margin 区可见）
	var inside := x >= -DRAG_MARGIN and y >= -DRAG_MARGIN \
		and x < _map_cols() + DRAG_MARGIN and y < _map_rows() + DRAG_MARGIN
	if not inside:
		return
	# 翻译官原则：落格产物 = 内核合法物件条目（ItemTypes.place_item 出）
	var it := ItemTypes.place_item(item_type, x, y, _all_objects())
	if it.is_empty():
		return
	it['id'] = _next_id
	_next_id += 1
	_items.append(it)
	_refresh_items()
	if not keep_tool:
		_cancel_tool()
	# 放完直接选中并打开该物件的检查器页
	_selection = [int(it['id'])]
	_refresh_selection()
	_open_inspector()

## 左键：选中（Ctrl 切换多选）；同格多层且非 Ctrl 时弹重叠物件浮层
func _on_cell_left(cell: Vector2i, ctrl: bool, _shift: bool) -> void:
	if _stage == null:
		return
	var hits: Array = _stage.call('hit_test', cell)
	if hits.is_empty():
		if not ctrl and not _selection.is_empty():
			_selection.clear()
			_refresh_selection()
			_open_inspector()
		return
	var top: Dictionary = hits[0]
	var id := int(top.get('id', -1))
	if ctrl:
		if _selection.has(id):
			_selection.erase(id)
		else:
			_selection.append(id)
	else:
		_selection = [id]
	_refresh_selection()
	_open_inspector()
	if hits.size() > 1 and not ctrl:
		_show_overlap(cell, hits)

## Ctrl + 空地拖拽框选：框内物件全部累加进选中集合（不与已有选中冲突）。
func _on_frame_select(rect: Rect2i) -> void:
	if _stage == null:
		return
	var ids: Array = _stage.call('frame_hit', rect)
	if ids.is_empty():
		return
	for id in ids:
		if not _selection.has(id):
			_selection.append(id)
	_refresh_selection()
	_open_inspector()

func _on_item_drag_started(item_id: int, _cell: Vector2i) -> void:
	if item_id < 0:
		return
	if not _selection.has(item_id):
		_selection = [item_id]
		_refresh_selection()
		_open_inspector()
	_dragging = true
	_drag_origins.clear()
	_drag_delta = Vector2i.ZERO
	for it in _all_objects():
		var id := int(it.get('id', -1))
		if _selection.has(id):
			var pv: Array = it.get('pos', [0, 0])
			_drag_origins[id] = Vector2i(int(pv[0]), int(pv[1]))
	if _stage != null:
		_stage.call('set_item_drag_preview', _drag_origins.keys(), _drag_delta)
	_refresh_status()

func _clamped_drag_delta(raw: Vector2i) -> Vector2i:
	if _drag_origins.is_empty():
		return Vector2i.ZERO
	# 允许拖到地图外（物件从画外走进来之类的布局）：各物件最终坐标落在地图
	# 外扩 DRAG_MARGIN 格的范围内，再远就用检查器坐标精确输入。
	var min_dx := -DRAG_MARGIN - _map_cols()
	var max_dx := DRAG_MARGIN + _map_cols()
	var min_dy := -DRAG_MARGIN - _map_rows()
	var max_dy := DRAG_MARGIN + _map_rows()
	for origin in _drag_origins.values():
		var cell: Vector2i = origin
		min_dx = maxi(min_dx, -DRAG_MARGIN - cell.x)
		max_dx = mini(max_dx, _map_cols() - 1 + DRAG_MARGIN - cell.x)
		min_dy = maxi(min_dy, -DRAG_MARGIN - cell.y)
		max_dy = mini(max_dy, _map_rows() - 1 + DRAG_MARGIN - cell.y)
	return Vector2i(clampi(raw.x, min_dx, max_dx), clampi(raw.y, min_dy, max_dy))

func _on_item_drag_preview(raw: Vector2i) -> void:
	if not _dragging:
		return
	_drag_delta = _clamped_drag_delta(raw)
	if _stage != null:
		_stage.call('set_item_drag_preview', _drag_origins.keys(), _drag_delta)
	_refresh_status()

func _on_item_drag_commit(raw: Vector2i) -> void:
	if not _dragging:
		return
	_drag_delta = _clamped_drag_delta(raw)
	for it in _all_objects():
		var id := int(it.get('id', -1))
		if _drag_origins.has(id):
			var origin: Vector2i = _drag_origins[id] + _drag_delta
			it['pos'] = [origin.x, origin.y]
	_finish_item_drag()
	_refresh_items()
	_refresh_selection()
	_open_inspector()

func _on_item_drag_cancel() -> void:
	if not _dragging:
		return
	_finish_item_drag()
	_refresh_items()
	_refresh_selection()
	_set_transient_status('已取消拖动', EditorTheme.C_MUTED)

func _finish_item_drag() -> void:
	_dragging = false
	_drag_origins.clear()
	_drag_delta = Vector2i.ZERO
	if _stage != null:
		_stage.call('set_item_drag_preview', [], Vector2i.ZERO)

## 右键：选中该格最上层物件并打开 Windows 风格选项菜单
func _on_cell_right(cell: Vector2i, at: Vector2) -> void:
	_menu_cell = cell
	if _stage != null:
		var hits: Array = _stage.call('hit_test', cell)
		if not hits.is_empty():
			var top: Dictionary = hits[0]
			var id := int(top.get('id', -1))
			if not _selection.has(id):
				_selection = [id]
				_refresh_selection()
				_open_inspector()
	_show_context_menu(at)

## 当前地图格数（舞台未就绪时回落到默认 32×18）
func _map_cols() -> int:
	return int(_stage.get('cols')) if _stage != null else StageCanvas.MIN_COLS

func _map_rows() -> int:
	return int(_stage.get('rows')) if _stage != null else StageCanvas.MIN_ROWS

## 当前关卡里的物件名（成句规则的「触发物件」下拉用）
func _object_names() -> Array:
	var out: Array = []
	for it in _items:
		out.append(str(it.get('name', '')))
	return out

## 把关卡里的 size（格数）推给舞台画布
func _sync_stage_map_size() -> void:
	if _stage == null:
		return
	var sz: Array = _level.get('size', [StageCanvas.MIN_COLS, StageCanvas.MIN_ROWS])
	_stage.call('set_map_size', int(sz[0]), int(sz[1]))

func _refresh_items() -> void:
	if _stage != null:
		_stage.call('set_items', _all_objects())
	_refresh_object_list()
	_refresh_status()

func _refresh_selection() -> void:
	if _stage != null:
		_stage.call('set_selection', _selection)
	_sync_object_list_selection()
	_refresh_status()

func _delete_selection() -> void:
	if _selection.is_empty():
		return
	var keep: Array = []
	var blocked_player := false
	for it in _items:
		if _selection.has(int(it.get('id', -1))):
			continue
		keep.append(it)
	for id in _selection:
		if _is_player_id(int(id)):
			blocked_player = true
	_items = keep
	_selection.clear()
	_refresh_items()
	_refresh_selection()
	_open_inspector()
	if blocked_player:
		_set_transient_status('玩家不能删除', EditorTheme.C_DANGER)

## 复制选中物件到剪贴板。玩家不可复制；返回是否真的复制到了东西。
func _copy_selection() -> bool:
	if _selection.is_empty():
		return false
	var picked: Array = []
	for it in _all_objects():
		var id := int(it.get('id', -1))
		if _is_player_id(id):
			continue
		if _selection.has(id):
			picked.append(it.duplicate(true))
	if picked.is_empty():
		_set_transient_status('玩家不能被复制', EditorTheme.C_DANGER)
		return false
	_clipboard = picked
	_set_transient_status('已复制 %d 个物件' % picked.size(), EditorTheme.C_MUTED)
	return true

## 剪切 = 复制成功后再删除（复制失败就别删，避免误删）
func _cut_selection() -> void:
	if _selection.is_empty():
		return
	var had_player := _selection.has(PLAYER_ID)
	if not _copy_selection():
		return
	var n := _clipboard.size()
	_delete_selection()
	# 含玩家时 _delete_selection 自己会给出「玩家不能删除」，别覆盖它
	if not had_player:
		_set_transient_status('已剪切 %d 个物件' % n, EditorTheme.C_MUTED)

## 粘贴落点优先级：
##   右键菜单所在格（右键复制/粘贴最贴合直觉）→ 画布悬停格（纯键盘 Ctrl+V 全靠它）
##   → 选中物件所在格 → 地图左上第一格。
func _paste_anchor() -> Vector2i:
	if _cell_in_map(_menu_cell):
		return _menu_cell
	if _cell_in_map(_hover_cell):
		return _hover_cell
	for it in _all_objects():
		if _selection.has(int(it.get('id', -1))):
			var pv: Array = it.get('pos', [0, 0])
			return _clamp_cell(Vector2i(int(pv[0]), int(pv[1])))
	return _clamp_cell(Vector2i.ZERO)

func _cell_in_map(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _map_cols() and cell.y < _map_rows()

func _clamp_cell(cell: Vector2i) -> Vector2i:
	return Vector2i(clampi(cell.x, 0, maxi(_map_cols() - 1, 0)), clampi(cell.y, 0, maxi(_map_rows() - 1, 0)))

## 粘贴剪贴板内容：以锚点为「复制集合的左上角」，其余物件按复制时的相对坐标一起落位。
func _paste() -> void:
	if _clipboard.is_empty():
		return
	# 剪贴板里理论上不会有玩家（复制时已排除），这里再兜一层，别造出第二个玩家
	var entries: Array = []
	for src in _clipboard:
		if typeof(src) != TYPE_DICTIONARY:
			continue
		if str(src.get('name', '')) == 'player':
			continue
		entries.append(src)
	if entries.is_empty():
		_set_transient_status('剪贴板里没有可粘贴的物件', EditorTheme.C_DANGER)
		return
	# 相对坐标原点：复制集合里最靠左上的那个物件
	var origin := Vector2i(1 << 30, 1 << 30)
	for src in entries:
		var pv0: Array = src.get('pos', [0, 0])
		origin.x = mini(origin.x, int(pv0[0]))
		origin.y = mini(origin.y, int(pv0[1]))
	var anchor := _paste_anchor()
	var made: Array = []
	for src in entries:
		var it: Dictionary = (src as Dictionary).duplicate(true)
		var pv: Array = it.get('pos', [0, 0])
		var cell := anchor + Vector2i(int(pv[0]) - origin.x, int(pv[1]) - origin.y)
		it['id'] = _next_id
		_next_id += 1
		it['pos'] = [cell.x, cell.y]
		it['level'] = 0
		var nm := str(it.get('name', ''))
		if nm.is_empty():
			nm = '物件'
		it['name'] = ItemTypes.unique_name(nm, _all_objects())
		ItemTypes.ensure_unique_binding(it, _items, int(it['id']))
		_items.append(it)
		made.append(int(it['id']))
	if made.is_empty():
		return
	_selection = made
	_refresh_items()
	_refresh_selection()
	_open_inspector()
	_set_transient_status('已粘贴 %d 个物件' % made.size(), EditorTheme.C_MUTED)

## 复制鼠标指向的坐标点
func _copy_point() -> void:
	var pos = _paste_anchor()
	var pos_str = str([pos.x, pos.y])
	DisplayServer.clipboard_set(pos_str)
	_set_transient_status('已复制坐标 %s' % pos_str, EditorTheme.C_MUTED)

# ---------- 检查器（随选中物件切页面） ----------

func _setup_inspector() -> void:
	var holder := get_node_or_null('ColorRect/HBoxContainer/检查器') as PanelContainer
	if holder == null:
		push_warning('editor_shell: 找不到检查器容器')
		return
	_panel = InspectorPanel.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_child(_panel)
	_panel.value_changed.connect(_on_ins_value)
	_panel.action_requested.connect(_on_ins_action)

func _item_by_id(id: int) -> Dictionary:
	if id == PLAYER_ID:
		return _player
	for it in _items:
		if int(it.get('id', -1)) == id:
			return it
	return {}

## 玩家固定排在列表最前，id = 0；其余物件从 1 开始。
func _all_objects() -> Array:
	var out: Array = []
	if not _player.is_empty():
		out.append(_player)
	out.append_array(_items)
	return out

func _is_player_id(id: int) -> bool:
	return id == PLAYER_ID

# ---------- 地图包读写 ----------

func _pack_root() -> String:
	return _pack_path

func _level_path(id: String) -> String:
	return _pack_path.path_join('地图组').path_join(id + '.json')

func _read_json_file(path: String):
	if not FileAccess.file_exists(path):
		return null
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return null
	var data = JSON.parse_string(fa.get_as_text())
	fa.close()
	return data

func _write_json_file(path: String, data) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var fa := FileAccess.open(path, FileAccess.WRITE)
	if fa == null:
		return false
	fa.store_string(JSON.stringify(data, '\t'))
	fa.close()
	return true

## JSON 读取后会把整数变成浮点；写回内核前统一还原。
func _normalize_numbers(value):
	if value is float:
		return int(value) if is_equal_approx(value, roundf(value)) else value
	if value is Array:
		var out: Array = []
		for entry in value:
			out.append(_normalize_numbers(entry))
		return out
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _normalize_numbers(value[key])
		return out
	return value

func _scan_level_ids() -> Array:
	var out: Array = []
	var dir := DirAccess.open(_pack_path.path_join('地图组'))
	if dir == null:
		return out
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != '':
		if not dir.current_is_dir() and f.ends_with('.json'):
			out.append(f.get_basename())
		f = dir.get_next()
	out.sort()
	return out

func _new_level() -> Dictionary:
	return {
		'size': [32, 18],
		'player_init_data': ItemTypes.player_defaults(),
		'items_init_table': [],
		'effective_arrange_table': [],
		'pack_table': '',
		'unpack_table': '',
		'plot_table': {},
	}

func _load_pack() -> void:
	_pack_path = ''
	_has_pack = false
	var l := _launcher()
	if l != null:
		_pack_path = str(l.get('editor_pack_path')).replace('\\', '/')
	if _pack_path.is_empty() or not DirAccess.dir_exists_absolute(_pack_path):
		_player = ItemTypes.player_defaults()
		_player['id'] = PLAYER_ID
		_player['name'] = 'player'
		return
	_has_pack = true
	var m = _read_json_file(_pack_path.path_join('元数据.json'))
	_meta = m if m is Dictionary else {}
	if not _meta.has('name'):
		_meta['name'] = _pack_path.get_file()
	for key in ['intro', 'version', 'author', 'main']:
		if not _meta.has(key):
			_meta[key] = ''
	if not (_meta.get('icon') is Array):
		_meta['icon'] = []
	var icon_src: Array = _meta['icon']
	var icon_fixed: Array = []
	for i in 25:
		var entry: Dictionary = {'char': '', 'color': '#FFFFFFFF'}
		if i < icon_src.size() and icon_src[i] is Dictionary:
			entry['char'] = str((icon_src[i] as Dictionary).get('char', ''))
			entry['color'] = str((icon_src[i] as Dictionary).get('color', '#FFFFFFFF'))
		icon_fixed.append(entry)
	_meta['icon'] = icon_fixed
	var h = _read_json_file(_pack_path.path_join('提示表.json'))
	_hints = h if h is Dictionary else {}

	_level_ids = _scan_level_ids()
	if _level_ids.is_empty():
		_level_ids = ['home_0']
	var wanted := str(_meta.get('main', ''))
	if not _level_ids.has(wanted):
		# 没有入口场景时随机进入一个，符合多场景编辑约定。
		wanted = str(_level_ids.pick_random())
		_meta['main'] = wanted
	var data = _read_json_file(_level_path(wanted))
	_apply_level(data if data is Dictionary else _new_level(), wanted)

func _apply_level(data: Dictionary, id: String) -> void:
	_level_id = id
	_level = data
	_normalize_level(_level)
	_level = _normalize_numbers(_level)
	_player = _level.get('player_init_data', {})
	if not (_player is Dictionary):
		_player = {}
	var defaults := ItemTypes.player_defaults()
	for key in defaults:
		if not _player.has(key):
			_player[key] = defaults[key]
	_player['id'] = PLAYER_ID
	_player['name'] = 'player'
	_items = []
	var table: Array = _level.get('items_init_table', [])
	for i in table.size():
		var it = table[i]
		if not (it is Dictionary):
			continue
		if not (it.get('pos') is Array) or (it['pos'] as Array).size() < 2:
			it['pos'] = [0, 0]
		it['id'] = i + 1
		if str(it.get('name', '')) == '':
			it['name'] = '物件（%d）' % (i + 1)
		elif str(it.get('name', '')) == 'player':
			it['name'] = '物件（%d）' % (i + 1)
		_items.append(it)
	_next_id = _items.size() + 1
	_auto_save = not _has_auto_save_item(_items)
	_selection.clear()
	_sync_stage_map_size()

func _normalize_level(data: Dictionary) -> void:
	if not (data.get('size') is Array) or (data['size'] as Array).size() < 2:
		data['size'] = [StageCanvas.MIN_COLS, StageCanvas.MIN_ROWS]
	else:
		var sz: Array = data['size']
		data['size'] = [
			clampi(int(sz[0]), StageCanvas.MIN_COLS, StageCanvas.MAX_COLS),
			clampi(int(sz[1]), StageCanvas.MIN_ROWS, StageCanvas.MAX_ROWS),
		]
	if not (data.get('player_init_data') is Dictionary):
		data['player_init_data'] = {}
	if not (data.get('items_init_table') is Array):
		data['items_init_table'] = []
	if not (data.get('effective_arrange_table') is Array):
		data['effective_arrange_table'] = []
	if not (data.get('plot_table') is Dictionary):
		data['plot_table'] = {}
	for key in ['pack_table', 'unpack_table']:
		if not (data.get(key) is String):
			data[key] = ''

func _save_pack(show_status: bool = true) -> bool:
	if not _has_pack:
		if show_status:
			_set_transient_status('未打开地图包，无法保存', EditorTheme.C_DANGER)
		return false
	var f := get_viewport().gui_get_focus_owner()
	if f != null:
		f.release_focus()
	var pdata: Dictionary = _player.duplicate(true)
	pdata.erase('id')
	pdata.erase('name')
	_level['player_init_data'] = pdata
	var out_items: Array = []
	for it in _items:
		var copy: Dictionary = it.duplicate(true)
		copy.erase('id')
		out_items.append(copy)
	_level['items_init_table'] = out_items
	var ok := _write_json_file(_pack_path.path_join('元数据.json'), _normalize_numbers(_meta))
	ok = _write_json_file(_level_path(_level_id), _normalize_numbers(_level)) and ok
	if show_status:
		if ok:
			_set_transient_status('已保存地图包 · 当前关卡 %s' % _level_id, EditorTheme.C_TEAL)
		else:
			_set_transient_status('保存失败，请检查地图包目录权限', EditorTheme.C_DANGER)
	return ok

func _open_hint_table() -> void:
	if not _has_pack:
		return
	var path := _pack_path.path_join('提示表.json')
	if not FileAccess.file_exists(path) or _hints.is_empty():
		_hints = DEFAULT_HINTS.duplicate(true)
		_write_json_file(path, _hints)
	_set_transient_status('已打开提示表：' + path, EditorTheme.C_MUTED)
	OS.shell_open(path)

func _open_resource_manager() -> void:
	if not _has_pack:
		return
	## AcceptDialog 复用时第二次弹出会因窗口尺寸状态残留，让 ScrollContainer
	## 高度塌成 0（行还在但被裁掉，只剩 tab 上的数量）。关闭后重建，保证每次都正常。
	if _resource_dialog != null and not is_instance_valid(_resource_dialog):
		_resource_dialog = null
	if _resource_dialog != null and not _resource_dialog.visible:
		_resource_dialog.queue_free()
		_resource_dialog = null
	if _resource_dialog == null:
		_resource_dialog = load('res://editor/resource_manager_dialog.gd').new()
		_resource_dialog.resources_changed.connect(func():
			_open_inspector()
			_set_transient_status('外置资源已更新 · 积木选择器会使用最新列表', EditorTheme.C_TEAL)
		)
		add_child(_resource_dialog)
	_resource_dialog.open_pack(_pack_path)

## 内核内置资源 = 中文查找表（game_data.gd 的 user_se_list / user_bgm_list / animation_list）。
## play_se / play_bgm / play_animation 填的是中文名，路径只是背后那个文件。
func _browse_builtin_resources() -> void:
	if _builtin_dialog == null:
		_builtin_dialog = load('res://editor/builtin_resources_dialog.gd').new()
		add_child(_builtin_dialog)
	_builtin_dialog.call('open_browser')

func _kernel_project() -> String:
	var l := _launcher()
	if l == null:
		return ''
	return str(l.get('game_project')).strip_edges().replace('\\', '/')

func _builtin_summary() -> String:
	var data := BuiltinResources.collect(_kernel_project())
	var se: Array = data.get('se', [])
	var bgm: Array = data.get('bgm', [])
	var anim: Array = data.get('animations', [])
	var total := se.size() + bgm.size() + anim.size()
	if total == 0:
		return '未读到中文查找表：请在启动器设置里填「游戏项目路径」'
	return '音效 %d · 音乐 %d · 动画 %d，共 %d 条中文名 —— 脚本里填中文名，不是路径。' % [se.size(), bgm.size(), anim.size(), total]

# ---------- 场景（关卡文件）管理 ----------

func _refresh_level_ids() -> void:
	_level_ids = _scan_level_ids()
	if _level_ids.is_empty():
		_level_ids = [_level_id]

func _sanitize_scene_id(requested: String, exclude: String = '') -> String:
	var value := requested.strip_edges()
	if value.ends_with('.json'):
		value = value.substr(0, value.length() - 5)
	value = value.replace('\\', '').replace('/', '').replace(':', '').replace('*', '')
	value = value.replace('?', '').replace('"', '').replace('<', '').replace('>', '').replace('|', '')
	if value.is_empty():
		value = 'scene_%d' % (_level_ids.size() + 1)
	if value == exclude:
		return value
	var candidate := value
	var index := 2
	while _level_ids.has(candidate):
		candidate = '%s_%d' % [value, index]
		index += 1
	return candidate

func _enter_scene(id: String) -> void:
	if not _has_pack or id == _level_id:
		return
	_save_pack(false)
	var data = _read_json_file(_level_path(id))
	_apply_level(data if data is Dictionary else _new_level(), id)
	_refresh_items()
	_refresh_selection()
	_open_inspector()
	_set_transient_status('已进入场景 ' + id, EditorTheme.C_TEAL)

func _add_scene(name: String) -> void:
	if not _has_pack:
		return
	_save_pack(false)
	var id := _sanitize_scene_id(name)
	if _level_ids.has(id):
		_set_transient_status('场景已存在：' + id, EditorTheme.C_DANGER)
		return
	_write_json_file(_level_path(id), _new_level())
	_level_ids = _scan_level_ids()
	_level_ids.sort()
	_enter_scene(id)

func _rename_scene(old_id: String, name: String) -> void:
	if not _has_pack or old_id == '':
		return
	var new_id := _sanitize_scene_id(name, old_id)
	if new_id == old_id:
		return
	var from := _level_path(old_id)
	var to := _level_path(new_id)
	if not FileAccess.file_exists(from) or FileAccess.file_exists(to):
		_set_transient_status('场景改名失败：目标文件已存在', EditorTheme.C_DANGER)
		return
	if DirAccess.rename_absolute(from, to) != OK:
		_set_transient_status('场景改名失败，请检查文件占用', EditorTheme.C_DANGER)
		return
	var was_current := _level_id == old_id
	if was_current:
		_level_id = new_id
	if str(_meta.get('main', '')) == old_id:
		_meta['main'] = new_id
	_refresh_level_ids()
	_refresh_items()
	_refresh_selection()
	_open_inspector()
	_save_pack(false)
	_set_transient_status('场景已改名：%s → %s' % [old_id, new_id], EditorTheme.C_TEAL)

func _confirm_delete_scene(id: String) -> void:
	if _level_ids.size() <= 1:
		_set_transient_status('至少保留一个场景，不能删除最后一个', EditorTheme.C_DANGER)
		return
	_scene_delete_id = id
	if _scene_delete_dialog == null:
		_scene_delete_dialog = ConfirmationDialog.new()
		_scene_delete_dialog.title = '删除场景'
		_scene_delete_dialog.get_ok_button().text = '删除'
		_scene_delete_dialog.get_cancel_button().text = '取消'
		_scene_delete_dialog.confirmed.connect(_commit_delete_scene)
		add_child(_scene_delete_dialog)
	_scene_delete_dialog.dialog_text = '确定删除场景「%s」？\n对应文件会从 地图组 中移除，且无法在编辑器内撤销。' % id
	_scene_delete_dialog.popup_centered(Vector2i(420, 160))

func _commit_delete_scene() -> void:
	var id := _scene_delete_id
	_scene_delete_id = ''
	if id == '' or not _has_pack:
		return
	_refresh_level_ids()
	if not _level_ids.has(id) or _level_ids.size() <= 1:
		return
	var fallback := _level_id
	if fallback == id:
		for other in _level_ids:
			if str(other) != id:
				fallback = str(other)
				break
	var was_current := _level_id == id
	DirAccess.remove_absolute(_level_path(id))
	_refresh_level_ids()
	if str(_meta.get('main', '')) == id:
		_meta['main'] = fallback
	if was_current:
		var data = _read_json_file(_level_path(fallback))
		_apply_level(data if data is Dictionary else _new_level(), fallback)
		_refresh_items()
		_refresh_selection()
		_open_inspector()
	_save_pack(false)
	_set_transient_status('已删除场景 ' + id, EditorTheme.C_YELLOW)

func _show_scene_dialog(mode: String, target: String = '') -> void:
	_scene_mode = mode
	_scene_target = target
	if _scene_dialog == null:
		_scene_dialog = ConfirmationDialog.new()
		_scene_dialog.min_size = Vector2i(400, 140)
		_scene_dialog.get_ok_button().text = '确定'
		_scene_dialog.get_cancel_button().text = '取消'
		var box := VBoxContainer.new()
		box.add_theme_constant_override('separation', 10)
		_scene_dialog.add_child(box)
		box.add_child(CompBase.mk_label('场景 id 会成为 地图组 下的文件名', CompBase.ui_font(), 12, EditorTheme.C_MUTED))
		_scene_edit = LineEdit.new()
		_scene_edit.custom_minimum_size = Vector2(360, 34)
		_scene_edit.placeholder_text = '例如 home_0'
		_scene_edit.add_theme_font_override('font', EditorTheme.ui_font())
		box.add_child(_scene_edit)
		_scene_edit.text_submitted.connect(func(_text): _scene_dialog.get_ok_button().pressed.emit())
		_scene_dialog.confirmed.connect(_commit_scene_dialog)
		add_child(_scene_dialog)
	var is_add := _scene_mode == 'add'
	_scene_dialog.title = '添加场景' if is_add else '场景改名'
	_scene_edit.text = _sanitize_scene_id('scene_%d' % (_level_ids.size() + 1)) if is_add else target
	_scene_dialog.popup_centered()
	_scene_edit.grab_focus()
	_scene_edit.select_all()

func _commit_scene_dialog() -> void:
	var text: String = _scene_edit.text if _scene_edit != null else ''
	if _scene_mode == 'add':
		_add_scene(text)
	elif _scene_mode == 'rename':
		_rename_scene(_scene_target, text)
	_scene_mode = ''
	_scene_target = ''

# ---------- 自动存档开关 ----------

func _has_auto_save_item(items: Array) -> bool:
	for it in items:
		if not (it is Dictionary):
			continue
		var nm := str(it.get('name', ''))
		if nm.begins_with(AUTO_SAVE_ITEM_NAME) and 'off_save' in str(it.get('command_list', '')):
			return true
	return false

func _make_auto_save_item(name: String) -> Dictionary:
	return {
		'name': name,
		'text': '',
		'pos': [0, 0],
		'command_list': AUTO_SAVE_COMMAND,
		'fusion_table': '',
		'text_color': '#FFFFFFFF',
		'backrect_opacity': 0.0,
		'opacity': 0.0,
		'can_push': false,
		'can_delete': false,
		'can_split': false,
		'allow_push_ability': false,
		'allow_delete_ability': false,
		'allow_split_ability': false,
		'layer': 'back',
		'tags': [],
		'tilt_effect': false,
		'animation': false,
		'level': 0,
		'show_direction_marker': false,
		'footsteps': false,
		'preset': 'program',
	}

func _auto_save_item_name(items: Array) -> String:
	var used: Dictionary = {}
	for it in items:
		if it is Dictionary:
			used[str(it.get('name', ''))] = true
	if not used.has(AUTO_SAVE_ITEM_NAME):
		return AUTO_SAVE_ITEM_NAME
	var index := 2
	while used.has('%s_%d' % [AUTO_SAVE_ITEM_NAME, index]):
		index += 1
	return '%s_%d' % [AUTO_SAVE_ITEM_NAME, index]

func _strip_auto_save_item(items: Array) -> bool:
	var changed := false
	for i in range(items.size() - 1, -1, -1):
		var it = items[i]
		if it is Dictionary and str(it.get('name', '')).begins_with(AUTO_SAVE_ITEM_NAME) \
				and 'off_save' in str(it.get('command_list', '')):
			items.remove_at(i)
			changed = true
	return changed

func _set_auto_save(enabled: bool) -> void:
	_auto_save = enabled
	if not _has_pack:
		return
	# 当前关卡先改内存
	if enabled:
		_strip_auto_save_item(_items)
	else:
		if not _has_auto_save_item(_items):
			var it := _make_auto_save_item(_auto_save_item_name(_all_objects()))
			it['id'] = _next_id
			_next_id += 1
			_items.append(it)
	# 其他关卡直接改盘
	for id in _level_ids:
		if str(id) == _level_id:
			continue
		var path := _level_path(str(id))
		var data = _read_json_file(path)
		if not (data is Dictionary):
			continue
		var table: Array = data.get('items_init_table', [])
		if not (table is Array):
			table = []
		var changed := false
		if enabled:
			changed = _strip_auto_save_item(table)
		elif not _has_auto_save_item(table):
			var new_item := _make_auto_save_item(_auto_save_item_name(table))
			table.append(new_item)
			changed = true
		if changed:
			data['items_init_table'] = table
			_write_json_file(path, _normalize_numbers(data))
	_save_pack(false)
	var valid: Array = []
	for sel_id in _selection:
		if not _item_by_id(int(sel_id)).is_empty():
			valid.append(sel_id)
	_selection = valid
	_refresh_items()
	_refresh_selection()
	_open_inspector()
	if enabled:
		_set_transient_status('已开启自动存档，已从所有关卡移除 off_save 隐藏物件', EditorTheme.C_TEAL)
	else:
		_set_transient_status('已关闭自动存档，已为 %d 个关卡写入隐藏 off_save 物件' % _level_ids.size(), EditorTheme.C_YELLOW)

# ---------- 地图控制台 ----------

func _map_console_specs(resources: Dictionary = {}) -> Array:
	if not _has_pack:
		return [
			{'type': 'label', 'text': '地图控制台', 'header': true, 'subtext': '当前没有打开地图包'},
			{'type': 'label', 'text': '请从启动器选择地图包并进入编辑器', 'empty': true},
		]
	var levels: Array = _level_ids.duplicate()
	if levels.is_empty():
		levels = [_level_id]
	var main_id := str(_meta.get('main', _level_id))
	var selected := levels.find(main_id)
	var icon: Array = _meta.get('icon', [])
	return [
		{'type': 'label', 'text': '地图控制台', 'header': true, 'subtext': '未选择物件 · 当前关卡 %s' % _level_id},
		{'type': 'label', 'text': '地图包', 'section': true},
		{'type': 'short_text', 'key': 'pack:name', 'label': '地图名称', 'text': str(_meta.get('name', ''))},
		{'type': 'short_text', 'key': 'pack:version', 'label': '地图版本', 'text': str(_meta.get('version', ''))},
		{'type': 'short_text', 'key': 'pack:author', 'label': '地图作者', 'text': str(_meta.get('author', ''))},
		{'type': 'label', 'text': '关卡图标', 'section': true},
		{'type': 'icon_grid', 'key': 'pack:icon', 'label': '关卡图标 · 固定 5×5', 'icon': icon},
		{'type': 'label', 'text': '关卡介绍', 'section': true},
		{'type': 'text_input', 'key': 'pack:intro', 'label': '关卡介绍', 'text': str(_meta.get('intro', '')), 'min_height': 96},
		{'type': 'label', 'text': '入口与提示', 'section': true},
		{'type': 'mode_input', 'key': 'pack:main', 'label': '入口关卡', 'option': levels, 'labels': levels, 'selected': selected, 'wrap': true},
		{'type': 'button', 'text': '打开关卡提示表（提示表.json）', 'call_func_name': 'open_hint_table', 'kind': 'ghost'},
		{'type': 'switch_group', 'key': 'pack:auto_save', 'group': [_auto_save], 'labels': ['自动存档'], 'tooltip': '关闭后编辑器会在每个关卡写入隐藏物件：on_start: off_save'},
		{'type': 'label', 'text': '关闭自动存档后，每个关卡都会生成一个隐藏物件，仅含 on_start: off_save。', 'size': 10},
		{'type': 'label', 'text': '外置资源', 'section': true},
		{'type': 'button', 'text': '管理外置音频与动画…', 'call_func_name': 'manage_resources', 'kind': 'accent'},
		{'type': 'label', 'text': '音效 %d · 音乐 %d · 动画 / 图片 %d' % [resources.get('se', []).size(), resources.get('bgm', []).size(), resources.get('animations', []).size()], 'size': 10},
		{'type': 'label', 'text': '内置资源 · 中文查找表', 'section': true},
		{'type': 'button', 'text': '浏览内置音效 / 音乐 / 动画…', 'call_func_name': 'browse_builtin_resources', 'kind': 'default'},
		{'type': 'label', 'text': _builtin_summary(), 'size': 10},
		{'type': 'label', 'text': '保存', 'section': true},
		{'type': 'button', 'text': '保存地图包（Ctrl+S）', 'call_func_name': 'save', 'kind': 'accent'},
		{'type': 'label', 'text': '运行游戏（F5）前也会自动保存。', 'size': 10},
		{'type': 'label', 'text': '当前场景 · %s' % _level_id, 'section': true},
		{'type': 'text_input', 'key': 'level:pack_table', 'label': '组字表（拼字规则）', 'text': str(_level.get('pack_table', '')), 'min_height': 86, 'placeholder_text': "'人', '也': '他'"},
		{'type': 'text_input', 'key': 'level:unpack_table', 'label': '拆字表（解字规则）', 'text': str(_level.get('unpack_table', '')), 'min_height': 86, 'placeholder_text': "'他': '人', '也'"},
		{'type': 'text_input', 'key': 'level:plot_table', 'label': '地板材质表（JSON 对象）', 'text': JSON.stringify(_level.get('plot_table', {}), '\t'), 'min_height': 92, 'commit': true, 'quick_chars': false, 'placeholder_text': '{"x1,y1:x2,y2": "材质id"}'},
		{'type': 'arrange_table', 'key': 'level:effective_arrange_table', 'rules': _level.get('effective_arrange_table', []), 'items': _object_names()},
		{'type': 'label', 'text': '地图大小', 'section': true},
		{'type': 'map_size', 'key': 'level:size', 'cols': int((_level.get('size', [32, 18]) as Array)[0]), 'rows': int((_level.get('size', [32, 18]) as Array)[1])},
		{'type': 'label', 'text': '最小 32 × 18（正好一屏），上限 256；改完立即生效，保存地图包时落盘。', 'size': 10},
		{'type': 'scene_manager', 'current': _level_id, 'entry': str(_meta.get('main', _level_id)), 'levels': _level_ids},
	]

func _apply_pack_value(key: String, value: Variant) -> void:
	match key:
		'pack:name', 'pack:version', 'pack:author', 'pack:intro':
			_meta[key.substr(5)] = str(value)
		'pack:main':
			var id := str(value)
			if _level_ids.has(id):
				_meta['main'] = id
				_set_transient_status('入口关卡已设为 %s · 保存后生效' % id, EditorTheme.C_MUTED)
		'pack:icon':
			if value is Array:
				_meta['icon'] = (value as Array).duplicate(true)
		'pack:auto_save':
			var flag := false
			if value is bool:
				flag = value
			elif value is Array and (value as Array).size() > 0:
				flag = bool((value as Array)[0])
			_set_auto_save(flag)
		'level:pack_table', 'level:unpack_table':
			_level[key.substr(6)] = str(value)
		'level:plot_table':
			var parsed = _json_parse_silent(str(value))
			if parsed is Dictionary:
				_level['plot_table'] = parsed
			else:
				_set_transient_status('地板材质表必须是 JSON 对象，原值未修改', EditorTheme.C_DANGER)
				_open_inspector()
		'level:effective_arrange_table':
			# 填空组件给的是规则数组：丢掉还没填字面的空行，其余原样收下
			var rules: Array = []
			for rule in (value if value is Array else []):
				if rule is Dictionary and str((rule as Dictionary).get('text', '')) != '':
					rules.append(rule)
			_level['effective_arrange_table'] = rules
			_set_transient_status('成句表已更新 · %d 条规则' % rules.size(), EditorTheme.C_MUTED)
		'level:size':
			if value is Array and (value as Array).size() >= 2:
				var arr: Array = value
				var cols := clampi(int(arr[0]), StageCanvas.MIN_COLS, StageCanvas.MAX_COLS)
				var rows := clampi(int(arr[1]), StageCanvas.MIN_ROWS, StageCanvas.MAX_ROWS)
				if _level.get('size') != [cols, rows]:
					_level['size'] = [cols, rows]
					_sync_stage_map_size()
					_set_transient_status('地图大小 %d × %d 格' % [cols, rows], EditorTheme.C_MUTED)
		_:
			pass

static func _json_parse_silent(text: String):
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data


## 未选中 = 地图控制台；单选玩家 = 玩家页；单选物件 = 预设/高级页。
func _open_inspector() -> void:
	if _panel == null:
		return
	# flush 期间被 _rename_item 反过来调用的递归重建：跳过，交给外层这一次做。
	if _inspector_flushing:
		return
	# 重建面板前先补提交「还在输入框里、尚未失焦」的编辑值。
	# 必须放在这里（而不是 set_specs 内）：此刻 _ins_item_id 仍指向被编辑的
	# 物件，_selection 可能已经切到别的物件了——若晚一步，flush 出的改名会
	# 落到新选中物件身上。改名「直接走人回档」就是旧输入框被 queue_free、
	# focus_exited 来不及触发导致的，这里兜住。
	_inspector_flushing = true
	_panel.flush_pending()
	_inspector_flushing = false
	var resources := ExternalResources.scan(_pack_path)
	if _selection.is_empty():
		_ins_item_id = -1
		_panel.set_specs(_map_console_specs(resources))
		return
	if _selection.size() != 1:
		_ins_item_id = -1
		_panel.set_specs([
			{'type': 'label', 'text': '已选中 %d 个物件' % _selection.size(), 'header': true, 'subtext': '可复制、粘贴或删除；编辑属性时请只选择一个'},
			{'type': 'label', 'text': '使用 Ctrl 调整多选，或右键查看操作', 'empty': true},
		])
		return
	var id := int(_selection[0])
	var it := _item_by_id(id)
	if it.is_empty():
		_ins_item_id = -1
		_panel.set_specs([
			{'type': 'label', 'text': '物件检查器', 'header': true, 'subtext': '当前选择已失效，请重新选择'},
			{'type': 'label', 'text': '从画布或左侧列表选择物件', 'empty': true},
		])
		return
	_ins_item_id = id
	if _is_player_id(id):
		_panel.set_specs(ItemTypes.player_specs(_player, _items, resources))
	else:
		_panel.set_specs(ItemTypes.specs_for(it, _items, resources))

## 检查器改值 → 内核字段写回（类型翻译集中在 ItemTypes.apply_value）
func _on_ins_value(key: String, value: Variant) -> void:
	if _ins_item_id < 0:
		if key.begins_with('pack:') or key.begins_with('level:'):
			_apply_pack_value(key, value)
		return
	var it := _item_by_id(_ins_item_id)
	if it.is_empty():
		return
	if key == 'name':
		if _is_player_id(_ins_item_id):
			_open_inspector()
			return
		if not _rename_item(_ins_item_id, str(value)):
			_open_inspector()
		return
	ItemTypes.apply_value(it, key, value)
	_refresh_items()
	if key == 'command_list' and not _is_player_id(_ins_item_id) \
			and ItemTypes.ensure_unique_binding(it, _items, _ins_item_id):
		_open_inspector()
		_set_transient_status('内部变量名重复，已自动改为唯一名称', EditorTheme.C_YELLOW)

func _rename_item(id: int, requested: String) -> bool:
	if _is_player_id(id):
		_set_transient_status('玩家名称固定为 player，不能改名', EditorTheme.C_DANGER)
		return false
	var it := _item_by_id(id)
	if it.is_empty():
		return false
	var desired := requested.strip_edges()
	if desired.is_empty():
		_set_transient_status('物件名不能为空', EditorTheme.C_DANGER)
		return false
	var old_name := str(it.get('name', ''))
	if desired == 'player':
		_set_transient_status('player 是内核保留名称', EditorTheme.C_DANGER)
		return false
	var actual := ItemTypes.unique_name(desired, _all_objects(), id)
	if actual.is_empty():
		_set_transient_status('这个名称不能使用', EditorTheme.C_DANGER)
		return false
	if actual == old_name:
		return true
	it['name'] = actual
	_refresh_items()
	_refresh_selection()
	_open_inspector()
	_set_transient_status('已命名为「%s」 · 请检查代码中的 &%s 引用' % [actual, old_name], EditorTheme.C_YELLOW)
	return true

func _set_transient_status(text: String, color: Color) -> void:
	if _status_tool != null:
		_status_tool.text = text
		_status_tool.add_theme_color_override('font_color', color)

func _show_rename_dialog(id: int) -> void:
	if _is_player_id(id):
		_set_transient_status('玩家名称固定为 player，不能改名', EditorTheme.C_DANGER)
		return
	var it := _item_by_id(id)
	if it.is_empty():
		return
	_rename_id = id
	if _rename_dialog == null:
		_rename_dialog = ConfirmationDialog.new()
		_rename_dialog.title = '物件改名'
		_rename_dialog.min_size = Vector2i(380, 130)
		_rename_dialog.get_ok_button().text = '确定'
		_rename_dialog.get_cancel_button().text = '取消'
		var box := VBoxContainer.new()
		box.add_theme_constant_override('separation', 10)
		_rename_dialog.add_child(box)
		var hint := CompBase.mk_label('名称用于代码中的 &名称 引用', CompBase.ui_font(), 12, EditorTheme.C_MUTED)
		box.add_child(hint)
		_rename_edit = LineEdit.new()
		_rename_edit.custom_minimum_size = Vector2(340, 34)
		_rename_edit.placeholder_text = '输入唯一物件名'
		_rename_edit.add_theme_font_override('font', EditorTheme.ui_font())
		box.add_child(_rename_edit)
		_rename_edit.text_submitted.connect(func(_text): _rename_dialog.get_ok_button().pressed.emit())
		_rename_dialog.confirmed.connect(_commit_rename_dialog)
		add_child(_rename_dialog)
	_rename_edit.text = str(it.get('name', ''))
	_rename_dialog.popup_centered()
	_rename_edit.grab_focus()
	_rename_edit.select_all()

func _commit_rename_dialog() -> void:
	if _rename_edit != null:
		_rename_item(_rename_id, _rename_edit.text)
	_rename_id = -1

func _on_ins_action(action: String, _source: CompBase) -> void:
	if action.begins_with('scene_enter:'):
		_enter_scene(action.substr(12))
		return
	if action.begins_with('scene_rename:'):
		_show_scene_dialog('rename', action.substr(13))
		return
	if action.begins_with('scene_delete:'):
		_confirm_delete_scene(action.substr(13))
		return
	match action:
		'scene_add':
			_show_scene_dialog('add')
		'delete_item':
			_delete_selection()
		'save':
			_save_pack(true)
		'open_hint_table':
			_open_hint_table()
		'manage_resources':
			_open_resource_manager()
		'browse_builtin_resources':
			_browse_builtin_resources()
		'convert_advanced_item', 'convert_program_item':
			var it := _item_by_id(_ins_item_id)
			if not it.is_empty():
				it['preset'] = 'program' if action == 'convert_program_item' else 'advanced'
				_open_inspector()
		'migrate_global_variable':
			var it := _item_by_id(_ins_item_id)
			if not it.is_empty() and ItemTypes.migrate_global_variable(it, _items):
				_refresh_items()
				_open_inspector()
				_set_transient_status('已迁移为全局变量，内部名：' + ItemTypes.binding_name(it), EditorTheme.C_TEAL)
			else:
				_set_transient_status('旧变量源码无法安全迁移，原代码未修改', EditorTheme.C_DANGER)
		_:
			pass

# ---------- 右键菜单 / 重叠浮层（自绘深色弹层，同顶栏风格） ----------

func _menu_panel_style() -> StyleBoxFlat:
	var panel := StyleBoxFlat.new()
	panel.bg_color = C_PANEL
	panel.border_color = C_BORDER
	panel.set_border_width_all(1)
	panel.content_margin_left = 4.0
	panel.content_margin_right = 4.0
	panel.content_margin_top = 5.0
	panel.content_margin_bottom = 5.0
	return panel

func _menu_row(popup: PopupPanel, label: String, key: String, enabled: bool, cb: Callable) -> Button:
	var row := Button.new()
	row.custom_minimum_size = Vector2(MENU_WIDTH, ROW_HEIGHT)
	row.focus_mode = Control.FOCUS_NONE
	row.disabled = not enabled
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	n.content_margin_left = 10.0
	n.content_margin_right = 10.0
	n.content_margin_top = 3.0
	n.content_margin_bottom = 3.0
	var h := StyleBoxFlat.new()
	h.bg_color = C_HOVER
	h.content_margin_left = 10.0
	h.content_margin_right = 10.0
	h.content_margin_top = 3.0
	h.content_margin_bottom = 3.0
	row.add_theme_stylebox_override('normal', n)
	row.add_theme_stylebox_override('hover', h)
	row.add_theme_stylebox_override('pressed', h)
	row.add_theme_stylebox_override('disabled', n)
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 10.0
	hb.offset_right = -10.0
	hb.add_theme_constant_override('separation', 24)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hb)
	var left := Label.new()
	left.text = label
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left.add_theme_font_override('font', _ui_font)
	left.add_theme_font_size_override('font_size', 13)
	left.add_theme_color_override('font_color', C_TEXT if enabled else C_DISABLED)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(left)
	var right := Label.new()
	right.text = key
	right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	right.add_theme_font_override('font', _ui_font)
	right.add_theme_font_size_override('font_size', 12)
	right.add_theme_color_override('font_color', C_KEY if enabled else C_DISABLED)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(right)
	row.pressed.connect(func():
		cb.call()
		popup.hide()
	)
	return row

## Windows 桌面右键风格：复制 / 粘贴 / 删除
func _show_context_menu(at: Vector2) -> void:
	if _ctx_menu != null:
		_ctx_menu.queue_free()
		_ctx_menu = null
	var p := PopupPanel.new()
	p.wrap_controls = true
	add_child(p)
	p.add_theme_stylebox_override('panel', _menu_panel_style())
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(MENU_WIDTH, 0.0)
	vb.add_theme_constant_override('separation', 1)
	p.add_child(vb)
	var single_id := int(_selection[0]) if _selection.size() == 1 else -1
	var can_rename := _selection.size() == 1 and not _is_player_id(single_id)
	var can_delete := false
	for id in _selection:
		if not _is_player_id(int(id)):
			can_delete = true
			break
	vb.add_child(_menu_row(p, '改名', 'F2', can_rename, _show_rename_dialog.bind(single_id)))
	vb.add_child(_make_separator())
	vb.add_child(_menu_row(p, '剪切', 'Ctrl+X', can_delete, _do_action.bind('cut')))
	vb.add_child(_menu_row(p, '复制', 'Ctrl+C', can_delete, _do_action.bind('copy')))
	vb.add_child(_menu_row(p, '粘贴', 'Ctrl+V', not _clipboard.is_empty(), _do_action.bind('paste')))
	vb.add_child(_menu_row(p, '复制坐标点', '', true, _do_action.bind('copy_point')))
	vb.add_child(_make_separator())
	vb.add_child(_menu_row(p, '删除', 'Delete', can_delete, _do_action.bind('delete')))
	_ctx_menu = p
	p.position = Vector2i(int(at.x), int(at.y))
	p.popup()

## 同格多层：选中时弹出重叠物件浮层（图4 风格），点选其一把它提到最上层
func _show_overlap(cell: Vector2i, hits: Array) -> void:
	if _overlap_menu != null:
		_overlap_menu.queue_free()
		_overlap_menu = null
	var p := PopupPanel.new()
	p.wrap_controls = true
	add_child(p)
	p.add_theme_stylebox_override('panel', _menu_panel_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override('separation', 2)
	# 重叠物件多时给固定高度、内部滚动：浮层不会长到屏幕外，避免后面的物件点不到。
	var rows_h := hits.size() * 32 + 4
	if rows_h > OVERLAP_MAX_H:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size = Vector2(0, OVERLAP_MAX_H)
		sc.add_child(vb)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_child(sc)
	else:
		p.add_child(vb)
	for it in hits:
		vb.add_child(_make_overlap_row(p, it, hits[0]))
	_overlap_menu = p
	if _stage == null:
		return
	var r: Rect2 = _stage.call('cell_global_rect', cell)
	p.position = Vector2i(int(r.position.x + r.size.x + 4.0), int(r.position.y))
	p.popup()

func _make_overlap_row(p: PopupPanel, it: Dictionary, top: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(200, OVERLAP_ROW_H)
	b.focus_mode = Control.FOCUS_NONE
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	n.content_margin_left = 8.0
	n.content_margin_right = 8.0
	n.content_margin_top = 3.0
	n.content_margin_bottom = 3.0
	var h: StyleBoxFlat = n.duplicate()
	h.bg_color = C_HOVER
	b.add_theme_stylebox_override('normal', n)
	b.add_theme_stylebox_override('hover', h)
	b.add_theme_stylebox_override('pressed', h)
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 8.0
	hb.offset_right = -8.0
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override('separation', 8)
	b.add_child(hb)
	var glyph := Label.new()
	# 浮层行只放单行摘要：物件 text 可能是几十格 × 几十行的大字面，原样塞进 Label
	# 会把这一行撑成一大块，把下面的物件挤出屏幕——大物件互相"踢皮球"、小物件点不到。
	glyph.text = _overlap_preview(str(it.get('text', '')))
	glyph.add_theme_font_override('font', _zpix_font())
	glyph.add_theme_font_size_override('font_size', 16)
	glyph.custom_minimum_size = Vector2(OVERLAP_GLYPH_W, 0)
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.clip_text = true
	glyph.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var col := Color.WHITE
	if Color.html_is_valid(str(it.get('text_color', '#FFFFFFFF'))):
		col = Color.html(str(it.get('text_color', '#FFFFFFFF')))
	glyph.add_theme_color_override('font_color', col)
	hb.add_child(glyph)
	var desc := Label.new()
	desc.text = str(it.get('name', ''))
	desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.add_theme_font_override('font', _ui_font)
	desc.add_theme_font_size_override('font_size', 12)
	desc.add_theme_color_override('font_color', C_TEXT)
	desc.clip_text = true
	desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hb.add_child(desc)
	# 注意：这里不能叫 top——函数参数 top 是「本格最上层物件」，同名会冲突。
	var tag := Label.new()
	tag.text = '置顶'
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.add_theme_font_override('font', _ui_font)
	tag.add_theme_font_size_override('font_size', 11)
	tag.add_theme_color_override('font_color', C_KEY)
	hb.add_child(tag)
	b.pressed.connect(_on_overlap_pick.bind(int(it.get('id', -1)), int(top.get('id', -1)), int(top.get('level', 0)), p))
	return b

## 浮层行的字面摘要：换行压成空格、超长截断加省略号，保证一行放得下。
func _overlap_preview(source: String) -> String:
	var flat := source.replace('\n', ' ').replace('\t', ' ').replace('＿', ' ')
	flat = flat.replace('&', ' ').strip_edges()
	while flat.find('  ') >= 0:
		flat = flat.replace('  ', ' ')
	if flat == '':
		return '（空白字面）'
	if flat.length() > 10:
		flat = flat.substr(0, 10) + '…'
	return flat

func _zpix_font() -> Font:
	const P := 'res://resources/fonts/Zpix-v3.1.6.ttf'
	if ResourceLoader.exists(P):
		var f := load(P) as Font
		if f != null:
			return f
	return ThemeDB.fallback_font

## 交换 level：被点的物件拿走"当前这一格最上层"的 level，最上层那个退到被点物件原来的
## level。不用 max+1 是因为反复置顶会把 level 无限顶大（内核 item.gd 把 level 钳在 0..2000，
## 顶过头会并级）；交换后数值总量不变，只有名次变。两者 level 相同（并级）时给被点的 +1，
## 保证它真的翻上去。
func _on_overlap_pick(id: int, top_id: int, top_level: int, p: PopupPanel) -> void:
	var picked: Dictionary = {}
	var top: Dictionary = {}
	for it in _all_objects():
		var iid := int(it.get('id', -1))
		if iid == id:
			picked = it
		elif iid == top_id:
			top = it
	if picked.is_empty():
		p.hide()
		return
	if top_id != id and not top.is_empty():
		var picked_level := int(picked.get('level', 0))
		top['level'] = picked_level
		picked['level'] = top_level if top_level > picked_level else top_level + 1
	_selection = [id]
	_refresh_items()
	_refresh_selection()
	_open_inspector()
	p.hide()

## 把底部纯色留白垫到与 Windows 任务栏等高。
## 全屏时任务栏会盖住视口底部一段：取「屏幕高 − 可用区高」得任务栏物理高度，
## 再按 canvas_items + expand 的内容缩放换算成逻辑像素（色块 custom_minimum_size 用逻辑坐标）。
## 取不到（headless / 任务栏自动隐藏）则回退到 40。
func _fit_bottom_spacer_to_taskbar() -> void:
	var spacer := get_node_or_null('ColorRect/底部留白') as Control
	if spacer == null:
		return
	var fallback := 40.0
	var screen := get_window().current_screen
	if screen < 0:
		screen = DisplayServer.get_primary_screen()
	var taskbar_px := 0
	if DisplayServer.get_screen_count() > 0:
		taskbar_px = DisplayServer.screen_get_size(screen).y - DisplayServer.screen_get_usable_rect(screen).size.y
	if taskbar_px <= 0:
		spacer.custom_minimum_size.y = fallback
		return
	# 物理像素 → 逻辑像素：缩放系数 = min(窗口宽/内容宽, 窗口高/内容高)
	var css := get_window().content_scale_size
	var ws := get_window().size
	var scale := 1.0
	if css.x > 0 and css.y > 0 and ws.x > 0 and ws.y > 0:
		scale = minf(float(ws.x) / float(css.x), float(ws.y) / float(css.y))
	if scale <= 0.0:
		scale = 1.0
	spacer.custom_minimum_size.y = float(taskbar_px) / scale

# ---------- 构建 ----------

func _ready() -> void:
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_window().content_scale_size = Vector2i(1920, 1080)
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	call_deferred('_fit_bottom_spacer_to_taskbar')
	_setup_workspace_style()
	_ui_font = EditorTheme.ui_font()
	_setup_object_list()
	_setup_placement()
	_setup_canvas_controls()
	_setup_inspector()
	_load_pack()
	_refresh_items()
	_refresh_selection()
	_open_inspector()
	var hb := get_node_or_null('ColorRect/顶栏/HBoxContainer')
	if hb == null:
		push_warning('editor_shell: 找不到顶栏 HBoxContainer')
		return
	for c in hb.get_children():
		if c is Button:
			_buttons.append(c as Button)
	if _buttons.size() != MENUS.size():
		push_warning('editor_shell: 顶栏按钮数与 MENUS 条目数不一致（%d vs %d）' % [_buttons.size(), MENUS.size()])
	for i in range(_buttons.size()):
		var b: Button = _buttons[i]
		_title_normal.append(b.get_theme_stylebox('normal'))
		_popups.append(_build_popup(i))
		var idx: int = i
		b.pressed.connect(func(): _toggle_menu(idx))
		b.mouse_entered.connect(func():
			if _open >= 0 and _open != idx:
				_show_menu(idx)
		)

func _load_ui_font() -> Font:
	const P := 'res://resources/fonts/Noto-Sans-SC-Bold-2.ttf'
	if ResourceLoader.exists(P):
		var f := load(P) as Font
		if f != null:
			return f
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(['Microsoft YaHei', 'Noto Sans SC', 'SimHei', 'sans-serif'])
	return sf

func _build_popup(index: int) -> PopupPanel:
	var p := PopupPanel.new()
	p.name = 'Menu%d' % index
	p.wrap_controls = true
	add_child(p)

	var panel := StyleBoxFlat.new()
	panel.bg_color = C_PANEL
	panel.border_color = C_BORDER
	panel.set_border_width_all(1)
	panel.content_margin_left = 4.0
	panel.content_margin_right = 4.0
	panel.content_margin_top = 5.0
	panel.content_margin_bottom = 5.0
	p.add_theme_stylebox_override('panel', panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override('separation', 1)
	vb.custom_minimum_size = Vector2(MENU_WIDTH, 0.0)
	p.add_child(vb)

	var items: Array = MENUS[index]['items']
	for it in items:
		if bool(it.get('sep', false)):
			vb.add_child(_make_separator())
		else:
			vb.add_child(_make_item(it))

	p.popup_hide.connect(func():
		if _open == index:
			_open = -1
			_refresh_titles()
	)
	return p

func _make_separator() -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override('margin_left', 8)
	m.add_theme_constant_override('margin_right', 8)
	m.add_theme_constant_override('margin_top', 4)
	m.add_theme_constant_override('margin_bottom', 4)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := ColorRect.new()
	line.color = C_SEP
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(line)
	return m

func _make_item(it: Dictionary) -> Control:
	var on := bool(it.get('on', true))
	var label := str(it.get('label', ''))
	var key := str(it.get('key', ''))
	var arrow := bool(it.get('arrow', false))
	var act := str(it.get('act', ''))

	var row := Button.new()
	row.custom_minimum_size = Vector2(MENU_WIDTH, ROW_HEIGHT)
	row.focus_mode = Control.FOCUS_NONE
	row.disabled = not on
	row.mouse_filter = Control.MOUSE_FILTER_STOP

	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	n.content_margin_left = 10.0
	n.content_margin_right = 10.0
	n.content_margin_top = 3.0
	n.content_margin_bottom = 3.0
	var h := StyleBoxFlat.new()
	h.bg_color = C_HOVER
	h.content_margin_left = 10.0
	h.content_margin_right = 10.0
	h.content_margin_top = 3.0
	h.content_margin_bottom = 3.0
	row.add_theme_stylebox_override('normal', n)
	row.add_theme_stylebox_override('hover', h)
	row.add_theme_stylebox_override('pressed', h)
	row.add_theme_stylebox_override('disabled', n)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 10.0
	hb.offset_right = -10.0
	hb.offset_top = 0.0
	hb.offset_bottom = 0.0
	hb.add_theme_constant_override('separation', 24)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hb)

	var left := Label.new()
	left.text = label
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left.add_theme_font_override('font', _ui_font)
	left.add_theme_font_size_override('font_size', 13)
	left.add_theme_color_override('font_color', C_TEXT if on else C_DISABLED)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(left)

	var right := Label.new()
	right.text = '→' if arrow else key
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	right.add_theme_font_override('font', _ui_font)
	right.add_theme_font_size_override('font_size', 12)
	right.add_theme_color_override('font_color', C_KEY if on else C_DISABLED)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(right)

	row.pressed.connect(func():
		_hide_menu()
		_do_action(act)
	)
	return row

# ---------- 打开 / 关闭 ----------

func _toggle_menu(i: int) -> void:
	if _open == i:
		_hide_menu()
	else:
		_show_menu(i)

func _show_menu(i: int) -> void:
	if i < 0 or i >= _popups.size():
		return
	var prev := _open
	if prev >= 0 and prev != i:
		_open = -1
		_popups[prev].hide()
	_open = i
	var b: Button = _buttons[i]
	var r := b.get_global_rect()
	var p: PopupPanel = _popups[i]
	p.position = Vector2i(int(r.position.x), int(r.position.y + r.size.y))
	p.popup()
	_refresh_titles()

func _hide_menu() -> void:
	var i := _open
	_open = -1
	if i >= 0:
		_popups[i].hide()
	_refresh_titles()

func _refresh_titles() -> void:
	for i in range(_buttons.size()):
		var b: Button = _buttons[i]
		if i == _open:
			b.add_theme_stylebox_override('normal', _active_title_style(i))
		else:
			b.add_theme_stylebox_override('normal', _title_normal[i])

func _active_title_style(i: int) -> StyleBox:
	var base := _title_normal[i] as StyleBoxFlat
	if base == null:
		var fallback := StyleBoxFlat.new()
		fallback.bg_color = C_HOVER
		return fallback
	var s: StyleBoxFlat = base.duplicate()
	s.bg_color = base.bg_color.lightened(0.14)
	return s

# ---------- 快捷键 ----------

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ek := event as InputEventKey
	if not ek.pressed or ek.echo:
		return
	if ek.keycode == KEY_ESCAPE and _stage != null and bool(_stage.call('is_item_dragging')):
		get_viewport().set_input_as_handled()
		_stage.call('cancel_item_drag')
		return
	if ek.keycode == KEY_F2 and _selection.size() == 1:
		get_viewport().set_input_as_handled()
		_show_rename_dialog(int(_selection[0]))
		return
	if ek.keycode == KEY_ESCAPE and _tool != '':
		get_viewport().set_input_as_handled()
		_select_tool(_tool)
		return
	for menu in MENUS:
		for it in menu['items']:
			if not bool(it.get('on', true)):
				continue
			var spec := str(it.get('key', ''))
			if spec == '' or not _key_matches(ek, spec):
				continue
			get_viewport().set_input_as_handled()
			_hide_menu()
			_do_action(str(it.get('act', '')))
			return

func _key_matches(ek: InputEventKey, spec: String) -> bool:
	var need_ctrl := false
	var need_shift := false
	var need_alt := false
	var key := ''
	for part in spec.split('+'):
		match part:
			'Ctrl':
				need_ctrl = true
			'Shift':
				need_shift = true
			'Alt':
				need_alt = true
			_:
				key = part
	if ek.ctrl_pressed != need_ctrl:
		return false
	if ek.shift_pressed != need_shift:
		return false
	if ek.alt_pressed != need_alt:
		return false
	if key == '':
		return false
	var code := OS.find_keycode_from_string(key)
	if code == 0 and key.length() == 1:
		code = key.to_upper().unicode_at(0)
	if code == 0:
		return false
	return ek.keycode == code or ek.physical_keycode == code

# ---------- 动作分发 ----------

func _do_action(act: String) -> void:
	match act:
		'back_home':
			get_tree().change_scene_to_file('res://launcher/main.tscn')
		'quit':
			get_tree().quit()
		'open_pack_dir':
			_open_pack_dir()
		'run_game':
			_launch(true)
		'run_release':
			_launch(false)
		'run_current_map':
			_launch_current_map()
		'copy':
			_copy_selection()
		'paste':
			_paste()
		'copy_point':
			_copy_point()
		'cut':
			_cut_selection()
		'delete':
			_delete_selection()
		'save', 'save_all':
			_save_pack(true)
		_:
			# 其余动作等检查器 / 数据层接好后在上面补分支；先只发信号，不假装实现
			action_requested.emit(act)

func _launcher() -> Node:
	return get_node_or_null('/root/Launcher')

func _open_pack_dir() -> void:
	var l := _launcher()
	if l == null:
		return
	var d := str(l.get('editor_pack_path'))
	if d != '' and DirAccess.dir_exists_absolute(d):
		OS.shell_open(d)

func _launch(want_debug: bool, main_map: String = '') -> void:
	var l := _launcher()
	if l == null or not l.has_method('launch'):
		return
	var pack := str(l.get('editor_pack_path'))
	if pack == '':
		return
	_save_pack(false)
	var old: bool = bool(l.get('debug'))
	l.set('debug', want_debug)
	var err := str(l.call('launch', pack, main_map))
	l.set('debug', old)
	if err != '':
		push_warning('editor_shell: 启动内核失败 - ' + err)

## 以当前正在编辑的关卡直进内核：把 _level_id 作为 main_map 写进握手文件，
## 内核 MapLoader 的 main_map 优先级最高，跳过存档/元数据.main，直接进这张图。
func _launch_current_map() -> void:
	if _level_id == '':
		push_warning('editor_shell: 没有当前地图，无法直进')
		return
	_launch(true, _level_id)
