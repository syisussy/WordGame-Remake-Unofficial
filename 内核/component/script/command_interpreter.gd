class_name CommandInterpreter
extends Node

var schedule: Array[Dictionary] = []
var anonymous_schedule: Array[Dictionary] = []

var _init_mode: bool = true

func include_schedule(object: Item) -> bool:
	for node in schedule:
		if node['object'] == object:
			return true
	return false


## on_exit：这一帧整帧结束（正常跑完 / 出错被作废）时回调，用于 on_kill
## 这类「脚本跑完才允许继续」的延迟操作；不需要就留 null
func append(object: Item, start_pc: int, delay: int, on_exit = null):
	var table = schedule_c.duplicate(true)
	if delay > 0:
		table['restart_tick'] = delay + GameData._tick_
	table['object'] = object
	table['pc'] = start_pc
	table['code'] = object.commands_data['code']
	table['on_exit'] = on_exit
	schedule.append(table)




func append_anonymous(object: AnonymousExecutor, start_pc: int, delay: int, on_exit = null) -> Dictionary:
	var table = schedule_c.duplicate(true)
	if delay > 0:
		table['restart_tick'] = delay + GameData._tick_
	table['object'] = object
	table['pc'] = start_pc
	table['code'] = object.commands_data['code']
	table['on_exit'] = on_exit
	anonymous_schedule.append(table)
	return table


## 创建、编译并执行一个短匿名程序；参数列表存放在帧变量 args 中。
func anonymous_executor(code: String, args: Array = []) -> AnonymousExecutor:
	var executor := AnonymousExecutor.new()
	executor.name = 'AnonymousExecutor'
	add_child(executor)
	executor.compile(code)
	executor.execute()
	anonymous_schedule[-1]['vars']['args'] = args.duplicate(true)
	run_immediate(anonymous_schedule[-1], true)
	return executor


func get_schedule_table(object, start_pc: int, delay: int) -> Dictionary:
	var table = schedule_c.duplicate(true)
	if delay > 0:
		table['restart_tick'] = delay + GameData._tick_
	table['object'] = object
	table['pc'] = start_pc
	table['code'] = object.commands_data['code']
	return table

const schedule_c: Dictionary[String, Variant] = {
	'restart_tick': -1,
	'condition': null,
	'time_slice_max': 5000,
	'start_time_slice': 0,
	'object': null,
	'pc': 0,
	'code': null,
	'vars': {},
	'next_call': null,
	'ret_stack': [],
	'on_exit': null
}

var tobe_del_schedule: Array[int] = []

var on_tick_item_list: Array[Item] = []
var on_player_move_item_list: Array[Item] = []
var on_unpack_item_list: Array[Item] = []
var on_pack_item_list: Array[Item] = []
var on_fusion_item_list: Array[Item] = []

## 钩子事件注册表（编译期登记，触发端遍历；_exit_tree 会摘掉自己）。
## on_kill 不走注册表——它是「这个物件要死了」的单点回调，直接对目标物件执行
var on_open_esc_item_list: Array[Item] = []
var on_close_esc_item_list: Array[Item] = []
var on_switch_lang_item_list: Array[Item] = []

## 给所有声明了该事件的物件各排一帧，返回触发数量。
## 沉思界面暂停期间排队的帧会在解除暂停后自然执行（这就是
## 「在 esc 里切语言，直到关闭 esc 才执行」的来源）
func dispatch_hook(event: String) -> int:
	var src: Array
	match event:
		'on_open_esc':
			src = on_open_esc_item_list
		'on_close_esc':
			src = on_close_esc_item_list
		'on_switch_lang':
			src = on_switch_lang_item_list
		_:
			return 0
	var count := 0
	for it in src:
		if is_instance_valid(it) and int(it.commands_data.get(event + '_pos', -1)) >= 0:
			it.execute(event)
			count += 1
	return count

func _ready() -> void:
	GameData.tick_event.connect(_tick)

var time_slice: float = INF

var The_last_executor_object: Object = null

func _refresh_time_slice(frame: Dictionary) -> void:
	var start := int(frame.get('start_time_slice', 0))
	if start <= 0:
		start = Time.get_ticks_usec()
		frame['start_time_slice'] = start
	var budget := int(frame.get('time_slice_max', 5000))
	if _init_mode:
		budget = maxi(budget, 1000000)
	time_slice = start + budget


func _free_anonymous_host(frame: Dictionary) -> void:
	var object = frame.get('object')
	if object is AnonymousExecutor and is_instance_valid(object):
		object.queue_free()


## 每 tick 先推进普通物件，再推进匿名回调；普通物件的 on_tick 注册保持原顺序。
func _tick(tick_count: int) -> void:
	if GameData.base_map.wait or GameData.stop:
		return
	if _tick_schedule(schedule, tick_count):
		return
	if not GameData.stop:
		_tick_schedule(anonymous_schedule, tick_count, true)


## 返回 true 表示进程数超上限并已清空当前队列。
func _tick_schedule(queue: Array[Dictionary], tick_count: int, anonymous: bool = false) -> bool:
	index = 0
	time_slice = INF

	if queue.size() > 2000:
		# 被整体清掉的帧也要收尾：on_exit 回调（on_kill 的延迟删除）不能漏，
		# 否则物件会永远停在「doomed 但没删」的状态
		var dropped := queue.duplicate()
		queue.clear()
		for frame in dropped:
			var cb = frame.get('on_exit')
			if cb is Callable and (cb as Callable).is_valid():
				(cb as Callable).call()
			_free_anonymous_host(frame)
		printerr("[warning] 任务进程数超过上线，解释器已重置")
		return true

	for N:Dictionary in queue:
		# 指令执行中途把世界停下（调试器 command_int3 开面板 / Esc 沉思）：
		# 本 tick 剩余的 schedule 帧不再推进，别让面板开着的同一拍
		# 还有别的物件跑指令产生副作用；已积累的 tobe_del 照常清理
		if GameData.stop:
			break
		var single_process_item = GameData.base_map.single_process_item
		if single_process_item:
			if single_process_item != N['object']:
				index += 1
				continue
		var Na = N
		var call_stack_depth = 0
		var depth_overflow: bool = false
		while Na['next_call'] != null:
			if call_stack_depth > 500:
				printerr("调用深度过深，已终止整个调用链")
				depth_overflow = true
				break
			Na = Na['next_call']
			call_stack_depth += 1
		if depth_overflow:
			# 整链作废，避免只断开根部后残留帧继续执行
			N['next_call'] = null
			tobe_del_schedule.append(index)
			index += 1
			continue
		if not is_instance_valid(Na['object']):
			tobe_del_schedule.append(index)
			printerr("命令执行对象不存在，已跳过")
			index += 1
			continue
		if Na.get('type_busy', false) or Na.get('tween_busy', false) or Na.get('goto_busy', false):
			# 等待标记：塞在帧里的布尔值，打字机/补间/寻路完成后回调清掉
			index += 1
			continue
		if Na['restart_tick'] <= tick_count:
			# 取反了parse_expression条件，现在语义是 成立就等待 而不是 成立就放行
			if is_instance_valid(Na['condition']):
				if not Na['condition'] is ExprProgram:
					Na['condition'] = null
				elif parse_expression(Na['condition'], Na):
					Na['condition'] = null
					index += 1
					continue
			if true: # 原先是parse_expression(Na['condition'], Na)，现在条件改到上面了，这里改成true了
				if GameData.int_debug:
					# 调试模式：restart_tick/condition 满足也不自动 running，
					# 等调试器 Next 触发 debug_step 单步执行
					index += 1
					continue
				N['start_time_slice'] = Time.get_ticks_usec()
				_refresh_time_slice(N)
				if The_last_executor_object != Na['object']:
					print('[INTERPRETER] << 从这开始执行者物件是: &{0} >>'.format([Na['object'].name]))
				var data = running(Na)
				The_last_executor_object = Na['object']
				# running 内部可能挂/摘子帧，必须重新找链顶再写回 pc
				Na = N
				while Na['next_call'] != null:
					Na = Na['next_call']
				match data[0]:
					state.normal:
						Na['pc'] = pc
						if len(data) > 1:
							print(data[1])
					state.exit:
						if len(data) > 1:
							print(data[1])
						if Na != N:
							# 顶层是子帧、它自己跑完了（跨拍 call 恢复路径）：
							# 只摘子帧 + retval 搬回**它的直接调用者**，根帧留在
							# schedule 下一拍从返回地址继续——和 debug_step 的
							# 'return' 语义对齐。旧做法把根帧一起删，导致
							# call 完子帧后调用者剩余指令（get_face/unpack...）整段蒸发
							var parent_frame: Dictionary = N
							while parent_frame['next_call'] != Na and parent_frame['next_call'] != null:
								parent_frame = parent_frame['next_call']
							if Na.has('retval'):
								parent_frame['vars']['retval'] = Na['retval']
							parent_frame['next_call'] = null
						else:
							# 根帧自己跑完：整帧作废
							tobe_del_schedule.append(index)
					state.timed_out:
						Na['pc'] = pc
						if len(data) > 1:
							push_warning(data[1])
					state.error:
						tobe_del_schedule.append(index)
						if len(data) > 1:
							printerr(data[1])
		index += 1


	for j in range(queue.size() - 1, -1, -1):
		if j in tobe_del_schedule:
			if queue[j]['next_call'] != null:
				# 子帧单独 exit（非 call_item 递归返回）：根帧 next_call 还指着子帧。
				# 先把子帧 retval 搬回 + 摘链，然后根帧也一起删掉（tobe_del_schedule 里的 index
				# 就是根帧的，running(子帧) exit 时整链作废）
				var parent: Dictionary = queue[j]
				var top: Dictionary = parent['next_call']
				while top['next_call'] != null:
					parent = top
					top = top['next_call']
				if top.has('retval'):
					queue[j]['vars']['retval'] = top['retval']
				queue[j]['next_call'] = null
			var frame := queue[j]
			var exit_cb = frame.get('on_exit')
			queue.pop_at(j)
			# 帧结束回调（on_kill 延迟删除等）；物件已被释放时 Callable 自动失效
			if exit_cb is Callable and (exit_cb as Callable).is_valid():
				(exit_cb as Callable).call()
			_free_anonymous_host(frame)
	tobe_del_schedule.clear()
	if anonymous:
		return false
	
	var i = on_tick_item_list.size() - 1
	while i >= 0:
		var node = on_tick_item_list[i]
		if not is_instance_valid(node) or node.commands_data.get('on_tick_pos', -1) < 0:
			# 引用失效或已重新编译去掉 on_tick 段：移出列表
			on_tick_item_list.remove_at(i)
		elif not _is_object_running(node):
			node.execute("on_tick")
		i -= 1
	return false

var index: int = 0

## 字符串表达式的编译缓存：表达式文本 -> ExprProgram（编译一次，多次执行）
var _expr_cache: Dictionary = {}

## 求值表达式。
## 已预编译为 ExprProgram 的参数直接以栈式 VM 执行；
## 字符串（运行期动态表达式，如 condition、调试器求值）编译一次并缓存后执行；
## 其余字面值原样返回。frame 为当前调度帧，决定局部变量与 &self 的归属。
func parse_expression(value: Variant, frame: Dictionary) -> Variant:
	if value is ExprProgram:
		return value.eval(frame)
	if not (value is String):
		return value
	var prog: ExprProgram = _expr_cache.get(value)
	if prog == null:
		prog = ExprProgram.compile(value)
		_expr_cache[value] = prog
	return prog.eval(frame)

var pc: int = 0

## 运行指令。single_step=true 时只执行一条指令就退出（调 while 循环顶的那一条，
## 不递归跑下一条），供单步调试器使用。
func running(N:Dictionary, single_step:bool=false):
	if GameData.stop:
		return [state.normal]
	var code: Array = N['code']
	var code_len: int = len(code)
	pc = N['pc']
	process = N
	while pc < code_len:
		if not is_instance_valid(N['object']):
			return [state.error, '执行者消失，无法继续执行']

		var single_process_item = GameData.base_map.single_process_item
		if single_process_item:
			if single_process_item != N['object']:
				N['pc'] = pc
				return [state.normal]

		if not single_step and Time.get_ticks_usec() > time_slice:
			return [state.timed_out, 'warning: 物件 {0} 执行时间过长，已中断'.format([N['object'].name])]

		var op = 'command_' + code[pc]['op']
		var args = code[pc]['args']

		# 执行前检查
		if has_method(op):
			if not command_args_num[op] is Array:
				if len(args) < command_args_num[op]:
					return [state.error, '{0} 指令参数过少，物件停止执行'.format([op])]
				elif len(args) > command_args_num[op]:
					return [state.error, '{0} 指令参数过多，物件停止执行'.format([op])]
			else:
				if len(args) < command_args_num[op][0]:
					return [state.error, '{0} 指令参数过少，物件停止执行'.format([op])]
				elif len(args) > command_args_num[op][1]:
					return [state.error, '{0} 指令参数过多，物件停止执行'.format([op])]

			# 执行指令
			var retval = callv(op, args)
			if retval is Array:
				if retval[0] == state.call_item:
					var callee = N.get('next_call')
					if callee == null:
						return [state.error, '调用程序出错，不存在引用']
					N['pc'] = pc   # 返回地址落盘（call_item 内已 +1）
					if single_step:
						# 单步模式：call 只挂起子帧，**不跑子帧任何指令**。
						# 让调试器停在子帧入口（pc 已是 command_call 设的 call_pos，
						# 即 on_call 段第一条的绝对索引），下次 Next 再跑。
						# 这和正常 tick 的"挂起让本 tick"语义对齐。
						return [state.normal]
					var retend = running(callee, single_step)
					var callee_pc: int = pc   # 此刻模块 pc 是子帧的落点
					if retend[0] == state.exit:
						# 子程序本拍跑完：retval 搬回调用者、摘链、恢复本帧现场
						if retend.size() > 1:
							print(retend[1])
						if callee.has('retval'):
							N['vars']['retval'] = callee['retval']
						N['next_call'] = null
						pc = N['pc']
						process = N
						if single_step:
							# 单步模式：call + 子程序 return 算一条（call 那条），
							# 调用者 call 下一条留给下次 Next 跑
							return [state.normal]
						continue              # 正常 tick：跳过底部 pc += 1，pc 已指向返回地址
					if retend[0] == state.normal:
						# 子程序挂起/重试（阻塞落点或 warning 重试）：留在栈顶，
						# 落点同步进子帧；模块级 pc 保持 callee_pc，让 _tick 用它
						# 正确写回 callee['pc']（return 后 _tick 会执行 Na['pc'] = pc）
						callee['pc'] = callee_pc
						return retend
					if retend[0] == state.timed_out:
						# 子程序超时：子帧落点落盘，链保留，下拍从子帧续跑
						# 同上：模块级 pc 保持 callee_pc，不覆盖
						callee['pc'] = callee_pc
						return retend
					# error：只作废子帧（对齐旧"只弹栈顶"清理语义），
					# 打印错误后调用者从返回地址继续
					if retend.size() > 1:
						printerr(retend[1])
					N['next_call'] = null
					pc = N['pc']
					process = N
					continue
				# pc 必须推进：否则 state.normal（warning）会在下一 tick 重跑同一条
				# 指令死循环；exit/error 帧会被删，pc 加一无害
				# 但 command_int3 恢复 blocking 占位符时要跳过 pc += 1，
				# 让模块级 pc 停在原 op 那条
				if N.get('_debug_no_pc_step'):
					N.erase('_debug_no_pc_step')
					return retval
				pc += 1
				return retval
			if retval is ExprProgram:
				# 条件等待：pc 先推进，条件满足后从下一条继续，避免反复执行本指令
				N['condition'] = retval
				pc += 1
				return [state.normal]
			if retval:
				N['restart_tick'] = GameData._tick_ + retval
				pc += 1
				return [state.normal]
		else:
			return [state.error, '执行到未知指令 {0} 物件停止执行'.format([op])]

		if single_step:
			pc += 1
			return [state.normal]
		pc += 1
	return [state.exit]


## 立即推进一个已加入调度队列的根帧，并按 _tick 的规则完成 PC 与生命周期处理。
## 可从其他指令中嵌套调用；返回前恢复调用者的执行现场和剩余时间片。
func run_immediate(root: Dictionary, anonymous: bool = false) -> void:
	if GameData.stop:
		return
	var caller_pc := pc
	var caller_process := process
	var caller_time_slice := time_slice
	root['start_time_slice'] = Time.get_ticks_usec()
	_refresh_time_slice(root)
	var data = running(root)
	var top := _top_of(root)
	var discard := false
	match data[0]:
		state.normal:
			top['pc'] = pc
			if data.size() > 1:
				print(data[1])
		state.timed_out:
			top['pc'] = pc
			if data.size() > 1:
				push_warning(data[1])
		state.exit:
			if data.size() > 1:
				print(data[1])
			if top != root:
				var parent := root
				while parent.get('next_call') != top and parent.get('next_call') != null:
					parent = parent['next_call']
				if top.has('retval'):
					parent['vars']['retval'] = top['retval']
				parent['next_call'] = null
			else:
				discard = true
		state.error:
			discard = true
			if data.size() > 1:
				printerr(data[1])
	if discard:
		var queue := anonymous_schedule if anonymous else schedule
		var schedule_index := queue.find(root)
		if schedule_index >= 0:
			var exit_cb = root.get('on_exit')
			queue.remove_at(schedule_index)
			if exit_cb is Callable and (exit_cb as Callable).is_valid():
				(exit_cb as Callable).call()
			_free_anonymous_host(root)
	pc = caller_pc
	process = caller_process
	time_slice = caller_time_slice


var process: Dictionary = {}

## 沿着 next_call 链找到栈顶帧
func _top_of(frame: Dictionary) -> Dictionary:
	var cur = frame
	while cur.get('next_call') != null:
		cur = cur['next_call']
	return cur

## 从任意帧回溯到根帧（schedule 数组里的那个）
func _root_of(frame: Dictionary):
	if frame == null:
		return null
	for s in schedule + anonymous_schedule:
		if s == frame:
			return frame
		var cur = s
		while cur.get('next_call') != null:
			cur = cur['next_call']
			if cur == frame:
				return s
	return frame  # 找不到就当自己是根

## 单步调试器入口。每次调用只对 frame 的**当前栈顶**执行一条指令（pc 最多步进一次）。
## 前提：GameData.int_debug == true，否则直接返回 ok=false。
## goal 是调试器想跟的"主目标物件"——它消失时调试器失效；
## 传 null 时默认盯顶层帧的 object。
##
## 返回 Dictionary：
##   'ok':          bool       —— false = 调试器应失效（目标消失/报错/帧退出/暂停）
##   'top':         Dictionary —— 当前栈顶帧（调试器 UI 应该盯这个；ok=false 时为 null）
##   'transition':  String     —— 'same' / 'call'（刚挂起子程序）/ 'return'（子程序刚摘链）
##                              / 'exit' / 'error' / 'goal_gone' / 'paused' / 'int_debug_off' / 'frame_invalid'
##   'message':     String     —— 可选日志
##
## root_frame 会被就地修改（pc/next_call/vars 都是字典引用），调试器直接读返回的 top 即可。
func debug_step(root_frame: Dictionary, goal: Item = null) -> Dictionary:
	var result: Dictionary = {
		'ok': false,
		'top': null,
		'transition': '',
		'message': ''
	}

	if not GameData.int_debug:
		result['transition'] = 'int_debug_off'
		return result
	if root_frame == null or root_frame.get('object') == null:
		result['transition'] = 'frame_invalid'
		return result
	if not is_instance_valid(root_frame['object']):
		result['transition'] = 'frame_invalid'
		return result
	if GameData.stop:
		result['transition'] = 'paused'
		return result

	# 归一成真正的根帧（schedule 数组里的那个）
	root_frame = _root_of(root_frame)

	var top_before = _top_of(root_frame)
	# 关键：从顶层帧（可能是子帧）开始 running，不是 root_frame。
	# running 只会跑传入帧自身的 code，不会自动跑 next_call——
	# 只有 call_item 分支才会递归 running 子帧。所以挂起子帧后，
	# 下次 debug_step 必须直接 running 子帧（top_before），
	# 否则会从根帧继续跑 call 下一条（比如 return），直接把子帧跳过去
	var data = running(top_before, true)
	var top_after = _top_of(root_frame)

	var transition = 'same'
	match data[0]:
		state.normal:
			# 对比前后顶层判定 transition（先判，落盘依赖 transition 结果）
			if top_after != top_before:
				if top_before.get('next_call') == top_after:
					transition = 'call'
				else:
					transition = 'return'
			# 落盘模块级 pc 到顶层帧
			if transition == 'call':
				pass   # 子帧 pc=0 已正确，模块级 pc 是父帧返回地址，不能覆盖
			elif transition == 'return':
				pass   # 父帧 pc 早已落盘
			else:
				top_after['pc'] = pc   # same：普通指令，落盘

			# --- 阻塞指令检测（type/wait/gradient/unpack 等）---
			if transition == 'same':
				var frame = top_after
				var _tick = GameData._tick_
				var is_blocked = (
					is_instance_valid(frame.get('condition')) or
					frame.get('restart_tick', -1) > _tick or
					frame.get('type_busy', false) or
					frame.get('tween_busy', false) or
					frame.get('goto_busy', false)
				)
				if is_blocked and frame['pc'] < frame['code'].size():
					# 陷阱不能种在共享字节码上：append/get_schedule_table 里
					# frame['code'] 直接引用物件的 commands_data['code']，就地改
					# op 会污染物件本体——阻塞期帧被杀/作废时 int3 回填不了，
					# 物件下次触发事件就会撞上幽灵断点；同物件并发两个调度帧
					# 也会撞到别人的陷阱。先给这帧一份私有拷贝再种 int3：
					# 帧死拷贝死，物件本体永不带 int3
					frame['code'] = frame['code'].duplicate(true)
					var idx = frame['pc']
					frame['_debug_saved_next'] = {
						'op': frame['code'][idx]['op'],
						'args': frame['code'][idx]['args'],
						'idx': idx,
					}
					frame['code'][idx]['op'] = 'int3'
					frame['code'][idx]['args'] = []
					# 放整个世界跑（诚实版注释）：int_debug 关掉后 _tick 恢复推进
					# 所有 schedule 帧，阻塞指令的完成回调全靠 tick_event 驱动——
					# 单根帧冻结反而会卡死阻塞本身，所以不做门控
					GameData.int_debug = false
					GameData.stop = false
					transition = 'blocking'
		state.exit:
			# 顶层帧自己 exit（fall-through 或 return）
			transition = 'exit'
			if top_after != root_frame:
				# 子帧 exit！手动从父帧摘链，让顶层回到父帧
				var cur = root_frame
				while cur.get('next_call') != null and cur['next_call'] != top_after:
					cur = cur['next_call']
				cur['next_call'] = null
				top_after = cur
				pc = cur['pc']
				transition = 'return'
				if data.size() > 1 and data[1] != '':
					result['message'] = data[1]
			else:
				# 根帧自己 exit！从 schedule 里删掉，不然下次 Next 还能跑到这
				# （正常 tick 的 tobe_del_schedule 流程在 int_debug 下不走）
				var queue := anonymous_schedule if anonymous_schedule.has(root_frame) else schedule
				for j in range(queue.size() - 1, -1, -1):
					if queue[j] == root_frame:
						if root_frame.get('next_call') != null:
							var parent: Dictionary = root_frame
							var top: Dictionary = parent['next_call']
							while top['next_call'] != null:
								parent = top
								top = top['next_call']
							if top.has('retval'):
								parent['vars']['retval'] = top['retval']
							parent['next_call'] = null
						else:
							var exit_cb = root_frame.get('on_exit')
							queue.pop_at(j)
							if exit_cb is Callable and (exit_cb as Callable).is_valid():
								(exit_cb as Callable).call()
							_free_anonymous_host(root_frame)
						break
				if data.size() > 1 and data[1] != '':
					result['message'] = data[1]
		state.error:
			transition = 'error'
			result['message'] = data[1] if data.size() > 1 else '(无消息)'
			printerr("debug_step 指令报错: {0} (op={1})".format([
					result['message'],
					top_before['code'][top_before['pc']]['op']
					if top_before['pc'] < top_before['code'].size() else '?']))
		state.timed_out:
			transition = 'timed_out'
			result['message'] = data[1] if data.size() > 1 else '(无消息)'
			printerr("debug_step 指令超时: {0}".format([result['message']]))
		_:
			transition = 'error'
			result['message'] = '未知返回: ' + str(data[0])

	# ok=false 条件：指令报错 / 超时 / goal 消失
	# 注意：transition='exit' 是帧正常结束（return 或 fall-through），
	# 不是调试器失效。调试器面板可以在 command_debug 里单独处理 exit
	var check_target = goal if goal != null else top_after.get('object')
	var goal_ok = (check_target == null or is_instance_valid(check_target)) and not GameData.stop

	if transition == 'error' or transition == 'timed_out' or not goal_ok:
		result['ok'] = false
		result['top'] = null
		if not goal_ok:
			result['transition'] = 'goal_gone'
		return result

	# exit / normal / call / return 都 ok=true
	result['ok'] = true
	result['top'] = top_after
	result['transition'] = transition
	return result

enum state {
	normal,
	error,
	timed_out,
	exit,
	call_item
}

const command_args_num: Dictionary = {
	'command_jmp': 1,
	'command_if_jmp': 2,
	'command_move': 2,
	'command_rand_move': 1,
	'command_jump': 2,
	'command_jump_to': 2,
	'command_jump_random': 1,
	'command_pull': 2,
	'command_unpull': 1,
	'command_wait': 1,
	'command_wait_player': 1,
	'command_var': 2,
	'command_gvar': 2,
	'command_tp': 2,
	'command_tp_anchor': 2,
	'command_type': 1,
	'command_clear_type': [0, 1],
	'command_print': 1,
	'command_return': [0, 1],
	'command_call': [1, 2],
	'command_lambda_call': 2,
	'command_call_jmp': 2,
	'command_ret': [0, 1],
	'command_if_wait': 1,
	'command_execute': 1,
	'command_schedule': 2,
	'command_arrange_add': 1,
	'command_arrange_set': 1,
	'command_arrange_remove': 1,
	'command_arrange_clear': 0,
	'command_arrange_animation': 4,
	'command_method_call': 3,
	'command_set_data': 3,
	'command_get_data': 3,
	'command_get_face': 2,
	'command_insert': 3,
	'command_remove': 2,
	'command_get': 3,
	'command_set': 3,
	'command_cut': 1,
	'command_unpack': 2,
	'command_pack': 2,
	'command_fusion': 2,
	'command_squeeze': 2,
	'command_set_del': 2,
	'command_set_push': 2,
	'command_set_split': 2,
	'command_set_split_rule': 1,
	'command_remove_split_rule': 1,
	'command_clear_split_rule': 0,
	'command_set_split_rules': 1,
	'command_set_pack_rule': 1,
	'command_set_pack_rules': 1,
	'command_remove_pack_rule': 1,
	'command_clear_pack_rules': 0,
	'command_set_visible': 2,
	'command_set_color': 2,
	'command_set_opacity': 2,
	'command_set_collider': 2,
	'command_set_text': 2,
	'command_get_text': 1,
	'command_fade': 3,
	'command_int': 2,
	'command_float': 2,
	'command_str': 2,
	'command_len': 2,
	'command_running': 2,
	'command_join': 3,
	'command_in': 3,
	'command_is_int': 2,
	'command_is_float': 2,
	'command_is_string': 2,
	'command_is_array': 2,
	'command_is_map': 2,
	'command_has_tag': 3,
	'command_add_tag': 2,
	'command_remove_tag': 2,
	'command_get_tags': 2,
	'command_fade_out': 2,
	'command_dissolve': [1, 2],
	'command_shake': 3,
	'command_del_item': 1,
	'command_all_item': [1, 2],
	'command_get_pos': 2,
	'command_get_color': 2,
	'command_get_opacity': 2,
	'command_gradient': 3,
	'command_randi': 3,
	'command_randf': 3,
	'command_new_item': [1, 4],
	'command_copy_item': [2, 5],
	'command_tween': [1, 3],
	'command_stop_tween': 1,
	'command_goto': [2, 4],
	'command_add_move_event': 2,
	'command_pop_move_event': [1, 2],
	'command_clear_move_event': 1,
	'command_start_move': 1,
	'command_loop_move': 2,
	'command_stop_move': 1,
	'command_get_item': 2,
	'command_play_animation': 2,
	'command_play_se': [1, 2],
	'command_play_bgm': [1, 2],
	'command_play_user_se': [1, 2],
	'command_play_user_bgm': [1, 2],
	'command_play_user_animation': [1, 2],
	'command_switch_map': [1, 3],
	'command_camera_move': [1, 2],
	'command_camera_zoom': [1, 2],
	'command_camera_follow': 2,
	'command_save': 0,
	'command_load': 0,
	'command_has_save': 1,
	'command_clear_save': [0, 1],
	'command_set_setting': 2,
	'command_get_setting': 2,
	'command_get_setting_index': 2,
	'command_get_setting_list': 1,
	'command_open_esc': 0,
	'command_close_esc': 0,
	'command_close_game': 0,
	'command_fade_in_bgm': [1, 2],
	'command_fade_out_bgm': 1,
	'command_stop_bgm': 0,
	'command_boom': 2,
	'command_set_level_id': 1,
	'command_int3': 0,
	'command_get_tick': 1,
	'command_death': [1, 2],
	'command_loop_light': 1,
	'command_de_loop_light': 1,
	'command_pause': 2,
	'command_event_end_hint': 1,
	'command_off_load': 0,
	'command_on_load': 0,
	'command_single_process': 1,
	'command_stop_single_process': 0,
	'command_get_item_char': 3,
	'command_get_char': 2,
	'command_instance_valid': 2,
	'command_mask': 2,
	'command_iteration_list': 2,
	'command_set_shader': 2,
	'command_get_shader': 2,
	'command_set_shader_par': 3,
	'command_get_shader_par': 3,
	'command_add_shader_texture': [3, 4],
}

## 中文指令对照表：中文名 -> 英文指令名（不带 command_ 前缀）。
## 编译期（item.gd compile）中文指令名自动替换成对应英文指令名，
## 与 command_args_num 的指令集合一一对应；另外附带 8 个控制关键字
## （如果/否则/结束……），它们不是运行期指令但同样在这张表里翻译。
## 键需精确匹配（中文无大小写），替换后走正常编译路径，指令总数不受影响。
const command_name_cn: Dictionary = {
	# —— 控制关键字（编译期展开，非运行期指令）——
	'如果': 'if_then',
	'否则': 'else',
	'结束': 'end',
	'条件循环': 'while',
	'为计数循环': 'for',
	'遍历': 'for_in',
	'定义函数': 'func',
	'跳出': 'break',
	'重来': 'continue',
	# —— 跳转与等待 ——
	'跳转': 'jmp',
	'如果则跳转': 'if_jmp',
	'条件等待': 'if_wait',
	'等待': 'wait',
	'玩家等待': 'wait_player',
	'返回': 'return',
	'函数返回': 'ret',
	# —— 变量与数据 ——
	'变量': 'var',
	'全局变量': 'gvar',
	'设置属性': 'set_data',
	'读取属性': 'get_data',
	'设置字面': 'set_text',
	'读取字面': 'get_text',
	'转整数': 'int',
	'转浮点': 'float',
	'转字符串': 'str',
	'取长度': 'len',
	'拼接': 'join',
	'包含': 'in',
	'插入': 'insert',
	'移除元素': 'remove',
	'取值': 'get',
	'改值': 'set',
	'是否整数': 'is_int',
	'是否浮点数': 'is_float',
	'是否字符串': 'is_string',
	'是否数组': 'is_array',
	'是否字典': 'is_map',
	'取随机整数': 'randi',
	'取随机浮点数': 'randf',
	# —— 移动 ——
	'移动': 'move',
	'随机移动': 'rand_move',
	'跳跃': 'jump',
	'跳到': 'jump_to',
	'随机跳跃': 'jump_random',
	'传送器': 'tp',
	'锚点传送': 'tp_anchor',
	'拉拽': 'pull',
	'解除拉拽': 'unpull',
	'移动到': 'goto',
	# —— 移动序列 ——
	'添加移动事件': 'add_move_event',
	'弹出移动事件': 'pop_move_event',
	'清空移动事件': 'clear_move_event',
	'启动移动序列': 'start_move',
	'循环移动序列': 'loop_move',
	'停止移动序列': 'stop_move',
	# —— 物件状态与外观 ——
	'设置斩除属性': 'set_del',
	'设置推动属性': 'set_push',
	'设置拆分属性': 'set_split',
	'设置可见属性': 'set_visible',
	'设置颜色属性': 'set_color',
	'设置不透明度': 'set_opacity',
	'设置碰撞属性': 'set_collider',
	'淡入淡出': 'fade',
	'颜色渐变': 'gradient',
	'铃铛震颤': 'shake',
	'爆炸': 'boom',
	# —— 物件增删与查询 ——
	'创建物件': 'new_item',
	'复制物件': 'copy_item',
	'删除物件': 'del_item',
	'斩除器': 'cut',
	'淡出删除': 'fade_out',
	'溶解删除': 'dissolve',
	'拆字器': 'unpack',
	'合字器': 'pack',
	'融合器': 'fusion',
	'挤压器': 'squeeze',
	'获得所有物件': 'all_item',
	'获取坐标物件': 'get_item',
	'获取位置属性': 'get_pos',
	'获取颜色属性': 'get_color',
	'获取不透明度': 'get_opacity',
	'获取朝向属性': 'get_face',
	'获取物件坐标字面': 'get_item_char',
	'获取地图坐标字面': 'get_char',
	'在运行吗': 'running',
	# —— 拆字/合字规则表 ——
	'添加拆字规则': 'set_split_rule',
	'移除拆字规则': 'remove_split_rule',
	'清空拆字规则': 'clear_split_rule',
	'重置拆字规则': 'set_split_rules',
	'添加合字规则': 'set_pack_rule',
	'重置合字规则': 'set_pack_rules',
	'移除合字规则': 'remove_pack_rule',
	'清空合字规则': 'clear_pack_rules',
	# —— 标签 ——
	'添加标签': 'add_tag',
	'移除标签': 'remove_tag',
	'获取标签': 'get_tags',
	'有标签吗': 'has_tag',
	# —— 成句 ——
	'添加成句': 'arrange_add',
	'设置成句': 'arrange_set',
	'移除成句': 'arrange_remove',
	'清空成句': 'arrange_clear',
	'成句动画': 'arrange_animation',
	# —— 打字机 ——
	'打字机': 'type',
	'清除打字机': 'clear_type',
	'打印': 'print',
	# —— 调用与调度 ——
	'调用': 'call',
	'调用跳转': 'call_jmp',
	'执行': 'execute',
	'预约执行': 'schedule',
	'方法调用': 'method_call',
	# —— 补间 ——
	'补间': 'tween',
	'停止补间': 'stop_tween',
	# —— 动画与音效 ——
	'播放动画': 'play_animation',
	'播放音效': 'play_se',
	'播放音乐': 'play_bgm',
	'播放外置音效': 'play_user_se',
	'播放外置音乐': 'play_user_bgm',
	'播放外置动画': 'play_user_animation',
	'音乐淡入': 'fade_in_bgm',
	'音乐淡出': 'fade_out_bgm',
	'停止音乐': 'stop_bgm',
	# —— 存档 / 地图 / 摄像机 / 杂项 ——
	'保存': 'save',
	'读档': 'load',
	'检查存档': 'has_save',
	'清除存档': 'clear_save',
	'设置状态': 'set_setting',
	'读取状态': 'get_setting',
	'获取状态索引': 'get_setting_index',
	'获取状态列表': 'get_setting_list',
	'打开沉思': 'open_esc',
	'关闭沉思': 'close_esc',
	'关闭游戏': 'close_game',
	'切换地图': 'switch_map',
	'设置关卡id': 'set_level_id',
	'移动摄像机': 'camera_move',
	'缩放摄像机': 'camera_zoom',
	'摄像机跟随': 'camera_follow',
	'获取刻数': 'get_tick',
	'断点': 'int3',
	'玩家死亡': 'death',
	'叮': 'event_end_hint',
	'循环灯': 'loop_light',
	'取消循环灯': 'de_loop_light',
	'暂停': 'pause',
	'禁止读档': 'off_load',
	'允许读档': 'on_load',
	'陷入单进程': 'single_process',
	'停止单进程': 'stop_single_process',
	'检查对象': 'instance_valid',
	'遮罩': 'mask',
	'设置着色器': 'set_shader',
	'获取着色器': 'get_shader',
	'设置着色器参数': 'set_shader_par',
	'获取着色器参数': 'get_shader_par',
	'添加着色器贴图': 'add_shader_texture',
}

## 外置用户动画载体脚本（play_user_animation 动态创建 Sprite2D 用）
const USER_ANIMATION_SCRIPT := preload('res://component/script/user_animation.gd')
const WHIRL_SHADER := preload('res://shaders/whirl2.gdshader')

func get_args(expression):
	return parse_expression(expression, process)

## 取参数的原始表达式字面（变量名、方向字面量、函数名等）。
## 编译期预编译后是 ExprProgram（取 source）；运行期兜底兼容纯字符串。
func _src(arg) -> String:
	if arg is ExprProgram:
		return arg.source
	if arg is String:
		return arg
	return str(arg)

## 布尔参数求值：先把参数表达式跑成值，再按类型判真假。
## 不能直接写 bool(参数)——参数到手时是 ExprProgram / String，
## GDScript 的 bool() 只认 int，遇到 Object/String 会抛
## "Nonexistent 'bool' constructor"，整个指令当场中断（pause 就是这么失效的）。
func _to_bool(v) -> bool:
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0
	if v is String:
		var s: String = (v as String).strip_edges().to_lower()
		return s in ['true', '1', 'yes', 'on']
	return v != null

## 方向参数：编译期会把引号剥掉，裸方向字面量再走 get_args 会被当成变量。
## 先认已解析出的值，再退回原始字面量（ExprProgram 取 source），$变量 等写法仍走 get_args。
func _direction_of(raw, parsed) -> Variant:
	if parsed is String and direction_dice.has(parsed):
		return parsed
	var raw_text: String = _src(raw)
	if direction_dice.has(raw_text):
		return raw_text
	return null




func command_jmp(address):
	var o1 = get_args(address)
	if o1 == null:
		return [state.error, '[程序跳转:jmp] 表达式计算时出现未知值']
	if o1 is int and o1 >= 0:
		pc = o1 - 1
	else:
		return [state.error, '[程序跳转:jmp] 跳转地址必须是整数']




func command_if_jmp(text, address):
	if not get_args(text):
		var o1 = get_args(address)
		if o1 == null:
			return [state.error, '[程序如果跳转:if_jmp] 表达式计算时出现未知值']
		if o1 is int and o1 >= 0:
			pc = o1 - 1
		else:
			return [state.error, '[程序如果跳转:if_jmp] 跳转地址必须是整数']




## 迭代器辅助：把可迭代对象展开为数组存到变量。
## 数组 → 深拷贝一份（避免遍历期间原数组被改）；字典 → 取全部键；
## 字符串 → 按字符切成字符串数组。
## 供 for_in 伪指令展开后驱动下标遍历，用户指令层不直接使用。
func command_iteration_list(vars_name, iterable):
	var o1 = get_args(iterable)
	var end = null
	if o1 is Array:
		end = o1.duplicate(true)
	elif o1 is Dictionary:
		end = o1.keys()
	elif o1 is String:
		end = []
		for i in range(o1.length()):
			end.append(o1[i])
	else:
		return [state.error, '[迭代列表:iteration_list] 只支持数组、字典或字符串']
	process['vars'][_src(vars_name)] = end
	print('[迭代列表:iteration_list] {0}, {1}'.format([vars_name, iterable]))



const direction_dice = {
	'up': GameData.direction.up,
	'down': GameData.direction.down,
	'left': GameData.direction.left,
	'right': GameData.direction.right
}




func command_move(item, direction):
	var o1 = get_args(item)
	var o2 = get_args(direction)
	if o1 == null or o2 == null:
		return [state.error, '[移动:move] 表达式计算时出现未知值']
	if not o1 is Item:
		return [state.error, '[移动:move] 移动对象必须是一个物件']
	if not o2 is String or (o2 != 'up' and o2 != 'down' and o2 != 'left' and o2 != 'right'):
		return [state.error, "[移动:move] 移动方向必须是字符串 'up', 'down', 'left', 'right'"]
	print("[移动:move] {0}, {1}".format([item, direction]))
	o1.move(direction_dice[o2])
	if o1.moveing >= GameData._tick_:
		return o1.move_ticknum


func command_pull(item, direction):
	var o1 = get_args(item)
	var o2 = get_args(direction)
	if not o1 is Item:
		return [state.error, '[拉拽:pull] 需要一个物件使其进入拉拽状态']
	if not o2 is String or (o2 != 'up' and o2 != 'down' and o2 != 'left' and o2 != 'right'):
		return [state.error, "[拉拽:pull] 拉拽方向必须是字符串 'up', 'down', 'left', 'right'"]
	print("[拉拽:pull] {0}, {1}".format([item, direction]))
	o1.pull(direction_dice[o2])


func command_unpull(item):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[拉拽:unpull] 需要一个物件使其退出拉拽状态']
	print("[拉拽:unpull] {0}".format([item]))
	o1.unpull()


func command_jump(item, delta):
	var o1 = get_args(item)
	var o2 = get_args(delta)
	if not o1 is Item:
		return [state.error, '[跳跃:jump] 跳跃对象必须是一个物件']
	if o2 is Array:
		if o2.size() < 2:
			return [state.error, '[跳跃:jump] 位移数组至少要有两个元素']
		o2 = Vector2i(int(o2[0]), int(o2[1]))
	if not o2 is Vector2i:
		return [state.error, '[跳跃:jump] 跳跃位移必须是 [dx,dy] 数组或 Vector2i']
	print("[跳跃:jump] {0}, {1}".format([item, delta]))
	o1.jump(o2)
	if o1.moveing >= GameData._tick_:
		return o1.move_ticknum


func command_jump_to(item, target_pos):
	var o1 = get_args(item)
	var o2 = get_args(target_pos)
	if not o1 is Item:
		return [state.error, '[定点跳:jump_to] 跳跃对象必须是一个物件']
	if o2 is Array:
		if o2.size() < 2:
			return [state.error, '[定点跳:jump_to] 目标数组至少要有两个元素']
		o2 = Vector2i(int(o2[0]), int(o2[1]))
	if not o2 is Vector2i:
		return [state.error, '[定点跳:jump_to] 目标点必须是 [x,y] 数组或 Vector2i']
	print("[定点跳:jump_to] {0}, {1}".format([item, target_pos]))
	o1.jump_to(o2)
	if o1.moveing >= GameData._tick_:
		return o1.move_ticknum


func command_jump_random(item):
	var o1 = get_args(item)
	if o1 == null:
		return [state.error, '[随机跳:jump_random] 表达式计算时出现未知值']
	if not o1 is Item:
		return [state.error, '[随机跳:jump_random] 跳跃对象必须是一个物件']
	print("[随机跳:jump_random] {0}".format([item]))
	o1.jump_random()
	if o1.moveing >= GameData._tick_:
		return o1.move_ticknum




func command_rand_move(item):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[移动:move] 移动对象必须是一个物件']
	print("[随机移动:rand_move] {0}".format([item]))
	o1.move(randi_range(0, 3))
	if o1.moveing >= GameData._tick_:
		return o1.move_ticknum



func command_wait(tick):
	var o1 = get_args(tick)
	if not o1 is int:
		return [state.error, '[阻塞:wait] 只能延迟整数刻']
	print("[阻塞:wait] {0}".format([tick]))
	return o1



func command_request_time_slice(ms):
	var o1 = get_args(ms)
	if not o1 is int:
		return [state.error, '[申请时间片:request_time_slice] 毫秒数必须是整数']
	var applied_ms := clampi(o1, 0, 100)
	var frame = _root_of(process)
	frame['time_slice_max'] = applied_ms * 1000
	_refresh_time_slice(frame)
	print("[申请时间片:request_time_slice] 请求 {0}ms，实际 {1}ms".format([o1, applied_ms]))



func command_wait_player(tick):
	var o1 = get_args(tick)
	if not o1 is int:
		return [state.error, '[暂停玩家:wait_player] 只能延迟整数刻']
	print("[暂停玩家:wait_player] {0}".format([tick]))
	if GameData.base_map.Items.has_node('player'):
		var player = GameData.base_map.Items.get_node('player')
		player.wait_to(o1)
	else:
		return [state.normal, '[暂停玩家:wait_player] 玩家不存在？？']
	return




func command_var(var_name, var_data):
	process['vars'][_src(var_name)] = get_args(var_data)
	print("[变量:var] {0}, {1}".format([var_name, var_data]))




func command_gvar(var_name, var_data):
	GameData.vars[_src(var_name)] = get_args(var_data)
	print("[全局变量:global_var] {0}, {1}".format([var_name, var_data]))



func command_tp(item, pos):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[传送器:tp] 传送对象必须是一个物件']
	var o2 = get_args(pos)
	var target_pos := Vector2i.ZERO
	if o2 is Vector2i:
		target_pos = o2
	elif o2 is Array and o2.size() >= 2 \
			and (o2[0] is int or o2[0] is float) and (o2[1] is int or o2[1] is float):
		target_pos = Vector2i(int(o2[0]), int(o2[1]))
	else:
		return [state.error, '[传送器:tp] 传送位置需要 [x, y] 整数数组']
	print("[传送器:tp] {0}, {1}".format([item, pos]))
	o1.pos = target_pos


## 锚点传送：tp_anchor 物件数组, 目标坐标
## 把一组物件整体传送到目标坐标，保持它们彼此的相对位置（像编辑器 ctrl+V）。
## 锚点 = 数组里最左上角物件（y 最小、平手取 x 最小），它的 pos 落到目标坐标，
## 其余物件按「原 pos - 锚点原 pos」的偏移量一起搬。
## 典型用途：把地图外排好的场景整体搬进地图；第一参数走数组变量（如 all_item 的产物）
func command_tp_anchor(items, pos):
	var o1 = get_args(items)
	if not o1 is Array:
		return [state.error, '[锚点传送:tp_anchor] 第一参数应为物件数组（用 all_item 等取）']
	var o2 = get_args(pos)
	var target_pos := Vector2i.ZERO
	if o2 is Vector2i:
		target_pos = o2
	elif o2 is Array and o2.size() >= 2 \
			and (o2[0] is int or o2[0] is float) and (o2[1] is int or o2[1] is float):
		target_pos = Vector2i(int(o2[0]), int(o2[1]))
	else:
		return [state.error, '[锚点传送:tp_anchor] 目标坐标需要 [x, y] 整数数组']

	# 过滤有效物件，并顺带找锚点（先上后左）
	var valid: Array[Item] = []
	for cand in o1:
		if cand is Item and is_instance_valid(cand):
			valid.append(cand)
	if valid.is_empty():
		return [state.error, '[锚点传送:tp_anchor] 数组里没有有效物件']
	var anchor: Item = valid[0]
	for cand in valid:
		if cand.pos.y < anchor.pos.y \
				or (cand.pos.y == anchor.pos.y and cand.pos.x < anchor.pos.x):
			anchor = cand

	# 先算好偏移量再统一改——避免边改边读相互影响
	var anchor_pos: Vector2i = anchor.pos
	var deltas: Dictionary = {}
	for cand in valid:
		deltas[cand.get_instance_id()] = cand.pos - anchor_pos
	for cand in valid:
		cand.pos = target_pos + deltas[cand.get_instance_id()]
	print('[锚点传送:tp_anchor] {0}, {1}（锚点 {2}）'.format(
			[items, pos, anchor.name]))


func command_type(text):
	var json = get_args(text)
	if not json is Dictionary:
		return [state.error, '[打字机:type] 打字机需要一个字典作为参数']
	if not (json.has('text') or json.has('texts')) \
			or not (json.get('text', json.get('texts')) is String):
		return [state.error, "[打字机:type] 缺少 text/texts 字符串字段"]
	if not is_instance_valid(GameData.typewriter):
		return [state.error, '[打字机:type] 场景中没有打字机']
	print('[打字机:type] {0}'.format([text]))
	GameData.typewriter.type(json)
	if json.get('wait', true):
		GameData.typewriter.bind_wait(process)
		# 返回 1 停住本轮推进：帧挂起一拍后由 _tick 的 type_busy 闸门接管，
		# 否则 running() 会继续执行后面的指令，阻塞协议失效
		return 1


func command_clear_type(text=''):
	var tag = get_args(text)
	if not tag is String:
		return [state.error, '[清除打字机:clear_type] 清除打字机需要提供一个字符串']
	if not is_instance_valid(GameData.typewriter):
		return [state.error, '[清除打字机:clear_type] 场景中没有打字机']
	print('[清除打字机:clear_type] {0}'.format([text]))
	GameData.typewriter.clear(tag)


func command_print(text):
	var o1 = get_args(text)
	print(o1)


func command_if_wait(text):
	if text is ExprProgram:
		return text


func command_return(retval=null):
	var r = get_args(retval)
	if r != null:
		process['retval'] = r
	return [state.exit, '[返回:return]']

## 把指令参数解析为一条成句规则，接受字典或 JSON 对象字符串
func _arrange_rule_arg(value) -> Variant:
	var data:Variant = value
	if not data is Dictionary:
		if data is String:
			var direct_json = JSON.new()
			if direct_json.parse(data) == OK and direct_json.data is Dictionary:
				return direct_json.data
		data = get_args(value)
	if data is String:
		var json = JSON.new()
		if json.parse(data) == OK:
			data = json.data
	if data is Dictionary:
		return data
	return null

## 往成句规则表添加一项，运行期直接注册
func command_arrange_add(rule):
	var o1 = _arrange_rule_arg(rule)
	if not o1 is Dictionary:
		return [state.error, '[添加成句:arrange_add] 成句规则需要字典或 JSON 对象字符串']
	if not GameData.base_map.add_arrange(o1):
		return [state.error, '[添加成句:arrange_add] 成句规则添加失败']
	print('[添加成句:arrange_add] ', o1)

## 清空成句规则表，再添加一项
func command_arrange_set(rule):
	var o1 = _arrange_rule_arg(rule)
	if not o1 is Dictionary:
		return [state.error, '[设置成句:arrange_set] 成句规则需要字典或 JSON 对象字符串']
	if not GameData.base_map.set_arrange(o1):
		return [state.error, '[设置成句:arrange_set] 成句规则设置失败']
	print('[设置成句:arrange_set] ', o1)

## 删除所有 text 与指定字面相同的成句规则
func command_arrange_remove(text):
	var o1 = get_args(text)
	if not o1 is String:
		return [state.error, '[删除成句:arrange_remove] 要删除的成句字面必须是字符串']
	GameData.base_map.remove_arrange_by_text(o1)
	print('[删除成句:arrange_remove] {0}'.format([o1]))

## 清空所有成句规则
func command_arrange_clear():
	GameData.base_map.clear_arrange()
	print('[清空成句:arrange_clear]')

## 只播放成句动画（玩家仍需确认），不激活任何物件
## 参数：文本字符串、[x, y] 位置、方向布尔值（false 向右，true 向下）、level 等级 -2~3
func command_arrange_animation(text, pos, down, level):
	var o1 = get_args(text)
	if not o1 is String:
		return [state.error, '[成句动画:arrange_animation] 成句动画文本必须是字符串']
	var o2 = get_args(pos)
	var target_pos := Vector2i.ZERO
	if o2 is Vector2i:
		target_pos = o2
	elif o2 is Array and o2.size() >= 2 \
			and (o2[0] is int or o2[0] is float) and (o2[1] is int or o2[1] is float):
		target_pos = Vector2i(int(o2[0]), int(o2[1]))
	else:
		return [state.error, '[成句动画:arrange_animation] 成句动画位置需要 [x, y] 整数数组']
	var o3 = get_args(down)
	if not o3 is bool:
		return [state.error, '[成句动画:arrange_animation] 成句动画方向需要布尔值（false 向右，true 向下）']
	var o4 = get_args(level)
	if not o4 is int and not o4 is float:
		return [state.error, '[成句动画:arrange_animation] 成句动画等级需要 -2~3 的整数']
	print("[成句动画:arrange_animation] {0}, {1}, {2}, {3}".format([o1, target_pos, o3, o4]))
	GameData.base_map.start_manual_arrange_animation(o1, target_pos, o3, o4)


func command_call(target, args=null):
	var o1 = get_args(target)
	if not (o1 is Item or o1 is AnonymousExecutor):
		return [state.error, '[调用:call] 调用对象必须是物件或匿名执行器']
	var call_pos := 0
	if o1 is Item:
		call_pos = o1.commands_data['on_call_pos']
		if call_pos < 0:
			return [state.error, '[调用:call] 调用对象没有预定义的on_call事件段']
	# 每 tick 只执行栈顶帧，所以 process 的 next_call 必为空，直接挂在它后面
	var pro = get_schedule_table(o1, call_pos, 0)
	pro['object'] = process['object']
	var arg_list = get_args(args)
	if arg_list is Array:
		pro['vars']['args'] = arg_list.duplicate(true)
	process['next_call'] = pro
	print('[调用:call] {0}'.format([target]))
	# 返回地址指向 call 的下一条；让出本 tick，之后先执行子程序
	pc += 1
	return [state.call_item]


func command_lambda_call(code, args):
	var source = get_args(code)
	if not source is String:
		return [state.error, '[匿名调用:lambda_call] 第一参数必须是代码字符串']
	var values = get_args(args)
	if not values is Array:
		return [state.error, '[匿名调用:lambda_call] 第二参数必须是参数列表']
	anonymous_executor(source, values)
	print('[匿名调用:lambda_call] 已排入 anonymous_schedule，参数数量：{0}'.format([values.size()]))



func command_call_jmp(path, params):
	# 解析入口地址：语法糖已是整数地址；手写 call_jmp 给函数名（原始字面）或整数地址表达式
	var addr: int = -1
	var funcs: Dictionary = process['object'].commands_data.get('funcs', {})
	if path is int:
		addr = path
	else:
		var pname: String = _src(path)
		if funcs.has(pname):
			addr = funcs[pname]['pos']
		else:
			var p = get_args(path)
			if p is int:
				addr = p
	if addr < 0 or addr >= len(process['code']):
		return [state.error, '[函数调用:call_jmp] 无效的函数入口地址']
	# 实参在**调用者**作用域求值（此刻 process['vars'] 仍是调用者 vars），
	# 求值结果构成被调用者的全新局部 vars
	var new_vars: Dictionary = {}
	if params is Dictionary:
		# 语法糖：字典值是实参表达式字符串，逐个求值
		for k in params:
			if not k is String:
				return [state.error, '[函数调用:call_jmp] 参数字典的键必须是字符串']
			new_vars[k] = get_args(params[k])
	else:
		# 手写：整个字典作为表达式求值（字面量里的表达式随之求值）
		var pd: Variant = get_args(params)
		if not pd is Dictionary:
			return [state.error, '[函数调用:call_jmp] 第二参必须是字典']
		for k in pd:
			if not k is String:
				return [state.error, '[函数调用:call_jmp] 参数字典的键必须是字符串']
			new_vars[k] = pd[k]
	# 压栈保存调用者现场：vars 引用 + 返回地址（下一条指令）
	process['ret_stack'].append({'vars': process['vars'], 'ret_pc': pc + 1})
	process['vars'] = new_vars
	# 循环底部会 pc += 1，所以这里 -1
	pc = addr - 1
	print('[函数调用:call_jmp] {0}'.format([_src(path)]))


func command_ret(retval=null):
	if process['ret_stack'].is_empty():
		return [state.error, '[函数返回:ret] 返回栈为空，没有对应的 call_jmp']
	# 返回值先在**被调用者**作用域求值（恢复 vars 之前，否则取不到被调用者的变量）
	var has_ret: bool = retval != null
	var r: Variant = null
	if has_ret:
		r = get_args(retval)
	# 弹栈，恢复调用者 vars
	var top: Dictionary = process['ret_stack'].pop_back()
	process['vars'] = top['vars']
	# 返回值写入调用者的 retval 变量（必须在恢复 vars 之后）
	if has_ret:
		process['vars']['retval'] = r
	pc = top['ret_pc'] - 1
	print('[函数返回:ret]')


func command_execute(target):
	var o1 = get_args(target)
	if not o1 is Item:
		return [state.error, '[呼叫执行:execute] 执行对象必须是物件']
	if include_schedule(o1):
		push_warning('[呼叫执行:execute] 无法执行一个已经在执行的物件')
		return
	o1.execute('on_call')
	print('[呼叫执行:execute] {0}'.format([target]))


func command_schedule(target, tick):
	var o1 = get_args(target)
	if not o1 is Item:
		return [state.error, '[预约执行:schedule] 执行对象必须是物件']
	var o2 = get_args(tick)
	if not o2 is int:
		return [state.error, '[预约执行:schedule] 延迟量只能为整数']
	if include_schedule(o1):
		push_warning('[预约执行:schedule] 无法预约一个已经在执行的物件')
		return
	o1.execute('on_call', tick)
	print('[预约执行:schedule] {0}, {1}'.format([target, tick]))


func command_method_call(target, method, args):
	var o1 = get_args(target)
	if o1 == null:
		return [state.error, '[方法调用:method_call] 被调用者必须是一个可用的实例']
	var o2 = get_args(method)
	if not o2 is String:
		return [state.error, '[方法调用:method_call] 调用方法名需要字符串']
	var o3 = get_args(args)
	if not o3 is Array:
		return [state.error, '[方法调用:method_call] 调用方法传参需要数组']
	if o1 is Object:
		if not o1.has_method(o2):
			return [state.error, '[方法调用:method_call] 调用的对象没有 {0} 方法'.format([o2])]
	else:
		if o1 is int or o1 is float:
			return [state.error, '[方法调用:method_call] int与float类型不可能存在可调用的方法']
	var retval = o1.callv(o2, o3)
	if retval is Vector2 or retval is Vector2i:
		retval = [retval.x, retval.y]
	elif retval is Color:
		retval = [retval.r, retval.g, retval.b, retval.a]
	elif retval is Rect2 or retval is Rect2i:
		retval = [retval.position.x, retval.position.y, retval.size.x, retval.size.y]
	process['vars']['retval'] = retval
	print('[方法调用:method_call] {0}, {1}, {2}'.format([target, method, args]))


func command_set_data(val, target, data):
	var o1 = get_args(target)
	if o1 == null:
		return [state.error, '[设置数据:set_data] 修改对象必须是一个可用的实例']
	if not o1 is Object:
		return [state.error, '[设置数据:set_data] 修改对象是基础类型，不存在属性']
	var o2 = get_args(data)
	if not o2 is String:
		return [state.error, '[设置数据:set_data] 属性名需为字符串']
	var o3 = get_args(val)
	# 数学类型统一吃数组：按当前属性的类型构造，元素个数不对就在指令层报错
	var type = o1.get_indexed(o2)
	var need: int = 0
	if type is Vector2 or type is Vector2i:
		need = 2
	elif type is Color or type is Rect2 or type is Rect2i:
		need = 4
	if need > 0:
		if not o3 is Array or o3.size() < need:
			return [state.error, '[设置数据:set_data] 数学类型属性需要数组，且至少 {0} 个元素'.format([need])]
		if type is Vector2:
			o3 = Vector2(o3[0], o3[1])
		elif type is Vector2i:
			o3 = Vector2i(o3[0], o3[1])
		elif type is Color:
			o3 = Color(o3[0], o3[1], o3[2], o3[3])
		elif type is Rect2:
			o3 = Rect2(o3[0], o3[1], o3[2], o3[3])
		elif type is Rect2i:
			o3 = Rect2i(o3[0], o3[1], o3[2], o3[3])
	if o2 == 'name' and o3 == 'player':
		return [state.error, '[设置数据:set_data] 不能将物件名改为player']
	o1.set_indexed(o2, o3)
	print('[设置数据:set_data] {0}, {1}, {2}'.format([val, target, data]))


func command_get_data(val, target, data):
	var o1 = get_args(target)
	if o1 == null:
		return [state.error, '[获取数据:get_data] 获取对象必须是一个可用的实例']
	if not o1 is Object:
		return [state.error, '[获取数据:get_data] 获取对象是基础类型，不存在属性']
	var o2 = get_args(data)
	if not o2 is String:
		return [state.error, '[获取数据:get_data] 属性名需为字符串']
	var dat = o1.get_indexed(o2)
	if dat is Vector2 or dat is Vector2i:
		dat = [dat.x, dat.y]
	elif dat is Color:
		dat = [dat.r, dat.g, dat.b, dat.a]
	elif dat is Rect2 or dat is Rect2i:
		dat = [dat.position.x, dat.position.y, dat.size.x, dat.size.y]
	process['vars'][_src(val)] = dat
	print('[获取数据:get_data] {0}, {1}, {2}'.format([val, target, data]))



func command_get_face(val, target):
	var o1 = get_args(target)
	if not o1 is Item:
		return [state.error, '[获取方向:get_face] 获取对象只能是物件']
	process['vars'][_src(val)] = direction_dice.find_key(o1.face)
	print('[获取方向:get_face] {0}, {1}'.format([val, target]))


func command_insert(val, i, data):
	var j = get_args(i)
	var va = process['vars'][_src(val)]
	var dat = get_args(data)
	if va is Array:
		if not j is int:
			return [state.error, '[插入:insert] 数组索引必须为整数']
		var k: int = j if j >= 0 else j + va.size()   # 负索引从尾部数
		if k < 0 or k > va.size():
			return [state.error, '[插入:insert] 数组索引越界']
		va.insert(k, dat)
	elif va is Dictionary:
		if not j is String:
			return [state.error, '[插入:insert] 字典键必须为字符串']
		va[j] = dat
	elif va is String:
		if not j is int:
			return [state.error, '[插入:insert] 字符串索引必须为整数']
		var k: int = j if j >= 0 else j + va.length()
		if k < 0 or k > va.length():
			return [state.error, '[插入:insert] 字符串索引越界']
		process['vars'][_src(val)] = va.insert(k, str(dat))
	else:
		return [state.error, '[插入:insert] 目标不是数组,字典,字符串，无法插入数据']
	print('[插入:insert] {0}, {1}, {2}'.format([val, i, data]))


func command_remove(val, i):
	var j = get_args(i)
	var va = process['vars'][_src(val)]
	if va is Array:
		if not j is int:
			return [state.error, '[移除:remove] 数组索引必须为整数']
		var k: int = j if j >= 0 else j + va.size()   # 负索引从尾部数
		if k < 0 or k >= va.size():
			return [state.error, '[移除:remove] 数组索引越界']
		va.remove_at(k)
	elif va is Dictionary:
		if not j is String:
			return [state.error, '[移除:remove] 字典键必须为字符串']
		va.erase(j)
	elif va is String:
		# 与数组/字典对齐：按索引删一个字符，负索引从尾部数
		if not j is int:
			return [state.error, '[移除:remove] 字符串索引必须为整数']
		var k: int = j if j >= 0 else j + va.length()
		if k < 0 or k >= va.length():
			return [state.error, '[移除:remove] 字符串索引越界']
		process['vars'][_src(val)] = va.erase(k, 1)
	else:
		return [state.error, '[移除:remove] 目标不是数组,字典,字符串，无法移除数据']
	print('[移除:remove] {0}, {1}'.format([val, i]))


func command_get(val, i, data):
	var j = get_args(i)
	var da = process['vars'][_src(data)]
	if da is Array:
		if not j is int:
			return [state.error, '[获取:get] 数组索引必须为整数']
		var k: int = j if j >= 0 else j + da.size()   # 负索引从尾部数
		if k < 0 or k >= da.size():
			return [state.error, '[获取:get] 数组索引越界']
		process['vars'][_src(val)] = da[k]
	elif da is Dictionary:
		if not j is String:
			return [state.error, '[获取:get] 字典键必须为字符串']
		process['vars'][_src(val)] = da.get(j, null)
	elif da is String:
		if not j is int:
			return [state.error, '[获取:get] 字符串索引必须为整数']
		var k: int = j if j >= 0 else j + da.length()   # 负索引从尾部数
		if k < 0 or k >= da.length():
			return [state.error, '[获取:get] 字符串索引越界']
		process['vars'][_src(val)] = da.substr(k, 1)
	else:
		return [state.error, '[获取:get] 目标不是数组,字典,字符串，无法获取数据']
	print('[获取:get] {0}, {1}, {2}'.format([val, i, da]))


func command_set(val, i, data):
	var j = get_args(i)
	var va = process['vars'][_src(val)]
	var dat = get_args(data)
	if va is Array:
		if not j is int:
			return [state.error, '[设置:set] 数组索引必须为整数']
		var k: int = j if j >= 0 else j + va.size()   # 负索引从尾部数
		if k < 0 or k >= va.size():
			return [state.error, '[设置:set] 数组索引越界']
		va[k] = dat
	elif va is Dictionary:
		if not j is String:
			return [state.error, '[设置:set] 字典键必须为字符串']
		va[j] = dat
	else:
		return [state.error, '[设置:set] 目标不是数组,字典，无法设置数据']
	print('[设置:set] {0}, {1}, {2}'.format([val, i, data]))


func command_cut(target):
	var item = get_args(target)
	if not item is Item: 
		return [state.error, '[斩除器:cut] 目标必须是物件']
	item.delete_self(item.delete_eff.sword)
	print('[斩除器:cut] {0}'.format([target]))


## 强制拆字：直接调用 been_split，不经过 split_front_event，因此绝不会触发 on_split。
## 物件可以在 on_split 里调用 unpack &self 把拆分交回给玩家，不会无限递归。
## 忽略 can_split / can_be_split 判定，只要求拆字规则表里有该物件。
func command_unpack(target, direction):
	var o1 = get_args(target)
	var o2 = _direction_of(direction, get_args(direction))
	if not o1 is Item:
		return [state.error, '[拆字:unpack] 目标必须是物件']
	if o2 == null:
		return [state.error, "[拆字:unpack] 方向必须是字符串 'up', 'down', 'left', 'right'"]
	var data = GameData.base_map.get_split_data(o1)
	if data == null or not data is Array or data.size() < 2:
		return [state.error, '[拆字:unpack] 该物件没有拆字规则']
	print('[拆字:unpack] ', o1.name, ', ', o2)
	o1.been_split(direction_dice[o2], data)


## 强制合字：以目标为 front，按方向取相邻物件作为 next，命中拼字规则就播放合字动画
func command_pack(target, direction):
	var o1 = get_args(target)
	var o2 = _direction_of(direction, get_args(direction))
	if not o1 is Item:
		return [state.error, '[合字:pack] 目标必须是物件']
	if o2 == null:
		return [state.error, "[合字:pack] 方向必须是字符串 'up', 'down', 'left', 'right'"]
	var d: GameData.direction = direction_dice[o2]
	var vec: Vector2i = GameData.base_map.get_direction_vec2i(d)
	var next: Item = GameData.base_map.get_item(o1.pos + vec)
	if next == null:
		return [state.error, '[合字:pack] 该方向没有物件']
	var to_text: String = GameData.base_map.get_pack_data(o1, next)
	if to_text.is_empty():
		return [state.error, '[合字:pack] 没有匹配的拼字规则']
	if not GameData.base_map.start_pack(o1, next, d, to_text):
		return [state.error, '[合字:pack] 无法播放合字动画']
	print('[合字:pack] ', o1.name, ' + ', next.name, ' -> ', to_text)


## 强制融合：以目标为主动字，按方向取相邻物件作为目标字，
## 命中目标自己的融合表就播放融合动画
func command_fusion(target, direction):
	var o1 = get_args(target)
	var o2 = _direction_of(direction, get_args(direction))
	if not o1 is Item:
		return [state.error, '[融合:fusion] 目标必须是物件']
	if o2 == null:
		return [state.error, "[融合:fusion] 方向必须是字符串 'up', 'down', 'left', 'right'"]
	var d: GameData.direction = direction_dice[o2]
	var vec: Vector2i = GameData.base_map.get_direction_vec2i(d)
	var cell: Vector2i = o1.pos + vec
	var next: Item = GameData.base_map.get_item(cell)
	if next == null:
		return [state.error, '[融合:fusion] 该方向没有物件']
	if next.z_index >= o1.z_index:
		return [state.error, '[融合:fusion] 前方物件 z_index 不够低，无法融合']
	var ch: String = GameData.base_map.get_text(next, cell)
	if ch.is_empty():
		return [state.error, '[融合:fusion] 该方向没有字']
	var data: Dictionary = GameData.base_map.get_fusion_data(o1, ch)
	if data.is_empty():
		return [state.error, '[融合:fusion] 没有匹配的融合规则']
	if not GameData.base_map.start_fusion(o1, next, d, cell, data['to_text']):
		return [state.error, '[融合:fusion] 无法播放融合动画']
	print('[融合:fusion] ', o1.name, ' + ', ch, ' -> ', data['to_text'])


## 挤压移位：目标物件向指方向挤一格，并链式递归挤开前方邻居。
## 整条链任一环被挡住则整体不动；不触发推击 / 合字 / 融合等事件。
func command_squeeze(target, direction):
	var o1 = get_args(target)
	var o2 = _direction_of(direction, get_args(direction))
	if not o1 is Item:
		return [state.error, '[挤压器:squeeze] 目标必须是物件']
	if o2 == null:
		return [state.error, "[挤压器:squeeze] 方向必须是字符串 'up', 'down', 'left', 'right'"]
	var d: GameData.direction = direction_dice[o2]
	if not o1.squeeze_shift(d):
		return [state.error, '[挤压器:squeeze] 被挡住，整条链无法移位']
	print('[挤压器:squeeze] ', o1.name, ' -> ', o2)



func command_set_del(target, bol):
	var item = get_args(target)
	var bo = get_args(bol)
	if not item is Item:
		return [state.error, '[设置可斩:set_del] 目标必须是物件或玩家']
	if item.name == 'player':
		item.allow_delete_ability = bo
	else:
		item.can_delete = bo
	print('[设置可斩:set_del] {0}, {1}'.format([target, bol]))

func command_set_push(target, bol):
	var item = get_args(target)
	var bo = get_args(bol)
	if not item is Item:
		return [state.error, '[设置可推:set_push] 目标必须是物件或玩家']
	if item.name == 'player':
		item.allow_push_ability = bo
	else:
		item.can_push = bo
	print('[设置可推:set_push] {0}, {1}'.format([target, bol]))


func command_set_split(target, bol):
	var item = get_args(target)
	var bo = get_args(bol)
	if not item is Item:
		return [state.error, '[设置可拆:set_split] 目标必须是物件或玩家']
	if item.name == 'player':
		item.allow_split_ability = bo
	else:
		item.can_split = bo
	print('[设置可拆:set_split] {0}, {1}'.format([target, bol]))


## 增补拆字规则：文本格式，与 unpack_table 字段完全一致（可多行）
## set_split_rule "'他': '人', '也'"
## 键用 '$物件名' 可只对某个具体物件生效
func command_set_split_rule(rule):
	var o1 = get_args(rule)
	if not o1 is String:
		return [state.error, '[拆字规则:set_split_rule] 规则需要文本']
	var n: int = GameData.base_map.append_split_rule_text(o1)
	if n == 0:
		return [state.error, '[拆字规则:set_split_rule] 没有有效规则']
	print('[拆字规则:set_split_rule] {0} 条'.format([n]))

## 移除一条拆字规则：参数是文本键（如 '他'）
func command_remove_split_rule(txt):
	var o1 = get_args(txt)
	if not o1 is String:
		return [state.error, '[移除拆字规则:remove_split_rule] 移除规则需要文本键']
	GameData.base_map.remove_split_rule(o1)
	print('[移除拆字规则:remove_split_rule] {0}'.format([txt]))

## 清空全部拆字规则
func command_clear_split_rule():
	GameData.base_map.clear_split_rule()
	print('[清空拆字规则:clear_split_rule]')

## 重置整张拆字规则表（原版 set_split_rule 语义：整表替换，文本格式）
func command_set_split_rules(rule):
	var o1 = get_args(rule)
	if not o1 is String:
		return [state.error, '[重置拆字规则:set_split_rules] 规则需要文本']
	GameData.base_map.set_split_rules(o1)
	print('[重置拆字规则:set_split_rules] {0}'.format([o1]))

## 增补拼字规则：文本格式，与 pack_table 字段完全一致（可多行）
## set_pack_rule "'人', '也': '他'"  /  "'$甲,乙': '丙'"
func command_set_pack_rule(rule):
	var o1 = get_args(rule)
	if not o1 is String:
		return [state.error, '[拼字规则:set_pack_rule] 规则需要文本']
	var n: int = GameData.base_map.append_pack_rule_text(o1)
	if n == 0:
		return [state.error, '[拼字规则:set_pack_rule] 没有有效规则']
	print('[拼字规则:set_pack_rule] {0} 条'.format([n]))

## 重置整张拼字规则表（文本格式）
func command_set_pack_rules(rule):
	var o1 = get_args(rule)
	if not o1 is String:
		return [state.error, '[重置拼字规则:set_pack_rules] 规则需要文本']
	GameData.base_map.set_pack_rules(o1)
	print('[重置拼字规则:set_pack_rules] {0}'.format([o1]))

## 移除一条拼字规则：参数是文本左边（如 '人', '也'）
func command_remove_pack_rule(key):
	var o1 = get_args(key)
	if not o1 is String:
		return [state.error, '[移除拼字规则:remove_pack_rule] 键需要文本']
	GameData.base_map.remove_pack_rule(o1)
	print('[移除拼字规则:remove_pack_rule] {0}'.format([o1]))

## 清空全部合字规则
func command_clear_pack_rules():
	GameData.base_map.clear_pack_rules()
	print('[清空拼字规则:clear_pack_rules]')


func command_set_visible(target, bol):
	var item = get_args(target)
	var bo = get_args(bol)
	if not item is Item:
		return [state.error, '[设置显示:set_visible] 目标必须是物件']
	item.visible = bo
	print('[设置显示:set_visible] {0}, {1}'.format([target, bol]))


func command_set_color(target, vec4):
	var item = get_args(target)
	var color = get_args(vec4)
	if not item is Item:
		return [state.error, '[设置颜色:set_color] 目标必须是物件']
	if not color is Array:
		return [state.error, '[设置颜色:set_color] 颜色必须用大小 小于等于4 的浮点数数组表示']
	var col = [color.get(0), color.get(1), color.get(2), color.get(3)]
	for i in range(col.size()):
		if col[i] == null:
			col[i] = 1.0
	var c = Color(col[0], col[1], col[2], col[3])
	item.text_color = c
	print('[设置颜色:set_color] ', target, ', ', vec4)


func command_set_opacity(target, num):
	var item = get_args(target)
	var f = get_args(num)
	if not item is Item:
		return [state.error, '[设置不透明度:set_opacity] 目标必须是物件']
	if not f is float:
		return [state.error, '[设置不透明度:set_opacity] 不透明度需使用浮点数表示']
	item.opacity = f
	print('[设置不透明度:set_opacity] {0}, {1}'.format([target, num]))



func command_set_collider(target, bol):
	var item = get_args(target)
	var bo = get_args(bol)
	if not item is Item:
		return [state.error, '[设置碰撞:set_collider] 目标必须是物件']
	item.collider_switch = bo
	print('[设置碰撞:set_collider] {0}, {1}'.format([target, bol]))


func command_fade(target, num, tick):
	var item = get_args(target)
	var f = get_args(num)
	var t = get_args(tick)
	if not item is Item:
		return [state.error, '[淡入淡出:fade] 目标必须是物件']
	if not f is float and not f is int:
		return [state.error, '[淡入淡出:fade] 不透明度需使用数字表示']
	if not t is int and not t is float:
		return [state.error, '[淡入淡出:fade] 淡出时间必须是tick数字']
	var tween = create_tween()
	tween.tween_property(item, "opacity", float(f), 0.05*float(t))
	print('[淡入淡出:fade] {0}, {1}, {2}'.format([target, num, tick]))


## 变量值转int
func command_int(vars_name, val):
	var o1 = get_args(val)
	var end = null
	if o1 is int:
		end = o1
	elif o1 is float:
		end = int(o1)
	elif o1 is String:
		end = o1.to_int()
	else:
		return [state.error, '[转整数:int] 不支持的类型']
	process['vars'][_src(vars_name)] = end
	print('[转整数:int] {0}, {1}'.format([vars_name, val]))

## 变量值转float
func command_float(vars_name, val):
	var o1 = get_args(val)
	var end = null
	if o1 is int:
		end = float(o1)
	elif o1 is float:
		end = o1
	elif o1 is String:
		end = o1.to_float()
	else:
		return [state.error, '[转浮点数:float] 不支持的类型']
	process['vars'][_src(vars_name)] = end
	print('[转浮点数:float] {0}, {1}'.format([vars_name, val]))

## 变量值转string
func command_str(vars_name, val):
	var o1 = get_args(val)
	process['vars'][_src(vars_name)] = str(o1)
	print('[转字符串:str] {0}, {1}'.format([vars_name, val]))


## 获取字符串长度 / 数组大小 / 字典大小
func command_len(vars_name, data):
	var o1 = get_args(data)
	var end = null
	if o1 is String:
		end = o1.length()
	elif o1 is Array or o1 is Dictionary:
		end = o1.size()
	else:
		return [state.error, '[获取长度:len] 只支持字符串、数组或字典']
	process['vars'][_src(vars_name)] = end
	print('[获取长度:len] {0}, {1}'.format([vars_name, data]))


## 检查物件是否在运行中（调度池或调用链上还有它的帧）
func command_running(vars_name, target):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[运行检查:running] 目标必须是物件']
	process['vars'][_src(vars_name)] = _is_object_running(item)
	print('[运行检查:running] {0}, {1}'.format([vars_name, target]))


## 为物件添加标签（重复添加无效）
func command_add_tag(target, tag):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[添加标签:add_tag] 目标必须是物件']
	var t = get_args(tag)
	if not t is String:
		return [state.error, '[添加标签:add_tag] 标签必须是字符串']
	if not item.has_tag(t):
		item.tags.append(t)
	print('[添加标签:add_tag] {0}, {1}'.format([target, tag]))


## 为物件去除标签（不存在则无事发生）
func command_remove_tag(target, tag):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[移除标签:remove_tag] 目标必须是物件']
	var t = get_args(tag)
	if not t is String:
		return [state.error, '[移除标签:remove_tag] 标签必须是字符串']
	item.tags.erase(t)
	print('[移除标签:remove_tag] {0}, {1}'.format([target, tag]))


## 获取物件标签列表（存为数组）
func command_get_tags(vars_name, target):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[标签列表:get_tags] 目标必须是物件']
	process['vars'][_src(vars_name)] = Array(item.tags)
	print('[标签列表:get_tags] {0}'.format([vars_name]))


## 检查物件是否有标签
func command_has_tag(vars_name, target, tag):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[检查标签:has_tag] 目标必须是物件']
	var t = get_args(tag)
	if not t is String:
		return [state.error, '[检查标签:has_tag] 标签必须是字符串']
	process['vars'][_src(vars_name)] = item.has_tag(t)
	print('[检查标签:has_tag] {0}, {1}, {2}'.format([vars_name, target, tag]))


## 数组+数组=桥接；字符串+字符串=拼接；数组+字符串|字符串+数组=join函数；
## 字典+字典=融合，后者优先保留自己内容
func command_join(vars_name, a, b):
	var o1 = get_args(a)
	var o2 = get_args(b)
	var end = null
	if o1 is Array and o2 is Array:
		end = o1.duplicate()
		end.append_array(o2)
	elif o1 is String and o2 is String:
		end = o1 + o2
	elif o1 is Array and o2 is String:
		end = _join_array(o1, o2)
	elif o1 is String and o2 is Array:
		end = _join_array(o2, o1)
	elif o1 is Dictionary and o2 is Dictionary:
		end = o1.duplicate(true)
		end.merge(o2, true)   # 后者优先：b 的键覆盖 a
	else:
		return [state.error, '[拼接:join] 不支持的类型组合']
	process['vars'][_src(vars_name)] = end
	print('[拼接:join] {0}, {1}, {2}'.format([vars_name, a, b]))


func _join_array(arr: Array, sep) -> String:
	var packed := PackedStringArray()
	for e in arr:
		packed.append(str(e))
	return str(sep).join(packed)


## godot 的 in 运算符：值在数组中 / 键在字典中 / 子串在字符串中
func command_in(vars_name, val, container):
	var needle = get_args(val)
	var hay = get_args(container)
	var end: bool = false
	if hay is Array:
		end = needle in hay
	elif hay is Dictionary:
		end = hay.has(needle)
	elif hay is String:
		end = hay.contains(str(needle))
	else:
		return [state.error, '[包含:in] 容器必须是数组、字典或字符串']
	process['vars'][_src(vars_name)] = end
	print('[包含:in] {0}, {1}, {2}'.format([vars_name, val, container]))


## 类型检查五连：结果存布尔
func command_is_int(vars_name, val):
	process['vars'][_src(vars_name)] = get_args(val) is int
	print('[类型检查:is_int] {0}, {1}'.format([vars_name, val]))


func command_is_float(vars_name, val):
	process['vars'][_src(vars_name)] = get_args(val) is float
	print('[类型检查:is_float] {0}, {1}'.format([vars_name, val]))


func command_is_string(vars_name, val):
	process['vars'][_src(vars_name)] = get_args(val) is String
	print('[类型检查:is_string] {0}, {1}'.format([vars_name, val]))


func command_is_array(vars_name, val):
	process['vars'][_src(vars_name)] = get_args(val) is Array
	print('[类型检查:is_array] {0}, {1}'.format([vars_name, val]))


func command_is_map(vars_name, val):
	process['vars'][_src(vars_name)] = get_args(val) is Dictionary
	print('[类型检查:is_map] {0}, {1}'.format([vars_name, val]))


## 遍历调度池与调用链，看物件还有没有未跑完的帧
func _is_object_running(o) -> bool:
	for N in schedule + anonymous_schedule:
		var Na: Variant = N
		while Na != null:
			if Na.get('object') == o:
				return true
			Na = Na.get('next_call')
	return false


## 让一个物件淡出消失
func command_fade_out(target, tick):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[淡出:fade_out] 目标必须是物件']
	var t = get_args(tick)
	if not t is int:
		return [state.error, '[淡出:fade_out] 淡出时间必须是整数tick']
	item.delete_self(item.delete_eff.fade_out, t)
	print('[淡出:fade_out] {0}, {1}'.format([target, tick]))


## 让一个物件噪声溶解消失
func command_dissolve(target, tick=20):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[溶解器:dissolve] 目标必须是物件']
	var t = get_args(tick)
	if not t is int:
		return [state.error, '[溶解器:dissolve] 溶解时间必须是整数tick']
	item.delete_self(item.delete_eff.dissolve, t)
	print('[溶解器:dissolve] {0}, {1}'.format([target, tick]))


## 让一个物件震动（震动期间无法移动）
func command_shake(target, frame, distance):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[震动器:shake] 目标必须是物件']
	var tf = get_args(frame)
	if not tf is int or tf <= 0:
		return [state.error, '[震动器:shake] 震动时长必须是正整数帧']
	var d = get_args(distance)
	if not (d is int or d is float):
		return [state.error, '[震动器:shake] 震动幅度必须是数字']
	item.shake(tf, d)
	print('[震动器:shake] {0}, {1}, {2}'.format([target, frame, distance]))


## 让一个物件瞬间消失
func command_del_item(target):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[删除物件:del_item] 目标必须是物件']
	item.delete_self(Item.delete_eff.none)
	print('[删除物件:del_item] {0}'.format([target]))


## 获取全图所有物件的引用数组
func command_all_item(vars, tags=''):
	var t = get_args(tags)
	var list = GameData.base_map.Items.get_children()
	if t != '':
		var l = []
		for item in list:
			if t in item.tags:
				l.append(item)
		list = l
	process['vars'][_src(vars)] = list
	print('[获取全物件:all_item] {0}, {1}'.format([vars, tags]))

## 获取物件在某个位置的字面，使用全局坐标
func command_get_item_char(vars, target, pos):
	var it = get_args(target)
	if not it is Item:
		return [state.error, '[获取物件坐标字面:get_item_char] 目标必须是物件']
	var po = get_args(pos)
	if not po is Array:
		return [state.error, '[获取物件坐标字面:get_item_char] 需要一个全局坐标点']
	process['vars'][_src(vars)] = GameData.base_map.get_text(it, Vector2i(po[0], po[1]))
	print('[获取物件坐标字面:get_item_char] {0}, {1}, {2}'.format([vars, target, pos]))

## 获取某个坐标的字面，使用全局坐标
func command_get_char(vars, pos):
	var po = get_args(pos)
	if not po is Array:
		return [state.error, '[获取地图坐标字面:get_char] 需要一个全局坐标点']
	var nodes:Array = GameData.base_map.Items.get_children()
	if nodes.size() == 0:
		print('[获取地图坐标字面:get_char] 未获取到字面')
		return
	nodes.sort_custom(func (a:Item, b:Item):
		return a.z_index < b.z_index
	)
	process['vars'][_src(vars)] = GameData.base_map.get_text(nodes.get(0), Vector2i(po[0], po[1]))


func command_set_text(target, text):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[设置字面:set_text] 目标必须是物件']
	var text_C = get_args(text)
	if not text_C is String:
		return [state.error, '[设置字面:set_text] 字面需为字符串']
	item.text = text_C
	print('[设置字面:set_text] {0}, {1}'.format([target, text]))


func command_get_text(vars, target):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[读取字面:get_text] 目标必须是物件']
	process['vars'][_src(vars)] = item.text
	print('[读取字面:get_text] {0}, {1}'.format([vars, target]))



## 获取物件位置
func command_get_pos(vars, item):
	var it = get_args(item)
	if not it is Item:
		return [state.error, '[获取物件位置:get_pos] 目标必须是物件']
	process['vars'][_src(vars)] = [it.pos.x, it.pos.y]
	print('[获取物件位置:get_pos] {0}, {1}'.format([vars, item]))

## 获取物件颜色
func command_get_color(vars, item):
	var it = get_args(item)
	if not it is Item:
		return [state.error, '[获取物件颜色:get_color] 目标必须是物件']
	process['vars'][_src(vars)] = [
		it.text_color.r,
		it.text_color.g,
		it.text_color.b,
		it.text_color.a
	]
	print('[获取物件颜色:get_color] {0}, {1}'.format([vars, item]))

## 获取物件不透明度
func command_get_opacity(vars, item):
	var it = get_args(item)
	if not it is Item:
		return [state.error, '[获取物件不透明度:get_opacity] 目标必须是物件']
	process['vars'][_src(vars)] = it.opacity
	print('[获取物件不透明度:get_opacity] {0}, {1}'.format([vars, item]))

## 颜色插值渐变
func command_gradient(target, color, tick):
	var item = get_args(target)
	var f = get_args(color)
	var t = get_args(tick)
	if not item is Item:
		return [state.error, '[颜色渐变:gradient] 目标必须是物件']
	if not f is Array:
		return [state.error, '[颜色渐变:gradient] 颜色需使用 数组 表示']
	if not t is int:
		return [state.error, '[颜色渐变:gradient] 渐变时间必须是整数tick']
	var col = [f.get(0), f.get(1), f.get(2), f.get(3)]
	for i in range(col.size()):
		if col[i] == null:
			col[i] = 1.0
	var c = Color(col[0], col[1], col[2], col[3])
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(item, "text_color:r", c.r, 0.05*t)
	tween.tween_property(item, "text_color:g", c.g, 0.05*t)
	tween.tween_property(item, "text_color:b", c.b, 0.05*t)
	tween.tween_property(item, "text_color:a", c.a, 0.05*t)
	print('[颜色渐变:gradient] ', target, ', ', color, ', ', tick)

## 获取一个随机整数
func command_randi(vars, min, max):
	var n = get_args(min)
	if not n is int:
		return [state.error, '[获取随机整值:randi] 无效的整数区间']
	var x = get_args(max)
	if not x is int:
		return [state.error, '[获取随机整值:randi] 无效的整数区间']
	process['vars'][_src(vars)] = randi_range(n,x)
	print('[获取随机整值:randomi] {0}, {1}, {2}'.format([vars, min, max]))

## 获取一个随机浮点数
func command_randf(vars, minf, maxf):
	var n = get_args(minf)
	if not (n is int or n is float):
		return [state.error, '[获取随机值:randf] 无效的数字区间']
	var x = get_args(maxf)
	if not (x is int or x is float):
		return [state.error, '[获取随机值:randf] 无效的数字区间']
	process['vars'][_src(vars)] = randf_range(n,x)
	print('[获取随机值:randomf] {0}, {1}, {2}'.format([vars, minf, maxf]))

## 创建一个物件
func command_new_item(data, fade_in=false, tick=20, vars=null):
	var json = get_args(data)
	if json == null:
		return [state.error, '[创建物件:new_item] 属性解析失败']
	if not json is Dictionary:
		return [state.error, '[创建物件:new_item] 物件定义数据不是字典']
	var item: Item = GameData.item_object.instantiate()
	GameData.base_map.Items.add_child(item)
	if json.has('name') and json['name'] is String:
		item.name = json['name']
	item.system = GameData.base_map
	var pos = json.get('pos', [0, 0])
	if not (pos is Array) or len(pos) != 2:
		GameData.base_map.Items.remove_child(item)
		item.queue_free()
		return [state.error, '[创建物件:new_item] 声明时发现坐标格式错误']
	item.init_item_data(
		json.get('text', ''),
		Vector2i(int(pos[0]), int(pos[1])),
		json.get('text_color', "#FFFFFFFF"),
		json.get('backrect_opacity', 1.0),
		json.get('opacity', 1.0),
		json.get('can_push', false),
		json.get('can_delete', false),
		json.get('can_split', false),
		json.get('allow_push_ability', false),
		json.get('allow_delete_ability', false),
		json.get('allow_split_ability', false),
		json.get('command_list', ""),
		json.get('fusion_table', ""),
		json.get('layer', "mid"),
		json.get('tags', []),
		json.get('tilt_effect', false),
		json.get('animation', false),
		json.get('level', 0),
		json.get('show_direction_marker', false),
		json.get('footsteps', false)
	)
	item.compile(item.command_list)
	item.execute("on_start")
	var fade = get_args(fade_in)
	if fade:
		var t = get_args(tick)
		item.opacity = 0
		var tween = create_tween()
		tween.tween_property(item, "opacity", 1.0, 0.05*t)
	if vars != null:
		process['vars'][_src(vars)] = item
	print('[创建物件:new_item] {0}, {1}, {2}, {3}'.format([data, fade_in, tick, vars]))



func command_copy_item(target, data, fade_in=false, tick=20, vars=null):
	var item: Item = get_args(target)
	if not item is Item:
		return [state.error, '[复制物件:copy_item] 属性解析失败']
	var json = get_args(data)
	if json == null:
		return [state.error, '[复制物件:copy_item] 属性解析失败']
	if not json is Dictionary:
		return [state.error, '[复制物件:copy_item] 物件定义数据不是字典']
	var copy_item = item.duplicate()
	GameData.base_map.Items.add_child(copy_item)
	if json.has('name') and json['name'] is String:
		copy_item.name = json['name']
	copy_item.system = GameData.base_map
	if json.has('pos'):
		var pos = json.get('pos')
		if not (pos is Array) or len(pos) != 2:
			GameData.base_map.Items.remove_child(copy_item)
			copy_item.queue_free()
			return [state.error, '[复制物件:copy_item] 声明时发现坐标格式错误']
		copy_item.pos = Vector2i(pos[0], pos[1])
	if json.has('text'):
		copy_item.text = json.get('text')
	if json.has('text_color'):
		copy_item.text_color = json.get('text_color')
	if json.has('backrect_opacity'):
		copy_item.backrect_opacity = json.get('backrect_opacity')
	if json.has('opacity'):
		copy_item.opacity = json.get('opacity')
	if json.has('can_push'):
		copy_item.can_push = json.get('can_push')
	if json.has('can_delete'):
		copy_item.can_delete = json.get('can_delete')
	if json.has('can_split'):
		copy_item.can_split = json.get('can_split')
	if json.has('allow_push_ability'):
		copy_item.allow_push_ability = json.get('allow_push_ability')
	if json.has('allow_delete_ability'):
		copy_item.allow_delete_ability = json.get('allow_delete_ability')
	if json.has('allow_split_ability'):
		copy_item.allow_split_ability = json.get('allow_split_ability')
	if json.has('command_list'):
		copy_item.command_list = json.get('command_list')
		copy_item.compile(copy_item.command_list)
	if json.has('fusion_table'):
		copy_item.fusion_table = json.get('fusion_table')
	if json.has('layer'):
		copy_item.layer = json.get('layer')
	if json.has('tags'):
		copy_item.tags = json.get('tags')
	if json.has('tilt_effect'):
		copy_item.tilt_effect = json.get('tilt_effect')
	if json.has('animation'):
		copy_item.animation = json.get('animation')
	if json.has('level'):
		copy_item.level = json.get('level')
	if json.has('show_direction_marker'):
		copy_item.show_direction_marker = json.get('show_direction_marker')
	if json.has('footsteps'):
		copy_item.footsteps = json.get('footsteps')
	copy_item.execute("on_start")
	var fade = get_args(fade_in)
	if fade:
		var t = get_args(tick)
		copy_item.opacity = 0
		var tween = create_tween()
		tween.tween_property(copy_item, "opacity", 1.0, 0.05*t)
	if vars != null:
		process['vars'][_src(vars)] = copy_item
	print('[复制物件:copy_item] {0}, {1}, {2}, {3}, {4}'.format([target, data, fade_in, tick, vars]))



var tween_queue_c = {
	'type': "property|callback|interval|shader",
	'ease': "in_out|in|out|out_in",
	'mode': "linear|sine|quint|quart|quad|expo|elastic|cubic|circ|bounce|back|spring",
	'delay': 0.0,
	'parallel': false,
	'par': '...',
	'val': '...',
	'time': 0.0,
	'target': '...',
	'method': '...',
	'args': []
}



var tween_ease = {
	'in_out': Tween.EASE_IN_OUT,
	'in': Tween.EASE_IN,
	'out': Tween.EASE_OUT,
	'out_in': Tween.EASE_OUT_IN
}



var tween_trans = {
	'linear': Tween.TRANS_LINEAR,
	'sine': Tween.TRANS_SINE,
	'quint': Tween.TRANS_QUINT,
	'quart': Tween.TRANS_QUART,
	'quad': Tween.TRANS_QUAD,
	'expo': Tween.TRANS_EXPO,
	'elastic': Tween.TRANS_ELASTIC,
	'cubic': Tween.TRANS_CUBIC,
	'circ': Tween.TRANS_CIRC,
	'bounce': Tween.TRANS_BOUNCE,
	'back': Tween.TRANS_BACK,
	'spring': Tween.TRANS_SPRING
}

func command_tween(tween_queue, wait=false, tween_object_vars=null):
	var t2 = get_args(tween_queue)
	if not t2 is Array:
		return [state.error, '[补间:tween] 第二参数应为数组']
	var _tween = create_tween()

	for ti in t2:
		if not ti is Dictionary:
			_tween.kill()
			return [state.error, '[补间:tween] 队列内的项应为字典']
		var t: Dictionary = ti
		var type = t.get('type')

		if type == null:
			_tween.kill()
			return [state.error, '[补间:tween] 队列内发现缺少操作类型的项']
		var ease = t.get('ease', 'in_out')
		var mode = t.get('mode', 'linear')

		if not tween_ease.has(ease):
			_tween.kill()
			return [state.error, '[补间:tween] 未知的ease: {0}'.format([ease])]

		if not tween_trans.has(mode):
			_tween.kill()
			return [state.error, '[补间:tween] 未知的trans: {0}'.format([mode])]

		var delay = t.get('delay')
		if delay != null and not (delay is int or delay is float):
			_tween.kill()
			return [state.error, '[补间:tween] delay必须为数字']

		var parallel = t.get('parallel', false)
		match type:

			'property':
				var par = t.get('par')
				if par == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，property需要par键']
				if not par is String:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内参数类型错误，par应为字符串']

				var target = t.get('target')
				if target == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，property需要target键']
				if not target is Object:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内参数类型错误，target应为Object']

				var val = t.get('val')
				if val == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，property需要val键']

				var cur = target.get_indexed(par)

				if cur is Vector2 and val is Array:
					if val.size() < 2:
						_tween.kill()
						return [state.error, '[补间:tween] Vector2需要 大小至少为2的数组 才能构建']
					val = Vector2(float(val[0]), float(val[1]))
				elif cur is Vector2i and val is Array:
					if val.size() < 2:
						_tween.kill()
						return [state.error, '[补间:tween] Vector2i需要 大小至少为2的数组 才能构建']
					val = Vector2i(int(val[0]), int(val[1]))
				elif cur is Color and val is Array:
					if val.size() < 4:
						_tween.kill()
						return [state.error, '[补间:tween] Color需要 大小至少为4的数组 才能构建']
					val = Color(float(val[0]), float(val[1]), float(val[2]), float(val[3]))
				elif cur is Rect2 and val is Array:
					if val.size() < 4:
						_tween.kill()
						return [state.error, '[补间:tween] Rect2需要 大小至少为4的数组 才能构建']
					val = Rect2(float(val[0]), float(val[1]), float(val[2]), float(val[3]))
				elif cur is Rect2i and val is Array:
					if val.size() < 4:
						_tween.kill()
						return [state.error, '[补间:tween] Rect2i需要 大小至少为4的数组 才能构建']
					val = Rect2i(int(val[0]), int(val[1]), int(val[2]), int(val[3]))

				if typeof(val) != typeof(cur):
					_tween.kill()
					return [state.error, '[补间:tween] 补间目标值和当前值不是同一类型']
				var time = t.get('time')
				if time == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，property需要time键（秒）']
				if not (time is int or time is float):
					_tween.kill()
					return [state.error, '[补间:tween] time只能为数字（秒）']
				if delay == null:
					if parallel:
						_tween.parallel().tween_property(target, par, val, time) \
							.set_ease(tween_ease[ease]).set_trans(tween_trans[mode])
					else:
						_tween.tween_property(target, par, val, time) \
							.set_ease(tween_ease[ease]).set_trans(tween_trans[mode])
				else:
					if parallel:
						_tween.parallel().tween_property(target, par, val, time) \
							.set_ease(tween_ease[ease]).set_trans(tween_trans[mode]).set_delay(delay)
					else:
						_tween.tween_property(target, par, val, time) \
							.set_ease(tween_ease[ease]).set_trans(tween_trans[mode]).set_delay(delay)

			'callback':
				var source = t.get('code')
				if source == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，callback需要code键']
				if not source is String:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内参数类型错误，code应为代码字符串']
				var args = t.get('args')
				if args == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，callback需要args键']
				if not args is Array:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内参数类型错误，args应为数组']
				if delay == null:
					if parallel:
						_tween.parallel().tween_callback(
							func ():
								anonymous_executor(source, args)
						)
					else:
						_tween.tween_callback(
							func ():
								anonymous_executor(source, args)
						)
				else:
					if parallel:
						_tween.parallel().tween_callback(
							func ():
								anonymous_executor(source, args)
						).set_delay(delay)
					else:
						_tween.tween_callback(
							func ():
								anonymous_executor(source, args)
						).set_delay(delay)

			'interval':
				var time = t.get('time')
				if time == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，interval需要time键（秒）']
				if not (time is int or time is float):
					_tween.kill()
					return [state.error, '[补间:tween] time只能为数字（秒）']
				_tween.tween_interval(time)

			'shader':
				var target = t.get('target')
				if target == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，shader需要target键']
				# 取 ShaderMaterial：Item 用 effect_layer 当前材质，
				# 用户与官方效果共用这一材质槽；其他 CanvasItem 用自身 material
				var mat: ShaderMaterial = null
				if target is Item:
					if target.effect != null:
						mat = target.effect.material as ShaderMaterial
				elif target is CanvasItem:
					mat = target.material as ShaderMaterial
				if mat == null:
					_tween.kill()
					return [state.error, '[补间:tween] shader类型的target没有ShaderMaterial']
				var par = t.get('par')
				if par == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，shader需要par键']
				if not par is String:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内参数类型错误，par应为字符串']
				var val = t.get('val')
				if val == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，shader需要val键']
				var time = t.get('time')
				if time == null:
					_tween.kill()
					return [state.error, '[补间:tween] 队列内缺少足够参数，shader需要time键（秒）']
				if not (time is int or time is float):
					_tween.kill()
					return [state.error, '[补间:tween] time只能为数字（秒）']
				# from：缺省读当前 uniform 值；未赋值过时 get_shader_parameter 返回 null
				# （Godot API 读不到 shader 里的默认值），按声明类型取零值起点
				var from = t.get('from', null)
				if from == null:
					from = mat.get_shader_parameter(par)
				if from == null:
					var info := _shader_uniform_info(mat.shader, par)
					if info.is_empty():
						_tween.kill()
						return [state.error, '[补间:tween] uniform "%s" 未在着色器里声明' % par]
					from = _zero_shader_parameter(int(info.get('type', 0)))
					if from == null:
						_tween.kill()
						return [state.error, '[补间:tween] uniform "%s" 的类型不支持补间' % par]
				# 类型统一：标量 / Vector2 / Vector3 / Vector4 / Color
				if from is float or from is int:
					if not (val is float or val is int):
						_tween.kill()
						return [state.error, '[补间:tween] uniform "%s" 是标量，val需数字' % par]
					from = float(from)
					val = float(val)
				elif from is Vector2:
					if not (val is Array and (val as Array).size() >= 2):
						_tween.kill()
						return [state.error, '[补间:tween] uniform "%s" 是Vector2，val需长度≥2数组' % par]
					val = Vector2(float(val[0]), float(val[1]))
				elif from is Vector3:
					if not (val is Array and (val as Array).size() >= 3):
						_tween.kill()
						return [state.error, '[补间:tween] uniform "%s" 是Vector3，val需长度≥3数组' % par]
					val = Vector3(float(val[0]), float(val[1]), float(val[2]))
				elif from is Vector4:
					if not (val is Array and (val as Array).size() >= 4):
						_tween.kill()
						return [state.error, '[补间:tween] uniform "%s" 是Vector4，val需长度≥4数组' % par]
					val = Vector4(float(val[0]), float(val[1]), float(val[2]), float(val[3]))
				elif from is Color:
					if not (val is Array and (val as Array).size() >= 4):
						_tween.kill()
						return [state.error, '[补间:tween] uniform "%s" 是Color，val需长度≥4数组' % par]
					val = Color(float(val[0]), float(val[1]), float(val[2]), float(val[3]))
				elif typeof(val) != typeof(from):
					_tween.kill()
					return [state.error, '[补间:tween] uniform "%s" 补间值与当前值类型不符' % par]
				var setter := func(v): mat.set_shader_parameter(par, v)
				if delay == null:
					if parallel:
						_tween.parallel().tween_method(setter, from, val, time) \
							.set_ease(tween_ease[ease]).set_trans(tween_trans[mode])
					else:
						_tween.tween_method(setter, from, val, time) \
							.set_ease(tween_ease[ease]).set_trans(tween_trans[mode])
				else:
					if parallel:
						_tween.parallel().tween_method(setter, from, val, time) \
							.set_ease(tween_ease[ease]).set_trans(tween_trans[mode]).set_delay(delay)
					else:
						_tween.tween_method(setter, from, val, time) \
							.set_ease(tween_ease[ease]).set_trans(tween_trans[mode]).set_delay(delay)

			_:
				_tween.kill()
				return [state.error, '[补间:tween] 未知的操作类型: {0}'.format([type])]

	if _tween and tween_object_vars != null:
		process['vars'][_src(tween_object_vars)] = _tween

	# 阻塞等待：沿用帧内布尔标记协议（同打字机 type_busy）。
	# finished 回调放行；返回 1 停住本轮推进，之后由 _tick 的 tween_busy 闸门接管。
	# 空队列零时长，直接放行不做阻塞。
	if get_args(wait) and not t2.is_empty():
		if not _tween.is_valid():
			return [state.normal, '[补间:tween] 补间已失效，无法阻塞等待']
		var frame: Dictionary = process
		frame['tween_busy'] = true
		frame['tween_obj'] = _tween   # 存引用，stop_tween 强杀时靠它匹配放行
		_tween.finished.connect(
			func ():
				frame['tween_busy'] = false
		)
		return 1


## 停止一个补间对象；若它正阻塞某个帧，同步放行（kill 不触发 finished）
func command_stop_tween(tween_object):
	if not process['vars'].has(tween_object):
		return [state.error, '[停止补间:stop_tween] 变量 {0} 不存在'.format([tween_object])]
	var _tween = process['vars'][_src(tween_object)]
	if not _tween is Tween:
		return [state.error, '[停止补间:stop_tween] 参数不是有效的tween对象']
	if _tween.is_valid():
		_tween.kill()
	# 扫两种调度池与调用链，放行阻塞在这个 tween 上的帧
	for N in schedule + anonymous_schedule:
		var Na: Variant = N
		while Na != null:
			if Na.get('tween_busy', false) and Na.get('tween_obj') == _tween:
				Na['tween_busy'] = false
				Na.erase('tween_obj')
			Na = Na.get('next_call')
	print('[停止补间:stop_tween] {0}'.format([tween_object]))


## 寻路：物件自主走到目标点（goto(item, pos, wait, call)）
## wait=true 时沿用帧内布尔协议阻塞解释器帧，物件到达后放行；false 发射即忘
func command_goto(item, target_pos, wait=false, call_item=null):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[前往:goto] 移动对象必须是一个物件']
	var o2 = get_args(target_pos)
	if o2 is Array:
		if o2.size() < 2:
			return [state.error, '[前往:goto] pos数组至少要有两个元素']
		o2 = Vector2i(int(o2[0]), int(o2[1]))
	if not o2 is Vector2i:
		return [state.error, '[前往:goto] 目标点必须是 [x,y] 数组或 Vector2i']
	var w = get_args(wait)
	if w == null or not (w is bool):
		w = false
	var c = get_args(call_item)
	if c != null and not c is Item:
		return [state.error, '[前往:goto] call必须是物件对象']
	print('[前往:goto] {0}, {1}, {2}, {3}'.format([item, o2, w, call_item]))
	if w:
		var frame: Dictionary = process
		frame['goto_busy'] = true
		o1.goto_frame = frame      # 物件中途被删时 _exit_tree 放行
		o1.goto(o2, c, func ():
			frame['goto_busy'] = false
		)
		return 1
	o1.goto(o2, c)


## 往物件的移动序列尾部追加一个事件（字典：{command, args}）
func command_add_move_event(item, event):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[添加移动事件:add_move_event] 移动对象必须是一个物件']
	var o2 = get_args(event)
	if not o2 is Dictionary:
		return [state.error, '[添加移动事件:add_move_event] 事件必须是字典']
	if o2.get('command') == null:
		return [state.error, '[添加移动事件:add_move_event] 事件缺少command键']
	o1.move_events.append(o2)
	print('[添加移动事件:add_move_event] {0}, {1}'.format([item, o2]))


## 从物件的移动序列弹出指定索引的事件，缺省弹出最后一个
func command_pop_move_event(item, index=null):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[弹出移动事件:pop_move_event] 移动对象必须是一个物件']
	var i = get_args(index) if index != null else -1
	if i == null:
		i = -1
	if not i is int:
		return [state.error, '[弹出移动事件:pop_move_event] 索引必须是整数']
	if i < 0 or i >= o1.move_events.size():
		return [state.error, '[弹出移动事件:pop_move_event] 索引越界']
	var ev = o1.move_events.pop_at(i)
	print('[弹出移动事件:pop_move_event] {0}, {1}, {2}'.format([item, i, ev]))


## 清空物件的移动序列队列，游标归零（序列运行中也可清，跑完当前事件后自然收尾或从头循环）
func command_clear_move_event(item):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[清空移动事件:clear_move_event] 移动对象必须是一个物件']
	o1.move_events.clear()
	o1.index = 0
	print('[清空移动事件:clear_move_event] {0}'.format([item]))


## 启动物件的移动序列，序列跑完后物件回到空闲
func command_start_move(item):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[启动移动:start_move] 移动对象必须是一个物件']
	if not o1.start_move():
		print('[启动移动:start_move] warning: {0} 的移动序列已在运行中'.format([item]))
		return
	print('[启动移动:start_move] {0}'.format([item]))


## 设置移动序列的循环开关
func command_loop_move(item, on):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[循环移动:loop_move] 移动对象必须是一个物件']
	var v = get_args(on)
	if not v is bool:
		return [state.error, '[循环移动:loop_move] 循环开关必须是 true/false']
	o1.loop = v
	print('[循环移动:loop_move] {0}, {1}'.format([item, v]))


## 停止物件的移动序列（当前事件走完即停）
func command_stop_move(item):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[停止移动:stop_move] 移动对象必须是一个物件']
	o1.stop_move()
	print('[停止移动:stop_move] {0}'.format([item]))


## 通过位置获取物件
func command_get_item(vars, pos):
	var p = get_args(pos)
	if not p is Array or p.size() != 2:
		return [state.error, '[获取物件:get_item] 构造Vec2需要一个大小为2的数组']
	p = Vector2i(int(p[0]), int(p[1]))
	var target = GameData.base_map.get_item(p)
	process['vars'][_src(vars)] = target
	print('[获取物件:get_item] {0}, {1}'.format([vars, pos]))


## 创建一个爆炸特效
func command_boom(pos, size):
	var p = get_args(pos)
	if not p is Array or p.size() != 2:
		return [state.error, '[爆炸:boom] 构造Vec2i需要一个大小为2的数组']
	p = Vector2i(int(p[0]), int(p[1]))
	var s = get_args(size)
	if not s is Array or s.size() != 2:
		return [state.error, '[爆炸:boom] 构造Vec2需要一个大小为2的数组']
	s = Vector2(float(s[0]), float(s[1]))
	var boom = GameData.animation_object['boom'].instantiate()
	boom.z_index = 4001
	GameData.base_map.add_child(boom)
	print('[爆炸:boom] {0}, {1}'.format([pos, size]))


func command_play_animation(item, animation_name):
	var o1 = get_args(item)
	if not o1 is Item:
		return [state.error, '[播放动画:play_animation] 需要一个物件作为媒介']
	var o2 = get_args(animation_name)
	if not o2 is String:
		return [state.error, '[播放动画:play_animation] 动画名称需要字符串']
	if not GameData.animation_list.has(o2):
		return [state.error, '[播放动画:play_animation] 不存在该动画 {0} '.format([o2])]
	var animation_node = GameData.animation_object[GameData.animation_list[o2].get_slice('.', 0)].instantiate()
	if animation_node.has_method('start'):
		animation_node.start(GameData.animation_list[o2].get_slice('.', 1))

	var Rect: ColorRect = ColorRect.new()
	Rect.color = GameData.background_color
	Rect.size = Vector2(Item.block_w, Item.block_w)
	o1.get_node("SubViewport/offset/draw").add_child(Rect)
	o1.get_node("SubViewport/offset/draw").add_child(animation_node)

	animation_node.tree_exiting.connect(func (): Rect.queue_free())
	print('[播放动画:play_animation] {0}, {1}'.format([item, animation_name]))




func command_play_se(se_name, db=1.0):
	# 可选参数：省略用默认值；显式写 null 也按默认值（不把"没填"当成类型错误）
	if db == null:
		db = 1.0
	var o1 = get_args(se_name)
	if not o1 is String:
		return [state.error, '[播放音效:play_se] 音效名称需要字符串']
	if not GameData.user_se_list.has(o1):
		return [state.error, '[播放音效:play_se] 不存在该音效 {0} '.format([o1])]
	var o2 = get_args(db)
	if not o2 is float and not o2 is int:
		return [state.error, '[播放音效:play_se] 音量增倍必须是浮点数']
	var path = GameData.user_se_list[o1]
	# 音量增倍是线性倍率，Sound.play 吃的是 dB——这里做一次换算：
	# 1.0 = 满音量(0dB)、0.5 = -6dB、0 = 静音(-inf)；之前直接把倍率当
	# dB 传，0~1 之间怎么调都是满音量（bug 提交第 2 条）
	var vol_db := linear_to_db(maxf(float(o2), 0.0))
	if path[-1] == '/':
		Sound.play_random(path, vol_db)
	else:
		Sound.play(path, vol_db)


## —— BGM（Music 单例）——

## 播放/切换 BGM：play_bgm 常量名称 [db]——与 play_se 同设计，
## 名称查 GameData.user_bgm_list 得到真实路径（相对 sounds/bgm/）。
## 淡入淡出时间不在此指定，隐式吃 fade_in_bgm / fade_out_bgm 设定的
## 全局默认值（默认各 1.0 秒）；传 '' 停止当前 BGM
func command_play_bgm(path, db = 0.0):
	var o1 = get_args(path)
	if not o1 is String:
		return [state.error, '[播放BGM:play_bgm] 名称需要字符串']
	if o1 == '':
		Music.play_bgm('')
		print('[播放BGM:play_bgm] 停止当前BGM')
		return
	if not GameData.user_bgm_list.has(o1):
		return [state.error, '[播放BGM:play_bgm] 不存在该BGM {0} '.format([o1])]
	var d := 0.0
	if db != null:
		var o2 = get_args(db)
		if o2 == null or (not o2 is float and not o2 is int):
			return [state.error, '[播放BGM:play_bgm] db 需要数字']
		d = float(o2)
	Music.play_bgm(GameData.user_bgm_list[o1], d)
	print('[播放BGM:play_bgm] {0} db{1}（淡入{2} 淡出{3}）'.format([o1, d, Music.fade_in_time, Music.fade_out_time]))

## 淡入 BGM：fade_in_bgm 刻数 [目标db]——设定全局默认淡入时间并立即淡入
## （不传目标 = 回本曲设定音量）；之后 play_bgm 淡入新曲即用这个时间
## 刻数按 0.05 秒/刻换算（20 刻 = 1 秒），与 camera_move / camera_zoom 同单位
func command_fade_in_bgm(time, to_db = null):
	var o1 = get_args(time)
	if o1 == null or (not o1 is float and not o1 is int):
		return [state.error, '[淡入BGM:fade_in_bgm] 时间需要刻数']
	if o1 < 0:
		return [state.error, '[淡入BGM:fade_in_bgm] 时间刻数不能为负']
	var target = null
	if to_db != null:
		var o2 = get_args(to_db)
		if o2 == null or (not o2 is float and not o2 is int):
			return [state.error, '[淡入BGM:fade_in_bgm] 目标db需要数字']
		target = float(o2)
	Music.fade_in_bgm(float(o1) * 0.05, target)
	print('[淡入BGM:fade_in_bgm] {0}刻'.format([o1]))

## 淡出 BGM：fade_out_bgm 刻数——设定全局默认淡出时间并立即淡出
## （淡出结束自动停止）；之后 stop_bgm / play_bgm 换曲淡出旧曲即用这个时间
## 刻数按 0.05 秒/刻换算（20 刻 = 1 秒），与 camera_move / camera_zoom 同单位
func command_fade_out_bgm(time):
	var o1 = get_args(time)
	if o1 == null or (not o1 is float and not o1 is int):
		return [state.error, '[淡出BGM:fade_out_bgm] 时间需要刻数']
	if o1 < 0:
		return [state.error, '[淡出BGM:fade_out_bgm] 时间刻数不能为负']
	Music.fade_out_bgm(float(o1) * 0.05)
	print('[淡出BGM:fade_out_bgm] {0}刻'.format([o1]))

## 停止 BGM：按默认淡出时间（fade_out_bgm 设定）淡出后停，0 = 立即停
func command_stop_bgm():
	Music.stop_bgm()
	print('[停止BGM:stop_bgm]')


## —— 外置资源直连（play_user_* 系列，路径体系与 id/常量名体系无关）——

## 外置路径解析，支持四种写法：
##   外置资源://sounds/se/x.wav —— 前缀只作标记，按「外置资源」内路径找
##   外置资源/sounds/se/x.wav、sounds/se/x.wav —— 先当包根相对路径，再按外置资源内路径
##   x.wav —— 裸文件名，依次在 外置资源/、sounds/se/、sounds/bgm/、animations/ 下找
##   绝对路径 —— 直用
## 返回真实存在的路径（文件或文件夹），无效返回 ''
func _resolve_external_path(path: String) -> String:
	var p := path.strip_edges().replace('\\', '/')
	if p.is_empty():
		return ''
	# 自定义前缀先剥掉：「外置资源://...」否则会被当成带 scheme 的绝对路径
	for scheme: String in ['外置资源://', '外置资源:/', '外置资源/']:
		if p.begins_with(scheme):
			return _find_external(p.trim_prefix(scheme))
	if p.is_absolute_path() or p.contains(':'):
		return p if FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p) else ''
	if MapLoader.pack_root == '':
		return ''
	var direct: String = MapLoader.pack_root.path_join(p)
	if FileAccess.file_exists(direct) or DirAccess.dir_exists_absolute(direct):
		return direct
	return _find_external(p)

## 把路径归一成启动时登记的资源 id（相对 外置资源/sounds/se|bgm，去扩展名）。
## 供 play_user_* 直接命中 Sound.se_list / Music.external_bgm 的预载表，避免每次播放回硬盘读。
func _external_resource_id(path: String, kind: String) -> String:
	return MapLoader.external_resource_id(path, kind)

## 在「外置资源」下按 根 → sounds/se → sounds/bgm → animations → textures
## 顺序找相对路径（textures 给 add_shader_texture 用，其它指令命中图片会自行失败）
func _find_external(relative: String) -> String:
	if MapLoader.pack_root == '' or relative.is_empty():
		return ''
	var root: String = MapLoader.pack_root.path_join('外置资源')
	for sub: String in ['', 'sounds/se/', 'sounds/bgm/', 'animations/', 'textures/']:
		var candidate: String = root.path_join(sub + relative)
		if FileAccess.file_exists(candidate) or DirAccess.dir_exists_absolute(candidate):
			return candidate
	return ''

## 运行时加载外置图片（无导入元数据，走 Image.load_from_file）
func _load_external_image(path: String) -> Texture2D:
	var img := Image.load_from_file(path)
	if img == null:
		return null
	return ImageTexture.create_from_image(img)

## 文件夹里挑一个音频文件（直接子级，非递归；无则返回 ''）
func _pick_dir_audio(dir_path: String) -> String:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return ''
	var names: Array = []
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != '':
		if not dir.current_is_dir() and f.get_extension().to_lower() in ['wav', 'ogg', 'mp3']:
			names.append(dir_path.path_join(f))
		f = dir.get_next()
	dir.list_dir_end()
	if names.is_empty():
		return ''
	return names[randi() % names.size()]


## 播放外置音效：play_user_se 路径 [db]——路径相对地图包根（找不到再试
## 外置资源/ 前缀，也可写绝对路径）；指向文件夹 = 在其中随机挑一个音频文件。
## 与 play_se 的 id/常量名体系无关，就是直接放包里的文件
func command_play_user_se(path, db = 0.0):
	if db == null:
		db = 0.0
	var o1 = get_args(path)
	if not o1 is String:
		return [state.error, '[播放外置音效:play_user_se] 路径需要字符串']
	var o2 = get_args(db)
	if o2 == null or (not o2 is float and not o2 is int):
		return [state.error, '[播放外置音效:play_user_se] db 需要数字']
	# 启动时 Sound.register_external_dir 已把整棵 se 目录预载进 se_list：id 命中直接播。
	var id := _external_resource_id(o1, 'se')
	if not id.is_empty() and Sound.has(id):
		Sound.play(id, float(o2))
		print('[播放外置音效:play_user_se] {0} db{1}'.format([o1, o2]))
		return
	var p := _resolve_external_path(o1)
	if p == '':
		return [state.error, '[播放外置音效:play_user_se] 不存在该路径 {0} '.format([o1])]
	if DirAccess.dir_exists_absolute(p):
		var f := _pick_dir_audio(p)
		if f == '':
			return [state.error, '[播放外置音效:play_user_se] 文件夹里没有音频文件 {0} '.format([o1])]
		p = f
	Sound.play(p, float(o2))
	print('[播放外置音效:play_user_se] {0} db{1}'.format([o1, o2]))


## 播放外置 BGM：play_user_bgm 路径 [db]——路径解析同 play_user_se；
## 传 '' 停止当前 BGM；淡入淡出吃 fade_in_bgm / fade_out_bgm 全局默认。
## 与 play_bgm 的中文曲名体系无关，就是直接放包里的文件
func command_play_user_bgm(path, db = 0.0):
	if db == null:
		db = 0.0
	var o1 = get_args(path)
	if not o1 is String:
		return [state.error, '[播放外置BGM:play_user_bgm] 路径需要字符串']
	if o1 == '':
		Music.play_bgm('')
		print('[播放外置BGM:play_user_bgm] 停止当前BGM')
		return
	var o2 = get_args(db)
	if o2 == null or (not o2 is float and not o2 is int):
		return [state.error, '[播放外置BGM:play_user_bgm] db 需要数字']
	# 启动时登记在 Music.external_bgm（id → 路径），命中就不必先扫盘解析
	var id := _external_resource_id(o1, 'bgm')
	if not id.is_empty() and Music.external_bgm.has(id):
		Music.play_bgm(id, float(o2))
		print('[播放外置BGM:play_user_bgm] {0} db{1}'.format([o1, o2]))
		return
	var p := _resolve_external_path(o1)
	if p == '' or not FileAccess.file_exists(p):
		return [state.error, '[播放外置BGM:play_user_bgm] 不存在该文件 {0} '.format([o1])]
	Music.play_bgm(p, float(o2))
	print('[播放外置BGM:play_user_bgm] {0} db{1}'.format([o1, o2]))


## 播放外置动画：play_user_animation 配置字典 [, 引用变量]
## 配置字典键（只有 path 必填，其余缺省）：
##   path          动画登记 id（外置资源/animations/ 的登记名）优先，
##                 其次相对地图包根 / 绝对路径；
##                 指向文件 = 静态贴图常驻；指向文件夹 = 序列帧（文件名排序即帧序，
##                 建议补零命名 001.png 002.png），loop=false 播完一轮自动消失
##   size          [宽, 高] 单位格（1 格 = 60px），按首帧等比缩放，缺省 [1, 1]
##   pos           [x, y] 格坐标，缺省玩家所在格
##   rotation_deg  角度制，缺省 0
##   fps           帧率，缺省 8
##   loop          是否循环，缺省 false
## 第二参写变量名：把生成的 Sprite2D 节点存进 process['vars']，
## 供 tween / stop_tween 等按 Godot 节点对象控制（同 tween 的引用变量）。
func command_play_user_animation(config, vars_name = null):
	var cfg = get_args(config)
	if not cfg is Dictionary:
		return [state.error, '[播放外置动画:play_user_animation] 第一参数需要配置字典']
	# 字典字面量在 BUILD_DICT 时各值已逐个求值，这里直接用，不再二次 get_args
	var o1 = cfg.get('path')
	if o1 == null or not o1 is String:
		return [state.error, '[播放外置动画:play_user_animation] 配置字典需要 path（字符串）']
	# 路径解析：登记 id 优先，再走通用外置路径解析
	var p: String = GameData.external_animations.get(o1, '')
	if p == '':
		p = _resolve_external_path(o1)
	if p == '':
		return [state.error, '[播放外置动画:play_user_animation] 不存在该路径 {0} '.format([o1])]
	# 装帧：文件夹 = 序列帧；文件 = 单张静态贴图
	var frames: Array[Texture2D] = []
	if DirAccess.dir_exists_absolute(p):
		var dir := DirAccess.open(p)
		if dir == null:
			return [state.error, '[播放外置动画:play_user_animation] 文件夹打开失败 {0} '.format([o1])]
		var names: Array = []
		dir.list_dir_begin()
		var f := dir.get_next()
		while f != '':
			if not dir.current_is_dir() and f.get_extension().to_lower() in ['png', 'jpg', 'jpeg', 'webp']:
				names.append(f)
			f = dir.get_next()
		dir.list_dir_end()
		names.sort()   # 文件名排序即帧序（补零命名保证数字顺序）
		for n in names:
			var tex := _load_external_image(p.path_join(n))
			if tex != null:
				frames.append(tex)
	else:
		var tex := _load_external_image(p)
		if tex == null:
			return [state.error, '[播放外置动画:play_user_animation] 不支持的图片文件 {0} '.format([o1])]
		frames.append(tex)
	if frames.is_empty():
		return [state.error, '[播放外置动画:play_user_animation] 没有可用帧图 {0} '.format([o1])]
	# 可选参数解析（大小/位置/旋转/帧率/循环），从字典取
	var s := Vector2.ONE
	if cfg.has('size') and cfg['size'] != null:
		var os = cfg['size']
		if not os is Array or os.size() != 2:
			return [state.error, '[播放外置动画:play_user_animation] 大小需要一个大小为2的数组']
		s = Vector2(float(os[0]), float(os[1]))
	var grid_pos := Vector2i.ZERO
	if GameData.base_map.Items.has_node('player'):
		grid_pos = GameData.base_map.Items.get_node('player').pos
	if cfg.has('pos') and cfg['pos'] != null:
		var op = cfg['pos']
		if not op is Array or op.size() != 2:
			return [state.error, '[播放外置动画:play_user_animation] 位置需要一个大小为2的数组']
		grid_pos = Vector2i(int(op[0]), int(op[1]))
	var rot := 0.0
	if cfg.has('rotation_deg') and cfg['rotation_deg'] != null:
		var orot = cfg['rotation_deg']
		if orot == null or (not orot is float and not orot is int):
			return [state.error, '[播放外置动画:play_user_animation] 旋转需要数字（角度制）']
		rot = float(orot)
	var f_rate := 8.0
	if cfg.has('fps') and cfg['fps'] != null:
		var ofps = cfg['fps']
		if ofps == null or (not ofps is float and not ofps is int):
			return [state.error, '[播放外置动画:play_user_animation] 帧率需要数字']
		f_rate = float(ofps)
	var lp := false
	if cfg.has('loop') and cfg['loop'] != null:
		lp = _to_bool(cfg['loop'])
	# 生成载体节点：格坐标 → 像素中心，尺寸按格×block_w，特效层高度
	var node: Sprite2D = USER_ANIMATION_SCRIPT.new()
	node.frames = frames
	node.fps = f_rate
	node.loop = lp
	node.target_size = s * GameData.base_map.block_w
	node.position = Vector2(grid_pos) * GameData.base_map.block_w + Vector2(30, 30)
	node.rotation_degrees = rot
	node.z_index = 4000
	GameData.base_map.add_child(node)
	# 第二参：把节点引用存进变量，供现有控制指令按 Godot 节点对象使用
	if vars_name != null:
		process['vars'][_src(vars_name)] = node
	print('[播放外置动画:play_user_animation] {0} 大小{1} 位置{2} 旋转{3} 帧率{4} 循环{5}'.format([o1, s, grid_pos, rot, f_rate, lp]))

## 检查对象是否是有效的实例
func command_instance_valid(vars, target):
	process['vars'][_src(vars)] = is_instance_valid(get_args(target))
	print('[检查对象:instance_valid] {0}, {1}'.format([vars, target]))


## 修改当前进行关卡id
func command_set_level_id(level_id):
	var s = get_args(level_id)
	if not s is String:
		return [state.error, '[设置关卡id:set_level_id] 名称需要字符串']
	GameData.level_id = s
	print('[设置关卡id:set_level_id] {0}'.format([level_id]))



## 切换关卡地图：switch_map 名称 [过场动画id] [过场时间]
## 动画 id 缺省 'none'（直接切）；'fade' = 黑幕淡入淡出；
## 'whirl' = 安度药水漩涡转场（原版 whirl2.gdshader 照搬）
func command_switch_map(map_name, animation_id=null, animation_time=20):
	var s = get_args(map_name)
	# callv 少传参时缺省形参是 null（显式 get_args(null) 会原样返回 null）
	var a = 'none' if animation_id == null else get_args(animation_id)
	var t = 20 if animation_time == null else get_args(animation_time)
	if not s is String:
		return [state.error, '[切换地图:switch_map] 名称需要字符串']
	if not a is String:
		return [state.error, '[切换地图:switch_map] 过程动画id需要字符串']
	if not t is int and not t is float:
		return [state.error, '[切换地图:switch_map] 过场时间需要数字']
	t = 0.05*t
	match a:
		"fade":
			# 过场黑幕走 Ui.add_mask 体系（与 base_map 的 play_arrange 同款）：
			# CanvasLayer 层 128，切场景后遮罩挂在 Ui 身上跟着存活
			var rect := Ui.add_mask('switch_map', Color(0.0, 0.0, 0.0, 0.0))
			var _tween = GameData.create_tween()
			_tween.tween_property(rect, "color:a", 1.0, t)
			_tween.tween_callback(func ():GameData.switch_map(s))
			_tween.tween_property(rect, "color:a", 0.0, t)
			_tween.tween_callback(func (): Ui.sub_mask('switch_map'))
		"whirl":
			# 漩涡转场：旋紧压黑 → 切图 → 掀黑旋出。原版动画固定 1.5s，
			# 这里用 t 当总时长；tween 挂 GameData（autoload）不随场景死
			var rect := _whirl_mask('switch_map')
			var _tween = GameData.create_tween()
			_whirl_in(_tween, rect, t)
			_tween.tween_callback(func ():GameData.switch_map(s))
			_whirl_out(_tween, rect, t)
			_tween.tween_callback(func (): Ui.sub_mask('switch_map'))
		"none":
			GameData.switch_map(s)

	print('[切换地图:switch_map] {0}, {1}, {2}'.format([map_name, animation_id, animation_time]))


## —— 安度药水漩涡转场（原版 ctrl_z → load_game("whirl") 的效果）——

## 造一个挂 whirl2 材质的全屏遮罩。原版是 Sprite2D+white.png，重做版用
## Ui.add_mask 的 ColorRect 胜任：shader 输出 SCREEN_TEXTURE 采样，
## 遮罩自身颜色被覆盖，但 alpha 必须不透明（canvas_item shader 的
## COLOR 初值 = 顶点色，alpha 0 会让整个特效隐形）
func _whirl_mask(maskname: String) -> ColorRect:
	# 原版 whirl_transition_scene：转场一开始播 twist_long_1.wav 一次，
	# 进出共用这条长音（play_backwards 不补音）——放这里，load 与
	# switch_map 'whirl' 两条路自动都有
	Sound.play('system/twist_long_1')
	var rect := Ui.add_mask(maskname, Color(1.0, 1.0, 1.0, 1.0))
	var mat := ShaderMaterial.new()
	mat.shader = WHIRL_SHADER
	mat.set_shader_parameter('pixels', 1920.0)
	mat.set_shader_parameter('frequency', 60.0)
	mat.set_shader_parameter('depth', 0.0)     # 原版动画从 0 起跳（默认 0.005 有静止波纹）
	mat.set_shader_parameter('rotation', 0.0)
	mat.set_shader_parameter('center', Vector2(0.5, 0.5))
	mat.set_shader_parameter('time', 0.0)
	rect.material = mat
	return rect

## 漩涡旋入 = 原版 whirl 动画正放：depth 0→0.02（t^1.74≈QUAD 缓入）、
## rotation 0→6（t^3.73≈QUART 缓入）全时长；time 0→1 只在最后半程
## （shader 末段把画面压黑）——先旋紧、再淡黑
func _whirl_in(tw: Tween, rect: ColorRect, t: float) -> void:
	tw.tween_property(rect, 'material:shader_parameter/depth', 0.02, t) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(rect, 'material:shader_parameter/rotation', 6.0, t) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUART)
	tw.parallel().tween_property(rect, 'material:shader_parameter/time', 1.0, t * 0.5) \
		.set_delay(t * 0.5)

## 漩涡旋出 = play_backwards：time 先 1→0 掀掉黑幕（前半程），
## depth/rotation 同时松开（全时长缓出）
func _whirl_out(tw: Tween, rect: ColorRect, t: float) -> void:
	tw.tween_property(rect, 'material:shader_parameter/time', 0.0, t * 0.5)
	tw.parallel().tween_property(rect, 'material:shader_parameter/depth', 0.0, t) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(rect, 'material:shader_parameter/rotation', 0.0, t) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)


## —— 摄像机（三件套 + 地图数据的 camera_follow_player 开关）——

## 摄像机移动：camera_move [x, y], 刻数
## x/y 是格子坐标（可小数），摄像机中心对准该格中心。
## 时间缺省 0（瞬移），> 0 走补间平滑过去。
## 跟随开启时落点吃出图约束；关闭时自由摆放（可出图）
func command_camera_move(pos, time=20):
	var po = get_args(pos)
	var t = 0 if time == null else get_args(time)
	if not po is Array or not ((po[0] is int or po[0] is float) and (po[1] is int or po[1] is float)):
		return [state.error, '[摄像机移动:camera_move] pos 需要格子坐标']
	if not (t is int or t is float):
		return [state.error, '[摄像机移动:camera_move] 时间需要数字刻']
	if GameData.base_map == null or not is_instance_valid(GameData.base_map):
		return [state.error, '[摄像机移动:camera_move] 地图实例不存在']
	var bm: BaseMap = GameData.base_map
	var target := Vector2(float(po[0]), float(po[1])) * bm.block_w + Vector2(30, 30)
	if bm.camera_follow_player_x or bm.camera_follow_player_y:
		target = bm._clamp_camera_to_map(
			target, bm.camera_follow_player_x, bm.camera_follow_player_y)
	bm.camera_move_to(target, 0.05*t)
	print('[摄像机移动:camera_move] {0}, {1}'.format([pos, time]))


## 摄像机缩放：camera_zoom 缩放倍率, 刻数
func command_camera_zoom(z, time=20):
	var vz = get_args(z)
	var t = 0.0 if time == null else get_args(time)
	if not (vz is int or vz is float) or vz <= 0.0:
		return [state.error, '[摄像机缩放:camera_zoom] 倍率需要正数']
	if not (t is int or t is float):
		return [state.error, '[摄像机缩放:camera_zoom] 时间需要数字刻']
	if GameData.base_map == null or not is_instance_valid(GameData.base_map):
		return [state.error, '[摄像机缩放:camera_zoom] 地图实例不存在']
	GameData.base_map.camera_zoom_to(float(vz), 0.05*t)
	print('[摄像机缩放:camera_zoom] {0}, {1}'.format([z, time]))


## 摄像机分轴跟随：camera_follow x轴开关, y轴开关。
## 跟随轴每帧吸到玩家并受图内约束；关闭轴保留当前位置并可自由移出地图。
func command_camera_follow(x_on, y_on):
	var vx = get_args(x_on)
	var vy = get_args(y_on)
	if not (vx is bool or vx is int or vx is float) or not (vy is bool or vy is int or vy is float):
		return [state.error, '[摄像机跟随:camera_follow] 两个参数都需要布尔/数字']
	if GameData.base_map == null or not is_instance_valid(GameData.base_map):
		return [state.error, '[摄像机跟随:camera_follow] 当前没有地图']
	GameData.base_map.camera_follow_player_x = _to_bool(vx)
	GameData.base_map.camera_follow_player_y = _to_bool(vy)
	print('[摄像机跟随:camera_follow] x={0}, y={1}'.format([vx, vy]))


# 修改屏幕遮罩颜色
func command_mask(tick, color):
	var t = get_args(tick)
	if not (t is int or t is float):
		return [state.error, '[遮罩:mask] 淡入淡出时间需要数字刻']
	var col = get_args(color)
	if not col is String:
		return [state.error, '[遮罩:mask] 需要颜色字符串']
	var _tween = create_tween()
	if not Ui.mask.has('user_mask'):
		Ui.add_mask('user_mask', Color(0.0, 0.0, 0.0, 0.0))
	var mask: ColorRect = Ui.mask['user_mask']
	_tween.tween_property(mask, "color", Color(col), 0.05*t)
	print('[遮罩:mask] {0}, {1}'.format([tick, color]))

## —— 存档（游戏从不自动保存，save / load 两条指令是仅有的存/读入口）——

## 手动保存：save
## 当前地图状态写 存档/<level_id>.json，并把回退点 {"map": level_id}
## 写进包根 save_data.json。save_data.json 是唯一存档标记，has_save 认它
func command_save():
	if GameData.base_map == null or not is_instance_valid(GameData.base_map):
		return [state.error, '[保存:save] 当前没有可保存的地图']
	MapLoader.save_current_archive(GameData.base_map)
	print('[保存:save] ', GameData.level_id)


## 读档（回退点）：load
## 读 save_data.json.map → 切到那张图并按该图存档重建、还原全局变量；
## 没有回退点（save_data.json 不存在）→ 回入口图全新进入、全局变量不回退。
## 切图链路交给 MapLoader.switch_map，漩涡过场 1.5s 进 1.5s 出。
## 加载切换地图标志由 MapLoader 管理，切图完成自动清除。
var _load_whirl_running := false

func command_load():
	if _load_whirl_running:
		return
	_load_whirl_running = true
	print('[读档:load] ', GameData.level_id)
	var rect := _whirl_mask('load')
	var _tween = GameData.create_tween()
	_whirl_in(_tween, rect, 1.5)
	_tween.tween_callback(GameData.reload_map)
	_whirl_out(_tween, rect, 1.5)
	_tween.tween_callback(func ():
		_load_whirl_running = false
		Ui.sub_mask('load'))


## 检查存档：has_save 变量名
## 地图包里有 save_data.json（save 指令写过档）就把 true 写入变量，否则 false。
## 调试模式看内存回退点
func command_has_save(vars_name):
	process['vars'][_src(vars_name)] = MapLoader.has_save()
	print('[检查存档:has_save] {0} = {1}'.format(
			[vars_name, process['vars'][_src(vars_name)]]))


## 清除存档：clear_save [地图id]
## 不带参数：清掉除当前地图外的全部单关卡存档（死地图腾空间）；
## 带参数：只清指定地图的存档——包括当前地图也允许（作者自担）。
## 只清单关卡存档/回退点文件由 save 指令维护，这里不动
func command_clear_save(map_name=null):
	if map_name != null and not (map_name is String):
		return [state.error, '[清除存档:clear_save] 地图id需要字符串']
	if map_name != null:
		var gone := MapLoader.clear_archive(map_name)
		print('[清除存档:clear_save] {0}: {1}'.format(
				[map_name, '已删除' if gone else '没有存档']))
	else:
		var removed := MapLoader.clear_all_archives(GameData.level_id)
		print('[清除存档:clear_save] 清掉 {0} 个旧存档（保留当前 {1}）'.format(
				[removed, GameData.level_id]))


## —— 状态设置（与 Esc 菜单「想調整狀態」同一份数据）——

## 设置状态：set_setting "状态名", 值
## 状态名 = 官方四项（設定音效音量/設定音樂音量/設定畫面亮度/簡體輔助功能）
## 或地图元数据 new_settings 声明的自定义状态。值可以是档位字符串（"中"）
## 也可以是 0 基档位下标（3）。官方四项改完立即生效；自定义状态只记档位，
## 由 get_setting 读回给脚本判断。改动即时持久化（官方→user://settings.json，
## 自定义→地图包 save_data.json）
func command_set_setting(setting_name, value):
	var n = get_args(setting_name)
	if not n is String:
		return [state.error, '[设置状态:set_setting] 状态名需要字符串（带引号）']
	var name: String = n
	if not GameData.has_setting(name):
		return [state.error, '[设置状态:set_setting] 未定义的状态 "%s"（官方四项或元数据 new_settings 里声明的才可用）' % name]
	var v = get_args(value)
	if not (v is int or v is float or v is String or v is bool):
		return [state.error, '[设置状态:set_setting] 值需要档位字符串或索引']
	if not GameData.set_setting(name, v):
		return [state.error, '[设置状态:set_setting] 值 "%s" 不在「%s」的档位里' % [str(v), name]]
	print('[设置状态:set_setting] %s = %s' % [name, GameData.get_setting(name)])


## 读取状态：get_setting 变量名, "状态名"
## 把当前档位字符串（不是下标）写进变量，比如官方亮度读出 "中"、
## 自定义「难度」读出 "低"
func command_get_setting(vars_name, setting_name):
	var n = get_args(setting_name)
	if not n is String:
		return [state.error, '[读取状态:get_setting] 状态名需要字符串（带引号）']
	var name: String = n
	if not GameData.has_setting(name):
		return [state.error, '[读取状态:get_setting] 未定义的状态 "%s"' % name]
	process['vars'][_src(vars_name)] = GameData.get_setting(name)
	print('[读取状态:get_setting] {0} = {1}'.format(
			[vars_name, process['vars'][_src(vars_name)]]))


## 获取状态索引：get_setting_index 变量名, 状态名或状态序号
## 把当前档位下标（0 基，和 set_setting 的数字参数同一口径）写进变量。
## 第二参数接受状态名字符串，也接受 0 基的「第几个状态」
## （官方四项在前、自定义按元数据声明顺序在后，可用 get_setting_list 查全部）
func command_get_setting_index(vars_name, setting_name):
	var n = get_args(setting_name)
	var name := ''
	if n is String:
		name = n
	elif n is int or n is float:
		var names := GameData.setting_names()
		var i := int(n)
		if i < 0 or i >= names.size():
			return [state.error, '[获取状态索引:get_setting_index] 状态序号 %d 越界（共 %d 个）' % [i, names.size()]]
		name = str(names[i])
	else:
		return [state.error, '[获取状态索引:get_setting_index] 第二参数需要状态名或状态序号']
	if not GameData.has_setting(name):
		return [state.error, '[获取状态索引:get_setting_index] 未定义的状态 "%s"' % name]
	process['vars'][_src(vars_name)] = GameData.setting_level(name)
	print('[获取状态索引:get_setting_index] {0} = {1}'.format(
			[vars_name, process['vars'][_src(vars_name)]]))


## 获取状态列表：get_setting_list 变量名
## 写入 {状态名: [档位...]} 的副本（官方四项 + 当前地图自定义）。
## 顺序按字典插入序：官方在前、自定义按元数据声明顺序在后
func command_get_setting_list(vars_name):
	process['vars'][_src(vars_name)] = GameData.setting_list()
	print('[获取状态列表:get_setting_list] {0} = {1}'.format(
			[vars_name, process['vars'][_src(vars_name)]]))


## 打开沉思界面：open_esc
## 脚本主动打开（不经过 on_open_esc 拦截——拦截只发生在玩家按 Esc 时）
func command_open_esc():
	if not Ui.open_esc():
		# 非致命：界面已开 / 玩家死亡时常见，别让脚本整帧中断
		printerr('[打开沉思:open_esc] 当前无法打开（玩家死亡、界面已在或没有地图）')
		return
	print('[打开沉思:open_esc]')


## 关闭沉思界面：close_esc
## 已打开则播放淡出；没打开时什么都不做
func command_close_esc():
	if not Ui.close_esc():
		print('[关闭沉思:close_esc] 当前没有打开沉思界面')
		return
	print('[关闭沉思:close_esc]')


## 暂停/恢复物件：pause
## 直接开关物件的 wait 属性（move() 的闸门）。脚本异步执行不等玩家，剧情
## 需要锁人时用它把玩家（或任意物件）定住。与既有阻塞机制天然不冲突：
## - 打字机只在玩家未被锁时才认领打字锁（认领失败就不会误放行）
## - 玩家后摇走独立的 wait_timer 计时器，与 wait 属性无关
## - 移动序列临时放行自己用的是"存旧值-改-恢复"，暂停标志不会被冲掉
func command_pause(item, onoff):
	var node = get_args(item)
	if not node is Item:
		return [state.error, '[暂停:pause] 目标需要物件引用（&名字）']
	node.wait = _to_bool(get_args(onoff))
	print('[暂停:pause] {0}, {1}'.format([item, onoff]))


## —— 提示叮：event_end_hint &item ——
## 物件原地跳一下并响一声铃（原版 event_end_hint：玩家原地跳 + Bell 中音）。
## 跳跃复用物件自己的 jump（delta 为零 → 原地弹跳），不阻塞脚本。
func command_event_end_hint(item):
	var node = get_args(item)
	if not node is Item:
		return [state.error, '[提示叮:event_end_hint] 目标需要物件引用（&名字）']
	Sound.play('system/Bell中音')
	node.jump(Vector2i.ZERO)
	print('[提示叮:event_end_hint] {0}'.format([item]))


## 关闭当前游戏进程；当前脚本帧同时结束，后续指令不再执行。
func command_close_game():
	print('[关闭游戏:close_game]')
	get_tree().quit()
	return [state.exit]


## 禁止玩家读档：off_load（只拦 Ctrl+Z 快捷键；脚本 load / death 继续 不受限）
func command_off_load():
	MapLoader.player_load_enabled = false
	print('[禁止读档:off_load] Ctrl+Z 已失效')


## 允许玩家读档：on_load
func command_on_load():
	MapLoader.player_load_enabled = true
	print('[允许读档:on_load] Ctrl+Z 已恢复')


func command_int3():
	# 从当前执行帧 process 里取恢复数据（每个帧独立，不串）
	var saved = process.get('_debug_saved_next')
	if saved != null:
		var idx: int = saved['idx']
		process['code'][idx]['op'] = saved['op']
		process['code'][idx]['args'] = saved['args']
		process['pc'] = idx
		process['_debug_no_pc_step'] = true
		process.erase('_debug_saved_next')
		GameData.int_debug = true
		GameData.stop = true
		Ui.start_debug_mode(process)
		return [state.normal, '[调试中断] 阻塞指令结束']
	if not GameData.int_debug: # 启用调试器，进入单步调试模式
		Ui.start_debug_mode(process)
	return [state.normal, '[调试中断]']


func command_get_tick(val):
	process['vars'][_src(val)] = GameData._tick_
	print('[获取刻数:get_tick] {0}'.format([val]))


## —— 死亡：death text [, speed] ——
## speed = 打字速度（字符/秒），缺省 12.0（即每 5 tick 一个字符）。触发玩家死亡流程（见
## base_map.player_death）：清场（除玩家）→ 玩家下面一格竖排打字 →
## 1 秒后弹死亡选择界面（继续=漩涡读档 / 退出=退出游戏）。
## 当前执行帧立刻终止（[state.exit]）——物件即将被释放，
## 死亡之后的指令没有意义
func command_death(text, speed=null):
	var t = get_args(text)
	if not (t is String) or (t as String).is_empty():
		return [state.error, '[死亡:death] 死亡文本需要非空字符串']
	var s: float = 12.0
	if speed != null:
		var vs = get_args(speed)
		if not (vs is int or vs is float):
			return [state.error, '[死亡:death] 速度需要数字（字符/秒）']
		s = float(vs)
	if GameData.base_map == null or not is_instance_valid(GameData.base_map):
		return [state.error, '[死亡:death] 当前没有地图']
	print('[死亡:death] {0}, {1}'.format([text, speed]))
	GameData.base_map.player_death(t, s)
	return [state.exit, '[死亡:death] 执行帧终止']


## —— 循环灯：loop_light &item ——
## 给物件每个实心字面格挂一盏循环灯（component/animation/loop_light.tscn）。
## 灯随物件走：物件被释放/拆字退场时灯跟着消失，无需手动清理
func command_loop_light(target):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[循环灯:loop_light] 目标必须是物件']
	item.loop_light_on()
	print('[循环灯:loop_light] {0}'.format([target]))


## —— 取消循环灯：de_loop_light &item ——
## 释放物件身上的全部循环灯（loop_light 挂的灯按表逐个释放）
func command_de_loop_light(target):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[取消循环灯:de_loop_light] 目标必须是物件']
	item.loop_light_off()
	print('[取消循环灯:de_loop_light] {0}'.format([target]))

## 绑定单进程模式
func command_single_process(target):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[陷入单进程:single_process] 目标必须是物件']
	GameData.base_map.single_process_item = item
	print('[陷入单进程:single_process] {0}'.format([target]))

## 注销绑定单进程
func command_stop_single_process():
	GameData.base_map.single_process_item = null
	print('[停止单进程:stop_single_process]')


## —— 挂着色器：set_shader &item, "路径" ——
## 路径 = 外置资源/shaders/ 下的相对位置，带不带 .gdshader 后缀都行。
## 空字符串 / 查不到 = void（基础着色）。物件的 shader_ref 由 Item.set_shader 记账
func command_set_shader(target, shader_ref):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[设置着色器:set_shader] 目标必须是物件']
	var ref = get_args(shader_ref)
	if not ref is String:
		return [state.error, '[设置着色器:set_shader] shader 路径需要字符串']
	item.set_shader(ref)
	print('[设置着色器:set_shader] {0}, {1}'.format([target, shader_ref]))


func command_get_shader(vars, target):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[获取着色器:get_shader] 目标必须是物件']
	process['vars'][_src(vars)] = item.shader_ref
	print('[获取着色器:get_shader] {0}, {1}'.format([vars, target]))



## —— 设置着色器参数：set_shader_par &item, "参数名", 值 ——
## 参数名必须是 shader 里声明的 uniform。值类型按 uniform 走：
## 标量直接数字；Vector2/3/4 / Color 用数组（与 set_data 同口径）
func command_set_shader_par(target, par, val):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[设置着色器参数:set_shader_par] 目标必须是物件']
	var p = get_args(par)
	if not p is String:
		return [state.error, '[设置着色器参数:set_shader_par] 参数名需要字符串']
	var v = get_args(val)
	var mat: ShaderMaterial = null
	mat = item.effect.material as ShaderMaterial
	if mat == null or mat.shader == null:
		return [state.error, '[设置着色器参数:set_shader_par] 物件尚未挂着色器（先用 set_shader）']
	# 校验「声明」而不是「当前值」：Godot 的 get_shader_parameter 对尚未赋值过的
	# uniform 一律返回 null（即使 shader 里写了默认值），拿它判断声明会把
	# 所有带默认值的 uniform 误判成未声明，用户就没法像写 Godot 着色器那样用。
	var info := _shader_uniform_info(mat.shader, p)
	if info.is_empty():
		return [state.error, '[设置着色器参数:set_shader_par] uniform "%s" 未在着色器里声明' % p]
	var coerced := _coerce_shader_parameter(info, v)
	if not bool(coerced[0]):
		return [state.error, '[设置着色器参数:set_shader_par] uniform "%s" 的值类型不对（声明类型 %s）' % [p, type_string(int(info.get('type', 0)))]]
	mat.set_shader_parameter(p, coerced[1])
	print('[设置着色器参数:set_shader_par] {0}, {1}, {2}'.format([target, par, val]))


## —— 获取着色器参数：get_shader_par 变量, &item, "参数名" ——
## 返回值按"可写回"格式：Vector/Color 转数组（与 get_data 同口径），
## 取出来可以直接塞进 set_shader_par 或参与运算
func command_get_shader_par(vars, target, par):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[获取着色器参数:get_shader_par] 目标必须是物件']
	var p = get_args(par)
	if not p is String:
		return [state.error, '[获取着色器参数:get_shader_par] 参数名需要字符串']
	var mat: ShaderMaterial = null
	mat = item.effect.material as ShaderMaterial
	if mat == null or mat.shader == null:
		return [state.error, '[获取着色器参数:get_shader_par] 物件尚未挂着色器（先用 set_shader）']
	if _shader_uniform_info(mat.shader, p).is_empty():
		return [state.error, '[获取着色器参数:get_shader_par] uniform "%s" 未在着色器里声明' % p]
	var dat = mat.get_shader_parameter(p)
	if dat is Vector2:
		dat = [dat.x, dat.y]
	elif dat is Vector3:
		dat = [dat.x, dat.y, dat.z]
	elif dat is Vector4:
		dat = [dat.x, dat.y, dat.z, dat.w]
	elif dat is Color:
		dat = [dat.r, dat.g, dat.b, dat.a]
	process['vars'][_src(vars)] = dat
	print('[获取着色器参数:get_shader_par] {0}, {1}, {2}'.format([vars, target, par]))


## —— 添加着色器贴图：add_shader_texture &item, "uniform名", "图片/动画地址" [, fps] ——
## 给 shader 的 sampler2D uniform 喂贴图（shader 里要做贴图动画就靠它）：
##   地址指向单张图片 → Texture2D，shader 每次采样读这张图
##   地址指向文件夹   → 序列帧按文件名排序组成 AnimatedTexture，按 fps 自动播，
##                      shader 采样到的是当前帧（补零命名 001.png 002.png 保证顺序）
## 地址解析：外置资源/textures 登记 id → 外置资源/animations 登记 id（可为文件夹）
##          → 地图包根 / 外置资源 各子目录 / 绝对路径 / res:// 内置贴图
## 第四参数 fps 只对序列帧生效（缺省 8）。
func command_add_shader_texture(target, par, texture_ref, fps = 8.0):
	var item = get_args(target)
	if not item is Item:
		return [state.error, '[添加着色器贴图:add_shader_texture] 目标必须是物件']
	var p = get_args(par)
	if not p is String or (p as String).strip_edges().is_empty():
		return [state.error, '[添加着色器贴图:add_shader_texture] 参数名需要字符串']
	var ref = get_args(texture_ref)
	if not ref is String or (ref as String).strip_edges().is_empty():
		return [state.error, '[添加着色器贴图:add_shader_texture] 图片/动画地址需要字符串']
	var rate := 8.0
	if fps != null:
		var f = get_args(fps)
		if not (f is int or f is float) or float(f) <= 0.0:
			return [state.error, '[添加着色器贴图:add_shader_texture] fps 需要正数']
		rate = float(f)
	var mat: ShaderMaterial = null
	mat = item.effect.material as ShaderMaterial
	if mat == null or mat.shader == null:
		return [state.error, '[添加着色器贴图:add_shader_texture] 物件尚未挂着色器（先用 set_shader）']
	if not _shader_has_texture_uniform(mat.shader, p):
		return [state.error, '[添加着色器贴图:add_shader_texture] uniform "%s" 未声明或不是 sampler2D' % p]
	var path := _resolve_shader_texture_path(ref)
	if path == '':
		return [state.error, '[添加着色器贴图:add_shader_texture] 找不到图片/动画 %s' % ref]
	var tex := _load_shader_texture(path, rate)
	if tex == null:
		return [state.error, '[添加着色器贴图:add_shader_texture] 贴图加载失败 %s' % ref]
	mat.set_shader_parameter(p, tex)
	print('[添加着色器贴图:add_shader_texture] {0}, {1}, {2}'.format([target, par, texture_ref]))


## 在 shader 的 uniform 声明表里找参数；找不到返回空字典。
## 注意不能用 get_shader_parameter 判存在：未赋值时它对任何 uniform 都返回 null
func _shader_uniform_info(shader: Shader, uniform: String) -> Dictionary:
	for u in shader.get_shader_uniform_list():
		if str(u.get('name', '')) == uniform:
			return u
	return {}


## 按 uniform 声明类型把值转成 Godot 需要的类型。返回 [成功, 值]
func _coerce_shader_parameter(info: Dictionary, v) -> Array:
	var t := int(info.get('type', 0))
	match t:
		TYPE_FLOAT:
			if v is int or v is float:
				return [true, float(v)]
		TYPE_INT:
			if v is bool:
				return [true, 1 if v else 0]
			if v is int or v is float:
				return [true, int(v)]
		TYPE_BOOL:
			if v is bool:
				return [true, v]
			if v is int or v is float:
				return [true, v != 0]
		TYPE_VECTOR2:
			if v is Array and (v as Array).size() >= 2:
				return [true, Vector2(float(v[0]), float(v[1]))]
		TYPE_VECTOR3:
			if v is Array and (v as Array).size() >= 3:
				return [true, Vector3(float(v[0]), float(v[1]), float(v[2]))]
		TYPE_VECTOR4:
			if v is Array and (v as Array).size() >= 4:
				return [true, Vector4(float(v[0]), float(v[1]), float(v[2]), float(v[3]))]
		TYPE_COLOR:
			if v is Array and (v as Array).size() >= 3:
				var a := 1.0 if (v as Array).size() < 4 else float(v[3])
				return [true, Color(float(v[0]), float(v[1]), float(v[2]), a)]
			if v is String and Color.html_is_valid(v):
				return [true, Color(v)]
		TYPE_OBJECT:
			if v is Texture:
				return [true, v]
		_:
			return [true, v]
	return [false, null]


## uniform 是否是 sampler2D/Texture2D（sampler2DArray 等不收）
func _shader_has_texture_uniform(shader: Shader, uniform: String) -> bool:
	var info := _shader_uniform_info(shader, uniform)
	if info.is_empty():
		return false
	var hint := str(info.get('hint_string', ''))
	return hint == 'Texture2D' or (int(info.get('type', 0)) == TYPE_OBJECT \
			and hint.begins_with('Texture2D'))


## uniform 未赋值时补间用的零值起点（Godot API 读不到 shader 里写的默认值）
func _zero_shader_parameter(t: int) -> Variant:
	match t:
		TYPE_FLOAT:
			return 0.0
		TYPE_INT:
			return 0
		TYPE_BOOL:
			return false
		TYPE_VECTOR2:
			return Vector2.ZERO
		TYPE_VECTOR3:
			return Vector3.ZERO
		TYPE_VECTOR4:
			return Vector4.ZERO
		TYPE_COLOR:
			return Color(0, 0, 0, 0)
	return null


## 贴图地址 → 实际磁盘路径（文件或序列帧文件夹）
func _resolve_shader_texture_path(ref: String) -> String:
	var raw := ref.strip_edges().replace('\\', '/')
	if raw.is_empty():
		return ''
	# 登记 id 写法：剥前缀后按「去扩展名的相对 id」查 textures / animations 两张表
	var id_key := raw
	for scheme: String in ['外置资源://', '外置资源:/', '外置资源/']:
		if id_key.begins_with(scheme):
			id_key = id_key.trim_prefix(scheme)
			break
	id_key = id_key.trim_prefix('textures/').trim_prefix('animations/').get_basename()
	if GameData.external_textures.has(id_key):
		return str(GameData.external_textures[id_key])
	if GameData.external_animations.has(id_key):
		return str(GameData.external_animations[id_key])
	return _resolve_external_path(raw)


## 文件 = 单张贴图；文件夹 = 序列帧 AnimatedTexture（最多 256 帧）
func _load_shader_texture(path: String, fps: float) -> Texture2D:
	if DirAccess.dir_exists_absolute(path):
		var frames := _load_frame_textures(path)
		if frames.is_empty():
			return null
		if frames.size() > 256:
			printerr('[添加着色器贴图] 序列帧超过 256 张，只取前 256 帧')
		var count := mini(frames.size(), 256)
		var anim := AnimatedTexture.new()
		anim.frames = count
		# Godot 4 的 AnimatedTexture 没有 fps 属性：逐帧设时长（秒，1/fps），
		# speed_scale 保持 1，shader 采样到的就是当前帧
		var duration := 1.0 / maxf(fps, 0.1)
		for i in count:
			anim.set_frame_texture(i, frames[i])
			anim.set_frame_duration(i, duration)
		return anim
	return _load_texture_any(path)


func _load_frame_textures(dir_path: String) -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return frames
	var names: Array = []
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != '':
		if not dir.current_is_dir() and f.get_extension().to_lower() in ['png', 'jpg', 'jpeg', 'webp']:
			names.append(f)
		f = dir.get_next()
	dir.list_dir_end()
	names.sort()   # 文件名排序即帧序
	for n in names:
		var tex := _load_texture_any(dir_path.path_join(n))
		if tex != null:
			frames.append(tex)
	return frames


## res:// 内置贴图走 load（吃导入资源）；外置文件走 Image.load_from_file
func _load_texture_any(path: String) -> Texture2D:
	if path.begins_with('res://'):
		var res = load(path)
		if res is Texture2D:
			return res
	return _load_external_image(path)
