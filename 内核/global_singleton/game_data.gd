extends Node

var background_color: Color = Color():
	set(val):
		background_color = val
		base_map.reset_background_color(val)

var base_map: BaseMap = null

var interpreter: CommandInterpreter = null

## 玩家是否处于死亡流程（从 death 指令到读档/切图重建）。
## Ui 用它挡住 Esc——死亡状态下不允许开沉思菜单。
var player_dead: bool = false

var int_debug: bool = false

var typewriter: TypeWriter = null

const default_text_color: Color = Color(1.0, 1.0, 1.0, 1.0)

## 画面亮度（线性 0~1，1 = 不暗）。GameData 只存值，实际表现是 Ui 上的
## 半透明黑色遮罩：alpha = 1 - brightness（原版 light_level 三档 0.4/0.2/0）
var brightness: float = 1.0:
	set(val):
		brightness = clampf(val, 0.0, 1.0)
		var ui := _ui()
		if ui != null:
			ui.call('set_screen_darkness', 1.0 - brightness)

## 取 Ui 单例（GameData 早于 Ui 进树时可能拿不到，调用方自行判空）
func _ui() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().get_root().get_node_or_null('Ui')

const fonts: Font = preload("res://fonts/Zpix-v3.1.6.ttf")

# 物件可移动的每个方向
enum direction {
	up = 0,
	down = 1,
	left = 2,
	right = 3
}

var item_object = load("res://component/item.tscn")

var player_object = load("res://component/me.tscn")

var animation_object = {}

var eff_arrange = load("res://component/script/eff_arrange.gd")

var cut = load("res://shaders/cut.gdshader")

var dissolve = load("res://shaders/dissolve.tres")

## 自定义 Logger 实例（LoggerSink）。Logger 继承 RefCounted 而 autoload 必须是
## Node——所以它不能进 autoload 列表，只能在这里 new 出来挂给 OS。
## 必须放在 _ready 第一行：越早挂上，启动期 print 收得越全
var logger_sink = preload('res://ui/debug/script/logger_sink.gd').new()

func _ready() -> void:
	OS.add_logger(logger_sink)
	# 树暂停（Esc 沉思界面）时 _input 照常收键——繁简转换在菜单界面可用；
	# 代价是 _physics_process 需要自己挡 paused（见下）
	process_mode = Node.PROCESS_MODE_ALWAYS
	for file in ResourceLoader.list_directory("res://component/animation/"):
		# 只加载 .tscn；目录（如 script/）和 .uid 会加载失败
		if not file.ends_with('.tscn'):
			continue
		var fi = file.left(-len('.tscn'))
		var f = "res://component/animation/" + file
		print("init: 加载动画文件. {0} .".format([fi]))
		animation_object[fi] = load(f)
	read_ts_dictionary()
	process_mode = Node.PROCESS_MODE_ALWAYS
	__init__()
	# 状态设置延后到本帧末：亮度遮罩要摸 /root/Ui，而 Ui 在本单例之后才进树
	load_settings.call_deferred()
	# logger_sink 在上面 _ready 开头已挂给 OS（Logger 是 RefCounted，不能走 autoload）


# tick计数器

var count:int = 0

var count_max:int = 3

var _tick_ = 0

var tick_interval:float = count_max / 60.0

signal tick_event(tick_count:int)

func _physics_process(dt) -> void:
	# 本单例 ALWAYS（为了暂停期收 _input），tick 必须显式挡住树暂停——
	# 否则世界冻结了 tick 还在发，物件事件会被信号绕过暂停直接执行
	if not base_map or base_map.get('wait') or get_tree().paused or stop:
		return
	count += 1
	if count < count_max:
		return
	count = 0
	_tick_ += 1
	tick_event.emit(_tick_)

func is_tick_before(end_tick) -> bool:
	return _tick_ < end_tick if end_tick != -1 else false





# ---------------- 繁简转换层 ----------------
## 与原版同构：繁体文本是唯一数据源（物件 text、打字机正文、存档全存繁体），
## zh_cn = true 时只在渲染口做繁→簡逐字替换，切换不动任何游戏数据。
const TS_PATH := "res://datas/TSCharacters.txt"

var ts_dictionary: Dictionary = {}
var ts_white_list: String = ""   # 白名单字符不转换（机制与原版对齐，默认空）

## 繁简开关：切换时清缓存并刷新全部渲染口
var zh_cn: bool = false:
	set(val):
		if zh_cn == val:
			return
		zh_cn = val
		_t_to_s_cache.clear()
		refresh_translation()
		# 繁簡快捷键也能改到官方状态「簡體輔助功能」：把档位同步回去并落盘，
		# Esc 菜单下次打开显示的就是当前真实状态（菜单里改档位时档位已先写入，
		# 这里相等就不会重复保存）
		var lvl := 1 if val else 0
		if _settings_loaded and int(setting_levels.get('簡體輔助功能', -1)) != lvl:
			setting_levels['簡體輔助功能'] = lvl
			save_settings()

var _t_to_s_cache: Dictionary = {}

# ---------------- 自定义用词替换（原版 cn_text:AB） ----------------
## 原版机制：内联 tags 里的 'cn_text:AB' 声明「简体模式下把所有字面 A 替换成 B」，
## 处理的是繁简「用词习惯」差异而非字形差异（空白鍵→空格鍵、咖哩→咖喱）。
## 必须在繁简字形转换之前应用，替换出来的目标字才会继续参与繁→簡转换。
var cn_text_map: Dictionary = {}

## 登记一条 'cn_text:AB' 声明，返回是否新增/变更。
func register_cn_text(spec: String) -> bool:
	if not spec.begins_with('cn_text:'):
		return false
	var pair := spec.substr(8)
	if pair.length() < 2:
		return false
	var from := pair[0]
	var to := pair[1]
	if cn_text_map.get(from, '') == to:
		return false
	cn_text_map[from] = to
	_t_to_s_cache.clear()
	return true

## 按自定义表逐字替换（只在简体模式、繁简转换之前走）
func _apply_cn_text(text: String) -> String:
	if cn_text_map.is_empty():
		return text
	var s := ""
	for i in text.length():
		var ch := text[i]
		s += cn_text_map.get(ch, ch)
	return s

func read_ts_dictionary() -> void:
	if not FileAccess.file_exists(TS_PATH):
		printerr("[繁简转换] 找不到对照表 " + TS_PATH + "，繁简转换不可用")
		return
	var file := FileAccess.open(TS_PATH, FileAccess.READ)
	while not file.eof_reached():
		var line := file.get_line()
		var pair := line.split("\t")
		if pair.size() < 2 or pair[0].is_empty() or pair[1].is_empty():
			continue
		# 一对多取第一个候选字（OpenCC 表口径，同原版 pair[1][0]）
		ts_dictionary[pair[0]] = pair[1][0]
	print("[繁简转换] 对照表载入完成，{0} 组字对".format([ts_dictionary.size()]))

## 繁→簡逐字转换。渲染层每次重绘都会调，整串结果缓存避免逐字循环。
## 顺序固定：先自定义用词替换（cn_text:AB），再做字形繁→簡。
func t_to_s(text: String) -> String:
	if not zh_cn or text.is_empty():
		return text
	if _t_to_s_cache.has(text):
		return _t_to_s_cache[text]
	var src := _apply_cn_text(text)
	var s := ""
	for i in src.length():
		var ch := src[i]
		s += ch if ch in ts_white_list else ts_dictionary.get(ch, ch)
	_t_to_s_cache[text] = s
	return s

## 切换语言后刷新所有渲染口：物件字面重绘（draw 节点在 text_draw 组）+ 打字机标签换文
func refresh_translation() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group("text_draw"):
		node.queue_redraw()
	if typewriter:
		typewriter.refresh_translation()


# ---------------- 状态设置（Esc 菜单 · 想調整狀態） ----------------
## 官方状态：每张地图固定拥有、不可被清除（元数据里的自定义状态覆盖不掉它们）。
## 键序 = 菜单显示顺序；值 = 档位标签（照原版档位）。
## 状态名最多 6 个字（菜单里显示为「名字：档位」，名字后面必须带全角冒号）。
const OFFICIAL_SETTINGS: Dictionary = {
	'設定音效音量': ['無', '微', '小', '中', '大', '巨'],
	'設定音樂音量': ['無', '微', '小', '中', '大', '巨'],
	'設定畫面亮度': ['暗', '中', '亮'],
	'簡體輔助功能': ['關', '開'],
}
## 官方默认档位（原版 Global.settings 默认：se/bgm = 3「中」、light = 1、ts = 0「關」）
const OFFICIAL_DEFAULT_LEVELS: Dictionary = {
	'設定音效音量': 3,
	'設定音樂音量': 3,
	'設定畫面亮度': 1,
	'簡體輔助功能': 0,
}
## 档位 → 实际值。音量曲线照原版 Sound.set_se_volume / set_bgm_volume；
## 亮度三档 → 遮罩 alpha 0.4/0.2/0（原版 UI.refresh_screen_light）
const SE_VOLUMES: Array[float] = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]
const BGM_VOLUMES: Array[float] = [0.0, 0.1, 0.2, 0.3, 0.5, 0.7]
const BRIGHTNESS_LEVELS: Array[float] = [0.6, 0.8, 1.0]

const SETTING_NAME_MAX := 6
## 官方状态存用户目录（跨地图通用）；自定义状态由 MapLoader 存进地图包
## save_data.json 的 "settings" 键，不进这里
const SETTINGS_PATH := 'user://settings.json'

## 当前所有状态的档位下标（官方 + 当前地图自定义）
var setting_levels: Dictionary = {}
## load_settings 是否已跑过：没跑过时 setting_levels 是空的，
## 此时任何 save 都会把官方档位写成 0，先挡掉
var _settings_loaded := false
## 当前地图的自定义状态定义：名称 -> 档位标签数组（MapLoader 按元数据 new_settings 灌入）
var extra_settings: Dictionary = {}

## 全部状态名：官方在前、自定义按元数据声明顺序在后
func setting_names() -> Array:
	var out: Array = []
	for k in OFFICIAL_SETTINGS:
		out.append(k)
	for k in extra_settings:
		if not out.has(k):
			out.append(k)
	return out

func is_official_setting(name: String) -> bool:
	return OFFICIAL_SETTINGS.has(name)

func has_setting(name: String) -> bool:
	return OFFICIAL_SETTINGS.has(name) or extra_settings.has(name)

func setting_options(name: String) -> Array:
	if OFFICIAL_SETTINGS.has(name):
		return OFFICIAL_SETTINGS[name]
	return extra_settings.get(name, [])

## 当前档位下标（缺省回 0；越界由调用方按 options 夹取）
func setting_level(name: String) -> int:
	return int(setting_levels.get(name, 0))

## 当前档位标签（get_setting 指令拿到的就是这个字符串）
func get_setting(name: String) -> String:
	var opts := setting_options(name)
	if opts.is_empty():
		return ''
	return str(opts[clampi(setting_level(name), 0, opts.size() - 1)])

## 全部状态的副本 {状态名: [档位...]}（get_setting_list 指令用）。
## 返回副本，脚本改它不会污染状态定义
func setting_list() -> Dictionary:
	var out: Dictionary = {}
	for name in setting_names():
		out[name] = setting_options(name).duplicate()
	return out

## 设置档位：value 可以是档位下标（int/float）也可以是档位字符串。
## 官方状态立即落到 Sound/Music/brightness/zh_cn 并写 user://settings.json；
## 自定义状态只记档位并写回地图包 save_data.json。返回是否成功。
func set_setting(name: String, value) -> bool:
	if not has_setting(name):
		return false
	var idx := _resolve_setting_level(name, value)
	if idx < 0:
		return false
	setting_levels[name] = idx
	_apply_setting(name)
	if extra_settings.has(name):
		MapLoader.write_custom_settings(custom_setting_levels())
	else:
		save_settings()
	return true

## 值 → 档位下标（-1 = 无效）。数字直接当索引夹取；字符串先按标签找，
## 找不到再试数字；bool 按 0/1 处理
func _resolve_setting_level(name: String, value) -> int:
	var opts := setting_options(name)
	if opts.is_empty():
		return -1
	if value is bool:
		return clampi(1 if value else 0, 0, opts.size() - 1)
	if value is int or value is float:
		return clampi(int(value), 0, opts.size() - 1)
	if value is String:
		var s: String = value
		var found := opts.find(s)
		if found >= 0:
			return found
		if s.strip_edges().is_valid_int():
			return clampi(s.strip_edges().to_int(), 0, opts.size() - 1)
	return -1

## 档位落到实际系统（自定义状态没有实际副作用）
func _apply_setting(name: String) -> void:
	var idx := setting_level(name)
	match name:
		'設定音效音量':
			Sound.volume = SE_VOLUMES[clampi(idx, 0, SE_VOLUMES.size() - 1)]
		'設定音樂音量':
			Music.volume = BGM_VOLUMES[clampi(idx, 0, BGM_VOLUMES.size() - 1)]
		'設定畫面亮度':
			brightness = BRIGHTNESS_LEVELS[clampi(idx, 0, BRIGHTNESS_LEVELS.size() - 1)]
		'簡體輔助功能':
			zh_cn = idx == 1

## 自定义状态的档位快照（写 save_data.json 用）
func custom_setting_levels() -> Dictionary:
	var out: Dictionary = {}
	for name in extra_settings:
		out[name] = setting_level(name)
	return out

## MapLoader 进包时灌入：defs = 元数据.new_settings，saved = save_data.json 的 settings。
## 先清掉上一个包的自定义状态，官方状态永远保留；定义非法（名字超 6 字 /
## 与官方重名 / 档位不是非空数组）整条跳过并报错，不让坏数据带崩菜单
func apply_extra_settings(defs: Dictionary, saved: Dictionary) -> void:
	for old_name in extra_settings:
		setting_levels.erase(old_name)
	extra_settings.clear()
	for raw_name in defs:
		var name := str(raw_name)
		var options = defs[raw_name]
		if not _valid_custom_setting(name, options):
			continue
		var opts: Array = []
		for o in options:
			opts.append(str(o))
		extra_settings[name] = opts
		var lvl := 0
		if saved.has(name):
			lvl = clampi(int(saved[name]), 0, opts.size() - 1)
		setting_levels[name] = lvl

func _valid_custom_setting(name: String, options) -> bool:
	if name.strip_edges().is_empty():
		printerr('[状态设置] 自定义状态名为空，忽略')
		return false
	if name.length() > SETTING_NAME_MAX:
		printerr('[状态设置] 自定义状态名「%s」超过 %d 个字，忽略' % [name, SETTING_NAME_MAX])
		return false
	if OFFICIAL_SETTINGS.has(name):
		printerr('[状态设置] 自定义状态名「%s」与官方状态重名，忽略' % name)
		return false
	if name.contains('：') or name.contains(':') or name.contains('\n'):
		printerr('[状态设置] 自定义状态名「%s」含非法字符（：或换行），忽略' % name)
		return false
	if not options is Array or (options as Array).is_empty():
		printerr('[状态设置] 自定义状态「%s」的档位不是非空数组，忽略' % name)
		return false
	for o in options:
		var s := str(o)
		if s.strip_edges().is_empty():
			printerr('[状态设置] 自定义状态「%s」里有空档位，忽略整条' % name)
			return false
		if s.contains('\n'):
			printerr('[状态设置] 自定义状态「%s」的档位含换行，忽略整条' % name)
			return false
	return true

## 读官方状态并应用（GameData 启动时延后调用一次）。
## 文件缺失/损坏一律走官方默认档位
func load_settings() -> void:
	var data = MapLoader.read_json(SETTINGS_PATH)
	var off: Dictionary = {}
	if data is Dictionary and data.get('official') is Dictionary:
		off = data['official']
	for name in OFFICIAL_SETTINGS:
		var opts: Array = OFFICIAL_SETTINGS[name]
		var lvl: int = OFFICIAL_DEFAULT_LEVELS[name]
		if off.has(name):
			lvl = clampi(int(off[name]), 0, opts.size() - 1)
		setting_levels[name] = lvl
	_settings_loaded = true
	for name in OFFICIAL_SETTINGS:
		_apply_setting(name)

## 写官方状态到 user://settings.json
func save_settings() -> void:
	if not _settings_loaded:
		return   # 读档前的写会把未初始化档位写成 0，宁可不写
	var official: Dictionary = {}
	for name in OFFICIAL_SETTINGS:
		official[name] = setting_level(name)
	MapLoader.write_json(SETTINGS_PATH, {'official': official})


const animation_list:Dictionary[String, String] = {
	'开门': 'door.open',
	'关门': 'door.close',
	'锁门': 'door.lock',
	'解锁门': 'door.unlock',
	'冰融化': 'ice_melt',
	'移动酒': 'wine.wine_move',
	'喝酒': 'wine.wine_drink',
	'装酒': 'wine.pouring_wine',
	
	'開門': 'door.open',
	'關門': 'door.close',
	'鎖門': 'door.lock',
	'解鎖門': 'door.unlock',
	'移動酒': 'wine.wine_move',
	'裝酒': 'wine.pouring_wine'
}


const user_se_list: Dictionary = {
	'手套推': "dulr/push/",
	'手套拉': "dulr/pull/move/",
	'剑成功删': "sword/swing/",
	'剑失败删': "sword/fail/",
	'狗叫1': "user/dog_bark/",
	'开关': "user/switch/",
	'鸟叫1': "user/bird/",
	'钟': "user/se1/SE_1_8_clock_ticktock_loop中",
	'铃': "user/se1/SE_1_19_bell_loud",
	'铁锤': "user/se1/SE_1_25_hammer_hit",
	'凿刀': "user/se1/SE_1_26_grind",
	'棘轮': "user/se1/SE_1_27_gear",
	'关门': "user/close_door",
	'开门': "user/open_door",
	'锁门': "user/lock_door",
	'壁炉': "user/se1/SE_1_7_fireplace_loop中",
	'巨人步伐': "user/giant_step/",
	'拿取玻璃瓶': "user/glass_bottle_hold/",
	'接住玻璃瓶': "user/glass_bottle_pick_1",
	'废墟恢复': "user/house_recover",
	'解锁': "user/lock_unlock_1",
	'菜单点击': "user/menu_click",
	'岩石破裂': "user/rock_break_1",
	'岩石破裂掉落': "user/rock_break_drop_1",
	'史莱姆被打': "user/slime_hit/",
	'史莱姆移动1': "user/slime_move/",
	'史莱姆移动2': "user/se2/slime_move/",
	'史莱姆变酸': "user/slime_tranform_1",
	'史莱姆死亡': "user/slime_vanish/",
	'史莱姆被踩': "user/se2/SE_2_6_slime_dead_B",
	'磁带倒转': "system/twist_long_1",
	'打字机确认': "system/typerwriter_return",
	'轻系统确认': "system/typerwriter_feedpaper_1",
	'重系统确认': "system/typerwriter_feedpaper_2",
	'玩家死亡': "system/switch2",
	'蛇妖叫': "user/se2/snake_hiss/",
	'蛇妖媚眼': "user/se2/wink/",
	'土壤迸裂': "user/se2/word_crash/",
	'石化': "user/se2/stonelize/",
	'咽口水': "user/se2/eat/SE_2_52_eat吞",
	'咬': "user/se2/eat/SE_2_52_eat咬",
	'巨物落地': "user/se3/smash_ground/",
	'玻璃瓶翻倒': "user/se3/SE_3_15_wine_glass_put",
	'喝水': "user/se3/SE_3_16.1_wine_glass_drink",
	'翻找': "user/se3/SE_3_16_wine_glass_slide",
	'倒酒': "user/se3/SE_3_16_wine_glass_多給倒酒聲A",
	'巨人踩踏': "user/se3/SE_3_29_giant_walk_踏踩正常版A",
	'教堂头骨碎裂': "user/se3/SE_3_34_bone_crack",
	'教堂头骨变化': "user/se3/SE_3_38_bone_transform",
	'教堂头骨消失': "user/se3/SE_3_39_bone_break",
	'龙叫': "user/se3/SE_3_49_dragon",
	'群众欢呼': "user/se3/SE_3_57_crowd_yell",
	'钥匙抖动': "user/se4/SE_4_10_key_take",
	'钥匙插入': "user/se4/SE_4_14_key_insert",
	'机关旋转': "user/se4/key_rotate/",
	'机关解锁': "user/se4/key_unlock/",
	'石门推动': "user/se4/door_stone/",
	'石子落下': "user/se4/SE_4_26_rock_drop_敲頭",
	'玻璃碎裂': "user/se4/SE_4_28_glass_break",
	'光线反射': "user/se4/SE_4_30_mirror_reflect",
	'头盔落地': "user/se4/SE_4_32_helmet_drop_D",
	'大风吹过': "user/se4/SE_4_40_leaf_windy",
	'搭桥': "user/se4/SE_4_41_block_build",
	'拆桥': "user/se4/SE_4_42_block_break",
	'落水': "user/se4/SE_4_43_water_fall_in",
	'鹅叫': "user/se4/goose/",
	'巨人挥拳': "user/se4/SE_4_58_giant_punch",
	'撕碎': "user/se4/word_tearing/",
	'巨人离开': "user/se4/SE_4_61_giant_step",
	'结冰1': "user/se4/SE_4_ice_crack_1",
	'结冰2': "user/se5/SE_5_3_ice_gather",
	'机关打开': "user/se5/SE_5_6_iron_gate_change_B",
	'从椅子上站起': "user/se5/SE_5_27.1_chair_show",
	'掀起地毯': "user/se5/SE_5_27_carpet_show",
	'推动桌子': "user/se5/SE_5_28_table_show",
	'石头敲击': "user/se5/SE_5_29_rock_put",
	'放置玻璃瓶': "user/se5/SE_5_30_vase_put",
	'穿戴锁链甲': "user/se5/SE_5_31_armor_put",
	'点火': "user/se5/SE_5_32_match_lit",
	'火焰燃烧': "user/se5/SE_5_33_table_burn",
	'玻璃瓶落地': "user/se5/SE_5_37_glass_bottle_fall",
	'撕开地毯': "user/se5/SE_5_39_carpet_tear",
	'收起钥匙串': "user/se5/SE_5_44_key_put",
	'忽然闪过1': "user/se5/SE_5_47_wood_swing",
	'冷风': "user/se5/SE_5_48_breeze",
	'一连串鸟叫': "user/se5/SE_5_52_bird_nervous",
	'鸟叫2': "user/se5/bird_short/",
	'忽然闪过2': "user/se5/SE_5_57_wind",
	'纽扣落地': "user/se5/button_fall/",
	'镜面反射1': "user/se5/SE_5_79_canvas_paint_A",
	'镜面反射2': "user/se5/SE_5_79_canvas_paint_B",
	'冰碎': "user/se5/SE_5_97_ice_crash_short",
	'翻页': "user/book_page/",
	'龙吼': "user/se7/SE_3_49_dragon_kill",
	'光束': "user/se7/SE_4_4_ice_beam",
	'魑魅魍魉': "user/se7/SE_4_7_monster",
	'魔龙振翅': "user/se7/SE_4_9.1_dragon_near",
	'魔龙坠落': "user/se7/SE_4_9.2_dragon_breath 巨龍降落加入機械感",
	'按下安全开关': "user/se7/SE_4_13_button_push",
	'安全开关弹回': "user/se7/SE_4_15_button_return",
	'纸张飞散': "user/se7/word_away/",
	'黑洞吸入': "user/se7/SE_4_18_word_away_C",
	'擦除': "user/se7/SE_4_20_word_reveal",
	'展翅飞翔': "user/se7/SE_4_25_word_wing 單次上飛振翅聲",
	'飞速气流声': "user/se7/SE_4_28_air_passing_C",
	'最后的四目头盔': "user/se7/SE_4_33_dragon_tear",
	'最后的杜尔手套': "user/se7/SE_4_34_dragon_zip",
	'魔龙死亡': "user/se7/SE_4_35.1_dragon_vanish",
	'最后的贝克思贝斯之剑': "user/se7/SE_4_35_dragon_slash 素材1",
	'错误乱码1': "user/se7/SE_4_37_word_glitch 素材1",
	'错误乱码2': "user/se7/SE_4_37_word_glitch 素材2",
	'错误乱码3': "user/se7/SE_4_37_word_glitch",
	'心智打字机确认': "user/SE_4_3_light_box_C",
	'扔纸团': "user/power/"
}

## BGM 常量名称表（play_bgm 指令用，与 user_se_list 同设计）：
## 名称 -> 相对 sounds/bgm/ 的路径（缺 .ogg 自动补，扩展名可省）。
## 名称随意改，路径别动；新增曲子丢进 sounds/bgm/ 后在此加一行即可
const user_bgm_list: Dictionary = {
	# ---简体---
	
	# 第一章
	'标题曲': "ch1/BGM_title",
	'我的房间': "ch1/BGM_1_1_room1",
	'美好的克里皮': "ch1/BGM_1_10_rookie_village_AB",
	'点亮克里皮小铺': "ch1/BGM_1_17_shop",
	'我去': "ch1/BGM_1_31_faith_AB",
	'结局将被写下': "ch1/BGM_1_32_intro",
	'再生父母之塔': "ch1/BGM_1_33_holy_tower",
	# 第二章
	'曲折': "ch2/BGM_2_18_cave",
	'所谓圣器_绝非唾手可得': "ch2/BGM_2_20_cave_sword_AB",
	'苏醒的库尔提': "ch2/BGM_2_50_qwerty_happy",
	'诡异的库尔提': "ch2/BGM_2_7_qwerty_sad",
	# 第三章
	'勇者之村': "ch3/BGM_3_11_herotown_peace_AB",
	'大家都叫我“八天的”': "ch3/BGM_3_13_bar",
	'肃穆的人骨教堂': "ch3/BGM_3_32.1_bone",
	'添谱来堂': "ch3/BGM_3_43_template_AB",
	'踏上旅途_由我拯救公主': "ch3/BGM_3_64_hero_road_D",
	# 第四章
	'无能为力的颜色': "ch4/BGM_4_19_outpost",
	'别紧张_没人认识勇者': "ch4/BGM_4_2_outpost_outside",
	'仰望双头巨人': "ch4/BGM_4_49_giant_AB",
	'碎片': "ch4/BGM_4_61.1_giant_2_AB",
	'什么都无法舍弃的人_注定什么都改变不了': "ch4/BGM_4_62_castle_ahead",
	# 第五章
	'石头_墨水_木条和羽毛': "ch5/BGM_5_26_liveing_room_3",
	'抵达魔龙城': "ch5/BGM_5_4_castle_gate_look_castle_AB",
	'不小心丢失了时间的世界': "ch5/BGM_5_67_princess",
	'三幅画的碎片': "ch5/BGM_5_73_hallway_AB",
	'机会已然消失': "ch5/BGM_5_95_dragon_first_BB",
	# 第六章
	'最后再以失败迎来终章': "ch6/BGM_6_2_worst_ending",
	'你是我在等待的那一个_人': "ch6/BGM_6_4_princess_message_AB",
	'告别诗人': "ch6/BGM_6_7_farewell",
	# 第七章
	'无言之境': "ch7/BGM_4_20_1_no_word_drone",
	'魔龙的终焉': "ch7/BGM_4_32_dragon_kill_AB",
	# 第八章
	'我在骗谁呢': "ch8/BGM_4_1_mindtyper",
	'你喜欢这个故事吗': "ch8/BGM_4_12_princess",
	'我睁开眼睛': "ch8/BGM_4_6_Room_PitchRev",
	# 世界（文字游戏世界）
	'文字游戏世界': "world/001_wgwTitle",
	'平行世界': "world/002_wgwUI",
	
	# ---繁体---
	
	# 第一章
	'標題曲': "ch1/BGM_title",
	'我的房間': "ch1/BGM_1_1_room1",
	'點亮克里皮小鋪': "ch1/BGM_1_17_shop",
	'結局將被寫下': "ch1/BGM_1_32_intro",
	
	# 第二章
	'所謂聖器_絕非唾手可得': "ch2/BGM_2_20_cave_sword_AB",
	'甦醒的庫爾提': "ch2/BGM_2_50_qwerty_happy",
	'詭異的庫爾提': "ch2/BGM_2_7_qwerty_sad",
	
	# 第三章
	'肅穆的人骨教堂': "ch3/BGM_3_32.1_bone",
	'添譜來堂': "ch3/BGM_3_43_template_AB",
	
	# 第四章
	'無能為力的顏色': "ch4/BGM_4_19_outpost",
	'別緊張_沒人認識勇者': "ch4/BGM_4_2_outpost_outside",
	'仰望雙頭巨人': "ch4/BGM_4_49_giant_AB",
	'什麼都無法捨棄的人_注定什麼都改變不了': "ch4/BGM_4_62_castle_ahead",
	
	# 第五章
	'石頭_墨水_木條和羽毛': "ch5/BGM_5_26_liveing_room_3",
	'抵達魔龍城': "ch5/BGM_5_4_castle_gate_look_castle_AB",
	'不小心丟失了時間的世界': "ch5/BGM_5_67_princess",
	'三幅畫的碎片': "ch5/BGM_5_73_hallway_AB",
	'機會已然消失': "ch5/BGM_5_95_dragon_first_BB",
	
	# 第六章
	'最後再以失敗迎來終章': "ch6/BGM_6_2_worst_ending",
	'你是我在等待的那一個_人': "ch6/BGM_6_4_princess_message_AB",
	'告別詩人': "ch6/BGM_6_7_farewell",
	
	# 第七章
	'無言之境': "ch7/BGM_4_20_1_no_word_drone",
	'魔龍的終焉': "ch7/BGM_4_32_dragon_kill_AB",
	
	# 第八章
	'我在騙誰呢': "ch8/BGM_4_1_mindtyper",
	'你喜歡這個故事嗎': "ch8/BGM_4_12_princess",
	'我睜開眼睛': "ch8/BGM_4_6_Room_PitchRev",
	
	# 世界（文字遊戲世界）
	'文字遊戲世界': "world/001_wgwTitle"
}

# 游戏数据

var stop: bool = false:
	set(val):
		stop = val
		get_tree().paused = val

# 全局变量
var vars: Dictionary = {}
# 关卡级别
var level_id: String = ""

func _input(event: InputEvent) -> void:
	if event.is_action_released("切换语言"):
		zh_cn = not zh_cn
		# 玩家尝试切换简体辅助功能 → 钩子；沉思界面暂停期间排队的帧
		# 会在关闭 esc 后才由解释器执行（自动满足「关掉才执行」）
		dispatch_lang_hook()


## 触发 on_switch_lang（没有声明该事件的物件就什么都不发生）
func dispatch_lang_hook() -> int:
	if interpreter == null or not is_instance_valid(interpreter):
		return 0
	return interpreter.dispatch_hook('on_switch_lang')


var hint_list: Dictionary = {
	null: {
		'level_name': '未知場景',
		'title': '一個在故事外的場景，在無邊的宇宙中被拾起。',
		'hint_1': '看著這些文字，卻什麼也沒想起。'
	}
}

var level_list: Dictionary = {
	null: {
		'player_init_data': {
			'text': '我',
			'pos': [5, 5]
		},
		'item_tabel': [
			{'text': '這是預設地圖，不存在或不完整的關卡都來這。', 'pos': [1, 16]}
		],
		'unpack_table': "",
		'pack_table': "",
		'effective_arrange_table': [],
		'plot_table': {'0, 0:31, 17': '地毯'}
	}
}

const map_object: PackedScene = preload("res://component/base_map.tscn")

## 外置资源登记表（MapLoader._register_resources 填充，id → 绝对路径）；
## textures/animations 目前只登记，消费侧按需接入
var external_textures: Dictionary = {}
var external_animations: Dictionary = {}

## 绝对路径按扩展名加载音频流（res:// 打包资源外的运行时加载，
## 外置 se/bgm 都走这里）。不支持 wav/ogg/mp3 之外的格式
func load_audio_any(path: String) -> AudioStream:
	var ext := path.get_extension().to_lower()
	match ext:
		'ogg':
			return AudioStreamOggVorbis.load_from_file(path)
		'mp3':
			return AudioStreamMP3.load_from_file(path)
		'wav':
			return AudioStreamWAV.load_from_file(path)
	printerr('GameData: 不支持的音频格式 "%s"' % path)
	return null

var switching_maps: bool = false

func switch_map(map_name: String):
	# 游戏化后切图链路收口到 MapLoader：游戏从不自动保存，切 game 场景 →
	# game._ready 按 pending_level_id 载入（存档或全新）
	MapLoader.switch_map(map_name)

## 读档（解释器 load 指令收口）：按 save_data.json 的回退点切图读档——
## 有回退点则切到那张图、按存档重建并还原全局变量；
## 无回退点则回入口图全新进入（全局变量不回退）
func reload_map():
	MapLoader.load_from_save_point()



func __init__():
	Ui.add_mask("user_mask", Color(0.0, 0.0, 0.0, 0.0))
