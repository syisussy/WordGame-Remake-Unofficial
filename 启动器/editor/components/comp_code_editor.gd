class_name CompCodeEditor
extends CompBase
## 内核汇编专用代码编辑器，只用于汇编物件（mode=full）与内联汇编（mode=inline）。
## 功能：行首操作码 / on_ 段名补全（自动 + Ctrl+Space）、括号配对检查、
## 左括号自动补右括号、括号间回车展开缩进、退格删空对、tab 缩进继承。
## 缩进标准：一个制表符 = 一级缩进（CodeEdit auto_indent + indent_use_spaces=false）。
## 指令与段名数据来自内核 command_interpreter.gd / item.gd，改动内核时需同步。
const VariantLenientParser = preload('res://editor/variant_lenient.gd')

# ---------- 补全数据（内核指令集） ----------
## 17 个事件段（内核 item.gd event_list），段名全部以 on_ 开头。
const EVENTS: Dictionary = {
	'on_start': '游戏开始',
	'on_touch': '被物件碰到时',
	'on_p_touch': '被玩家碰到时',
	'on_check': '玩家调查时',
	'on_call': '被 call 调用时',
	'on_unpack': '被拆字器拆分时',
	'on_pack': '被合字器合并时',
	'on_fusion': '被融合器融合时',
	'on_delete': '被删除时',
	'on_push': '被推动时',
	'on_split': '被拆字能力拆分时',
	'on_player_move': '玩家每次移动后',
	'on_tick': '每 tick 触发',
	'on_init': '地图初始化时触发（比start更早）',
	'on_open_esc': '玩家尝试打开 Esc（会挡下这次打开，由脚本决定何时 open_esc）',
	'on_close_esc': '玩家关闭 Esc 时',
	'on_switch_lang': '玩家切换简体辅助功能时（Esc 里切换会等关闭后执行）',
	'on_kill': '物件被删除前（脚本跑完才真正删除）',
}
## 全部操作码：command_args_num 的运行期指令 + 8 个编译期控制关键字。
## jmp / if_jmp / call_jmp 是内部跳转指令，不对普通用户开放补全（内核仍支持手写）。
const OPS: Array[String] = [
	'if_then', 'else', 'end', 'while', 'for', 'for_in', 'func', 'break', 'continue',
	'move', 'rand_move', 'jump', 'jump_to', 'jump_random',
	'pull', 'unpull', 'wait', 'request_time_slice', 'wait_player', 'var', 'gvar', 'tp', 'tp_anchor',
	'type', 'clear_type', 'print', 'return', 'call', 'lambda_call', 'ret',
	'if_wait', 'execute', 'schedule', 'arrange_add', 'arrange_set', 'arrange_remove',
	'arrange_clear', 'arrange_animation', 'method_call', 'set_data', 'get_data', 'get_face',
	'insert', 'remove', 'get', 'set', 'cut', 'unpack', 'pack', 'fusion', 'squeeze',
	'set_del', 'set_push', 'set_split', 'set_split_rule', 'remove_split_rule',
	'clear_split_rule', 'set_split_rules', 'set_pack_rule', 'set_pack_rules',
	'remove_pack_rule', 'clear_pack_rules', 'set_visible', 'set_color', 'set_opacity',
	'set_collider', 'fade', 'int', 'float', 'str', 'len', 'running', 'join', 'in',
	'is_int', 'is_float', 'is_string', 'is_array', 'is_map', 'has_tag', 'add_tag',
	'remove_tag', 'get_tags', 'fade_out', 'dissolve', 'shake', 'del_item', 'all_item',
	'get_pos', 'get_color', 'get_opacity', 'gradient', 'randi', 'randf', 'new_item', 'copy_item',
	'tween', 'stop_tween', 'goto', 'add_move_event', 'pop_move_event', 'clear_move_event',
	'start_move', 'loop_move', 'stop_move', 'get_item', 'play_animation', 'play_se',
	'play_bgm', 'play_user_se', 'play_user_bgm', 'play_user_animation', 'switch_map',
	'camera_move', 'camera_zoom', 'camera_follow', 'save', 'load', 'has_save', 'clear_save',
	'set_setting', 'get_setting', 'get_setting_index', 'get_setting_list',
	'open_esc', 'close_esc', 'close_game',
	'fade_in_bgm', 'fade_out_bgm', 'stop_bgm', 'boom', 'set_level_id', 'int3',
	'get_tick', 'death', 'event_end_hint', 'loop_light', 'de_loop_light', 'pause',
	'off_load', 'on_load',
	'single_process', 'stop_single_process', 'get_item_char', 'get_char', 'instance_valid',
	'mask', 'iteration_list', 'get_text', 'set_text',
	'set_shader', 'get_shader', 'set_shader_par', 'get_shader_par', 'add_shader_texture'
]
## 中文别名（内核 command_name_cn 原表）：中文 → 英文操作码。
const CN_OPS: Dictionary = {
	'如果': 'if_then', '否则': 'else', '结束': 'end', '条件循环': 'while',
	'为计数循环': 'for', '遍历': 'for_in', '定义函数': 'func', '跳出': 'break', '重来': 'continue',
	'条件等待': 'if_wait',
	'等待': 'wait', '申请时间片': 'request_time_slice', '玩家等待': 'wait_player', '返回': 'return', '函数返回': 'ret',
	'变量': 'var', '全局变量': 'gvar', '设置属性': 'set_data', '读取属性': 'get_data',
	'转整数': 'int', '转浮点': 'float', '转字符串': 'str', '取长度': 'len',
	'拼接': 'join', '包含': 'in', '插入': 'insert', '移除元素': 'remove',
	'取值': 'get', '改值': 'set', '是否整数': 'is_int', '是否浮点数': 'is_float',
	'是否字符串': 'is_string', '是否数组': 'is_array', '是否字典': 'is_map',
	'取随机整数': 'randi', '取随机浮点数': 'randf',
	'移动': 'move', '随机移动': 'rand_move', '跳跃': 'jump', '跳到': 'jump_to',
	'随机跳跃': 'jump_random', '传送器': 'tp', '锚点传送': 'tp_anchor', '拉拽': 'pull', '解除拉拽': 'unpull',
	'移动到': 'goto', '添加移动事件': 'add_move_event', '弹出移动事件': 'pop_move_event',
	'清空移动事件': 'clear_move_event', '启动移动序列': 'start_move',
	'循环移动序列': 'loop_move', '停止移动序列': 'stop_move',
	'设置斩除属性': 'set_del', '设置推动属性': 'set_push', '设置拆分属性': 'set_split',
	'设置可见属性': 'set_visible', '设置颜色属性': 'set_color', '设置不透明度': 'set_opacity',
	'设置碰撞属性': 'set_collider', '淡入淡出': 'fade', '颜色渐变': 'gradient',
	'铃铛震颤': 'shake', '爆炸': 'boom',
	'创建物件': 'new_item', '复制物件': 'copy_item', '删除物件': 'del_item', '斩除器': 'cut',
	'淡出删除': 'fade_out', '溶解删除': 'dissolve', '拆字器': 'unpack',
	'合字器': 'pack', '融合器': 'fusion', '挤压器': 'squeeze',
	'获得所有物件': 'all_item', '获取坐标物件': 'get_item', '获取位置属性': 'get_pos',
	'获取颜色属性': 'get_color', '获取不透明度': 'get_opacity', '获取朝向属性': 'get_face',
	'在运行吗': 'running',
	'添加拆字规则': 'set_split_rule', '移除拆字规则': 'remove_split_rule',
	'清空拆字规则': 'clear_split_rule', '重置拆字规则': 'set_split_rules',
	'添加合字规则': 'set_pack_rule', '重置合字规则': 'set_pack_rules',
	'移除合字规则': 'remove_pack_rule', '清空合字规则': 'clear_pack_rules',
	'添加标签': 'add_tag', '移除标签': 'remove_tag', '获取标签': 'get_tags',
	'有标签吗': 'has_tag',
	'添加成句': 'arrange_add', '设置成句': 'arrange_set', '移除成句': 'arrange_remove',
	'清空成句': 'arrange_clear', '成句动画': 'arrange_animation',
	'打字机': 'type', '清除打字机': 'clear_type', '打印': 'print',
	'调用': 'call', '执行': 'execute', '预约执行': 'schedule',
	'方法调用': 'method_call', '补间': 'tween', '停止补间': 'stop_tween',
	'播放动画': 'play_animation', '播放音效': 'play_se', '播放音乐': 'play_bgm',
	'播放外置音效': 'play_user_se', '播放外置音乐': 'play_user_bgm',
	'播放外置动画': 'play_user_animation', '音乐淡入': 'fade_in_bgm',
	'音乐淡出': 'fade_out_bgm', '停止音乐': 'stop_bgm',
	'保存': 'save', '读档': 'load', '检查存档': 'has_save', '清除存档': 'clear_save',
	'设置状态': 'set_setting', '读取状态': 'get_setting',
	'获取状态索引': 'get_setting_index', '获取状态列表': 'get_setting_list',
	'打开沉思': 'open_esc', '关闭沉思': 'close_esc', '关闭游戏': 'close_game', '切换地图': 'switch_map',
	'设置关卡id': 'set_level_id', '移动摄像机': 'camera_move', '缩放摄像机': 'camera_zoom',
	'摄像机跟随': 'camera_follow', '获取刻数': 'get_tick', '断点': 'int3',
	'玩家死亡': 'death', '叮': 'event_end_hint', '循环灯': 'loop_light', '取消循环灯': 'de_loop_light',
	'暂停': 'pause',
	'禁止读档': 'off_load', '允许读档': 'on_load',
	'陷入单进程': 'single_process', '停止单进程': 'stop_single_process',
	'获取物件坐标字面': 'get_item_char', '获取地图坐标字面': 'get_char', '检查对象': 'instance_valid',
	'遮罩': 'mask', '迭代列表': 'iteration_list', '读取字面': 'get_text', '设置字面': 'set_text',
	'设置着色器': 'set_shader','获取着色器': 'get_shader',
	'设置着色器参数': 'set_shader_par','获取着色器参数': 'get_shader_par',
	'添加着色器贴图': 'add_shader_texture',
}
const PAIRS: Dictionary = {'{': '}', '[': ']', '(': ')', '"': '"', "'": "'"}
const CLOSERS: Dictionary = {'}': '{', ']': '[', ')': '('}
## Ctrl 全角输入：字母只接受真正的大写字符（Shift / Caps Lock），保留普通 Ctrl+A/C/V/Z。
const CTRL_FULLWIDTH_PUNCT: Dictionary = {
	'_': '＿', '[': '「', ']': '」', '{': '『', '}': '』',
	',': '，', '.': '。', '>': '…',
}
## 代码正文的字体：项目自带的思源黑体（Noto Sans SC）。
const CODE_FONT_PATH := 'res://resources/fonts/Noto-Sans-SC-Bold-2.ttf'
## 断点检查：把一行指令解析成「它造成的结果」（当前实现打字机预览）。
const TypewriterPreviewScript = preload('res://editor/typewriter_preview.gd')

# ---------- 指令参数签名（鼠标悬停注解用） ----------
## 操作码 → 参数类型数组（0 基，按内核 command_args_num 顺序，区间参数取最大形态）。
## 类型词汇（用户指定）：vars 变量名 / item 物件引用 / object 任意 Godot 对象 / int / float /
## string / array / dict / vec2_array 二维向量[x,y] / color_string 颜色 / bool。
## 另有一个 any：内核里语义确实是「任意值 / 表达式 / 联合类型」的参数，无法归入上面单一类型时记 any。
## 数据逐条核对内核 command_interpreter.gd 各 command_* 实现（区间参数取最大值），勿凭名字猜。
## 控制关键字（if_then/while/for/func…）由 item.gd compile() 编译期处理，参数是表达式/变量。
const OP_SIGNATURES: Dictionary = {
	# 控制关键字（编译期）
	'if_then': ['表达式(any)'], 'while': ['表达式(any)'], 'for': ['vars', '表达式(any)', '递增量(any)'],
	'for_in': ['vars', '遍历对象(any)', '~i(vars)'], 'iteration_list': ['vars', '迭代对象(any)'],
	'func': ['函数名(string)', 'vars'], 'else': [], 'end': [], 'break': [], 'continue': [],
	# 移动 / 传送
	'move': ['目标(item)', '方向(string)'], 'rand_move': ['目标(item)'], 'jump': ['目标(item)', '偏移量(vec2_array)'],
	'jump_to': ['目标(item)', '坐标(vec2_array)'], 'jump_random': ['目标(item)'], 'tp': ['目标(item)', '坐标(vec2_array)'],
	'tp_anchor': ['物件数组(vars)', '坐标(vec2_array)'],
	'pull': ['目标(item)', '方向(string)'], 'unpull': ['目标(item)'],
	# 流程 / 变量
	'wait': ['延迟刻(int)'], 'wait_player': ['延迟刻(int)'], 'var': ['vars', '值(any)'], 'gvar': ['vars', '值(any)'],
	'print': ['值(any)'], 'return': ['~返回值(any)'], 'ret': ['~返回值(any)'], 'if_wait': ['表达式(any)'],
	'call': ['目标(item)', '~参数组(array)'], 'execute': ['目标(item)'], 'schedule': ['目标(item)', '延迟刻(int)'],
	# 打字机 / 文本
	'type': ['参数(dict)'], 'clear_type': ['~标签名(string)'],
	# 成句
	'arrange_add': ['成句表(dict)'], 'arrange_set': ['成句表(dict)'], 'arrange_remove': ['字面(string)'],
	'arrange_clear': [], 'arrange_animation': ['字面(string)', '坐标(vec2_array)', '是否垂直(bool)', '级别(int)'],
	# 对象反射
	'method_call': ['目标(object)', '属性路径(string)', '参数组(array)'], 'set_data': ['值(any)', '目标(object)', '属性路径(string)'],
	'get_data': ['vars', '目标(object)', '属性路径(string)'], 'get_face': ['vars', '目标(item)'],
	# 容器读写（i 为 int 索引或 string 键，记 any）
	'insert': ['vars', '索引(any)', '值(any)'], 'remove': ['vars', '索引(any)'],
	'get': ['vars', '索引(any)', 'vars'], 'set': ['vars', '索引(any)', '值(any)'],
	# 拆 / 合 / 融合 / 挤压
	'cut': ['目标(item)'], 'unpack': ['目标(item)', '拆字键值对(string)'], 'pack': ['目标(item)', '组字键值对(string)'],
	'fusion': ['目标(item)', '融合键值对(string)'], 'squeeze': ['目标(item)', '方向(string)'],
	# 属性开关
	'set_del': ['目标(item)', '可删(bool)'], 'set_push': ['目标(item)', '可推(bool)'], 'set_split': ['目标(item)', '可拆(bool)'],
	'set_visible': ['目标(item)', '显示(bool)'], 'set_collider': ['目标(item)', '有碰撞(bool)'],
	'set_color': ['目标(item)', '颜色(color_string)'], 'set_opacity': ['目标(item)', '不透明度(float)'],
	'fade': ['目标(item)', '不透明度(float)', '刻数(int)'],
	# 拆字 / 合字规则表（整表字符串）
	'set_split_rule': ['string'], 'remove_split_rule': ['string'], 'clear_split_rule': [],
	'set_split_rules': ['string'], 'set_pack_rule': ['string'], 'set_pack_rules': ['string'],
	'remove_pack_rule': ['string'], 'clear_pack_rules': [],
	# 类型转换 / 判断
	'int': ['vars', 'any'], 'float': ['vars', 'any'], 'str': ['vars', 'any'], 'len': ['vars', 'any'],
	'running': ['vars', 'item'], 'join': ['vars', 'any', 'any'], 'in': ['vars', 'any', 'any'],
	'is_int': ['vars', 'any'], 'is_float': ['vars', 'any'], 'is_string': ['vars', 'any'],
	'is_array': ['vars', 'any'], 'is_map': ['vars', 'any'],
	# 标签
	'add_tag': ['目标(item)', '标签(string)'], 'remove_tag': ['目标(item)', '标签(string)'],
	'get_tags': ['vars', '目标(item)'], 'has_tag': ['vars', '目标(item)', '标签(string)'],
	# 删除 / 淡出 / 特效
	'fade_out': ['目标(item)', '刻数(int)'], 'dissolve': ['目标(item)', '~刻数(int)'], 'shake': ['目标(item)', '帧数(int)', '距离(float)'],
	'del_item': ['目标(item)'], 'all_item': ['vars', '~标签(string)'],
	# 读取属性
	'get_pos': ['vars', '目标(item)'], 'get_color': ['vars', '目标(item)'], 'get_opacity': ['vars', '目标(item)'],
	'gradient': ['目标(item)', '颜色(color_string)', '刻数(int)'],
	'randi': ['vars', '最小值(int)', '最大值(int)'], 'randf': ['vars', '最小值(float)', '最大值(float)'],
	# 创建 / 补间 / 物件
	'new_item': ['物件属性(dict)', '~是否淡入(bool)', '~淡入刻数(int)', '~引用(vars)'],
	'copy_item': ['复制对象(item)', '物件属性(dict)', '~是否淡入(bool)', '~淡入刻数(int)', '~引用(vars)'],
	'lambda_call': ['代码字符串(string)', '参数列表(array)'],
	'tween': ['队列(array)', '~等待动画完成(bool)', '~引用(vars)'],
	'stop_tween': ['tween引用(vars)'], 'get_item': ['vars', '坐标(vec2_array)'], 'boom': ['坐标(vec2_array)'],
	# 寻路 / 移动序列
	'goto': ['目标(item)', '坐标(vec2_array)', '~等待(bool)', '~完成后执行(item)'], 'add_move_event': ['目标(item)', '事件参数(dict)'],
	'pop_move_event': ['目标(item)', '~索引(int)'], 'clear_move_event': ['目标(item)'], 'start_move': ['目标(item)'],
	'loop_move': ['目标(item)', '开启循环(bool)'], 'stop_move': ['目标(item)'],
	# 动画 / 音频
	'play_animation': ['目标(item)', '动画ID(string)'], 'play_se': ['音频ID(string)', '~音量增倍(float)'],
	'play_bgm': ['音乐ID(string)', '~音量增倍(float)'], 'play_user_se': ['音频路径(string)', '~音量增倍(float)'],
	'play_user_bgm': ['音乐路径(string)', '~音量增倍(float)'],
	'play_user_animation': ['动画配置(dict)', '~引用(vars)'],
	'fade_in_bgm': ['刻数(int)', '~音量增倍(float)'], 'fade_out_bgm': ['刻数(int)'], 'stop_bgm': [],
	# 地图 / 相机
	'switch_map': ['地图名称(string)', '~过场ID(string)', '~刻数(int)'], 'camera_move': ['坐标(vec2_array)', '~刻数(int)'],
	'camera_zoom': ['缩放倍率(float)', '~刻数(int)'], 'camera_follow': ['X轴跟随玩家(bool)', 'Y轴跟随玩家(bool)'],
	# 存档 / 系统 / 杂项
	'save': [], 'load': [], 'has_save': ['vars'], 'clear_save': ['~地图名称(string)'],
	'set_setting': ['状态名(string)', '值(string或索引)'], 'get_setting': ['vars', '状态名(string)'],
	'get_setting_index': ['vars', '状态名或序号(any)'], 'get_setting_list': ['vars'],
	'open_esc': [], 'close_esc': [], 'close_game': [],
	'set_level_id': ['关卡ID(string)'], 'int3': [],
	'get_tick': ['vars'], 'death': ['死亡提示(string)', '~打字速度(float)'], 'event_end_hint': ['目标(item)'],
	'loop_light': ['目标(item)'], 'de_loop_light': ['目标(item)'], 'pause': ['目标(item)', '是否暂停目标(bool)'],
	'request_time_slice': ['时间片毫秒数(int，0～100)'],
	'off_load': [], 'on_load': [],
	# 内部跳转（内核支持手写，不在补全列表，但悬停仍注解）
	'jmp': ['跳转地址(int)'], 'if_jmp': ['表达式(any)', '跳转地址(int)'], 'call_jmp': ['跳转地址(any)', '参数组(dict)'],
	# 单进程执行
	'single_process': ['单进程执行目标(item)'], 'stop_single_process': [],
	# 获取字面
	'get_item_char': ['vars', '目标(item)', '坐标(vec2_array)'], 'get_char': ['vars', '坐标(vec2_array)'],
	# 检查对象是否有效
	'instance_valid': ['vars', '目标(object)'],
	'mask': ['刻数(int)', '颜色(string)'], 'get_text': ['vars', '目标(item)'], 'set_text': ['目标(item)', '字面(string)'],
	# 着色器（外置资源/外置资源/shaders/ 下，id 为相对路径去 .gdshader）
	'set_shader': ['目标(item)', '着色器路径(string)'], 'get_shader': ['vars', '目标(item)'],
	'set_shader_par': ['目标(item)', 'uniform名(string)', '值(any)'], 'get_shader_par': ['vars', '目标(item)', 'uniform名(string)'],
	'add_shader_texture': ['目标(item)', 'uniform名(string)', '贴图或动画(string)', '~帧率(float)'],
}

# ---------- 参数补全模板 ----------
## 操作码 → {参数索引(0 基) → 候选数组}；候选格式与行首补全都用 {key, insert, display}。
## 索引按内核 command_args_num 的参数顺序（第一个参数 = 0）。
## 方向必须带引号：内核 get_args() 对参数做表达式求值，裸 left 会被当变量求成 0 而报错。
## bool 参数清单逐条核对内核实现（bool() 转换 / is bool 校验 / 直赋 bool 属性），未核实的指令不列入。
## 多行模板一律顶格写（不带缩进）：插入时 _apply_completion 按当前行缩进给非首行补一个 tab，
## 这样字典内容始终比操作码多缩进一级，顶格/段内都对齐。
## type 字典字段来源（内核逐条核对，勿凭猜）：
##  - 会话级＝typewriter.gd raw_tokens_reset() 434-470：text/texts、tags、need_accept、
##    can_skip、is_dialog_end、has_animation、has_se、sounds_type、label_settings、
##    pos、offset、speed/type_speed、start_delay；wait 由 command_interpreter.gd:1017 读。
##  - 物件级＝typewriter.gd item_param_keys 45-52 + _spawn_item 291-321（全 17 项）：
##    text_color、backrect_opacity、opacity、can_push/can_delete/can_split、
##    allow_*_ability、command_list、fusion_table、layer、tilt_effect、animation、
##    level、show_direction_marker、footsteps。
##  - fixed＝内核预留、当前被忽略（typewriter.gd:448 注释），保留只为兼容旧写法。
##  - 别名不重复列入：texts↔text、type_speed↔speed、color↔text_color。
##  - 合法音色（sounds_type）：none/诗人/公主/轻柔/蛇妖/魔龙/左巨人/右巨人。
##  - text 内的行内标记：| 停顿、& 换行（见用户项目备忘），不放进模板字段。
## 成句规则字典（arrange_add/arrange_set 共用）来源：base_map.gd add_arrange 314-349（text 必填）。
## create_item 字典来源：command_interpreter.gd 2017-2043 + item.gd init_item_data（name 必填）。
## tween 队列元素字典来源：command_interpreter.gd 2057-2069 + 2108-2263（type 必填）。
## add_move_event 事件字典来源：command_interpreter.gd 2335-2346 + item.gd 1614-1621/1673-1716。
const TYPE_TPL_BRIEF := '{\n"text": "你好，世界！",\n"pos": [1, 5],\n"tags": ["label_1"],\n"layer": "mid"\n}'
const TYPE_TPL_FULL := '{\n"text": "",\n"pos": [0, 0],\n"offset": [0, 0],\n"tags": [],\n"layer": "mid",\n"level": 0,\n"speed": 2,\n"start_delay": 0,\n"need_accept": true,\n"can_skip": true,\n"is_dialog_end": false,\n"has_animation": true,\n"has_se": true,\n"sounds_type": "none",\n"wait": true,\n"fixed": false,\n"text_color": "#ffffff",\n"backrect_opacity": 1.0,\n"opacity": 1.0,\n"tilt_effect": false,\n"animation": false,\n"show_direction_marker": false,\n"footsteps": false,\n"can_push": false,\n"can_delete": false,\n"can_split": false,\n"allow_push_ability": false,\n"allow_delete_ability": false,\n"allow_split_ability": false,\n"command_list": "",\n"fusion_table": "",\n"label_settings": {}\n}'
## 成句规则：text 必填；level 演出等级 -5~5；storedata 为 [全局变量名,...]；call 为目标物件名字符串。
const ARRANGE_TPL := '{\n"text": "",\n"call": "",\n"level": 0,\n"blacklist": "",\n"storedata": [],\n"animation": true\n}'
## create_item：name 必填；layer 用 back/mid/front；level 是物件层级（非演出等级）。
const CREATE_ITEM_TPL := '{\n"name": "新物件",\n"text": "",\n"pos": [0, 0],\n"text_color": "#FFFFFFFF",\n"backrect_opacity": 1.0,\n"opacity": 1.0,\n"can_push": false,\n"can_delete": false,\n"can_split": false,\n"allow_push_ability": false,\n"allow_delete_ability": false,\n"allow_split_ability": false,\n"command_list": "",\n"fusion_table": "",\n"layer": "mid",\n"tags": [],\n"tilt_effect": false,\n"animation": false,\n"level": 0,\n"show_direction_marker": false,\n"footsteps": false\n}'
## play_user_animation 配置字典：path 必填，其余可省略（省略走内核缺省）。
## 第二参写变量名，把生成的 Sprite2D 节点存进变量供 tween 等控制指令使用。
const USER_ANIM_TPL := '{\n"path": "",\n"size": [1.0, 1.0],\n"pos": null,\n"rotation_deg": 0.0,\n"fps": 8.0,\n"loop": false\n}'
## tween 是数组套字典；property / callback / interval / shader 各有必填字段。
## property / interval / shader 的 time 是时长秒数（int/float），delay 同样是秒。
## ease=in_out/in/out/out_in；mode=linear/sine/quint/quart/quad/expo/elastic/cubic/circ/bounce/back/spring。
const TWEEN_TPLS: Array = [
	{'key': 'property', 'display': '补间 · property 属性动画',
	 'insert': '[{\n"type": "property",\n"target": "&self",\n"par": "opacity",\n"val": 1.0,\n"time": 1.0,\n"ease": "in_out",\n"mode": "linear",\n"delay": 0.0,\n"parallel": false\n}]'},
	{'key': 'callback', 'display': '补间 · callback 匿名脚本',
	 'insert': '[{\n"type": "callback",\n"code": "print args",\n"args": [],\n"delay": 0.0,\n"parallel": false\n}]'},
	{'key': 'interval', 'display': '补间 · interval 计时等待',
	 'insert': '[{\n"type": "interval",\n"time": 1.0,\n"delay": 0.0,\n"parallel": false\n}]'},
	{'key': 'shader', 'display': '补间 · shader 着色器参数',
	 'insert': '[{\n"type": "shader",\n"target": "&self",\n"par": "t",\n"from": 0.0,\n"val": 1.0,\n"time": 1.0,\n"ease": "in_out",\n"mode": "linear",\n"delay": 0.0,\n"parallel": false\n}]'},
]
## add_move_event 事件字典：command 必填；args 依 command 变化。
const MOVE_EVENT_TPLS: Array = [
	{'key': 'move', 'display': '移动事件 · move 走一格',
	 'insert': '{"command": "move", "args": ["up"]}'},
	{'key': 'goto', 'display': '移动事件 · goto 寻路到点',
	 'insert': '{"command": "goto", "args": [[0, 0]]}'},
	{'key': 'wait', 'display': '移动事件 · wait 停 N 刻',
	 'insert': '{"command": "wait", "args": [20]}'},
	{'key': 'rand_move', 'display': '移动事件 · rand_move 随机走',
	 'insert': '{"command": "rand_move", "args": []}'},
	{'key': 'call', 'display': '移动事件 · call 触发 on_call',
	 'insert': '{"command": "call", "args": ["&物件名"]}'},
]
const BOOL_CANDIDATES: Array = [
	{'key': 'false', 'insert': 'false', 'display': 'false'},
	{'key': 'true', 'insert': 'true', 'display': 'true'},
]
## 官方状态名（内核 GameData.OFFICIAL_SETTINGS 同名同序；自定义状态由地图包
## 元数据 new_settings 声明，编辑器读不到，手写即可）
const SETTING_NAME_CANDIDATES: Array = [
	{'key': '"設定音效音量"', 'insert': '"設定音效音量"', 'display': '"設定音效音量" · 官方 · 無/微/小/中/大/巨'},
	{'key': '"設定音樂音量"', 'insert': '"設定音樂音量"', 'display': '"設定音樂音量" · 官方 · 無/微/小/中/大/巨'},
	{'key': '"設定畫面亮度"', 'insert': '"設定畫面亮度"', 'display': '"設定畫面亮度" · 官方 · 暗/中/亮'},
	{'key': '"簡體輔助功能"', 'insert': '"簡體輔助功能"', 'display': '"簡體輔助功能" · 官方 · 關/開'},
]
const ARG_COMPLETIONS: Dictionary = {
	'type': {0: [
		{'key': 'brief', 'insert': TYPE_TPL_BRIEF, 'display': '打字机模板 · 简短（示例文本）'},
		{'key': 'full', 'insert': TYPE_TPL_FULL, 'display': '打字机模板 · 完整（全部字段）'},
	]},
	'move': {1: [
		{'key': '"up"', 'insert': '"up"', 'display': '"up" · 上'},
		{'key': '"down"', 'insert': '"down"', 'display': '"down" · 下'},
		{'key': '"left"', 'insert': '"left"', 'display': '"left" · 左'},
		{'key': '"right"', 'insert': '"right"', 'display': '"right" · 右'},
	]},
	# 字典参数指令
	'arrange_add': {0: [{'key': 'rule', 'insert': ARRANGE_TPL, 'display': '成句规则字典'}]},
	'arrange_set': {0: [{'key': 'rule', 'insert': ARRANGE_TPL, 'display': '成句规则字典'}]},
	'create_item': {0: [{'key': 'item', 'insert': CREATE_ITEM_TPL, 'display': '物件定义字典'}],
					1: BOOL_CANDIDATES},  # fade_in 是 bool
	'tween': {0: TWEEN_TPLS,
			  1: BOOL_CANDIDATES},        # wait 是 bool
	'add_move_event': {1: MOVE_EVENT_TPLS},
	# 有显式 bool 校验 / bool() 转换
	'arrange_animation': {2: BOOL_CANDIDATES},   # down
	'goto': {2: BOOL_CANDIDATES},                # wait
	'loop_move': {1: BOOL_CANDIDATES},           # on
	'camera_follow': {0: BOOL_CANDIDATES, 1: BOOL_CANDIDATES}, # x_on, y_on（内核也接受数字）
	'pause': {1: BOOL_CANDIDATES},               # onoff
	'play_user_animation': {0: [{'key': 'cfg', 'insert': USER_ANIM_TPL, 'display': '外置动画配置字典'}]},
	# switch_map 第二参数是过场动画 ID（第一参数才是地图名称）。
	'switch_map': {1: [
		{'key': '"none"', 'insert': '"none"', 'display': '"none" · 直接切换，无过场'},
		{'key': '"fade"', 'insert': '"fade"', 'display': '"fade" · 黑幕淡入淡出'},
		{'key': '"whirl"', 'insert': '"whirl"', 'display': '"whirl" · 漩涡转场'},
	]},
	# 布尔真值判断（if 参数）
	# 无显式校验，但直赋已知 bool 属性
	'set_visible': {1: BOOL_CANDIDATES},         # bol
	'set_collider': {1: BOOL_CANDIDATES},        # bol
	'set_del': {1: BOOL_CANDIDATES},             # bol
	'set_push': {1: BOOL_CANDIDATES},            # bol
	'set_split': {1: BOOL_CANDIDATES},           # bol
	# 状态设置：第一参数是状态名（官方四项；自定义名由地图元数据声明）
	'set_setting': {0: SETTING_NAME_CANDIDATES},
	'get_setting': {1: SETTING_NAME_CANDIDATES},
	'get_setting_index': {1: SETTING_NAME_CANDIDATES},
}

# ---------- 字典键补全 ----------
## 已知字典参数 → 键候选来源；键名从下面的模板 insert 现场解析（单一数据源，避免与模板漂移）。
## 值：参数索引 → 模板字符串数组 / 'TWEEN'(数组套字典取并集) / 'MOVE_EVENT'(事件字典)。
## 只有光标处于这些「字典参数的直接字面量」内才补键；嵌套字典（如 label_settings:{}）不补。
const DICT_KEY_SOURCES: Dictionary = {
	'type': {0: [TYPE_TPL_FULL]},
	'arrange_add': {0: [ARRANGE_TPL]},
	'arrange_set': {0: [ARRANGE_TPL]},
	'create_item': {0: [CREATE_ITEM_TPL]},
	'tween': {0: 'TWEEN'},
	'add_move_event': {1: 'MOVE_EVENT'},
	'play_user_animation': {0: [USER_ANIM_TPL]},
}

# ---------- 内部代码表面 ----------
class Surface extends CodeEdit:
	## 用 _input 在 gui 阶段前拦截：消费掉的按键不会进入 CodeEdit 默认处理，
	## 未消费的放行（文本输入、选择、滚动等默认行为完全保留）。
	var editor

	func _input(event: InputEvent) -> void:
		if editor == null:
			return
		if has_focus():
			if editor._handle_key(event):
				get_viewport().set_input_as_handled()
		elif editor._completion_visible():
			# 无焦点时只放行弹窗导航键，避免误编辑文本。
			if event is InputEventKey and event.keycode in [KEY_UP, KEY_DOWN, KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_ESCAPE]:
				if editor._handle_key(event):
					get_viewport().set_input_as_handled()

## 全屏编辑覆盖层用同一视口内的 Control，而不是独立 Window：
## 1. Esc 完全由自带 _input 处理，不会像 AcceptDialog 那样被 C++ 内建 ui_cancel 抢走；
## 2. 按住 F1 只需压暗覆盖层就能透出主窗口里的舞台结果（打字机虚影等），
##    不依赖子窗口透明支持，也没有 Window 信号 / 焦点那类坑。
class FullscreenOverlay extends Control:
	const BACKDROP_NORMAL := Color(0, 0, 0, 0.62)
	const BACKDROP_PEEK := Color(0, 0, 0, 0.10)

	var code_ref
	var panel: PanelContainer
	var _backdrop: ColorRect
	var _peek := false

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		theme = EditorTheme.create_theme()
		_backdrop = ColorRect.new()
		_backdrop.color = BACKDROP_NORMAL
		_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_backdrop)
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ['left', 'top', 'right', 'bottom']:
			margin.add_theme_constant_override('margin_' + side, 70 if side.begins_with('l') or side.begins_with('r') else 56)
		add_child(margin)
		panel = PanelContainer.new()
		panel.add_theme_stylebox_override('panel',
				EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER, 1, 8, 10))
		margin.add_child(panel)

	func _input(event: InputEvent) -> void:
		if not visible or not (event is InputEventKey) or event.echo:
			return
		var k := event as InputEventKey
		# 按住 F1 半透明预览舞台结果，松手恢复（F8 与 Godot 快捷操作冲突）。
		if k.keycode == KEY_F1:
			set_peek(k.pressed)
			get_viewport().set_input_as_handled()
			return
		if not k.pressed or k.keycode != KEY_ESCAPE:
			return
		close_or_completion()
		get_viewport().set_input_as_handled()

	func set_peek(on: bool) -> void:
		if _peek == on:
			return
		_peek = on
		_backdrop.color = BACKDROP_PEEK if on else BACKDROP_NORMAL
		panel.modulate.a = 0.20 if on else 1.0

	## Esc 与「关闭」共用的关窗逻辑：补全弹窗开着就只关补全，否则收起覆盖层。
	func close_or_completion() -> void:
		if code_ref != null and code_ref._completion_visible():
			code_ref._close_completion()
		else:
			close_overlay()

	func close_overlay() -> void:
		set_peek(false)
		visible = false
		# 隐藏后主动释放焦点，避免隐藏的编辑器继续吞按键。
		if code_ref != null and code_ref._surface != null:
			code_ref._surface.release_focus()

# ---------- 状态 ----------
var _surface: Surface
var _status: Label
var _popup: PopupPanel
var _list: ItemList
# 补全弹窗对应的光标位置。真实输入刷新弹窗时同步更新；
# 方向键 / 鼠标点击把光标移离锚点时立即收起，不再残留在旧字典键上。
var _completion_caret_line := -1
var _completion_caret_col := -1
var _mode := 'full'
var _items: Array = []
var _current_item_id := -1
var _all_candidates: Array = []
var _candidates: Array = []
var _dict_keys_cache: Dictionary = {}  # 指令名#tween类型 → 键候选数组（从模板解析后缓存）
var _dict_open_line := -1             # 光标所在宿主字典的开括号行（算键缩进用）
var _dict_open_col := -1              # 开括号列（读取当前字典的 type 用）
var _completion_is_dict_key := false  # 本次补全是否为字典键补全
var _token := ''
var _error_lines: Array = []
var _internal := false
## 应用补全后置位：保持弹窗关闭（含插入引起的光标信号），直到用户下一次真实输入。
var _suppress_completion := false
var _fullscreen_dialog: FullscreenOverlay
var _fullscreen_layer: CanvasLayer
var _fullscreen_code
var _hover_label: RichTextLabel
var _hover_layer: CanvasLayer
var _hover_panel: PanelContainer
var _hover_op := ''      # 当前浮窗显示的指令（用于避免重复重建文本）
var _hover_line := -1    # 当前浮窗对应的行号
var _hint_refresh_queued := false  # 已排了一帧延迟的光标注解刷新（避免重复排队）
## 断点检查：_break_line = -1 表示未设断点；每个编辑器只维护一个检查断点。
var _break_gutter := -1
var _break_line := -1
var _break_icon: Texture2D
var _result_label: RichTextLabel
var _stage_ref: Node = null
## 同源编辑器对端（内嵌窗 ↔ 全屏窗）：两边共用同一份源码，断点需要双向同步。
var _break_peer = null

func _build() -> void:
	_mode = str(spec.get('mode', 'full'))
	_items = spec.get('items', [])
	_current_item_id = int(spec.get('current_item_id', -1))
	_surface = Surface.new()
	_surface.editor = self
	_surface.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_surface.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_surface.custom_minimum_size = Vector2(0, float(spec.get('min_height', 180)))
	_surface.placeholder_text = str(spec.get('placeholder_text', ''))
	_surface.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	_surface.gutters_draw_line_numbers = true
	_surface.highlight_current_line = true
	_surface.draw_tabs = true
	# Godot 4.7 的缩进属性：indent_automatic = 回车自动缩进开关，prefixes = 行尾增缩进字符。
	_surface.indent_automatic = true
	_surface.indent_automatic_prefixes = PackedStringArray([':', '{', '[', '('])
	_surface.indent_use_spaces = false
	_surface.indent_size = 4
	_surface.auto_brace_completion_highlight_matching = true
	# 代码正文用项目自带的思源黑体（Noto Sans SC），不用 zpix 像素字体：
	# 像素字的字符 advance 与字形宽度对不上，光标会钻进「"」这类窄字符内部。
	_surface.add_theme_font_override('font', load(CODE_FONT_PATH))
	_surface.add_theme_font_size_override('font_size', 15)
	_surface.add_theme_color_override('font_color', EditorTheme.C_TEXT)
	# caret 用引擎原生绘制（颜色 C_TEAL）：TextEdit 按字体度量自己定位，
	# 行高、滚动、中文/等宽混排都不会漂移。
	_surface.add_theme_color_override('caret_color', EditorTheme.C_TEAL)
	if 'caret_multiple' in _surface:
		_surface.caret_multiple = false
	_surface.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_BORDER_SOFT, 1, 4, 6))
	_surface.add_theme_stylebox_override('focus', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_TEAL, 1, 4, 6))
	add_child(_surface)
	_setup_breakpoint_gutter()
	_status = CompBase.mk_label('', CompBase.ui_font(), 10, EditorTheme.C_DANGER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	add_child(_status)
	_build_breakpoint_ui()
	_surface.text_changed.connect(_on_text_changed)
	_surface.gui_input.connect(_on_surface_gui_input)
	_surface.mouse_exited.connect(_on_surface_mouse_exited, CONNECT_DEFERRED)
	# 光标移动（方向键 / 点击 / Home / End）**不唤出补全**：补全只由真实输入驱动
	# （text_changed → _update_completion；Ctrl+Space 可手动呼出）。光标移动只刷新显示——
	# 参数注解浮窗跟着光标走，补全开着时让位。
	_surface.caret_changed.connect(_on_caret_changed)
	_surface.focus_exited.connect(func():
		_close_completion()
		_hide_hover_hint()
	)
	if _mode == 'full' and bool(spec.get('show_fullscreen', true)):
		# 右下角浮动「全屏」按钮（Godot multiline 字段同款入口）；内联汇编已有「展开」大编辑器，不重复加。
		var expand := Button.new()
		expand.text = '全屏'
		expand.tooltip_text = '打开全屏编辑窗，更改实时生效'
		expand.focus_mode = Control.FOCUS_NONE
		EditorTheme.style_button(expand, 'ghost')
		expand.add_theme_font_size_override('font_size', 10)
		expand.add_theme_stylebox_override('normal', EditorTheme.sb(Color(0.09, 0.12, 0.15, 0.88), EditorTheme.C_BORDER, 1, 4, 3))
		expand.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		expand.offset_left = -54
		expand.offset_top = -26
		expand.offset_right = -6
		expand.offset_bottom = -4
		expand.pressed.connect(_open_fullscreen)
		_surface.add_child(expand)
	_build_candidates()
	set_source(str(spec.get('source', '')))

## 全屏编辑覆盖层：内嵌同组件新实例，编辑实时写回本组件（参考 Godot multiline 字段的扩展窗）。
func _open_fullscreen() -> void:
	if _fullscreen_dialog == null:
		# 覆盖层挂在高一层 CanvasLayer 上，才能盖住 CanvasLayer 里的编辑器界面；
		# 层号 10 低于注解悬浮层（128），全屏编辑器里的悬停注解仍能正常显示在覆盖层之上。
		_fullscreen_layer = CanvasLayer.new()
		_fullscreen_layer.layer = 10
		get_tree().root.add_child(_fullscreen_layer)
		_fullscreen_dialog = FullscreenOverlay.new()
		_fullscreen_dialog.set_meta('editor_local_text_history', true)
		_fullscreen_layer.add_child(_fullscreen_dialog)
		_fullscreen_dialog.visible = false
		var box := VBoxContainer.new()
		box.add_theme_constant_override('separation', 6)
		_fullscreen_dialog.panel.add_child(box)
		_fullscreen_code = load('res://editor/components/comp_code_editor.gd').new()
		_fullscreen_code.setup({'key': key, 'mode': _mode, 'min_height': 440, 'show_fullscreen': false,
			'items': _items, 'current_item_id': _current_item_id})
		_fullscreen_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fullscreen_code.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(_fullscreen_code)
		box.add_child(CompBase.mk_label('更改实时写回，点「关闭」或按 Esc 结束编辑；按住 F1 可半透明查看舞台结果。',
				CompBase.ui_font(), 10, EditorTheme.C_FAINT))
		var close_btn := Button.new()
		close_btn.text = '关闭'
		close_btn.focus_mode = Control.FOCUS_NONE
		close_btn.custom_minimum_size = Vector2(0, 30)
		close_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		EditorTheme.style_button(close_btn, 'default')
		close_btn.pressed.connect(_fullscreen_dialog.close_overlay)
		box.add_child(close_btn)
		_fullscreen_code.value_changed.connect(_on_fullscreen_changed)
		_fullscreen_dialog.code_ref = _fullscreen_code
	_fullscreen_code.set_source(str(value()))
	# 全屏窗与内嵌窗是同一份源码的两个视图：打开时把当前断点带过去。
	# 必须在 set_source 之后同步，否则全屏实例还是空文本，断点行会被判越界清掉。
	_break_peer = _fullscreen_code
	_fullscreen_code._break_peer = self
	_fullscreen_code._apply_breakpoint(_break_line)
	_fullscreen_dialog.visible = true
	_fullscreen_code.focus_editor()

func _on_fullscreen_changed(_arg_key, text) -> void:
	set_source(str(text))
	value_changed.emit(key, value())

## 外部写入源码（初始化 / 对话框复用），不触发 value_changed。
func set_source(text: String) -> void:
	_internal = true
	_surface.text = text
	_internal = false
	_def_function()
	_validate_brackets()
	_close_completion()
	_refresh_breakpoint_result()

func value() -> Variant:
	return _surface.text

func focus_editor() -> void:
	_surface.grab_focus()

func _on_text_changed() -> void:
	_def_function()
	_validate_brackets()
	_hide_hover_hint()
	if _break_line >= 0:
		_refresh_breakpoint_result()
	if _internal:
		return
	# 注意：text_changed 可能延迟到 _internal 恢复后才发射，解除抑制不能放在这里，
	# 统一由 _handle_key 的真实用户编辑路径解除。
	_update_completion()
	# 输入后统一再刷一次光标注解：补全弹出来了就让它独占（_after_caret_settled 会判），
	# 没弹（比如在参数位置、或没匹配到候选）就把当前行的参数注解补出来。
	_on_caret_changed()
	value_changed.emit(key, value())

# ---------- 按键：补全导航 / 自动闭合 / 智能回车 / 空对退格 ----------
func _handle_key(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var k: InputEventKey = event
	if not k.pressed or k.echo:
		return false
	if k.keycode == KEY_F9:
		_toggle_breakpoint(_surface.get_caret_line())
		return true
	if _popup != null and _popup.visible:
		match k.keycode:
			KEY_ESCAPE:
				_close_completion()
				return true
			KEY_UP:
				_move_selection(-1)
				return true
			KEY_DOWN:
				_move_selection(1)
				return true
			KEY_ENTER, KEY_KP_ENTER, KEY_TAB:
				var selected := _list.get_selected_items()
				_apply_completion(selected[0] if not selected.is_empty() else 0)
				return true
	if k.keycode == KEY_SPACE and k.ctrl_pressed:
		_update_completion(true)
		return true
	if k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed:
		var fullwidth := _ctrl_fullwidth_replacement(k)
		if not fullwidth.is_empty():
			_suppress_completion = false
			_close_completion()
			_surface.insert_text_at_caret(fullwidth)
			return true
	# 真实用户编辑（字符 / 回车 / 退格 / 粘贴）才解除补全抑制；
	# 应用补全已在上方弹窗分支返回，不会走到这里。
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
		if k.keycode == KEY_V and k.ctrl_pressed:
			_suppress_completion = false
		return false
	_suppress_completion = false
	match k.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			return _smart_newline()
		KEY_BACKSPACE:
			return _smart_backspace()
	if k.unicode > 0:
		var ch := char(k.unicode)
		# 引号优先判断跳过：光标后已是配对引号时不重复补对。
		if ch in ['"', "'"] and not _surface.has_selection() and _char_after() == ch:
			_surface.set_caret_column(_surface.get_caret_column() + 1)
			return true
		if PAIRS.has(ch):
			if _surface.has_selection():
				_wrap_selection(ch)
			else:
				_auto_close(ch)
			return true
		if CLOSERS.has(ch):
			if not _surface.has_selection() and _char_after() == ch:
				_surface.set_caret_column(_surface.get_caret_column() + 1)
				return true
	return false

func _char_after() -> String:
	var line := _surface.get_caret_line()
	var col := _surface.get_caret_column()
	var text := _surface.get_line(line)
	return text.substr(col, 1) if col < text.length() else ''

func _auto_close(open: String) -> void:
	_close_completion()
	_surface.insert_text_at_caret(open + str(PAIRS[open]))
	_surface.set_caret_column(maxi(_surface.get_caret_column() - 1, 0))

## 用配对符号包围跨行选区，结束后仍选中原始内容；两次插入合并为一次撤销。
func _wrap_selection(open: String) -> void:
	var from_line := _surface.get_selection_from_line()
	var from_col := _surface.get_selection_from_column()
	var to_line := _surface.get_selection_to_line()
	var to_col := _surface.get_selection_to_column()
	var same_line := from_line == to_line
	var close_col := to_col + (1 if same_line else 0)
	_close_completion()
	_surface.begin_complex_operation()
	_surface.deselect()
	_surface.set_caret_line(from_line)
	_surface.set_caret_column(from_col)
	_surface.insert_text_at_caret(open)
	_surface.set_caret_line(to_line)
	_surface.set_caret_column(close_col)
	_surface.insert_text_at_caret(str(PAIRS[open]))
	_surface.select(from_line, from_col + 1, to_line, close_col)
	_surface.end_complex_operation()

## Ctrl 全角输入。优先读 unicode；Ctrl 组合在某些平台上 unicode 为 0 时，
## 再用 keycode + Shift 还原标点 / 大写字母。数字无需 Shift，兼容小键盘。
func _ctrl_fullwidth_replacement(k: InputEventKey) -> String:
	var ch := char(k.unicode) if k.unicode > 0 else ''
	if CTRL_FULLWIDTH_PUNCT.has(ch):
		return str(CTRL_FULLWIDTH_PUNCT[ch])
	if not ch.is_empty():
		var code := ch.unicode_at(0)
		if code >= 65 and code <= 90:
			return char(code + 0xFEE0)
		if code >= 48 and code <= 57:
			return char(code + 0xFEE0)
	var key := k.keycode
	match key:
		KEY_UNDERSCORE:
			return '＿'
		KEY_BRACKETLEFT, KEY_BRACELEFT:
			return '『' if k.shift_pressed or key == KEY_BRACELEFT else '「'
		KEY_BRACKETRIGHT, KEY_BRACERIGHT:
			return '』' if k.shift_pressed or key == KEY_BRACERIGHT else '」'
		KEY_COMMA:
			return '，'
		KEY_PERIOD, KEY_GREATER:
			return '…' if k.shift_pressed or key == KEY_GREATER else '。'
		KEY_MINUS:
			if k.shift_pressed:
				return '＿'
	if key >= KEY_0 and key <= KEY_9:
		return char(0xFF10 + key - KEY_0)
	if key >= KEY_KP_0 and key <= KEY_KP_9:
		return char(0xFF10 + key - KEY_KP_0)
	# Ｍ 是打字机传送玩家的专用记号，Ctrl+M 无需再按 Shift。
	if key == KEY_M:
		return 'Ｍ'
	if k.shift_pressed and key >= KEY_A and key <= KEY_Z:
		return char(0xFF21 + key - KEY_A)
	return ''

## 光标在 {} / [] / () 中间时回车：展开成三行，中间行多一级 tab，闭括号保持原缩进。
## 引号不参与：字符串里的回车不做括号展开。
func _smart_newline() -> bool:
	if _surface.has_selection():
		return false
	_close_completion()
	var line := _surface.get_caret_line()
	var col := _surface.get_caret_column()
	var text := _surface.get_line(line)
	if col == 0 or col >= text.length():
		return false
	var open := text.substr(col - 1, 1)
	if not (open in ['{', '[', '(']):
		return false
	if str(PAIRS[open]) != text.substr(col, 1):
		return false
	var base := ''
	for i in text.length():
		if text[i] == '\t' or text[i] == ' ':
			base += text[i]
		else:
			break
	_surface.insert_text_at_caret('\n' + base + '\t' + '\n' + base)
	_surface.set_caret_line(line + 1)
	_surface.set_caret_column((base + '\t').length())
	return true

## 光标在空对中间时退格：整对删除。
func _smart_backspace() -> bool:
	if _surface.has_selection():
		return false
	var line := _surface.get_caret_line()
	var col := _surface.get_caret_column()
	if col == 0:
		return false
	var text := _surface.get_line(line)
	var prev := text.substr(col - 1, 1)
	if not PAIRS.has(prev) or CLOSERS.has(prev):
		return false
	if str(PAIRS[prev]) != text.substr(col, 1):
		return false
	_close_completion()
	_surface.select(line, col - 1, line, col + 1)
	_surface.insert_text_at_caret('')
	_surface.deselect()
	return true

# ---------- 补全 ----------
func _build_candidates() -> void:
	_all_candidates.clear()
	var en_to_cn := {}
	for cn in CN_OPS:
		en_to_cn[str(CN_OPS[cn])] = str(cn)
	for op in OPS:
		var cn := str(en_to_cn.get(op, ''))
		_all_candidates.append({'key': op, 'insert': op, 'display': op + ('  · ' + cn if not cn.is_empty() else '')})
	for cn in CN_OPS:
		_all_candidates.append({'key': str(cn), 'insert': str(cn), 'display': str(cn) + ' → ' + str(CN_OPS[cn])})
	if _mode == 'full':
		for ev in EVENTS:
			_all_candidates.append({'key': ev, 'insert': ev + ':', 'display': ev + ':  · ' + str(EVENTS[ev])})

## 只在行首第一个 token 补全（操作码 / 段名位置），参数位置不打扰。
func _update_completion(force: bool = false) -> void:
	if _internal or _surface == null:
		return
	if _suppress_completion and not force:
		return
	_completion_is_dict_key = false
	var text := _surface.get_line(_surface.get_caret_line())
	var raw_before := text.substr(0, _surface.get_caret_column())
	# 字典键补全优先：光标在已知字典字面量里时只补键；必须先于参数补全，
	# 否则参数补全看到 '{' 深度>0 会直接关窗。
	if _update_dict_key_completion(raw_before):
		return
	# 参数补全优先：& 引用补全看到前面参数里的 & 会误判并关窗（如 move &player, ←），
	# 所以先让按「操作码 + 参数索引」匹配的参数补全接管；未配置的参数再走 & 引用 / 行首补全。
	if _update_arg_completion(raw_before):
		return
	if _update_reference_completion(raw_before):
		return
	var before := raw_before.strip_edges(true, false)
	if before.contains(' ') or before.contains('\t') or not _is_token_text(before):
		_close_completion()
		return
	if before.is_empty() and not force:
		_close_completion()
		return
	_token = before
	var lower := before.to_lower()
	_candidates = []
	for c in _all_candidates:
		var k := str(c['key'])
		if k.begins_with(before) or k.to_lower().begins_with(lower):
			_candidates.append(c)
	_candidates.sort_custom(func(a, b):
		if str(a['key']).length() != str(b['key']).length():
			return str(a['key']).length() < str(b['key']).length()
		return str(a['key']) < str(b['key'])
	)
	if _candidates.is_empty():
		_close_completion()
		return
	_show_completion()

## 读取当前 tween 字典中已经写明的 type；尚未填写时返回空串并展示四种键并集。
func _tween_type_at_caret() -> String:
	if _dict_open_line < 0 or _dict_open_col < 0:
		return ''
	var source := ''
	var caret_line := _surface.get_caret_line()
	for ln in range(_dict_open_line, caret_line + 1):
		var row := _surface.get_line(ln)
		var start := _dict_open_col if ln == _dict_open_line else 0
		var end := mini(_surface.get_caret_column(), row.length()) if ln == caret_line else row.length()
		if end < start:
			continue
		source += row.substr(start, end - start) + '\n'
	var re := RegEx.new()
	re.compile('"type"\\s*:\\s*"([^"\\n]+)"')
	var matches := re.search_all(source)
	return matches.back().get_string(1) if not matches.is_empty() else ''


## 从 DICT_KEY_SOURCES 解析某指令字典参数的键候选，结果缓存。
## tween 已声明 type 时只取该类型模板，其他字典与未声明 type 的 tween 取并集。
func _dict_key_candidates(op: String) -> Array:
	var tween_type := _tween_type_at_caret() if op == 'tween' else ''
	var cache_key := op + ('#' + tween_type if not tween_type.is_empty() else '')
	if _dict_keys_cache.has(cache_key):
		return _dict_keys_cache[cache_key]
	var specs: Dictionary = DICT_KEY_SOURCES.get(op, {})
	var parsed_sets: Array = []
	for arg in specs:
		var src = specs[arg]
		if src is String:
			# TWEEN 模板是数组套字典 '[{...}]'，MOVE_EVENT 是单字典 '{...}'——整串解析后按类型取键。
			var tpls: Array = TWEEN_TPLS if src == 'TWEEN' else MOVE_EVENT_TPLS
			for t in tpls:
				if src == 'TWEEN' and not tween_type.is_empty() and str(t.get('key', '')) != tween_type:
					continue
				var parsed = JSON.parse_string(str(t.get('insert', '')))
				if parsed is Dictionary:
					parsed_sets.append(parsed)
				elif parsed is Array:
					for el in parsed:
						if el is Dictionary:
							parsed_sets.append(el)
		elif src is Array:
			for s in src:
				var d = JSON.parse_string(str(s))
				if d is Dictionary:
					parsed_sets.append(d)
	var out: Array = []
	var seen: Dictionary = {}
	for d in parsed_sets:
		for k in (d as Dictionary).keys():
			var ks := str(k)
			if seen.has(ks):
				continue
			seen[ks] = true
			# insert 是完整 '"key": '，冒号后留空格方便直接接值；token 会连同已有开引号一起被替换。
			out.append({'key': ks, 'insert': '"' + ks + '": ', 'display': '"' + ks + '"'})
	_dict_keys_cache[cache_key] = out
	return out

## 跨行扫描整篇（到光标为止），返回光标所在「已知字典字面量」的宿主指令名；否则返回空串。
## 用括号栈逐行模拟：遇到开括号记录其所在行解析出的操作码，遇闭括号出栈；
## 光标停在栈顶开括号 = '{' 且其行操作码是 DICT_KEY_SOURCES 的字典参数时，才认定为字典键场景。
func _dict_host_at_caret() -> String:
	var caret_line := _surface.get_caret_line()
	var caret_col := _surface.get_caret_column()
	var stack: Array = []  # 每项 [open_char, 宿主操作码, 参数索引计算文本, 开括号行号, 开括号列]
	for ln in range(caret_line + 1):
		var text: String = _surface.get_line(ln)
		var limit: int = text.length()
		if ln == caret_line:
			limit = mini(caret_col, limit)
		var quote := ''
		var escape := false
		var i := 0
		while i < limit:
			var c := text[i]
			if quote != '':
				if escape:
					escape = false
				elif c == '\\':
					escape = true
				elif c == quote:
					quote = ''
				i += 1
				continue
			if c == '#':
				break
			if c == '"' or c == "'":
				quote = c
				i += 1
				continue
			if c in ['{', '[', '(']:
				var prefix := text.substr(0, i).strip_edges(true, false)
				var host_op := _opcode_of_line(prefix)
				var arg_prefix := prefix
				# 多行 tween [ { } ]：单独一行的 { 没有操作码，继承外层数组的宿主与参数位置。
				if host_op.is_empty() and prefix.strip_edges().is_empty():
					for parent_idx in range(stack.size() - 1, -1, -1):
						var inherited := str(stack[parent_idx][1])
						if not inherited.is_empty():
							host_op = inherited
							arg_prefix = str(stack[parent_idx][2])
							break
				stack.append([c, host_op, arg_prefix, ln, i])
			elif c in ['}', ']', ')']:
				if not stack.is_empty():
					stack.pop_back()
			i += 1
	if stack.is_empty():
		return ''
	var top: Array = stack[stack.size() - 1]
	if str(top[0]) != '{':
		return ''
	var op := str(top[1])
	if not DICT_KEY_SOURCES.has(op):
		return ''
	# 确认这个 '{' 恰好出现在该指令的字典参数位置（顶层参数索引匹配）。
	var arg := _arg_index_before_brace(str(top[2]))
	var specs: Dictionary = DICT_KEY_SOURCES[op]
	if not specs.has(arg):
		return ''
	_dict_open_line = int(top[3])
	_dict_open_col = int(top[4])
	return op

## 取一行文本开头的归一化操作码（中文别名转英文）。
func _opcode_of_line(line: String) -> String:
	var lead := line.strip_edges(true, false)
	if lead.is_empty():
		return ''
	var end := 0
	while end < lead.length() and not (lead[end] in [' ', '\t']):
		end += 1
	var op := lead.substr(0, end)
	return str(CN_OPS.get(op, op))

## 计算字典开括号之前、相对行首操作码的顶层参数索引（跳过引号/括号内的逗号）。
func _arg_index_before_brace(prefix: String) -> int:
	var lead := prefix.strip_edges(true, false)
	var end := 0
	while end < lead.length() and not (lead[end] in [' ', '\t']):
		end += 1
	if end >= lead.length():
		return 0
	var arg := 0
	var quote := ''
	var escape := false
	var depth := 0
	for i in range(end, lead.length()):
		var c := lead[i]
		if quote != '':
			if escape:
				escape = false
			elif c == '\\':
				escape = true
			elif c == quote:
				quote = ''
			continue
		if c == '"' or c == "'":
			quote = c
		elif c in ['{', '[', '(']:
			depth += 1
		elif c in ['}', ']', ')']:
			depth = maxi(depth - 1, 0)
		elif c == ',' and depth == 0:
			arg += 1
	return arg

## 光标在字典字面量内时，判定当前光标前的 token 是否是「键位置」并返回裸 token。
## 键位置：token 前是行首 / '{' / ',' 且不在值里；值位置（前面是 ':' 或已在字符串值中）返回空串。
## 返回 [bool 是否键位置, String token]。
func _dict_key_token(before: String) -> Array:
	var stripped := before.strip_edges(true, false)
	if stripped.is_empty():
		return [true, '']  # 刚输入 '{' 或 ','，等待第一个键
	# 光标在字符串里：需判断这是键字符串还是值字符串。
	# 找到该字符串起点（未闭合引号），看它前面最近的顶层符号。
	if _inside_string(before):
		var qpos := _last_open_quote(before)
		if qpos < 0:
			return [false, '']
		var before_q := before.substr(0, qpos)
		var sig := _last_significant(before_q)
		if sig == ',' or sig == '{' or sig.is_empty():
			# 含开引号一起返回，供 _apply_completion 整体替换成 '"key": '。
			return [true, before.substr(qpos)]
		return [false, '']  # 冒号后的值字符串
	# 不在字符串里：取光标前的 token，看它前面的符号。
	var s := before.length()
	while s > 0 and _is_token_char(before[s - 1]):
		s -= 1
	var token := before.substr(s)
	var sig2 := _last_significant(before.substr(0, s))
	if sig2 == ',' or sig2 == '{' or sig2.is_empty():
		return [true, token]
	return [false, '']  # ':' 之后 = 值位置

## 返回字符串中最后一个未闭合引号的下标（从头模拟，跳过转义）。
func _last_open_quote(s: String) -> int:
	var quote := ''
	var escape := false
	var start := -1
	for i in s.length():
		var c := s[i]
		if quote != '':
			if escape:
				escape = false
			elif c == '\\':
				escape = true
			elif c == quote:
				quote = ''
				start = -1
			continue
		if c == '"' or c == "'":
			quote = c
			start = i
	return start

## 返回 s 中最后一个非空白字符（作为符号字符串），全空白返回空串。
func _last_significant(s: String) -> String:
	for i in range(s.length() - 1, -1, -1):
		var c := s[i]
		if c != ' ' and c != '\t':
			return c
	return ''

func _is_token_char(c: String) -> bool:
	if c.length() != 1:
		return false
	var code := c.unicode_at(0)
	return (code >= 48 and code <= 57) or (code >= 65 and code <= 90) \
		or (code >= 97 and code <= 122) or code == 95

## 字典键补全入口。返回 true = 本次补全已被字典键场景接管（含关窗）。
func _update_dict_key_completion(before: String) -> bool:
	var op := _dict_host_at_caret()
	if op.is_empty():
		return false
	var kt := _dict_key_token(before)
	if not bool(kt[0]):
		_close_completion()  # 值位置：明确关窗，避免键候选误弹
		return true
	var token: String = str(kt[1])
	_token = token
	# 匹配用裸值：token 可能带前导开引号（如 '"te'）。
	var bare := token
	if not bare.is_empty() and (bare[0] == '"' or bare[0] == "'"):
		bare = bare.substr(1)
	var lower := bare.to_lower()
	_candidates = []
	for c in _dict_key_candidates(op):
		var k := str(c['key'])
		if bare.is_empty() or k.begins_with(bare) or k.to_lower().begins_with(lower):
			_candidates.append(c)
	if _candidates.is_empty():
		_close_completion()
		return true
	_completion_is_dict_key = true
	_show_completion()
	return true

## 参数补全：按「操作码 + 光标所在参数索引」查 ARG_COMPLETIONS 弹候选。
## 参数索引 = 参数区内光标之前的顶层逗号数（引号 / 括号内的逗号不算分隔）。
## 返回 true = 本行已被参数补全接管（含明确关窗）；false = 交给 & 引用 / 行首 opcode 补全。
func _update_arg_completion(before: String) -> bool:
	var lead := before.strip_edges(true, false)
	if lead.is_empty():
		return false
	# 操作码 = 第一个空白前的 token；中文别名先归一成英文再查表。
	var op_end := 0
	while op_end < lead.length() and not (lead[op_end] in [' ', '\t']):
		op_end += 1
	var op := lead.substr(0, op_end)
	var en := str(CN_OPS.get(op, op))
	if not ARG_COMPLETIONS.has(en):
		return false
	var after_op := lead.substr(op_end)
	if after_op.is_empty() or (after_op[0] in [' ', '\t']) == false:
		return false
	# 扫描参数区：统计顶层逗号得到参数索引，同时排除字符串 / 括号内部的位置。
	var arg_area_col := before.length() - after_op.length()
	var arg_index := 0
	var arg_start := arg_area_col
	var quote := ''
	var escape := false
	var depth := 0
	for i in range(arg_area_col, before.length()):
		var c := before[i]
		if escape:
			escape = false
			continue
		if quote != '':
			if c == '\\':
				escape = true
			elif c == quote:
				quote = ''
			continue
		if c == '"' or c == "'":
			quote = c
		elif c == '{' or c == '[' or c == '(':
			depth += 1
		elif c == '}' or c == ']' or c == ')':
			depth = maxi(depth - 1, 0)
		elif c == ',' and depth == 0:
			arg_index += 1
			arg_start = i + 1
	# 光标在字符串或字面量括号内部 = 正在编辑字面量，不弹参数模板。
	if quote != '' or depth > 0:
		_close_completion()
		return true
	var rules: Dictionary = ARG_COMPLETIONS[en]
	if not rules.has(arg_index):
		return false
	var arg_token := before.substr(arg_start).strip_edges(true, false)
	_token = arg_token
	_candidates = []
	var lower := arg_token.to_lower()
	for c in rules[arg_index]:
		var key := str(c['key'])
		# 方向候选的 key 带引号（"up"），用户裸打 u/up 时也能匹配：去掉首尾引号再比一次。
		var bare := key
		if bare.length() >= 2 and (bare[0] == '"' or bare[0] == "'"):
			bare = bare.substr(1, bare.length() - 2)
		if arg_token.is_empty() or key.begins_with(arg_token) or bare.begins_with(arg_token) \
				or key.to_lower().begins_with(lower) or bare.to_lower().begins_with(lower):
			_candidates.append(c)
	if _candidates.is_empty():
		_close_completion()
		return true
	_show_completion()
	return true

## & 物件引用补全：&self + 场景现有物件名，参数位置也可用；字符串内不弹。
## 返回 true 表示当前处于引用补全场景（无论是否有候选）。
func _update_reference_completion(before: String) -> bool:
	var amp := before.rfind('&')
	if amp < 0:
		return false
	var after_amp := before.substr(amp + 1)
	if after_amp.contains(' ') or after_amp.contains('\t') or not _is_token_text(after_amp) or _inside_string(before):
		_close_completion()
		return true
	_token = after_amp
	_candidates = []
	if 'self'.begins_with(after_amp):
		_candidates.append({'key': 'self', 'insert': 'self', 'display': '&self · 当前物件'})
	var names: Array = []
	for item in _items:
		if not (item is Dictionary):
			continue
		var nm := str(item.get('name', ''))
		if nm.is_empty() or nm == 'self' or nm.begins_with('__') or not nm.begins_with(after_amp):
			continue
		names.append(nm)
	names.sort()
	for nm in names:
		_candidates.append({'key': nm, 'insert': nm, 'display': '&' + nm})
	if _candidates.is_empty():
		_close_completion()
	else:
		_show_completion()
	return true

## 判断光标是否处于本行字符串内部（单/双引号，支持反斜杠转义）。
func _inside_string(before: String) -> bool:
	var dq := 0
	var sq := 0
	var escape := false
	for i in before.length():
		var c := before[i]
		if escape:
			escape = false
			continue
		if c == '\\':
			escape = true
		elif c == '"':
			dq += 1
		elif c == "'":
			sq += 1
	return dq % 2 == 1 or sq % 2 == 1

func _is_token_text(token: String) -> bool:
	for i in token.length():
		var c := token.unicode_at(i)
		var ascii_word := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95
		if not ascii_word and c < 0x2e80:
			return false
	return true

func _show_completion() -> void:
	# 补全锚点跟随本次真实输入；随后若只是移动光标，_on_caret_changed 会收起弹窗。
	_completion_caret_line = _surface.get_caret_line()
	_completion_caret_col = _surface.get_caret_column()
	# 补全弹窗和参数注解浮窗会重叠，弹补全时先收起注解。
	_hide_hover_hint()
	if _popup == null:
		_popup = PopupPanel.new()
		_popup.unfocusable = true
		_popup.add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_PANEL_RAISED, EditorTheme.C_BORDER, 1, 4, 4))
		_list = ItemList.new()
		_list.add_theme_font_override('font', CompBase.ui_font())
		_list.add_theme_font_size_override('font_size', 12)
		_list.add_theme_color_override('font_color', EditorTheme.C_TEXT)
		_list.add_theme_stylebox_override('panel', EditorTheme.sb(Color(0, 0, 0, 0)))
		_list.add_theme_stylebox_override('selected', EditorTheme.sb(EditorTheme.C_TEAL_DARK))
		_list.add_theme_stylebox_override('hover', EditorTheme.sb(EditorTheme.C_TEAL_HOVER))
		_list.item_activated.connect(_apply_completion)
		_popup.add_child(_list)
		add_child(_popup)
		_popup.window_input.connect(_on_popup_input)
	_list.clear()
	for c in _candidates:
		_list.add_item(str(c['display']))
	_list.select(0)
	var rows := mini(_candidates.size(), 9)
	var height := rows * 26 + 12
	_list.custom_minimum_size = Vector2(280, height - 8)
	_list.size = Vector2(280, height - 8)
	var caret_pos := _surface.get_caret_draw_pos()
	var origin: Vector2 = _surface.get_screen_transform() * caret_pos
	var pos := Vector2i(origin + Vector2(0, _surface.get_line_height() + 2))
	_popup.popup(Rect2i(pos, Vector2i(288, height)))

func _close_completion() -> void:
	if _popup != null and _popup.visible:
		_popup.hide()
	_candidates = []
	_completion_caret_line = -1
	_completion_caret_col = -1
	# 补全收起后（Esc / 回车选定 / 候选清空 / 换了上下文）把参数注解补回来。
	# 排队去重，输入过程中会被 _on_text_changed 那次合并掉。
	_on_caret_changed()

func _completion_visible() -> bool:
	return _popup != null and _popup.visible

func _move_selection(offset: int) -> void:
	if _list == null or _candidates.is_empty():
		return
	var selected := _list.get_selected_items()
	var current := selected[0] if not selected.is_empty() else 0
	var next := wrapi(current + offset, 0, _candidates.size())
	_list.select(next)
	_list.ensure_current_is_visible()

## 字典键换行后应继承的缩进 = 宿主字典开括号行的前导缩进 + 一个 tab。
## 这样键与字典内其它字段对齐（字典内容比操作码多一级）。
func _dict_key_indent() -> String:
	var ln := _dict_open_line if _dict_open_line >= 0 else _surface.get_caret_line()
	var text := _surface.get_line(ln)
	var indent := ''
	for i in text.length():
		var c := text[i]
		if c == '\t' or c == ' ':
			indent += c
		else:
			break
	return indent + '\t'

## 多行模板在常量里顶格书写；插入时按当前行前导缩进，给非首行补「同缩进 + 一个 tab」。
## 第一行接在操作码后、继承当前行缩进，这样字典内容始终比操作码多一级。
func _indent_insert(insert: String, line: int) -> String:
	if not insert.contains('\n'):
		return insert
	var text := _surface.get_line(line)
	var indent := ''
	for i in text.length():
		var c := text[i]
		if c == '\t' or c == ' ':
			indent += c
		else:
			break
	var rows := insert.split('\n')
	for i in range(1, rows.size()):
		rows[i] = indent + '\t' + rows[i]
	return '\n'.join(rows)

func _apply_completion(index: int) -> void:
	if index < 0 or index >= _candidates.size():
		return
	var line := _surface.get_caret_line()
	var insert := _indent_insert(str(_candidates[index]['insert']), line)
	var col := _surface.get_caret_column()
	var sel_start := maxi(col - _token.length(), 0)
	# 字典键补全：光标前的 token 若是紧跟逗号（可隔空白），先换行并继承字典缩进，
	# 让每个键独占一行，避免 `{"a": 1, "b": 2}` 全挤在一起。
	if _completion_is_dict_key and _dict_open_line >= 0:
		var before_token := _surface.get_line(line).substr(0, sel_start)
		if before_token.strip_edges(false, true).ends_with(','):
			insert = '\n' + _dict_key_indent() + insert
	_close_completion()
	_suppress_completion = true
	_internal = true
	_surface.select(line, sel_start, line, col)
	_surface.insert_text_at_caret(insert)
	_surface.deselect()
	_internal = false
	_surface.grab_focus()
	value_changed.emit(key, value())

## 弹窗未抢到焦点时键盘走 Surface._gui_input；抢到焦点时由这里兜底导航。
func _on_popup_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k: InputEventKey = event
	match k.keycode:
		KEY_ESCAPE:
			_close_completion()
		KEY_UP:
			_move_selection(-1)
		KEY_DOWN:
			_move_selection(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_TAB:
			var selected := _list.get_selected_items()
			_apply_completion(selected[0] if not selected.is_empty() else 0)
		_:
			return
	_popup.get_viewport().set_input_as_handled()

# ---------- 光标移动 / 输入：刷新参数注解（不唤出补全） ----------
## 方向键 / 点击 / Home / End 都会触发 caret_changed。这里不调 _update_completion——
## 补全只由真实输入触发；光标移动只把参数注解刷新到新行。
## 打字（text_changed）也会走这里：补全弹出来了就让补全独占，没弹就把注解补出来。
## 推一帧再判，是因为补全的显隐在同一帧内可能还在变（text_changed /
## caret_changed 先后触发、候选列表可能被清空重填）。
func _on_caret_changed() -> void:
	if _completion_visible() and (
			_surface.get_caret_line() != _completion_caret_line
			or _surface.get_caret_column() != _completion_caret_col):
		# 输入导致的 caret_changed 若先于 text_changed 到达，会先收起再由输入流程刷新；
		# 纯方向键 / 点击则不会再唤出，符合标准 IDE 行为。
		_close_completion()
	if _hint_refresh_queued:
		return
	_hint_refresh_queued = true
	_after_caret_settled.call_deferred()

func _after_caret_settled() -> void:
	_hint_refresh_queued = false
	if _surface == null or not is_inside_tree():
		return
	# 没焦点（比如面板刚重建、程序化写入内容）不弹注解，免得无端飘出来
	if not _surface.has_focus():
		if not _completion_visible():
			_hide_hover_hint()
		return
	# 补全弹窗和注解会重叠，补全开着时注解让位
	if _completion_visible():
		return
	_refresh_caret_hint()

## 按光标所在行刷新参数注解：该行行首是指令就浮出「操作码 类型1, 类型2…」，
## 否则收起。位置贴在该行下方、与行首左对齐（同一行内左右移光标不会抖动）。
func _refresh_caret_hint() -> void:
	var line := _surface.get_caret_line()
	if line < 0 or line >= _surface.get_line_count():
		_hide_hover_hint()
		return
	var op := _line_opcode(_surface.get_line(line))
	if op.is_empty() or not OP_SIGNATURES.has(op):
		_hide_hover_hint()
		return
	_show_caret_hint(op, line)

func _show_caret_hint(op: String, line: int) -> void:
	_ensure_hover_layer()
	if op != _hover_op or line != _hover_line:
		_hover_label.text = _hover_signature_text(op)
	_hover_op = op
	_hover_line = line
	_position_caret_hint(line)

## 光标驱动版摆位：锚点取该行行首的左下角再下移 4px。
## 用 get_rect_at_line_column（本地坐标）而不是鼠标位置，换行关闭时一行一个矩形。
func _position_caret_hint(line: int) -> void:
	var local: Vector2
	var r := _surface.get_rect_at_line_column(line, 0)
	if r.position.x >= 0 and r.position.y >= 0:
		local = Vector2(float(r.position.x), float(r.position.y + r.size.y) + 4.0)
	else:
		local = _surface.get_caret_draw_pos() + Vector2(0, _surface.get_line_height() + 4)
	_place_hint(_surface.get_global_transform() * local, Vector2.ZERO)

# ---------- 鼠标悬停：指令参数签名浮窗 ----------
## 鼠标在代码区移动时，检测所在行是否为一条指令，若是则在鼠标旁浮出
## 「操作码 类型1, 类型2, …」。鼠标离开 / 点击 / 滚轮 / 输入 / 补全弹窗出现时收起。
func _on_surface_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_update_hover_hint((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_hide_hover_hint()

## 取一行文本的行首指令名（中文别名归一成英文）；空行 / # 注释 / 事件段头返回空。
## 与 _opcode_of_line 的区别：这里额外在 '(' '{' '[' 处截断，兼容 `if_then(x>0)` 这种无空格写法。
func _line_opcode(line: String) -> String:
	var s := line.strip_edges(true, false)
	if s.is_empty() or s.begins_with('#'):
		return ''
	var end := 0
	while end < s.length() and not (s[end] in [' ', '\t', '(', '{', '[']):
		end += 1
	var op := s.substr(0, end)
	if op.is_empty() or op.ends_with(':'):
		return ''
	return str(CN_OPS.get(op, op))

func _update_hover_hint(local_pos: Vector2) -> void:
	# 补全弹窗开着时不显示悬停浮窗（会重叠且干扰选择）。
	if _completion_visible():
		_hide_hover_hint()
		return
	var lc := _surface.get_line_column_at_pos(local_pos)
	var line: int = lc.y
	if line < 0 or line >= _surface.get_line_count():
		_hide_hover_hint()
		return
	var op := _line_opcode(_surface.get_line(line))
	if op.is_empty() or not OP_SIGNATURES.has(op):
		_hide_hover_hint()
		return
	_show_hover_hint(op, line, local_pos)

func _ensure_hover_layer() -> void:
	if _hover_panel != null:
		return
	_hover_layer = CanvasLayer.new()
	_hover_layer.layer = 128
	add_child(_hover_layer)
	_hover_panel = PanelContainer.new()
	_hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_panel.add_theme_stylebox_override('panel',
		EditorTheme.sb(Color(0.08, 0.10, 0.13, 0.97), EditorTheme.C_BORDER, 1, 6, 5))
	_hover_layer.add_child(_hover_panel)
	_hover_label = RichTextLabel.new()
	_hover_label.bbcode_enabled = true
	_hover_label.fit_content = true
	_hover_label.scroll_active = false
	_hover_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_label.add_theme_font_override('normal_font', CompBase.ui_font())
	_hover_label.add_theme_font_size_override('normal_font_size', 12)
	_hover_panel.add_child(_hover_label)
	_hover_panel.visible = false

func _show_hover_hint(op: String, line: int, local_pos: Vector2) -> void:
	_ensure_hover_layer()
	if op != _hover_op or line != _hover_line:
		# 指令或行变了才重建文本；同一条指令内鼠标移动只挪位置。
		_hover_label.text = _hover_signature_text(op)
	_hover_op = op
	_hover_line = line
	_position_hover_hint(local_pos)

## 把签名拼成富文本：操作码青绿、各参数类型浅灰；无参数时标注。
func _hover_signature_text(op: String) -> String:
	var types: Array = OP_SIGNATURES.get(op, [])
	if types.is_empty():
		return '[color=#%s]%s[/color]  [color=#77838f]（无参数）[/color]' % [
			EditorTheme.C_TEAL.to_html(false), op]
	var parts: Array = []
	for t in types:
		parts.append('[color=#c8d0da]' + str(t) + '[/color]')
	return '[color=#%s]%s[/color]  %s' % [EditorTheme.C_TEAL.to_html(false), op, ', '.join(parts)]

## 鼠标版摆位：浮窗放鼠标右下方 16/20。
## 用 get_global_transform 而非 screen：全屏编辑窗是嵌入子 Window，
## screen 坐标会叠加窗口在屏幕的偏移，而 CanvasLayer 的控件用的是视口坐标。
func _position_hover_hint(local_pos: Vector2) -> void:
	_place_hint(_surface.get_global_transform() * local_pos, Vector2(16, 20))

## 统一摆放：gp = 视口坐标锚点，off = 相对锚点偏移；越界翻边并夹进视口。
func _place_hint(gp: Vector2, off: Vector2) -> void:
	_hover_panel.reset_size()
	var sz: Vector2 = _hover_panel.get_combined_minimum_size()
	_hover_panel.size = sz
	var vp := _surface.get_viewport_rect()
	var pos := gp + off
	if pos.x + sz.x > vp.end.x:
		pos.x = gp.x - sz.x - 12.0
	if pos.y + sz.y > vp.end.y:
		pos.y = gp.y - sz.y - 12.0
	pos.x = maxf(pos.x, vp.position.x + 4)
	pos.y = maxf(pos.y, vp.position.y + 4)
	pos.x = minf(pos.x, vp.end.x - sz.x - 4)
	pos.y = minf(pos.y, vp.end.y - sz.y - 4)
	_hover_panel.position = pos
	_hover_panel.visible = true

## 鼠标移出代码区：收起鼠标那行的注解，回落到「光标所在行」的注解。
## （光标注解是键盘驱动的，不能因为鼠标离开就没了。）
func _on_surface_mouse_exited() -> void:
	_hide_hover_hint()
	# 没焦点时（在编辑别的组件）别把光标注解留在面板上
	if _surface.has_focus() and not _completion_visible():
		_refresh_caret_hint()

func _hide_hover_hint() -> void:
	if _hover_panel != null:
		_hover_panel.visible = false
	_hover_op = ''
	_hover_line = -1

# ---------- 断点检查：在行首下断点，显示该行指令造成的结果 ----------

func _setup_breakpoint_gutter() -> void:
	_surface.add_gutter()
	_break_gutter = _surface.get_gutter_count() - 1
	_surface.set_gutter_type(_break_gutter, TextEdit.GUTTER_TYPE_ICON)
	_surface.set_gutter_width(_break_gutter, 16)
	_surface.set_gutter_clickable(_break_gutter, true)
	_surface.set_gutter_draw(_break_gutter, true)
	_break_icon = _make_dot_icon(EditorTheme.C_DANGER)
	_surface.gutter_clicked.connect(_on_gutter_clicked)

func _build_breakpoint_ui() -> void:
	var hint := CompBase.mk_label('点击行号右侧圆点或按 F9 设置检查断点：显示该行指令造成的结果。',
			CompBase.ui_font(), 9, EditorTheme.C_FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	_result_label = RichTextLabel.new()
	_result_label.bbcode_enabled = true
	_result_label.fit_content = true
	_result_label.scroll_active = false
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_label.add_theme_font_override('normal_font', CompBase.ui_font())
	_result_label.add_theme_font_size_override('normal_font_size', 10)
	_result_label.add_theme_stylebox_override('normal',
			EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 4, 6))
	_result_label.visible = false
	add_child(_result_label)

## 断点圆点贴图：运行时画一个抗锯齿小圆，不依赖外部图标资源。
func _make_dot_icon(color: Color) -> ImageTexture:
	var size := 14
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(size * 0.5 - 0.5, size * 0.5 - 0.5)
	var radius := size * 0.36
	for y in size:
		for x in size:
			var d := Vector2(float(x), float(y)).distance_to(center)
			if d <= radius + 0.5:
				var a := clampf(radius + 0.5 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(color.r, color.g, color.b, color.a * a))
	return ImageTexture.create_from_image(img)

func _on_gutter_clicked(line: int, gutter: int) -> void:
	if gutter == _break_gutter:
		_toggle_breakpoint(line)

func _toggle_breakpoint(line: int) -> void:
	if line < 0 or line >= _surface.get_line_count():
		return
	_set_breakpoint(-1 if line == _break_line else line)
	_surface.grab_focus()

func _set_breakpoint(line: int) -> void:
	if _break_gutter >= 0 and _break_line >= 0 and _break_line < _surface.get_line_count():
		_surface.set_line_gutter_icon(_break_line, _break_gutter, null)
	_break_line = line
	_refresh_breakpoint_result()
	if _break_peer != null and is_instance_valid(_break_peer):
		_break_peer._apply_breakpoint(line)

## 接收对端（全屏窗 / 内嵌窗）的断点变化：只应用不回声，避免互相递归。
func _apply_breakpoint(line: int) -> void:
	if line == _break_line:
		return
	if _break_gutter >= 0 and _break_line >= 0 and _break_line < _surface.get_line_count():
		_surface.set_line_gutter_icon(_break_line, _break_gutter, null)
	_break_line = line
	_refresh_breakpoint_result()

## 重新分析断点行，刷新结果面板与舞台虚影（编辑同一行时也实时更新）。
func _refresh_breakpoint_result() -> void:
	if _break_gutter < 0 or _result_label == null:
		return
	if _break_line < 0 or _break_line >= _surface.get_line_count():
		_break_line = -1
		_result_label.visible = false
		_clear_stage_preview()
		return
	_surface.set_line_gutter_icon(_break_line, _break_gutter, _break_icon)
	var op := _line_opcode(_surface.get_line(_break_line))
	var statement := TypewriterPreviewScript.statement_at(_surface.text, _break_line)
	var result: Dictionary = TypewriterPreviewScript.analyze(
			op, statement, _items, _break_line + 1, _preview_vars(_break_line), _current_item_id)
	_show_breakpoint_result(result)
	if bool(result.get('ok', false)) and str(result.get('kind', '')) in ['typewriter', 'create_item', 'move_to']:
		_push_stage_preview(result)
	else:
		_clear_stage_preview()

## 断点预览的有限变量上下文：只扫描断点之前、同一段源码里的 var / gvar 赋值，
## 且值必须是字面量（字符串 / 数字 / 布尔 / 数组 / 字典）；表达式或物件引用不纳入，
## 避免预览凭空猜测运行期结果。同名变量后写覆盖先写。
func _preview_vars(up_to_line: int) -> Dictionary:
	var vars := {}
	for i in mini(up_to_line, _surface.get_line_count()):
		var line := _surface.get_line(i).strip_edges()
		if line.is_empty() or line.begins_with('#'):
			continue
		var split := line.find(' ')
		if split < 0:
			split = line.find('\t')
		if split < 0:
			continue
		var op := line.substr(0, split).strip_edges()
		if op not in ['var', 'gvar', '变量', '全局变量']:
			continue
		var rest := line.substr(split + 1).strip_edges()
		# 内核 var / gvar 的参数是逗号分隔：`var 名字, 值`。
		var args: Array = TypewriterPreviewScript.split_args(rest)
		if args.size() < 2:
			continue
		var var_name := str(args[0]).strip_edges()
		var raw_value := str(args[1]).strip_edges()
		var value = VariantLenientParser.parse(raw_value)
		if value != null and not var_name.is_empty():
			vars[var_name] = value
	return vars

func _show_breakpoint_result(result: Dictionary) -> void:
	var header := '第 %d 行' % (_break_line + 1)
	var teal := EditorTheme.C_TEAL.to_html(false)
	var danger := EditorTheme.C_DANGER.to_html(false)
	var kind := str(result.get('kind', 'generic'))
	# 已支持的断点结果类型：标题 + 图例，后续新增指令只需在这里登记。
	const TITLES := {'typewriter': '打字机', 'new_item': '创建物件', 'move_to': '移动'}
	const LEGENDS := {
		'typewriter': '虚影 = 将打出的字 · ＿ = 空位 · ` = 实心块 · {物件} = 挪到打字位的物件',
		'create_item': '绿色虚线框 = 将生成的物件 · 灰底 = 覆盖的格子',
		'move_to': '虚线 = 移动路径 · 箭头 / 方框 = 目标格',
	}
	if bool(result.get('ok', false)) and TITLES.has(kind):
		_result_label.text = '[color=#%s]%s预览[/color]  %s · %s\n[color=#8b9bb4]%s[/color]' \
				% [teal, TITLES[kind], header, str(result.get('summary', '')), LEGENDS[kind]]
	elif kind == 'error':
		_result_label.text = '[color=#%s]检查点[/color]  %s · [color=#%s]%s[/color]' \
				% [teal, header, danger, str(result.get('error', '无法分析该行'))]
	else:
		var op := str(result.get('op', ''))
		_result_label.text = '[color=#%s]检查点[/color]  %s · %s — 暂无可视化结果（当前支持 type / create_item / tp / jump_to）' \
				% [teal, header, op if not op.is_empty() else '空行 / 非指令行']
	_result_label.visible = true

func _push_stage_preview(preview: Dictionary) -> void:
	var stage := _find_stage()
	if stage == null:
		return
	_stage_ref = stage
	stage.call('set_typewriter_preview', preview, get_instance_id())

func _clear_stage_preview() -> void:
	if _stage_ref != null and is_instance_valid(_stage_ref) \
			and _stage_ref.has_method('clear_typewriter_preview'):
		_stage_ref.call('clear_typewriter_preview', get_instance_id())
	_stage_ref = null

func _find_stage() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group('stage_canvas')

func _exit_tree() -> void:
	_clear_stage_preview()
	if _break_peer != null and is_instance_valid(_break_peer):
		_break_peer._break_peer = null
	_break_peer = null
	# 全屏覆盖层挂在根视口上，编辑器销毁时要一并带走，避免残留挡住后续界面。
	if _fullscreen_layer != null and is_instance_valid(_fullscreen_layer):
		_fullscreen_layer.queue_free()
	_fullscreen_layer = null
	_fullscreen_dialog = null

var functions: Array = []

# 收集用户函数名，供未知指令诊断放行调用（如 func ad(): ... 后的 ad()）。
# 扫描到定义即登记，不依赖 end 配对；空格 / Tab 混用也能识别。
func _def_function() -> void:
	functions.clear()
	var lines := _surface.text.split('\n')
	for line: String in lines:
		var normalized := line.strip_edges().replace('\t', ' ')
		var parts := normalized.split(' ', false)
		if parts.size() < 2 or str(parts[0]) != 'func':
			continue
		var func_name := str(parts[1]).get_slice('(', 0).strip_edges().trim_suffix(':')
		if not func_name.is_empty() and not functions.has(func_name):
			functions.append(func_name)

# ---------- 源码检查：括号配对 + 未登记指令（跳过字符串与 # 注释） ----------
func _validate_brackets() -> void:
	for l in _error_lines:
		_surface.set_line_background_color(l, Color(0, 0, 0, 0))
	_error_lines.clear()
	var stack: Array = []
	var error_line := -1
	var error_msg := ''
	var lines := _surface.text.split('\n')
	var unknown: Array = []
	for li in lines.size():
		var text: String = lines[li]
		# 只有顶层行才是语句；多行字典 / 数组里的键值行和闭合括号行都跳过。
		if stack.is_empty():
			var stripped := text.strip_edges()
			var op := _line_opcode(text)
			if not stripped.is_empty() and not stripped.begins_with('#') and not stripped.ends_with(':') \
					and not CLOSERS.has(stripped[0]) and not op.is_empty() \
					and not OP_SIGNATURES.has(op) and not (op in OPS) \
					and not functions.has(op):
				unknown.append([li, op])
		var quote := ''
		var escape := false
		var i := 0
		while i < text.length():
			var c := text[i]
			if not quote.is_empty():
				if escape:
					escape = false
				elif c == '\\':
					escape = true
				elif c == quote:
					quote = ''
				i += 1
				continue
			if c == '#':
				break
			if c == '"' or c == "'":
				quote = c
			elif PAIRS.has(c) and not CLOSERS.has(c):
				stack.append([c, li])
			elif CLOSERS.has(c):
				if stack.is_empty() or str(stack[-1][0]) != str(CLOSERS[c]):
					if error_line < 0:
						error_line = li
						error_msg = '第 %d 行：多余的「%s」' % [li + 1, c]
				else:
					stack.pop_back()
			i += 1
	if error_line < 0 and not stack.is_empty():
		error_line = int(stack[0][1])
		error_msg = '第 %d 行：「%s」未闭合' % [error_line + 1, str(stack[0][0])]
	if error_line >= 0:
		_surface.set_line_background_color(error_line, Color(0.45, 0.12, 0.14, 0.4))
		_error_lines.append(error_line)
	# 指令表与补全共用 OP_SIGNATURES / OPS；jmp 等刻意不补全的内部指令也在签名表中，不误报。
	for entry in unknown:
		var li := int(entry[0])
		_surface.set_line_background_color(li, Color(0.45, 0.12, 0.14, 0.4))
		if not _error_lines.has(li):
			_error_lines.append(li)
	if error_msg.is_empty() and not unknown.is_empty():
		error_msg = '第 %d 行：未定义的指令「%s」，游戏内可能出错' % [int(unknown[0][0]) + 1, str(unknown[0][1])]
	_status.text = error_msg
	_status.visible = not error_msg.is_empty()
