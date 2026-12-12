extends Node
## 所有输入框共用的选区转换：Alt+T 台湾繁体 / Alt+S 简体 / Alt+E 英语。
## 在线翻译走 MyMemory（无需密钥）；简繁在网络失败时回退到本地 TSCharacters 字表。

signal status_changed(text: String, color: Color)

const TABLE_PATH := 'res://resources/TSCharacters.txt'
const ENDPOINT := 'https://api.mymemory.translated.net/get'
const MAX_CHUNK_BYTES := 400
const TARGET_LABELS := {'zh-TW': '台湾繁体', 'zh-CN': '简体', 'en': '英语'}
const C_INFO := Color('8b9bb4')
const C_OK := Color('4ec9b0')
const C_WARN := Color('d7ba7d')
const C_ERROR := Color('d16969')

var _http: HTTPRequest
var _active: Dictionary = {}
var _table_loaded := false
var _t_to_s: Dictionary = {}
var _s_to_t: Dictionary = {}

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)

## focus 为当前 gui 焦点；返回 true 表示这是本功能快捷键（即使当前没有有效选区）。
func request_translation(focus: Control, target: String) -> bool:
	if not TARGET_LABELS.has(target):
		return false
	if not _active.is_empty():
		_report('上一段选区仍在翻译，请稍候', C_WARN)
		return true
	if focus == null or not (focus is LineEdit or focus is TextEdit):
		_report('请先在输入框中框选文字，再按 Alt+T / Alt+S / Alt+E', C_WARN)
		return true
	if not focus.has_selection():
		_report('请先框选要转换的文字（Alt+T 繁体 / Alt+S 简体 / Alt+E 英语）', C_WARN)
		return true
	var selected = focus.get_selected_text()
	if selected.is_empty():
		_report('选区为空，没有需要转换的文字', C_WARN)
		return true
	_active = {
		'control_id': focus.get_instance_id(),
		'original_text': focus.text,
		'selected_text': selected,
		'target': target,
		'source_lang': _source_language(selected),
		'chunks': _split_chunks(selected),
		'translated': [],
	}
	_report('正在翻译为%s…' % TARGET_LABELS[target], C_INFO)
	_request_next_chunk()
	return true

func _request_next_chunk() -> void:
	if _active.is_empty():
		return
	var index: int = _active['translated'].size()
	var chunks: Array = _active['chunks']
	if index >= chunks.size():
		var translated := ''.join(PackedStringArray(_active['translated']))
		_write_back(translated, '已转换为%s' % TARGET_LABELS[_active['target']], C_OK)
		return
	var target := str(_active['target'])
	var source := str(_active['source_lang'])
	# 源与目标同为一种中文时仍让服务处理混合文本，因此声明相反中文来源。
	if target != 'en' and source == target:
		source = 'zh-CN' if target == 'zh-TW' else 'zh-TW'
	var pair := '%s|%s' % [source, target]
	var url := '%s?q=%s&langpair=%s' % [ENDPOINT,
			str(chunks[index]).uri_encode(), pair.uri_encode()]
	var err := _http.request(url, ['User-Agent: WGR-Editor/1.0'])
	if err != OK:
		_fail_translation('翻译请求无法发起（错误 %d）' % err)

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray,
		body: PackedByteArray) -> void:
	if _active.is_empty():
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_fail_translation('网络或服务响应失败（HTTP %d）' % response_code)
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary) or int(data.get('responseStatus', 0)) != 200:
		var detail := str(data.get('responseDetails', '')) if data is Dictionary else ''
		_fail_translation('翻译服务返回错误' + ('：' + detail if not detail.is_empty() else ''))
		return
	var response = data.get('responseData', {})
	if not (response is Dictionary) or not response.has('translatedText'):
		_fail_translation('翻译服务没有返回文本')
		return
	_active['translated'].append(str(response['translatedText']).xml_unescape())
	_request_next_chunk()

func _fail_translation(reason: String) -> void:
	if _active.is_empty():
		return
	var target := str(_active['target'])
	if target == 'en':
		_active = {}
		_report('英文翻译失败：' + reason + '；请检查网络后重试', C_ERROR)
		return
	# 简繁有真实本地字表兜底；台湾繁体仅退化为逐字转换，明确提示不含词汇转换。
	var offline := _convert_offline(str(_active['selected_text']), target)
	var suffix := '（本地字表，不含词汇转换）' if target == 'zh-TW' else '（本地字表）'
	_write_back(offline, '在线翻译失败，已转换为%s%s' % [TARGET_LABELS[target], suffix], C_WARN)

func _write_back(translated: String, message: String, color: Color) -> void:
	if _active.is_empty():
		return
	var control = instance_from_id(int(_active['control_id']))
	if not is_instance_valid(control) or not (control is LineEdit or control is TextEdit):
		_active = {}
		_report('输入框已关闭，翻译结果未写回', C_WARN)
		return
	# 异步期间原文或选区变化就不覆盖，要求用户重新框选。
	if control.text != str(_active['original_text']) \
			or not control.has_selection() or control.get_selected_text() != str(_active['selected_text']):
		_active = {}
		_report('原文或选区已变化，翻译结果未写回；请重新框选', C_WARN)
		return
	control.insert_text_at_caret(translated)
	control.deselect()
	_active = {}
	_report(message, color)

func _report(text: String, color: Color) -> void:
	status_changed.emit(text, color)

## MyMemory 单次 query 有长度限制。按 UTF-8 字节切块，优先在换行附近收块。
func _split_chunks(text: String) -> Array:
	var chunks: Array = []
	var current := ''
	var bytes := 0
	for ch in text:
		var n := ch.to_utf8_buffer().size()
		if bytes + n > MAX_CHUNK_BYTES and not current.is_empty():
			chunks.append(current)
			current = ''
			bytes = 0
		current += ch
		bytes += n
		if ch == '\n' and bytes >= MAX_CHUNK_BYTES / 2:
			chunks.append(current)
			current = ''
			bytes = 0
	if not current.is_empty():
		chunks.append(current)
	return chunks

func _source_language(text: String) -> String:
	_load_table()
	for ch in text:
		if _t_to_s.has(ch):
			return 'zh-TW'
	return 'zh-CN'

func _load_table() -> void:
	if _table_loaded:
		return
	_table_loaded = true
	if not FileAccess.file_exists(TABLE_PATH):
		return
	var file := FileAccess.open(TABLE_PATH, FileAccess.READ)
	if file == null:
		return
	while not file.eof_reached():
		var pair := file.get_line().split('\t')
		if pair.size() < 2 or pair[0].is_empty() or pair[1].is_empty():
			continue
		var traditional := pair[0]
		var simplified := pair[1][0]
		_t_to_s[traditional] = simplified
		if not _s_to_t.has(simplified):
			_s_to_t[simplified] = traditional

func _convert_offline(text: String, target: String) -> String:
	_load_table()
	var table := _s_to_t if target == 'zh-TW' else _t_to_s
	var out := ''
	for ch in text:
		out += str(table.get(ch, ch))
	return out
