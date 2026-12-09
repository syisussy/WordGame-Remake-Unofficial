extends Node
## 启动器全局单例：配置持久化、地图包扫描/导入、内核进程拉起、握手文件。
## 与内核的联合方式（IW 启动器式双进程）：
##   启动器写 文档/Word Game Redo/run_level.json（{path, debug}）
##   → OS.create_process 拉起内核进程（--path 指向游戏项目）
##   → 内核 MapLoader.read_run_level 读握手文件进包。共享磁盘即 IPC。

const BASE_DIR_NAME := 'Word Game Redo'
const RUN_LEVEL_NAME := 'run_level.json'
const CONFIG_NAME := 'launcher.cfg'
const DEFAULT_HINTS := {
	'null': {
		'level_name': '未知場景',
		'title': '一個在故事外的場景，在無邊的宇宙中被拾起。',
		'hint_1': '看著這些文字，卻什麼也沒想起。'
	}
}

## 地图包根目录（所有包都在它的子目录下，各自含 元数据.json）
var maps_root := ''
## 内核可执行文件：开发期填 Godot 引擎 exe，正式版填导出的游戏 exe
var game_exe := ''
## 游戏项目路径：填了则启动时带 --path（开发期内核直跑项目）；导出 exe 可留空
var game_project := ''
## 是否以 debug 模式启动内核（写进 run_level.json，内核：内存存档+忽略 data.json 续档）
var debug := true

## 编辑器场景的数据通道（main 选中包 → editor 场景读取）
var editor_pack_path := ''

## 界面基准分辨率：1280×800 在高分屏（2560×1440 / 150% 缩放）会被拉到 2×，
## 控件和字看起来过大；1920×1080 基准约 1.33×，观感正常。
const UI_BASE_SIZE := Vector2i(1920, 1080)

func _ready() -> void:
	load_config()
	apply_ui_scale()

func apply_ui_scale() -> void:
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_size = UI_BASE_SIZE
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND

func documents_dir() -> String:
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)

## 文档/Word Game Redo —— 与内核 MapLoader.base_dir() 同一目录
func base_dir() -> String:
	return documents_dir().path_join(BASE_DIR_NAME)

func run_level_path() -> String:
	return base_dir().path_join(RUN_LEVEL_NAME)

## 配置固定落在 文档/Word Game Redo/launcher.cfg（长期存储，不随 user:// 项目名漂移）
func config_path() -> String:
	return base_dir().path_join(CONFIG_NAME)

func load_config() -> void:
	DirAccess.make_dir_recursive_absolute(base_dir())
	var cf := ConfigFile.new()
	if cf.load(config_path()) != OK:
		maps_root = base_dir().path_join('maps')
		save_config()
		return
	maps_root = str(cf.get_value('paths', 'maps_root', base_dir().path_join('maps')))
	game_exe = str(cf.get_value('paths', 'game_exe', ''))
	game_project = str(cf.get_value('paths', 'game_project', ''))
	debug = bool(cf.get_value('run', 'debug', true))

func save_config() -> void:
	DirAccess.make_dir_recursive_absolute(base_dir())
	var cf := ConfigFile.new()
	cf.set_value('paths', 'maps_root', maps_root)
	cf.set_value('paths', 'game_exe', game_exe)
	cf.set_value('paths', 'game_project', game_project)
	cf.set_value('run', 'debug', debug)
	cf.save(config_path())

# ---------- JSON 工具 ----------

func read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return null
	var data = JSON.parse_string(fa.get_as_text())
	fa.close()
	return data

func write_json(path: String, data) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var fa := FileAccess.open(path, FileAccess.WRITE)
	if fa == null:
		printerr('写文件失败: ' + path)
		return false
	fa.store_string(JSON.stringify(data, '\t'))
	fa.close()
	return true

# ---------- 地图包 ----------

## 扫描 maps_root 下所有含 元数据.json 的子文件夹
## 返回 [{dir: String, meta: Dictionary}, ...]（按元数据 name 排序）
func scan_packs() -> Array:
	var out := []
	var dir := DirAccess.open(maps_root)
	if dir == null:
		return out
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != '':
		if dir.current_is_dir() and not f.begins_with('.'):
			var meta = read_json(maps_root.path_join(f).path_join('元数据.json'))
			if meta is Dictionary:
				out.append({'dir': maps_root.path_join(f), 'meta': meta})
		f = dir.get_next()
	out.sort_custom(func(a, b): return str(a['meta'].get('name', '')) < str(b['meta'].get('name', '')))
	return out

## 新建空地图包（元数据 + 提示表 + 地图组/home_0 三件套）。
## 元数据里带启动器自定义键 icon（字块彩色图标），内核会忽略未知键。
## 返回错误信息，'' = 成功
func new_pack(pack_name: String) -> String:
	if pack_name.strip_edges() == '':
		return '包名不能为空'
	var dir := maps_root.path_join(pack_name.strip_edges())
	if DirAccess.dir_exists_absolute(dir):
		return '同名地图包已存在'
	DirAccess.make_dir_recursive_absolute(dir.path_join('地图组'))
	write_json(dir.path_join('元数据.json'), {
		'name': pack_name.strip_edges(),
		'intro': '',
		'version': '1.0.0',
		'main': 'home_0',
		'icon': [
			{'color': '#FFCC00', 'char': '文'},
			{'color': '#FFFFFF', 'char': '字'}
		]
	})
	write_json(dir.path_join('提示表.json'), DEFAULT_HINTS.duplicate(true))
	write_json(dir.path_join('地图组/home_0.json'), new_level_template())
	return ''

## 空关卡模板（与内核 base_map 的字段一一对应）
func new_level_template() -> Dictionary:
	return {
		'size': [31, 17],
		'player_init_data': player_template('我', [1, 1]),
		'items_init_table': [],
		'effective_arrange_table': [],
		'pack_table': '',
		'unpack_table': '',
		'plot_table': {}
	}

func player_template(text: String, pos: Array) -> Dictionary:
	return {
		'name': 'player', 'text': text, 'pos': pos,
		'command_list': '', 'fusion_table': '',
		'text_color': '#FFFFFFFF', 'backrect_opacity': 1, 'opacity': 1,
		'can_push': false, 'can_delete': false, 'can_split': false,
		'allow_push_ability': true, 'allow_delete_ability': true, 'allow_split_ability': true,
		'layer': 'mid', 'tags': [], 'tilt_effect': false, 'animation': true,
		# 脚步声对齐内核 init_player 缺省（true）——缺了玩家走路没声音
		'level': 1, 'show_direction_marker': true, 'footsteps': true
	}

func item_template(text: String, pos: Array, name: String) -> Dictionary:
	return {
		'name': name, 'text': text, 'pos': pos,
		'command_list': '', 'fusion_table': '',
		'text_color': '#FFFFFFFF', 'backrect_opacity': 1, 'opacity': 1,
		'can_push': false, 'can_delete': false, 'can_split': false,
		'allow_push_ability': false, 'allow_delete_ability': false, 'allow_split_ability': false,
		'layer': 'mid', 'tags': [], 'tilt_effect': false, 'animation': false,
		'level': 0, 'show_direction_marker': false, 'footsteps': false
	}

## 导入 zip 地图包到 maps_root。zip 内若所有条目共享一个顶层目录则自动剥掉。
## 成功时返回 '' 并把实际写入的包目录记到 last_import_path（重名会带 (2) 后缀）。
## 返回错误信息，'' = 成功
var last_import_path := ''

func import_zip(zip_path: String) -> String:
	last_import_path = ''
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		return 'zip 打开失败'
	var files := zip.get_files()
	# 判断统一顶层目录（打包工具常把包文件夹整个塞进 zip）
	var top := ''
	var all_same := true
	for f in files:
		if f.ends_with('/'):
			continue
		var t := f.get_slice('/', 0)
		if top == '':
			top = t
		elif t != top:
			all_same = false
			break
	var base := zip_path.get_file().get_basename()
	var target := maps_root.path_join(base)
	var n := 2
	while DirAccess.dir_exists_absolute(target):
		target = maps_root.path_join('%s (%d)' % [base, n])
		n += 1
	DirAccess.make_dir_recursive_absolute(target)
	for f in files:
		if f.ends_with('/'):
			continue
		var rel := f
		if all_same and '/' in f:
			rel = f.substr(f.find('/') + 1)
		var tp := target.path_join(rel)
		DirAccess.make_dir_recursive_absolute(tp.get_base_dir())
		var fa := FileAccess.open(tp, FileAccess.WRITE)
		if fa == null:
			zip.close()
			return '解压写文件失败: ' + tp
		fa.store_buffer(zip.read_file(f))
		fa.close()
	zip.close()
	last_import_path = target
	if not FileAccess.file_exists(target.path_join('元数据.json')):
		return '导入完成，但 %s 下没有 元数据.json，包结构可能不对' % target
	return ''

# ---------- 启动内核 ----------

## 写握手文件（内核每次启动都读它决定进哪个包、是否 debug、直进哪张图）
## main_map 非空时写进 "main_map"：内核 MapLoader 会忽略存档/元数据.main 直接进这张图
func write_run_level(pack_path: String, main_map: String = '') -> void:
	var d := {'path': pack_path, 'debug': debug}
	if main_map != '':
		d['main_map'] = main_map
	write_json(run_level_path(), d)

## 拉起内核进程。返回错误信息，'' = 成功
func launch(pack_path: String, main_map: String = '') -> String:
	if game_exe == '' or not FileAccess.file_exists(game_exe):
		return '未设置游戏程序（内核）路径，请先在「设置」里指定 Godot exe 或导出的游戏 exe'
	if not DirAccess.dir_exists_absolute(pack_path):
		return '地图包不存在: ' + pack_path
	write_run_level(pack_path, main_map)
	var args := PackedStringArray()
	if game_project != '':
		args.push_back('--path')
		args.push_back(game_project)
	var pid := OS.create_process(game_exe, args)
	if pid == -1:
		return '进程创建失败（检查路径与权限）'
	print('启动器: 内核进程已创建 pid=%d，包=%s' % [pid, pack_path])
	return ''
