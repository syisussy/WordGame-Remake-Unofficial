extends Node2D

## 游戏化运行场景（对照《正式游戏化文档》）：
## 按 MapLoader.pending_level_id 载入关卡——
## 存档选择：data.json 退出快照（level_id 匹配）> 存档/<level_id>.json >
## 地图组全新数据；续档不重跑 on_start（开场剧情只在首次进入时播）
## 游戏从不自动保存：进图/切图都不落盘，唯一入口是解释器 save 指令
## load 指令走 MapLoader.reload_in_place：原地重建本图，不切场景

func _ready() -> void:
	var bm: BaseMap = $BaseMap
	var level_id := MapLoader.pending_level_id
	GameData.level_id = level_id

	var save: Dictionary = MapLoader.pick_save(level_id)
	if save.is_empty():
		# 全新进入：地图组数据原样灌入，跑 on_start
		MapLoader.apply_map_data(bm, MapLoader.level_data(level_id), true)
	else:
		# 续档：先还全局变量再 reload——on_start 触发的事件与条件指令要能读到
		GameData.vars = save.get('gvars', {})
		MapLoader.apply_map_data(bm, save, false)
