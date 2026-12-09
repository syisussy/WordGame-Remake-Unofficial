extends Sprite2D
# 外置用户动画（play_user_animation 指令的载体，解释器动态创建）：
# - 单张图 = 静态贴图常驻（直到切图/删物件）
# - 文件夹 = 序列帧：解释器按文件名排序装好 frames，这里按 fps 逐帧播放；
#   loop=false 播完一轮自动释放（特效语义），loop=true 循环常驻
# 尺寸语义：target_size 是像素尺寸，按首帧实际尺寸等比缩放铺满

## 帧序列（解释器装载；单张图 = 1 帧）
var frames: Array[Texture2D] = []
## 帧率（帧/秒），序列帧播放用
var fps: float = 8.0
## 是否循环；false 时序列帧播完一轮 queue_free
var loop: bool = false
## 目标像素尺寸（解释器按格数×block_w 算好传入），按首帧等比缩放
var target_size := Vector2.ZERO

var _t := 0.0
var _index := 0


func _ready() -> void:
	if frames.size() > 0:
		texture = frames[0]
	_fit_scale()


func _fit_scale() -> void:
	if frames.is_empty() or texture == null or target_size == Vector2.ZERO:
		return
	var ts := texture.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	scale = target_size / ts


func _process(delta: float) -> void:
	if frames.size() <= 1:
		return
	_t += delta * fps
	if _t < 1.0:
		return
	_t = fmod(_t, 1.0)
	_index += 1
	if _index >= frames.size():
		if loop:
			_index = 0
		else:
			queue_free()   # 非循环播完即释放
			return
	texture = frames[_index]
