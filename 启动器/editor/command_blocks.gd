class_name CommandBlocks
extends RefCounted
## 内核 command_list 的可往返积木模型。
## 普通块：{kind:'cmd', op, args:[{mode, value}]}；内联块：{kind:'asm', source}。

const VariantLenientParser = preload('res://editor/variant_lenient.gd')

const TRIGGERS: Array[String] = ['on_start', 'on_touch', 'on_check', 'on_call']
const TRIGGER_LABELS: Dictionary = {
	'on_start': '游戏开始', 'on_touch': '玩家触碰',
	'on_check': '玩家调查', 'on_call': '被物件调用',
}
const DIRECTIONS: Array[String] = ['up', 'down', 'left', 'right']
const DIRECTION_LABELS: Dictionary = {'up': '向上', 'down': '向下', 'left': '向左', 'right': '向右'}
const MODE_LABELS: Dictionary = {
	'number': '数值', 'text': '单行文本', 'multiline': '多行文本', 'expression': '表达式',
	'item': '物件选择器', 'bool': '开关', 'variable': '变量', 'constant': '常量',
	'direction': '方向', 'move_event': '移动步骤', 'json_array': '参数数组',
	'position': '坐标', 'color': '颜色', 'single_text': '单行文本', 'resource': '已导入资源',
	'macro': '常量宏',
}
const CATEGORY_ORDER: Array[String] = ['system', 'typewriter', 'variables', 'movement', 'items', 'presentation', 'advanced']
const CATEGORY_LABELS: Dictionary = {
	'system': '系统', 'typewriter': '打字机', 'variables': '变量', 'movement': '移动',
	'items': '物件操作', 'presentation': '演出', 'advanced': '高级',
}
## 积木卡标题与左侧色条的分类色，暗色主题下保证可辨识度。
const CATEGORY_COLORS: Dictionary = {
	'system': Color('8b9bb4'), 'typewriter': Color('4ec9b0'), 'variables': Color('d7ba7d'),
	'movement': Color('7fb069'), 'items': Color('ce9178'), 'presentation': Color('c586c0'),
	'advanced': Color('d16969'),
}
const COMMAND_ORDER: Array[String] = [
	'wait', 'call', 'print', 'type', 'clear_type', 'var', 'gvar',
	'move', 'rand_move', 'tp', 'add_move_event', 'loop_move', 'start_move',
	'set_visible', 'set_opacity', 'set_color', 'set_shader', 'get_shader',
	'set_shader_par', 'get_shader_par', 'del_item', 'fade_out', 'dissolve',
	'loop_light', 'event_end_hint', 'play_se', 'play_bgm',
	'play_user_se', 'play_user_bgm', 'play_user_animation',
	'single_process', 'stop_single_process',
]
const COMMANDS: Dictionary = {
	'wait': {'label': '等待', 'category': 'system', 'args': [
		{'key': 'tick', 'label': 'tick', 'codec': 'int', 'modes': ['number', 'expression', 'variable', 'constant'], 'default': {'mode': 'number', 'value': 20}},
	]},
	'call': {'label': '调用物件', 'category': 'advanced', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'args', 'label': '参数数组', 'codec': 'json_array', 'modes': ['json_array', 'expression'], 'default': {'mode': 'json_array', 'value': null}, 'optional': true},
	]},
	'print': {'label': '打印到控制台', 'category': 'system', 'args': [
		{'key': 'text', 'label': '值', 'codec': 'data', 'modes': ['text', 'number', 'bool', 'variable', 'constant', 'item', 'expression'], 'default': {'mode': 'text', 'value': ''}},
	]},
	'type': {'label': '打字机', 'category': 'typewriter', 'args': [
		{'key': 'text', 'label': '文字', 'codec': 'type_text', 'modes': ['multiline', 'text', 'variable', 'constant', 'expression'], 'default': {'mode': 'multiline', 'value': ''}},
		{'key': 'speed', 'label': '每字 tick', 'codec': 'int', 'modes': ['number', 'expression'], 'default': {'mode': 'number', 'value': 2}, 'optional': true},
		{'key': 'start_delay', 'label': '开场延迟 tick', 'codec': 'int', 'modes': ['number', 'expression'], 'default': {'mode': 'number', 'value': 0}, 'optional': true},
		{'key': 'tags', 'label': '标签（逗号分隔）', 'codec': 'text', 'modes': ['text', 'expression'], 'default': {'mode': 'text', 'value': ''}},
		{'key': 'need_accept', 'label': '需要确认', 'codec': 'bool', 'modes': ['bool', 'expression'], 'default': {'mode': 'bool', 'value': true}, 'optional': true},
		{'key': 'can_skip', 'label': '允许跳过', 'codec': 'bool', 'modes': ['bool', 'expression'], 'default': {'mode': 'bool', 'value': true}, 'optional': true},
		{'key': 'has_animation', 'label': '逐字动画', 'codec': 'bool', 'modes': ['bool', 'expression'], 'default': {'mode': 'bool', 'value': true}, 'optional': true},
		{'key': 'has_se', 'label': '打字音效', 'codec': 'bool', 'modes': ['bool', 'expression'], 'default': {'mode': 'bool', 'value': true}, 'optional': true},
		{'key': 'is_dialog_end', 'label': '对话结束标记', 'codec': 'bool', 'modes': ['bool', 'expression'], 'default': {'mode': 'bool', 'value': false}, 'optional': true},
		{'key': 'wait', 'label': '等待打字完成', 'codec': 'bool', 'modes': ['bool', 'expression'], 'default': {'mode': 'bool', 'value': true}, 'optional': true},
		{'key': 'pos', 'label': '起始坐标', 'codec': 'position', 'modes': ['position', 'expression'], 'default': {'mode': 'position', 'value': [0, 0]}},
		{'key': 'offset', 'label': '偏移', 'codec': 'position', 'modes': ['position', 'expression'], 'default': {'mode': 'position', 'value': [0, 0]}, 'optional': true},
	]},
	'clear_type': {'label': '清除打字机文字', 'category': 'typewriter', 'args': [
		{'key': 'tag', 'label': '标签', 'codec': 'text', 'modes': ['text', 'variable', 'constant', 'expression'], 'default': {'mode': 'text', 'value': ''}},
	]},
	'var': {'label': '设置帧局部变量', 'category': 'variables', 'args': [
		{'key': 'name', 'label': '变量名', 'codec': 'var_name', 'modes': ['single_text', 'variable', 'constant', 'expression'], 'default': {'mode': 'single_text', 'value': 'value'}},
		{'key': 'value', 'label': '值', 'codec': 'data', 'modes': ['number', 'text', 'bool', 'variable', 'constant', 'item', 'expression'], 'default': {'mode': 'number', 'value': 0}},
	]},
	'gvar': {'label': '设置全局变量', 'category': 'variables', 'args': [
		{'key': 'name', 'label': '变量名', 'codec': 'var_name', 'modes': ['single_text', 'variable', 'constant', 'expression'], 'default': {'mode': 'single_text', 'value': 'value'}},
		{'key': 'value', 'label': '值', 'codec': 'data', 'modes': ['number', 'text', 'bool', 'variable', 'constant', 'item', 'expression'], 'default': {'mode': 'number', 'value': 0}},
	]},
	'move': {'label': '方向移动', 'category': 'movement', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'direction', 'label': '方向', 'codec': 'direction', 'modes': ['direction', 'expression'], 'default': {'mode': 'direction', 'value': 'up'}},
	]},
	'rand_move': {'label': '随机方向移动', 'category': 'movement', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
	]},
	'tp': {'label': '传送到坐标', 'category': 'movement', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'pos', 'label': '坐标', 'codec': 'position', 'modes': ['position', 'expression'], 'default': {'mode': 'position', 'value': [0, 0]}},
	]},
	'add_move_event': {'label': '添加移动序列步骤', 'category': 'movement', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'event', 'label': '步骤', 'codec': 'move_event', 'modes': ['move_event', 'expression'], 'default': {'mode': 'move_event', 'value': {'command': 'wait', 'args': [20]}}},
	]},
	'loop_move': {'label': '设置移动序列循环', 'category': 'movement', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'enabled', 'label': '循环', 'codec': 'bool', 'modes': ['bool', 'variable', 'constant', 'expression'], 'default': {'mode': 'bool', 'value': true}},
	]},
	'start_move': {'label': '启动移动序列', 'category': 'movement', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
	]},
	'set_visible': {'label': '设置物件可见', 'category': 'items', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'visible', 'label': '可见', 'codec': 'bool', 'modes': ['bool', 'variable', 'constant', 'expression'], 'default': {'mode': 'bool', 'value': true}},
	]},
	'set_opacity': {'label': '设置字面不透明度', 'category': 'items', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'opacity', 'label': '不透明度', 'codec': 'float', 'modes': ['number', 'variable', 'constant', 'expression'], 'default': {'mode': 'number', 'value': 1.0}, 'min': 0.0, 'max': 1.0, 'step': 0.05},
	]},
	'set_color': {'label': '设置字色', 'category': 'items', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'color', 'label': 'RGBA', 'codec': 'color', 'modes': ['color', 'expression'], 'default': {'mode': 'color', 'value': [1.0, 1.0, 1.0, 1.0]}},
	]},
	'set_shader': {'label': '设置着色器', 'category': 'presentation', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'path', 'label': '着色器（空为基础着色）', 'codec': 'resource', 'resource_kind': 'shaders', 'resource_allow_empty': true, 'modes': ['resource', 'text', 'variable', 'constant', 'expression'], 'default': {'mode': 'resource', 'value': ''}},
	]},
	'get_shader': {'label': '获取着色器路径', 'category': 'presentation', 'args': [
		{'key': 'vars', 'label': '写入变量', 'codec': 'var_name', 'modes': ['single_text', 'variable', 'constant', 'expression'], 'default': {'mode': 'single_text', 'value': 'shader_ref'}},
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
	]},
	'set_shader_par': {'label': '设置着色器参数', 'category': 'presentation', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'par', 'label': 'uniform 名', 'codec': 'text', 'modes': ['text', 'variable', 'constant', 'expression'], 'default': {'mode': 'text', 'value': ''}},
		{'key': 'value', 'label': '参数值', 'codec': 'data', 'modes': ['number', 'text', 'bool', 'variable', 'constant', 'expression'], 'default': {'mode': 'number', 'value': 0.0}},
	]},
	'get_shader_par': {'label': '获取着色器参数', 'category': 'presentation', 'args': [
		{'key': 'vars', 'label': '写入变量', 'codec': 'var_name', 'modes': ['single_text', 'variable', 'constant', 'expression'], 'default': {'mode': 'single_text', 'value': 'shader_value'}},
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'par', 'label': 'uniform 名', 'codec': 'text', 'modes': ['text', 'variable', 'constant', 'expression'], 'default': {'mode': 'text', 'value': ''}},
	]},
	'del_item': {'label': '删除物件', 'category': 'items', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
	]},
	'fade_out': {'label': '淡出删除', 'category': 'presentation', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'tick', 'label': 'tick', 'codec': 'int', 'modes': ['number', 'expression', 'variable', 'constant'], 'default': {'mode': 'number', 'value': 20}},
	]},
	'dissolve': {'label': '溶解删除', 'category': 'presentation', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
		{'key': 'tick', 'label': 'tick', 'codec': 'int', 'modes': ['number', 'expression', 'variable', 'constant'], 'default': {'mode': 'number', 'value': 20}},
	]},
	'loop_light': {'label': '开启循环灯', 'category': 'presentation', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
	]},
	'play_se': {'label': '播放音效', 'category': 'presentation', 'args': [
		{'key': 'name', 'label': '音效名称', 'codec': 'text', 'modes': ['text', 'variable', 'constant', 'expression'], 'default': {'mode': 'text', 'value': ''}},
		{'key': 'volume', 'label': '音量倍率', 'codec': 'float', 'modes': ['number', 'variable', 'constant', 'expression'], 'default': {'mode': 'number', 'value': 1.0}, 'min': 0.0, 'max': 4.0, 'step': 0.05},
	]},
	'play_bgm': {'label': '播放 / 切换音乐', 'category': 'presentation', 'args': [
		{'key': 'name', 'label': '音乐名称（空为停止）', 'codec': 'text', 'modes': ['text', 'variable', 'constant', 'expression'], 'default': {'mode': 'text', 'value': ''}},
		{'key': 'db', 'label': '音量 dB', 'codec': 'float', 'modes': ['number', 'variable', 'constant', 'expression'], 'default': {'mode': 'number', 'value': 0.0}, 'min': -80.0, 'max': 12.0, 'step': 0.5, 'optional': true},
	]},
	'event_end_hint': {'label': '叮 · 事件结束提示', 'category': 'presentation', 'args': [
		{'key': 'target', 'label': '目标', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
	]},
	'play_user_se': {'label': '播放外置音效', 'category': 'presentation', 'args': [
		{'key': 'path', 'label': '音效资源 / 路径', 'codec': 'resource', 'resource_kind': 'se', 'modes': ['resource', 'text', 'variable', 'constant', 'expression'], 'default': {'mode': 'resource', 'value': ''}},
		{'key': 'db', 'label': '音量 dB', 'codec': 'float', 'modes': ['number', 'variable', 'constant', 'expression'], 'default': {'mode': 'number', 'value': 0.0}, 'min': -80.0, 'max': 12.0, 'step': 0.5, 'optional': true},
	]},
	'play_user_bgm': {'label': '播放外置音乐', 'category': 'presentation', 'args': [
		{'key': 'path', 'label': '音乐资源 / 路径', 'codec': 'resource', 'resource_kind': 'bgm', 'resource_allow_empty': true, 'modes': ['resource', 'text', 'variable', 'constant', 'expression'], 'default': {'mode': 'resource', 'value': ''}},
		{'key': 'db', 'label': '音量 dB', 'codec': 'float', 'modes': ['number', 'variable', 'constant', 'expression'], 'default': {'mode': 'number', 'value': 0.0}, 'min': -80.0, 'max': 12.0, 'step': 0.5, 'optional': true},
	]},
	'play_user_animation': {'label': '播放外置动画', 'category': 'presentation', 'args': [
		{'key': 'path', 'label': '动画资源 / 路径', 'codec': 'resource', 'resource_kind': 'animations', 'modes': ['resource', 'text', 'variable', 'constant', 'expression'], 'default': {'mode': 'resource', 'value': ''}},
		{'key': 'size', 'label': '大小（宽 / 高，单位格）', 'codec': 'position', 'modes': ['position', 'expression'], 'default': {'mode': 'position', 'value': [1.0, 1.0]}, 'position_default': [1.0, 1.0], 'prefixes': ['宽 ', '高 '], 'integer': false, 'min': 0.01, 'max': 9999.0, 'step': 0.5, 'optional': true},
		{'key': 'pos', 'label': '位置（缺省为玩家所在格）', 'codec': 'position', 'modes': ['position', 'expression'], 'default': {'mode': 'expression', 'value': 'null'}, 'optional': true},
		{'key': 'rotation_deg', 'label': '旋转角度', 'codec': 'float', 'modes': ['number', 'variable', 'constant', 'expression'], 'default': {'mode': 'number', 'value': 0.0}, 'min': -3600.0, 'max': 3600.0, 'step': 15.0, 'optional': true},
		{'key': 'fps', 'label': '帧率 fps', 'codec': 'float', 'modes': ['number', 'variable', 'constant', 'expression'], 'default': {'mode': 'number', 'value': 8.0}, 'min': 0.1, 'max': 240.0, 'step': 1.0, 'optional': true},
		{'key': 'loop', 'label': '循环播放', 'codec': 'bool', 'modes': ['bool', 'variable', 'constant', 'expression'], 'default': {'mode': 'bool', 'value': false}, 'optional': true},
	]},
	'single_process': {'label': '陷入单进程', 'category': 'advanced', 'args': [
		{'key': 'target', 'label': '目标物件', 'codec': 'item', 'modes': ['item', 'expression'], 'default': {'mode': 'item', 'value': '&self'}},
	]},
	'stop_single_process': {'label': '停止单进程', 'category': 'advanced', 'args': []},
}
const ALIASES: Dictionary = {
	'等待': 'wait', '调用': 'call', '打印': 'print', '打字机': 'type', '清除打字机': 'clear_type',
	'变量': 'var', '全局变量': 'gvar', '移动': 'move', '随机移动': 'rand_move', '传送器': 'tp',
	'添加移动事件': 'add_move_event', '循环移动序列': 'loop_move', '启动移动序列': 'start_move',
	'设置可见属性': 'set_visible', '设置不透明度': 'set_opacity', '设置颜色属性': 'set_color',
	'设置着色器': 'set_shader', '获取着色器': 'get_shader',
	'设置着色器参数': 'set_shader_par', '获取着色器参数': 'get_shader_par',
	'删除物件': 'del_item', '淡出删除': 'fade_out', '溶解删除': 'dissolve', '循环灯': 'loop_light',
	'播放音效': 'play_se', '播放音乐': 'play_bgm', '返回': 'return', '叮': 'event_end_hint',
	'播放外置音效': 'play_user_se', '播放外置音乐': 'play_user_bgm', '播放外置动画': 'play_user_animation',
	'陷入单进程': 'single_process', '停止单进程': 'stop_single_process',
}
const ASM_BEGIN := '# <wgr:asm:v1>'
const ASM_END := '# </wgr:asm:v1>'
const DRAFT_PREFIX := '# <wgr:draft:v1>'
const FORBIDDEN_ASM_OPS: Array[String] = [
	'return', 'ret', 'jmp', 'if_jmp', 'call_jmp', 'if_then', 'else', 'while', 'for', 'func', 'break', 'continue', 'end',
	'返回', '函数返回', '跳转', '如果则跳转', '调用跳转', '如果', '否则', '条件循环', '为计数循环', '定义函数', '跳出', '重来', '结束',
]

static func command_label(op: String) -> String:
	return '内联汇编' if op == 'asm' else str(COMMANDS.get(op, {}).get('label', op))

## 一行读懂一个积木：折叠态直接显示在块头，只保留关键参数，目标为自己时省略。
static func summarize_block(block: Dictionary) -> String:
	if str(block.get('kind', 'cmd')) == 'asm':
		var count := 0
		for line in str(block.get('source', '')).split('\n'):
			if not line.strip_edges().is_empty():
				count += 1
		return '内联汇编 · %d 行' % count
	var op := str(block.get('op', ''))
	var label := command_label(op)
	var specs: Array = COMMANDS.get(op, {}).get('args', [])
	var args: Array = block.get('args', [])
	var values := {}
	for i in specs.size():
		var s: Dictionary = specs[i]
		values[str(s.get('key', ''))] = args[i] if i < args.size() else s.get('default', {'mode': 'expression', 'value': ''})
	var target := _summary_target(values.get('target', {}))
	match op:
		'wait':
			return '%s %s tick' % [label, _summary_value(values.get('tick', {}))]
		'type':
			return '%s %s' % [label, _summary_text(values.get('text', {}))]
		'clear_type':
			var tag := _summary_value(values.get('tag', {}))
			return label if tag.is_empty() else '%s %s' % [label, tag]
		'var', 'gvar':
			return '%s %s = %s' % [label, _summary_value(values.get('name', {})), _summary_value(values.get('value', {}))]
		'print':
			return '%s %s' % [label, _summary_value(values.get('text', {}))]
		'call':
			return '%s %s' % [label, _summary_value(values.get('target', {}))]
		'move':
			return _with_target(label, target, _summary_value(values.get('direction', {})))
		'tp':
			return _with_target(label, target, _summary_value(values.get('pos', {})))
		'add_move_event':
			return _with_target(label, target, _summary_value(values.get('event', {})))
		'loop_move':
			return _with_target(label, target, _summary_value(values.get('enabled', {})))
		'set_visible':
			return _with_target(label, target, _summary_value(values.get('visible', {})))
		'set_opacity':
			return _with_target(label, target, _summary_value(values.get('opacity', {})))
		'set_color':
			return _with_target(label, target, _summary_value(values.get('color', {})))
		'set_shader':
			var shader := _summary_value(values.get('path', {}))
			return _with_target(label, target, '基础着色' if shader.is_empty() else shader)
		'get_shader':
			return _with_target(label, target, '→ ' + _summary_value(values.get('vars', {})))
		'set_shader_par':
			return _with_target(label, target, '%s = %s' % [_summary_value(values.get('par', {})), _summary_value(values.get('value', {}))])
		'get_shader_par':
			return _with_target(label, target, '%s → %s' % [_summary_value(values.get('par', {})), _summary_value(values.get('vars', {}))])
		'fade_out', 'dissolve':
			return _with_target(label, target, _summary_value(values.get('tick', {})) + ' tick')
		'play_se', 'play_user_se':
			return '%s %s' % [label, _summary_value(values.get('name', values.get('path', {})))]
		'play_bgm', 'play_user_bgm':
			var bgm := _summary_value(values.get('name', values.get('path', {})))
			return '%s %s' % [label, '停止' if bgm.is_empty() else bgm]
		'play_user_animation':
			return '%s %s' % [label, _summary_value(values.get('path', {}))]
		_:
			return _with_target(label, target, '')

static func _with_target(label: String, target: String, main: String) -> String:
	return (label + ' ' + target + main).strip_edges()

static func _summary_target(argument) -> String:
	if not (argument is Dictionary):
		return ''
	if str(argument.get('mode', '')) == 'item' and str(argument.get('value', '')) == '&self':
		return ''
	var text := _summary_value(argument)
	return '' if text.is_empty() else text + ' '

static func _summary_text(argument) -> String:
	if not (argument is Dictionary):
		return ''
	if str(argument.get('mode', '')) in ['text', 'multiline', 'single_text']:
		return '「%s」' % _clip(str(argument.get('value', '')).split('\n')[0])
	return _summary_value(argument)

static func _clip(text: String, limit: int = 12) -> String:
	return text if text.length() <= limit else text.substr(0, limit) + '…'

static func _summary_value(argument) -> String:
	if not (argument is Dictionary):
		return _clip(str(argument))
	var mode := str(argument.get('mode', ''))
	var value = argument.get('value')
	match mode:
		'item':
			return '自己' if str(value) == '&self' else str(value).trim_prefix('&')
		'direction':
			var d := str(DIRECTION_LABELS.get(str(value), str(value)))
			return d.substr(d.length() - 1) if d.length() > 1 else d
		'bool':
			return '开' if bool(value) else '关'
		'number':
			return _summary_number(value)
		'position':
			if value is Array and (value as Array).size() >= 2:
				return '(%s,%s)' % [_summary_number(value[0]), _summary_number(value[1])]
			return '(?,?)'
		'color':
			return 'RGBA'
		'move_event':
			if value is Dictionary:
				var event_args: Array = value.get('args', [])
				match str(value.get('command', '')):
					'wait':
						return '等待 %s' % (_summary_number(event_args[0]) if not event_args.is_empty() else '20')
					'move':
						return '移' + _summary_value({'mode': 'direction', 'value': event_args[0] if not event_args.is_empty() else 'up'})
					'rand_move':
						return '随机移动'
			return '步骤'
		'json_array':
			return '' if value == null else _clip(JSON.stringify(value))
		'text', 'multiline', 'single_text', 'resource':
			return _clip(str(value).split('\n')[0])
	return _clip(str(value))

static func _summary_number(value) -> String:
	if value is float and is_equal_approx(value, roundf(value)):
		return str(int(value))
	return str(value)

static func default_block(op: String) -> Dictionary:
	if op == 'asm':
		return {'kind': 'asm', 'source': ''}
	var block := {'kind': 'cmd', 'op': op, 'args': []}
	if not COMMANDS.has(op):
		return block
	for arg_spec in COMMANDS[op]['args']:
		block['args'].append((arg_spec['default'] as Dictionary).duplicate(true))
	return block

static func default_move_event(command: String) -> Dictionary:
	match command:
		'move': return {'command': 'move', 'args': ['up']}
		'rand_move': return {'command': 'rand_move', 'args': []}
		_: return {'command': 'wait', 'args': [20]}

static func serialize(document: Dictionary) -> String:
	var triggers: Array = document.get('triggers', [])
	var blocks: Array = document.get('blocks', [])
	if triggers.is_empty():
		if blocks.is_empty():
			return ''
		var enabled_source := serialize({'triggers': ['on_call'], 'blocks': blocks})
		var draft := JSON.stringify({'version': 1, 'source': enabled_source}).to_utf8_buffer()
		return DRAFT_PREFIX + Marshalls.raw_to_base64(draft)
	var lines: Array[String] = []
	for trigger in TRIGGERS:
		if not triggers.has(trigger):
			continue
		if not lines.is_empty():
			lines.append('')
		lines.append(trigger + ':')
		_append_block_lines(lines, blocks)
		lines.append('\treturn')
	return '\n'.join(lines)

static func _append_block_lines(lines: Array[String], blocks: Array) -> void:
	for block in blocks:
		if str(block.get('kind', 'cmd')) == 'asm':
			lines.append('\t' + ASM_BEGIN)
			var source := str(block.get('source', '')).replace('\r\n', '\n').replace('\r', '\n')
			for source_line in source.split('\n', true):
				lines.append('\t' + source_line)
			lines.append('\t' + ASM_END)
			continue
		var op := str(block.get('op', ''))
		if not COMMANDS.has(op):
			continue
		var values: Array = block.get('args', [])
		var specs: Array = COMMANDS[op]['args']
		if op == 'type':
			lines.append('\ttype ' + _format_type_args(values, specs))
			continue
		var raw_args: Array[String] = []
		var last_argument := -1
		for i in specs.size():
			var argument: Dictionary = values[i] if i < values.size() else specs[i]['default']
			if not bool(specs[i].get('optional', false)) or not _optional_empty(specs[i], argument):
				last_argument = i
		# 可选参数是位置参数：中间缺省值必须保留，只能省略末尾连续缺省项。
		for i in range(last_argument + 1):
			var argument: Dictionary = values[i] if i < values.size() else specs[i]['default']
			raw_args.append(_format_argument(specs[i], argument))
		var line := '\t' + op
		if not raw_args.is_empty():
			line += ' ' + ', '.join(raw_args)
		lines.append(line)

## 打字机参数是一个 JSON 对象；只输出与默认值不同的可选字段，保持简单指令干净。
static func _format_type_args(values: Array, specs: Array) -> String:
	var parts: Array[String] = []
	for i in specs.size():
		var arg: Dictionary = values[i] if i < values.size() else (specs[i]['default'] as Dictionary)
		if _optional_empty(specs[i], arg):
			continue
		var key := str(specs[i]['key'])
		var rendered := ''
		if str(specs[i]['codec']) == 'type_text':
			rendered = _format_data(str(arg.get('mode', 'multiline')), arg.get('value'), 'data')
		elif key == 'tags' and str(arg.get('mode', 'text')) != 'macro':
			if str(arg.get('mode', 'text')) == 'text':
				var arr: Array = []
				for part in str(arg.get('value', '')).split(',', false):
					var word := part.strip_edges()
					if word != '':
						arr.append(word)
				rendered = JSON.stringify(arr)
			else:
				rendered = str(arg.get('value', '[]'))
		else:
			rendered = _format_argument(specs[i], arg)
		parts.append(JSON.stringify(key) + ':' + rendered)
	return '{' + ','.join(parts) + '}'

static func parse(source: String, expected_trigger: String = '', allowed_ops: Array = [], profile: String = '', single: bool = false, allow_asm: bool = true, context: Dictionary = {}) -> Dictionary:
	var empty_triggers: Array = [expected_trigger] if TRIGGERS.has(expected_trigger) else []
	if source.strip_edges().is_empty():
		return {'ok': true, 'triggers': empty_triggers, 'blocks': [], 'error': ''}
	var normalized := source.replace('\r\n', '\n').replace('\r', '\n')
	if normalized.strip_edges().begins_with(DRAFT_PREFIX):
		return _parse_draft(normalized, expected_trigger, allowed_ops, profile, single, allow_asm, context)
	var segments: Array = []
	var current := {}
	for raw_line in normalized.split('\n', true):
		var line := raw_line.strip_edges()
		if line.is_empty():
			if not current.is_empty():
				(current['lines'] as Array).append(raw_line)
			continue
		if _is_event_header(line):
			if not current.is_empty():
				segments.append(current)
			var trigger := line.substr(0, line.length() - 1)
			current = {'trigger': trigger, 'lines': []}
			continue
		if current.is_empty():
			return _parse_error('指令前必须有独占一行的事件头，例如 on_call:')
		(current['lines'] as Array).append(raw_line)
	if not current.is_empty():
		segments.append(current)
	if segments.is_empty():
		return _parse_error('源码缺少可识别的事件头')
	var triggers: Array = []
	var shared_blocks: Array = []
	for i in segments.size():
		var segment: Dictionary = segments[i]
		var trigger := str(segment['trigger'])
		if not TRIGGERS.has(trigger):
			return _parse_error('包含四种基础触发之外的事件段：' + trigger)
		if not expected_trigger.is_empty() and trigger != expected_trigger:
			return _parse_error('此预设的触发方式固定为 ' + str(TRIGGER_LABELS.get(expected_trigger, expected_trigger)))
		if not expected_trigger.is_empty() and segments.size() != 1:
			return _parse_error('此专用行为卡只能保留一个触发段')
		if triggers.has(trigger):
			return _parse_error('同一触发不能重复出现：' + trigger)
		var parsed := _parse_segment(segment['lines'], i == segments.size() - 1, allowed_ops, profile, single, allow_asm, context)
		if not bool(parsed.get('ok', false)):
			return parsed
		if i == 0:
			shared_blocks = parsed['blocks']
		elif shared_blocks != parsed['blocks']:
			return _parse_error('不同触发包含不同行为；请改用汇编物件分别编辑，原代码尚未修改')
		triggers.append(trigger)
	triggers.sort_custom(func(a, b): return TRIGGERS.find(a) < TRIGGERS.find(b))
	return {'ok': true, 'triggers': triggers, 'blocks': shared_blocks, 'error': ''}

static func _parse_segment(lines: Array, is_last: bool, allowed_ops: Array, profile: String, single: bool, allow_asm: bool, context: Dictionary) -> Dictionary:
	var blocks: Array = []
	var explicit_return := false
	var index := 0
	while index < lines.size():
		var raw_line := str(lines[index])
		var line := raw_line.strip_edges()
		index += 1
		if line.is_empty():
			continue
		if line == ASM_BEGIN:
			if not allow_asm:
				return _parse_error('此专用行为卡不允许内联汇编')
			var source_lines: Array[String] = []
			var closed := false
			while index < lines.size():
				var asm_line := str(lines[index])
				index += 1
				if asm_line.strip_edges() == ASM_END:
					closed = true
					break
				if not asm_line.begins_with('\t'):
					return _parse_error('内联汇编标记中的每行必须保留一个事件缩进')
				source_lines.append(asm_line.substr(1))
			if not closed:
				return _parse_error('内联汇编缺少精确结束标记')
			var source := '\n'.join(source_lines)
			var valid := validate_assembly(source)
			if not bool(valid.get('ok', false)):
				return _parse_error(str(valid.get('error', '内联汇编不受支持')))
			blocks.append({'kind': 'asm', 'source': source})
			continue
		if line == ASM_END:
			return _parse_error('内联汇编结束标记没有对应的开始标记')
		if _has_comment(line):
			return _parse_error('普通积木区含注释，无法完整保留；请使用内联汇编或汇编物件')
		var split := _split_operation(line)
		var op := canonical_op(str(split['op']))
		if op == 'return':
			if not str(split['args']).is_empty():
				return _parse_error('积木事件只支持无参数 return')
			explicit_return = true
			for rest in lines.slice(index):
				if not str(rest).strip_edges().is_empty():
					return _parse_error('return 之后仍有指令，积木无法保留其执行顺序')
			break
		if not COMMANDS.has(op):
			return _parse_error('包含积木不支持的指令或控制块：' + str(split['op']))
		if not allowed_ops.is_empty() and not allowed_ops.has(op):
			return _parse_error('该指令不属于此专用行为卡：' + op)
		if single and not blocks.is_empty():
			return _parse_error('此专用行为卡只能完整表示一条指令')
		var raw_args = _split_arguments(str(split['args']))
		if raw_args == null:
			return _parse_error('参数括号、引号或逗号无法严格解析：' + line)
		var specs: Array = COMMANDS[op]['args']
		var values: Array = []
		if op == 'type':
			var typed := _parse_type_args(raw_args, context)
			if not bool(typed.get('ok', false)):
				return _parse_error('打字机参数无法被积木完整保留：' + str(typed.get('error', '')))
			values = typed['values']
		else:
			var required := specs.size()
			while required > 0 and bool(specs[required - 1].get('optional', false)):
				required -= 1
			if raw_args.size() < required or raw_args.size() > specs.size():
				return _parse_error('指令参数数量不符：' + op)
			for arg_index in specs.size():
				if arg_index >= raw_args.size():
					values.append((specs[arg_index]['default'] as Dictionary).duplicate(true))
					continue
				var parsed := _parse_argument(specs[arg_index], str(raw_args[arg_index]), context)
				if not bool(parsed.get('ok', false)):
					return _parse_error('%s 的「%s」参数不受积木支持' % [op, str(specs[arg_index]['label'])])
				values.append(parsed['argument'])
		if op in ['var', 'gvar'] and not _profile_accepts(profile, values[1]):
			return _parse_error('变量初始值不符合此专用行为卡的类型')
		blocks.append({'kind': 'cmd', 'op': op, 'args': values})
	if not is_last and not explicit_return:
		return _parse_error('多个触发段之间缺少 return；为防止串段执行，原代码已只读保护')
	return {'ok': true, 'blocks': blocks, 'error': ''}

static func _parse_draft(source: String, expected_trigger: String, allowed_ops: Array, profile: String, single: bool, allow_asm: bool, context: Dictionary) -> Dictionary:
	if source.contains('\n') or not expected_trigger.is_empty():
		return _parse_error('禁用积木草稿格式无效，或专用行为卡不能取消固定触发')
	var payload := source.strip_edges().substr(DRAFT_PREFIX.length())
	var decoded = _json_parse(Marshalls.base64_to_raw(payload).get_string_from_utf8())
	if not decoded is Dictionary or int(decoded.get('version', 0)) != 1 or not decoded.get('source') is String:
		return _parse_error('禁用积木草稿无法解析，原代码尚未修改')
	var parsed := parse(str(decoded['source']), '', allowed_ops, profile, single, allow_asm, context)
	if not bool(parsed.get('ok', false)) or parsed.get('triggers', []) != ['on_call']:
		return _parse_error('禁用积木草稿包含无效或不受支持的源码')
	return {'ok': true, 'triggers': [], 'blocks': (parsed['blocks'] as Array).duplicate(true), 'error': ''}

static func validate_assembly(source: String) -> Dictionary:
	for raw_line in source.replace('\r\n', '\n').replace('\r', '\n').split('\n', true):
		var line := raw_line.strip_edges()
		if line.is_empty() or line.begins_with('#'):
			if line == ASM_BEGIN or line == ASM_END or line.begins_with(DRAFT_PREFIX):
				return {'ok': false, 'error': '内联源码不能包含编辑器保留标记'}
			continue
		if _is_event_header(line):
			return {'ok': false, 'error': '内联汇编不能声明事件头或函数标签'}
		var op := str(_split_operation(line)['op'])
		if FORBIDDEN_ASM_OPS.has(op):
			return {'ok': false, 'error': '内联汇编禁止跳转、函数、控制伪指令和 return：' + op}
	return {'ok': true, 'error': ''}

static func canonical_op(op: String) -> String:
	return str(ALIASES.get(op, op))

static func _profile_accepts(profile: String, argument: Dictionary) -> bool:
	var mode := str(argument.get('mode', ''))
	var value = argument.get('value')
	match profile:
		'number': return mode == 'number' and (value is int or value is float)
		'bool': return mode == 'bool' and value is bool
		_: return true

static func _parse_argument(spec: Dictionary, raw: String, context: Dictionary) -> Dictionary:
	var text := raw.strip_edges()
	if text.is_empty():
		return {'ok': false}
	var macro_name := _macro_reference(text, context)
	if not macro_name.is_empty():
		return _argument('macro', macro_name)
	var codec := str(spec['codec'])
	var modes: Array = spec['modes']
	if codec == 'type_text':
		var inner := _extract_text_field(text)
		if inner.is_empty():
			return {'ok': false}
		var parsed := _parse_data(inner, modes, context)
		if bool(parsed.get('ok', false)):
			var default_mode := str((spec['default'] as Dictionary).get('mode', ''))
			var actual_mode := str(parsed['argument'].get('mode', ''))
			if default_mode in ['text', 'multiline'] and actual_mode in ['text', 'multiline']:
				parsed['argument']['mode'] = default_mode
		return parsed
	if codec == 'resource':
		var resource_value = _json_parse(text)
		if resource_value is String and modes.has('resource') and _resource_exists(
				str(resource_value), context, str(spec.get('resource_kind', '')), bool(spec.get('resource_allow_empty', false))):
			return _argument('resource', str(resource_value))
		return _parse_data(text, modes, context, 'text')
	if codec in ['data', 'text', 'bool', 'int', 'float', 'item']:
		return _parse_data(text, modes, context, codec)
	if codec == 'var_name':
		if text.contains(' ') or text.contains('\t'):
			return {'ok': false}
		var bound := _binding_mode(text, modes, context)
		if not bound.is_empty():
			return _argument(bound, text)
		if modes.has('single_text'):
			return _argument('single_text', text)
		return _argument('expression', text) if modes.has('expression') else {'ok': false}
	if codec == 'direction':
		var direction = _json_parse(text)
		if direction is String and DIRECTIONS.has(direction) and modes.has('direction'):
			return _argument('direction', direction)
	elif codec == 'json_array':
		var array = _json_parse(text)
		if array is Array and modes.has('json_array'):
			return _argument('json_array', array)
	elif codec == 'move_event':
		var event := _parse_move_event(text)
		if not event.is_empty() and modes.has('move_event'):
			return _argument('move_event', event)
	elif codec == 'position':
		var pos = _json_parse(text)
		if pos is Array and pos.size() == 2 and _is_number(pos[0]) and _is_number(pos[1]) and modes.has('position'):
			var value := [int(pos[0]), int(pos[1])] if bool(spec.get('integer', true)) else [float(pos[0]), float(pos[1])]
			return _argument('position', value)
	elif codec == 'color':
		var color = _json_parse(text)
		if color is Array and color.size() >= 1 and color.size() <= 4 and modes.has('color'):
			for component in color:
				if not _is_number(component):
					return {'ok': false}
			return _argument('color', color)
	return _argument('expression', text) if modes.has('expression') else {'ok': false}

static func _parse_data(text: String, modes: Array, context: Dictionary, codec: String = 'data') -> Dictionary:
	var macro_name := _macro_reference(text, context)
	if not macro_name.is_empty():
		return _argument('macro', macro_name)
	if modes.has('bool') and text in ['true', 'false']:
		return _argument('bool', text == 'true')
	if modes.has('number') and codec != 'text':
		if (codec == 'int' and text.is_valid_int()) or (codec != 'int' and text.is_valid_float()):
			var number: Variant = float(text) if codec == 'float' or not text.is_valid_int() else int(text)
			return _argument('number', number)
	if codec != 'int' and codec != 'float' and codec != 'bool' and codec != 'item':
		var literal = _json_parse(text)
		if literal is String:
			if literal.contains('\n') and modes.has('multiline'):
				return _argument('multiline', literal)
			if modes.has('text'):
				return _argument('text', literal)
			if modes.has('multiline'):
				return _argument('multiline', literal)
	if modes.has('item') and _valid_item_reference(text) and _item_exists(text, context):
		return _argument('item', text)
	var bound := _binding_mode(text, modes, context)
	if not bound.is_empty():
		return _argument(bound, text)
	if codec == 'item' and _valid_item_reference(text) and not context.has('items'):
		return _argument('item', text)
	return _argument('expression', text) if modes.has('expression') else {'ok': false}

static func _resource_exists(value: String, context: Dictionary, kind: String, allow_empty: bool) -> bool:
	if value.is_empty():
		return allow_empty
	var resources: Dictionary = context.get('resources', {})
	for entry in resources.get(kind, []):
		if str(entry.get('path', '')) == value:
			return true
	return false

static func _argument(mode: String, value: Variant) -> Dictionary:
	return {'ok': true, 'argument': {'mode': mode, 'value': value}}

## 宏不是内核表达式；只在自定义预设上下文里把完整 ${名称} 识别为宏求值。
static func _macro_reference(text: String, context: Dictionary) -> String:
	if text.length() < 4 or not text.begins_with('${') or not text.ends_with('}'):
		return ''
	var name := text.substr(2, text.length() - 3).strip_edges()
	for macro in context.get('custom_macros', []):
		if str(macro.get('name', '')) == name and not name.is_empty():
			return name
	return ''

static func _macro_source(value: Variant) -> String:
	return '${' + str(value) + '}'

static func _binding_mode(text: String, modes: Array, context: Dictionary) -> String:
	for binding in context.get('bindings', []):
		if str(binding.get('name', '')) == text and not bool(binding.get('ambiguous', false)):
			var kind := str(binding.get('kind', 'variable'))
			if modes.has(kind):
				return kind
	return ''

static func _item_exists(reference: String, context: Dictionary) -> bool:
	if reference == '&self' or not context.has('items'):
		return true
	for item in context.get('items', []):
		if '&' + str(item.get('name', '')) == reference:
			return true
	return false

static func _valid_item_reference(text: String) -> bool:
	return text.begins_with('&') and text.length() > 1 and not text.contains(' ') and not text.contains('\t')

static func _format_argument(spec: Dictionary, argument: Dictionary) -> String:
	var codec := str(spec['codec'])
	var mode := str(argument.get('mode', 'expression'))
	var value = argument.get('value')
	if codec == 'type_text':
		return '{"text":' + _format_data(mode, value, 'data') + '}'
	if mode == 'macro':
		return _macro_source(value)
	if codec == 'var_name':
		return str(value)
	if codec == 'direction' and mode == 'direction':
		return JSON.stringify(str(value))
	if codec == 'json_array' and mode == 'json_array':
		return JSON.stringify(value if value is Array else [])
	if codec == 'move_event' and mode == 'move_event':
		return JSON.stringify(value if value is Dictionary else default_move_event('wait'))
	if codec == 'position' and mode == 'position':
		return JSON.stringify(value if value is Array else [0, 0])
	if codec == 'color' and mode == 'color':
		return JSON.stringify(value if value is Array else [1.0, 1.0, 1.0, 1.0])
	return _format_data(mode, value, codec)

static func _format_data(mode: String, value: Variant, codec: String) -> String:
	match mode:
		'number':
			if codec == 'int': return str(int(value))
			if codec == 'float': return str(float(value))
			return str(value)
		'text', 'multiline', 'resource': return JSON.stringify(str(value))
		'bool': return 'true' if bool(value) else 'false'
		'item', 'variable', 'constant', 'expression', 'single_text': return str(value)
		'macro': return _macro_source(value)
	return str(value)

static func _optional_empty(spec: Dictionary, argument: Dictionary) -> bool:
	if not bool(spec.get('optional', false)):
		return false
	var value = argument.get('value')
	if value == null:
		return true
	var mode := str(argument.get('mode', ''))
	if mode == 'expression' and str(value).strip_edges().is_empty():
		return true
	if spec.has('default'):
		var def: Dictionary = spec['default']
		if str(def.get('mode', '')) == mode and _values_equal(def.get('value'), value):
			return true
	return false

static func _values_equal(a, b) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	if a is Array and b is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in (a as Array).size():
			if not _values_equal((a as Array)[i], (b as Array)[i]):
				return false
		return true
	if a is Dictionary and b is Dictionary:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for k in a:
			if not (b as Dictionary).has(k) or not _values_equal(a[k], b[k]):
				return false
		return true
	return a == b

## 解析 type 的 JSON 对象参数。未知字段原样拒绝，避免静默丢失内核参数。
static func _parse_type_args(raw_args: Array, context: Dictionary) -> Dictionary:
	if raw_args.size() != 1:
		return {'ok': false, 'error': '打字机只接受一个 JSON 对象参数'}
	var text := str(raw_args[0]).strip_edges()
	if not text.begins_with('{') or not text.ends_with('}'):
		return {'ok': false, 'error': '参数不是 JSON 对象'}
	var body := text.substr(1, text.length() - 2).strip_edges()
	var specs: Array = COMMANDS['type']['args']
	var values: Array = []
	for spec in specs:
		values.append((spec['default'] as Dictionary).duplicate(true))
	if body.is_empty():
		return {'ok': false, 'error': '缺少 text 字段'}
	var parts = _split_arguments(body)
	if parts == null:
		return {'ok': false, 'error': '对象字段无法拆分'}
	for part in parts:
		var colon := _top_level_colon(str(part))
		if colon < 0:
			return {'ok': false, 'error': '字段缺少冒号'}
		var key = _json_parse(str(part).substr(0, colon).strip_edges())
		if not (key is String):
			return {'ok': false, 'error': '字段名不是字符串'}
		var key_name := 'text' if str(key) == 'texts' else str(key)
		var raw := str(part).substr(colon + 1).strip_edges()
		var index := -1
		for i in specs.size():
			if str(specs[i]['key']) == key_name:
				index = i
				break
		if index < 0:
			return {'ok': false, 'error': '暂不支持的字段：' + str(key)}
		match key_name:
			'text':
				var parsed := _parse_data(raw, ['multiline', 'text', 'variable', 'constant', 'expression'], context)
				if not bool(parsed.get('ok', false)):
					return {'ok': false, 'error': 'text 不是字符串或表达式'}
				if str(parsed['argument'].get('mode', '')) in ['text', 'multiline']:
					parsed['argument']['mode'] = 'multiline'
				values[index] = parsed['argument']
			'tags':
				if raw.begins_with('['):
					var arr = _json_parse(raw)
					if not (arr is Array):
						return {'ok': false, 'error': 'tags 必须是数组'}
					var words: Array[String] = []
					for word in arr:
						words.append(str(word))
					values[index] = {'mode': 'text', 'value': ','.join(words)}
					continue
				var parsed := _parse_argument(specs[index], raw, context)
				if not bool(parsed.get('ok', false)):
					return {'ok': false, 'error': 'tags 不受积木支持'}
				values[index] = parsed['argument']
			_:
				# 与其余积木共用求值器解析，确保 ${宏}、变量和表达式序列化后还能回读。
				var parsed := _parse_argument(specs[index], raw, context)
				if not bool(parsed.get('ok', false)):
					return {'ok': false, 'error': key + ' 参数不受积木支持'}
				values[index] = parsed['argument']
	return {'ok': true, 'values': values}

static func _extract_text_field(text: String) -> String:
	if not text.begins_with('{') or not text.ends_with('}'):
		return ''
	var body := text.substr(1, text.length() - 2).strip_edges()
	var colon := _top_level_colon(body)
	if colon < 0:
		return ''
	var key = _json_parse(body.substr(0, colon).strip_edges())
	if key != 'text':
		return ''
	var value := body.substr(colon + 1).strip_edges()
	if value.is_empty() or not _split_arguments(value) is Array or (_split_arguments(value) as Array).size() != 1:
		return ''
	return value

static func _top_level_colon(text: String) -> int:
	var quote := ''
	var escaped := false
	var depth := 0
	for i in text.length():
		var ch := text[i]
		if escaped:
			escaped = false
			continue
		if not quote.is_empty():
			if ch == '\\': escaped = true
			elif ch == quote: quote = ''
			continue
		if ch == '"' or ch == "'": quote = ch
		elif ch in ['(', '[', '{']: depth += 1
		elif ch in [')', ']', '}']: depth -= 1
		elif ch == ':' and depth == 0: return i
	return -1

static func _parse_move_event(text: String) -> Dictionary:
	var value = _json_parse(text)
	if not value is Dictionary or value.size() != 2 or not value.has('command') or not value.has('args') or not value['args'] is Array:
		return {}
	var command := str(value['command'])
	var args: Array = value['args']
	match command:
		'wait':
			if args.size() == 1 and _is_number(args[0]) and float(args[0]) == floorf(float(args[0])):
				return {'command': 'wait', 'args': [int(args[0])]}
		'move':
			if args.size() == 1 and args[0] is String and DIRECTIONS.has(args[0]):
				return {'command': 'move', 'args': [str(args[0])]}
		'rand_move':
			if args.is_empty(): return {'command': 'rand_move', 'args': []}
	return {}

static func _json_parse(text: String) -> Variant:
	# JSON 只认双引号；内核数据是 Python repr（单引号），交给宽松解析兜底。
	# 这样 {'text': '你好'} 这类写法也能识别为字面量。
	return VariantLenientParser.parse(text)

static func _is_number(value: Variant) -> bool:
	return value is int or value is float

static func _is_event_header(line: String) -> bool:
	return line.ends_with(':') and not line.contains(' ') and not line.contains('\t')

static func _split_operation(line: String) -> Dictionary:
	for i in line.length():
		if line[i] == ' ' or line[i] == '\t':
			return {'op': line.substr(0, i), 'args': line.substr(i + 1).strip_edges()}
	return {'op': line, 'args': ''}

static func _parse_error(message: String) -> Dictionary:
	return {'ok': false, 'triggers': [], 'blocks': [], 'error': message}

static func _has_comment(line: String) -> bool:
	var quote := ''
	var escaped := false
	for i in line.length():
		var ch := line[i]
		if escaped:
			escaped = false
			continue
		if not quote.is_empty():
			if ch == '\\': escaped = true
			elif ch == quote: quote = ''
			continue
		if ch == '"' or ch == "'": quote = ch
		elif ch == '#': return true
	return false

static func _split_arguments(text: String) -> Variant:
	var args: Array = []
	if text.strip_edges().is_empty(): return args
	var buffer := ''
	var quote := ''
	var escaped := false
	var depth := 0
	for i in text.length():
		var ch := text[i]
		if escaped:
			buffer += ch
			escaped = false
			continue
		if not quote.is_empty():
			buffer += ch
			if ch == '\\': escaped = true
			elif ch == quote: quote = ''
			continue
		if ch == '"' or ch == "'":
			quote = ch
			buffer += ch
			continue
		if ch in ['(', '[', '{']: depth += 1
		elif ch in [')', ']', '}']:
			depth -= 1
			if depth < 0: return null
		if ch == ',' and depth == 0:
			if buffer.strip_edges().is_empty(): return null
			args.append(buffer.strip_edges())
			buffer = ''
		else:
			buffer += ch
	if not quote.is_empty() or depth != 0 or buffer.strip_edges().is_empty(): return null
	args.append(buffer.strip_edges())
	return args
