class_name CompBase
extends VBoxContainer
## 检查器组件基类 —— 数组组件系统里每个组件的公共父类。
## 用法：new() -> setup(spec 字典) -> 作为子节点挂进容器。
## 数据层尚未接入：value() 预留读值，value_changed / action_triggered 预留信号。

signal value_changed(key: String, value: Variant)
## action = 组件动作名（button 组件即 call_func_name）；source = 发出动作的组件自身（按钮引用）
signal action_triggered(action: String, source: CompBase)

const C_TEAL := EditorTheme.C_TEAL
const C_YELLOW := EditorTheme.C_YELLOW
const C_OLIVE := EditorTheme.C_TEAL_DARK
const C_BTN := EditorTheme.C_PANEL_RAISED
const C_BTN_SEL := EditorTheme.C_TEAL_DARK
const C_SEL_BORDER := EditorTheme.C_YELLOW
const C_DARK := EditorTheme.C_INPUT
const C_TEXT := EditorTheme.C_TEXT
const C_GRAY := EditorTheme.C_MUTED
const C_WHITE := EditorTheme.C_TEXT
const C_BORDER := EditorTheme.C_BORDER

var spec: Dictionary = {}
var key: String = ""

func setup(s: Dictionary) -> void:
	spec = s.duplicate(true)
	key = str(spec.get('key', ''))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override('separation', 6)
	_build()

## 子类重写：按 spec 构建自身 UI
func _build() -> void:
	pass

## 子类重写：数据层接好后从这里读当前值
func value() -> Variant:
	return null

## 子类重写：面板即将整体重建（set_specs / 切换选中）时，
## 把「还在输入框里、尚未失焦提交」的值补提交出去。
## 非 commit 类组件（实时 text_changed 的就地生效）保持空实现即可。
func flush_pending() -> void:
	pass

# ---------- 共享助手（子类统一用 CompBase.xxx 调用）----------

static func ui_font() -> Font:
	return EditorTheme.ui_font()

static func zpix_font() -> Font:
	return EditorTheme.zpix_font()

static func sb(bg: Color, border: Color, bw: int = 0, radius: int = 3) -> StyleBoxFlat:
	return EditorTheme.sb(bg, border, bw, radius, 7)

static func mk_label(text: String, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override('font', font)
	l.add_theme_font_size_override('font_size', size)
	l.add_theme_color_override('font_color', color)
	return l

func field_label(text: String) -> Label:
	var l := CompBase.mk_label(text, CompBase.ui_font(), 12, CompBase.C_GRAY)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override('separation', 6)
	add_child(h)
	return h
