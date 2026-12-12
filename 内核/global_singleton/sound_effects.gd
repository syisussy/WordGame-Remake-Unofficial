extends Node

# 单例名称 Sound
## 音效单例：启动时递归遍历 res://sounds/se/ 预载全部音效文件，
## id = 相对 se/ 的子路径去扩展名（如 'base_map/type/eff'）——路径即命名空间，
## 按调用方/用途分文件夹组织，天然无同名冲突。
## 播放按需生成 AudioStreamPlayer 子节点，播完自毁（天然多音轨，
## 连续播放互不打断）。

const SE_DIR := 'res://sounds/se/'

## 音效音量（线性 0~1），写在独立的 SE 总线上（Master 的子总线）——
## 所有音效统一缩放，play/play_at/play_random 的 volume_db 是在它之上的逐次微调。
## 独立总线的意义：Esc 菜单的「設定音效音量」不能连 BGM 一起调
## （BGM 走 Music 自己的 BGM 总线，同样挂在 Master 下）。
## Sound.volume = 0.5   # 一半音量
var volume: float = 0.5:
	set(v):
		volume = clampf(v, 0.0, 1.0)
		var bus := AudioServer.get_bus_index('SE')
		if bus < 0:
			return
		AudioServer.set_bus_mute(bus, volume <= 0.0)
		if volume > 0.0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(volume))

var se_list: Dictionary = {}



## 播放过期警告只发一次的记录（打字机每字一发，缺文件不能刷屏）
var _missing_warned: Dictionary = {}

func _ready() -> void:
	# 树暂停（Esc 沉思界面）时菜单音效照常出声——否则开菜单的音效刚播就被暂停吃掉
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 独立 SE 总线（缺则现场建，挂在 Master 下），音效播放器全部走它
	var idx := AudioServer.get_bus_index('SE')
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, 'SE')
		AudioServer.set_bus_send(idx, 'Master')
	_scan_dir(SE_DIR)
	volume = volume   # 自赋值触发 setter：把声明的音量真正落到 SE 总线
					  # （默认 0.5，之前 setter 只在手动赋值时才跑，启动后一直是满音量）

## 递归遍历音效目录预载进字典（子文件夹也收录）。
## 枚举必须用 ResourceLoader.list_directory（4.4+，导出前后行为一致：
## 目录项带 '/' 尾巴，文件项是干净文件名）——
## **不能靠 DirAccess 列 res/**：导出后音频本体收进 .godot/imported/，
## 原路径只剩 *.import 存根（连 .remap 都没有，remap 走 ResourceLoader
## 内部表），DirAccess 一列全是存根，跳过它们 = 一个音效都收不到。
## 读取用 load()：它走内部 remap 直接命中导入产物，编辑器和导出包通吃。
func _scan_dir(dir_path: String) -> void:
	var entries := ResourceLoader.list_directory(dir_path)
	if entries.is_empty():
		_scan_dir_diraccess(dir_path)   # 兜底：异常时退回 DirAccess
		return
	for e in entries:
		if e.ends_with('/'):
			_scan_dir(dir_path + e)     # 子文件夹递归收录
		elif e.ends_with('.import'):
			continue
		else:
			var ext := e.get_extension().to_lower()
			if ext in ['wav', 'ogg', 'mp3']:
				var path := dir_path + e
				var stream: AudioStream = load(path)
				if stream != null:
					se_list[path.trim_prefix(SE_DIR).get_basename()] = stream

## DirAccess 兜底扫描（list_directory 拿不到内容时用；处理
## *.import 存根——导出包里音频只剩它，本体路径 load() 可达）
func _scan_dir_diraccess(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_warning('SoundEffects: 无法打开音效目录 %s' % dir_path)
		return
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != '':
		if dir.current_is_dir():
			if f != '.' and f != '..':
				_scan_dir_diraccess(dir_path + f + '/')
		else:
			var fname := f.trim_suffix('.remap')
			if fname.ends_with('.import'):
				fname = fname.trim_suffix('.import')
			if fname.get_extension().to_lower() in ['wav', 'ogg', 'mp3']:
				var path := dir_path + fname
				var stream: AudioStream = load(path)
				if stream != null:
					se_list[path.trim_prefix(SE_DIR).get_basename()] = stream
		f = dir.get_next()
	dir.list_dir_end()

## 注册外置音效目录（地图包 外置资源/sounds/se/，MapLoader 调用）。
## id = 相对目录的子路径去扩展名，与内置命名规则一致——
## **与内置同名时覆盖内置**（地图作者可替换原生音效）。
## 目录形式音效（如 my_se/）递归展开成 'my_se/子文件'，天然适配 play_random
func register_external_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	_scan_external_dir(dir, dir_path)

func _scan_external_dir(dir: DirAccess, dir_path: String) -> void:
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != '':
		if dir.current_is_dir():
			if f != '.' and f != '..':
				_scan_external_dir(dir, dir_path.path_join(f) + '/')
		else:
			var ext := f.get_extension().to_lower()
			if ext in ['wav', 'ogg', 'mp3']:
				var id := dir_path.path_join(f).trim_prefix(dir_path).get_basename()
				var stream := GameData.load_audio_any(dir_path.path_join(f))
				if stream != null:
					se_list[id] = stream
		f = dir.get_next()
	dir.list_dir_end()

## 音效是否存在（id = 相对 se/ 的子路径去扩展名，如 'base_map/type/eff'）
func has(id: String) -> bool:
	return se_list.has(id)

## 播放音效，返回播放器节点（可继续调 volume_db/pitch_scale 细调）；
## id 不存在时警告一次并返回 null
func play(id: String, volume_db: float = 0.0) -> AudioStreamPlayer:
	var stream = _get_stream(id)
	if stream == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = 'SE'
	p.volume_db = volume_db
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p

## 按地图位置播放（对应原版 PositionSE：音量随相机距离衰减），
## 传入世界像素坐标，返回 AudioStreamPlayer2D
func play_at(id: String, world_pos: Vector2, volume_db: float = 0.0) -> AudioStreamPlayer2D:
	var stream = _get_stream(id)
	if stream == null:
		return null
	if GameData.base_map == null or not is_instance_valid(GameData.base_map):
		return null
	var p := AudioStreamPlayer2D.new()
	p.stream = stream
	p.bus = 'SE'
	p.volume_db = volume_db
	p.max_distance = 1000.0    # 16.7 格内可闻（60px/格）
	p.global_position = world_pos
	GameData.base_map.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p

## 随机音效：传一个文件夹（如 'base_map/'、'res://sounds/se/base_map/'），
## 在字典里找 id 以该文件夹开头的全部音效合成数组，随机挑一个播放。
## 绝对路径自动剥掉 se/ 前缀，缺尾斜杠自动补；传 '' 即全库随机。
## 返回播放器节点；文件夹里没音效时警告一次并返回 null
func play_random(folder_path, volume_db: float = 0.0) -> AudioStreamPlayer:
	var folder: String = str(folder_path)
	if folder.begins_with(SE_DIR):
		folder = folder.trim_prefix(SE_DIR)
	if folder != '' and not folder.ends_with('/'):
		folder += '/'
	var ids: Array = []
	for id in se_list:
		if id.begins_with(folder):
			ids.append(id)
	if ids.is_empty():
		if not _missing_warned.has(folder):
			_missing_warned[folder] = true
			push_warning('SoundEffects: play_random 文件夹里没有音效 "%s"' % folder)
		return null
	return play(ids[randi() % ids.size()], volume_db)

## 查表 + 缺失警告（每个 id 只警告一次）；
## 带扩展名的调用（如 'x/y.wav'）自动去扩展名重查一次——id 约定无扩展名，
## 但直接写文件全名是高频手误，容错比警告更有用
func _get_stream(id: String) -> AudioStream:
	if se_list.has(id):
		return se_list[id]
	var base := id.get_basename()
	if base != id and se_list.has(base):
		return se_list[base]
	# 外置直连路径（play_user_se 传入的绝对路径/包内路径）：
	# 不在表里但文件真实存在 → 运行时加载
	if FileAccess.file_exists(id):
		return GameData.load_audio_any(id)
	if not _missing_warned.has(id):
		_missing_warned[id] = true
		push_warning('SoundEffects: 不存在音效 id "%s"' % id)
	return null
