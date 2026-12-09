class_name BuiltinResources
extends RefCounted
## 内核内置资源清单（音效 / 音乐 / 动画）。
##
## play_se / play_bgm / play_animation 收的参数是**中文名**，不是文件路径：
##   中文名 → 真实路径 的映射硬编码在内核 global_singleton/game_data.gd 的三个常量里
##   （user_se_list / user_bgm_list / animation_list），也就是「中文查找表」。
## 所以这里以查找表为唯一数据源：
##   · 设置里填了内核项目路径 → 现场解析那份 game_data.gd（表改了立刻生效）
##   · 没填 → 读随启动器附带的 editor/builtin_catalog.json 快照（只能看 id，不能试听）
## 路径只是「这个中文名背后是哪个文件」，填进脚本的值永远是中文名。

const CATALOG_PATH := 'res://editor/builtin_catalog.json'
const GAME_DATA_REL := 'global_singleton/game_data.gd'
const SE_REL := 'sounds/se'
const BGM_REL := 'sounds/bgm'
const AUDIO_EXTS: Array[String] = ['wav', 'ogg', 'mp3']

## 页签 → game_data.gd 里的常量名（这就是中文查找表）
const TABLE_NAMES: Dictionary = {
	'se': 'user_se_list',
	'bgm': 'user_bgm_list',
	'animations': 'animation_list',
}

## collect 的结果按「项目路径 + game_data.gd 修改时间」缓存：
## 地图控制台每次重建都会问一次条数，别每次都去解析几百行源码。
static var _cache: Dictionary = {}
static var _cache_key := ''

static func empty() -> Dictionary:
	return {'se': [], 'bgm': [], 'animations': []}

static func normalize_root(project_root: String) -> String:
	return project_root.strip_edges().replace('\\', '/')

static func is_empty(data: Dictionary) -> bool:
	for key in TABLE_NAMES:
		var rows = data.get(key, [])
		if rows is Array and not (rows as Array).is_empty():
			return false
	return true

## force = true 时忽略缓存（浏览窗口的「重新扫描」用）
static func collect(project_root: String, force: bool = false) -> Dictionary:
	var root := normalize_root(project_root)
	var gd := game_data_path(root)
	var stamp := str(FileAccess.get_modified_time(gd)) if gd != '' else ''
	var key := root + '|' + stamp
	if not force and key == _cache_key and not _cache.is_empty():
		return _cache
	var data := parse_game_data(root)
	if is_empty(data):
		data = read_catalog()
	_cache = data
	_cache_key = key
	return data

static func game_data_path(root: String) -> String:
	if root == '':
		return ''
	var path := root.path_join(GAME_DATA_REL)
	return path if FileAccess.file_exists(path) else ''

# ---------- 解析 game_data.gd 的中文查找表 ----------

static func parse_game_data(root: String) -> Dictionary:
	var out := empty()
	var path := game_data_path(root)
	if path == '':
		return out
	var src := FileAccess.get_file_as_string(path)
	if src == '':
		return out
	for kind in TABLE_NAMES:
		var rows := _read_table(src, str(TABLE_NAMES[kind]))
		out[kind] = _build_entries(rows, root, kind)
	return out

## 从 .gd 源码里抠出 `const <name>: ... = { ... }` 的字典体，再逐条取 '中文名': "路径"
static func _read_table(src: String, const_name: String) -> Array:
	var rows: Array = []
	var at := src.find('const ' + const_name)
	if at < 0:
		return rows
	var open := src.find('{', at)
	if open < 0:
		return rows
	var body := _brace_body(src, open)
	if body == '':
		return rows
	var re := RegEx.new()
	## 单 / 双引号都要收：animation_list 的值写成 'door.open'（单引号），音效/音乐表是双引号
	re.compile("'([^']+)'\\s*:\\s*(?:\"([^\"]*)\"|'([^']*)')")
	for m in re.search_all(body):
		var id := m.get_string(1)
		var target := m.get_string(2)
		if target == '':
			target = m.get_string(3)
		rows.append({'id': id, 'path': target})
	return rows

## 返回 open_index 处 '{' 对应的配对 '}' 之间的内容（跳过字符串里的括号）
static func _brace_body(src: String, open_index: int) -> String:
	var depth := 0
	var quote := ''
	var i := open_index
	var size := src.length()
	while i < size:
		var c := src.substr(i, 1)
		if quote != '':
			if c == '\\':
				i += 2
				continue
			if c == quote:
				quote = ''
		elif c == '"' or c == "'":
			quote = c
		elif c == '{':
			depth += 1
		elif c == '}':
			depth -= 1
			if depth == 0:
				return src.substr(open_index + 1, i - open_index - 1)
		i += 1
	return ''

static func _build_entries(rows: Array, root: String, kind: String) -> Array:
	var out: Array = []
	for row in rows:
		var id := str(row.get('id', '')).strip_edges()
		var rel := str(row.get('path', '')).strip_edges().replace('\\', '/')
		if id == '':
			continue
		var entry := {'id': id, 'path': rel}
		if kind == 'animations':
			entry['target'] = rel
			entry['scene'] = rel.get_slice('.', 0)
			entry['clip'] = rel.get_slice('.', 1)
		else:
			var base := ''
			if root != '':
				base = root.path_join(SE_REL if kind == 'se' else BGM_REL)
			entry['dir'] = rel.ends_with('/')
			if entry['dir']:
				## 路径以 / 结尾 = 内核会随机挑一条播放（Sound.play_random）
				var folder := rel.substr(0, rel.length() - 1)
				entry['absolute_dir'] = base.path_join(folder) if base != '' else ''
				entry['files'] = _list_audio(str(entry['absolute_dir']))
			else:
				entry['absolute_path'] = _resolve_audio(base, rel)
		out.append(entry)
	out.sort_custom(func(a, b):
		return str(a.get('id', '')) < str(b.get('id', ''))
	)
	return out

static func _resolve_audio(base: String, rel: String) -> String:
	if base == '' or rel == '':
		return ''
	var direct := base.path_join(rel)
	if FileAccess.file_exists(direct):
		return direct
	for ext in AUDIO_EXTS:
		var candidate := direct + '.' + ext
		if FileAccess.file_exists(candidate):
			return candidate
	return ''

static func _list_audio(dir: String) -> Array:
	var out: Array = []
	if dir == '':
		return out
	var d := DirAccess.open(dir)
	if d == null:
		return out
	d.list_dir_begin()
	var name := d.get_next()
	while name != '':
		if not d.current_is_dir() and name.get_extension().to_lower() in AUDIO_EXTS and not name.ends_with('.import'):
			out.append(dir.path_join(name))
		name = d.get_next()
	d.list_dir_end()
	out.sort()
	return out

## 试听用：条目 → 磁盘上的真实音频文件。文件夹随机挑一条（和内核行为一致）。
static func audio_file(entry: Dictionary) -> String:
	var files = entry.get('files', [])
	if files is Array and not (files as Array).is_empty():
		return str(files[randi() % files.size()])
	var absolute := str(entry.get('absolute_path', ''))
	if absolute != '' and FileAccess.file_exists(absolute):
		return absolute
	return ''

# ---------- 缓存清单（随启动器分发的中文查找表快照） ----------

static func read_catalog() -> Dictionary:
	var out := empty()
	if not FileAccess.file_exists(CATALOG_PATH):
		return out
	var data = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if not (data is Dictionary):
		return out
	for key in TABLE_NAMES:
		var rows = data.get(key, [])
		if not (rows is Array):
			continue
		var clean: Array = []
		for row in rows:
			if row is Dictionary and str(row.get('id', '')) != '':
				var entry: Dictionary = (row as Dictionary).duplicate(true)
				entry['path'] = str(entry.get('path', ''))
				entry['dir'] = bool(entry.get('dir', false))
				if not entry.has('files'):
					entry['files'] = []
				clean.append(entry)
		out[key] = clean
	return out

## 开发机用：把内核当前的中文查找表写成快照（资源表变动后跑一次）
static func write_catalog(project_root: String, path: String = CATALOG_PATH) -> bool:
	var data := parse_game_data(normalize_root(project_root))
	if is_empty(data):
		return false
	var slim := empty()
	for key in TABLE_NAMES:
		var rows: Array = []
		for entry in data[key]:
			if key == 'animations':
				rows.append({'id': entry.get('id', ''), 'path': entry.get('path', '')})
			else:
				rows.append({
					'id': entry.get('id', ''),
					'path': entry.get('path', ''),
					'dir': bool(entry.get('dir', false)),
				})
		slim[key] = rows
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(slim, '\t'))
	file.close()
	return true

# ---------- 杂项 ----------

static func load_audio(path: String) -> AudioStream:
	match path.get_extension().to_lower():
		'ogg':
			return AudioStreamOggVorbis.load_from_file(path)
		'mp3':
			return AudioStreamMP3.load_from_file(path)
		'wav':
			return AudioStreamWAV.load_from_file(path)
	return null
