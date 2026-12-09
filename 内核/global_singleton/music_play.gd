extends Node

# 单例名称 Music
## BGM 单例：独立 BGM 总线（缺总线则启动时现场创建，挂在 Master 下），
## 与 Sound.volume（Master）互不影响，之后可单独调音乐音量。
## 淡入淡出时间协议（原版语义）：全局默认 fade_in_time / fade_out_time = 1.0，
## 由 fade_in_bgm / fade_out_bgm 两条独立指令设定，play_bgm / stop_bgm
## 隐式消费这两个默认值——平时切曲/停止不用指定时间。
## play_bgm(路径, db)：换曲 = 旧曲按 fade_out_time 淡出停 → 新曲按
## fade_in_time 淡入（0 = 直接出声）；同曲重复调用忽略；传 '' 等于停止。
## stop_bgm()：按 fade_out_time 淡出后停（0 = 立即停）。
## fade_in_bgm(time, [to_db]) / fade_out_bgm(time)：设定默认时间并立即执行
## 一次对应渐变（淡出结束自动停止——原版编辑器模板注明）。
## 渐变在线性音量域插值再转 dB（原版 interpolate_bgm_volumn 同款）。
## 路径约定：'ch1/BGM_title'（相对 sounds/bgm/，扩展名可省）或
## 'res://sounds/bgm/...' 绝对路径皆可。

const BGM_DIR := 'res://sounds/bgm/'

## 淡入淡出默认时间（秒）——fade_in_bgm / fade_out_bgm 指令设定，
## play_bgm / stop_bgm 隐式使用
var fade_in_time := 1.0
var fade_out_time := 1.0

## BGM 总线主音量（线性 0~1）
var volume: float = 1.0:
	set(v):
		volume = clampf(v, 0.0, 1.0)
		var idx := AudioServer.get_bus_index('BGM')
		if idx >= 0:
			AudioServer.set_bus_mute(idx, volume <= 0.0)
			if volume > 0.0:
				AudioServer.set_bus_volume_db(idx, linear_to_db(volume))

var _player: AudioStreamPlayer
var _fade_tween: Tween

## BGM 总线上低通效果的槽位号（原版 Sound.fade_bgm_esc_menu 的等价实现，
## 菜单打开时 BGM 闷化、关闭时解除）
var _lowpass_idx: int = -1

var current_bgm_path := ''
var current_bgm_db := 0.0


func _ready() -> void:
	# 树暂停（Esc 沉思界面）时 BGM 照常播放——原版菜单只闷化 BGM，不停止
	process_mode = Node.PROCESS_MODE_ALWAYS
	var idx := AudioServer.get_bus_index('BGM')
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, 'BGM')
		AudioServer.set_bus_send(idx, 'Master')
	# 挂低通效果（默认关闭；500Hz 闷化感明显，数值可调）
	_lowpass_idx = AudioServer.get_bus_effect_count(idx)
	var lowpass := AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = 500.0
	AudioServer.add_bus_effect(idx, lowpass)
	_player = AudioStreamPlayer.new()
	_player.bus = 'BGM'
	add_child(_player)
	set_lowpass(false)

## BGM 低通开关（原版 Esc 菜单 open/close 时调 fade_bgm_esc_menu(true/false)）
func set_lowpass(on: bool) -> void:
	var idx := AudioServer.get_bus_index('BGM')
	if idx < 0 or _lowpass_idx < 0:
		return
	AudioServer.set_bus_effect_enabled(idx, _lowpass_idx, on)

## 外置 BGM 表（地图包 外置资源/sounds/bgm/，id → 绝对路径；MapLoader 注册）。
## play_bgm 传的相对路径先查这张表，命中走运行时加载，没命中回落内置 res://
var external_bgm: Dictionary = {}

## 已解码的 BGM 流缓存（id / 路径 → AudioStream）。外置曲目走 load_from_file，
## 不缓存的话 A→B→A 每次切换都重新读盘解码；内置走 load() 本来就吃资源缓存。
var _stream_cache: Dictionary = {}

func register_external_bgm(dir_path: String) -> void:
	# 重新登记（换地图包）时作废旧缓存，避免同名 id 播到上一个包的文件
	_stream_cache.clear()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	_scan_external_bgm(dir, dir_path)

func _scan_external_bgm(dir: DirAccess, dir_path: String) -> void:
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != '':
		if dir.current_is_dir():
			if f != '.' and f != '..':
				_scan_external_bgm(dir, dir_path.path_join(f) + '/')
		else:
			var ext := f.get_extension().to_lower()
			if ext in ['wav', 'ogg', 'mp3']:
				var id := dir_path.path_join(f).trim_prefix(dir_path).get_basename()
				external_bgm[id] = dir_path.path_join(f)
		f = dir.get_next()
	dir.list_dir_end()

## 路径解析（带流缓存）：外置表命中走运行时加载；相对路径按 bgm/ 目录拼，
## 缺 .ogg 自动补；绝对路径直用
func _get_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	var s := _load_stream(path)
	if s != null:
		_stream_cache[path] = s
	return s

func _load_stream(path: String) -> AudioStream:
	if external_bgm.has(path):
		return GameData.load_audio_any(external_bgm[path])
	# 外置直连路径（play_user_bgm 传入的绝对路径/包内路径）：
	# 不在表里但文件真实存在 → 运行时加载（在拼 BGM_DIR 之前判）
	if FileAccess.file_exists(path):
		return GameData.load_audio_any(path)
	var p := path
	if not p.begins_with('res://'):
		p = BGM_DIR + p
	var s: AudioStream = load(p)
	if s == null and not p.ends_with('.ogg'):
		s = load(p + '.ogg')
	return s

## 播放/切换 BGM（协程：await 可等切换完成，不 await 则后台渐变）。
## 淡入淡出时间不在此指定——隐式吃 fade_out_time / fade_in_time 默认值
func play_bgm(path: String, db := 0.0) -> void:
	path = str(path)
	if path == current_bgm_path:
		return
	if current_bgm_path != '' and _player.playing:
		await fade_out_bgm(fade_out_time)   # 换曲：旧曲按默认淡出时间淡出停
	if path == '':
		return                              # 传 '' 即停止（上面已停/本来没放）
	var stream: AudioStream = _get_stream(path)
	if stream == null:
		push_warning('MusicPlay: 找不到 BGM "%s"' % path)
		current_bgm_path = ''
		return
	current_bgm_path = path
	current_bgm_db = db
	_player.stream = stream
	if fade_in_time > 0.0:
		_player.volume_db = linear_to_db(0.0)
		_player.play()
		await _fade_linear(db_to_linear(db), fade_in_time)
	else:
		_player.volume_db = db
		_player.play()

## 淡入：设定默认淡入时间并立即执行（不传 to_db = 回本曲设定音量）
func fade_in_bgm(time: float, to_db = null) -> void:
	fade_in_time = time
	if not _player.playing:
		return
	await _fade_linear(db_to_linear(to_db if to_db != null else current_bgm_db), time)

## 淡出：设定默认淡出时间并立即执行（淡出结束自动停止）
func fade_out_bgm(time: float) -> void:
	fade_out_time = time
	if not _player.playing:
		return
	await _fade_linear(0.0, time)
	_player.stop()
	current_bgm_path = ''

## 停止：按默认淡出时间淡出后停（fade_out_time=0 时立即停）
func stop_bgm() -> void:
	await fade_out_bgm(fade_out_time)

## 线性域音量渐变（时间 <=0 直接落位），旧渐变 tween 先杀防叠加
func _fade_linear(to: float, time: float) -> void:
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	if time <= 0.0:
		_player.volume_db = linear_to_db(to)
		return
	_fade_tween = create_tween()
	_fade_tween.tween_method(
		func(v: float) -> void: _player.volume_db = linear_to_db(v),
		db_to_linear(_player.volume_db), to, time)
	await _fade_tween.finished
