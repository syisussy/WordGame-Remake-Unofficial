extends Node2D

## 拉拽连接线（动态元件）：每帧按"拉拽者表面 ↔ 被拉物件表面"的实际距离重画。
## 拖拽进行中两物件间的间隙实时反映为线长——拉拽者先动时线拉开，
## 被拉物件跟近后收拢，贴死后线长归零自然隐没。
## 几何参数由 item._pull_make_line 挂线时给定，之后无需外部刷新。
var puller: Item = null            # 拉拽者（恒单格，表面 = 中心沿轴前移半格）
var target: Item = null            # 被拉物件（本节点的父节点）
var axis := Vector2.RIGHT          # 拉拽轴单位向量（拉拽者指向物件）
var surface_local := Vector2.ZERO  # 物件表面点（本节点局部坐标，连接时定死）

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if puller == null or not is_instance_valid(puller) \
			or target == null or not is_instance_valid(target):
		return
	# 拉拽者表面（世界像素，随其 position 动画实时变）→ 转到本节点局部
	var from := puller.position + Vector2(30, 30) + axis * 30.0 - target.position
	draw_line(from, surface_local, Color.YELLOW, 6.0)
