extends MarginContainer

## 日志渲染节点（手动行着色，draw_line_color.gd）：TextEdit 的
## set_line_background_color 在频繁追加 + remove_line_at 掉头下不可靠，
## 改为自己画背景色块 + 文字
@onready
var view: Control = $VBoxContainer/out/MarginContainer/ScrollContainer/draw_line_color

@onready
var title: RichTextLabel = $VBoxContainer/PanelContainer/HBoxContainer/title

# 级别背景色（实色）：正常=白、警告=黄、错误=红
const error := Color(1.0, 0.15, 0.15, 0.25)
const warning := Color(1.0, 0.92, 0.0, 0.25)
const none := Color(1.0, 1.0, 1.0, 0.25)

const levels = [none, warning, error]

## 显示上限：最多保留 2000 行（与 LoggerSink 缓冲同源），满了从头顶掉最旧的
const MAX_DISPLAY := 2000


func _ready() -> void:
	view.max_rows = MAX_DISPLAY
	# 创建时同步最近 2000 条历史输出（快照同时推走 LoggerSink 的消费游标，
	# 之后 _physics_process 的 drain 只给真正的新行）
	if GameData.logger_sink:
		for line in GameData.logger_sink.snapshot(MAX_DISPLAY):
			_append(line)
	view.scroll_to_bottom()


func _physics_process(_delta: float) -> void:
	if not GameData.logger_sink:
		return
	var last_line = {}
	for line in GameData.logger_sink.drain():
		_append(line)
		last_line = line
	if last_line.is_empty():
		return   # 本帧没新行：标题保持上一条
	# 滚动交给 view.append_line 自己判定（贴底才跟随，浏览中不动）——
	# 这里不能无条件 scroll_to_bottom，会把浏览位置拽回底部
	var text = last_line['text']
	var level = last_line['level']
	# 标题字色用级别的实色版（行背景是 0.5 淡色，直接 str(Color) 塞进
	# bbcode 也不合法）——to_html(false) 只出 #RRGGBB
	var solid := Color(levels[level].r, levels[level].g, levels[level].b)
	title.text = "[color=#%s]%s[/color]" % [solid.to_html(false), text]


## 追加一行日志（时间戳 + 正文 + 行背景色），FIFO 掉头由 view 自己管
func _append(line: Dictionary) -> void:
	view.append_line('(' + line['hms'] + ') ' + line['text'], levels[line['level']])
