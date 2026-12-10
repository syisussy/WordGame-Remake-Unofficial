extends Node2D

## 游戏化运行场景（对照《正式游戏化文档》）：
## 按 MapLoader.pending_level_id 载入关卡——
## 存档选择：存档/<level_id>.json（save 指令产物）> 地图组全新数据；
## 续档不重跑 on_start（开场剧情只在首次进入时播）
## 游戏从不自动保存：进图/切图都不落盘，唯一入口是解释器 save 指令
## 切图绝不回退全局变量；只有 load 走的「回退点」流程才回退

func _ready() -> void:
	var bm: BaseMap = $BaseMap
	var level_id := MapLoader.pending_level_id
	GameData.level_id = level_id

	# load 专用的两个一次性标记，读完即清，避免影响后续普通切图
	var fresh := MapLoader.load_fresh
	var restore := MapLoader.load_restore_vars
	MapLoader.load_fresh = false
	MapLoader.load_restore_vars = false

	# fresh = load 没有回退点时强制全新进入（不读本图存档）
	var save: Dictionary = {} if fresh else MapLoader.pick_save(level_id)
	if save.is_empty():
		# 全新进入：地图组数据原样灌入，跑 on_start，全局变量保持现状
		MapLoader.apply_map_data(bm, MapLoader.level_data(level_id), true)
	else:
		# 有存档：物件/地图跟随存档；仅 load 的回退点流程才还原全局变量
		if restore:
			GameData.vars = save.get('gvars', {})
		MapLoader.apply_map_data(bm, save, false)
