extends Node2D

## 拆字失败特效（原版 Unzip_fail.tscn 照搬）：纯 shader 程序化动画，
## 中心灰块淡出 + 4 个碎点粒子错峰上飘淡出。唯一驱动量 = shader 的 t
## 参数——原版 AnimationPlayer 轨道（0→1 / 0.8s 线性）的等价 tween。
## me.gd split_fail() 用 has_method('play') 守卫调用本节点

@onready var _mat: ShaderMaterial = $ColorRect.material


func _ready() -> void:
	# 覆在物件层之上（unpack.gd 同款）；t=0 首帧全透明防闪（shader 内 step 已保证）
	z_index = 4002
	_mat.set_shader_parameter('t', 0.0)


func play(_anim: StringName = &'fail') -> void:
	var tw = create_tween()
	tw.tween_method(
		func(v: float): _mat.set_shader_parameter('t', v),
		0.0, 1.0, 0.8
	)
