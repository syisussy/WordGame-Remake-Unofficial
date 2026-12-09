extends Logger
## Godot 4.5+ 全局日志旁路。挂在 OS 上，所有 print / printerr / push_error
## / push_warning 都会额外复制一份到这里，编辑器 Output 面板不受影响。

const MAX_LINES := 2000
const LV_INFO := 0
const LV_WARN := 1
const LV_ERR := 2

## 级别标签（文件日志用）
const LEVEL_TAGS := ['INFO', 'WARN', 'ERR ']

var enabled: bool = true
## 低于这个等级的不入缓冲。改完记得 clear()，否则历史和新规则不一致
var min_level: int = LV_INFO

var _mutex := Mutex.new()
var _lines: Array[Dictionary] = []
var _read_cursor: int = 0
var _dropped: int = 0
var _warn_count: int = 0
var _err_count: int = 0

## 文件日志句柄（null = 未启用）。每批 _push 后 flush，
## 崩溃也能留下已写内容；每场游戏一个文件，按启动时间命名
var _file: FileAccess = null

## 开启文件日志（debug 模式专属）。dir_path 由调用方给（玩家自己的
## 文档目录随机器而异，单例里不能写死绝对路径）；重复调用无害
## ——已开着就复用。注意：这里不能 push_error/print（会重新走进
## 本 Logger 自己），失败只能静默
func open_log_file(dir_path: String) -> void:
	_mutex.lock()
	if _file == null:
		DirAccess.make_dir_recursive_absolute(dir_path)
		# 2026-12-02_05-11-53：T 换下划线、: 换短横（Windows 文件名禁冒号），字典序即时间序
		var stamp := Time.get_datetime_string_from_system().replace(':', '-').replace('T', '_')
		_file = FileAccess.open(dir_path.path_join('log_' + stamp + '.txt'), FileAccess.WRITE)
		if _file != null:
			_file.store_line('==== 日志开始 ' + stamp + ' ====')
			_file.flush()
	_mutex.unlock()

# ---------------- 引擎回调 ----------------

func _log_message(message: String, error: bool) -> void:
	# error 参数是引擎签名的一部分，恒为 false，不使用
	if not enabled:
		return
	_push(message, LV_INFO)

func _log_error(function: String, file: String, line: int, code: String,
		rationale: String, editor_notify: bool, error_type: int,
		script_backtraces: Array[ScriptBacktrace]) -> void:
	if not enabled:
		return

	var level := LV_ERR
	if error_type == Logger.ERROR_TYPE_WARNING:
		level = LV_WARN

	# 引擎内部错误 file 常为空，别拼出 ":0  ..." 这种
	var text := ""
	if not file.is_empty():
		text = "%s:%d  " % [file.get_file(), line]
	text += rationale
	if not code.is_empty():
		text += "  (%s)" % code
	if not function.is_empty():
		text += "  in " + function
	# release 导出时堆栈常为空
	if script_backtraces.size() > 0:
		var bt := script_backtraces[0].format()
		if not bt.is_empty():
			text += "\n" + bt

	_push(text, level)

# ---------------- 内部 ----------------

func _push(message: String, level: int) -> void:
	# 死线：这里面绝对不能 print / push_error / push_warning / assert，
	# 任何一个都会重新走进回调自己，轻则重复重则爆栈。
	if level < min_level:
		return
	var now := Time.get_ticks_msec()
	var hms := _file_stamp()   # 整批同一时刻，取一次即可
	_mutex.lock()
	var split := message.split('\n')
	for s in split:
		# print 类消息自带结尾换行符，split 尾部会多出一个空串——不滤掉的话
		# 每条日志后面都会跟一条"只有时间戳"的空行
		if s.is_empty():
			continue
		_lines.append({'text': s, 'level': level, 'time': now, 'hms': hms})
		if _file != null:
			_file.store_line('%s [%s] %s' % [hms, LEVEL_TAGS[level], s])
	if level == LV_WARN:
		_warn_count += 1
	elif level >= LV_ERR:
		_err_count += 1
	# 缓冲只留最近 MAX_LINES 条——与控制台显示上限同源，snapshot 拿到的
	# 就是"最近 2000 条"；更老的直接掉头（dropped 记数）
	if _lines.size() > MAX_LINES:
		var cut := _lines.size() - MAX_LINES
		_lines = _lines.slice(cut)
		_read_cursor = maxi(_read_cursor - cut, 0)
		_dropped += cut
	if _file != null:
		_file.flush()   # 每批一刷：崩溃时已打的内容都能留在盘上
	_mutex.unlock()

## 文件日志行时间戳 HH:MM:SS（本地时间；整批同一次取值即可）
func _file_stamp() -> String:
	var t := Time.get_time_dict_from_system()
	return '%02d:%02d:%02d' % [t.hour, t.minute, t.second]

# ---------------- 读取 ----------------

## UI 侧每帧调一次，取走自上次以来的新行。单消费者。
func drain() -> Array[Dictionary]:
	_mutex.lock()
	var out: Array[Dictionary] = []
	if _read_cursor < _lines.size():
		out = _lines.slice(_read_cursor)
		_read_cursor = _lines.size()
	_mutex.unlock()
	return out

## 取最近 count 行的快照（默认全部，上限即 MAX_LINES），同时把消费游标
## 推到末尾——控制台创建时同步历史用，之后 drain 只给真正的新行。
## 单消费者约定不变：快照消费掉的历史不会从 drain 里再吐一次
func snapshot(count: int = MAX_LINES) -> Array[Dictionary]:
	_mutex.lock()
	var out := _lines.slice(maxi(_lines.size() - count, 0))
	_read_cursor = _lines.size()
	_mutex.unlock()
	return out

func warning_count() -> int:
	_mutex.lock()
	var n := _warn_count
	_mutex.unlock()
	return n

func error_count() -> int:
	_mutex.lock()
	var n := _err_count
	_mutex.unlock()
	return n

func dropped_count() -> int:
	_mutex.lock()
	var n := _dropped
	_mutex.unlock()
	return n

func clear() -> void:
	_mutex.lock()
	_lines.clear()
	_read_cursor = 0
	_dropped = 0
	_warn_count = 0
	_err_count = 0
	_mutex.unlock()
