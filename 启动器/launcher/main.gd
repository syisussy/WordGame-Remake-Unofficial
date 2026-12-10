extends Control

## 文字遊戲重做版 · 啟動器（複用舊版界面，雙進程聯合）
## 與內核的契約：把所選地圖包路徑寫入 %DOCUMENTS%/Word Game Redo/run_level.json
## （{path, debug}，debug 由「調試模式」開關決定），再拉起內核進程：
##   1) 設置裡指定了內核 → Launcher.launch()（Godot exe --path 遊戲項目 / 導出 exe）
##   2) 未設置 → 兜底同目錄 run_game.exe；沒有 exe 時退回
##      godot.exe --main-pack run_game.pck（需完整 Godot 執行檔，匯出模板不支援）
## 地圖包統一放在設置的 maps 根目錄（默認 文檔/Word Game Redo/maps/）。
## 「編輯地圖包」進入編輯器場景（editor/editor_shell.tscn，新版節點搭建 UI）。

const BASE_DIR_NAME := "Word Game Redo"   # 兜底讀檔用；正式路徑一律走 Launcher.base_dir()
const RUN_LEVEL_FILE := "run_level.json"
const META_FILE := "元数据.json"
const HINT_FILE := "提示表.json"
const MAPS_DIR_NAME := "地图组"
const ARCHIVE_DIR_NAME := "存档"
const DATA_FILE := "save_data.json"
const GAME_EXE := "run_game.exe"
const GAME_RUNTIME := "godot.exe"
const GAME_PCK := "run_game.pck"
const EDITOR_SCENE := "res://editor/editor_shell.tscn"
const ZPIX_FONT_PATH := "res://resources/fonts/Zpix-v3.1.6.ttf"

var base_dir := ""
var packs_dir := ""
var packs: Array = []
var current_pack: Dictionary = {}
var current_run_path := ""
var pending_confirm: Callable = Callable()

var theme_ref: Theme
var bold_font: Font

var base_dir_label: Label
var status_label: Label
var pack_list: ItemList
var pack_search: LineEdit
## 搜索過濾後的可見包（元素是 packs 裡的字典）；pack_list 的索引對應這裡
var view_packs: Array = []
var pack_icon: IconGrid
var pack_name_label: Label
var pack_meta_label: Label
var pack_author_label: Label
var pack_intro_label: Label
var pack_path_label: Label
var levels_label: Label
var launch_button: Button
var edit_pack_button: Button
var delete_pack_button: Button
var debug_button: Button
var save_info_label: Label
var save_list: ItemList
var delete_save_button: Button
var clear_saves_button: Button
var clear_data_button: Button
var open_saves_button: Button

var confirm_dialog: ConfirmationDialog
var zip_dialog: FileDialog
var folder_dialog: FileDialog
var settings_dialog: AcceptDialog
var settings_file_dialog: FileDialog
var settings_dir_dialog: FileDialog
var settings_target: LineEdit = null
var exe_edit: LineEdit
var project_edit: LineEdit
var maps_edit: LineEdit
var new_pack_dialog: AcceptDialog
var new_pack_edit: LineEdit


func _ready() -> void:
	get_window().min_size = Vector2i(1040, 700)
	theme_ref = _make_theme()
	bold_font = _make_font(700)
	theme = theme_ref
	_build_ui()
	_build_dialogs()
	_refresh()


# ---------- 主題與基礎 UI ----------

## UI 字体：优先用项目自带的 Zpix 像素字体（官方二代那种点阵味道），
## 资源缺失时才退回系统黑体。weight 只对兜底字体生效——Zpix 没有字重变体，
## 标题的"重"靠字号和颜色区分。
func _make_font(weight: int = 400) -> Font:
	if ResourceLoader.exists(ZPIX_FONT_PATH):
		var zpix := load(ZPIX_FONT_PATH)
		if zpix is Font:
			return zpix
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC",
		"PingFang SC", "SimHei", "sans-serif",
	])
	font.font_weight = weight
	return font


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = _make_font()
	t.default_font_size = 15

	t.set_color("font_color", "Label", Color("#e8e2d6"))
	t.set_color("font_color", "Button", Color("#e8e2d6"))
	t.set_color("font_hover_color", "Button", Color("#fff4d6"))
	t.set_color("font_pressed_color", "Button", Color("#fff4d6"))
	t.set_color("font_disabled_color", "Button", Color("#6e675b"))
	t.set_color("font_color", "ItemList", Color("#ddd6c8"))
	t.set_color("font_selected_color", "ItemList", Color("#fff4d6"))
	t.set_color("default_color", "RichTextLabel", Color("#e8e2d6"))
	t.set_font_size("normal_font_size", "RichTextLabel", 15)
	t.set_font_size("font_size", "Button", 15)

	t.set_stylebox("normal", "Button", _box("#232019", "#3b352a"))
	t.set_stylebox("hover", "Button", _box("#2f2a21", "#d8b25a"))
	t.set_stylebox("pressed", "Button", _box("#3a3327", "#d8b25a"))
	t.set_stylebox("disabled", "Button", _box("#1a1917", "#26231d"))
	t.set_stylebox("focus", "Button", _outline("#d8b25a"))

	t.set_stylebox("panel", "PanelContainer", _box("#181715", "#2c2923", 8, Vector4(18, 16, 18, 16)))

	t.set_stylebox("panel", "ItemList", _box("#141312", "#2c2923", 8, Vector4(6, 6, 6, 6)))
	t.set_stylebox("selected", "ItemList", _box("#3a3327", "#d8b25a", 6, Vector4(10, 7, 10, 7)))
	t.set_stylebox("selected_focus", "ItemList", _box("#3a3327", "#d8b25a", 6, Vector4(10, 7, 10, 7)))
	t.set_stylebox("focus", "ItemList", _outline("#d8b25a"))
	t.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	t.set_constant("v_separation", "ItemList", 6)

	return t


func _box(bg: String, border: String, radius := 6,
		margins := Vector4(14, 8, 14, 8)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(bg)
	sb.border_color = Color(border)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margins.x
	sb.content_margin_top = margins.y
	sb.content_margin_right = margins.z
	sb.content_margin_bottom = margins.w
	return sb


func _outline(color: String) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(color)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	return sb


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#111110")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	root.add_child(_build_header())

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 380
	split.add_theme_constant_override("separation", 16)
	root.add_child(split)
	split.add_child(_build_left())
	split.add_child(_build_right())

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", Color("#8f887a"))
	status_label.text = "準備就緒"
	root.add_child(status_label)

	pack_list.grab_focus()


func _build_header() -> Control:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)

	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 2)
	head.add_child(titles)

	var title := Label.new()
	title.text = "文字遊戲 · 啟動器"
	title.add_theme_font_override("font", bold_font)
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("#d8b25a"))
	titles.add_child(title)

	base_dir_label = Label.new()
	base_dir_label.add_theme_font_size_override("font_size", 12)
	base_dir_label.add_theme_color_override("font_color", Color("#8f887a"))
	titles.add_child(base_dir_label)

	var refresh := _button("刷新")
	refresh.pressed.connect(_refresh)
	head.add_child(refresh)

	var new_pack := _button("新建地圖包")
	new_pack.pressed.connect(_open_new_pack_dialog)
	head.add_child(new_pack)

	var import_zip := _button("導入 ZIP")
	import_zip.pressed.connect(_pick_zip)
	head.add_child(import_zip)

	var import_dir := _button("導入資料夾")
	import_dir.pressed.connect(_pick_folder)
	head.add_child(import_dir)

	var open_dir := _button("打開 maps")
	open_dir.pressed.connect(_open_base_dir)
	head.add_child(open_dir)

	# 右側：調試模式開關 + 設置
	var spacer := Control.new()
	head.add_child(spacer)

	debug_button = _button("調試模式：開")
	debug_button.toggle_mode = true
	debug_button.button_pressed = Launcher.debug
	debug_button.toggled.connect(_on_debug_toggled)
	debug_button.tooltip_text = "寫進 run_level.json 的 debug 標記：\n開 = 內核存檔只進內存（創作測試用）\n關 = 正常遊玩，存檔照常落盤"
	head.add_child(debug_button)

	var settings_btn := _button("設置")
	settings_btn.pressed.connect(_open_settings)
	head.add_child(settings_btn)

	return head


func _build_left() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 8)

	box.add_child(_section_label("地圖包"))

	pack_search = LineEdit.new()
	pack_search.placeholder_text = "搜索地圖包名 / 作者名…"
	pack_search.clear_button_enabled = true
	pack_search.tooltip_text = "同時匹配包名與作者名，不區分大小寫；清空即顯示全部。"
	pack_search.text_changed.connect(_on_pack_search_changed)
	box.add_child(pack_search)

	pack_list = ItemList.new()
	pack_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pack_list.item_selected.connect(_on_pack_selected)
	pack_list.item_activated.connect(_on_pack_activated)
	box.add_child(pack_list)

	var hint := Label.new()
	hint.text = "● 表示目前 run_level.json 指向的包；雙擊可直接啟動。\n" \
			+ "搜索框同時匹配地圖包名與作者名，清空即恢復全部。\n" \
			+ "調試模式開啟時啟動的遊戲不產生任何存檔（創作測試用）。\n" \
			+ "ZIP 包由遊戲解壓載入，存檔不在此管理。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color("#777062"))
	box.add_child(hint)

	return box


func _build_right() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)

	var detail := PanelContainer.new()
	box.add_child(detail)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 6)
	detail.add_child(dv)

	# 標題行：icon 元數據 5×5 文字方陣圖標 + 名稱/信息
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 14)
	dv.add_child(head_row)

	pack_icon = IconGrid.new(_make_font())
	pack_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head_row.add_child(pack_icon)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_col.add_theme_constant_override("separation", 4)
	head_row.add_child(title_col)

	pack_name_label = Label.new()
	pack_name_label.add_theme_font_override("font", bold_font)
	pack_name_label.add_theme_font_size_override("font_size", 24)
	pack_name_label.add_theme_color_override("font_color", Color("#f3ead6"))
	title_col.add_child(pack_name_label)

	pack_meta_label = Label.new()
	pack_meta_label.add_theme_font_size_override("font_size", 12)
	pack_meta_label.add_theme_color_override("font_color", Color("#b9a97f"))
	title_col.add_child(pack_meta_label)

	# 作者 + 标签：元数据里有才显示（编辑器目前只会写 author，tags 可手工填）
	pack_author_label = Label.new()
	pack_author_label.add_theme_font_size_override("font_size", 12)
	pack_author_label.add_theme_color_override("font_color", Color("#8f887a"))
	pack_author_label.visible = false
	title_col.add_child(pack_author_label)

	pack_intro_label = Label.new()
	pack_intro_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pack_intro_label.custom_minimum_size = Vector2(0, 52)
	pack_intro_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pack_intro_label.add_theme_color_override("font_color", Color("#d5cec0"))
	dv.add_child(pack_intro_label)

	pack_path_label = Label.new()
	pack_path_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	pack_path_label.add_theme_font_size_override("font_size", 11)
	pack_path_label.add_theme_color_override("font_color", Color("#777062"))
	dv.add_child(pack_path_label)

	levels_label = Label.new()
	levels_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	levels_label.add_theme_font_size_override("font_size", 12)
	levels_label.add_theme_color_override("font_color", Color("#a89f8e"))
	dv.add_child(levels_label)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	dv.add_child(actions)

	launch_button = _button("啟動遊戲", true)
	launch_button.custom_minimum_size = Vector2(150, 42)
	launch_button.pressed.connect(_launch_game)
	actions.add_child(launch_button)

	edit_pack_button = _button("編輯地圖包")
	edit_pack_button.pressed.connect(_edit_pack)
	edit_pack_button.tooltip_text = "進入內聯地圖編輯器（ZIP 包不支援）"
	actions.add_child(edit_pack_button)

	delete_pack_button = _button("刪除地圖包")
	delete_pack_button.pressed.connect(_delete_pack)
	actions.add_child(delete_pack_button)

	var save_head := HBoxContainer.new()
	box.add_child(save_head)
	save_head.add_child(_section_label("存檔"))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_head.add_child(spacer)

	save_info_label = Label.new()
	save_info_label.add_theme_font_size_override("font_size", 12)
	save_info_label.add_theme_color_override("font_color", Color("#8f887a"))
	save_head.add_child(save_info_label)

	save_list = ItemList.new()
	save_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	save_list.custom_minimum_size = Vector2(0, 140)
	save_list.item_selected.connect(_on_save_selected)
	box.add_child(save_list)

	var save_actions := HBoxContainer.new()
	save_actions.add_theme_constant_override("separation", 8)
	box.add_child(save_actions)

	delete_save_button = _button("刪除選中存檔")
	delete_save_button.pressed.connect(_delete_selected_save)
	save_actions.add_child(delete_save_button)

	clear_saves_button = _button("清空本圖存檔")
	clear_saves_button.pressed.connect(_clear_saves)
	save_actions.add_child(clear_saves_button)

	clear_data_button = _button("清除續玩進度")
	clear_data_button.pressed.connect(_clear_data_json)
	save_actions.add_child(clear_data_button)

	open_saves_button = _button("打開存檔資料夾")
	open_saves_button.pressed.connect(_open_saves_dir)
	save_actions.add_child(open_saves_button)

	return box


func _section_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", bold_font)
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color("#b9a97f"))
	return l


func _button(text: String, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	if accent:
		b.add_theme_stylebox_override("normal", _box("#d8b25a", "#e8c977"))
		b.add_theme_stylebox_override("hover", _box("#e8c977", "#f3d995"))
		b.add_theme_stylebox_override("pressed", _box("#c39d45", "#d8b25a"))
		b.add_theme_stylebox_override("disabled", _box("#3a352a", "#4a4335"))
		b.add_theme_color_override("font_color", Color("#1a1712"))
		b.add_theme_color_override("font_hover_color", Color("#1a1712"))
		b.add_theme_color_override("font_pressed_color", Color("#1a1712"))
		b.add_theme_color_override("font_disabled_color", Color("#7d7464"))
		b.add_theme_font_override("font", bold_font)
		b.add_theme_font_size_override("font_size", 16)
	return b


func _build_dialogs() -> void:
	confirm_dialog = ConfirmationDialog.new()
	confirm_dialog.title = "確認"
	confirm_dialog.ok_button_text = "確認"
	confirm_dialog.cancel_button_text = "取消"
	confirm_dialog.theme = theme_ref
	add_child(confirm_dialog)
	confirm_dialog.confirmed.connect(_on_confirmed)

	zip_dialog = FileDialog.new()
	zip_dialog.title = "選擇 ZIP 地圖包"
	zip_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	zip_dialog.access = FileDialog.ACCESS_FILESYSTEM
	zip_dialog.use_native_dialog = true
	zip_dialog.add_filter("*.zip", "ZIP 地圖包")
	zip_dialog.file_selected.connect(_on_zip_selected)
	add_child(zip_dialog)

	folder_dialog = FileDialog.new()
	folder_dialog.title = "選擇地圖包資料夾"
	folder_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	folder_dialog.access = FileDialog.ACCESS_FILESYSTEM
	folder_dialog.use_native_dialog = true
	folder_dialog.dir_selected.connect(_on_dir_selected)
	add_child(folder_dialog)

	_build_settings_dialog()
	_build_new_pack_dialog()


func _build_new_pack_dialog() -> void:
	new_pack_dialog = AcceptDialog.new()
	new_pack_dialog.title = "新建地圖包"
	new_pack_dialog.theme = theme_ref
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	new_pack_dialog.add_child(vb)
	var tip := Label.new()
	tip.text = "包名將作為 maps 下的資料夾名，同時是默認的元數據 name。"
	tip.add_theme_font_size_override("font_size", 12)
	tip.add_theme_color_override("font_color", Color("#8f887a"))
	vb.add_child(tip)
	new_pack_edit = LineEdit.new()
	new_pack_edit.placeholder_text = "我的新地圖包"
	new_pack_edit.custom_minimum_size = Vector2(320, 0)
	vb.add_child(new_pack_edit)
	add_child(new_pack_dialog)
	new_pack_dialog.ok_button_text = "創建"
	new_pack_dialog.get_ok_button().pressed.connect(_on_new_pack_confirmed)


func _build_settings_dialog() -> void:
	settings_dialog = AcceptDialog.new()
	settings_dialog.title = "設置（雙進程聯合）"
	settings_dialog.theme = theme_ref

	exe_edit = LineEdit.new()
	project_edit = LineEdit.new()
	maps_edit = LineEdit.new()
	# 输入框回车也立即落盘
	for e: LineEdit in [exe_edit, project_edit, maps_edit]:
		e.text_submitted.connect(func(_t: String): _apply_settings_from_edits())

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(560, 0)
	vb.add_theme_constant_override("separation", 10)
	settings_dialog.add_child(vb)

	vb.add_child(_settings_row("內核 exe（開發期填 Godot 引擎 exe，正式版填導出的遊戲 exe）",
			exe_edit, true))
	vb.add_child(_settings_row("遊戲項目路徑（開發期內核直跑項目用 --path；導出 exe 可留空）",
			project_edit, false))
	vb.add_child(_settings_row("maps 根目錄（地圖包統一放在它的子目錄下）",
			maps_edit, false))

	var tip := Label.new()
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.text = "啟動流程：寫 文檔/Word Game Redo/run_level.json（含調試模式標記）" \
			+ "→ 用上面的內核 exe 拉起獨立遊戲進程。未填內核 exe 時，" \
			+ "兜底找啟動器同目錄的 run_game.exe / godot.exe + run_game.pck。"
	tip.add_theme_font_size_override("font_size", 11)
	tip.add_theme_color_override("font_color", Color("#777062"))
	vb.add_child(tip)

	add_child(settings_dialog)
	settings_dialog.ok_button_text = "保存"
	# 任何出口都落盘：点保存、X/Esc 关闭、输入框回车，全部持久化
	settings_dialog.confirmed.connect(_on_settings_saved)
	settings_dialog.canceled.connect(func():
		_apply_settings_from_edits()
		_refresh()
		status("設置已保存（關閉視窗也會保存）"))

	settings_file_dialog = FileDialog.new()
	settings_file_dialog.title = "選擇內核 exe"
	settings_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	settings_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	settings_file_dialog.add_filter("*.exe", "可執行檔")
	settings_file_dialog.file_selected.connect(func(path: String):
		if settings_target != null:
			settings_target.text = path
		_apply_settings_from_edits()
		_refresh()
		status("已保存：" + path)
	)
	add_child(settings_file_dialog)

	settings_dir_dialog = FileDialog.new()
	settings_dir_dialog.title = "選擇資料夾"
	settings_dir_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	settings_dir_dialog.access = FileDialog.ACCESS_FILESYSTEM
	settings_dir_dialog.dir_selected.connect(func(path: String):
		if settings_target != null:
			settings_target.text = path
		_apply_settings_from_edits()
		_refresh()
		status("已保存：" + path)
	)
	add_child(settings_dir_dialog)


func _settings_row(text: String, edit: LineEdit, is_file: bool) -> Control:
	edit.custom_minimum_size = Vector2(0, 0)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color("#b9a97f"))
	col.add_child(l)
	col.add_child(edit)
	row.add_child(col)
	var browse := _button("瀏覽…")
	browse.pressed.connect(func():
		settings_target = edit
		if is_file:
			settings_file_dialog.popup_centered_ratio(0.6)
		else:
			settings_dir_dialog.popup_centered_ratio(0.6)
	)
	row.add_child(browse)
	return row


# ---------- 掃描與展示 ----------

func _refresh() -> void:
	base_dir = Launcher.base_dir()
	packs_dir = Launcher.maps_root
	DirAccess.make_dir_recursive_absolute(packs_dir)
	base_dir_label.text = packs_dir
	base_dir_label.tooltip_text = packs_dir
	_sync_debug_button()

	var prefer := "" if current_pack.is_empty() else str(current_pack["path"])
	current_run_path = _read_run_level()
	packs = _scan_packs()
	_rebuild_pack_list(prefer)
	_update_search_status()


func _sync_debug_button() -> void:
	if debug_button != null:
		debug_button.button_pressed = Launcher.debug
		debug_button.text = "調試模式：" + ("開" if Launcher.debug else "關")


func _scan_packs() -> Array:
	var out: Array = []
	var dir := DirAccess.open(packs_dir)
	if dir == null:
		return out

	var dirs := dir.get_directories()
	dirs.sort()
	for folder in dirs:
		if folder.begins_with("."):
			continue
		var path := packs_dir.path_join(folder)
		if FileAccess.file_exists(path.path_join(META_FILE)):
			out.append(_read_pack_info(path))

	var files := dir.get_files()
	files.sort()
	for file in files:
		if file.get_extension().to_lower() == "zip":
			out.append(_read_pack_info(packs_dir.path_join(file)))

	out.sort_custom(func(a, b):
		return str(a["name"]).nocasecmp_to(str(b["name"])) < 0)
	return out


func _read_pack_info(path: String) -> Dictionary:
	var is_zip := path.get_extension().to_lower() == "zip"
	var info := {
		"path": path,
		"is_zip": is_zip,
		"name": path.get_file().get_basename() if is_zip else path.get_file(),
		"version": "",
		"author": "",
		"tags": [],
		"intro": "",
		"main": "",
		"icon": [],
		"levels": [],
		"hints": 0,
		"error": "",
	}

	var meta = null
	if is_zip:
		var zip := ZIPReader.new()
		if zip.open(path) != OK:
			info["error"] = "無法開啟 ZIP"
			return info
		var files := zip.get_files()
		var zip_root = _zip_pack_root(files)
		if zip_root == null:
			info["error"] = "ZIP 內缺少 " + META_FILE
			zip.close()
			return info
		var root_prefix := str(zip_root)
		meta = _parse_json_text(zip.read_file(root_prefix + META_FILE).get_string_from_utf8())
		if (root_prefix + HINT_FILE) in files:
			var hints = _parse_json_text(
					zip.read_file(root_prefix + HINT_FILE).get_string_from_utf8())
			if hints is Dictionary:
				info["hints"] = hints.size()
		var level_ids: Array = []
		for entry in files:
			var normalized := str(entry).replace("\\", "/")
			var prefix := root_prefix + MAPS_DIR_NAME + "/"
			if normalized.begins_with(prefix) and normalized.ends_with(".json"):
				level_ids.append(normalized.get_file().get_basename())
		level_ids.sort()
		info["levels"] = level_ids
		zip.close()
	else:
		meta = _read_json(path.path_join(META_FILE))
		var maps := DirAccess.open(path.path_join(MAPS_DIR_NAME))
		if maps != null:
			var level_ids: Array = []
			for file in maps.get_files():
				if file.ends_with(".json"):
					level_ids.append(file.get_basename())
			level_ids.sort()
			info["levels"] = level_ids
		var hints = _read_json(path.path_join(HINT_FILE))
		if hints is Dictionary:
			info["hints"] = hints.size()

	if meta is Dictionary:
		info["name"] = str(meta.get("name", info["name"]))
		info["version"] = str(meta.get("version", ""))
		info["author"] = str(meta.get("author", "")).strip_edges()
		info["tags"] = _read_tags(meta.get("tags", null))
		info["intro"] = str(meta.get("intro", ""))
		info["main"] = str(meta.get("main", ""))
		if meta.has("icon") and meta["icon"] is Array:
			info["icon"] = meta["icon"]
	else:
		info["error"] = META_FILE + " 解析失敗"

	return info


## 元数据 tags：标准写法是字符串数组；也兼容「，,、」分隔的单个字符串。
## 目前编辑器还不会写这个字段，读不到就返回空数组，界面自动隐藏。
func _read_tags(raw) -> Array:
	var out: Array = []
	var parts: Array = []
	if raw is Array:
		parts = raw
	elif raw is String:
		parts = str(raw).replace("，", ",").replace("、", ",").split(",", false)
	for p in parts:
		var s := str(p).strip_edges()
		if s != "":
			out.append(s)
	return out


## ZIP 內地圖包根目錄（允許整體套一層資料夾）；找不到返回 null
func _zip_pack_root(files: PackedStringArray):
	if META_FILE in files:
		return ""
	for entry in files:
		var normalized := str(entry).replace("\\", "/")
		if normalized.ends_with("/" + META_FILE):
			return normalized.trim_suffix(META_FILE)
	return null


## 搜索過濾：同時匹配包名與作者名（不區分大小寫）；空關鍵字返回全部。
func _filtered_packs() -> Array:
	var query := pack_search.text.strip_edges().to_lower() if pack_search != null else ""
	if query.is_empty():
		return packs.duplicate()
	var out: Array = []
	for pack in packs:
		var name_text := str(pack.get("name", "")).to_lower()
		var author_text := str(pack.get("author", "")).to_lower()
		if name_text.contains(query) or author_text.contains(query):
			out.append(pack)
	return out


func _on_pack_search_changed(_text: String) -> void:
	_rebuild_pack_list()
	_update_search_status()


func _update_search_status() -> void:
	var query := pack_search.text.strip_edges() if pack_search != null else ""
	if query.is_empty():
		status("已掃描 %d 個地圖包" % packs.size())
	else:
		status("搜索「%s」：%d / %d 個地圖包" % [query, view_packs.size(), packs.size()])


func _rebuild_pack_list(prefer := "") -> void:
	pack_list.clear()
	view_packs = _filtered_packs()
	var select_idx := -1
	var searching := pack_search != null and not pack_search.text.strip_edges().is_empty()

	for i in view_packs.size():
		var pack: Dictionary = view_packs[i]
		var path := str(pack["path"])
		var is_current := _same_path(path, current_run_path)
		var text := ("● " if is_current else "   ") + str(pack["name"])
		var version := str(pack["version"])
		if not version.is_empty():
			text += "   v" + version
		# 搜索結果額外顯示作者，方便確認是命中作者名還是包名。
		var author := str(pack.get("author", "")).strip_edges()
		if searching and not author.is_empty():
			text += "   · " + author
		pack_list.add_item(text)
		pack_list.set_item_tooltip(i, path)
		pack_list.set_item_metadata(i, path)

	var target := prefer
	if target.is_empty() and not current_pack.is_empty():
		target = str(current_pack["path"])
	if not target.is_empty():
		for i in view_packs.size():
			if _same_path(str(view_packs[i]["path"]), target):
				select_idx = i
				break
	if select_idx == -1:
		for i in view_packs.size():
			if _same_path(str(view_packs[i]["path"]), current_run_path):
				select_idx = i
				break
	if select_idx == -1 and not view_packs.is_empty():
		select_idx = 0

	if select_idx >= 0:
		pack_list.select(select_idx)
		pack_list.ensure_current_is_visible()
		_show_pack(view_packs[select_idx])
	else:
		if view_packs.is_empty() and not packs.is_empty():
			pack_list.add_item("（沒有符合搜索條件的地圖包）")
			pack_list.set_item_disabled(pack_list.item_count - 1, true)
		_show_pack({})


func _show_pack(pack: Dictionary) -> void:
	current_pack = pack
	var has_pack := not pack.is_empty()

	pack_icon.set_cells((pack["icon"] as Array) if has_pack else [])
	pack_icon.visible = pack_icon.cells.size() > 0

	if not has_pack:
		var filtering := not packs.is_empty() and view_packs.is_empty()
		pack_name_label.text = "沒有符合搜索條件的包" if filtering else "尚未選擇地圖包"
		pack_meta_label.text = "試試其他關鍵字，或清空搜索框。" if filtering \
				else "把地圖包資料夾或 ZIP 放進上方資料夾，或使用「導入」按鈕。"
		pack_author_label.text = ""
		pack_author_label.visible = false
		pack_intro_label.text = ""
		pack_path_label.text = ""
		levels_label.text = ""
		launch_button.disabled = true
		edit_pack_button.disabled = true
		delete_pack_button.disabled = true
		_refresh_saves()
		return

	var bits := PackedStringArray()
	var version := str(pack["version"])
	if not version.is_empty():
		bits.append("版本 " + version)
	bits.append("關卡 %d" % (pack["levels"] as Array).size())
	if int(pack["hints"]) > 0:
		bits.append("提示 %d" % int(pack["hints"]))
	if str(pack["error"]) != "":
		bits.append("⚠ " + str(pack["error"]))
	if _same_path(str(pack["path"]), current_run_path):
		bits.append("目前啟動")

	pack_name_label.text = str(pack["name"])
	pack_meta_label.text = " · ".join(bits)

	# 作者 + 标签行：形如「作者 艺素馒头 · #解谜 #官方」，两者都空则整行隐藏
	var author := str(pack.get("author", "")).strip_edges()
	var tags: Array = pack.get("tags", [])
	var tag_text := ""
	for t in tags:
		tag_text += ("  " if tag_text != "" else "") + "#" + str(t)
	if author == "" and tag_text == "":
		pack_author_label.text = ""
		pack_author_label.visible = false
	else:
		var who := ("作者 " + author) if author != "" else ""
		var joined := who
		if tag_text != "":
			joined = (who + " · " + tag_text) if who != "" else tag_text
		pack_author_label.text = joined
		pack_author_label.visible = true

	var intro := str(pack["intro"])
	pack_intro_label.text = intro if not intro.is_empty() else "（此包沒有填寫簡介）"
	pack_path_label.text = str(pack["path"])

	var ids: Array = pack["levels"]
	if ids.is_empty():
		levels_label.text = "關卡：—"
	else:
		var shown := ids.slice(0, 30)
		var text := "、".join(PackedStringArray(shown))
		if ids.size() > shown.size():
			text += " …等 %d 關" % ids.size()
		levels_label.text = "關卡：" + text

	launch_button.disabled = false
	launch_button.tooltip_text = "內核：設置裡指定的 exe；未設置時兜底同目錄 %s 或 %s --main-pack %s" \
			% [GAME_EXE, GAME_RUNTIME, GAME_PCK]
	edit_pack_button.disabled = bool(pack["is_zip"])
	edit_pack_button.tooltip_text = "" if not bool(pack["is_zip"]) \
			else "ZIP 包不支援編輯，請先解壓成資料夾"
	delete_pack_button.disabled = not _is_inside_packs_dir(str(pack["path"]))
	delete_pack_button.tooltip_text = "" if not delete_pack_button.disabled \
			else "只能刪除位於 maps 根目錄內的地圖包"
	_refresh_saves()


## icon 元數據鍵（啟動器自定義，內核忽略未知鍵）：5×5 文字方陣，固定黑底，
## 每格字符居中自繪。不用 RichTextLabel —— 富文本會吃比例字寬/行距/字距，
## 25 個字會被排成一小段文本而不是方陣。
class IconGrid extends Control:
	const COLS := 5
	const ROWS := 5
	const CELL := 42.0
	const GLYPH_SIZE := 36
	const BG_COLOR := Color(0, 0, 0)
	const GRID_COLOR := Color(1, 1, 1, 0.10)

	var cells: Array = []
	var glyph_font: Font

	func _init(p_font: Font) -> void:
		glyph_font = p_font
		custom_minimum_size = Vector2(COLS, ROWS) * CELL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_cells(p_cells: Array) -> void:
		cells = p_cells
		queue_redraw()

	## 每格形如 {char: String, color: "#RRGGBB"[AA]}；也容忍直接寫字符串
	static func glyph_of(e) -> String:
		if e is Dictionary:
			return str(e.get("char", ""))
		if e is String:
			return e
		return ""

	static func color_of(e) -> Color:
		var raw := str(e.get("color", "#FFFFFF")) if e is Dictionary else "#FFFFFF"
		var s := raw.strip_edges()
		if s.begins_with("#"):
			s = s.substr(1)
		if not s.is_valid_hex_number():
			return Color.WHITE
		if s.length() == 8:
			return Color(s.substr(0, 2).hex_to_int() / 255.0,
					s.substr(2, 2).hex_to_int() / 255.0,
					s.substr(4, 2).hex_to_int() / 255.0,
					s.substr(6, 2).hex_to_int() / 255.0)
		if s.length() == 6:
			return Color(s.substr(0, 2).hex_to_int() / 255.0,
					s.substr(2, 2).hex_to_int() / 255.0,
					s.substr(4, 2).hex_to_int() / 255.0, 1.0)
		return Color.WHITE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, Vector2(COLS, ROWS) * CELL), BG_COLOR, true)
		for c in range(1, COLS):
			draw_line(Vector2(c * CELL, 0), Vector2(c * CELL, ROWS * CELL), GRID_COLOR, 1.0)
		for r in range(1, ROWS):
			draw_line(Vector2(0, r * CELL), Vector2(COLS * CELL, r * CELL), GRID_COLOR, 1.0)

		var total := mini(cells.size(), COLS * ROWS)
		var ascent := glyph_font.get_ascent(GLYPH_SIZE)
		var descent := glyph_font.get_descent(GLYPH_SIZE)
		for i in total:
			var glyph := glyph_of(cells[i])
			if glyph.is_empty():
				continue
			var origin := Vector2(float(i % COLS), float(i / COLS)) * CELL
			var glyph_w := glyph_font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, GLYPH_SIZE).x
			var pos := origin + Vector2((CELL - glyph_w) * 0.5,
					(CELL - (ascent + descent)) * 0.5 + ascent)
			draw_string(glyph_font, pos, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, GLYPH_SIZE,
					color_of(cells[i]))


func _refresh_saves() -> void:
	save_list.clear()
	delete_save_button.disabled = true
	clear_saves_button.disabled = true
	clear_data_button.disabled = true
	open_saves_button.disabled = true
	save_info_label.text = ""

	if current_pack.is_empty():
		save_list.add_item("（未選擇地圖包）")
		save_list.set_item_disabled(0, true)
		save_list.set_item_metadata(0, "")
		return

	if bool(current_pack["is_zip"]):
		save_info_label.text = "ZIP 包：存檔由遊戲解壓後管理"
		save_list.add_item("（ZIP 包不支援啟動器內管理存檔）")
		save_list.set_item_disabled(0, true)
		save_list.set_item_metadata(0, "")
		return

	var root := str(current_pack["path"])
	var archive_dir := root.path_join(ARCHIVE_DIR_NAME)
	var entries: Array = []
	if DirAccess.dir_exists_absolute(archive_dir):
		var dir := DirAccess.open(archive_dir)
		if dir != null:
			for file in dir.get_files():
				if file.ends_with(".json"):
					entries.append(file)
	entries.sort()

	for file in entries:
		var file_path := archive_dir.path_join(file)
		save_list.add_item("%s    %d KB" % [file.get_basename(), _file_kb(file_path)])
		save_list.set_item_metadata(save_list.item_count - 1, file_path)
		save_list.set_item_tooltip(save_list.item_count - 1, file_path)

	if entries.is_empty():
		save_list.add_item("（此圖尚無存檔記錄）")
		save_list.set_item_disabled(0, true)
		save_list.set_item_metadata(0, "")

	var data_path := root.path_join(DATA_FILE)
	var data_exists := FileAccess.file_exists(data_path)
	if data_exists:
		var data = _read_json(data_path)
		if data is Dictionary and data.has("map"):
			save_info_label.text = "存檔回退點：" + str(data.get("map", "?"))
		else:
			save_info_label.text = "save_data.json 格式異常"
	else:
		save_info_label.text = "無存檔回退點"

	clear_saves_button.disabled = entries.is_empty()
	clear_data_button.disabled = not data_exists
	open_saves_button.disabled = false


# ---------- 選擇與啟動 ----------

func _on_pack_selected(index: int) -> void:
	if index >= 0 and index < view_packs.size():
		_show_pack(view_packs[index])


func _on_pack_activated(index: int) -> void:
	if index >= 0 and index < view_packs.size():
		_show_pack(view_packs[index])
		_launch_game()


func _on_debug_toggled(on: bool) -> void:
	Launcher.debug = on
	Launcher.save_config()
	_sync_debug_button()
	status("調試模式：" + ("開——下次啟動的遊戲存檔只進內存" if on else "關——正常存檔"))


func _launch_game() -> void:
	if current_pack.is_empty():
		status("請先選擇地圖包")
		return

	var pack_path := str(current_pack["path"]).replace("\\", "/")

	# 主路徑：設置裡指定的內核 exe（雙進程聯合）
	if not Launcher.game_exe.is_empty() and FileAccess.file_exists(Launcher.game_exe):
		var err := Launcher.launch(pack_path)
		if err == "":
			current_run_path = pack_path
			_rebuild_pack_list(pack_path)
			status("已啟動「%s」（內核進程，調試模式%s）"
					% [str(current_pack["name"]), "開" if Launcher.debug else "關"])
		else:
			status(err)
		return

	# 兜底：啟動器同目錄 run_game.exe / godot.exe --main-pack run_game.pck
	var launch := _find_launch_files()
	if not launch["ok"]:
		status("請先在「設置」裡指定內核 exe，或同目錄放 %s（%s）"
				% [GAME_EXE, launch["dir"]])
		return

	Launcher.write_run_level(pack_path)

	var pid := 0
	var mode := str(launch["mode"])
	if mode == "exe":
		pid = OS.create_process(str(launch["exe"]), PackedStringArray())
	else:
		pid = OS.create_process(str(launch["runtime"]),
				PackedStringArray(["--main-pack", str(launch["pck"])]))
	if pid <= 0:
		status("遊戲啟動失敗：" + str(launch.get("exe", launch.get("runtime", ""))))
		return

	current_run_path = pack_path
	_rebuild_pack_list(pack_path)
	var how := GAME_EXE if mode == "exe" else "%s --main-pack %s" % [GAME_RUNTIME, GAME_PCK]
	status("已啟動「%s」（%s）" % [str(current_pack["name"]), how])


func _edit_pack() -> void:
	if current_pack.is_empty():
		return
	if bool(current_pack["is_zip"]):
		status("ZIP 包不支援編輯，請先解壓成資料夾")
		return
	Launcher.editor_pack_path = str(current_pack["path"]).replace("\\", "/")
	get_tree().change_scene_to_file(EDITOR_SCENE)


func _find_launch_files() -> Dictionary:
	var dir := ""
	if OS.has_feature("editor"):
		dir = ProjectSettings.globalize_path("res://")
	else:
		dir = OS.get_executable_path().get_base_dir()

	var exe := dir.path_join(GAME_EXE)
	if FileAccess.file_exists(exe):
		return {"ok": true, "mode": "exe", "dir": dir, "exe": exe}

	var runtime := dir.path_join(GAME_RUNTIME)
	var pck := dir.path_join(GAME_PCK)
	if FileAccess.file_exists(runtime) and FileAccess.file_exists(pck):
		return {
			"ok": true, "mode": "main-pack", "dir": dir,
			"runtime": runtime, "pck": pck,
		}

	return {"ok": false, "mode": "", "dir": dir, "exe": exe, "runtime": runtime, "pck": pck}


func _read_run_level() -> String:
	var path := base_dir.path_join(RUN_LEVEL_FILE)
	if not FileAccess.file_exists(path):
		return ""
	var data = _read_json(path)
	if data is Dictionary:
		return str(data.get("path", ""))
	if data is String:
		return data
	return ""


# ---------- 導入 ----------

func _pick_zip() -> void:
	zip_dialog.popup_centered_ratio(0.6)


func _pick_folder() -> void:
	folder_dialog.popup_centered_ratio(0.6)


func _on_zip_selected(src: String) -> void:
	var err := Launcher.import_zip(src)
	if err != "":
		status("導入失敗：" + err)
		return
	_refresh()
	_select_pack_by_path(Launcher.last_import_path)
	status("已導入 ZIP：" + src.get_file())


func _on_dir_selected(src: String) -> void:
	if not FileAccess.file_exists(src.path_join(META_FILE)):
		status("所選資料夾不是地圖包（缺少 " + META_FILE + "）")
		return
	DirAccess.make_dir_recursive_absolute(packs_dir)
	var dst := _unique_target(packs_dir.path_join(src.get_file()), true)
	if not _copy_dir(src, dst):
		_remove_dir_recursive(dst)
		status("導入失敗：" + src)
		return
	_refresh()
	_select_pack_by_path(dst)
	status("已導入資料夾：" + dst.get_file())


func _select_pack_by_path(path: String) -> void:
	if _select_visible_pack_by_path(path):
		return
	# 導入/新建的包可能被當前搜索條件擋住：清空搜索後再定位。
	if pack_search != null and not pack_search.text.is_empty():
		pack_search.text = ""
		_rebuild_pack_list(path)
		_update_search_status()
	_select_visible_pack_by_path(path)


func _select_visible_pack_by_path(path: String) -> bool:
	for i in view_packs.size():
		if _same_path(str(view_packs[i]["path"]), path):
			pack_list.select(i)
			pack_list.ensure_current_is_visible()
			_show_pack(view_packs[i])
			return true
	return false


func _unique_target(path: String, as_dir := false) -> String:
	if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path):
		return path
	var dir := path.get_base_dir()
	var ext := "" if as_dir else path.get_extension()
	var stem := path.get_file()
	if not as_dir and not ext.is_empty():
		stem = path.get_file().get_basename()
	var n := 2
	while true:
		var suffix := ("." + ext) if not ext.is_empty() else ""
		var candidate := dir.path_join("%s (%d)%s" % [stem, n, suffix])
		if not FileAccess.file_exists(candidate) \
				and not DirAccess.dir_exists_absolute(candidate):
			return candidate
		n += 1
	return path


func _copy_dir(src: String, dst: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(dst) != OK:
		return false
	var dir := DirAccess.open(src)
	if dir == null:
		return false
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var source := src.path_join(entry)
			var target := dst.path_join(entry)
			if dir.current_is_dir():
				if not _copy_dir(source, target):
					dir.list_dir_end()
					return false
			elif DirAccess.copy_absolute(source, target) != OK:
				dir.list_dir_end()
				return false
		entry = dir.get_next()
	dir.list_dir_end()
	return true


# ---------- 新建 / 設置 ----------

func _open_new_pack_dialog() -> void:
	new_pack_edit.text = ""
	new_pack_dialog.popup_centered()
	new_pack_edit.grab_focus()


func _on_new_pack_confirmed() -> void:
	var err := Launcher.new_pack(new_pack_edit.text)
	if err != "":
		status("新建失敗：" + err)
		return
	_refresh()
	_select_pack_by_path(packs_dir.path_join(new_pack_edit.text.strip_edges()))
	status("已新建地圖包：" + new_pack_edit.text.strip_edges())


func _open_settings() -> void:
	exe_edit.text = Launcher.game_exe
	project_edit.text = Launcher.game_project
	maps_edit.text = Launcher.maps_root
	settings_dialog.popup_centered()


func _on_settings_saved() -> void:
	_apply_settings_from_edits()
	_refresh()
	status("設置已保存")


## 把設置框當前輸入提交給 Launcher 並落盤（選完文件/確認/取消/回車都會調）
func _apply_settings_from_edits() -> void:
	Launcher.game_exe = exe_edit.text.strip_edges().replace("\\", "/")
	Launcher.game_project = project_edit.text.strip_edges().replace("\\", "/")
	Launcher.maps_root = maps_edit.text.strip_edges().replace("\\", "/")
	if Launcher.maps_root.is_empty():
		Launcher.maps_root = Launcher.base_dir().path_join("maps")
	Launcher.save_config()


# ---------- 刪除 ----------

func _delete_pack() -> void:
	if current_pack.is_empty():
		return
	var path := str(current_pack["path"])
	if not _is_inside_packs_dir(path):
		status("只能刪除位於 maps 根目錄內的地圖包")
		return
	var pack_name := str(current_pack["name"])
	_confirm("刪除地圖包", "將永久刪除這個地圖包與其中所有存檔：\n\n%s\n%s" \
			% [pack_name, path],
			func():
				var ok := _remove_path(path)
				if _same_path(path, current_run_path):
					DirAccess.remove_absolute(base_dir.path_join(RUN_LEVEL_FILE))
					current_run_path = ""
				if not ok:
					status("刪除失敗：" + path)
					return
				_refresh()
				status("已刪除地圖包：" + pack_name)
	)


func _remove_path(path: String) -> bool:
	if DirAccess.dir_exists_absolute(path):
		return _remove_dir_recursive(path)
	return DirAccess.remove_absolute(path) == OK


func _remove_dir_recursive(path: String) -> bool:
	var dir := DirAccess.open(path)
	if dir == null:
		return false
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child := path.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_recursive(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	return DirAccess.remove_absolute(path) == OK


func _is_inside_packs_dir(path: String) -> bool:
	var base := packs_dir.replace("\\", "/").trim_suffix("/").to_lower() + "/"
	var target := path.replace("\\", "/").to_lower()
	return target.begins_with(base)


# ---------- 存檔 ----------

func _on_save_selected(index: int) -> void:
	var path := ""
	if index >= 0:
		path = str(save_list.get_item_metadata(index))
	delete_save_button.disabled = path.is_empty()


func _delete_selected_save() -> void:
	var selected := save_list.get_selected_items()
	if selected.is_empty():
		return
	var path := str(save_list.get_item_metadata(selected[0]))
	if path.is_empty():
		return
	_confirm("刪除存檔", "將刪除這份存檔：\n" + path,
			func():
				if DirAccess.remove_absolute(path) != OK:
					status("刪除存檔失敗：" + path)
					return
				status("已刪除存檔：" + path.get_file())
				_refresh_saves()
	)


func _clear_saves() -> void:
	if current_pack.is_empty() or bool(current_pack["is_zip"]):
		return
	var archive_dir := str(current_pack["path"]).path_join(ARCHIVE_DIR_NAME)
	var count := 0
	if DirAccess.dir_exists_absolute(archive_dir):
		var dir := DirAccess.open(archive_dir)
		if dir != null:
			for file in dir.get_files():
				if file.ends_with(".json"):
					count += 1
	if count == 0:
		status("此圖沒有可清除的存檔")
		return
	_confirm("清空本圖存檔", "將刪除 %d 份單關卡存檔（不動 save_data.json 回退點）。\n\n%s" \
			% [count, archive_dir],
			func():
				var removed := 0
				var dir := DirAccess.open(archive_dir)
				if dir != null:
					for file in dir.get_files():
						if file.ends_with(".json") \
								and DirAccess.remove_absolute(archive_dir.path_join(file)) == OK:
							removed += 1
				status("已清除 %d 份存檔" % removed)
				_refresh_saves()
	)


func _clear_data_json() -> void:
	if current_pack.is_empty() or bool(current_pack["is_zip"]):
		return
	var path := str(current_pack["path"]).path_join(DATA_FILE)
	if not FileAccess.file_exists(path):
		status("沒有續玩進度可清除")
		return
	_confirm("清除存檔回退點", "將刪除 save_data.json，遊戲內 load 會改為回入口關卡。\n\n" + path,
			func():
				if DirAccess.remove_absolute(path) != OK:
					status("清除失敗：" + path)
					return
				status("已清除續玩進度")
				_refresh_saves()
	)


func _open_saves_dir() -> void:
	if current_pack.is_empty():
		return
	var root := str(current_pack["path"])
	if bool(current_pack["is_zip"]):
		status("ZIP 包的存檔由遊戲自行管理")
		return
	var archive_dir := root.path_join(ARCHIVE_DIR_NAME)
	if not DirAccess.dir_exists_absolute(archive_dir):
		DirAccess.make_dir_recursive_absolute(archive_dir)
	OS.shell_open(archive_dir.replace("\\", "/"))


# ---------- 確認對話框 ----------

func _confirm(title: String, text: String, action: Callable) -> void:
	pending_confirm = action
	confirm_dialog.title = title
	confirm_dialog.dialog_text = text
	confirm_dialog.popup_centered()


func _on_confirmed() -> void:
	var action := pending_confirm
	pending_confirm = Callable()
	if action.is_valid():
		action.call()


# ---------- 工具 ----------

func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	return _parse_json_text(FileAccess.get_file_as_string(path))


func _parse_json_text(text: String):
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


func _same_path(a: String, b: String) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	var left := a.replace("\\", "/").trim_suffix("/").to_lower()
	var right := b.replace("\\", "/").trim_suffix("/").to_lower()
	return left == right


func _file_kb(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return 0
	var size := file.get_length()
	file.close()
	return int(max(1, round(float(size) / 1024.0)))


func _open_base_dir() -> void:
	DirAccess.make_dir_recursive_absolute(packs_dir)
	OS.shell_open(packs_dir.replace("\\", "/"))


func status(text: String) -> void:
	if status_label != null:
		status_label.text = text
