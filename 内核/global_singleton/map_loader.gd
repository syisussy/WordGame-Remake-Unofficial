extends Node

# 单例名称 MapLoader
## 地图包加载器（游戏化核心，对照《正式游戏化文档》）：
##   map_name/ ── 元数据.json {name, intro, version, main}
##            ├─ 提示表.json {level_id: {level_name, title, hint_1}}
##            ├─ 地图组/<level_id>.json {player_init_data, items_init_table,
##            │     effective_arrange_table, pack_table, unpack_table, plot_table}
##            ├─ 外置资源/sounds/{se,bgm} textures animations
##            ├─ 存档/<level_id>.json（单关卡存档）
##            └─ save_data.json（只有 {"map": "地图名"}，存档回退点）
## 启动流程：启动器（外部进程）把地图包路径写进
## 文档/Word Game Redo/run_level.json → boot 场景读本文件 →
## load_pack() 解析+注册资源 → game 场景按存档/地图组数据建图。
## 存档语义（用户 2026-12-11 定案，勿回退）：
##   - data.json 已废除，没有兼容读法；退出不写任何存档文件。
##   - save 指令：详情写 存档/<level_id>.json；同时把回退点
##     {"map": level_id} 写进包根 save_data.json。
##   - load 指令 = 回退点：读 save_data.json.map → 切到那张图并
##     按该图存档重建（全局变量随之回退）；没存档则回入口图全新进入。
##   - 切图（switch_map）绝不回退全局变量；只有 load 才回退。
##   - has_save 检查 save_data.json 是否存在；off_save/on_save/
##     save_gvar/load_gvar 等指令已取消。

const BASE_DIR_NAME := 'Word Game Redo'

## 当前地图包根目录（绝对路径，尾带 /）；空 = 未加载（走 GameData 兜底图）
var pack_root: String = ''
## 元数据.json 内容 {name, intro, version, main}
var metadata: Dictionary = {}
## boot / switch_map 设置的目标关卡 id，game 场景 _ready 时消费
var pending_level_id: String = ''
## run_level.json 的 "main_map" 选项（String，null/缺省 = 不生效）：
## 非空时忽略 元数据.main，启动直接进这张图
var main_map: String = ''
## run_level.json 的 "debug" 选项（bool，默认 false）：开启时一切保存
## 不落盘——save 进内存（debug_archives），进程结束自然清空；
## load/clear_save 也只操作内存；另开文件日志
## （Documents/Word Game Redo/Logs/log_<启动时间>.txt）+ 解锁 F2 控制台
var debug_mode: bool = false
## debug 模式的内存存档表 {level_id: collect_save 结果}
var debug_archives: Dictionary = {}
## debug 模式的回退点（save_data.json 的内存替身）：save 时设为当前 level_id
var debug_save_map: String = ''
## load 专用一次性标记：restore = 本次读档要还原全局变量；
## fresh = 没有回退点时强制全新进入（game._ready 读完即清）
var load_restore_vars: bool = false
var load_fresh: bool = false

## 玩家读档开关（off_load / on_load 指令切换）：只拦 Ctrl+Z 玩家快捷键
## （me.gd 的读档输入检测），脚本里的 load 指令 / death 界面的"继续"不受影响
var player_load_enabled: bool = true


# ---------- 路径 ----------

func documents_dir() -> String:
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)

## 文档/Word Game Redo/（run_level.json 与地图包的默认落点）
func base_dir() -> String:
	return documents_dir().path_join(BASE_DIR_NAME)

func run_level_path() -> String:
	return base_dir().path_join('run_level.json')

## 回退点文件：只有 {"map": "地图名"}，由 save 指令写入；
## load 读它决定切到哪张图读档，has_save 以它的存在性判定有无存档
func save_data_path() -> String:
	return pack_root.path_join('save_data.json')

func archive_dir() -> String:
	return pack_root.path_join('存档/')

func maps_dir() -> String:
	return pack_root.path_join('地图组/')

## 读 run_level.json，返回地图包路径；格式兼容 {"path": ...} / 纯字符串。
## 文件不存在返回 ''。Dictionary 形态附带解析两个选项：
##   "debug": false   —— 开发模式，一切保存不落盘（见 debug_mode）
##   "main_map": null —— String 时忽略 元数据.main 直进该图（见 main_map）
## 编辑器状态（F5 直跑，editor 二进制）debug_mode 恒为 true：
## 旧地图直接当调试场——内存存档 + 文件日志 + F2 控制台全开
func read_run_level() -> String:
	debug_mode = OS.has_feature('editor')
	main_map = ''
	var data = read_json(run_level_path())
	if data == null:
		return ''
	if data is Dictionary:
		debug_mode = debug_mode or bool(data.get('debug', false))
		if debug_mode:
			# debug 模式才开文件日志，与控制台同源；路径随玩家机器：
			# 文档/Word Game Redo/Logs/（documents_dir 各电脑各异，不写死）
			GameData.logger_sink.open_log_file(base_dir().path_join('Logs'))
		if data.has('main_map') and data['main_map'] != null:
			main_map = str(data['main_map'])
		return str(data.get('path', ''))
	if data is String:
		return data
	return ''


# ---------- 包解析 ----------

## 载入地图包：解析元数据/提示表/地图组 + 注册外置资源。
## path 可为文件夹或 .zip（zip 解压到 user://map_packs/<名>/ 再按文件夹处理）
func load_pack(path: String) -> bool:
	var root := resolve_pack(path)
	if root == '':
		printerr('MapLoader: 地图包路径无效 "%s"' % path)
		return false
	pack_root = root
	if not pack_root.ends_with('/'):
		pack_root += '/'

	metadata = read_json(pack_root.path_join('元数据.json'))
	if metadata == null or not metadata is Dictionary:
		metadata = {'name': path.get_file(), 'intro': '', 'version': '', 'main': 'home_0'}
		printerr('MapLoader: 元数据.json 缺失或格式错误，使用默认值')

	# 提示表 → GameData.hint_list（null 兜底项保留）
	var hints = read_json(pack_root.path_join('提示表.json'))
	if hints is Dictionary:
		for key in hints:
			GameData.hint_list[str(key)] = hints[key]

	# 地图组/*.json → GameData.level_list（文件名去后缀为关卡 id；null 兜底项保留）
	var maps := DirAccess.open(maps_dir())
	if maps == null:
		printerr('MapLoader: 地图组目录不存在 %s' % maps_dir())
	else:
		maps.list_dir_begin()
		var f := maps.get_next()
		while f != '':
			if not maps.current_is_dir() and f.ends_with('.json'):
				var data = read_json(maps_dir().path_join(f))
				if data is Dictionary:
					GameData.level_list[f.get_basename()] = data
				else:
					printerr('MapLoader: 地图组文件解析失败 "%s"' % f)
			f = maps.get_next()
		maps.list_dir_end()

	_register_resources()
	return true

## zip → 解压到 user://map_packs/<zip名>/；文件夹 → 原样返回；无效 → ''
func resolve_pack(path: String) -> String:
	if path.is_empty():
		return ''
	if path.ends_with('.zip'):
		var zip := ZIPReader.new()
		if zip.open(path) != OK:
			printerr('MapLoader: zip 打开失败 "%s"' % path)
			return ''
		var out := ProjectSettings.globalize_path(
			'user://map_packs/%s/' % path.get_file().get_basename())
		DirAccess.make_dir_recursive_absolute(out)
		for f in zip.get_files():
			if f.ends_with('/'):
				continue
			var target := out.path_join(f)
			DirAccess.make_dir_recursive_absolute(target.get_base_dir())
			var fa := FileAccess.open(target, FileAccess.WRITE)
			if fa == null:
				printerr('MapLoader: zip 解压写文件失败 "%s"' % target)
				continue
			fa.store_buffer(zip.read_file(f))
			fa.close()
		zip.close()
		return out
	if DirAccess.dir_exists_absolute(path):
		return path
	printerr('MapLoader: 路径既不是文件夹也不是 zip "%s"' % path)
	return ''


# ---------- 外置资源注册 ----------

## 外置资源优先：音效 id 与内置同名时**覆盖内置**（地图作者可替换原生音效）；
## 目录形式音效（如 my_se/）递归展开为 'my_se/子文件' id，天然适配 play_random
func _register_resources() -> void:
	Sound.register_external_dir(pack_root.path_join('外置资源/sounds/se/'))
	Music.register_external_bgm(pack_root.path_join('外置资源/sounds/bgm/'))
	_scan_external('textures', GameData.external_textures, ['.png', '.jpg', '.jpeg', '.webp'])
	# 外置动画不收 mp4 等视频格式——不是轻量的游戏资源形态，
	# 序列帧 + 解释器程序化动画足够表达
	_scan_external('animations', GameData.external_animations, ['.png', '.jpg', '.ogg'],
			true)

## 递归登记外置资源到 id → 绝对路径表（textures/animations 目前只登记不预载，
## 消费侧按需接入）；include_dirs = 目录本身也作为 id 登记（帧序列/视频形态）
func _scan_external(sub: String, target: Dictionary, exts: Array,
		include_dirs := false) -> void:
	var dir := DirAccess.open(pack_root.path_join('外置资源/' + sub + '/'))
	if dir == null:
		return
	_scan_external_dir(dir, target, exts, include_dirs, '')

func _scan_external_dir(dir: DirAccess, target: Dictionary, exts: Array,
		include_dirs: bool, prefix: String) -> void:
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != '':
		if dir.current_is_dir():
			if f != '.' and f != '..':
				var sub_path := dir.get_current_dir().path_join(f)
				if include_dirs:
					target[prefix + f] = sub_path
				var sub := DirAccess.open(sub_path)
				if sub != null:
					_scan_external_dir(sub, target, exts, include_dirs,
							prefix + f + '/')
		else:
			var ext := '.' + f.get_extension().to_lower()
			if ext in exts:
				target[prefix + f.get_basename()] = dir.get_current_dir().path_join(f)
		f = dir.get_next()
	dir.list_dir_end()


# ---------- 存档 ----------

## 取指定关卡的单关卡存档（存档/<level_id>.json）；没有则返回空字典。
## data.json 退出快照已废除，这里不再做任何兼容读取
func pick_save(level_id: String) -> Dictionary:
	if pack_root == '':   # 未加载地图包（兜底图）：无存档体系
		return {}
	if debug_mode:
		var mem = debug_archives.get(level_id)
		return mem if mem is Dictionary else {}
	var archive = read_json(archive_dir().path_join(level_id + '.json'))
	if archive is Dictionary:
		return archive
	return {}


## 回退点：save_data.json 里记的地图名（调试模式读内存替身）。
## 文件不存在 / 字段缺失 / 类型不对都返回空字符串
func read_save_map() -> String:
	if debug_mode:
		return debug_save_map
	var data = read_json(save_data_path())
	if data is Dictionary and data.has('map'):
		return str(data['map'])
	return ''


## 是否有存档 = 包根存在 save_data.json（调试模式看内存回退点）
func has_save() -> bool:
	if debug_mode:
		return debug_save_map != ''
	return pack_root != '' and FileAccess.file_exists(save_data_path())


## 写入回退点 save_data.json：只写 {"map": 地图名}（调试模式只进内存）
func write_save_map(level_id: String) -> void:
	if debug_mode:
		debug_save_map = level_id
		return
	if pack_root == '':
		return
	write_json(save_data_path(), {'map': level_id})

## 采集运行中地图的状态 → 存档 Dictionary（对照文档 data.json 结构；
## schedule 为解释器运行态快照，预留字段暂存 {}）
func collect_save(base_map: BaseMap) -> Dictionary:
	var items_table: Array = []
	var player: Dictionary = {}
	for child in base_map.Items.get_children():
		if not child is Item:
			continue
		var ob := {
			'name': str(child.name),
			'text': child.text,
			'pos': [child.pos.x, child.pos.y],
			'text_color': child.text_color.to_html(),
			'backrect_opacity': child.rect_opacity,
			'opacity': child.opacity,
			'can_push': child.can_push,
			'can_delete': child.can_delete,
			'can_split': child.can_split,
			'allow_push_ability': child.allow_push_ability,
			'allow_delete_ability': child.allow_delete_ability,
			'allow_split_ability': child.allow_split_ability,
			'command_list': child.command_list,
			'fusion_table': child.fusion_table,
			# layer 枚举存的是 int(-1/0/1)，转回 'back'/'mid'/'front' 字符串——
			# str(枚举) 会得到 "0" 这类数字面值，init_item_data 的 match 认不得
			'layer': ['back', 'mid', 'front'][child.layer + 1],
			'tags': Array(child.tags),
			'tilt_effect': child.tilt_effect,
			'animation': child.animation,
			'level': child.level,
			'show_direction_marker': child.show_direction_marker,
			'footsteps': child.footsteps,
		}
		if child.name == 'player':
			player = ob
		else:
			items_table.append(ob)
	return {
		'level_id': GameData.level_id,
		'gvars': GameData.vars.duplicate(true),
		'player': player,
		'items_table': items_table,
		'unpack_table': base_map.unpack_table,
		'pack_table': base_map.pack_table,
		'effective_arrange_table': base_map.effective_arrange_table,
		'plot_table': base_map.plot_table,
		'map_size': [base_map.size.x, base_map.size.y],
		'schedule': {},
	}

## 保存：当前地图详情写 存档/<level_id>.json，回退点写 save_data.json。
## 唯一调用方 = save 指令；debug 模式两样都只进内存，进程结束即清
func save_current_archive(base_map: BaseMap) -> void:
	if GameData.level_id.is_empty():
		return
	var snapshot := collect_save(base_map)
	if debug_mode:
		debug_archives[GameData.level_id] = snapshot
		debug_save_map = GameData.level_id
		print('[debug] 保存只进内存（不落盘）: ', GameData.level_id)
		return
	DirAccess.make_dir_recursive_absolute(archive_dir())
	write_json(archive_dir().path_join(GameData.level_id + '.json'), snapshot)
	write_save_map(GameData.level_id)

## 清除指定地图的单关卡存档（存档/<id>.json）。返回是否真的删了文件。
## debug 模式只清内存表
func clear_archive(level_id: String) -> bool:
	if debug_mode:
		return debug_archives.erase(level_id)
	var path := archive_dir().path_join(level_id + '.json')
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK

## 清除全部单关卡存档，keep_id（通常是当前地图）除外。返回删除数量。
## debug 模式只清内存表
func clear_all_archives(keep_id: String = '') -> int:
	if debug_mode:
		var mem_removed := 0
		for key in debug_archives.keys():
			if str(key) != keep_id:
				debug_archives.erase(key)
				mem_removed += 1
		return mem_removed
	var removed := 0
	var dir := DirAccess.open(archive_dir())
	if dir == null:   # 存档目录不存在 = 没东西可清
		return 0
	for f in dir.get_files():
		if f.ends_with('.json') and f.get_basename() != keep_id:
			if dir.remove(f) == OK:
				removed += 1
	return removed

## 退出游戏（Esc 菜单"想離開旅程"走这个）：直接退，不写任何存档文件。
## data.json 退出快照已废除，save 指令是唯一落盘入口
func quit_game() -> void:
	get_tree().quit()

## 切图（解释器/菜单层调这个）：游戏从不自动保存——旧图状态留给
## 作者手动 save；切 game 场景，game._ready 按 pending_level_id
## 载入（存档或全新）。切图不回退全局变量——只有 load 才回退
func switch_map(level_id: String) -> void:
	if GameData.switching_maps:
		return
	GameData.switching_maps = true
	GameData.stop = true
	# 摘掉旧图引用：场景即将释放，_physics_process 在切换间隙
	# 摸到 freed 对象会刷错误
	GameData.base_map = null
	GameData.interpreter = null
	pending_level_id = level_id
	get_tree().change_scene_to_file.call_deferred('res://main/game.tscn')
	await get_tree().scene_changed
	GameData.stop = false
	GameData.switching_maps = false

## 入口图 id：main_map（run_level 直进选项）优先，否则元数据.main。
## 与 boot 启动、load 无存档回退共用同一口径
func entry_level_id() -> String:
	if main_map != '':
		return main_map
	return str(metadata.get('main', 'home_0'))

## load 指令（回退点）：读 save_data.json.map → 切到那张图并按该图存档
## 重建、还原全局变量；没有回退点 → 回入口图全新进入、全局变量不回退。
## 走切场景链路（含过场），game._ready 按两个一次性标记决定还原与否
func load_from_save_point() -> void:
	var save_map := read_save_map()
	if save_map != '':
		load_restore_vars = true
		load_fresh = false
		switch_map(save_map)
	else:
		load_restore_vars = false
		load_fresh = true
		switch_map(entry_level_id())

## 把一份地图数据灌进 BaseMap 并 reload（game._ready 进图 / load 指令
## 原地重载共用）。认两种形态：存档（items_table/player）与
## 地图组原始数据（items_init_table/player_init_data），按键名分流
func apply_map_data(bm: BaseMap, data: Dictionary, run_on_start: bool) -> void:
	# 重建地图 = 复活（读档/切图/进图都走这里），解除死亡态与 Esc 封锁
	GameData.player_dead = false
	bm.unpack_table = str(data.get('unpack_table', ''))
	bm.pack_table = str(data.get('pack_table', ''))
	bm.plot_table = _plot_dict(data.get('plot_table', {}))
	# 地图尺寸：存档写 map_size（= BaseMap.size，格数-1）；地图组写 size（格数，
	# 编辑器按 32×18 起的格数保存），这里换算成 BaseMap.size。最小 31×17 由 setter 兜底
	if data.get('map_size') is Array and (data['map_size'] as Array).size() == 2:
		var ms: Array = data['map_size']
		bm.size = Vector2i(int(ms[0]), int(ms[1]))
	elif data.get('size') is Array and (data['size'] as Array).size() == 2:
		var gs: Array = data['size']
		bm.size = Vector2i(maxi(32, int(gs[0])) - 1, maxi(18, int(gs[1])) - 1)
	# 摄像机跟随开关（地图顶层字段，默认开；存档形态没这字段就保持现状）
	if data.has('camera_follow_player'):
		bm.camera_follow_player = bool(data['camera_follow_player'])
	if data.has('items_table'):
		# 存档形态：物件表/玩家表与 init_item/init_player 同构
		bm.effective_arrange_table = str(data.get('effective_arrange_table', ''))
		bm.items_init_table = JSON.stringify(
				_normalize_json_ints_array(data.get('items_table', [])))
		bm.player_init_data = _player_dict(data.get('player', {}))
	else:
		# 地图组原始形态
		bm.effective_arrange_table = JSON.stringify(data.get('effective_arrange_table', []))
		bm.items_init_table = JSON.stringify(
				_normalize_json_ints_array(data.get('items_init_table', [])))
		bm.player_init_data = _player_dict(data.get('player_init_data', {}))
	bm.reload(run_on_start)

## JSON 键值 → 字典（player_init_data 是 Dictionary[String, Variant] 类型属性）。
## 注意：类型化字典不能直接返回无类型 Dictionary，必须逐键拷进带类型的字典。
func _player_dict(d) -> Dictionary[String, Variant]:
	var norm := _normalize_json_ints(d)
	var out: Dictionary[String, Variant] = {}
	for key in norm:
		out[str(key)] = norm[key]
	# JSON 的 pos 是 [x, y]，init_player 不做转换，这里先转成 Vector2i
	if out.has('pos') and out['pos'] is Array and (out['pos'] as Array).size() == 2:
		var p: Array = out['pos']
		out['pos'] = Vector2i(int(p[0]), int(p[1]))
	return out


## JSON 往返会把整数字段变成 float（"level": 1 → 1.0），init_item_data 的
## typed int 属性吃 float 有转换风险——物件表/玩家表灌入前统一归位
func _normalize_json_ints(d) -> Dictionary:
	var out: Dictionary = {}
	if d is Dictionary:
		for key in d:
			out[str(key)] = d[key]
	if out.has('level') and out['level'] is float:
		out['level'] = int(out['level'])
	return out


func _normalize_json_ints_array(table) -> Array:
	var out: Array = []
	if table is Array:
		for ob in table:
			if ob is Dictionary:
				out.append(_normalize_json_ints(ob))
			else:
				out.append(ob)
	return out


## JSON 键值 → 地块材质表（plot_table 是 Dictionary[String, String] 类型属性）
func _plot_dict(d) -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	if d is Dictionary:
		for key in d:
			out[str(key)] = str(d[key])
	return out

## 关卡数据查询（缺关回落 GameData.level_list[null] 兜底图）
func level_data(level_id: String) -> Dictionary:
	if GameData.level_list.has(level_id):
		return GameData.level_list[level_id]
	return GameData.level_list[null]


# ---------- JSON 读写 ----------

func read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return null
	var parsed = JSON.parse_string(fa.get_as_text())
	fa.close()
	return parsed

func write_json(path: String, data) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var fa := FileAccess.open(path, FileAccess.WRITE)
	if fa == null:
		printerr('MapLoader: 写文件失败 "%s"' % path)
		return false
	fa.store_string(JSON.stringify(data, '\t'))
	fa.close()
	return true
