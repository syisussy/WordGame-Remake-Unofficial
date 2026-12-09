extends Node2D

## 原版第一章 0-0 房间（家里房间）搬运测试图
## 数据源：C:/Users/a1807/Documents/Word Game World/myWorlds/⟪文字游戏⟫第一章.world
##         的 maps[1]「房间1-1」（原版正式章节 .tscn 未在解包项目中，取玩家自制复刻）
## 指令已从原版 @[command] JSON 翻译成重做版 DSL：
##   #type_parallel → type {"text":..., "pos":[...]}   （原版 || = 停顿，\n = & 换行）
##   clear_typed    → clear_type ''
##   #wait 秒       → wait tick（×20）
##   [1] 字引用     → 直接写对应字面（原版靠 refTexts，重做版无字卡引用序号）
## 简化项：change_floor_type / event_end_hint / editor_* 无对应，忽略；
##         切图指令重做版没有，开门只做到淡出 + 提示。

func _ready() -> void:
	var bm: BaseMap = $BaseMap

	# 32×18 格（重做版 size = 格数 - 1）
	bm.size = Vector2i(31, 17)

	# 规则表：房间核心是"出去"成句 → 触发门
	bm.unpack_table = ''
	bm.pack_table = ''
	bm.effective_arrange_table = JSON.stringify([
		{"text": "出去", "call": "门"}
	])

	# ---- 开场独白（原版「开始」物件 57 条指令）----
	var start_script := """on_start:
	play_bgm '我的房间'
	wait 20
	type {"text": "我睁开眼睛。", "pos": [5, 6]}
	wait 12
	type {"text": "天亮了，||外头传来鸟儿啾啾叫的声音。", "pos": [5, 8]}
	clear_type ''
	wait 12
	type {"text": "这是我的房间。", "pos": [5, 6]}
	wait 12
	type {"text": "有一张床，||床边有一盏灯，||灯下有一个茶杯，||&茶杯里有半杯水。", "pos": [5, 8]}
	clear_type ''
	wait 12
	type {"text": "这是我的||……房间?", "pos": [5, 6]}
	wait 12
	type {"text": "墙上挂着一副画，||画着大大小小的方块。||&看不懂是什么意思。", "pos": [5, 8]}
	clear_type ''
	wait 12
	type {"text": "这是，||我的房间。", "pos": [5, 6]}
	wait 12
	type {"text": "阳光将熟悉的被窝晒的暖呼呼的，||&让人忍不住想多睡一下……", "pos": [5, 8]}
	clear_type ''
	wait 12
	type {"text": "其实，||我就算睡上一整天也没有关系。||&毕竟没有什么非做不可的事情。", "pos": [5, 6]}
	wait 12
	type {"text": "捕鱼、||造船、||卖东西，||都是别人的工作。", "pos": [5, 9]}
	clear_type ''
	wait 12
	type {"text": "其实，||我觉得航海可能满有趣的。||&可以去很远的地方，||认识什么是「远」。", "pos": [5, 6]}
	wait 12
	type {"text": "不过航海和煮咖喱一样，||都是别人的工作。", "pos": [5, 9]}
	clear_type ''
	wait 12
	type {"text": "其实，||我只要去立可复小铺晃一圈，然后回家，||&把地下室的纸箱搬出来再放回去，||一天就结束了。", "pos": [5, 6]}
	wait 12
	type {"text": "想着这些有的没的事情，||不知不觉就醒了。", "pos": [5, 9]}
	clear_type ''
	wait 12
	type {"text": "「也应该要出去了，||没错。」", "pos": [5, 6], "need_accept": false, "wait": false}
	type {"text": "＿＿＿＿＿出去＿＿||＿＿＿＿", "pos": [5, 6], "tags": ["出去"]}
	wait 12
	type {"text": "我一边这么想着，||一边缓缓地离开床铺，||&穿上一件伸出手就能碰到的大衣。", "pos": [5, 8]}
	clear_type ''
	wait 12
	type {"text": "「赶快开出去吧……」", "pos": [5, 6]}
	clear_type '出去'
	wait 12
	type {"text": "我在心里对着自己说，||并举步向前。", "pos": [5, 8], "need_accept": false}
	type {"text": "▼", "pos": [21, 8], "tags": ["▼"]}
	type {"text": "s", "pos": [31, 0], "tags": ["s"]}
	clear_type '▼'
	clear_type 's'
	wait 20
	move &player, left
	return
"""

	# ---- 门：touch 触发（原版 9 条指令，切图段忽略）----
	var door_script := """on_touch:
	play_se '开门'
	type {"text": "门开了。||外面是一条长廊。", "pos": [5, 10]}
	set_opacity &self, 0.0
	fade &player, 0.0, 20
	return
on_call:
	play_se '开门'
	type {"text": "门开了。||外面是一条长廊。", "pos": [5, 10]}
	set_opacity &self, 0.0
	fade &player, 0.0, 20
	return
"""

	# ---- 物件清单（原版 pos 为编辑器备用区坐标，实际游戏位按指令重排）----
	var items: Array[Dictionary] = [
		{
			"name": "开始",
			"text": "开始",
			"pos": [1, -2],
			"command_list": start_script
		},
		{
			"name": "门",
			"text": "门",
			"pos": [9, 6],
			"command_list": door_script
		},
		{
			"name": "s",
			"text": "s",
			"pos": [5, -2],
			"opacity": 0.0
		}
	]
	bm.items_init_table = JSON.stringify(items)

	# ---- 玩家：床上醒来在房间右侧，往左走 ----
	bm.player_init_data = {
		"pos": Vector2i(12, 8),
		"text": "我",
		"text_color": "#FFFFFFFF",
		"backrect_opacity": 1.0,
		"opacity": 1.0,
		"can_push": false,
		"can_delete": false,
		"can_split": false,
		"allow_push_ability": true,
		"allow_delete_ability": true,
		"allow_split_ability": true,
		"command_list": "",
		"fusion_table": "",
		"layer": "mid",
		"tags": [],
		"tilt_effect": false,
		"animation": true,
		"level": 1,
		"show_direction_marker": true,
		"footsteps": true
	}

	bm.reload()
